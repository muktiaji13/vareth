#!/usr/bin/env python3
"""
Blender headless optimizer for Saber (Artoria Pendragon S3) + Excalibur (WP.blend).
Reduces the raw 103k-face / 266-bone / 2K-texture model into two laptop-friendly
low-poly GLBs:
  - assets/models/player/saber_lowpoly.glb     (~10.5k verts, 23 core humanoid bones, 256-512px textures)
  - assets/models/player/excalibur_lowpoly.glb (~1.1k faces, grip centered at origin, blade along +Z)

Usage:
  blender -b --python tools/optimize_saber.py
"""

import os
import tempfile
import bpy
import bmesh
from mathutils import Vector, Euler
from PIL import Image

OUTER_TEX_DIR = "/tmp/saber_inspect/textures"
INNER_DIR = "/tmp/saber_inspect/inner"
FBX_PATH = os.path.join(INNER_DIR, "Artoria Pendragon S3.fbx")
WP_BLEND_PATH = os.path.join(INNER_DIR, "WP.blend")
OUT_SABER_GLB = "/home/mukti/Projects/Vareth_Game/assets/models/player/saber_lowpoly.glb"
OUT_SWORD_GLB = "/home/mukti/Projects/Vareth_Game/assets/models/player/excalibur_lowpoly.glb"

TARGET_HEIGHT = 1.72  # meters (matches Vareth 1.8m player capsule)

CORE_BONES = {
    "root", "lowerbody_jo",
    "thigh_l", "leg_l", "foot_l", "toe_l",
    "thigh_r", "leg_r", "foot_r", "toe_r",
    "upperbody_jo", "waist", "chest", "neck", "head",
    "shoulder_l_jo", "arm_l", "forearm_l", "wrist_l",
    "shoulder_r_jo", "arm_r", "forearm_r", "wrist_r",
}

DECIMATE_BY_MAT = {
    "eye": 1.0,
    "alfa_gold": 1.0,
    "skin": 1.0,
    "face_base": 0.35,
    "hair": 0.24,
    "SVT_0001_S03_cloak": 0.22,
    "SVT_0001_S03_gold": 0.20,
    "SVT_0001_S03_clothall": 0.18,
    "SVT_0001_S03_white": 0.16,
    "SVT_0001_S03_chestarm": 0.12,
    "SVT_0001_S03_furC": 0.10,
}

# Material recipe: (albedo_png, optional_alpha_png, max_dim, metallic, roughness, double_sided)
MAT_RECIPES = {
    "face_base": ("SVT_0001_S03_facebase.png", None, 512, 0.0, 0.88, False),
    "eye": ("SVT_0001_S03_eye_left.png", None, 256, 0.0, 0.28, False),
    "hair": ("SVT_0001_S03_hair.png", None, 256, 0.0, 0.62, True),
    "skin": ("SVT_0001_S03_skin.png", None, 64, 0.0, 0.88, False),
    "SVT_0001_S03_clothall": ("SVT_0001_S03_clothall.png", None, 512, 0.0, 0.86, True),
    "SVT_0001_S03_cloak": ("SVT_0001_S03_cloak.png", None, 256, 0.0, 0.86, True),
    "SVT_0001_S03_white": ("SVT_0001_S03_white.png", None, 256, 0.0, 0.84, True),
    "SVT_0001_S03_chestarm": ("SVT_0001_S03_chestarm.png", None, 256, 0.40, 0.42, True),
    "SVT_0001_S03_gold": ("SVT_0001_S03_gold.png", None, 256, 0.58, 0.34, True),
    "alfa_gold": ("SVT_0001_S03_alfa_gold.png", "_a_SVT_0001_S03_alfa_gold_a.png", 256, 0.58, 0.34, True),
    "SVT_0001_S03_furC": ("SVT_0001_S03_furC.png", "_a_SVT_0001_S03_furC_a.png", 256, 0.0, 0.92, True),
}


def prepare_texture(tmp_dir: str, albedo_name: str, alpha_name, max_dim: int) -> str:
    albedo_path = os.path.join(OUTER_TEX_DIR, albedo_name)
    if not os.path.exists(albedo_path):
        albedo_path = os.path.join(INNER_DIR, "TEX", albedo_name)
    im = Image.open(albedo_path).convert("RGB")
    w, h = im.size
    if max(w, h) > max_dim:
        scale = max_dim / float(max(w, h))
        im = im.resize((max(16, int(round(w * scale))), max(16, int(round(h * scale)))), Image.LANCZOS)

    out_name = os.path.splitext(albedo_name)[0] + ("_rgba.png" if alpha_name else "_opt.png")
    out_path = os.path.join(tmp_dir, out_name)

    if alpha_name:
        alpha_path = os.path.join(OUTER_TEX_DIR, alpha_name)
        if not os.path.exists(alpha_path):
            alpha_path = os.path.join(INNER_DIR, "TEX", alpha_name)
        a_im = Image.open(alpha_path).convert("L")
        if a_im.size != im.size:
            a_im = a_im.resize(im.size, Image.LANCZOS)
        rgba = im.convert("RGBA")
        rgba.putalpha(a_im)
        rgba.save(out_path, optimize=True)
    else:
        im.save(out_path, optimize=True)
    return out_path


