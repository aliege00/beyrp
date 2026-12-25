"""Build the modular character bodies and the clothes set for Godot.

Every body and every garment comes from MPFB2 and a CC0 MakeHuman asset pack.
Nothing is modelled from primitives here, except the male brief, which is the
same shrink-wrapped ring the hero already used.

Usage:

    blender -b --python tools/blender/build_wardrobe.py -- bodies
    blender -b --python tools/blender/build_wardrobe.py -- garments
    blender -b --python tools/blender/build_wardrobe.py -- all

Definitions live in `characters/wardrobe/bodies.json` and
`characters/wardrobe/garments.json`. Output:

    assets/characters/wardrobe/body_<id>_high.glb   menu body
    assets/characters/wardrobe/body_<id>_game.glb   game body (LOD0)
    assets/characters/wardrobe/head_<gender>_b.glb  second head shape
    assets/characters/wardrobe/hair_<gender>_<style>.glb
    assets/characters/wardrobe/<garment>.glb        clothes, LOD0
    assets/characters/wardrobe/<garment>_lod1.glb   clothes, LOD1
    assets/characters/wardrobe/report.json          numbers to check

The body carries a `Region` vertex colour: 0 head, 1 torso, 2 arms, 3 thighs,
4 calves. `assets/shaders/body_mask.gdshader` discards a covered region, so a
shirt hides the skin under it without a second body mesh.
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
from bl_ext.user_default.mpfb.services.targetservice import TargetService

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(REPO, "assets", "characters", "wardrobe")
DEF_DIR = os.path.join(REPO, "characters", "wardrobe")
TEXTURE_LIMIT = 1024
BODY_GAME_TRIANGLES = 7000
BODY_STYLES = ["short01", "bob01", "ponytail01", "afro01"]

REPORT = {"bodies": {}, "heads": {}, "hair": {}, "garments": {}}


def log(message):
    print("WARDROBE", message)


def parse_args():
    """`all`, `bodies`, `garments`, or `garments:tee,tank` for a few items."""
    argv = sys.argv
    argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    what = argv[0] if argv else "all"
    step, _colon, wanted = what.partition(":")
    only = {name for name in wanted.split(",") if name} if wanted else None
    return step, only


def load(name):
    with open(os.path.join(DEF_DIR, name), "r", encoding="utf-8") as handle:
        return json.load(handle)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def find_asset(name, subdir):
    path = AssetService.find_asset_absolute_path(name, subdir)
    if path is None:
        raise SystemExit("missing %s asset: %s" % (subdir, name))
    return path


def mesh_stats(obj):
    depsgraph = bpy.context.evaluated_depsgraph_get()
    evaluated = obj.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh()
    mesh.calc_loop_triangles()
    result = {"vertices": len(mesh.vertices), "triangles": len(mesh.loop_triangles)}
    evaluated.to_mesh_clear()
    return result


def build_body(definition, with_rig=True, cleanup=True):
    reset_scene()
    macro = TargetService.get_default_macro_info_dict()
    for key, value in definition["macro"].items():
        if key == "race":
            for race, weight in value.items():
                macro["race"][race] = weight
        else:
            macro[key] = value
    HumanService.create_human(macro_detail_dict=macro, feet_on_ground=True)
    body = bpy.context.object
    body.name = definition["name"]
    body.data.name = definition["name"] + "_body"
    for fragment, weight in (definition.get("targets") or {}).items():
        path = find_target(fragment)
        if path is None:
            continue
        TargetService.load_target(body, path, weight=weight, name=fragment.replace("/", "_"))
    rig = None
    if with_rig:
        rig = HumanService.add_builtin_rig(body, definition.get("rig", "game_engine"))
        if rig is None:
            raise SystemExit("could not add the rig")
        rig.name = body.name + "_rig"
    HumanService.set_character_skin(
        find_asset(definition["skin"], "skins"), body, skin_type="GAMEENGINE"
    )
    for key, subdir, asset_type in (
        ("eyes", "eyes", "Eyes"),
        ("eyebrows", "eyebrows", "Eyebrows"),
        ("eyelashes", "eyelashes", "Eyelashes"),
    ):
        if definition.get(key):
            add_part(body, subdir, definition[key], asset_type)
    if cleanup:
        remove_helpers(body)
    TargetService.bake_targets(body)
    if cleanup:
        add_blink_shape_key(body)
    if rig is not None and cleanup:
        skin_parts(body, rig)
    return body, rig


def add_part(body, subdir, asset_name, asset_type):
    return HumanService.add_mhclo_asset(
        find_asset(asset_name, subdir),
        body,
        asset_type=asset_type,
        subdiv_levels=0,
        material_type="GAMEENGINE",
    )


def find_target(fragment, race="caucasian", folder=None):
    for root in AssetService.get_available_data_roots():
        if folder:
            path = os.path.join(root, "targets", folder, os.path.basename(fragment) + ".target.gz")
            if os.path.isfile(path):
                return path
        path = os.path.join(root, "targets", "expression", "units", race, fragment + ".target.gz")
        if os.path.isfile(path):
            return path
        folder = fragment.split("/")[0]
        path = os.path.join(root, "targets", folder, os.path.basename(fragment) + ".target.gz")
        if os.path.isfile(path):
            return path
    log("target not found: %s" % fragment)
    return None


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


def add_blink_shape_key(body):
    keys = []
    for side in ("left", "right"):
        target = find_target("eye-%s-closure" % side)
        if target is None:
            continue
        name = "Blink" if not keys else "BlinkTmp"
        TargetService.load_target(body, target, weight=0.0, name=name)
        keys.append(name)
    blocks = body.data.shape_keys.key_blocks if body.data.shape_keys else []
    if len(keys) == 2 and keys[0] in blocks and keys[1] in blocks:
        blink, other = blocks[keys[0]], blocks[keys[1]]
        for index in range(len(blink.data)):
            blink.data[index].co = (blink.data[index].co + other.data[index].co) * 0.5
        body.shape_key_remove(other)
    return "Blink" if "Blink" in blocks else None


def skin_parts(body, rig):
    """Gives every fitted part the body's weights, so it follows the bones.

    MPFB clothes and hair arrive as static meshes fitted to the body. Without
    the weights they stay in the rest place while the body walks. Each part is
    parented to the rig and gets one armature modifier.
    """
    tree = KDTree(len(body.data.vertices))
    for vertex in body.data.vertices:
        tree.insert(body.matrix_world @ vertex.co, vertex.index)
    tree.balance()
    for obj in bpy.context.scene.objects:
        if obj == body or obj.type != "MESH" or obj.parent != body:
            continue
        groups = {}
        for vertex in obj.data.vertices:
            _co, index, _dist = tree.find(obj.matrix_world @ vertex.co)
            source = body.data.vertices[index]
            total = sum(entry.weight for entry in source.groups)
            if total <= 0.0:
                continue
            for entry in source.groups:
                name = body.vertex_groups[entry.group].name
                if name not in groups:
                    groups[name] = obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)
                groups[name].add([vertex.index], entry.weight / total, "REPLACE")
        obj.parent = rig
        modifier = obj.modifiers.new("Skin", "ARMATURE")
        modifier.object = rig


def body_bounds(body):
    low = Vector((1e9, 1e9, 1e9))
    high = Vector((-1e9, -1e9, -1e9))
    for vertex in body.data.vertices:
        point = body.matrix_world @ vertex.co
        low = Vector((min(low.x, point.x), min(low.y, point.y), min(low.z, point.z)))
        high = Vector((max(high.x, point.x), max(high.y, point.y), max(high.z, point.z)))
    return low, high


def add_region_colors(body):
    """Writes 0 head, 1 torso, 2 arms, 3 thighs, 4 calves into a colour layer."""
    low, high = body_bounds(body)
    height = high.z - low.z
    colours = body.data.color_attributes.get("Region")
    if colours is None:
        colours = body.data.color_attributes.new("Region", "FLOAT_COLOR", "POINT")
    lower_leg = low.z + height * 0.22
    pelvis = low.z + height * 0.47
    chest = low.z + height * 0.55
    # The shoulder cap belongs to the torso, not the arm. With the old test the
    # arm region took the whole deltoid, so a shirt that hides only the torso
    # left a bare, jagged shoulder above its seam: the skin was still visible
    # inside the sleeve top. `shoulder` is the line where the sleeve ends.
    shoulder = low.z + height * 0.79
    neck = low.z + height * 0.84
    counts = [0, 0, 0, 0, 0]
    for index, vertex in enumerate(body.data.vertices):
        point = body.matrix_world @ vertex.co
        if point.z >= neck:
            region = 0
        elif abs(point.x) > 0.16 and chest < point.z < shoulder:
            region = 2
        elif point.z >= pelvis:
            region = 1
        elif point.z >= lower_leg:
            region = 3
        else:
            region = 4
        counts[region] += 1
        colours.data[index].color = (float(region) / 255.0, 0.0, 0.0, 1.0)
    body.data.color_attributes.active_color_index = 0
    body.data.color_attributes.active = colours
    log("regions head/torso/arms/thighs/calves %s" % counts)


def apply_modifiers(obj, skip_mask=True):
    bpy.context.view_layer.objects.active = obj
    for modifier in list(obj.modifiers):
        if modifier.type == "ARMATURE":
            continue
        if skip_mask and modifier.type == "MASK":
            continue
        try:
            bpy.ops.object.modifier_apply(modifier=modifier.name)
        except RuntimeError as error:
            log("could not apply %s on %s: %s" % (modifier.name, obj.name, error))


def decimate_to(obj, target):
    current = mesh_stats(obj)["triangles"]
    if current <= target or current == 0:
        return
    bpy.context.view_layer.objects.active = obj
    modifier = obj.modifiers.new("LOD", "DECIMATE")
    modifier.ratio = max(0.02, float(target) / float(current))
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def simple_material(obj, name):
    """One flat material, so the GLB carries no textures; Godot tints it."""
    obj.data.materials.clear()
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (0.8, 0.8, 0.8, 1.0)
    shader.inputs["Roughness"].default_value = 0.9
    obj.data.materials.append(material)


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


def purge_strays():
    """Drops the MPFB helper sphere that hangs under the rig.

    MPFB leaves an `Icosphere` in the scene; because the glTF exporter walks
    the rig's children, it landed in every GLB as a 2 m sphere. It is not a
    body part and must never reach the game.
    """
    removed = []
    for obj in list(bpy.context.scene.objects):
        if obj.type == "MESH" and "icosphere" in obj.name.lower():
            removed.append(obj.name)
            bpy.data.objects.remove(obj, do_unlink=True)
    if removed:
        log("purged helper mesh %s" % removed)


def export_glb(objects, path, with_morph=True):
    purge_strays()
    for obj in bpy.context.scene.objects:
        obj.select_set(False)
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    arguments = {
        "filepath": path,
        "export_format": "GLB",
        "use_selection": True,
        "export_apply": False,
        "export_yup": True,
        "export_morph": with_morph,
        "export_animations": False,
        "export_cameras": False,
        "export_lights": False,
        "export_skins": True,
        "export_image_format": "AUTO",
    }
    try:
        bpy.ops.export_scene.gltf(export_vertex_color="ACTIVE", **arguments)
    except TypeError:
        bpy.ops.export_scene.gltf(**arguments)
    log("wrote %s (%d kB)" % (os.path.basename(path), os.path.getsize(path) // 1024))


def duplicate_with_rig(body, rig, name, morph=False):
    copy = body.copy()
    copy.data = body.data.copy()
    copy.name = name
    bpy.context.collection.objects.link(copy)
    if not morph:
        copy.shape_key_clear()
    copy.parent = rig
    for modifier in copy.modifiers:
        if modifier.type == "ARMATURE":
            modifier.object = rig
    return copy


def build_one_body(definition):
    body, rig = build_body(definition)
    add_region_colors(body)
    apply_modifiers(body)
    name = definition["name"]
    parts = [obj for obj in bpy.context.scene.objects if obj.type == "MESH" and obj != body]
    limit_textures([body] + parts)
    high_tris = mesh_stats(body)["triangles"] + sum(mesh_stats(obj)["triangles"] for obj in parts)
    export_glb([body, rig] + parts, os.path.join(OUT_DIR, "body_%s_high.glb" % name))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "raw", "body_%s.blend" % name))

    game_body = duplicate_with_rig(body, rig, name + "_game")
    budget = int(definition.get("game_triangles", BODY_GAME_TRIANGLES))
    current = mesh_stats(game_body)["triangles"]
    if current > budget:
        decimate_to(game_body, budget)
    game_parts = []
    for part in parts:
        copy = part.copy()
        copy.data = part.data.copy()
        copy.name = part.name + "_game"
        bpy.context.collection.objects.link(copy)
        copy.parent = game_body.parent
        for modifier in copy.modifiers:
            if modifier.type == "ARMATURE":
                modifier.object = rig
        game_parts.append(copy)
    game_tris = mesh_stats(game_body)["triangles"] + sum(
        mesh_stats(obj)["triangles"] for obj in game_parts
    )
    export_glb([game_body, rig] + game_parts, os.path.join(OUT_DIR, "body_%s_game.glb" % name))
    REPORT["bodies"][name] = {
        "gender": "female" if definition["macro"]["gender"] >= 0.5 else "male",
        "high_triangles": high_tris,
        "game_triangles": game_tris,
        "bones": len(rig.data.bones) if rig else 0,
        "height_m": round(body_bounds(body)[1].z - body_bounds(body)[0].z, 3),
        "regions": list(body.data.color_attributes["Region"].data[0].color) if False else "head/torso/arms/thighs/calves",
        "files": [
            "body_%s_high.glb" % name,
            "body_%s_game.glb" % name,
        ],
    }
    return body, rig


def build_head_variant(definition, suffix="b"):
    """A second head shape, exported alone. The body hides its own head."""
    body, rig = build_body(definition, cleanup=True)
    apply_modifiers(body)
    low, high = body_bounds(body)
    neck = low.z + (high.z - low.z) * 0.815
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for vertex in body.data.vertices:
        if (body.matrix_world @ vertex.co).z < neck:
            vertex.select = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete(type="VERT")
    bpy.ops.object.mode_set(mode="OBJECT")
    triangles = mesh_stats(body)["triangles"]
    name = "%s_%s" % (definition.get("gender_name", definition["name"]), suffix)
    export_glb([body, rig], os.path.join(OUT_DIR, "head_%s.glb" % name))
    REPORT["heads"][name] = {"triangles": triangles}
    return triangles


def build_hair(definition):
    """Exports each hair style alone, fitted to this body and skinned."""
    for style in BODY_STYLES:
        body, rig = build_body(definition, with_rig=True, cleanup=False)
        hair = add_part(body, "hair", style + ".mhclo", "Hair")
        hair.name = "Hair_" + style
        apply_modifiers(hair)
        simple_material(hair, "hair")
        triangles = mesh_stats(hair)["triangles"]
        gender = definition.get("gender_name", definition["name"])
        path = os.path.join(OUT_DIR, "hair_%s_%s.glb" % (gender, style))
        export_glb([hair, rig], path)
        REPORT["hair"]["%s_%s" % (gender, style)] = {
            "triangles": triangles,
            "file": os.path.basename(path),
        }


def build_garment(gender, spec):
    # Fit every garment on the tall body of its gender. The game then puts it
    # on either body through the shared skeleton, which grows or shrinks it with
    # the bones; a cloth fitted to the small body and worn on the tall one ends
    # up narrower than the arm, so the skin draws over the sleeve.
    body_definition = load("bodies.json")[gender + "_athletic"]
    body, rig = build_body(body_definition, with_rig=True, cleanup=False)
    if spec.get("brief"):
        garment = add_briefs(body, spec)
    else:
        garment = HumanService.add_mhclo_asset(
            find_asset(spec["asset"] + ".mhclo", "clothes"),
            body,
            asset_type="Clothes",
            subdiv_levels=0,
            material_type="GAMEENGINE",
        )
        apply_modifiers(garment)
    if spec.get("shorten"):
        shorten(garment, spec["shorten"])
    bpy.context.view_layer.objects.active = garment
    budget = int(spec["budget"])
    decimate_to(garment, budget)
    garment.name = spec["id"]
    skin_parts_single(garment, body, rig)
    simple_material(garment, spec["id"])
    garment.parent = rig
    triangles = mesh_stats(garment)["triangles"]
    base = spec["id"] if spec["gender"] != "unisex" else "%s_%s" % (spec["id"], gender)
    path = os.path.join(OUT_DIR, "%s.glb" % base)
    export_glb([garment, rig], path)

    lod1 = garment.copy()
    lod1.data = garment.data.copy()
    lod1.name = spec["id"] + "_lod1"
    bpy.context.collection.objects.link(lod1)
    lod1.parent = rig
    for modifier in lod1.modifiers:
        if modifier.type == "ARMATURE":
            modifier.object = rig
    decimate_to(lod1, int(budget * 0.55))
    lod1_triangles = mesh_stats(lod1)["triangles"]
    export_glb([lod1, rig], os.path.join(OUT_DIR, "%s_lod1.glb" % base))
    entry = REPORT["garments"].setdefault(
        spec["id"],
        {
            "name": spec["display"],
            "gender": spec["gender"],
            "slot": spec["slot"],
            "source": spec.get("asset", "brief"),
            "license": spec.get("license", "CC0"),
            "covers": spec.get("covers", []),
            "fabric": spec.get("fabric", "cotton"),
            "budget": budget,
            "triangles": 0,
            "lod1_triangles": 0,
            "files": {},
            "lod1_files": {},
        },
    )
    entry["files"][gender] = os.path.basename(path)
    entry["lod1_files"][gender] = "%s_lod1.glb" % base
    entry["triangles"] = max(int(entry["triangles"]), triangles)
    entry["lod1_triangles"] = max(int(entry["lod1_triangles"]), lod1_triangles)
    log("garment %s %s tris %d lod1 %d budget %d" % (spec["id"], gender, triangles, lod1_triangles, budget))


def shorten(obj, ratio):
    """Cuts a trouser mesh above the knee with a bisect, never a new primitive."""
    low = min((obj.matrix_world @ v.co).z for v in obj.data.vertices)
    high = max((obj.matrix_world @ v.co).z for v in obj.data.vertices)
    point = low + (high - low) * ratio
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    local = obj.matrix_world.inverted() @ Vector((0.0, 0.0, point))
    bpy.ops.mesh.bisect(
        plane_co=local, plane_no=(0.0, 0.0, 1.0), clear_inner=True, use_fill=False
    )
    bpy.ops.object.mode_set(mode="OBJECT")


def skin_parts_single(obj, body, rig):
    if len(obj.vertex_groups) > 0:
        if not any(modifier.type == "ARMATURE" for modifier in obj.modifiers):
            modifier = obj.modifiers.new("Skin", "ARMATURE")
            modifier.object = rig
        return
    tree = KDTree(len(body.data.vertices))
    for vertex in body.data.vertices:
        tree.insert(body.matrix_world @ vertex.co, vertex.index)
    tree.balance()
    groups = {}
    for vertex in obj.data.vertices:
        _co, index, _dist = tree.find(obj.matrix_world @ vertex.co)
        source = body.data.vertices[index]
        total = sum(entry.weight for entry in source.groups)
        if total <= 0.0:
            continue
        for entry in source.groups:
            name = body.vertex_groups[entry.group].name
            if name not in groups:
                groups[name] = obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)
            groups[name].add([vertex.index], entry.weight / total, "REPLACE")
    modifier = obj.modifiers.new("Skin", "ARMATURE")
    modifier.object = rig


def add_briefs(body, spec):
    """The male inner base: a closed ring shrink-wrapped onto the hips."""
    low, high = body_bounds(body)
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
    mesh = bpy.data.meshes.new(body.name + "_briefs")
    shell = bmesh.new()
    segments = 32
    rings = 8
    grid = []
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
    shell.to_mesh(mesh)
    shell.free()
    instance = bpy.data.objects.new(body.name + "_briefs", mesh)
    bpy.context.collection.objects.link(instance)
    instance.location = body.matrix_world.translation
    shrink = instance.modifiers.new("Fit", "SHRINKWRAP")
    shrink.target = body
    shrink.offset = 0.006
    shrink.wrap_mode = "OUTSIDE_SURFACE"
    smooth = instance.modifiers.new("Smooth", "SUBSURF")
    smooth.levels = 1
    solidify = instance.modifiers.new("Thickness", "SOLIDIFY")
    solidify.thickness = 0.004
    solidify.offset = -1.0
    solidify.use_rim = True
    apply_modifiers(instance)
    return instance


def main():
    what, only = parse_args()
    os.makedirs(os.path.join(OUT_DIR, "raw"), exist_ok=True)
    with open(os.path.join(OUT_DIR, "raw", ".gdignore"), "w", encoding="utf-8"):
        pass
    bodies = load("bodies.json")
    garments = load("garments.json")
    report_path = os.path.join(OUT_DIR, "report.json")
    if os.path.exists(report_path):
        with open(report_path, "r", encoding="utf-8") as handle:
            try:
                REPORT.update(json.load(handle))
            except ValueError:
                pass
    if what in ("bodies", "all"):
        for key, definition in bodies.items():
            build_one_body(definition)
        for gender in ("male", "female"):
            source = bodies[gender + "_normal"]
            variant = dict(source)
            variant["gender_name"] = gender
            variant["targets"] = source.get("head_b_targets", {})
            build_head_variant(variant, "b")
        for gender in ("male", "female"):
            source = dict(bodies[gender + "_normal"])
            source["gender_name"] = gender
            build_hair(source)
    if what == "garments":
        # A garments-only run rewrites the garment rows, so a renamed or
        # refitted item cannot keep an old name or triangle count.
        REPORT["garments"] = {}
    if what in ("garments", "all"):
        for gender in ("male", "female"):
            for spec in garments:
                if spec["gender"] not in (gender, "unisex"):
                    continue
                if only is not None and spec["id"] not in only:
                    continue
                build_garment(gender, spec)
    with open(os.path.join(OUT_DIR, "report.json"), "w", encoding="utf-8") as handle:
        json.dump(REPORT, handle, indent=2)
    log("REPORT " + json.dumps({key: len(value) for key, value in REPORT.items()}))


main()
