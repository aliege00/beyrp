"""Render the wardrobe files in Blender, to see what the game sees.

Each call takes one or more GLBs that belong to one look. They are imported
into an empty scene at the same origin; every file is in the same A-pose rest,
so a garment lies over the body without a rig merge. That is enough to judge
the fit, the hems and the colours of the material.

    blender -b --python tools/blender/render_wardrobe.py -- \
        docs/renders/wardrobe/dressed_male 700 12 \
        assets/characters/wardrobe/body_male_athletic_game.glb \
        assets/characters/wardrobe/tee_male.glb \
        assets/characters/wardrobe/pants_male.glb \
        assets/characters/wardrobe/shoes_sport_male.glb

The GLBs carry a grey cloth material on purpose (the game tints it), so these
renders show the shape and the fabric, not the final colour.
"""

import math
import os
import sys

import bpy
from mathutils import Vector

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
VIEWS = [("front", 180.0, 1.0), ("three_quarter", 145.0, 1.0), ("side", 88.0, 1.0)]


def parse_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    if len(argv) < 4:
        raise SystemExit("usage: render_wardrobe.py -- <out_dir> <size> <samples> <glb...>")
    out_dir = argv[0] if os.path.isabs(argv[0]) else os.path.join(REPO, argv[0])
    size = int(argv[1])
    samples = int(argv[2])
    files = [item if os.path.isabs(item) else os.path.join(REPO, item) for item in argv[3:]]
    return out_dir, size, samples, files


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_glb(path):
    bpy.ops.import_scene.gltf(filepath=path)


def clay():
    """A neutral studio clay, so the fit is judged, not a broken vertex-colour.

    The body carries the `Region` colour layer that the game shader reads. The
    glTF material multiplies it, so an import without the game shader looks
    almost black. This render is about shape and hems, so the material is
    replaced by two clays: warm for the skin, light grey for the clothes.
    """
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        is_skin = bool(obj.data.color_attributes) and obj.data.color_attributes.get("Region")
        colour = (0.62, 0.47, 0.37, 1.0) if is_skin else (0.78, 0.78, 0.76, 1.0)
        material = bpy.data.materials.new("Clay_" + obj.name)
        material.use_nodes = True
        shader = material.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value = colour
        shader.inputs["Roughness"].default_value = 0.75
        obj.data.materials.clear()
        obj.data.materials.append(material)


def bounds():
    low = Vector((1e9, 1e9, 1e9))
    high = Vector((-1e9, -1e9, -1e9))
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        # The glTF importer adds a hidden `Icosphere` as a bone display shape;
        # it is not in the GLB and must not stretch the framing.
        if "icosphere" in obj.name.lower() or obj.hide_render:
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
    bpy.ops.object.light_add(type="AREA", location=(centre.x - 2.2, centre.y - 2.4, centre.z + height))
    key = bpy.context.object
    key.data.energy = 900.0
    key.data.size = 3.0
    key.rotation_euler = (math.radians(60.0), 0.0, math.radians(-40.0))
    bpy.ops.object.light_add(type="AREA", location=(centre.x + 2.4, centre.y + 1.6, centre.z + height * 0.8))
    rim = bpy.context.object
    rim.data.energy = 420.0
    rim.data.size = 3.0
    rim.rotation_euler = (math.radians(70.0), 0.0, math.radians(140.0))
    bpy.ops.object.camera_add()
    return bpy.context.object, centre, height


def render_view(camera, centre, height, angle, distance, size, samples):
    radians = math.radians(angle)
    camera.location = (
        centre.x + math.sin(radians) * distance,
        centre.y - math.cos(radians) * distance,
        centre.z + height * 0.18,
    )
    target = Vector((centre.x, centre.y, centre.z))
    direction = target - camera.location
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    camera.data.lens = 55.0
    scene = bpy.context.scene
    scene.camera = camera
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.render.resolution_x = size
    scene.render.resolution_y = size
    scene.render.film_transparent = False
    return scene


def main():
    out_dir, size, samples, files = parse_args()
    os.makedirs(out_dir, exist_ok=True)
    reset()
    for path in files:
        import_glb(path)
    clay()
    low, high = bounds()
    camera, centre, height = studio(low, high)
    height = max(high.z - low.z, 0.1)
    distance = height * 1.55 + 1.2
    for name, angle, factor in VIEWS:
        scene = render_view(camera, centre, height, angle, distance * factor, size, samples)
        scene.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
        print("RENDER", os.path.join(out_dir, name + ".png"))
    print("BOUNDS", [round(v, 3) for v in low], [round(v, 3) for v in high])


main()