def build_clean_material(mat, img_path: str, has_alpha: bool, metallic: float, roughness: float, double_sided: bool):
    mat.use_nodes = True
    mat.use_backface_culling = not double_sided
    nt = mat.node_tree
    nt.nodes.clear()
    out_node = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.35

    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(img_path, check_existing=True)
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if has_alpha:
        nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
        mat.blend_method = "CLIP"
        if hasattr(mat, "alpha_threshold"):
            mat.alpha_threshold = 0.45
    else:
        mat.blend_method = "OPAQUE"

    nt.links.new(bsdf.outputs["BSDF"], out_node.inputs["Surface"])


def find_kept_ancestor(bone, kept_set):
    cur = bone.parent
    while cur is not None:
        if cur.name in kept_set:
            return cur.name
        cur = cur.parent
    return "root"


def merge_weights_into_core(mesh_obj, bone_remap: dict):
    vgroups = mesh_obj.vertex_groups
    vert_weights = [dict() for _ in range(len(mesh_obj.data.vertices))]
    for v_idx, v in enumerate(mesh_obj.data.vertices):
        acc = vert_weights[v_idx]
        for g in v.groups:
            gname = vgroups[g.group].name
            target = bone_remap.get(gname, gname)
            if target in CORE_BONES:
                acc[target] = acc.get(target, 0.0) + g.weight

    vgroups.clear()
    target_groups = {bname: vgroups.new(name=bname) for bname in sorted(CORE_BONES)}

    for v_idx, acc in enumerate(vert_weights):
        if not acc:
            target_groups["root"].add([v_idx], 1.0, "REPLACE")
            continue
        top = sorted(acc.items(), key=lambda kv: kv[1], reverse=True)[:4]
        total = sum(w for _, w in top)
        if total <= 1e-6:
            target_groups["root"].add([v_idx], 1.0, "REPLACE")
        else:
            for bname, w in top:
                target_groups[bname].add([v_idx], w / total, "REPLACE")


def export_saber(tmp_dir: str) -> float:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=FBX_PATH)

    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]

    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.name == "cheek_base":
            bpy.data.objects.remove(obj, do_unlink=True)

    bone_remap = {
        b.name: (b.name if b.name in CORE_BONES else find_kept_ancestor(b, CORE_BONES))
        for b in arm.data.bones
    }

    for mat_name, (alb, alp, max_dim, met, rough, dbl) in MAT_RECIPES.items():
        mat = bpy.data.materials.get(mat_name)
        if mat is None:
            continue
        tex_path = prepare_texture(tmp_dir, alb, alp, max_dim)
        build_clean_material(mat, tex_path, alp is not None, met, rough, dbl)

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    for obj in meshes:
        if obj.data.shape_keys is not None:
            obj.shape_key_clear()
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.00005)
        bm.to_mesh(obj.data)
        bm.free()
        obj.data.update()

        mat_name = obj.data.materials[0].name if (obj.data.materials and obj.data.materials[0]) else ""
        ratio = DECIMATE_BY_MAT.get(mat_name, 0.25)
        if ratio < 0.99 and len(obj.data.polygons) > 120:
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            mod = obj.modifiers.new(name="Decimate", type="DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = ratio
            mod.delimit = {"UV", "MATERIAL"}
            bpy.ops.object.modifier_apply(modifier=mod.name)

        merge_weights_into_core(obj, bone_remap)

    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    body = bpy.context.view_layer.objects.active
    body.name = "SaberBody"
    body.data.name = "SaberBodyMesh"
    body.data.validate(verbose=False)

    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in list(arm.data.edit_bones):
        if eb.name not in CORE_BONES:
            arm.data.edit_bones.remove(eb)
    bpy.ops.object.mode_set(mode="OBJECT")

    bpy.context.view_layer.update()
    pts = [body.matrix_world @ v.co for v in body.data.vertices]
    min_z = min(p.z for p in pts)
    max_z = max(p.z for p in pts)
    scale_factor = TARGET_HEIGHT / (max_z - min_z)
    arm.scale = Vector((arm.scale.x * scale_factor, arm.scale.y * scale_factor, arm.scale.z * scale_factor))
    arm.location.z -= min_z * scale_factor
    bpy.context.view_layer.update()

    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    body.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=OUT_SABER_GLB,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_tangents=False,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_skins=True,
        export_animations=False,
        export_def_bones=True,
        export_yup=True,
    )
    print(f"SABER GLB: bones={len(arm.data.bones)} verts={len(body.data.vertices)} "
          f"faces={len(body.data.polygons)} size={os.path.getsize(OUT_SABER_GLB)/1024:.1f}KB scale={scale_factor:.3f}")
    return scale_factor


