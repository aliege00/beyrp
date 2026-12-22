"""Render a character from its .blend with Cycles on the CPU.

The renders are the only check a human can make without opening Godot. Six
views are written so the face, the silhouette and the muscle read can all be
judged:

    blender -b --python tools/blender/render_character.py -- \
        assets/characters/hero/hero.blend docs/renders/hero

Low samples on purpose: this runs on a CPU with no GPU, and the images are for
judging shape, not for a portfolio.
"""

import math
import os
import sys

import bpy
from mathutils import Vector

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DEFAULT_SIZE = 900
DEFAULT_SAMPLES = 24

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
        raise SystemExit("usage: render_character.py -- <blend> <out_dir> [size] [samples]")
    blend = argv[0] if os.path.isabs(argv[0]) else os.path.join(REPO, argv[0])
    out_dir = argv[1] if os.path.isabs(argv[1]) else os.path.join(REPO, argv[1])
    size = int(argv[2]) if len(argv) > 2 else DEFAULT_SIZE
    samples = int(argv[3]) if len(argv) > 3 else DEFAULT_SAMPLES
    wanted = argv[4].split(",") if len(argv) > 4 else []
    return blend, out_dir, size, samples, wanted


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
        direction = center - light.location
        light.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        return light

    area("Key", Vector((-1.1, -1.6, 0.9)), 420.0 * height * height, 1.4 * height)
    area("Fill", Vector((1.6, -1.0, 0.2)), 160.0 * height * height, 1.8 * height)
    area("Rim", Vector((0.2, 1.9, 1.1)), 320.0 * height * height, 1.2 * height)
    return center


def add_camera(center, low, high):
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
        if obj.type == "ARMATURE" and obj.data.bones.get("head"):
            bone = obj.data.bones["head"]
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


def render_views(out_dir, size, samples, wanted):
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x = size
    scene.render.resolution_y = int(size * 1.4)
    scene.render.film_transparent = False
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"

    low, high = character_bounds()
    center = add_studio(low, high)
    camera, target = add_camera(center, low, high)

    head = head_center(low, high)
    hips = Vector((head.x, head.y, low.z + (high.z - low.z) * 0.55))
    for name, angle, distance, shift in VIEWS:
        if wanted and name not in wanted:
            continue
        if name == "face":
            target.location = head
            aim(camera, target, low, high, angle, 0.42, 0.02)
        elif name == "body":
            target.location = hips
            aim(camera, target, low, high, angle, 0.62, 0.0)
        else:
            aim(camera, target, low, high, angle, distance, shift)
        if name in ("face", "body"):
            scene.render.resolution_y = size
            camera.data.lens = 85.0
        else:
            scene.render.resolution_y = int(size * 1.4)
            camera.data.lens = 65.0
        scene.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
        print("RENDERED", scene.render.filepath)


def main():
    blend, out_dir, size, samples, wanted = parse_args()
    bpy.ops.wm.open_mainfile(filepath=blend)
    for obj in bpy.context.scene.objects:
        if obj.type == "ARMATURE":
            obj.hide_render = True
        if obj.type == "LIGHT" or obj.type == "CAMERA":
            bpy.data.objects.remove(obj, do_unlink=True)
    render_views(out_dir, size, samples, wanted)


main()
