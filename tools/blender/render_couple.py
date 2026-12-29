"""Render the two-person poses as a four-frame contact sheet, plus the numbers.

The poses are bone rotations in `scripts/relationship/couple_pose.gd`, not
motion-captured clips. This script builds two dressed game bodies from the
wardrobe files, applies the same code in the same order (partner in front, both
people posed) and writes four frames of one pose: the pose blended in at 25, 50,
75 and 100 %. The frames are the only way to see the hands, the face gap and a
bone that goes through the other body without opening the game.

    blender -b --python tools/blender/render_couple.py -- \
        --pose=hug --out=docs/renders/couple/frames/hug

The `--sway=1` mode renders the carry on a walk instead: `--frames` frames of
one walk cycle, with the sway the spouse controller adds (side shift, bob, lean)
and a plain leg swing on the player. The leg swing is a proxy, not the game's
clip; the sway numbers come from the GDScript, not from a second copy here.

The measurements are printed as JSON on the line that starts with MEASURE, so a
caller can collect them for the report:

* face_gap        closest distance between the two head meshes, in metres
* face_centres    distance between the two head bones
* head_overlap    triangles of the two faces that intersect (one head in the
                  other); a hug should be 0
* hands           where each hand is, and how far it is from the other body
                  (a negative number means the hand is inside the body)
* bone_cross      the closest pair of bones of the two people, in metres
* overlap         how many triangles of the two bodies intersect

The bone names are looked up like `CouplePose.BONES` does, so an MPFB body and a
retargeted clip both work. A rotation is a delta on the rest pose in the bone's
own frame, which is what Godot's `set_bone_pose_rotation` does too. The roll of
a bone can differ between the two rigs, so a pose can read slightly differently
here; the frames show this script's result, and the poses are reviewed against
them.
"""

import json
import math
import os
import re
import sys

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
POSE_FILE = os.path.join(REPO, "scripts/relationship/couple_pose.gd")
SWAY_FILE = os.path.join(REPO, "scripts/relationship/spouse_controller.gd")
WARDROBE = "assets/characters/wardrobe/%s.glb"
# One character is its body plus the parts that hang on the same rig. Every file
# carries its own copy of the skeleton with the same bone names, so the meshes
# are repointed at the body's armature and the copy is dropped.
PLAYER_PARTS = {
    "body": "body_male_normal_game",
    "head": "head_male_b",
    "hair": "hair_male_short01",
    "clothes": ["tee_male", "pants_male", "shoes_sport_male"],
}
PARTNER_PARTS = {
    "body": "body_female_normal_game",
    "head": "head_female_b",
    "hair": "hair_female_ponytail01",
    "clothes": ["tee_female", "pants_female", "shoes_sport_female"],
}
WEIGHTS = (0.25, 0.5, 0.75, 1.0)
# The candidate bone names, in the same order as `CouplePose.BONES`.
BONES = {
    "upperarm_l": ["upperarm_l", "DEF-upper_arm.L"],
    "upperarm_r": ["upperarm_r", "DEF-upper_arm.R"],
    "clavicle_r": ["clavicle_r", "DEF-shoulder.R"],
    "lowerarm_l": ["lowerarm_l", "DEF-forearm.L"],
    "lowerarm_r": ["lowerarm_r", "DEF-forearm.R"],
    "head": ["head", "DEF-head"],
    "neck_01": ["neck_01", "DEF-neck"],
    "spine_02": ["spine_02", "DEF-spine.002"],
    "spine_03": ["spine_03", "DEF-spine.003"],
    "hand_l": ["hand_l", "DEF-hand.L"],
    "hand_r": ["hand_r", "DEF-hand.R"],
    "pelvis": ["pelvis", "DEF-spine"],
    "thigh_l": ["thigh_l", "DEF-thigh.L"],
    "thigh_r": ["thigh_r", "DEF-thigh.R"],
    "calf_l": ["calf_l", "DEF-shin.L"],
    "calf_r": ["calf_r", "DEF-shin.R"],
}
# The carry: the game keeps the partner `spacing("carry")` in front of the
# player and lifts the body by CARRY_LIFT (spouse_controller.gd).
CARRY_UP = 0.16
# Faces this close to their own head bone are the face, so an overlap between two
# of them is one head inside the other.
HEAD_RADIUS = 0.13
CLAY_SKIN = (0.66, 0.5, 0.4, 1.0)
CLAY_PLAYER = (0.22, 0.3, 0.44, 1.0)
CLAY_PARTNER = (0.55, 0.22, 0.26, 1.0)
CLAY_PLAYER_HAIR = (0.14, 0.13, 0.16, 1.0)
CLAY_PARTNER_HAIR = (0.32, 0.15, 0.13, 1.0)


