"""Render an exported GLB again in Blender, to see what the game sees.

The GLB is imported into an empty scene and lit with the same small studio as
`render_character.py`. Six views go into the output folder, so the face, the
silhouette and the skin can be compared with the Blender source renders.

    blender -b --python tools/blender/render_glb_roundtrip.py -- \
        assets/characters/hero/hero_high.glb docs/renders/hero_roundtrip
"""

import math
import os
import sys

import bpy
from mathutils import Vector

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SIZE = 900
SAMPLES = 24

VIEWS = [
    ("front", 180.0, 2.2, 0.0),
    ("side", 90.0, 2.2, 0.0),
    ("back", 0.0, 2.2, 0.0),
    ("three_quarter", 145.0, 2.2, 0.0),
    ("face", 165.0, 0.0, 0.0),
    ("body", 160.0, 0.0, 0.0),
]


def parse_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    if len(argv) < 2:
        raise SystemExit("usage: render_glb_roundtrip.py -- <glb> <out_dir>")
    glb = argv[0] if os.path.isabs(argv[0]) else os.path.join(REPO, argv[0])
    out_dir = argv[1] if os.path.isabs(argv[1]) else os.path.join(REPO, argv[1])
    return glb, out_dir


def character_bounds():
    low = Vector((1e9, 1e9, 1e9))
    high = Vector((-1e9, -1e9, -1e9))
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH" or obj.hide_render:
            continue
        for corner in obj.bound_box:
            point = obj.matrix_world @ Vector(corner)
            low = Vector((min(low.x, point.x), min(low.y, point.y), min(low.z, point.z)))
            high = Vector((max(high.x, point.x), max(high.y, point.y), max(high.z, point.z)))
    return low, high


def add_studio(low, high):
    world = bpy.data.worlds.new("Studio")
    world.use_nodes = True
    background = world.node_tree.nodes["Background"]
    background.inputs["Color"].default_value = (0.035, 0.038, 0.045, 1.0)
    background.inputs["Strength"].default_value = 1.0
    bpy.context.scene.world = world
    height = high.z - low.z
    center = Vector(((low.x + high.x) / 2, (low.y + high.y) / 2, low.z + height / 2))

    def area(name, offset, energy, size):
        data = bpy.data.lights.new(name, "AREA")
        data.energy = energy
        data.size = size
        data.color = (1.0, 0.97, 0.94)
        light = bpy.data.objects.new(name, data)
        light.location = center + Vector(offset) * height
        bpy.context.scene.collection.objects.link(light)
        light.rotation_euler = (center - light.location).to_track_quat("-Z", "Y").to_euler()

    area("Key", Vector((-1.1, -1.6, 0.9)), 150.0 * height * height, 1.4 * height)
    area("Fill", Vector((1.6, -1.0, 0.2)), 60.0 * height * height, 1.8 * height)
    area("Rim", Vector((0.2, 1.9, 1.1)), 120.0 * height * height, 1.2 * height)
    return center


def add_camera(center):
    data = bpy.data.cameras.new("Camera")
    data.lens = 65.0
    camera = bpy.data.objects.new("Camera", data)
    bpy.context.scene.collection.objects.link(camera)
    bpy.context.scene.camera = camera
    target = bpy.data.objects.new("Aim", None)
    target.location = center
    bpy.context.scene.collection.objects.link(target)
    constraint = camera.constraints.new("TRACK_TO")
    constraint.target = target
    constraint.track_axis = "TRACK_NEGATIVE_Z"
    constraint.up_axis = "UP_Y"
    return camera, target


def head_center(low, high):
    for obj in bpy.context.scene.objects:
        if obj.type == "ARMATURE":
            bone = obj.data.bones.get("head") or obj.data.bones.get("DEF-head")
            if bone is not None:
                point = obj.matrix_world @ bone.head_local
                return Vector((point.x, point.y, point.z + (high.z - low.z) * 0.045))
    return Vector(((low.x + high.x) / 2, (low.y + high.y) / 2, high.z - (high.z - low.z) * 0.09))


def aim(camera, target, low, high, angle, distance, height_shift):
    center = Vector(target.location)
    height = high.z - low.z
    center.z += height * height_shift
    radius = height * distance
    radians = math.radians(angle + 90.0)
    camera.location = Vector(
        (
            center.x + radius * math.cos(radians),
            center.y + radius * math.sin(radians),
            center.z + height * 0.06,
        )
    )
    target.location = center


def main():
    glb, out_dir = parse_args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb)
    for obj in bpy.context.scene.objects:
        if obj.type == "ARMATURE":
            obj.hide_render = True
    print("IMPORTED objects:", [(obj.name, obj.type) for obj in bpy.context.scene.objects])
    low, high = character_bounds()
    print("BOUNDS low=%s high=%s" % (tuple(low), tuple(high)))
    center = add_studio(low, high)
    camera, target = add_camera(center)
    head = head_center(low, high)
    hips = Vector((head.x, head.y, low.z + (high.z - low.z) * 0.55))
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = True
    scene.render.film_transparent = False
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    os.makedirs(out_dir, exist_ok=True)
    for name, angle, distance, shift in VIEWS:
        if name == "face":
            target.location = head
            aim(camera, target, low, high, angle, 0.42, 0.02)
            scene.render.resolution_x = SIZE
            scene.render.resolution_y = SIZE
            camera.data.lens = 85.0
        elif name == "body":
            target.location = hips
            aim(camera, target, low, high, angle, 0.62, 0.0)
            scene.render.resolution_x = SIZE
            scene.render.resolution_y = SIZE
            camera.data.lens = 85.0
        else:
            aim(camera, target, low, high, angle, distance, shift)
            scene.render.resolution_x = SIZE
            scene.render.resolution_y = int(SIZE * 1.4)
            camera.data.lens = 65.0
        scene.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
        print("RENDERED", scene.render.filepath)


main()
