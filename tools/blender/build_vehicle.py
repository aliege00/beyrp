"""Build one game-ready vehicle from a raw model, with LODs and a report.

    blender -b --python tools/blender/build_vehicle.py -- vehicles/sedan_compact.json

The raw model stays in `assets/vehicles/raw/` (gitignored). This script never
models a car from primitives: it splits the raw mesh into named parts, gives
the parts game materials, and decimates the result into three LODs.

Part contract (name matching is case-insensitive, on the object name):

| Role | Name must contain | Extra rule |
|---|---|---|
| wheel | `wheel` | not `steer` |
| glass | `glass`, `window`, `windshield` | |
| door | `door` | |
| light (front) | `light`, `lamp` | and `front` or `head` |
| light (rear) | `light`, `lamp` | and `rear` or `tail` or `stop` |
| interior | `interior`, `seat`, `steer`, `dash` | |
| body | anything else | |

A part that is not in the raw model is reported as missing, never invented.
The Kenney Car Kit fallback has one atlas for body, windows and lights, so it
reports glass, interior, doors and lights as missing.

Output in `assets/vehicles/<name>/`:

    <name>_lod0.glb   full parts, glass see-through, interior present
    <name>_lod1.glb   no interior, dark opaque glass
    <name>_lod2.glb   no interior, dark opaque glass, smallest mesh
    report.json       triangle counts, materials, wheel pivots, collision box

Orientation: the script turns the car so that its nose points to Blender +Y.
The glTF exporter maps that to -Z, which is forward in Godot. Wheels are named
WheelFL / WheelFR / WheelRL / WheelRR and every wheel origin sits at the centre
of its own bounding box, so a script can spin and steer the node directly.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BUDGETS = {"lod0": 15000, "lod1": 6000, "lod2": 2000}
# LOD1 and LOD2 are also reduced in relation to LOD0, so a small model still
# gets a real drop even when it is already under the budget.
SHARE = {"lod1": 0.5, "lod2": 0.2}


def log(message):
    print("VEHICLE", message)


def parse_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    if not argv:
        raise SystemExit("usage: build_vehicle.py -- vehicles/<name>.json")
    return argv[0]


def load_definition(path):
    with open(path, "r", encoding="utf-8") as handle:
        return json.load(handle)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_source(path):
    lower = path.lower()
    if lower.endswith((".glb", ".gltf")):
        bpy.ops.import_scene.gltf(filepath=path)
    elif lower.endswith(".fbx"):
        bpy.ops.import_scene.fbx(filepath=path)
    elif lower.endswith(".obj"):
        bpy.ops.import_scene.obj(filepath=path)
    else:
        raise SystemExit("unsupported source format: " + path)
    for obj in list(bpy.data.objects):
        if obj.type == "EMPTY":
            bpy.data.objects.remove(obj, do_unlink=True)


def meshes():
    return [obj for obj in bpy.data.objects if obj.type == "MESH"]


def triangles(obj):
    return sum(max(len(poly.vertices) - 2, 0) for poly in obj.data.polygons)


def has_any(name, patterns):
    return any(pattern in name for pattern in patterns)


def classify(obj, definition):
    name = obj.name.lower()
    materials = " ".join(slot.material.name.lower() for slot in obj.material_slots if slot.material)
    haystack = name + " " + materials
    patterns = definition["patterns"]
    if has_any(name, patterns["steering"]) or has_any(haystack, patterns["interior"]):
        return "interior"
    if has_any(haystack, patterns["wheel"]):
        return "wheel"
    if has_any(haystack, patterns["glass"]):
        return "glass"
    if has_any(haystack, patterns["door"]):
        return "door"
    if has_any(haystack, patterns["light"]):
        if has_any(haystack, patterns["light_front"]):
            return "light_front"
        if has_any(haystack, patterns["light_rear"]):
            return "light_rear"
        return "light_front"
    return "body"


def face_forward():
    """Turns the car so its nose points to +Y (Godot -Z after export)."""
    turn = Matrix.Rotation(math.pi, 4, "Z")
    for obj in meshes():
        obj.matrix_world = turn @ obj.matrix_world


def set_origin_to_bounds(obj):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY", center="BOUNDS")
    obj.select_set(False)


def world_center(obj):
    corners = [obj.matrix_world @ Vector(corner) for corner in obj.bound_box]
    return sum(corners, Vector()) / 8.0


def name_wheels(wheels):
    if not wheels:
        return
    centers = {obj.name: world_center(obj) for obj in wheels}
    center_y = sum(point.y for point in centers.values()) / len(centers)
    center_x = sum(point.x for point in centers.values()) / len(centers)
    for obj in wheels:
        point = centers[obj.name]
        front = "F" if point.y > center_y else "R"
        side = "R" if point.x > center_x else "L"
        obj.name = "Wheel" + front + side


def ensure_material(name):
    material = bpy.data.materials.get(name)
    if material:
        return material
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    return material


def principled(material):
    return material.node_tree.nodes.get("Principled BSDF")


def make_paint(source_material, paint_color):
    """Keeps the raw texture when there is one, so the model keeps its detail."""
    if source_material is None:
        material = ensure_material("paint")
        node = principled(material)
        node.inputs["Base Color"].default_value = (*paint_color, 1.0)
        node.inputs["Metallic"].default_value = 0.35
        node.inputs["Roughness"].default_value = 0.3
        material["paint_uses_atlas"] = False
        return material
    source_material.name = "paint"
    uses_texture = any(node.type == "TEX_IMAGE" for node in source_material.node_tree.nodes)
    source_material["paint_uses_atlas"] = uses_texture
    source_material["paint_color"] = paint_color
    node = principled(source_material)
    if node and not uses_texture:
        node.inputs["Base Color"].default_value = (*paint_color, 1.0)
        node.inputs["Metallic"].default_value = 0.35
        node.inputs["Roughness"].default_value = 0.3
    return source_material


def make_glass(opaque):
    material = ensure_material("glass_opaque" if opaque else "glass")
    node = principled(material)
    node.inputs["Base Color"].default_value = (0.12, 0.14, 0.16, 1.0)
    node.inputs["Roughness"].default_value = 0.12 if not opaque else 0.4
    node.inputs["Metallic"].default_value = 0.0
    if opaque:
        material.blend_method = "OPAQUE"
    else:
        node.inputs["Base Color"].default_value = (0.45, 0.55, 0.6, 1.0)
        node.inputs["Alpha"].default_value = 0.35
        material.blend_method = "BLEND"
        material.show_transparent_back = False
    return material


def make_emissive():
    material = ensure_material("lights")
    node = principled(material)
    node.inputs["Base Color"].default_value = (1.0, 0.95, 0.82, 1.0)
    node.inputs["Roughness"].default_value = 0.2
    node.inputs["Emission Color"].default_value = (1.0, 0.93, 0.75, 1.0)
    node.inputs["Emission Strength"].default_value = 3.0
    return material


def make_interior():
    material = ensure_material("interior")
    node = principled(material)
    node.inputs["Base Color"].default_value = (0.09, 0.09, 0.1, 1.0)
    node.inputs["Roughness"].default_value = 0.85
    return material


def assign(obj, material):
    obj.data.materials.clear()
    obj.data.materials.append(material)


def build_parts(definition):
    groups = {
        "body": [],
        "wheel": [],
        "glass": [],
        "door": [],
        "light_front": [],
        "light_rear": [],
        "interior": [],
    }
    for obj in meshes():
        groups[classify(obj, definition)].append(obj)
    for wheel in groups["wheel"]:
        set_origin_to_bounds(wheel)
    name_wheels(groups["wheel"])
    return groups


def material_report():
    return sorted(material.name for material in bpy.data.materials if material.users > 0)


def join_parts(groups):
    """One object per role keeps the node count low and the GLB readable."""
    joined = {}
    for role, objects in groups.items():
        if not objects:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        if len(objects) > 1 and role != "wheel":
            bpy.ops.object.join()
        target = bpy.context.view_layer.objects.active
        target.name = {
            "body": "Body",
            "glass": "Glass",
            "door": "Doors",
            "light_front": "LightsFront",
            "light_rear": "LightsRear",
            "interior": "Interior",
        }.get(role, target.name)
        joined[role] = target if role != "wheel" else objects
        bpy.ops.object.select_all(action="DESELECT")
    return joined


def decimate(objects, ratio):
    if ratio >= 0.999:
        return
    for obj in objects:
        bpy.context.view_layer.objects.active = obj
        modifier = obj.modifiers.new("lod", "DECIMATE")
        modifier.ratio = ratio
        bpy.ops.object.modifier_apply(modifier=modifier.name)


def apply_materials(groups, paint_color, opaque_glass):
    body = groups["body"]
    source = None
    if body and body[0].material_slots:
        source = body[0].material_slots[0].material
    paint = make_paint(source, paint_color)
    for obj in body + groups["door"] + groups["wheel"]:
        assign(obj, paint)
    if groups["glass"]:
        glass = make_glass(opaque_glass)
        for obj in groups["glass"]:
            assign(obj, glass)
    if groups["light_front"] or groups["light_rear"]:
        lights = make_emissive()
        for obj in groups["light_front"] + groups["light_rear"]:
            assign(obj, lights)
    if groups["interior"]:
        interior = make_interior()
        for obj in groups["interior"]:
            assign(obj, interior)


def bounds():
    low = Vector((1e9, 1e9, 1e9))
    high = Vector((-1e9, -1e9, -1e9))
    for obj in meshes():
        for corner in obj.bound_box:
            point = obj.matrix_world @ Vector(corner)
            low = Vector((min(low.x, point.x), min(low.y, point.y), min(low.z, point.z)))
            high = Vector((max(high.x, point.x), max(high.y, point.y), max(high.z, point.z)))
    return low, high


def wheel_report(groups):
    report = []
    for obj in groups["wheel"]:
        center = world_center(obj)
        origin = obj.matrix_world.translation
        size = obj.dimensions
        report.append(
            {
                "name": obj.name,
                "pivot": [round(value, 4) for value in origin],
                "pivot_error_m": round((origin - center).length, 5),
                "radius_m": round(max(size.y, size.z) / 2.0, 4),
                "triangles": triangles(obj),
            }
        )
    return sorted(report, key=lambda item: item["name"])


def export_lod(lod_name, path):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes():
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_cameras=False,
        export_lights=False,
    )
    bpy.ops.object.select_all(action="DESELECT")
    total = sum(triangles(obj) for obj in meshes())
    log("%s triangles=%d materials=%s" % (lod_name, total, material_report()))
    return total


def build_lod(definition, lod_name, out_path):
    reset_scene()
    import_source(definition["source"])
    face_forward()
    groups = build_parts(definition)
    lod_index = int(lod_name[-1])
    opaque_glass = lod_index > 0
    if lod_index > 0:
        for obj in groups["interior"]:
            bpy.data.objects.remove(obj, do_unlink=True)
        groups["interior"] = []
    apply_materials(groups, definition["paint_color"], opaque_glass)
    joined = join_parts(groups)

    all_meshes = meshes()
    total = sum(triangles(obj) for obj in all_meshes)
    ratio = min(1.0, BUDGETS[lod_name] / float(max(total, 1)))
    if lod_name in SHARE:
        ratio = min(ratio, SHARE[lod_name])
    decimate(all_meshes, ratio)

    wheels = wheel_report(groups)
    low, high = bounds()
    total = export_lod(lod_name, out_path)
    return {
        "triangles": total,
        "budget": BUDGETS[lod_name],
        "decimate_ratio": round(ratio, 3),
        "materials": material_report(),
        "wheels": wheels,
        "bounds_min": [round(value, 3) for value in low],
        "bounds_max": [round(value, 3) for value in high],
        "size": [round(value, 3) for value in (high - low)],
    }


def main():
    definition_path = parse_args()
    if not os.path.isabs(definition_path):
        definition_path = os.path.join(REPO, definition_path)
    definition = load_definition(definition_path)
    if not os.path.isabs(definition["source"]):
        definition["source"] = os.path.join(REPO, definition["source"])
    out_dir = os.path.join(REPO, definition["out_dir"])
    os.makedirs(out_dir, exist_ok=True)

    # One pass just to count the parts and the triangles of the raw model.
    reset_scene()
    import_source(definition["source"])
    face_forward()
    raw_groups = build_parts(definition)
    raw_total = sum(triangles(obj) for obj in meshes())
    missing = [
        role
        for role in ("glass", "door", "light_front", "light_rear", "interior")
        if not raw_groups[role]
    ]
    log("raw triangles=%d missing=%s" % (raw_total, missing))
    part_names = {role: sorted(obj.name for obj in objects) for role, objects in raw_groups.items()}

    report = {
        "name": definition["name"],
        "source": os.path.relpath(definition["source"], REPO),
        "generated_by": "tools/blender/build_vehicle.py",
        "raw_triangles": raw_total,
        "parts": part_names,
        "missing_parts": missing,
        "paint_color": definition["paint_color"],
        "budgets": BUDGETS,
        "lods": {},
    }
    for lod_name in ("lod0", "lod1", "lod2"):
        out_path = os.path.join(out_dir, "%s_%s.glb" % (definition["name"], lod_name))
        report["lods"][lod_name] = build_lod(definition, lod_name, out_path)
        if lod_name == "lod0":
            low, high = bounds()
            size = high - low
            report["collision_box"] = [round(size.x, 3), round(max(size.z, 1.0), 3), round(size.y, 3)]
            report["ground_offset"] = round(-low.z, 3)

    with open(os.path.join(out_dir, "report.json"), "w", encoding="utf-8") as handle:
        json.dump(report, handle, indent=2)
        handle.write("\n")
    log("wrote %s" % os.path.join(out_dir, "report.json"))


main()