def parse_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    options = {"pose": "hug", "out": "docs/renders/couple/frames", "size": "440",
               "samples": "16", "only_final": "0", "set": "", "no_render": "0",
               "set_partner": "", "spacing": "", "lift": "", "sway": "0",
               "frames": "24", "walk": "1"}
    for item in argv:
        key, _, value = item.lstrip("-").partition("=")
        if key in options:
            options[key] = value
    out_dir = options["out"]
    if not os.path.isabs(out_dir):
        out_dir = os.path.join(REPO, out_dir)
    return (options["pose"], out_dir, int(options["size"]), int(options["samples"]),
            options["only_final"] == "1", options["set"], options["no_render"] == "1",
            options["set_partner"], options["spacing"], options["lift"],
            options["sway"] == "1", int(options["frames"]), options["walk"] == "1")


def parse_poses():
    """Reads POSES and PLACEMENT out of the GDScript, so the render cannot drift."""
    with open(POSE_FILE, "r", encoding="utf-8") as handle:
        text = handle.read()
    start = text.index("const POSES")
    block = text[start : text.index("\n}\n", start)]
    poses = {}
    for match in re.finditer(r'"(\w+)":\s*\{(.*?)\n\t\}', block, re.S):
        bones = {}
        for bone in re.finditer(r'"(\w+)":\s*Vector3\(([^)]*)\)', match.group(2)):
            bones[bone.group(1)] = [float(part) for part in bone.group(2).split(",")]
        poses[match.group(1)] = bones
    start = text.index("const PLACEMENT")
    block = text[start : text.index("\n}\n", start)]
    spacing = {}
    for match in re.finditer(r'"(\w+)":\s*([\d.]+)', block):
        spacing[match.group(1)] = float(match.group(2))
    # PARTNER_POSES: whole poses only the second person plays (the carry).
    partner_poses = {}
    marker = "const PARTNER_POSES"
    if marker in text:
        start = text.index(marker)
        block = text[start : text.index("\n}\n", start)]
        for match in re.finditer(r'"(\w+)":\s*\{(.*?)\n\t\}', block, re.S):
            bones = {}
            for bone in re.finditer(r'"(\w+)":\s*Vector3\(([^)]*)\)', match.group(2)):
                bones[bone.group(1)] = [float(part) for part in bone.group(2).split(",")]
            partner_poses[match.group(1)] = bones
    if not poses or not spacing:
        raise SystemExit("render_couple.py: could not read the poses from couple_pose.gd")
    return poses, partner_poses, spacing


def parse_sway():
    """Reads the walking sway out of the spouse controller, so the frames and
    the game cannot drift apart."""
    with open(SWAY_FILE, "r", encoding="utf-8") as handle:
        text = handle.read()
    values = {"period": 1.1, "side": 0.02, "up": 0.012, "roll": 2.0, "speed": 2.0}
    for key, name in (("period", "CARRY_SWAY_PERIOD"), ("side", "CARRY_SWAY_SIDE"),
                      ("up", "CARRY_SWAY_UP"), ("roll", "CARRY_SWAY_ROLL"),
                      ("speed", "CARRY_SWAY_SPEED")):
        match = re.search(name + r":\s*float\s*=\s*([\d.]+)", text)
        if match:
            values[key] = float(match.group(1))
    return values


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_glb(name):
    bpy.ops.import_scene.gltf(filepath=os.path.join(REPO, WARDROBE % name))


def import_parts(parts):
    """Imports one character and returns its armature and its meshes by role."""
    start = set(bpy.context.scene.objects)
    import_glb(parts["body"])
    new = [obj for obj in bpy.context.scene.objects if obj not in start]
    armature = next((obj for obj in new if obj.type == "ARMATURE"), None)
    if armature is None:
        raise SystemExit("render_couple.py: no armature in " + parts["body"])
    roles = {"body": [], "head": [], "hair": [], "clothes": []}
    for obj in new:
        if obj.type == "MESH" and "icosphere" not in obj.name.lower():
            roles["body"].append(obj)
    for role, name in (("head", parts["head"]), ("hair", parts["hair"])):
        roles[role] = _attach(armature, name)
    for name in parts["clothes"]:
        roles["clothes"].extend(_attach(armature, name))
    return armature, roles


