"""
Ribat Raze v0.15.0 — Chunky Sculpted Stylized 3D Fighters & Bosses
  - 16 unique regular fighters (fighter_01.glb .. fighter_16.glb)
  - 6 unique boss models (boss_01_warlord.glb .. boss_06_general.glb)
  - Clean chunky heroic proportions (~4.4 heads tall), continuous bent-knee legs,
    rounded expressive heads/eyes/brows/beards, layered headgear, analytical 2-bone IK
    weapon grips, clean 256x256 painterly textures, and lightweight mobile-friendly GLBs.
  - 5 animations per model: idle, taunt, panic, fall, death.
"""

import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix, Euler

MODEL_DIR = "/workspace/ribat-raze/assets/models"
os.makedirs(MODEL_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for img in list(bpy.data.images):
        bpy.data.images.remove(img)


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_to_rgba(h, alpha=1.0):
    h = h.lstrip("#")
    r = srgb_to_linear(int(h[0:2], 16) / 255.0)
    g = srgb_to_linear(int(h[2:4], 16) / 255.0)
    b = srgb_to_linear(int(h[4:6], 16) / 255.0)
    return (r, g, b, alpha)


# ═══════════════════════════════════════════════════════════════════════════════
# CLEAN PAINTERLY TEXTURES (256x256, subtle AO/top-light warmth — NO muddy noise!)
# ═══════════════════════════════════════════════════════════════════════════════
_TEX_CACHE = {}

TEX_KIND = {
    "shirt": "cloth", "shirt_dk": "cloth", "pants": "cloth", "vest": "cloth",
    "vest_alt": "cloth", "headgear": "cloth", "headgear_dk": "cloth",
    "scarf": "cloth", "cloak": "cloth",
    "leather": "leather", "boot": "leather", "sole": "leather",
    "skin": "skin", "skin_warm": "skin",
    "hair": "hair",
    "gun_metal": "metal", "gun_mid": "metal", "brass": "metal", "weapon_accent": "metal",
    "gun_wood": "wood", "rpg_green": "metal", "goggles": "metal",
}


def _build_colored_painterly_tex(name, hex_col, kind):
    """Bake exact base color * subtle painterly vertical/AO warmth into a compact 64x64 packed PNG.
    Plugging ImageTexture directly into Principled BSDF Base Color is 100% glTF 2.0 native!"""
    h = hex_col.lstrip("#")
    br = int(h[0:2], 16) / 255.0
    bg = int(h[2:4], 16) / 255.0
    bb = int(h[4:6], 16) / 255.0
    n = 64
    px = [0.0] * (n * n * 4)
    for y in range(n):
        v = y / float(n - 1)
        grad = 0.86 + 0.20 * v
        for x in range(n):
            u = x / float(n - 1)
            if kind == "cloth":
                weave = 0.015 * math.sin(u * math.tau * 12.0) * math.sin(v * math.tau * 12.0)
                val = grad + weave
                mr, mg, mb = val * 1.01, val * 1.00, val * 0.98
            elif kind == "skin":
                val = 0.90 + 0.14 * v
                mr, mg, mb = val * 1.02, val * 0.99, val * 0.96
            elif kind == "leather":
                val = 0.84 + 0.22 * v + 0.012 * math.sin(u * math.tau * 6.0 + v * 5.0)
                mr, mg, mb = val * 1.01, val * 0.99, val * 0.97
            elif kind == "wood":
                grain = 0.04 * math.sin(u * math.tau * 5.0 + 0.5 * math.sin(v * math.tau * 2.0))
                val = grad + grain
                mr, mg, mb = val * 1.02, val * 0.99, val * 0.95
            elif kind == "metal":
                band = 0.08 * math.exp(-((v - 0.68) ** 2) / 0.04)
                val = 0.86 + 0.16 * v + band
                mr, mg, mb = val * 0.99, val * 1.00, val * 1.02
            else:
                strand = 0.025 * math.sin(u * math.tau * 16.0)
                val = 0.88 + 0.16 * v + strand
                mr, mg, mb = val, val, val
            i = (y * n + x) * 4
            px[i]     = max(0.0, min(1.0, br * mr))
            px[i + 1] = max(0.0, min(1.0, bg * mg))
            px[i + 2] = max(0.0, min(1.0, bb * mb))
            px[i + 3] = 1.0

    img = bpy.data.images.new(f"PT_{name}", width=n, height=n, alpha=False)
    img.pixels.foreach_set(px)
    img.pack()
    return img


def make_mat(name, hex_col, roughness=0.82, metallic=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    rgba = hex_to_rgba(hex_col)
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic

    kind = TEX_KIND.get(name)
    if kind:
        tex_img = _build_colored_painterly_tex(name, hex_col, kind)
        t_node = nt.nodes.new("ShaderNodeTexImage")
        t_node.image = tex_img
        nt.links.new(t_node.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def shade_smooth(obj):
    if obj.type != "MESH":
        return
    for p in obj.data.polygons:
        p.use_smooth = True


def add_part(parts, bone_name, obj, mat, weights=None):
    """Register mesh part with either single bone_name or per-vertex weight list [(bname, w), ...]."""
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)
    shade_smooth(obj)
    parts.append((bone_name, obj, weights))
    return obj


# ═══════════════════════════════════════════════════════════════════════════════
# CLEAN GEOMETRY BUILDERS (Smooth organic forms, zero pinched sausage gaps!)
# ═══════════════════════════════════════════════════════════════════════════════
def make_loft(name, rings, segs=18, cap_bottom=True, cap_top=True, dome_bottom=0.0, dome_top=0.0):
    """
    Create a smooth lofted mesh from rings: [(z, rx, ry, cx, cy[, mod_fn]), ...].
    Optional dome_bottom / dome_top adds rounded polar caps instead of flat disks.
    """
    bm = bmesh.new()
    ring_verts = []
    for r in rings:
        z, rx, ry, cx, cy = r[:5]
        mod_fn = r[5] if len(r) > 5 else None
        verts = []
        for s in range(segs):
            a = (s / segs) * math.tau
            sc = mod_fn(a) if mod_fn else 1.0
            verts.append(bm.verts.new((cx + math.cos(a) * rx * sc, cy + math.sin(a) * ry * sc, z)))
        ring_verts.append(verts)
    for ri in range(len(ring_verts) - 1):
        r0, r1 = ring_verts[ri], ring_verts[ri + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    if cap_bottom and ring_verts:
        z0, _, _, cx0, cy0 = rings[0][:5]
        c = bm.verts.new((cx0, cy0, z0 - dome_bottom))
        r0 = ring_verts[0]
        for s in range(segs):
            bm.faces.new((c, r0[(s + 1) % segs], r0[s]))
    if cap_top and ring_verts:
        zt, _, _, cxt, cyt = rings[-1][:5]
        c = bm.verts.new((cxt, cyt, zt + dome_top))
        rt = ring_verts[-1]
        for s in range(segs):
            bm.faces.new((c, rt[s], rt[(s + 1) % segs]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def make_tube(name, points, radii, segs=14, cap_start=True, cap_end=True, round_caps=True):
    """Smooth parallel-transport tube along 3D polyline with optional rounded end caps."""
    bm = bmesh.new()
    pts = [Vector(p) for p in points]
    n = len(pts)
    tangents = []
    for i in range(n):
        if i == 0:
            t = (pts[1] - pts[0]).normalized()
        elif i == n - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = (pts[i + 1] - pts[i - 1]).normalized()
        if t.length < 1e-6:
            t = Vector((0, 0, 1))
        tangents.append(t)

    ref = Vector((0, 0, 1)) if abs(tangents[0].z) < 0.92 else Vector((1, 0, 0))
    u = tangents[0].cross(ref).normalized()
    v = tangents[0].cross(u).normalized()
    frames = [(u, v)]
    for i in range(1, n):
        t_prev, t_curr = tangents[i - 1], tangents[i]
        axis = t_prev.cross(t_curr)
        if axis.length > 1e-5:
            ang = math.acos(max(-1.0, min(1.0, t_prev.dot(t_curr))))
            rot = Matrix.Rotation(ang, 3, axis.normalized())
            u = (rot @ u).normalized()
            v = t_curr.cross(u).normalized()
        frames.append((u, v))

    rings = []
    for i in range(n):
        r = radii[i]
        ru, rv = (r[0], r[1]) if isinstance(r, (tuple, list)) else (r, r)
        fu, fv = frames[i]
        rv_list = []
        for s in range(segs):
            a = (s / segs) * math.tau
            pos = pts[i] + fu * (math.cos(a) * ru) + fv * (math.sin(a) * rv)
            rv_list.append(bm.verts.new(pos))
        rings.append(rv_list)

    for i in range(n - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))

    if cap_start:
        r0_val = radii[0][0] if isinstance(radii[0], (tuple, list)) else radii[0]
        off = -tangents[0] * (r0_val * 0.45) if round_caps else Vector((0, 0, 0))
        c = bm.verts.new(pts[0] + off)
        for s in range(segs):
            bm.faces.new((c, rings[0][(s + 1) % segs], rings[0][s]))
    if cap_end:
        rn_val = radii[-1][0] if isinstance(radii[-1], (tuple, list)) else radii[-1]
        off = tangents[-1] * (rn_val * 0.45) if round_caps else Vector((0, 0, 0))
        c = bm.verts.new(pts[-1] + off)
        for s in range(segs):
            bm.faces.new((c, rings[-1][s], rings[-1][(s + 1) % segs]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def make_box(name, size, loc, rot_deg=(0, 0, 0), bevel=0.008):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, min(size) * 0.38), segments=2, affect="EDGES")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler([math.radians(a) for a in rot_deg], "XYZ")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def make_cyl(name, r1, r2, depth, loc, rot_deg=(0, 0, 0), segs=12):
    bpy.ops.mesh.primitive_cone_add(vertices=segs, radius1=r1, radius2=r2, depth=depth, location=loc,
                                    rotation=[math.radians(a) for a in rot_deg])
    obj = bpy.context.active_object
    obj.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def make_sphere(name, radius, loc, scale=(1, 1, 1), rot_deg=(0, 0, 0), segs=16, rings=12):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=radius, location=loc,
                                         rotation=[math.radians(a) for a in rot_deg])
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = Vector(scale)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def rot_z(pt, deg):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    return Vector((pt[0] * c - pt[1] * s, pt[0] * s + pt[1] * c, pt[2]))


# ═══════════════════════════════════════════════════════════════════════════════
# ANALYTICAL 2-BONE IK SOLVER (100% Verified Weapon Grips — Elbows ALWAYS Natural!)
# ═══════════════════════════════════════════════════════════════════════════════
def solve_2bone_ik(shoulder, target, len1, len2, pole_dir):
    """
    Solve exact analytical 2-bone IK for shoulder -> elbow -> target.
    pole_dir hints the bend direction (pointing DOWN and OUTWARD so elbows NEVER block face!).
    """
    sh = Vector(shoulder)
    tg = Vector(target)
    diff = tg - sh
    dist = diff.length
    if dist < 1e-5:
        return sh + pole_dir.normalized() * len1

    # Clamp reachable distance cleanly so triangles are always valid
    min_d = abs(len1 - len2) + 0.015
    max_d = (len1 + len2) - 0.015
    d = max(min_d, min(max_d, dist))
    fwd = diff / dist

    cos_a = (len1 * len1 + d * d - len2 * len2) / (2.0 * len1 * d)
    cos_a = max(-1.0, min(1.0, cos_a))
    sin_a = math.sqrt(max(0.0, 1.0 - cos_a * cos_a))

    # Project pole_dir perpendicular to fwd
    bend = pole_dir - fwd * pole_dir.dot(fwd)
    if bend.length < 1e-5:
        bend = Vector((0, 0, -1)) - fwd * (-fwd.z)
    bend.normalize()

    elbow = sh + fwd * (len1 * cos_a) + bend * (len1 * sin_a)
    return elbow


# ═══════════════════════════════════════════════════════════════════════════════
# WEAPON BUILDERS (Exact local pistol grip + forward handguard grip returned!)
# ═══════════════════════════════════════════════════════════════════════════════
def build_weapon_parts(parts, bone_name, weapon_type, origin, fwd_dir, mats):
    """
    Build chunky stylized weapon in local space (buttstock at y=+0.20, pistol grip at y=0, barrel pointing -Y),
    orient at origin along fwd_dir, and return (right_grip_world, left_grip_world).
    """
    fwd = fwd_dir.normalized()
    y_axis = -fwd
    z_axis = Vector((0, 0, 1))
    x_axis = y_axis.cross(z_axis).normalized()
    z_axis = x_axis.cross(y_axis).normalized()
    wmat = Matrix((
        (x_axis.x, y_axis.x, z_axis.x, origin.x),
        (x_axis.y, y_axis.y, z_axis.y, origin.y),
        (x_axis.z, y_axis.z, z_axis.z, origin.z),
        (0.0, 0.0, 0.0, 1.0),
    ))

    def wp(local_pt):
        return wmat @ Vector(local_pt)

    def add_w(obj, mat):
        obj.matrix_world = wmat @ obj.matrix_world
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        add_part(parts, bone_name, obj, mat)

    gun_dark = mats["gun_metal"]
    gun_mid = mats["gun_mid"]
    gun_wood = mats["gun_wood"]
    accent = mats.get("weapon_accent", gun_mid)

    if weapon_type in ("m16", "m4", "ak47", "ak_gold"):
        is_ak = weapon_type in ("ak47", "ak_gold")
        stock_mat = accent if weapon_type == "ak_gold" else (gun_wood if is_ak else gun_dark)
        hg_mat = gun_wood if is_ak else gun_mid
        rec_mat = accent if weapon_type == "ak_gold" else gun_dark

        # Chunky readable stylized rifle receiver
        add_w(make_box("W_Rec", (0.056, 0.25, 0.080), (0, -0.05, 0.02), bevel=0.008), rec_mat)
        # Buttstock
        add_w(make_box("W_Stock", (0.048, 0.21, 0.096), (0, 0.16, -0.008), rot_deg=(-4, 0, 0), bevel=0.009), stock_mat)
        # Pistol grip
        add_w(make_box("W_Grip", (0.042, 0.052, 0.105), (0, 0.025, -0.058), rot_deg=(18, 0, 0), bevel=0.007), gun_dark)
        # Curved Magazine (bold readable silhouette!)
        mag_pts = [(0, -0.095, -0.015), (0, -0.108, -0.108), (0, -0.142, -0.190)]
        add_w(make_tube("W_Mag", mag_pts, [(0.020, 0.036), (0.019, 0.034), (0.018, 0.030)], segs=8), gun_mid if not is_ak else stock_mat)
        # Handguard
        add_w(make_box("W_HG", (0.056, 0.25, 0.066), (0, -0.29, 0.022), bevel=0.009), hg_mat)
        # Barrel + Muzzle brake
        add_w(make_cyl("W_Barrel", 0.016, 0.014, 0.34, (0, -0.52, 0.026), rot_deg=(90, 0, 0), segs=10), gun_dark)
        add_w(make_cyl("W_Muzzle", 0.021, 0.019, 0.058, (0, -0.70, 0.026), rot_deg=(90, 0, 0), segs=10), gun_mid)
        # Front sight post
        add_w(make_box("W_FSight", (0.018, 0.032, 0.062), (0, -0.54, 0.066), bevel=0.003), gun_dark)
        if not is_ak:
            add_w(make_box("W_Handle", (0.030, 0.16, 0.042), (0, -0.05, 0.078), bevel=0.005), gun_dark)
        else:
            add_w(make_cyl("W_Gas", 0.013, 0.013, 0.16, (0, -0.34, 0.060), rot_deg=(90, 0, 0), segs=8), gun_dark)
        return wp((0, 0.025, -0.058)), wp((0, -0.27, -0.018))

    elif weapon_type in ("sniper", "sniper_heavy"):
        extra = 0.15 if weapon_type == "sniper_heavy" else 0.0
        add_w(make_box("W_Rec", (0.058, 0.28, 0.082), (0, -0.06, 0.02), bevel=0.008), gun_dark)
        add_w(make_box("W_Stock", (0.048, 0.23, 0.100), (0, 0.17, -0.005), bevel=0.009), gun_mid)
        add_w(make_box("W_Grip", (0.042, 0.052, 0.105), (0, 0.025, -0.058), rot_deg=(18, 0, 0), bevel=0.007), gun_dark)
        add_w(make_box("W_Mag", (0.036, 0.076, 0.115), (0, -0.10, -0.065), bevel=0.005), gun_mid)
        add_w(make_box("W_HG", (0.056, 0.29, 0.064), (0, -0.32, 0.020), bevel=0.009), gun_mid)
        add_w(make_cyl("W_Barrel", 0.018, 0.016, 0.44 + extra, (0, -0.61 - extra * 0.5, 0.026), rot_deg=(90, 0, 0), segs=10), gun_dark)
        add_w(make_cyl("W_Supp", 0.027, 0.027, 0.16, (0, -0.83 - extra, 0.026), rot_deg=(90, 0, 0), segs=12), gun_mid)
        add_w(make_cyl("W_Scope", 0.025, 0.030, 0.28, (0, -0.09, 0.098), rot_deg=(90, 0, 0), segs=12), gun_dark)
        add_w(make_cyl("W_ScopeLens", 0.032, 0.027, 0.05, (0, -0.23, 0.098), rot_deg=(90, 0, 0), segs=12), gun_mid)
        add_w(make_box("W_Mount1", (0.024, 0.026, 0.042), (0, -0.02, 0.070), bevel=0.003), gun_mid)
        add_w(make_box("W_Mount2", (0.024, 0.026, 0.042), (0, -0.15, 0.070), bevel=0.003), gun_mid)
        return wp((0, 0.025, -0.058)), wp((0, -0.28, -0.018))

    elif weapon_type == "lmg":
        add_w(make_box("W_Rec", (0.080, 0.34, 0.100), (0, -0.08, 0.02), bevel=0.009), gun_dark)
        add_w(make_box("W_Stock", (0.058, 0.20, 0.100), (0, 0.17, 0.00), bevel=0.008), gun_wood)
        add_w(make_box("W_Grip", (0.044, 0.054, 0.112), (0, 0.03, -0.062), rot_deg=(16, 0, 0), bevel=0.007), gun_dark)
        add_w(make_box("W_AmmoBox", (0.112, 0.145, 0.140), (-0.02, -0.12, -0.088), bevel=0.009), mats["vest_alt"])
        belt_pts = [(-0.065, -0.12, -0.04), (-0.088, -0.10, 0.01), (-0.042, -0.10, 0.045)]
        add_w(make_tube("W_Belt", belt_pts, [0.022, 0.022, 0.020], segs=8), mats["brass"])
        add_w(make_cyl("W_Shroud", 0.029, 0.027, 0.28, (0, -0.36, 0.030), rot_deg=(90, 0, 0), segs=12), gun_mid)
        add_w(make_cyl("W_Barrel", 0.020, 0.018, 0.30, (0, -0.60, 0.030), rot_deg=(90, 0, 0), segs=10), gun_dark)
        add_w(make_cyl("W_Muzzle", 0.026, 0.022, 0.06, (0, -0.76, 0.030), rot_deg=(90, 0, 0), segs=10), gun_mid)
        add_w(make_box("W_ForeGrip", (0.036, 0.040, 0.110), (0.04, -0.30, -0.025), rot_deg=(0, 0, 15), bevel=0.006), gun_dark)
        return wp((0, 0.03, -0.062)), wp((0.04, -0.30, -0.025))

    elif weapon_type == "rpg":
        add_w(make_cyl("W_Tube", 0.034, 0.034, 0.84, (0, 0.02, 0.0), rot_deg=(90, 0, 0), segs=14), gun_mid)
        add_w(make_cyl("W_Heat", 0.042, 0.042, 0.26, (0, 0.06, 0.0), rot_deg=(90, 0, 0), segs=14), gun_wood)
        add_w(make_cyl("W_Exhaust", 0.060, 0.034, 0.16, (0, 0.48, 0.0), rot_deg=(90, 0, 0), segs=14), gun_dark)
        add_w(make_cyl("W_WarStem", 0.026, 0.026, 0.14, (0, -0.46, 0.0), rot_deg=(90, 0, 0), segs=12), mats["rpg_green"])
        add_w(make_cyl("W_WarRear", 0.026, 0.072, 0.10, (0, -0.56, 0.0), rot_deg=(90, 0, 0), segs=14), mats["rpg_green"])
        add_w(make_cyl("W_WarNose", 0.072, 0.016, 0.16, (0, -0.68, 0.0), rot_deg=(90, 0, 0), segs=14), mats["rpg_green"])
        add_w(make_cyl("W_WarTip", 0.016, 0.010, 0.05, (0, -0.78, 0.0), rot_deg=(90, 0, 0), segs=10), gun_mid)
        add_w(make_box("W_Grip1", (0.038, 0.048, 0.115), (0, -0.24, -0.075), rot_deg=(12, 0, 0), bevel=0.006), gun_wood)
        add_w(make_box("W_Grip2", (0.038, 0.048, 0.110), (0, -0.04, -0.072), rot_deg=(8, 0, 0), bevel=0.006), gun_dark)
        return wp((0, -0.04, -0.082)), wp((0, -0.24, -0.082))

    else:
        # Shotgun / SMG
        add_w(make_box("W_Rec", (0.054, 0.23, 0.078), (0, -0.04, 0.02), bevel=0.008), gun_dark)
        add_w(make_box("W_Stock", (0.044, 0.19, 0.088), (0, 0.15, -0.006), bevel=0.008), gun_mid)
        add_w(make_box("W_Grip", (0.040, 0.050, 0.105), (0, 0.02, -0.058), rot_deg=(16, 0, 0), bevel=0.006), gun_dark)
        if weapon_type == "shotgun":
            add_w(make_cyl("W_Barrel", 0.019, 0.019, 0.42, (0, -0.34, 0.034), rot_deg=(90, 0, 0), segs=10), gun_dark)
            add_w(make_cyl("W_MagTube", 0.016, 0.016, 0.36, (0, -0.31, 0.000), rot_deg=(90, 0, 0), segs=10), gun_mid)
            add_w(make_cyl("W_Pump", 0.028, 0.028, 0.16, (0, -0.28, -0.002), rot_deg=(90, 0, 0), segs=12), gun_wood)
            return wp((0, 0.02, -0.058)), wp((0, -0.27, -0.018))
        else:
            # SMG
            add_w(make_box("W_Mag", (0.030, 0.044, 0.175), (0, -0.10, -0.085), rot_deg=(-8, 0, 0), bevel=0.004), gun_mid)
            add_w(make_box("W_HG", (0.052, 0.16, 0.060), (0, -0.22, 0.022), bevel=0.008), gun_dark)
            add_w(make_cyl("W_Barrel", 0.016, 0.015, 0.18, (0, -0.36, 0.026), rot_deg=(90, 0, 0), segs=10), gun_dark)
            return wp((0, 0.02, -0.058)), wp((0, -0.22, -0.018))


# ═══════════════════════════════════════════════════════════════════════════════
# CLEAN LAYERED HEADGEAR (Sized directly for the chunky rounded head — NO post-scaling!)
# ═══════════════════════════════════════════════════════════════════════════════
def build_headgear(parts, cfg, hz, mats):
    hg = cfg["headgear"]
    # Head radius is ~0.168 (x), ~0.170 (y), ~0.185 (z) centered at (0, 0, hz)

    if hg in ("turban", "turban_emir"):
        # Iconic hand-sculpted layered Desert Ribat turban (matching Image 2!)
        is_emir = hg == "turban_emir"
        # Soft rounded dome crown
        dome = make_sphere("TurbDome", 0.182, (0, 0.010, hz + 0.125),
                           scale=(1.04, 1.06, 0.92 if not is_emir else 1.12), segs=20, rings=12)
        add_part(parts, "Head", dome, mats["headgear"])
        # 3 clean overlapping diagonal cloth wrap bands curving organically around the brow & crown
        bands = [
            (0.118, 0.186, 0.190, 0.048, -6, -11, mats["headgear"]),
            (0.165, 0.190, 0.194, 0.048, +8, +10, mats["headgear_dk"]),
            (0.212, 0.162, 0.166, 0.044, -6,  -8, mats["headgear"]),
        ]
        if is_emir:
            bands.append((0.256, 0.130, 0.134, 0.040, +6, +7, mats["headgear_dk"]))
        for ci, (dz, rx, ry, tr, rx_deg, ry_deg, m) in enumerate(bands):
            rot_m = Euler((math.radians(rx_deg), math.radians(ry_deg), 0), "XYZ").to_matrix()
            pts = []
            for k in range(25):
                a = (k / 24.0) * math.tau
                p = rot_m @ Vector((math.cos(a) * rx, math.sin(a) * ry, 0))
                pts.append(p + Vector((0, 0.012, hz + dz)))
            add_part(parts, "Head", make_tube(f"TCoil_{ci}", pts, [(tr, tr * 0.80)] * 25, segs=12, cap_start=False, cap_end=False), m)
        # Neat draped turban tail at back-left neck (just like Image 2!)
        tail_pts = [(0.115, 0.125, hz + 0.05), (0.130, 0.145, hz - 0.04), (0.115, 0.155, hz - 0.13)]
        add_part(parts, "Head", make_tube("TurbTail", tail_pts, [(0.048, 0.022), (0.044, 0.020), (0.032, 0.016)], segs=10), mats["headgear_dk"])
        if is_emir:
            pts = [(math.cos(k / 24 * math.tau) * 0.200, math.sin(k / 24 * math.tau) * 0.204 + 0.010, hz + 0.135) for k in range(25)]
            add_part(parts, "Head", make_tube("EmirGold", pts, [0.018] * 25, segs=8, cap_start=False, cap_end=False), mats["brass"])
            add_part(parts, "Head", make_sphere("EmirJewel", 0.036, (0, -0.206, hz + 0.195), scale=(0.85, 0.65, 1.35)), mats["brass"])

    elif hg in ("keffiyeh_wrap", "keffiyeh_mask"):
        is_mask = hg == "keffiyeh_mask"
        # Soft rounded keffiyeh headcloth + agal rings
        crown = make_sphere("KefCrown", 0.184, (0, 0.012, hz + 0.095), scale=(1.04, 1.06, 0.90), segs=20, rings=12)
        add_part(parts, "Head", crown, mats["headgear"])
        # Side cloth drapes framing jaw
        for side in (-1, 1):
            d_pts = [
                (side * 0.165, 0.025, hz + 0.095),
                (side * 0.178, 0.038, hz - 0.015),
                (side * 0.158, 0.048, hz - 0.125),
            ]
            add_part(parts, "Head", make_tube(f"KefSide_{side}", d_pts, [(0.056, 0.072), (0.052, 0.068), (0.044, 0.054)], segs=10), mats["headgear"])
        # Back drape
        b_pts = [(0, 0.165, hz + 0.08), (0, 0.178, hz - 0.03), (0, 0.165, hz - 0.14)]
        add_part(parts, "Head", make_tube("KefBack", b_pts, [(0.135, 0.045), (0.145, 0.042), (0.130, 0.036)], segs=12), mats["headgear"])
        # Double black agal headband
        for ai, dz in enumerate((0.122, 0.158)):
            pts = [(math.cos(k / 24 * math.tau) * 0.186, math.sin(k / 24 * math.tau) * 0.190 + 0.012, hz + dz) for k in range(25)]
            add_part(parts, "Head", make_tube(f"Agal_{ai}", pts, [0.020] * 25, segs=8, cap_start=False, cap_end=False), mats["headgear_dk"])
        if is_mask:
            # Lower face cloth mask cleanly covering nose/mouth/chin
            mask = make_sphere("MaskWrap", 0.176, (0, -0.012, hz - 0.055), scale=(1.01, 1.05, 0.72), segs=18, rings=10)
            add_part(parts, "Head", mask, mats["headgear"])

    elif hg == "pakol_hat":
        # Rounded rolled-brim Afghan wool pakol
        crown = make_sphere("PakolCrown", 0.185, (0, 0.008, hz + 0.135), scale=(1.08, 1.06, 0.62), segs=20, rings=10)
        add_part(parts, "Head", crown, mats["headgear"])
        pts = [(math.cos(k / 24 * math.tau) * 0.194, math.sin(k / 24 * math.tau) * 0.194 + 0.008, hz + 0.118) for k in range(25)]
        add_part(parts, "Head", make_tube("PakolRoll", pts, [(0.044, 0.036)] * 25, segs=12, cap_start=False, cap_end=False), mats["headgear_dk"])

    elif hg == "boonie_hat":
        crown = make_loft("BoonieCrown", [
            (hz + 0.088, 0.178, 0.182, 0, 0.006),
            (hz + 0.175, 0.168, 0.172, 0, 0.006),
            (hz + 0.215, 0.120, 0.125, 0, 0.006),
        ], segs=20, dome_top=0.020)
        add_part(parts, "Head", crown, mats["headgear"])
        brim = make_loft("BoonieBrim", [
            (hz + 0.082, 0.275, 0.275, 0, 0.002, lambda a: 1.0 + 0.04 * math.sin(a * 2.0)),
            (hz + 0.105, 0.178, 0.182, 0, 0.006),
        ], segs=24)
        add_part(parts, "Head", brim, mats["headgear"])
        band = make_loft("BoonieBand", [
            (hz + 0.105, 0.182, 0.186, 0, 0.006),
            (hz + 0.135, 0.180, 0.184, 0, 0.006),
        ], segs=20)
        add_part(parts, "Head", band, mats["headgear_dk"])

    elif hg == "patrol_cap":
        crown = make_sphere("CapCrown", 0.178, (0, 0.008, hz + 0.115), scale=(1.02, 1.04, 0.68), segs=18, rings=10)
        add_part(parts, "Head", crown, mats["headgear"])
        add_part(parts, "Head", make_box("CapBrim", (0.215, 0.145, 0.024), (0, -0.195, hz + 0.088), rot_deg=(12, 0, 0), bevel=0.008), mats["headgear_dk"])

    elif hg in ("tactical_helmet", "boss_helmet"):
        is_boss_h = hg == "boss_helmet"
        dome = make_sphere("HelmDome", 0.194 if is_boss_h else 0.186, (0, 0.010, hz + 0.095),
                           scale=(1.04, 1.08, 0.88), segs=20, rings=12)
        add_part(parts, "Head", dome, mats["headgear"])
        # Helmet rim
        pts = [(math.cos(k / 24 * math.tau) * 0.192, math.sin(k / 24 * math.tau) * 0.198 + 0.010, hz + 0.068) for k in range(25)]
        add_part(parts, "Head", make_tube("HelmRim", pts, [0.020] * 25, segs=8, cap_start=False, cap_end=False), mats["headgear_dk"])
        if is_boss_h:
            # Heavy ballistic visor + jaw guard
            add_part(parts, "Head", make_box("BossVisor", (0.265, 0.060, 0.095), (0, -0.185, hz + 0.028), bevel=0.014), mats["goggles"])
            add_part(parts, "Head", make_box("BossJaw", (0.240, 0.085, 0.105), (0, -0.165, hz - 0.075), bevel=0.016), mats["headgear_dk"])
        else:
            # Tactical goggles resting on helmet brow
            for side in (-1, 1):
                add_part(parts, "Head", make_box(f"HelmGog_{side}", (0.074, 0.044, 0.056), (side * 0.058, -0.185, hz + 0.125), bevel=0.010), mats["goggles"])

    elif hg == "beret":
        beret = make_sphere("BeretTop", 0.188, (0.026, 0.008, hz + 0.145),
                            scale=(1.12, 1.04, 0.56), rot_deg=(0, 14, 0), segs=20, rings=10)
        add_part(parts, "Head", beret, mats["headgear"])
        pts = [(math.cos(k / 24 * math.tau) * 0.175, math.sin(k / 24 * math.tau) * 0.178 + 0.006, hz + 0.095) for k in range(25)]
        add_part(parts, "Head", make_tube("BeretBand", pts, [0.016] * 25, segs=8, cap_start=False, cap_end=False), mats["leather"])
        add_part(parts, "Head", make_sphere("BeretBadge", 0.026, (-0.065, -0.178, hz + 0.132), scale=(0.9, 0.45, 1.15)), mats["brass"])

    elif hg == "bandanna":
        # Thick hair crown + bold red/crimson headband with trailing knot
        hair = make_sphere("HairTop", 0.176, (0, 0.008, hz + 0.105), scale=(1.02, 1.04, 0.78), segs=18, rings=10)
        add_part(parts, "Head", hair, mats["hair"])
        pts = [(math.cos(k / 24 * math.tau) * 0.178, math.sin(k / 24 * math.tau) * 0.182 + 0.006, hz + 0.095) for k in range(25)]
        add_part(parts, "Head", make_tube("BandRing", pts, [(0.028, 0.038)] * 25, segs=10, cap_start=False, cap_end=False), mats["headgear"])
        t1 = [(0.03, 0.185, hz + 0.085), (0.08, 0.215, hz + 0.015), (0.11, 0.225, hz - 0.065)]
        t2 = [(-0.02, 0.185, hz + 0.085), (-0.06, 0.212, hz + 0.025), (-0.08, 0.222, hz - 0.045)]
        add_part(parts, "Head", make_tube("BandTail1", t1, [0.024, 0.020, 0.014], segs=8), mats["headgear"])
        add_part(parts, "Head", make_tube("BandTail2", t2, [0.022, 0.018, 0.012], segs=8), mats["headgear_dk"])

    elif hg == "ghillie_hood":
        hood = make_sphere("SniperHood", 0.202, (0, 0.024, hz + 0.075), scale=(1.04, 1.08, 1.06), segs=20, rings=12)
        add_part(parts, "Head", hood, mats["headgear"])
        add_part(parts, "Head", make_box("HoodBrow", (0.275, 0.110, 0.048), (0, -0.158, hz + 0.118), rot_deg=(16, 0, 0), bevel=0.014), mats["headgear_dk"])
        mask = make_sphere("HoodMask", 0.174, (0, -0.010, hz - 0.055), scale=(1.01, 1.05, 0.68), segs=18, rings=10)
        add_part(parts, "Head", mask, mats["headgear_dk"])

    else:
        # Rugged sculpted hair
        hair = make_sphere("BareHair", 0.180, (0, 0.012, hz + 0.095), scale=(1.03, 1.05, 0.85), segs=18, rings=10)
        add_part(parts, "Head", hair, mats["hair"])


# ═══════════════════════════════════════════════════════════════════════════════
# MAIN WARRIOR BUILDER (Chunky Stylized Desert Ribat Fighter — Image 2 Style!)
# ═══════════════════════════════════════════════════════════════════════════════
def build_warrior(cfg):
    clear_scene()
    _TEX_CACHE.clear()
    parts = []

    w_mult = cfg.get("w_mult", 1.0)
    h_mult = cfg.get("h_mult", 1.0)
    twist = cfg.get("twist_deg", 26.0)
    is_boss = cfg.get("is_boss", False)

    mats = {
        "shirt":         make_mat("shirt",         cfg["shirt"],        roughness=0.84),
        "shirt_dk":      make_mat("shirt_dk",      cfg["shirt_dk"],     roughness=0.86),
        "pants":         make_mat("pants",         cfg["pants"],        roughness=0.86),
        "vest":          make_mat("vest",          cfg["vest"],         roughness=0.84),
        "vest_alt":      make_mat("vest_alt",      cfg["vest_alt"],     roughness=0.84),
        "headgear":      make_mat("headgear",      cfg["headgear_col"], roughness=0.85),
        "headgear_dk":   make_mat("headgear_dk",   cfg["headgear_dk"],  roughness=0.86),
        "scarf":         make_mat("scarf",         cfg["scarf_col"],    roughness=0.86),
        "cloak":         make_mat("cloak",         cfg.get("cloak_col", cfg["headgear_dk"]), roughness=0.85),
        "skin":          make_mat("skin",          cfg.get("skin", "#D69E72"), roughness=0.68),
        "skin_warm":     make_mat("skin_warm",     cfg.get("skin_warm", "#C2865A"), roughness=0.70),
        "hair":          make_mat("hair",          cfg.get("hair", "#1E1916"), roughness=0.86),
        "eye_white":     make_mat("eye_white",     "#FAF7F0",           roughness=0.35),
        "pupil":         make_mat("pupil",         "#121010",           roughness=0.25),
        "leather":       make_mat("leather",       "#4A3422",           roughness=0.74),
        "boot":          make_mat("boot",          "#3C2818",           roughness=0.72),
        "sole":          make_mat("sole",          "#221812",           roughness=0.82),
        "brass":         make_mat("brass",         "#C9A044",           roughness=0.32, metallic=0.65),
        "gun_metal":     make_mat("gun_metal",     "#272B30",           roughness=0.38, metallic=0.68),
        "gun_mid":       make_mat("gun_mid",       "#43484F",           roughness=0.44, metallic=0.58),
        "gun_wood":      make_mat("gun_wood",      "#7C4826",           roughness=0.68),
        "rpg_green":     make_mat("rpg_green",     "#4B5D36",           roughness=0.58),
        "goggles":       make_mat("goggles",       "#1D2630",           roughness=0.20, metallic=0.35),
        "weapon_accent": make_mat("weapon_accent", cfg.get("weapon_accent", "#C9A044"), roughness=0.30, metallic=0.75),
    }

    # Chunky heroic proportions (~4.4 heads tall, grounded bent-knee combat crouch!)
    Z_ANKLE = 0.14 * h_mult
    Z_KNEE  = 0.43 * h_mult
    Z_HIP   = 0.70 * h_mult
    Z_WAIST = 0.80 * h_mult
    Z_CHEST = 1.12 * h_mult
    Z_SHLDR = 1.19 * h_mult
    Z_NECK  = 1.25 * h_mult
    Z_HEAD  = 1.46 * h_mult  # Big expressive chunky head!

    # ── 1. CONTINUOUS BENT-KNEE CARGO PANTS & CHUNKY ROUNDED BOOTS ──
    # Lead Left leg (+X, stepped forward -Y); Trailing Right leg (-X, braced back +Y)
    hip_l = rot_z((+0.135 * w_mult,  0.00, Z_HIP), twist * 0.45)
    hip_r = rot_z((-0.135 * w_mult,  0.00, Z_HIP), twist * 0.45)
    knee_l = Vector((+0.220 * w_mult, -0.205, Z_KNEE))
    knee_r = Vector((-0.225 * w_mult, +0.125, Z_KNEE))
    ank_l  = Vector((+0.225 * w_mult, -0.145, Z_ANKLE))
    ank_r  = Vector((-0.240 * w_mult, +0.145, Z_ANKLE))

    leg_specs = [
        ("L", hip_l, knee_l, ank_l, -14.0),
        ("R", hip_r, knee_r, ank_r, +26.0),
    ]
    loose_pants = cfg.get("upper_style") == "tunic_kameez"
    thigh_r = (0.146 if loose_pants else 0.138) * w_mult
    knee_rad = (0.126 if loose_pants else 0.118) * w_mult
    shin_r  = (0.120 if loose_pants else 0.112) * w_mult

    for sname, hp, kn, ak, foot_yaw in leg_specs:
        # ONE continuous smooth pant leg from deep inside hip -> mid-thigh -> bent knee -> calf -> ankle cuff!
        p0 = hp + Vector((0, 0, +0.06))
        p1 = hp.lerp(kn, 0.48) + Vector((0, -0.015, 0))
        p2 = hp.lerp(kn, 0.85) + Vector((0, -0.018, 0))
        p3 = kn + Vector((0, -0.020, 0))
        p4 = kn.lerp(ak, 0.20)
        p5 = kn.lerp(ak, 0.62)
        p6 = ak + Vector((0, 0, +0.01))
        leg_pts = [p0, p1, p2, p3, p4, p5, p6]
        leg_rads = [
            thigh_r * 1.12,
            thigh_r * 1.04,
            knee_rad * 1.04,
            knee_rad * 1.02,
            shin_r * 1.04,
            shin_r * 1.06,  # subtle baggy cargo cuff just above boot!
            shin_r * 0.84,  # tucks cleanly into boot collar!
        ]
        leg_obj = make_tube(f"LegPant_{sname}", leg_pts, leg_rads, segs=16, cap_start=True, cap_end=True, round_caps=False)
        # Smooth per-vertex weights between Thigh and Shin so knee bends cleanly with ZERO seam!
        w_map = []
        for vtx in leg_obj.data.vertices:
            z = vtx.co.z
            if z > Z_KNEE + 0.05:
                w_map.append([(f"Thigh_{sname}", 1.0)])
            elif z < Z_KNEE - 0.05:
                w_map.append([(f"Shin_{sname}", 1.0)])
            else:
                t = (z - (Z_KNEE - 0.05)) / 0.10
                w_map.append([(f"Thigh_{sname}", t), (f"Shin_{sname}", 1.0 - t)])
        add_part(parts, f"Thigh_{sname}", leg_obj, mats["pants"], weights=w_map)

        # Cargo bellows pocket cleanly sculpted on outer thigh
        if not loose_pants:
            side_x = 1.0 if sname == "L" else -1.0
            pm = hp.lerp(kn, 0.45) + Vector((side_x * thigh_r * 0.82, 0.0, 0.0))
            add_part(parts, f"Thigh_{sname}", make_box(f"Pocket_{sname}", (0.048, 0.110, 0.130), pm, rot_deg=(0, 0, foot_yaw), bevel=0.012), mats["pants"])

        # Chunky rounded dark-brown desert boot (matching Image 2!)
        fdir = Vector((math.sin(math.radians(foot_yaw)), -math.cos(math.radians(foot_yaw)), 0.0))
        boot_c = Vector((ak.x, ak.y, 0.072)) + fdir * 0.052
        add_part(parts, f"Shin_{sname}", make_box(f"BootUpper_{sname}", (0.168 * w_mult, 0.305, 0.136), boot_c, rot_deg=(0, 0, foot_yaw), bevel=0.036), mats["boot"])
        # Rounded toe cap
        toe_c = boot_c + fdir * 0.115 + Vector((0, 0, -0.010))
        add_part(parts, f"Shin_{sname}", make_sphere(f"BootToe_{sname}", 0.082 * w_mult, toe_c, scale=(1.02, 1.10, 0.78), rot_deg=(0, 0, foot_yaw), segs=14, rings=10), mats["boot"])
        # Thick rounded sole
        add_part(parts, f"Shin_{sname}", make_box(f"BootSole_{sname}", (0.184 * w_mult, 0.335, 0.048), Vector((boot_c.x, boot_c.y, 0.022)), rot_deg=(0, 0, foot_yaw), bevel=0.014), mats["sole"])
        # Boot ankle collar wrapping the tucked pant leg
        add_part(parts, f"Shin_{sname}", make_cyl(f"BootCuff_{sname}", 0.108 * w_mult, 0.114 * w_mult, 0.125, Vector((ak.x, ak.y, 0.130)), segs=14), mats["boot"])

    # ── 2. PELVIS, UTILITY BELT & CHUNKY HEROIC TORSO ──
    pelvis = make_loft("Pelvis", [
        (Z_HIP - 0.06, 0.228 * w_mult, 0.172 * w_mult, 0, 0.0),
        (Z_HIP + 0.03, 0.242 * w_mult, 0.182 * w_mult, 0, 0.0),
        (Z_WAIST + 0.02, 0.228 * w_mult, 0.172 * w_mult, 0, 0.0),
    ], segs=18, dome_bottom=0.04)
    pelvis.rotation_euler.z = math.radians(twist * 0.45)
    bpy.ops.object.select_all(action="DESELECT"); pelvis.select_set(True); bpy.context.view_layer.objects.active = pelvis
    bpy.ops.object.transform_apply(rotation=True)
    add_part(parts, "Hips", pelvis, mats["pants"])

    # Utility Belt + Brass Buckle + Side Pouch
    belt = make_loft("UtilityBelt", [
        (Z_WAIST - 0.040, 0.242 * w_mult, 0.184 * w_mult, 0, 0.0),
        (Z_WAIST + 0.024, 0.242 * w_mult, 0.184 * w_mult, 0, 0.0),
    ], segs=20)
    belt.rotation_euler.z = math.radians(twist * 0.65)
    bpy.ops.object.select_all(action="DESELECT"); belt.select_set(True); bpy.context.view_layer.objects.active = belt
    bpy.ops.object.transform_apply(rotation=True)
    add_part(parts, "Hips", belt, mats["leather"])
    bpos = rot_z((0.0, -0.186 * w_mult, Z_WAIST - 0.008), twist * 0.65)
    add_part(parts, "Hips", make_box("BeltBuckle", (0.072, 0.028, 0.058), bpos, rot_deg=(0, 0, twist * 0.65), bevel=0.006), mats["brass"])
    hpouch = rot_z((-0.248 * w_mult, -0.02, Z_WAIST - 0.015), twist * 0.65)
    add_part(parts, "Hips", make_box("HipPouch", (0.068, 0.105, 0.115), hpouch, rot_deg=(0, 0, twist * 0.65), bevel=0.014), mats["vest_alt"])

    # Broad chunky torso
    torso = make_loft("Torso", [
        (Z_WAIST - 0.01, 0.228 * w_mult, 0.170 * w_mult, 0, 0.0),
        (Z_WAIST + 0.11, 0.252 * w_mult, 0.186 * w_mult, 0, 0.0),
        (Z_CHEST - 0.02, 0.285 * w_mult, 0.200 * w_mult, 0, 0.0),
        (Z_SHLDR,        0.292 * w_mult, 0.184 * w_mult, 0, 0.0),
        (Z_NECK + 0.01,  0.145 * w_mult, 0.128 * w_mult, 0, 0.0),
    ], segs=20, dome_top=0.02)
    torso.rotation_euler.z = math.radians(twist)
    bpy.ops.object.select_all(action="DESELECT"); torso.select_set(True); bpy.context.view_layer.objects.active = torso
    bpy.ops.object.transform_apply(rotation=True)
    add_part(parts, "Chest", torso, mats["shirt"])

    # Tunic hem / Trench coat skirt if applicable
    upper_style = cfg.get("upper_style", "combat_jacket")
    if upper_style == "tunic_kameez":
        skirt = make_loft("TunicHem", [
            (Z_KNEE + 0.12, 0.268 * w_mult, 0.206 * w_mult, 0, 0.0),
            (Z_HIP + 0.02,  0.246 * w_mult, 0.188 * w_mult, 0, 0.0),
            (Z_WAIST - 0.02, 0.236 * w_mult, 0.178 * w_mult, 0, 0.0),
        ], segs=18)
        skirt.rotation_euler.z = math.radians(twist * 0.5)
        bpy.ops.object.select_all(action="DESELECT"); skirt.select_set(True); bpy.context.view_layer.objects.active = skirt
        bpy.ops.object.transform_apply(rotation=True)
        add_part(parts, "Hips", skirt, mats["shirt"])
    elif upper_style == "trench_coat":
        skirt = make_loft("CoatSkirt", [
            (Z_KNEE + 0.03, 0.300 * w_mult, 0.235 * w_mult, 0, 0.02),
            (Z_HIP,         0.262 * w_mult, 0.204 * w_mult, 0, 0.01),
            (Z_WAIST,       0.242 * w_mult, 0.186 * w_mult, 0, 0.0),
        ], segs=20)
        skirt.rotation_euler.z = math.radians(twist * 0.55)
        bpy.ops.object.select_all(action="DESELECT"); skirt.select_set(True); bpy.context.view_layer.objects.active = skirt
        bpy.ops.object.transform_apply(rotation=True)
        add_part(parts, "Hips", skirt, mats["shirt_dk"])

    # ── 3. TACTICAL VEST, ROUNDED POUCHES, ARMOR & CLOAKS ──
    rig = cfg.get("rig", "plate_carrier")
    if rig in ("plate_carrier", "vest_pockets"):
        vest = make_loft("TacVest", [
            (Z_WAIST + 0.02, 0.256 * w_mult, 0.196 * w_mult, 0, 0.0),
            (Z_CHEST - 0.02, 0.296 * w_mult, 0.214 * w_mult, 0, 0.0),
            (Z_SHLDR - 0.02, 0.280 * w_mult, 0.194 * w_mult, 0, 0.0),
        ], segs=20)
        vest.rotation_euler.z = math.radians(twist)
        bpy.ops.object.select_all(action="DESELECT"); vest.select_set(True); bpy.context.view_layer.objects.active = vest
        bpy.ops.object.transform_apply(rotation=True)
        add_part(parts, "Chest", vest, mats["vest"])
        # Shoulder straps
        for side in (-1, 1):
            sp = [
                rot_z((side * 0.155 * w_mult, -0.175 * w_mult, Z_CHEST + 0.02), twist),
                rot_z((side * 0.160 * w_mult,  0.000,          Z_SHLDR + 0.04), twist),
                rot_z((side * 0.155 * w_mult, +0.165 * w_mult, Z_CHEST + 0.02), twist),
            ]
            add_part(parts, "Chest", make_tube(f"VStrap_{side}", sp, [(0.042, 0.018)] * 3, segs=8), mats["vest_alt"])
        # Chunky rounded flap pouches along front & sides (just like Image 2!)
        for pi, px in enumerate((-0.145, -0.050, 0.050, 0.145)):
            p_pos = rot_z((px * w_mult, -0.205 * w_mult, Z_WAIST + 0.095), twist)
            add_part(parts, "Chest", make_box(f"MagPouch_{pi}", (0.072, 0.056, 0.115), p_pos, rot_deg=(0, 0, twist), bevel=0.014), mats["vest_alt"])
            flap_pos = rot_z((px * w_mult, -0.214 * w_mult, Z_WAIST + 0.135), twist)
            add_part(parts, "Chest", make_box(f"MagFlap_{pi}", (0.074, 0.046, 0.036), flap_pos, rot_deg=(12, 0, twist), bevel=0.008), mats["vest"])

    elif rig in ("bandolier_x", "demo_bandoliers"):
        for si, side in enumerate((-1, 1)):
            b_pts = [
                rot_z((side * 0.195 * w_mult, -0.165 * w_mult, Z_SHLDR), twist),
                rot_z((0.0,                   -0.218 * w_mult, Z_CHEST - 0.08), twist),
                rot_z((-side * 0.210 * w_mult, -0.155 * w_mult, Z_WAIST + 0.04), twist),
                rot_z((-side * 0.195 * w_mult, +0.165 * w_mult, Z_WAIST + 0.08), twist),
                rot_z((side * 0.185 * w_mult,  +0.155 * w_mult, Z_SHLDR - 0.02), twist),
            ]
            add_part(parts, "Chest", make_tube(f"Bandolier_{si}", b_pts, [(0.042, 0.018)] * 5, segs=8), mats["leather"])
            for gi in range(4):
                t = (gi + 0.5) / 4.0
                gp = b_pts[0].lerp(b_pts[2], t) + rot_z((0, -0.028, 0), twist)
                if rig == "demo_bandoliers":
                    add_part(parts, "Chest", make_sphere(f"Gren_{si}_{gi}", 0.036, gp, scale=(0.88, 0.88, 1.18), segs=10, rings=8), mats["rpg_green"])
                else:
                    add_part(parts, "Chest", make_cyl(f"Shell_{si}_{gi}", 0.012, 0.012, 0.068, gp, rot_deg=(0, 0, twist), segs=8), mats["brass"])

    elif rig == "armored_cuirass":
        cp = rot_z((0, -0.175 * w_mult, Z_CHEST - 0.05), twist)
        add_part(parts, "Chest", make_box("ChestPlate", (0.44 * w_mult, 0.11, 0.34), cp, rot_deg=(0, 0, twist), bevel=0.022), mats["vest"])
        bp = rot_z((0, +0.175 * w_mult, Z_CHEST - 0.05), twist)
        add_part(parts, "Chest", make_box("BackPlate", (0.42 * w_mult, 0.10, 0.34), bp, rot_deg=(0, 0, twist), bevel=0.020), mats["vest"])
        for side in (-1, 1):
            pp = rot_z((side * 0.335 * w_mult, 0.0, Z_SHLDR + 0.01), twist)
            add_part(parts, "Chest", make_sphere(f"Pauldron_{side}", 0.140 * w_mult, pp, scale=(1.02, 1.12, 0.82), segs=14, rings=10), mats["vest_alt"])

    # Backpacks / RPG spare rockets
    bp_type = cfg.get("backpack", "none")
    if bp_type == "rucksack":
        rp = rot_z((0, +0.245 * w_mult, Z_CHEST - 0.06), twist)
        add_part(parts, "Chest", make_box("Rucksack", (0.31 * w_mult, 0.16, 0.34), rp, rot_deg=(0, 0, twist), bevel=0.026), mats["vest_alt"])
        br = rot_z((0, +0.255 * w_mult, Z_SHLDR + 0.02), twist)
        add_part(parts, "Chest", make_cyl("Bedroll", 0.058, 0.058, 0.33 * w_mult, br, rot_deg=(0, 90, twist), segs=12), mats["scarf"])
    elif bp_type == "rpg_pack":
        rp = rot_z((0, +0.235 * w_mult, Z_CHEST - 0.06), twist)
        add_part(parts, "Chest", make_box("RpgPack", (0.25 * w_mult, 0.13, 0.34), rp, rot_deg=(0, 0, twist), bevel=0.018), mats["vest_alt"])
        for ri, rx in enumerate((-0.06, +0.06)):
            rpos = rot_z((rx, +0.265 * w_mult, Z_SHLDR + 0.12), twist)
            add_part(parts, "Chest", make_cyl(f"SpareRkt_{ri}", 0.022, 0.046, 0.19, rpos, rot_deg=(12, 0, twist), segs=10), mats["rpg_green"])

    # Boss Cloak & Ceremonial Saber
    if cfg.get("has_cloak", False):
        cloak_pts = [
            rot_z((0, +0.180 * w_mult, Z_SHLDR + 0.02), twist),
            rot_z((0, +0.275 * w_mult, Z_WAIST + 0.02), twist),
            rot_z((0, +0.345 * w_mult, Z_KNEE + 0.04), twist),
        ]
        add_part(parts, "Chest", make_tube("BossCloak", cloak_pts, [(0.25 * w_mult, 0.036), (0.31 * w_mult, 0.040), (0.36 * w_mult, 0.036)], segs=14), mats["cloak"])
    if cfg.get("has_saber", False):
        sp = [
            rot_z((-0.25 * w_mult, -0.02, Z_WAIST - 0.04), twist * 0.6),
            rot_z((-0.28 * w_mult, +0.16, Z_HIP - 0.12), twist * 0.6),
            rot_z((-0.26 * w_mult, +0.36, Z_KNEE - 0.06), twist * 0.6),
        ]
        add_part(parts, "Hips", make_tube("SaberScab", sp, [0.024, 0.022, 0.014], segs=8), mats["brass"])

    # Neck + Soft Draped Scarf
    neck = make_cyl("Neck", 0.088 * w_mult, 0.082 * w_mult, 0.14, (0, 0.0, Z_NECK + 0.03), segs=14)
    add_part(parts, "Head", neck, mats["skin_warm"])
    if cfg.get("has_scarf", True):
        s_pts = [(math.cos(k / 20 * math.tau) * 0.132 * w_mult, math.sin(k / 20 * math.tau) * 0.130 * w_mult, Z_NECK + 0.015) for k in range(21)]
        add_part(parts, "Chest", make_tube("ShemaghNeck", s_pts, [(0.042, 0.034)] * 21, segs=10, cap_start=False, cap_end=False), mats["scarf"])

    # ── 4. ANALYTICAL 2-BONE IK WEAPON + CONTINUOUS MUSCULAR ARMS ──
    sh_r = rot_z((-0.285 * w_mult, 0.00, Z_SHLDR - 0.040), twist)
    sh_l = rot_z((+0.285 * w_mult, 0.00, Z_SHLDR - 0.040), twist)

    stance = cfg["stance"]
    wtype = cfg["weapon"]
    if stance == "rifle_shoulder":
        # Clean tactical 2-handed crouch aim matching Image 2 (rifle held across chest/rib level, angled 3/4 forward-left!)
        w_fwd = Vector((+0.72, -0.69, -0.04)).normalized()
        w_origin = sh_r + Vector((0.12, -0.22, -0.15))
    elif stance == "sniper_aim":
        w_fwd = Vector((+0.66, -0.75, -0.02)).normalized()
        w_origin = sh_r + Vector((0.11, -0.22, -0.12))
    elif stance == "lmg_hip":
        w_fwd = Vector((+0.64, -0.76, +0.02)).normalized()
        w_origin = rot_z((-0.14 * w_mult, -0.26, Z_WAIST + 0.12), twist * 0.8)
    elif stance == "rpg_shoulder":
        w_fwd = Vector((+0.78, -0.60, +0.08)).normalized()
        w_origin = sh_r + Vector((0.05, -0.14, +0.07))
    else:
        # carbine_compact / shotgun / smg
        w_fwd = Vector((+0.74, -0.66, -0.14)).normalized()
        w_origin = sh_r + Vector((0.12, -0.21, -0.15))

    grip_r, grip_l = build_weapon_parts(parts, "Chest", wtype, w_origin, w_fwd, mats)

    # Analytical 2-Bone IK: compute natural upper/forearm lengths and solve elbows pointing DOWN & OUTWARD!
    # Guarantee elbows are ALWAYS below shoulders and NEVER cross in front of the face!
    dist_r = (grip_r - sh_r).length
    dist_l = (grip_l - sh_l).length
    ua_len_r = max(0.24 * h_mult, dist_r * 0.56)
    fa_len_r = max(0.23 * h_mult, dist_r * 0.54)
    ua_len_l = max(0.24 * h_mult, dist_l * 0.56)
    fa_len_l = max(0.23 * h_mult, dist_l * 0.54)

    pole_r = Vector((-0.60, +0.20, -0.85))
    pole_l = Vector((+0.50, +0.15, -0.90))
    if stance == "rpg_shoulder":
        pole_r = Vector((-0.75, -0.10, -0.65))
        pole_l = Vector((+0.45, -0.15, -0.85))

    el_r = solve_2bone_ik(sh_r, grip_r, ua_len_r, fa_len_r, pole_r)
    el_l = solve_2bone_ik(sh_l, grip_l, ua_len_l, fa_len_l, pole_l)

    assert el_r.z < sh_r.z + 0.05 and el_l.z < sh_l.z + 0.05, f"Elbow too high for {cfg['file']}: el_r={el_r}, el_l={el_l}"

    rolled_sleeves = cfg.get("rolled_sleeves", False)
    arm_r_rad = 0.098 * w_mult
    fore_r_rad = 0.086 * w_mult
    arm_specs = [
        ("R", sh_r, el_r, grip_r),
        ("L", sh_l, el_l, grip_l),
    ]
    for sname, sh_p, el_p, wr_p in arm_specs:
        # Smooth shoulder deltoid cap
        add_part(parts, f"Arm_{sname}", make_sphere(f"ShCap_{sname}", arm_r_rad * 1.00, sh_p, scale=(0.95, 0.95, 0.84), segs=14, rings=10), mats["shirt"])
        if rolled_sleeves:
            # Upper arm sleeve stops at rolled cuff just above elbow
            sleeve_end = sh_p.lerp(el_p, 0.78)
            ua = make_tube(f"UpArm_{sname}", [sh_p, sh_p.lerp(sleeve_end, 0.5), sleeve_end],
                           [arm_r_rad * 1.06, arm_r_rad * 1.02, arm_r_rad * 0.98], segs=14)
            add_part(parts, f"Arm_{sname}", ua, mats["shirt"])
            # Rolled cuff ring
            add_part(parts, f"Arm_{sname}", make_sphere(f"Cuff_{sname}", arm_r_rad * 1.04, sleeve_end, scale=(1.0, 1.0, 0.68), segs=14, rings=8), mats["shirt_dk"])
            # Continuous muscular bare skin forearm from sleeve_end -> elbow -> wrist!
            fa_pts = [sleeve_end, el_p, el_p.lerp(wr_p, 0.45), wr_p]
            fa_rads = [fore_r_rad * 1.02, fore_r_rad * 1.06, fore_r_rad * 0.98, fore_r_rad * 0.76]
            fa = make_tube(f"ForeArm_{sname}", fa_pts, fa_rads, segs=14)
            w_fa = []
            for vtx in fa.data.vertices:
                d_el = (vtx.co - el_p).length
                d_sh = (vtx.co - sleeve_end).length
                if d_sh < d_el * 0.8:
                    w_fa.append([(f"Arm_{sname}", 0.7), (f"Forearm_{sname}", 0.3)])
                else:
                    w_fa.append([(f"Forearm_{sname}", 1.0)])
            add_part(parts, f"Forearm_{sname}", fa, mats["skin"], weights=w_fa)
        else:
            # ONE continuous clothed arm tube from shoulder -> elbow -> wrist (ZERO gap at elbow!)
            arm_pts = [sh_p, sh_p.lerp(el_p, 0.5), el_p, el_p.lerp(wr_p, 0.5), wr_p]
            arm_rads = [arm_r_rad * 1.06, arm_r_rad * 1.00, arm_r_rad * 0.94, fore_r_rad * 0.96, fore_r_rad * 0.78]
            arm_obj = make_tube(f"FullArm_{sname}", arm_pts, arm_rads, segs=14)
            w_arm = []
            for vtx in arm_obj.data.vertices:
                # Project along shoulder->elbow vs elbow->wrist
                d1 = (vtx.co - sh_p).length
                d2 = (vtx.co - wr_p).length
                if d1 < d2 - 0.04:
                    w_arm.append([(f"Arm_{sname}", 1.0)])
                elif d2 < d1 - 0.04:
                    w_arm.append([(f"Forearm_{sname}", 1.0)])
                else:
                    w_arm.append([(f"Arm_{sname}", 0.5), (f"Forearm_{sname}", 0.5)])
            add_part(parts, f"Arm_{sname}", arm_obj, mats["shirt"], weights=w_arm)

        # Chunky rounded hand gripping the weapon cleanly
        hmat = mats["leather"] if cfg.get("gloves", True) else mats["skin"]
        add_part(parts, f"Forearm_{sname}", make_sphere(f"Hand_{sname}", 0.068 * w_mult, wr_p, scale=(0.95, 1.12, 0.95), segs=12, rings=8), hmat)

    # ── 5. EXPRESSIVE ROUNDED HEAD, CRISP EYES, ANGRY BROWS & SCULPTED BEARD ──
    hz = Z_HEAD
    # Smooth rounded oval skull (NEVER a flat-topped cylinder!)
    head_mesh = make_sphere("HeadMesh", 0.172, (0, 0, hz), scale=(0.98, 1.00, 1.08), segs=22, rings=16)
    # Slightly soften jawline & chin
    for vtx in head_mesh.data.vertices:
        if vtx.co.z < hz - 0.04:
            t = min(1.0, (hz - 0.04 - vtx.co.z) / 0.15)
            vtx.co.x *= (1.0 - 0.14 * t)
            vtx.co.y *= (1.0 - 0.06 * t)
    add_part(parts, "Head", head_mesh, mats["skin"])

    # Clean rounded ears
    for side in (-1, 1):
        add_part(parts, "Head", make_sphere(f"Ear_{side}", 0.038, (side * 0.165, 0.008, hz - 0.008), scale=(0.55, 0.85, 1.12), segs=12, rings=8), mats["skin_warm"])

    # Clean chunky stylized nose
    nose = make_sphere("Nose", 0.032, (0, -0.176, hz - 0.005), scale=(0.88, 1.05, 1.15), segs=12, rings=8)
    add_part(parts, "Head", nose, mats["skin_warm"])

    # Crisp white eyes with dark pupils (proud of the front face at y=-0.166 so 100% visible!)
    for side in (-1, 1):
        ex = side * 0.056
        add_part(parts, "Head", make_sphere(f"EyeW_{side}", 0.028, (ex, -0.158, hz + 0.028), scale=(1.05, 0.62, 1.08), segs=12, rings=8), mats["eye_white"])
        add_part(parts, "Head", make_sphere(f"EyeP_{side}", 0.015, (ex, -0.174, hz + 0.027), scale=(0.95, 0.55, 1.05), segs=10, rings=8), mats["pupil"])
        # Thick angled angry dark eyebrow (signature Image 2 expression!)
        brow = make_tube(f"Brow_{side}", [
            (side * 0.012, -0.176, hz + 0.048),
            (side * 0.058, -0.176, hz + 0.068),
            (side * 0.106, -0.156, hz + 0.076),
        ], [0.018, 0.022, 0.015], segs=8)
        add_part(parts, "Head", brow, mats["hair"])

    # Eyewear (sunglasses or goggles over eyes)
    eyewear = cfg.get("eyewear", "none")
    if eyewear == "sunglasses":
        for side in (-1, 1):
            add_part(parts, "Head", make_box(f"Lens_{side}", (0.074, 0.022, 0.048), (side * 0.058, -0.184, hz + 0.026), bevel=0.008), mats["goggles"])
        add_part(parts, "Head", make_box("Bridge", (0.044, 0.018, 0.012), (0, -0.184, hz + 0.036), bevel=0.003), mats["brass"])
    elif eyewear == "goggles_eyes":
        for side in (-1, 1):
            add_part(parts, "Head", make_box(f"Gog_{side}", (0.080, 0.038, 0.058), (side * 0.058, -0.182, hz + 0.028), bevel=0.010), mats["goggles"])
        pts = [(math.cos(k / 22 * math.tau) * 0.178, math.sin(k / 22 * math.tau) * 0.182, hz + 0.028) for k in range(23)]
        add_part(parts, "Head", make_tube("GogStrap", pts, [0.016] * 23, segs=8, cap_start=False, cap_end=False), mats["leather"])

    # Cohesive Sculpted Beard & Mustache (hugs the rounded jaw cleanly like Image 2!)
    beard = cfg.get("beard", "full")
    if beard == "full":
        # Full cohesive rounded beard wrapping jaw + chin
        jaw_pts = [
            (-0.148, -0.020, hz - 0.010),
            (-0.125, -0.115, hz - 0.088),
            ( 0.000, -0.155, hz - 0.132),
            (+0.125, -0.115, hz - 0.088),
            (+0.148, -0.020, hz - 0.010),
        ]
        add_part(parts, "Head", make_tube("BeardJaw", jaw_pts, [0.036, 0.052, 0.068, 0.052, 0.036], segs=12), mats["hair"])
        # Chin fullness
        add_part(parts, "Head", make_sphere("BeardChin", 0.088, (0, -0.118, hz - 0.120), scale=(1.18, 0.92, 1.05), segs=14, rings=10), mats["hair"])
        # Thick mustache
        st_pts = [(-0.072, -0.152, hz - 0.062), (-0.028, -0.176, hz - 0.045), (0.0, -0.180, hz - 0.042), (+0.028, -0.176, hz - 0.045), (+0.072, -0.152, hz - 0.062)]
        add_part(parts, "Head", make_tube("Mustache", st_pts, [0.018, 0.024, 0.024, 0.024, 0.018], segs=8), mats["hair"])
    elif beard == "goatee":
        add_part(parts, "Head", make_sphere("Goatee", 0.064, (0, -0.140, hz - 0.126), scale=(0.95, 0.82, 1.15), segs=12, rings=8), mats["hair"])
        st_pts = [(-0.062, -0.155, hz - 0.058), (0.0, -0.178, hz - 0.044), (+0.062, -0.155, hz - 0.058)]
        add_part(parts, "Head", make_tube("Mustache", st_pts, [0.016, 0.022, 0.016], segs=8), mats["hair"])
    elif beard == "mustache":
        st_pts = [(-0.082, -0.146, hz - 0.066), (-0.032, -0.176, hz - 0.044), (0.0, -0.180, hz - 0.042), (+0.032, -0.176, hz - 0.044), (+0.082, -0.146, hz - 0.066)]
        add_part(parts, "Head", make_tube("BigStache", st_pts, [0.018, 0.026, 0.024, 0.026, 0.018], segs=8), mats["hair"])

    # Headgear
    build_headgear(parts, cfg, hz, mats)

    # ── 6. CLEAN BOX UV UNWRAP (for subtle painterly gradient textures) ──
    for _, obj, _ in parts:
        if obj.type == "MESH" and len(obj.data.uv_layers) == 0:
            uv_layer = obj.data.uv_layers.new(name="UVMap")
            mesh = obj.data
            # Fast vertical-aligned UV projection (zero bpy.ops mode-switch overhead!)
            zs = [v.co.z for v in mesh.vertices]
            zmin, zmax = (min(zs), max(zs)) if zs else (0.0, 1.0)
            zspan = max(0.05, zmax - zmin)
            for poly in mesh.polygons:
                for li in poly.loop_indices:
                    v = mesh.vertices[mesh.loops[li].vertex_index].co
                    u = (math.atan2(v.y, v.x) / math.tau) + 0.5
                    vv = (v.z - zmin) / zspan
                    uv_layer.data[li].uv = (u, vv)

    # ── 7. ARMATURE & SKINNING ──
    arm_data = bpy.data.armatures.new("WarriorRig")
    arm = bpy.data.objects.new("WarriorRig", arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(bname, head, tail, parent=None):
        b = eb.new(bname)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent:
            b.parent = eb[parent]
        return b

    add_bone("Hips",  (0, 0, Z_HIP),   (0, 0, Z_WAIST))
    add_bone("Chest", (0, 0, Z_WAIST), (0, 0, Z_NECK), "Hips")
    add_bone("Head",  (0, 0, Z_NECK),  (0, 0, Z_HEAD + 0.22), "Chest")
    for sname, sh_p, el_p, wr_p in arm_specs:
        add_bone(f"Arm_{sname}", sh_p, el_p, "Chest")
        add_bone(f"Forearm_{sname}", el_p, wr_p, f"Arm_{sname}")
    for sname, hp, kn, ak, _ in leg_specs:
        add_bone(f"Thigh_{sname}", hp, kn, "Hips")
        add_bone(f"Shin_{sname}", kn, ak, f"Thigh_{sname}")
    bpy.ops.object.mode_set(mode="OBJECT")

    mesh_objs = []
    for bname, obj, weights in parts:
        if weights is None:
            vg = obj.vertex_groups.new(name=bname)
            vg.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
        else:
            vgs = {}
            for vi, wlist in enumerate(weights):
                for bn, w in wlist:
                    if bn not in vgs:
                        vgs[bn] = obj.vertex_groups.new(name=bn)
                    vgs[bn].add([vi], w, "REPLACE")
        mesh_objs.append(obj)

    bpy.ops.object.select_all(action="DESELECT")
    for o in mesh_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = mesh_objs[0]
    bpy.ops.object.join()
    body = bpy.context.active_object
    body.name = "WarriorMesh"
    body.parent = arm
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = arm

    # ── 8. 5 CLEAN ANIMATIONS (idle, taunt, panic, fall, death) ──
    arm.animation_data_create()
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"

    def make_action(act_name, keyframes):
        act = bpy.data.actions.new(act_name)
        arm.animation_data.action = act
        for pb in arm.pose.bones:
            pb.location = (0, 0, 0)
            pb.rotation_euler = (0, 0, 0)
        for frame, poses in keyframes.items():
            bpy.context.scene.frame_set(frame)
            for bn, vals in poses.items():
                pb = arm.pose.bones[bn]
                if "loc" in vals:
                    pb.location = Vector(vals["loc"])
                    pb.keyframe_insert("location", frame=frame)
                if "rot" in vals:
                    pb.rotation_euler = Euler([math.radians(a) for a in vals["rot"]], "XYZ")
                    pb.keyframe_insert("rotation_euler", frame=frame)
        tr = arm.animation_data.nla_tracks.new()
        tr.name = act_name
        st = tr.strips.new(act_name, int(act.frame_range[0]), act)
        st.name = act_name
        tr.mute = True  # Keep rest pose clean on export; glTF still exports all NLA tracks!
        arm.animation_data.action = None

    # 1. Idle: grounded breathing + vigilant head scan (arms stay 100% locked to weapon on Chest!)
    make_action("idle", {
        1:  {"Hips": {"loc": (0, 0, -0.012)}, "Chest": {"rot": (2, 0, 2)},  "Head": {"rot": (-2, 0, -8)}},
        20: {"Hips": {"loc": (0, 0,  0.010)}, "Chest": {"rot": (-2, 0, -2)}, "Head": {"rot": (1, 0,  7)}},
        40: {"Hips": {"loc": (0, 0, -0.006)}, "Chest": {"rot": (1, 0, 1)},  "Head": {"rot": (-1, 0, -3)}},
        56: {"Hips": {"loc": (0, 0, -0.012)}, "Chest": {"rot": (2, 0, 2)},  "Head": {"rot": (-2, 0, -8)}},
    })
    # 2. Taunt: battle-cry chest lift & torso twist (arms stay cleanly on weapon!)
    make_action("taunt", {
        1:  {"Hips": {"loc": (0, 0, 0)},      "Chest": {"rot": (0, 0, 0)},    "Head": {"rot": (0, 0, 0)}},
        10: {"Hips": {"loc": (0, 0, 0.028)},  "Chest": {"rot": (-12, 0, 9)},  "Head": {"rot": (-12, 0, -7)}},
        18: {"Hips": {"loc": (0, 0, 0.015)},  "Chest": {"rot": (-7, 0, -7)},  "Head": {"rot": (-7, 0, 7)}},
        28: {"Hips": {"loc": (0, 0, 0)},      "Chest": {"rot": (0, 0, 0)},    "Head": {"rot": (0, 0, 0)}},
    })
    # 3. Panic: braced balance-recovery wobble when ribat shakes!
    make_action("panic", {
        1:  {"Hips": {"loc": (0, 0, -0.028)}, "Chest": {"rot": (-8, 7, -7)},  "Head": {"rot": (-8, 0, -14)}},
        9:  {"Hips": {"loc": (0, 0, -0.045)}, "Chest": {"rot": (-10, -7, 7)}, "Head": {"rot": (-10, 0,  14)}},
        18: {"Hips": {"loc": (0, 0, -0.028)}, "Chest": {"rot": (-8, 7, -7)},  "Head": {"rot": (-8, 0, -14)}},
    })
    # 4. Fall: dynamic mid-air tumble
    make_action("fall", {
        1:  {"Chest": {"rot": (-18, 0, 0)}, "Arm_L": {"rot": (-35, 0, -20)}, "Arm_R": {"rot": (-30, 0, 18)}, "Thigh_L": {"rot": (-24, 0, 0)}, "Thigh_R": {"rot": (20, 0, 0)}},
        12: {"Chest": {"rot": (-24, 0, 0)}, "Arm_L": {"rot": (-22, 0, -28)}, "Arm_R": {"rot": (-44, 0, 26)}, "Thigh_L": {"rot": (20, 0, 0)},  "Thigh_R": {"rot": (-24, 0, 0)}},
        24: {"Chest": {"rot": (-18, 0, 0)}, "Arm_L": {"rot": (-35, 0, -20)}, "Arm_R": {"rot": (-30, 0, 18)}, "Thigh_L": {"rot": (-24, 0, 0)}, "Thigh_R": {"rot": (20, 0, 0)}},
    })
    # 5. Death: collapse
    make_action("death", {
        1:  {"Hips": {"loc": (0, 0, 0),     "rot": (0, 0, 0)},  "Chest": {"rot": (0, 0, 0)}},
        18: {"Hips": {"loc": (0, 0, -0.64), "rot": (84, 0, 0)}, "Chest": {"rot": (16, 0, 0)}, "Arm_L": {"rot": (-25, 0, -28)}, "Arm_R": {"rot": (-22, 0, 25)}},
    })

    # Reset all pose bones to exact rest pose before export
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_euler = (0, 0, 0)
    # Unmute tracks for glTF export? Wait: glTF NLA exporter exports muted tracks too,
    # OR let's set idle as the only unmuted track so default preview is idle rest pose!
    for tr in arm.animation_data.nla_tracks:
        tr.mute = (tr.name != "idle")
    bpy.context.scene.frame_set(1)

    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = arm
    out_path = os.path.join(MODEL_DIR, cfg["file"])
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_animations=True,
        export_nla_strips=True,
        export_apply=False,
    )
    sz_kb = os.path.getsize(out_path) / 1024.0
    print(f"Exported {cfg['file']:28s} verts={len(body.data.vertices):5d} size={sz_kb:6.1f}KB stance={stance:14s} wpn={wtype:12s} hg={cfg['headgear']}")


# ═══════════════════════════════════════════════════════════════════════════════
# 16 UNIQUE REGULAR FIGHTERS
# ═══════════════════════════════════════════════════════════════════════════════
REGULAR_FIGHTERS = [
    {"file": "fighter_01.glb", "w_mult": 1.00, "h_mult": 1.00, "stance": "rifle_shoulder", "weapon": "m16",
     "upper_style": "combat_jacket", "rig": "plate_carrier", "rolled_sleeves": True, "has_scarf": True, "gloves": True,
     "headgear": "keffiyeh_mask", "beard": "full", "eyewear": "none",
     "shirt": "#A89166", "shirt_dk": "#8B754E", "pants": "#6D6249", "vest": "#4E5636", "vest_alt": "#6B6144",
     "headgear_col": "#B83B2E", "headgear_dk": "#8C2920", "scarf_col": "#C8B89A"},

    {"file": "fighter_02.glb", "w_mult": 0.96, "h_mult": 1.02, "stance": "rifle_shoulder", "weapon": "ak47",
     "upper_style": "tunic_kameez", "rig": "bandolier_x", "rolled_sleeves": False, "has_scarf": True, "gloves": False,
     "headgear": "pakol_hat", "beard": "full", "eyewear": "none",
     "shirt": "#C7BDA6", "shirt_dk": "#ACA088", "pants": "#5C5447", "vest": "#5A4634", "vest_alt": "#6E5840",
     "headgear_col": "#6E5B45", "headgear_dk": "#524231", "scarf_col": "#47544A"},

    {"file": "fighter_03.glb", "w_mult": 1.04, "h_mult": 1.00, "stance": "rifle_shoulder", "weapon": "m4",
     "upper_style": "combat_jacket", "rig": "plate_carrier", "rolled_sleeves": False, "has_scarf": False, "gloves": True,
     "headgear": "boonie_hat", "beard": "goatee", "eyewear": "sunglasses", "backpack": "rucksack",
     "shirt": "#55613B", "shirt_dk": "#424D2D", "pants": "#7A6A4E", "vest": "#9A845C", "vest_alt": "#7B6846",
     "headgear_col": "#8A7A58", "headgear_dk": "#6B5D40", "scarf_col": "#8A7A58"},

    {"file": "fighter_04.glb", "w_mult": 0.95, "h_mult": 1.04, "stance": "sniper_aim", "weapon": "sniper",
     "upper_style": "field_shirt", "rig": "vest_pockets", "rolled_sleeves": True, "has_scarf": True, "gloves": True,
     "headgear": "keffiyeh_wrap", "beard": "mustache", "eyewear": "goggles_eyes",
     "shirt": "#8C7856", "shirt_dk": "#726042", "pants": "#594E3E", "vest": "#4B4538", "vest_alt": "#685D49",
     "headgear_col": "#D4C9B2", "headgear_dk": "#9E927B", "scarf_col": "#B8A98E"},

    {"file": "fighter_05.glb", "w_mult": 1.12, "h_mult": 1.01, "stance": "lmg_hip", "weapon": "lmg",
     "upper_style": "combat_jacket", "rig": "bandolier_x", "rolled_sleeves": True, "has_scarf": True, "gloves": True,
     "headgear": "tactical_helmet", "beard": "full", "eyewear": "none",
     "shirt": "#444B52", "shirt_dk": "#32383E", "pants": "#4F4A3E", "vest": "#3E4A36", "vest_alt": "#5B613E",
     "headgear_col": "#4C543B", "headgear_dk": "#373E2A", "scarf_col": "#7D6E55"},

    {"file": "fighter_06.glb", "w_mult": 1.04, "h_mult": 0.99, "stance": "rpg_shoulder", "weapon": "rpg",
     "upper_style": "field_shirt", "rig": "plate_carrier", "rolled_sleeves": False, "has_scarf": True, "gloves": True,
     "headgear": "bandanna", "beard": "goatee", "eyewear": "none", "backpack": "rpg_pack",
     "shirt": "#76543C", "shirt_dk": "#5D412E", "pants": "#5E5B4C", "vest": "#4B5238", "vest_alt": "#6A5C44",
     "headgear_col": "#8E2F26", "headgear_dk": "#682019", "scarf_col": "#A8987A"},

    {"file": "fighter_07.glb", "w_mult": 0.98, "h_mult": 1.00, "stance": "carbine_compact", "weapon": "shotgun",
     "upper_style": "combat_jacket", "rig": "vest_pockets", "rolled_sleeves": True, "has_scarf": False, "gloves": True,
     "headgear": "patrol_cap", "beard": "mustache", "eyewear": "sunglasses",
     "shirt": "#3D4E5E", "shirt_dk": "#2D3B48", "pants": "#6E604A", "vest": "#4A443A", "vest_alt": "#665E50",
     "headgear_col": "#3B4A58", "headgear_dk": "#28343E", "scarf_col": "#7A7060"},

    # Hero Reference Homage (Image 2): Green Turban Rifleman with rolled sleeves, olive vest & cargo pants!
    {"file": "fighter_08.glb", "w_mult": 1.04, "h_mult": 1.00, "stance": "rifle_shoulder", "weapon": "m4",
     "upper_style": "combat_jacket", "rig": "plate_carrier", "rolled_sleeves": True, "has_scarf": False, "gloves": False,
     "headgear": "turban", "beard": "full", "eyewear": "none",
     "shirt": "#6B6B38", "shirt_dk": "#53542A", "pants": "#5C5B34", "vest": "#4C532C", "vest_alt": "#887B42",
     "headgear_col": "#487E34", "headgear_dk": "#325C24", "scarf_col": "#B8A682"},

    {"file": "fighter_09.glb", "w_mult": 0.96, "h_mult": 0.99, "stance": "carbine_compact", "weapon": "smg",
     "upper_style": "field_shirt", "rig": "plate_carrier", "rolled_sleeves": True, "has_scarf": True, "gloves": True,
     "headgear": "keffiyeh_mask", "beard": "clean", "eyewear": "goggles_eyes",
     "shirt": "#383B40", "shirt_dk": "#282A2E", "pants": "#585247", "vest": "#6F6248", "vest_alt": "#524834",
     "headgear_col": "#D0C8B8", "headgear_dk": "#2C2E32", "scarf_col": "#4A4D52"},

    {"file": "fighter_10.glb", "w_mult": 1.06, "h_mult": 1.00, "stance": "rifle_shoulder", "weapon": "m16",
     "upper_style": "combat_jacket", "rig": "vest_pockets", "rolled_sleeves": False, "has_scarf": True, "gloves": True,
     "headgear": "beret", "beard": "goatee", "eyewear": "none", "backpack": "rucksack",
     "shirt": "#6E5E44", "shirt_dk": "#564833", "pants": "#4E4D3C", "vest": "#424A34", "vest_alt": "#5C543E",
     "headgear_col": "#6E2E68", "headgear_dk": "#50204C", "scarf_col": "#B6A484"},

    {"file": "fighter_11.glb", "w_mult": 0.96, "h_mult": 1.03, "stance": "sniper_aim", "weapon": "sniper",
     "upper_style": "tunic_kameez", "rig": "bandolier_x", "rolled_sleeves": False, "has_scarf": True, "gloves": True,
     "headgear": "boonie_hat", "beard": "full", "eyewear": "none",
     "shirt": "#B49B72", "shirt_dk": "#967F5A", "pants": "#6B5A42", "vest": "#544736", "vest_alt": "#74624B",
     "headgear_col": "#7C6E4E", "headgear_dk": "#5E5238", "scarf_col": "#8A6D4A"},

    {"file": "fighter_12.glb", "w_mult": 1.10, "h_mult": 0.99, "stance": "lmg_hip", "weapon": "lmg",
     "upper_style": "field_shirt", "rig": "plate_carrier", "rolled_sleeves": True, "has_scarf": False, "gloves": True,
     "headgear": "bare_hair", "beard": "mustache", "eyewear": "sunglasses",
     "shirt": "#685842", "shirt_dk": "#504331", "pants": "#474B44", "vest": "#5E533E", "vest_alt": "#4A5236",
     "headgear_col": "#2A2420", "headgear_dk": "#1D1815", "scarf_col": "#7A6A52"},

    {"file": "fighter_13.glb", "w_mult": 1.00, "h_mult": 1.01, "stance": "rpg_shoulder", "weapon": "rpg",
     "upper_style": "combat_jacket", "rig": "vest_pockets", "rolled_sleeves": False, "has_scarf": True, "gloves": True,
     "headgear": "tactical_helmet", "beard": "full", "eyewear": "none", "backpack": "rpg_pack",
     "shirt": "#8E7A56", "shirt_dk": "#726042", "pants": "#5A5040", "vest": "#524C3C", "vest_alt": "#6C644E",
     "headgear_col": "#7B6C50", "headgear_dk": "#5C503A", "scarf_col": "#9C4A2E"},

    {"file": "fighter_14.glb", "w_mult": 0.96, "h_mult": 1.00, "stance": "rifle_shoulder", "weapon": "ak47",
     "upper_style": "tunic_kameez", "rig": "vest_pockets", "rolled_sleeves": False, "has_scarf": True, "gloves": False,
     "headgear": "keffiyeh_wrap", "beard": "full", "eyewear": "none",
     "shirt": "#52483E", "shirt_dk": "#3E362E", "pants": "#403A34", "vest": "#867050", "vest_alt": "#6A563C",
     "headgear_col": "#C86A28", "headgear_dk": "#964C1A", "scarf_col": "#D2C4A8"},

    {"file": "fighter_15.glb", "w_mult": 1.03, "h_mult": 1.00, "stance": "carbine_compact", "weapon": "shotgun",
     "upper_style": "combat_jacket", "rig": "bandolier_x", "rolled_sleeves": True, "has_scarf": True, "gloves": True,
     "headgear": "pakol_hat", "beard": "clean", "eyewear": "none",
     "shirt": "#565E46", "shirt_dk": "#424936", "pants": "#625444", "vest": "#4D3B2C", "vest_alt": "#6B523C",
     "headgear_col": "#4E4A42", "headgear_dk": "#38342E", "scarf_col": "#8A7A5E"},

    {"file": "fighter_16.glb", "w_mult": 1.05, "h_mult": 1.02, "stance": "rifle_shoulder", "weapon": "m4",
     "upper_style": "field_shirt", "rig": "plate_carrier", "rolled_sleeves": True, "has_scarf": True, "gloves": True,
     "headgear": "turban", "beard": "goatee", "eyewear": "sunglasses", "backpack": "rucksack",
     "shirt": "#7B4A32", "shirt_dk": "#603824", "pants": "#5A5444", "vest": "#444A38", "vest_alt": "#665E4A",
     "headgear_col": "#2E4C6E", "headgear_dk": "#1E344E", "scarf_col": "#C4B496"},
]

# ═══════════════════════════════════════════════════════════════════════════════
# 6 UNIQUE BOSS MODELS
# ═══════════════════════════════════════════════════════════════════════════════
BOSS_FIGHTERS = [
    {"file": "boss_01_warlord.glb", "is_boss": True, "w_mult": 1.14, "h_mult": 1.05,
     "stance": "rifle_shoulder", "weapon": "ak_gold",
     "upper_style": "combat_jacket", "rig": "plate_carrier", "has_cloak": True, "has_scarf": True, "gloves": True,
     "headgear": "keffiyeh_wrap", "beard": "full", "eyewear": "none",
     "shirt": "#2C2E32", "shirt_dk": "#1E2024", "pants": "#38342E", "vest": "#4A3A2C", "vest_alt": "#6B543C",
     "headgear_col": "#1E2024", "headgear_dk": "#141518", "scarf_col": "#C89B3C", "cloak_col": "#8A1D1B", "weapon_accent": "#D4A438"},

    {"file": "boss_02_juggernaut.glb", "is_boss": True, "w_mult": 1.24, "h_mult": 1.04,
     "stance": "lmg_hip", "weapon": "lmg",
     "upper_style": "combat_jacket", "rig": "armored_cuirass", "has_scarf": False, "gloves": True,
     "headgear": "boss_helmet", "beard": "clean", "eyewear": "none", "backpack": "rucksack",
     "shirt": "#3C4042", "shirt_dk": "#2B2E30", "pants": "#42443E", "vest": "#343A34", "vest_alt": "#565B52",
     "headgear_col": "#3A4038", "headgear_dk": "#242824", "scarf_col": "#4A4E48"},

    {"file": "boss_03_emir.glb", "is_boss": True, "w_mult": 1.10, "h_mult": 1.06,
     "stance": "carbine_compact", "weapon": "smg",
     "upper_style": "tunic_kameez", "rig": "vest_pockets", "has_cloak": True, "has_saber": True, "has_scarf": True, "gloves": True,
     "headgear": "turban_emir", "beard": "full", "eyewear": "none",
     "shirt": "#E0D4BC", "shirt_dk": "#C2B49A", "pants": "#5C5040", "vest": "#4B3A2A", "vest_alt": "#6A5038",
     "headgear_col": "#2B4A38", "headgear_dk": "#1D3426", "scarf_col": "#C89B3C", "cloak_col": "#3B244C"},

    {"file": "boss_04_sniper_captain.glb", "is_boss": True, "w_mult": 1.04, "h_mult": 1.06,
     "stance": "sniper_aim", "weapon": "sniper_heavy",
     "upper_style": "field_shirt", "rig": "plate_carrier", "has_cloak": True, "has_scarf": True, "gloves": True,
     "headgear": "ghillie_hood", "beard": "clean", "eyewear": "goggles_eyes",
     "shirt": "#7A6E54", "shirt_dk": "#5E543E", "pants": "#585040", "vest": "#4D4838", "vest_alt": "#6A6048",
     "headgear_col": "#9C8A66", "headgear_dk": "#4A4336", "scarf_col": "#8A7A58", "cloak_col": "#8C7A58"},

    {"file": "boss_05_demolitionist.glb", "is_boss": True, "w_mult": 1.18, "h_mult": 1.04,
     "stance": "rpg_shoulder", "weapon": "rpg",
     "upper_style": "combat_jacket", "rig": "demo_bandoliers", "rolled_sleeves": True, "has_scarf": True, "gloves": True,
     "headgear": "tactical_helmet", "beard": "full", "eyewear": "goggles_eyes", "backpack": "rpg_pack",
     "shirt": "#6E4A34", "shirt_dk": "#523624", "pants": "#4A463E", "vest": "#444A34", "vest_alt": "#605842",
     "headgear_col": "#484238", "headgear_dk": "#302C24", "scarf_col": "#A44628"},

    {"file": "boss_06_general.glb", "is_boss": True, "w_mult": 1.12, "h_mult": 1.05,
     "stance": "rifle_shoulder", "weapon": "m4",
     "upper_style": "trench_coat", "rig": "plate_carrier", "has_scarf": True, "gloves": True,
     "headgear": "beret", "beard": "full", "eyewear": "sunglasses",
     "hair": "#585654",
     "shirt": "#58603C", "shirt_dk": "#434A2C", "pants": "#4A483A", "vest": "#423A2E", "vest_alt": "#5C503C",
     "headgear_col": "#A82220", "headgear_dk": "#7C1614", "scarf_col": "#C8B898", "cloak_col": "#5A503C"},
]

for cfg in REGULAR_FIGHTERS + BOSS_FIGHTERS:
    build_warrior(cfg)

print(f"ALL {len(REGULAR_FIGHTERS)} REGULAR FIGHTERS + {len(BOSS_FIGHTERS)} BOSSES BUILT SUCCESSFULLY!")
