"""Build one MPFB2 character from a JSON definition and export it for Godot.

Run with the Blender that has the MPFB extension installed:

    blender -b --python tools/blender/build_character.py -- characters/hero.json

The script never models a body from primitives. The whole body comes from the
MPFB base mesh, driven by the numbers in the JSON. It writes:

    assets/characters/<name>/<name>_high.glb   menu model, full geometry
    assets/characters/<name>/<name>_game.glb   game model, LOD0
    assets/characters/<name>/<name>_lod1.glb   game model, LOD1
    assets/characters/<name>/<name>_lod2.glb   game model, LOD2
    assets/characters/<name>/report.json       the numbers a human can check

The .blend project stays in the folder but is gitignored. Same JSON in, same
character out.
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.kdtree import KDTree

from bl_ext.user_default.mpfb.services.assetservice import AssetService
from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.locationservice import LocationService
from bl_ext.user_default.mpfb.services.materialservice import MaterialService
from bl_ext.user_default.mpfb.services.targetservice import TargetService

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TEXTURE_LIMIT = 1024
TINT_FACTORS = {}
LOD_TRIANGLES = {"lod0": 11500, "lod1": 4800, "lod2": 1450}


def log(message):
    print("BUILD", message)


def parse_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    if not argv:
        raise SystemExit("usage: build_character.py -- characters/hero.json")
    return argv[0]


def load_definition(path):
    with open(path, "r", encoding="utf-8") as handle:
        return json.load(handle)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def macro_dict(definition):
    macro = TargetService.get_default_macro_info_dict()
    for key, value in definition["macro"].items():
        if key == "race":
            for race, weight in value.items():
                macro["race"][race] = weight
        else:
            macro[key] = value
    return macro


def build_body(definition):
    reset_scene()
    HumanService.create_human(macro_detail_dict=macro_dict(definition), feet_on_ground=True)
    body = bpy.context.object
    body.name = definition["name"]
    body.data.name = definition["name"] + "_body"
    log("body verts=%d" % len(body.data.vertices))
    return body


def find_asset(name, subdir):
    path = AssetService.find_asset_absolute_path(name, subdir)
    if path is None:
        raise SystemExit("missing %s asset: %s" % (subdir, name))
    return path


def apply_skin(body, definition):
    HumanService.set_character_skin(find_asset(definition["skin"], "skins"), body, skin_type="GAMEENGINE")


def add_part(body, subdir, asset_name, asset_type, subdiv=0):
    return HumanService.add_mhclo_asset(
        find_asset(asset_name, subdir),
        body,
        asset_type=asset_type,
        subdiv_levels=subdiv,
        material_type="GAMEENGINE",
    )


def add_all_parts(body, definition):
    parts = {}
    for key, subdir, asset_type in (
        ("eyes", "eyes", "Eyes"),
        ("eyebrows", "eyebrows", "Eyebrows"),
        ("eyelashes", "eyelashes", "Eyelashes"),
        ("hair", "hair", "Hair"),
    ):
        if definition.get(key):
            parts[key] = add_part(body, subdir, definition[key], asset_type)
    if "hair" in parts:
        tint(parts["hair"], definition.get("hair_color"), definition.get("hair_tint_strength", 0.85))
        parts["hair"].location.y += definition.get("hair_offset_y", 0.0)
        parts["hair"].location.z += definition.get("hair_offset_z", 0.0)
        for slot in parts["hair"].material_slots:
            go_matte(slot.material, definition.get("hair_roughness", 0.95))
    if definition.get("skin_tint"):
        warm_body(body, definition["skin_tint"])
    return parts


def warm_body(body, strength):
    """Warms the skin a little, so the pale MPFB texture reads human."""
    for slot in body.material_slots:
        material = slot.material
        if material is None or not material.use_nodes:
            continue
        for node in material.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED" and node.inputs["Base Color"].links:
                mix = material.node_tree.nodes.new("ShaderNodeMixRGB")
                mix.blend_type = "MULTIPLY"
                mix.inputs["Fac"].default_value = strength
                mix.inputs["Color2"].default_value = (0.60, 0.40, 0.30, 1.0)
                source = node.inputs["Base Color"].links[0].from_socket
                material.node_tree.links.new(source, mix.inputs["Color1"])
                material.node_tree.links.new(mix.outputs["Color"], node.inputs["Base Color"])


def tint(obj, rgb, strength: float = 0.85):
    """Hair colour by multiplying the diffuse texture, so the texture stays shared."""
    color = rgb if rgb else [0.08, 0.06, 0.05]
    for slot in obj.material_slots:
        material = slot.material
        if material is None or not material.use_nodes:
            continue
        for node in material.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED" and node.inputs["Base Color"].links:
                mix = material.node_tree.nodes.new("ShaderNodeMixRGB")
                mix.blend_type = "MULTIPLY"
                mix.inputs["Fac"].default_value = strength
                mix.inputs["Color2"].default_value = (color[0], color[1], color[2], 1.0)
                source = node.inputs["Base Color"].links[0].from_socket
                material.node_tree.links.new(source, mix.inputs["Color1"])
                material.node_tree.links.new(mix.outputs["Color"], node.inputs["Base Color"])


def go_matte(material, roughness: float = 0.95):
    """Cuts the glossy maps of a hair material, so the crown stops shining."""
    if material is None or not material.use_nodes:
        return
    tree = material.node_tree
    for node in tree.nodes:
        if node.type != "BSDF_PRINCIPLED":
            continue
        for name, value in (
            ("Roughness", roughness),
            ("Specular IOR Level", 0.0),
            ("Metallic", 0.0),
            ("Coat Weight", 0.0),
            ("Sheen Weight", 0.0),
        ):
            if name not in node.inputs:
                continue
            socket = node.inputs[name]
            for link in list(socket.links):
                tree.links.remove(link)
            socket.default_value = value


def apply_targets(body, definition):
    """Extra sliders on top of the macros: chest, shoulder, arm, leg and jaw.

    Each target is loaded as a shape key with a weight and baked into the mesh
    later, so the JSON is the only thing that decides the shape.
    """
    applied = {}
    for fragment, weight in (definition.get("targets") or {}).items():
        path = find_target(fragment, folder=fragment.split("/")[0])
        if path is None:
            continue
        TargetService.load_target(body, path, weight=weight, name=fragment.replace("/", "_"))
        applied[fragment] = weight
    log("targets applied: %d" % len(applied))
    return applied


def add_rig(body, definition):
    rig = HumanService.add_builtin_rig(body, definition.get("rig", "game_engine"))
    if rig is None:
        raise SystemExit("could not add the rig")
    rig.name = body.name + "_rig"
    log("rig bones=%d" % len(rig.data.bones))
    return rig


def add_blink_shape_key(body, definition):
    """MPFB ships eye closure targets, so the blink is a real shape key."""
    if not definition.get("blink", False):
        return None
    keys = []
    for side in ("left", "right"):
        target = find_target("eye-%s-closure" % side)
        if target is None:
            log("no closure target for the %s eye" % side)
            continue
        name = "Blink" if not keys else "BlinkTmp"
        TargetService.load_target(body, target, weight=0.0, name=name)
        keys.append(name)
    blocks = body.data.shape_keys.key_blocks
    if len(keys) == 2 and keys[0] in blocks and keys[1] in blocks:
        blink, other = blocks[keys[0]], blocks[keys[1]]
        for index in range(len(blink.data)):
            blink.data[index].co = (blink.data[index].co + other.data[index].co) * 0.5
        body.shape_key_remove(other)
    return "Blink" if "Blink" in blocks else None


def find_target(fragment, race="caucasian", folder=None):
    for root in AssetService.get_available_data_roots():
        if folder:
            path = os.path.join(root, "targets", folder, os.path.basename(fragment) + ".target.gz")
            if os.path.isfile(path):
                return path
        path = os.path.join(root, "targets", "expression", "units", race, fragment + ".target.gz")
        if os.path.isfile(path):
            return path
    log("target not found: %s" % fragment)
    return None


def bbox_body(body):
    points = [body.matrix_world @ Vector(corner) for corner in body.bound_box]
    low = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    high = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    return low, high


def mesh_stats(obj):
    depsgraph = bpy.context.evaluated_depsgraph_get()
    evaluated = obj.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh()
    mesh.calc_loop_triangles()
    result = {"vertices": len(mesh.vertices), "triangles": len(mesh.loop_triangles)}
    evaluated.to_mesh_clear()
    return result


def group_bounds(obj, group_name, threshold=0.35):
    group = obj.vertex_groups.get(group_name)
    if group is None:
        return None
    lows = [1e9, 1e9, 1e9]
    highs = [-1e9, -1e9, -1e9]
    for vertex in obj.data.vertices:
        weight = 0.0
        for entry in vertex.groups:
            if entry.group == group.index:
                weight = entry.weight
                break
        if weight < threshold:
            continue
        point = obj.matrix_world @ vertex.co
        for axis in range(3):
            lows[axis] = min(lows[axis], point[axis])
            highs[axis] = max(highs[axis], point[axis])
    return lows, highs


def measure(body, rig, parts, definition):
    low, high = bbox_body(body)
    height = high.z - low.z
    head = group_bounds(body, "head")
    head_height = (head[1][2] - head[0][2]) if head else 0.0
    arms = [rig.data.bones.get(name) for name in ("upperarm_l", "upperarm_r")]
    shoulder_width = (
        abs(arms[0].head_local.x - arms[1].head_local.x)
        if all(arm is not None for arm in arms)
        else 0.0
    )
    hip = rig.data.bones.get("pelvis")
    leg = hip.head_local.z - low.z if hip is not None else 0.0
    objects = [body] + [part for part in parts.values() if part is not None]
    per_object = {obj.name: mesh_stats(obj) for obj in objects}
    triangles = sum(item["triangles"] for item in per_object.values())
    return {
        "name": definition["name"],
        "height_m": round(height, 3),
        "head_height_m": round(head_height, 3),
        "heads_tall": round(height / head_height, 2) if head_height else 0.0,
        "shoulder_width_m": round(shoulder_width, 3),
        "shoulder_to_height": round(shoulder_width / height, 3) if height else 0.0,
        "leg_to_height": round(leg / height, 3) if height else 0.0,
        "triangles": triangles,
        "objects": per_object,
        "materials": sorted(
            {slot.material.name for obj in objects for slot in obj.material_slots if slot.material}
        ),
        "bones": len(rig.data.bones),
        "blink": "Blink" if body.data.shape_keys and "Blink" in body.data.shape_keys.key_blocks else None,
        "textures": texture_info(objects),
        "parts": sorted(parts.keys()),
        "budget": {"high": 30000, "lod0": 12000, "lod1": 5000, "lod2": 1500},
    }


def skin_briefs(briefs, body, rig):
    """Gives the brief the body's skin weights, so it follows the hips.

    The brief is its own mesh, so without this it stays in the rest place while
    the body walks, sits or breathes, and the skin shows through it.
    """
    tree = KDTree(len(body.data.vertices))
    for vertex in body.data.vertices:
        tree.insert(body.matrix_world @ vertex.co, vertex.index)
    tree.balance()
    groups = {}
    for vertex in briefs.data.vertices:
        _co, index, _dist = tree.find(briefs.matrix_world @ vertex.co)
        source = body.data.vertices[index]
        total = sum(entry.weight for entry in source.groups)
        if total <= 0.0:
            continue
        for entry in source.groups:
            name = body.vertex_groups[entry.group].name
            if name not in groups:
                groups[name] = briefs.vertex_groups.get(name) or briefs.vertex_groups.new(name=name)
            groups[name].add([vertex.index], entry.weight / total, "REPLACE")
    modifier = briefs.modifiers.new("Skin", "ARMATURE")
    modifier.object = rig
    log("brief skin groups=%d" % len(groups))


def fit_high_budget(body, parts, budget=30000):
    """Keep the menu model inside the triangle budget, blink shape key included.

    A decimate modifier refuses to run while shape keys exist, so the blink is
    saved as vertex offsets, the body is decimated, and the offsets are put back
    on the nearest vertices. The result is deterministic.
    """
    objects = [body] + [part for part in parts.values() if part is not None]
    total = sum(mesh_stats(obj)["triangles"] for obj in objects)
    if total <= budget:
        return total
    blocks = body.data.shape_keys.key_blocks if body.data.shape_keys else []
    blink = blocks.get("Blink") if blocks else None
    log("fit: keys=%s blink=%s" % ([k.name for k in blocks], blink is not None))
    base = [vertex.co.copy() for vertex in body.data.vertices]
    deltas = [blink.data[i].co - base[i] for i in range(len(base))] if blink else []
    body.shape_key_clear()
    over = total - budget
    body_tris = mesh_stats(body)["triangles"]
    decimate_to(body, max(1000, body_tris - over))
    if deltas:
        if body.data.shape_keys is None or "Basis" not in body.data.shape_keys.key_blocks:
            body.shape_key_add(name="Basis", from_mix=False)
        key = body.shape_key_add(name="Blink", from_mix=False)
        key.value = 0.0
        tree = KDTree(len(base))
        for index, point in enumerate(base):
            tree.insert(point, index)
        tree.balance()
        for vertex in body.data.vertices:
            _co, index, _dist = tree.find(vertex.co)
            key.data[vertex.index].co = vertex.co + deltas[index]
    total = sum(mesh_stats(obj)["triangles"] for obj in objects)
    log("high trimmed to %d triangles (budget %d)" % (total, budget))
    return total


def texture_info(objects):
    found = {}
    for obj in objects:
        for slot in obj.material_slots:
            material = slot.material
            if material is None or not material.use_nodes:
                continue
            for node in material.node_tree.nodes:
                if node.type == "TEX_IMAGE" and node.image is not None:
                    found[node.image.name] = list(node.image.size)
    return found


def add_briefs(body, definition):
    """A separate, minimal brief with clean topology, plus its own material.

    The shell is a ring of quads around the hips that is shrink-wrapped once
    onto the body. Cutting the body mesh itself gave ragged hems and flaps at
    the crotch, so the brief has its own rings and only borrows the body shape.
    """
    low, high = bbox_body(body)
    height = high.z - low.z
    top = low.z + height * 0.545
    bottom = low.z + height * 0.455

    radius_x = 0.0
    radius_y = 0.0
    center_y = 0.0
    count = 0
    for vertex in body.data.vertices:
        point = body.matrix_world @ vertex.co
        if bottom - 0.02 <= point.z <= top + 0.02 and abs(point.x) < 0.2:
            radius_x = max(radius_x, abs(point.x))
            center_y += point.y
            count += 1
    if count:
        center_y /= count
    for vertex in body.data.vertices:
        point = body.matrix_world @ vertex.co
        if bottom - 0.02 <= point.z <= top + 0.02 and abs(point.x) < 0.2:
            radius_y = max(radius_y, abs(point.y - center_y))
    radius_x = max(radius_x, 0.12) * 1.02
    radius_y = max(radius_y, 0.10) * 1.02

    brief = bpy.data.meshes.new(body.name + "_briefs")
    shell = bmesh.new()
    segments = 32
    rings = 8
    grid: list = []
    for ring in range(rings + 1):
        ratio = ring / rings
        z = bottom + (top - bottom) * ratio
        taper = 1.0 - 0.06 * (1.0 - ratio)
        row = []
        for segment in range(segments):
            angle = (segment / segments) * 6.283185
            row.append(
                shell.verts.new(
                    (
                        math.cos(angle) * radius_x * taper,
                        center_y + math.sin(angle) * radius_y * taper,
                        z,
                    )
                )
            )
        grid.append(row)
    for ring in range(rings):
        for segment in range(segments):
            following = (segment + 1) % segments
            shell.faces.new(
                (
                    grid[ring][segment],
                    grid[ring][following],
                    grid[ring + 1][following],
                    grid[ring + 1][segment],
                )
            )
    shell.to_mesh(brief)
    shell.free()

    instance = bpy.data.objects.new(body.name + "_briefs", brief)
    bpy.context.collection.objects.link(instance)
    instance.location = body.matrix_world.translation

    material = bpy.data.materials.new(instance.name + "_material")
    material.use_nodes = True
    color = definition.get("undies_color") or [0.09, 0.1, 0.13]
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    shader.inputs["Roughness"].default_value = 0.85
    material.diffuse_color = (color[0], color[1], color[2], 1.0)
    brief.materials.append(material)

    shrink = instance.modifiers.new("Fit", "SHRINKWRAP")
    shrink.target = body
    shrink.offset = 0.006
    shrink.wrap_mode = "OUTSIDE_SURFACE"
    smooth = instance.modifiers.new("Smooth", "SUBSURF")
    smooth.levels = 1
    smooth.render_levels = 1
    solidify = instance.modifiers.new("Thickness", "SOLIDIFY")
    solidify.thickness = 0.004
    solidify.offset = -1.0
    solidify.use_rim = True
    log("briefs faces=%d radius=%.3f/%.3f" % (len(brief.polygons), radius_x, radius_y))
    return instance


def add_region_groups(body):
    """Name the arm, torso and leg skin, so a future clothes pass can hide parts.

    glTF does not carry free vertex groups; Godot hides the skin because clothes
    are opaque and offset. The groups stay in the .blend for Blender work.
    """
    low, high = bbox_body(body)
    height = high.z - low.z
    arms = body.vertex_groups.new(name="region_arms")
    torso = body.vertex_groups.new(name="region_torso")
    legs = body.vertex_groups.new(name="region_legs")
    for vertex in body.data.vertices:
        point = body.matrix_world @ vertex.co
        ratio = (point.z - low.z) / height if height else 0.0
        if abs(point.x) > 0.19:
            arms.add([vertex.index], 1.0, "REPLACE")
        elif ratio > 0.52:
            torso.add([vertex.index], 1.0, "REPLACE")
        else:
            legs.add([vertex.index], 1.0, "REPLACE")


def remove_helpers(body):
    mask_index = -1
    for group in body.vertex_groups:
        if group.name == "body":
            mask_index = group.index
            break
    if mask_index < 0:
        return
    remove = [
        vertex.index
        for vertex in body.data.vertices
        if not any(group.group == mask_index for group in vertex.groups)
    ]
    if not remove:
        return
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for index in remove:
        body.data.vertices[index].select = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete(type="VERT")
    bpy.ops.object.mode_set(mode="OBJECT")
    log("removed %d helper vertices" % len(remove))


def apply_modifiers(obj):
    bpy.context.view_layer.objects.active = obj
    for modifier in list(obj.modifiers):
        if modifier.type == "ARMATURE":
            continue
        try:
            bpy.ops.object.modifier_apply(modifier=modifier.name)
        except RuntimeError as error:
            log("could not apply %s on %s: %s" % (modifier.name, obj.name, error))


def limit_textures(objects, limit=TEXTURE_LIMIT):
    seen = set()
    for obj in objects:
        for slot in obj.material_slots:
            material = slot.material
            if material is None or not material.use_nodes:
                continue
            for node in material.node_tree.nodes:
                if node.type != "TEX_IMAGE" or node.image is None:
                    continue
                image = node.image
                if image.name in seen:
                    continue
                seen.add(image.name)
                width, height = image.size
                if max(width, height) > limit:
                    scale = limit / max(width, height)
                    image.scale(int(width * scale), int(height * scale))
                    log("texture %s -> %dx%d" % (image.name, image.size[0], image.size[1]))


def multiply_factor(color, strength):
    """The flat factor a MULTIPLY tint gives, so glTF can carry it."""
    return [round(1.0 - strength + strength * channel, 4) for channel in color]


def patch_glb_base_color(path, factors):
    """Writes baseColorFactor into the GLB when Blender drops the Mix node."""
    if not factors:
        return 0
    import struct

    with open(path, "rb") as handle:
        data = handle.read()
    json_length = struct.unpack_from("<I", data, 12)[0]
    document = json.loads(data[20 : 20 + json_length])
    changed = 0
    for material in document.get("materials", []):
        key = material.get("name", "").split(".")[-1]
        if key in factors:
            pbr = material.setdefault("pbrMetallicRoughness", {})
            pbr["baseColorFactor"] = list(factors[key]) + [1.0]
            changed += 1
    if changed == 0:
        return 0
    blob = json.dumps(document, separators=(",", ":")).encode("utf-8")
    blob += b" " * ((4 - len(blob) % 4) % 4)
    tail = data[20 + json_length :]
    total = 12 + 8 + len(blob) + len(tail)
    rebuilt = b"glTF" + struct.pack("<II", 2, total)
    rebuilt += struct.pack("<II", len(blob), 0x4E4F534A) + blob + tail
    with open(path, "wb") as handle:
        handle.write(rebuilt)
    return changed


def export_glb(objects, path, with_morph=True):
    for obj in bpy.context.scene.objects:
        obj.select_set(False)
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_yup=True,
        export_morph=with_morph,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
        export_skins=True,
        export_def_bones=False,
        export_image_format="AUTO",
    )
    patched = patch_glb_base_color(path, TINT_FACTORS)
    log(
        "wrote %s (%d kB, tint materials %d)"
        % (os.path.basename(path), os.path.getsize(path) // 1024, patched)
    )


def duplicate_pair(body, parts, rig, name):
    copies = []
    for source in [body] + [part for part in parts.values() if part is not None]:
        copy = source.copy()
        copy.data = source.data.copy()
        copy.name = "%s_%s" % (source.name, name)
        bpy.context.collection.objects.link(copy)
        copy.shape_key_clear()
        copy.parent = rig
        for modifier in copy.modifiers:
            if modifier.type == "ARMATURE":
                modifier.object = rig
        copies.append(copy)
    return copies


def decimate_to(obj, target_triangles):
    current = mesh_stats(obj)["triangles"]
    if current == 0 or current <= target_triangles:
        return
    bpy.context.view_layer.objects.active = obj
    modifier = obj.modifiers.new("LOD", "DECIMATE")
    modifier.ratio = max(0.02, target_triangles / current)
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def export_lods(body, parts, rig, out_dir, name, budgets=None):
    sources = [body] + [part for part in parts.values() if part is not None]
    total = sum(mesh_stats(obj)["triangles"] for obj in sources)
    results = {}
    for level, target in (budgets or LOD_TRIANGLES).items():
        ratio = min(1.0, target / total) if total else 1.0
        copies = duplicate_pair(body, parts, rig, level)
        for copy, source in zip(copies, sources):
            source_tris = mesh_stats(source)["triangles"]
            decimate_to(copy, int(source_tris * ratio))
        tris = sum(mesh_stats(copy)["triangles"] for copy in copies)
        path = os.path.join(out_dir, "%s_%s.glb" % (name, "game" if level == "lod0" else level))
        export_glb(copies + [rig], path, with_morph=False)
        results[level] = {"triangles": tris, "file": os.path.basename(path)}
        for copy in copies:
            bpy.data.objects.remove(copy, do_unlink=True)
    return results


def main():
    definition_path = parse_args()
    if not os.path.isabs(definition_path):
        definition_path = os.path.join(REPO, definition_path)
    definition = load_definition(definition_path)
    name = definition["name"]
    out_dir = os.path.join(REPO, "assets", "characters", name)
    os.makedirs(out_dir, exist_ok=True)

    body = build_body(definition)
    apply_targets(body, definition)
    rig = add_rig(body, definition)
    apply_skin(body, definition)
    parts = add_all_parts(body, definition)
    briefs = add_briefs(body, definition) if definition.get("undies", True) else None
    if definition.get("skin_tint"):
        TINT_FACTORS["body"] = multiply_factor((0.60, 0.40, 0.30), definition["skin_tint"])
    if definition.get("hair") and parts.get("hair") is not None:
        hair_key = definition["hair"].split(".")[0]
        hair_color = definition.get("hair_color") or [0.08, 0.06, 0.05]
        hair_strength = definition.get("hair_tint_strength", 0.85)
        TINT_FACTORS[hair_key] = multiply_factor(hair_color, hair_strength)
    log("glTF tint factors %s" % json.dumps(TINT_FACTORS))
    add_region_groups(body)
    remove_helpers(body)
    TargetService.bake_targets(body)
    log("blink shape key: %s" % add_blink_shape_key(body, definition))
    if briefs is not None:
        apply_modifiers(briefs)
        skin_briefs(briefs, body, rig)

    fit_high_budget(body, parts, definition.get("high_budget", 30000))
    objects = [body] + ([briefs] if briefs else []) + [part for part in parts.values() if part is not None]
    limit_textures(objects, definition.get("texture_limit", TEXTURE_LIMIT))
    blend_dir = os.path.join(out_dir, "raw")
    os.makedirs(blend_dir, exist_ok=True)
    gdignore = os.path.join(blend_dir, ".gdignore")
    if not os.path.exists(gdignore):
        with open(gdignore, "w", encoding="utf-8"):
            pass
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(blend_dir, name + ".blend"))

    if definition.get("high", True):
        high_objects = [body, rig] + ([briefs] if briefs else [])
        high_objects += [part for part in parts.values() if part is not None]
        export_glb(high_objects, os.path.join(out_dir, name + "_high.glb"), with_morph=True)
    stats = measure(body, rig, parts, definition)
    stats["lod"] = export_lods(body, parts, rig, out_dir, name, definition.get("lod_triangles"))
    with open(os.path.join(out_dir, "report.json"), "w", encoding="utf-8") as handle:
        json.dump(stats, handle, indent=2)
    log("REPORT " + json.dumps(stats))


main()