def _attach(armature, name):
    """Imports one garment and makes it follow the body's skeleton."""
    before = set(bpy.context.scene.objects)
    import_glb(name)
    added = [obj for obj in bpy.context.scene.objects if obj not in before]
    meshes = []
    for obj in added:
        if obj.type == "ARMATURE":
            bpy.data.objects.remove(obj, do_unlink=True)
        elif obj.type == "MESH":
            if "icosphere" in obj.name.lower():
                bpy.data.objects.remove(obj, do_unlink=True)
                continue
            for modifier in obj.modifiers:
                if modifier.type == "ARMATURE":
                    modifier.object = armature
            obj.parent = armature
            meshes.append(obj)
    update()
    return meshes


def clay(player, partner):
    """Flat clay colours: the GLB material multiplies a vertex colour the game
    tints, so a plain import renders almost black here."""
    for side, roles, clothes, hair in (
        ("player", player, CLAY_PLAYER, CLAY_PLAYER_HAIR),
        ("partner", partner, CLAY_PARTNER, CLAY_PARTNER_HAIR),
    ):
        for role, meshes in roles.items():
            colour = CLAY_SKIN
            if role == "clothes":
                colour = clothes
            elif role == "hair":
                colour = hair
            for obj in meshes:
                material = bpy.data.materials.new("Clay_%s_%s" % (side, obj.name))
                material.use_nodes = True
                shader = material.node_tree.nodes.get("Principled BSDF")
                shader.inputs["Base Color"].default_value = colour
                shader.inputs["Roughness"].default_value = 0.7
                obj.data.materials.clear()
                obj.data.materials.append(material)


def forward_axis(armature):
    """Which way the body faces, from the toe bones. Falls back to -Y."""
    try:
        foot = armature.data.bones["foot_l"].head_local
        toe = armature.data.bones["toe_l"].head_local
    except KeyError:
        return Vector((0.0, -1.0, 0.0))
    direction = Vector((toe.x - foot.x, toe.y - foot.y, 0.0))
    if direction.length < 1e-4:
        return Vector((0.0, -1.0, 0.0))
    return direction.normalized()


def bone_index(armature, logical):
    for name in BONES.get(logical, [logical]):
        index = armature.data.bones.find(name)
        if index >= 0:
            return index
    return -1


def pose_bone(armature, logical):
    index = bone_index(armature, logical)
    if index < 0:
        return None
    return armature.pose.bones[armature.data.bones[index].name]


def apply_pose(armature, pose, weight):
    for logical, degrees in pose.items():
        bone = pose_bone(armature, logical)
        if bone is None:
            continue
        bone.rotation_mode = "XYZ"
        for axis in range(3):
            bone.rotation_euler[axis] = math.radians(degrees[axis]) * weight
    update()


def clear_pose(armature):
    for bone in armature.pose.bones:
        bone.rotation_mode = "XYZ"
        bone.rotation_euler = (0.0, 0.0, 0.0)
    update()


def update():
    bpy.context.view_layer.update()


def apply_sway(player, partner, sway, phase, base, amount=1.0):
    """The same side shift, bob and lean the game adds while it walks."""
    forward = forward_axis(player)
    right = Vector((-forward.y, forward.x, 0.0)).normalized()
    wave = math.sin(phase)
    side = sway["side"] * amount * wave
    bob = sway["up"] * amount * (1.0 - math.cos(2.0 * phase)) * 0.5
    partner.location = base + right * side
    partner.location.z = base.z + bob
    partner.rotation_mode = "XYZ"
    # The body faces -Y in the rig, so a turn around Y is the lean of the carry.
    partner.rotation_euler = (0.0, math.radians(sway["roll"] * amount * wave), 0.0)
    update()


def apply_walk(armature, phase):
    """A plain leg swing for the walk frames. It is NOT the game's walk clip;
    it only keeps the carry from being shown on a statue."""
    swing = math.sin(phase)
    steps = (
        ("thigh_l", 16.0 * swing),
        ("thigh_r", -16.0 * swing),
        ("calf_l", -20.0 * max(0.0, -swing)),
        ("calf_r", -20.0 * max(0.0, swing)),
    )
    for logical, degrees in steps:
        bone = pose_bone(armature, logical)
        if bone is None:
            continue
        bone.rotation_mode = "XYZ"
        bone.rotation_euler = (math.radians(degrees), 0.0, 0.0)
    update()


