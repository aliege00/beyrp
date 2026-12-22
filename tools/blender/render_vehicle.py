"""Render a vehicle GLB with Cycles on the CPU.

    blender -b --python tools/blender/render_vehicle.py -- \
        assets/vehicles/sedan_compact/sedan_compact_lod0.glb docs/renders/vehicles/sedan_compact 900 24

Five views are written: front, rear, side, three_quarter and detail. The
renders are the only way to judge the model on a machine without Godot or a
GPU. Aliases: pass `lod2` as the fourth argument to render another LOD into the
same folder with a suffix.
"""

import math
import os
import sys

import bpy
from mathutils import Vector

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
VIEWS = [
    ("front", 90.0, 2.1),
    ("rear", 270.0, 2.1),
    ("side", 0.0, 2.1),
    ("three_quarter", 55.0, 2.0),
    ("detail", 35.0, 1.15),
]


def parse_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    if len(argv) < 2:
        raise SystemExit("usage: render_vehicle.py -- <glb> <out_dir> [size] [samples] [suffix]")
    glb = argv[0] if os.path.isabs(argv[0]) else os.path.join(REPO, argv[0])
    out_dir = argv[1] if os.path.isabs(argv[1]) else os.path.join(REPO, argv[1])
    size = int(argv[2]) if len(argv) > 2 else 900
    samples = int(argv[3]) if len(argv) > 3 else 24
    suffix = argv[4] if len(argv) > 4 else ""
    return glb, out_dir, size, samples, suffix


def import_model(glb):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb)


def bounds():
    low = Vector((1e9, 1e9, 1e9))
    high = Vector((-1e9, -1e9, -1e9))
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        for corner in obj.bound_box:
            point = obj.matrix_world @ Vector(corner)
            low = Vector((min(low.x, point.x), min(low.y, point.y), min(low.z, point.z)))
            high = Vector((max(high.x, point.x), max(high.y, point.y), max(high.z, point.z)))
    return low, high


def add_ground(low, high):
    size = max(high.x - low.x, high.y - low.y) * 6.0
    mesh = bpy.data.meshes.new("Ground")
    mesh.from_pydata(
        [(-size, -size, low.z), (size, -size, low.z), (size, size, low.z), (-size, size, low.z)],
        [],
        [(0, 1, 2, 3)],
    )
    plane = bpy.data.objects.new("Ground", mesh)
    material = bpy.data.materials.new("GroundMat")
    material.use_nodes = True
    principled = material.node_tree.nodes["Principled BSDF"]
    principled.inputs["Base Color"].default_value = (0.19, 0.19, 0.2, 1.0)
    principled.inputs["Roughness"].default_value = 0.55
    mesh.materials.append(material)
    bpy.context.scene.collection.objects.link(plane)


def add_studio(low, high):
    world = bpy.data.worlds.new("Studio")
    world.use_nodes = True
    background = world.node_tree.nodes["Background"]
    background.inputs["Color"].default_value = (0.05, 0.055, 0.065, 1.0)
    background.inputs["Strength"].default_value = 1.0
    bpy.context.scene.world = world

    length = high.y - low.y
    center = Vector(((low.x + high.x) / 2, (low.y + high.y) / 2, low.z + length * 0.25))

    def area(name, offset, energy, size):
        data = bpy.data.lights.new(name, "AREA")
        data.energy = energy
        data.size = size
        data.color = (1.0, 0.97, 0.93)
        light = bpy.data.objects.new(name, data)
        light.location = center + Vector(offset) * length
        bpy.context.scene.collection.objects.link(light)
        direction = center - light.location
        light.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    area("Key", Vector((-1.3, 1.5, 1.4)), 60.0 * length * length, 1.6 * length)
    area("Fill", Vector((1.7, 0.4, 0.5)), 22.0 * length * length, 1.8 * length)
    area("Rim", Vector((0.2, -1.8, 1.2)), 45.0 * length * length, 1.4 * length)
    return center


def add_camera(center):
    data = bpy.data.cameras.new("Camera")
    data.lens = 55.0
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


def render_views(out_dir, size, samples, suffix):
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x = size
    scene.render.resolution_y = int(size * 0.75)
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"

    low, high = bounds()
    add_ground(low, high)
    center = add_studio(low, high)
    camera, target = add_camera(center)
    length = high.y - low.y
    mid_height = low.z + (high.z - low.z) * 0.45

    for name, angle, distance in VIEWS:
        target.location = Vector((0.0, (low.y + high.y) / 2, mid_height))
        if name == "detail":
            target.location = Vector((0.0, (low.y + high.y) * 0.3, mid_height + 0.1))
        radians = math.radians(angle)
        radius = length * distance
        camera.location = Vector(
            (
                center.x + radius * math.cos(radians),
                center.y + radius * math.sin(radians),
                mid_height + length * (0.18 if name == "detail" else 0.45),
            )
        )
        camera.data.lens = 85.0 if name == "detail" else 55.0
        file_name = name + ("_" + suffix if suffix else "") + ".png"
        scene.render.filepath = os.path.join(out_dir, file_name)
        bpy.ops.render.render(write_still=True)
        print("RENDERED", scene.render.filepath)


def main():
    glb, out_dir, size, samples, suffix = parse_args()
    import_model(glb)
    render_views(out_dir, size, samples, suffix)


main()
