"""Render the modular character with the game's own textures and tints.

`render_wardrobe.py` renders grey clay, so the fit is easy to judge but the
colour is not the game's. This script rebuilds the two materials the game
uses, from the same files:

* skin: `body_*_diffuse.png` times `ProfileStore.SKIN_TINTS[skin_tone]`,
* cloth: `assets/textures/fabric/<fabric>/albedo.png` times the catalogue
  colour, plus the fabric `normal.png`, exactly like `cloth_tint.gdshader`,
* hair: one flat colour, like `ModularCharacter.shared_hair_material`.

The eyes, brows and lashes keep the materials that come in the GLB.

    blender -b --python tools/blender/render_wardrobe_game.py -- \
        docs/renders/wardrobe/game 800 24 default,jacket

The values below are copied from the game files, so this render shows what the
menu and the player see with the default profile:

* `SKIN_TINT`     `scripts/profile_store.gd`, `SKIN_TINTS[1]` (skin_tone 1)
* `HAIR_COLOUR`   `scripts/profile_store.gd`, `HAIR_COLOURS[1]` (hair_colour 1)
* `TINT`          `resources/wardrobe_catalog.tres`, colour 0 of each item
* `DARK`          `resources/wardrobe_catalog.tres`, colour 1 of each item

A change to those files makes this script wrong; keep the two in one commit.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BODY_DIR = os.path.join(REPO, "assets", "characters", "wardrobe")
FABRIC_DIR = os.path.join(REPO, "assets", "textures", "fabric")

BODY = "body_male_athletic_high.glb"
BODY_NAME = "male_athletic"
BODY_SKIN = "body_male_athletic_high_young_lightskinned_male_diffuse.png"
HAIR = "hair_male_short01.glb"
FEMALE_BODY = "body_female_athletic_high.glb"
FEMALE_BODY_NAME = "female_athletic"
FEMALE_BODY_SKIN = "body_female_athletic_high_young_lightskinned_female_diffuse.png"
FEMALE_HAIR = "hair_female_short01.glb"

SKIN_TINT = (0.98, 0.90, 0.82, 1.0)
HAIR_COLOUR = (0.19, 0.12, 0.08, 1.0)
WHITE = (0.86, 0.86, 0.84, 1.0)
DARK = (0.09, 0.10, 0.12, 1.0)

# name: (pieces, views). A piece is (glb, fabric, tint).
# Region ids in the body vertex colour, as `body_mask.gdshader` reads them.
REGIONS = {"torso": 1, "arms": 2, "thighs": 3, "calves": 4}

LOOKS = {
    "default": {
        "pieces": [
            ("tee_male.glb", "cotton", WHITE),
            ("pants_male.glb", "wool", WHITE),
            ("shoes_sport_male.glb", "sports", WHITE),
        ],
        "covers": ["torso", "thighs", "calves"],
        "views": ["front", "three_quarter", "side", "back", "face"],
    },
    "jacket": {
        "pieces": [
            ("sweater.glb", "wool", DARK),
            ("cargo.glb", "denim", WHITE),
            ("shoes_sport_male.glb", "sports", DARK),
        ],
        "covers": ["torso", "arms", "thighs", "calves"],
        "views": ["front", "three_quarter"],
    },
    "tee_loose": {
        "pieces": [
            ("tee_loose_male.glb", "cotton", (0.55, 0.12, 0.12, 1.0)),
            ("pants_male.glb", "denim", WHITE),
            ("shoes_sport_male.glb", "sports", DARK),
        ],
        "covers": ["torso", "thighs", "calves"],
        "views": ["front", "three_quarter", "side"],
    },
    "tank": {
        "body": FEMALE_BODY,
        "body_name": FEMALE_BODY_NAME,
        "body_skin": FEMALE_BODY_SKIN,
        "hair": FEMALE_HAIR,
        "pieces": [
            ("tank.glb", "cotton", (0.16, 0.22, 0.36, 1.0)),
            ("skirt_long.glb", "wool", WHITE),
            ("flats.glb", "leather", DARK),
        ],
        "covers": ["torso", "thighs"],
        "views": ["front", "three_quarter", "side"],
    },
}

# The MPFB body faces -Y, so the camera at 0 degrees (on the -Y side) sees the
# face. The first renders had front and back swapped; these values are the fix.
FULL_VIEWS = {
    "front": 0.0,
    "three_quarter": 35.0,
    "side": 88.0,
    "back": 180.0,
}


def parse_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    out_dir = argv[0] if len(argv) > 0 else "docs/renders/wardrobe/game"
    size = int(argv[1]) if len(argv) > 1 else 800
    samples = int(argv[2]) if len(argv) > 2 else 24
    wanted = argv[3].split(",") if len(argv) > 3 else list(LOOKS)
    if not os.path.isabs(out_dir):
        out_dir = os.path.join(REPO, out_dir)
    return out_dir, size, samples, wanted


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_glb(name):
    """Imports one GLB and returns only the objects it added."""
    path = os.path.join(BODY_DIR, name)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [obj for obj in bpy.data.objects if obj not in before]


def socket(node, identifier):
    for item in node.inputs:
        if item.identifier == identifier:
            return item
    raise SystemExit("missing socket " + identifier)


def output(node, identifier):
    for item in node.outputs:
        if item.identifier == identifier:
            return item
    raise SystemExit("missing output " + identifier)


def load_image(path, non_color=False):
    image = bpy.data.images.load(path, check_existing=True)
    if non_color:
        image.colorspace_settings.name = "Non-Color"
    return image


def tinted_material(name, albedo_path, tint, roughness, normal_path=None):
    """Albedo texture times a flat tint: the game's cloth and skin rule."""
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    shader = nodes.get("Principled BSDF")
    texture = nodes.new("ShaderNodeTexImage")
    texture.location = (-620.0, 240.0)
    texture.image = load_image(albedo_path)
    mix = nodes.new("ShaderNodeMix")
    mix.location = (-320.0, 240.0)
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    socket(mix, "B_Color").default_value = tint
    links.new(texture.outputs["Color"], socket(mix, "A_Color"))
    links.new(output(mix, "Result_Color"), shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = 0.0
    if normal_path is not None:
        normal_texture = nodes.new("ShaderNodeTexImage")
        normal_texture.location = (-620.0, -160.0)
        normal_texture.image = load_image(normal_path, non_color=True)
        normal_map = nodes.new("ShaderNodeNormalMap")
        normal_map.location = (-320.0, -160.0)
        normal_map.inputs["Strength"].default_value = 0.8
        links.new(normal_texture.outputs["Color"], normal_map.inputs["Color"])
        links.new(normal_map.outputs["Normal"], shader.inputs["Normal"])
    return material


def fabric_material(fabric, tint):
    folder = os.path.join(FABRIC_DIR, fabric)
    return tinted_material(
        "%s_%s" % (fabric, "cloth"),
        os.path.join(folder, "albedo.png"),
        tint,
        0.92,
        os.path.join(folder, "normal.png"),
    )


def hair_material():
    material = bpy.data.materials.new("hair")
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = HAIR_COLOUR
    shader.inputs["Roughness"].default_value = 0.9
    shader.inputs["Metallic"].default_value = 0.0
    shader.inputs["Specular IOR Level"].default_value = 0.0
    return material


def hide_regions(obj, covers):
    """Drops the body faces a garment covers, like `body_mask.gdshader` does.

    Without this the skin under a shirt draws through the shirt, because there
    is no depth winner between two surfaces at the same place.
    """
    wanted = {REGIONS[name] for name in covers if name in REGIONS}
    mesh = obj.data
    attribute = None
    for name in REGION_ATTRIBUTES:
        attribute = mesh.color_attributes.get(name)
        if attribute is not None:
            break
    if attribute is None or not wanted:
        return
    values = attribute.data
    per_point = attribute.domain == "POINT"

    def region_of(polygon):
        if per_point:
            index = polygon.vertices[0]
        else:
            index = polygon.loop_start
        return int(round(values[index].color[0] * 255.0))

    doomed = [
        polygon.index for polygon in mesh.polygons if region_of(polygon) in wanted
    ]
    if not doomed:
        return
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.faces.ensure_lookup_table()
    faces = [bm.faces[index] for index in doomed]
    bmesh.ops.delete(bm, geom=faces, context="FACES")
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()


def assign(objects, material):
    for obj in objects:
        if obj.type != "MESH" or obj.data is None:
            continue
        obj.data.materials.clear()
        obj.data.materials.append(material)


# The game reads the region layout from the vertex colour that the GLB calls
# `Region`; the Blender glTF importer names the same attribute `Color`.
REGION_ATTRIBUTES = ("Region", "Color")


def is_skin(obj):
    if obj.type != "MESH" or obj.data is None:
        return False
    for name in REGION_ATTRIBUTES:
        if obj.data.color_attributes.get(name) is not None:
            return True
    return False


def reskin(armature, objects):
    """Moves a skinned piece from its own rig onto the body rig, as the game does.

    Every wardrobe GLB carries the MPFB armature of the body it was fitted to.
    The game keeps the body GLB and throws the other rigs away, so the renderer
    evaluates `body_bone_rest * own_bone_bind_inverse` on each vertex. Swapping
    a Blender armature modifier does not do that: the modifier only moves a
    vertex away from its own rest pose, so a garment fitted to the normal body
    would stay at the normal-body height. This function computes the same sum
    the game does and writes the result into the mesh, so the render shows the
    fit the player sees.
    """
    meshes = [obj for obj in objects if obj.type == "MESH"]
    armatures = [obj for obj in objects if obj.type == "ARMATURE"]
    for obj in meshes:
        source = None
        for modifier in obj.modifiers:
            if modifier.type == "ARMATURE" and modifier.object is not None:
                source = modifier.object
        weights = _vertex_weights(obj)
        if source is None or not weights:
            continue
        deform = _deform_matrices(source, armature)
        matrix = obj.matrix_world.copy()
        points = []
        for vertex in obj.data.vertices:
            rest = matrix @ vertex.co
            total = Vector((0.0, 0.0, 0.0))
            for name, weight in weights.get(vertex.index, []):
                total += (deform[name] @ rest) * weight
            points.append(total)
        for vertex, point in zip(obj.data.vertices, points):
            vertex.co = point
        obj.matrix_world = Matrix.Identity(4)
        for modifier in list(obj.modifiers):
            if modifier.type == "ARMATURE":
                obj.modifiers.remove(modifier)
        obj.parent = None
    for rig in armatures:
        bpy.data.objects.remove(rig, do_unlink=True)
    return meshes


def _vertex_weights(obj):
    names = [group.name for group in obj.vertex_groups]
    out = {}
    for vertex in obj.data.vertices:
        pairs = [
            (names[entry.group], entry.weight)
            for entry in vertex.groups
            if entry.weight > 0.0 and entry.group < len(names)
        ]
        if pairs:
            out[vertex.index] = pairs
    return out


def _deform_matrices(source, target):
    """World-space matrix per bone name: target rest times source bind inverse."""
    out = {}
    for bone in source.data.bones:
        other = target.data.bones.get(bone.name)
        if other is None:
            continue
        out[bone.name] = (
            target.matrix_world @ other.matrix_local @ bone.matrix_local.inverted()
        ) @ source.matrix_world.inverted()
    return out


def buried_share(pieces, body):
    """Share of garment vertices that sit inside the body surface.

    A buried vertex means the skin draws over the cloth: a sleeve that is
    smaller than the arm, or a shirt hem under the hips. The game cannot show
    it in a test, so the render counts it.
    """
    depsgraph = bpy.context.evaluated_depsgraph_get()
    tree = BVHTree.FromObject(body, depsgraph)
    total = 0
    buried = 0
    for obj in pieces:
        if obj.type != "MESH" or obj.data is None:
            continue
        for vertex in obj.data.vertices:
            point = obj.matrix_world @ vertex.co
            location, normal, _index, _dist = tree.find_nearest(point)
            if location is None:
                continue
            total += 1
            if (point - location).dot(normal) < -0.003:
                buried += 1
    return 0.0 if total == 0 else float(buried) / float(total)


def build_look(look):
    reset()
    body_objects = import_glb(look.get("body", BODY))
    armature = next((obj for obj in body_objects if obj.type == "ARMATURE"), None)
    skin = [obj for obj in body_objects if is_skin(obj)]
    skin_material = tinted_material(
        "skin", os.path.join(BODY_DIR, look.get("body_skin", BODY_SKIN)), SKIN_TINT, 0.62
    )
    assign(skin, skin_material)
    pieces = []
    for name, fabric, tint in look["pieces"]:
        worn = import_glb(name)
        if armature is not None:
            worn = reskin(armature, worn)
        assign(worn, fabric_material(fabric, tint))
        pieces.extend(obj for obj in worn if obj.type == "MESH")
    body = bpy.context.scene.objects.get(look.get("body_name", BODY_NAME))
    if body is not None:
        print("BURIED %.3f" % buried_share(pieces, body))
    for obj in skin:
        hide_regions(obj, look.get("covers", []))
    hair_objects = import_glb(look.get("hair", HAIR))
    if armature is not None:
        hair_objects = reskin(armature, hair_objects)
    assign(hair_objects, hair_material())


def bounds():
    low = Vector((1e9, 1e9, 1e9))
    high = Vector((-1e9, -1e9, -1e9))
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        # The glTF importer adds a hidden bone display shape; hide it so it
        # does not stretch the framing or appear in the render.
        if "icosphere" in obj.name.lower():
            obj.hide_render = True
            obj.hide_viewport = True
            continue
        for corner in obj.bound_box:
            point = obj.matrix_world @ Vector(corner)
            low = Vector((min(low.x, point.x), min(low.y, point.y), min(low.z, point.z)))
            high = Vector((max(high.x, point.x), max(high.y, point.y), max(high.z, point.z)))
    return low, high


def studio(low, high):
    world = bpy.data.worlds.new("Studio")
    world.use_nodes = True
    background = world.node_tree.nodes["Background"]
    background.inputs["Color"].default_value = (0.05, 0.055, 0.065, 1.0)
    background.inputs["Strength"].default_value = 1.0
    bpy.context.scene.world = world
    centre = (low + high) * 0.5
    height = max(high.z - low.z, 0.1)
    bpy.ops.object.light_add(
        type="AREA", location=(centre.x - 2.2, centre.y - 2.4, centre.z + height)
    )
    key = bpy.context.object
    key.data.energy = 320.0
    key.data.size = 3.0
    key.rotation_euler = (math.radians(60.0), 0.0, math.radians(-40.0))
    bpy.ops.object.light_add(
        type="AREA", location=(centre.x + 2.4, centre.y + 1.6, centre.z + height * 0.8)
    )
    rim = bpy.context.object
    rim.data.energy = 150.0
    rim.data.size = 3.0
    rim.rotation_euler = (math.radians(70.0), 0.0, math.radians(140.0))
    bpy.ops.object.camera_add()
    return bpy.context.object, centre, height


def aim(camera, position, target):
    camera.location = position
    direction = target - camera.location
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def render(camera, centre, height, view, size, samples):
    scene = bpy.context.scene
    if view == "face":
        target = Vector((centre.x, centre.y, centre.z + height * 0.38))
        aim(
            camera,
            Vector((target.x + 0.05, target.y - height * 0.36, target.z + 0.02)),
            target,
        )
        camera.data.lens = 85.0
    else:
        angle = math.radians(FULL_VIEWS[view])
        distance = height * 1.55 + 1.2
        position = Vector(
            (
                centre.x + math.sin(angle) * distance,
                centre.y - math.cos(angle) * distance,
                centre.z + height * 0.18,
            )
        )
        aim(camera, position, Vector(centre))
        camera.data.lens = 55.0
    scene.camera = camera
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    # Standard, not AgX: the point is to see the tint on the map, not a grade.
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = size
    scene.render.resolution_y = size
    scene.render.film_transparent = False
    return scene


def main():
    out_dir, size, samples, wanted = parse_args()
    for name in wanted:
        look = LOOKS.get(name)
        if look is None:
            raise SystemExit("unknown look " + name)
        build_look(look)
        low, high = bounds()
        camera, centre, height = studio(low, high)
        folder = os.path.join(out_dir, name)
        os.makedirs(folder, exist_ok=True)
        for view in look["views"]:
            scene = render(camera, centre, height, view, size, samples)
            scene.render.filepath = os.path.join(folder, view + ".png")
            bpy.ops.render.render(write_still=True)
            print("RENDER", scene.render.filepath)
        print("BOUNDS", name, [round(v, 3) for v in low], [round(v, 3) for v in high])


main()