def place(player, partner, pose, spacing):
    """Puts the partner in front of the player, facing back at them."""
    forward = forward_axis(player)
    # Blender objects turn with a quaternion by default, so an angle written to
    # `rotation_euler` is dropped without this line.
    player.rotation_mode = "XYZ"
    partner.rotation_mode = "XYZ"
    player.rotation_euler = (0.0, 0.0, 0.0)
    update()
    if pose == "carry":
        # Directly in front and lifted, so the player's arms are under the body.
        partner.location = Vector((forward.x, forward.y, 0.0)) * spacing
        partner.location.z = CARRY_UP
    else:
        partner.location = Vector((forward.x, forward.y, 0.0)) * spacing
    # A bridal carry lays the partner back with the head on the player's
    # shoulder, so the body looks the same way as the player and tips backwards;
    # the other poses turn the partner round to face the player.
    partner.rotation_euler = (0.0, 0.0, 0.0 if pose == "carry" else math.pi)
    update()
    return Vector(partner.location)


def studio(size, samples, focus_z, radius, focus_y=0.0):
    world = bpy.data.worlds.new("Studio")
    world.use_nodes = True
    background = world.node_tree.nodes["Background"]
    background.inputs["Color"].default_value = (0.04, 0.045, 0.055, 1.0)
    background.inputs["Strength"].default_value = 1.0
    bpy.context.scene.world = world

    for name, location, energy, light_size in (
        ("Key", (-2.0, -2.4, 2.8), 800.0, 3.0),
        ("Fill", (2.6, -1.4, 1.8), 300.0, 3.0),
        ("Rim", (0.6, 3.0, 2.6), 550.0, 2.4),
    ):
        data = bpy.data.lights.new(name, "AREA")
        data.energy = energy
        data.size = light_size
        light = bpy.data.objects.new(name, data)
        light.location = location
        bpy.context.scene.collection.objects.link(light)
        direction = Vector((0.0, focus_y, focus_z)) - light.location
        light.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    camera_data = bpy.data.cameras.new("Camera")
    camera_data.lens = 50.0
    camera = bpy.data.objects.new("Camera", camera_data)
    bpy.context.scene.collection.objects.link(camera)
    # A near side view: the two people stand along the Y axis, so a camera along
    # X shows both bodies apart, the hands between them and the face gap.
    camera.location = (radius * 0.95, -radius * 0.3, focus_z + radius * 0.2)
    direction = Vector((0.0, focus_y, focus_z)) - camera.location
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = camera

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x = size
    scene.render.resolution_y = int(size * 1.27)
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    return scene


def evaluated_bvh(meshes):
    """One BVH tree over every mesh of a side, plus a face centroid per face."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    points = []
    faces = []
    for obj in meshes:
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        matrix = evaluated.matrix_world
        offset = len(points)
        points.extend(matrix @ vertex.co for vertex in mesh.vertices)
        faces.extend([offset + index for index in polygon.vertices] for polygon in mesh.polygons)
        evaluated.to_mesh_clear()
    tree = BVHTree.FromPolygons(points, faces)
    centroids = []
    for face in faces:
        centre = Vector((0.0, 0.0, 0.0))
        for index in face:
            centre += points[index]
        centroids.append(centre / max(1, len(face)))
    return tree, centroids


def segment_distance(a1, a2, b1, b2):
    """Shortest distance between two segments, by sampling plus exact endpoints."""
    best = min((a1 - b1).length, (a1 - b2).length, (a2 - b1).length, (a2 - b2).length)
    steps = 12
    for i in range(steps + 1):
        pa = a1.lerp(a2, i / steps)
        for j in range(steps + 1):
            pb = b1.lerp(b2, j / steps)
            distance = (pa - pb).length
            if distance < best:
                best = distance
    return best


def bone_segments(armature):
    """The bones that move a body part. `Root` is a helper bone that points
    sideways in this rig, so it says nothing about the pose."""
    segments = {}
    for bone in armature.pose.bones:
        if bone.name in ("Root", "root"):
            continue
        head = armature.matrix_world @ bone.head
        tail = armature.matrix_world @ bone.tail
        if (tail - head).length < 1e-4:
            continue
        segments[bone.name] = (head, tail)
    return segments


def hand_point(armature, side):
    """The palm, from the hand bone and the finger tips when they exist."""
    points = []
    for logical in ("hand_" + side, "index_03_" + side, "middle_03_" + side,
                    "ring_03_" + side, "pinky_03_" + side):
        bone = pose_bone(armature, logical)
        if bone is not None:
            points.append(armature.matrix_world @ bone.tail)
    if not points:
        return None
    total = Vector((0.0, 0.0, 0.0))
    for point in points:
        total += point
    return total / len(points)


def head_points(armature, head_meshes):
    """Every vertex of the head mesh, for a face-to-face gap."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    points = []
    for obj in head_meshes:
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        matrix = evaluated.matrix_world
        points.extend(matrix @ vertex.co for vertex in mesh.vertices)
        evaluated.to_mesh_clear()
    return points