def export_excalibur(tmp_dir: str, scale_factor: float) -> None:
    bpy.ops.wm.open_mainfile(filepath=WP_BLEND_PATH)
    wp_meshes = [o for o in bpy.data.objects if o.type == "MESH"]

    sword_img_path = None
    rune_rgb_path = None
    rune_a_path = None
    for im in bpy.data.images:
        if im.name == "WP_0001_T02_sword.png" and im.packed_file is not None:
            raw_p = os.path.join(tmp_dir, "wp_sword_raw.png")
            with open(raw_p, "wb") as f:
                f.write(im.packed_file.data)
            pil_im = Image.open(raw_p).convert("RGB").resize((512, 512), Image.LANCZOS)
            sword_img_path = os.path.join(tmp_dir, "wp_sword_512.png")
            pil_im.save(sword_img_path, optimize=True)
        elif im.name == "WP_0001_T02_rune.png" and im.packed_file is not None:
            raw_p = os.path.join(tmp_dir, "wp_rune_raw.png")
            with open(raw_p, "wb") as f:
                f.write(im.packed_file.data)
            rune_rgb_path = raw_p
        elif im.name == "_a_WP_0001_T02_rune_a.png" and im.packed_file is not None:
            raw_p = os.path.join(tmp_dir, "wp_rune_a_raw.png")
            with open(raw_p, "wb") as f:
                f.write(im.packed_file.data)
            rune_a_path = raw_p

    if sword_img_path:
        smat = bpy.data.materials.get("WP_0001_T02_sword")
        if smat:
            build_clean_material(smat, sword_img_path, False, 0.58, 0.28, True)
    if rune_rgb_path and rune_a_path:
        rmat = bpy.data.materials.get("_a_WP_0001_T02_rune_a")
        if rmat:
            r_im = Image.open(rune_rgb_path).convert("RGB").resize((64, 256), Image.LANCZOS)
            a_im = Image.open(rune_a_path).convert("L").resize((64, 256), Image.LANCZOS)
            rgba = r_im.convert("RGBA")
            rgba.putalpha(a_im)
            r_out = os.path.join(tmp_dir, "wp_rune_rgba.png")
            rgba.save(r_out, optimize=True)
            build_clean_material(rmat, r_out, True, 0.2, 0.35, True)

    for wobj in wp_meshes:
        bm = bmesh.new()
        bm.from_mesh(wobj.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.00005)
        bm.to_mesh(wobj.data)
        bm.free()
        wobj.data.update()
        if len(wobj.data.polygons) > 400:
            bpy.ops.object.select_all(action="DESELECT")
            wobj.select_set(True)
            bpy.context.view_layer.objects.active = wobj
            mod = wobj.modifiers.new(name="Decimate", type="DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = 0.25
            mod.delimit = {"UV", "MATERIAL"}
            bpy.ops.object.modifier_apply(modifier=mod.name)

    bpy.ops.object.select_all(action="DESELECT")
    for wobj in wp_meshes:
        wobj.select_set(True)
    bpy.context.view_layer.objects.active = wp_meshes[0]
    bpy.ops.object.join()
    sword = bpy.context.view_layer.objects.active
    sword.name = "Excalibur"
    sword.data.name = "ExcaliburMesh"

    # Scale to match Saber's exact real-world stature (~1.12m iconic Excalibur length)
    # In WP.blend: grip is around y=0, pommel y=+0.0126, blade tip y=-0.1034.
    # Exporting Y-up: Blender -Y -> Godot +Z! So blade extends along +Z from the grip at (0,0,0)!
    sword.scale = Vector((scale_factor * 0.92, scale_factor * 0.92, scale_factor * 0.92))
    sword.location = Vector((0.0, 0.0, 0.0))
    sword.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    sword.data.validate(verbose=False)

    bpy.ops.object.select_all(action="DESELECT")
    sword.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=OUT_SWORD_GLB,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_tangents=False,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_yup=True,
    )
    print(f"EXCALIBUR GLB: verts={len(sword.data.vertices)} faces={len(sword.data.polygons)} "
          f"dim={tuple(round(x,3) for x in sword.dimensions)} size={os.path.getsize(OUT_SWORD_GLB)/1024:.1f}KB")


def main():
    os.makedirs(os.path.dirname(OUT_SABER_GLB), exist_ok=True)
    tmp_dir = tempfile.mkdtemp(prefix="saber_opt_")
    scale_factor = export_saber(tmp_dir)
    export_excalibur(tmp_dir, scale_factor)


if __name__ == "__main__":
    main()