def measure(pose, player, partner, player_roles, partner_roles):
    update()
    player_tree, player_centroids = evaluated_bvh(
        player_roles["body"] + player_roles["clothes"] + player_roles["head"])
    partner_tree, partner_centroids = evaluated_bvh(
        partner_roles["body"] + partner_roles["clothes"] + partner_roles["head"])
    player_segments = bone_segments(player)
    partner_segments = bone_segments(partner)

    closest = None
    for name_a, (a1, a2) in player_segments.items():
        for name_b, (b1, b2) in partner_segments.items():
            distance = segment_distance(a1, a2, b1, b2)
            if closest is None or distance < closest[0]:
                closest = (distance, name_a, name_b)

    centres = []
    for armature in (player, partner):
        bone = pose_bone(armature, "head")
        if bone is not None:
            centres.append(armature.matrix_world @ bone.head)

    face_gap = None
    player_head = head_points(player, player_roles["head"])
    partner_head = head_points(partner, partner_roles["head"])
    if player_head and partner_head:
        tree = KDTree(len(partner_head))
        for index, point in enumerate(partner_head):
            tree.insert(point, index)
        tree.balance()
        for point in player_head:
            distance = tree.find(point)[2]
            if face_gap is None or distance < face_gap:
                face_gap = distance

    hands = {}
    for side in ("l", "r"):
        point = hand_point(player, side)
        if point is None:
            continue
        hit = partner_tree.find_nearest(point)
        inside = False
        if hit[0] is not None:
            inside = (point - hit[0]).dot(hit[1]) < 0.0
            hands["player_" + side] = {
                "position": [round(value, 3) for value in point],
                "to_partner": round((point - hit[0]).length * (-1.0 if inside else 1.0), 3),
            }
    for side in ("l", "r"):
        point = hand_point(partner, side)
        if point is None:
            continue
        hit = player_tree.find_nearest(point)
        inside = False
        if hit[0] is not None:
            inside = (point - hit[0]).dot(hit[1]) < 0.0
            hands["partner_" + side] = {
                "position": [round(value, 3) for value in point],
                "to_player": round((point - hit[0]).length * (-1.0 if inside else 1.0), 3),
            }

    # Two bodies in an embrace always meet at the hands and the chest; what the
    # review must not find is the head of one inside the head of the other.
    head_overlap = 0
    body_overlap = 0
    if len(centres) == 2:
        for index_a, index_b in player_tree.overlap(partner_tree):
            body_overlap += 1
            own_a = (player_centroids[index_a] - centres[0]).length < HEAD_RADIUS
            own_b = (partner_centroids[index_b] - centres[1]).length < HEAD_RADIUS
            if own_a and own_b:
                head_overlap += 1
    # Where the partner's head is against the player's shoulder, for the carry.
    head_to_shoulder = None
    partner_head_bone = pose_bone(partner, "head")
    player_shoulder = pose_bone(player, "upperarm_l")
    if partner_head_bone is not None and player_shoulder is not None:
        head_point = partner.matrix_world @ partner_head_bone.head
        shoulder_point = player.matrix_world @ player_shoulder.head
        head_to_shoulder = round((head_point - shoulder_point).length, 3)
    # The crown of each head, so a pat can be checked against the place it should
    # land: the hand must end up near the top, not beside the ear.
    crowns = []
    for points in (player_head, partner_head):
        crowns.append(round(max(point.z for point in points), 3) if points else None)
    return {
        "pose": pose,
        "crown_z": crowns,
        "head_to_shoulder": head_to_shoulder,
        "face_gap": None if face_gap is None else round(face_gap, 3),
        "face_centres": round((centres[0] - centres[1]).length, 3) if len(centres) == 2 else None,
        "head_overlap": head_overlap,
        "overlap": body_overlap,
        "hands": hands,
        "bone_cross": {"distance": round(closest[0], 3), "player": closest[1],
                       "partner": closest[2]} if closest else None,
    }


def main():
    (pose_name, out_dir, size, samples, only_final, override, no_render, partner_override,
     spacing_override, lift_override, sway_mode, frame_count, walk) = parse_args()
    poses, partner_poses, spacing = parse_poses()
    if spacing_override:
        spacing[pose_name] = float(spacing_override)
    if lift_override:
        global CARRY_UP
        CARRY_UP = float(lift_override)
    if pose_name not in poses:
        raise SystemExit("render_couple.py: no pose named " + pose_name)
    pose = dict(poses[pose_name])
    partner_pose = dict(poses[pose_name])
    partner_pose.update(partner_poses.get(pose_name, {}))
    # `--set="upperarm_r:105,0,-5;lowerarm_r:15,0,0"` tests a candidate without
    # editing the game file, so a pose can be tuned against its measurements.
    # `--set_partner` does the same for the second body's own pose.
    if override:
        for item in override.split(";"):
            bone, _, degrees = item.partition(":")
            pose[bone] = [float(part) for part in degrees.split(",")]
            if pose_name not in partner_poses:
                partner_pose[bone] = pose[bone]
    if partner_override:
        for item in partner_override.split(";"):
            bone, _, degrees = item.partition(":")
            partner_pose[bone] = [float(part) for part in degrees.split(",")]

    reset()
    player, player_roles = import_parts(PLAYER_PARTS)
    partner, partner_roles = import_parts(PARTNER_PARTS)
    clay(player_roles, partner_roles)
    base = place(player, partner, pose_name, spacing.get(pose_name, 0.6))
    clear_pose(player)
    clear_pose(partner)

    # The carry lays the partner horizontal in front of the player, so that pose
    # needs a wider frame that looks a little down the body; the joke keeps the
    # two people further apart on the same line.
    radius = 3.1 if pose_name == "carry" else 2.5
    focus = 1.75 * 0.62
    focus_y = 0.0
    if pose_name == "carry":
        radius = 4.1
        focus = 1.15
        focus_y = -0.35
    scene = studio(size, samples, focus, radius, focus_y)
    os.makedirs(out_dir, exist_ok=True)

    if sway_mode:
        # One walk cycle, sampled evenly: the frames show the sway, and the
        # numbers below say how far the head and the hip really move.
        sway = parse_sway()
        marks = {}
        for index in range(frame_count):
            phase = math.tau * index / frame_count
            clear_pose(player)
            clear_pose(partner)
            apply_pose(player, pose, 1.0)
            apply_pose(partner, partner_pose, 1.0)
            if walk:
                apply_walk(player, phase)
            apply_sway(player, partner, sway, phase, base)
            for name in ("head", "spine_03", "foot_l"):
                bone = pose_bone(partner, name)
                if bone is not None:
                    marks.setdefault(name, []).append(partner.matrix_world @ bone.head)
            if no_render:
                continue
            scene.render.filepath = os.path.join(out_dir, "%d.png" % (index + 1))
            bpy.ops.render.render(write_still=True)
            print("FRAME", index + 1, scene.render.filepath)
        spans = {}
        for name, points in marks.items():
            spans[name] = [round(max(p.x for p in points) - min(p.x for p in points), 3),
                           round(max(p.z for p in points) - min(p.z for p in points), 3)]
        print("SWAY " + json.dumps({
            "pose": pose_name, "frames": frame_count, "period": sway["period"],
            "side": sway["side"], "up": sway["up"], "roll": sway["roll"],
            "spans_xyz": spans,
        }))
        return

    for index, weight in enumerate(WEIGHTS):
        if only_final and weight != 1.0:
            continue
        clear_pose(player)
        clear_pose(partner)
        apply_pose(player, pose, weight)
        apply_pose(partner, partner_pose, weight)
        if no_render:
            continue
        scene.render.filepath = os.path.join(out_dir, "%d.png" % (index + 1))
        bpy.ops.render.render(write_still=True)
        print("FRAME", weight, scene.render.filepath)

    clear_pose(player)
    clear_pose(partner)
    apply_pose(player, pose, 1.0)
    apply_pose(partner, partner_pose, 1.0)
    print("MEASURE " + json.dumps(measure(pose_name, player, partner, player_roles,
                                         partner_roles)))


main()
