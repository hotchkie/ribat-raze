#!/usr/bin/env python3
"""Build 4 high-detail, organically sculpted stylized 3D fighters for Ribat Raze v0.13.0."""
import sys, os, math
import bpy
import bmesh
from mathutils import Vector, Euler, Matrix

sys.path.insert(0, "/workspace/ribat-raze/asset_pipeline")
from blender_utils import reset_scene, make_pbr_mat, assign_mat, export_glb, MODEL_DIR

def smooth_all(obj):
    if obj.type != "MESH":
        return
    for p in obj.data.polygons:
        p.use_smooth = True

def apply_all_mods(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    for m in list(obj.modifiers):
        if m.type != "ARMATURE":
            bpy.ops.object.modifier_apply(modifier=m.name)

def add_subsurf(obj, levels=2):
    m = obj.modifiers.new("Subsurf", "SUBSURF")
    m.levels = levels
    m.render_levels = levels
    apply_all_mods(obj)
    smooth_all(obj)
    return obj

def make_loft_mesh(name, rings, closed_caps=True):
    """Build an organic sculpted mesh from a list of rings: [(z, rx, ry, cx, cy, bulge_fn), ...]."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    segs = 20
    ring_verts = []
    for ring in rings:
        z, rx, ry, cx, cy = ring[:5]
        bfn = ring[5] if len(ring) > 5 else None
        verts = []
        for i in range(segs):
            ang = (i / segs) * math.tau
            r_mult = bfn(ang) if bfn else 1.0
            x = cx + math.cos(ang) * rx * r_mult
            y = cy + math.sin(ang) * ry * r_mult
            verts.append(bm.verts.new((x, y, z)))
        ring_verts.append(verts)
    for r in range(len(ring_verts) - 1):
        v0 = ring_verts[r]
        v1 = ring_verts[r + 1]
        for i in range(segs):
            ni = (i + 1) % segs
            bm.faces.new((v0[i], v0[ni], v1[ni], v1[i]))
    if closed_caps and len(ring_verts) >= 2:
        bm.faces.new(list(reversed(ring_verts[0])))
        bm.faces.new(ring_verts[-1])
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    smooth_all(obj)
    return obj

def make_tube_along_points(name, pts, radii, segs=16, ridge_fn=None):
    """Create a smooth organic sculpted tube along 3D curve points (great for turban coils, arms, curved mag)."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    ring_verts = []
    n = len(pts)
    for idx, (p, rad) in enumerate(zip(pts, radii)):
        p = Vector(p)
        if idx == 0:
            tangent = (Vector(pts[1]) - p).normalized()
        elif idx == n - 1:
            tangent = (p - Vector(pts[-2])).normalized()
        else:
            tangent = (Vector(pts[idx + 1]) - Vector(pts[idx - 1])).normalized()
        up = Vector((0, 0, 1)) if abs(tangent.z) < 0.92 else Vector((1, 0, 0))
        side = tangent.cross(up).normalized()
        binorm = side.cross(tangent).normalized()
        verts = []
        t_param = idx / max(1, n - 1)
        for s in range(segs):
            ang = (s / segs) * math.tau
            rm = ridge_fn(t_param, ang) if ridge_fn else 1.0
            rx = rad[0] if isinstance(rad, tuple) else rad
            ry = rad[1] if isinstance(rad, tuple) else rad
            pos = p + side * (math.cos(ang) * rx * rm) + binorm * (math.sin(ang) * ry * rm)
            verts.append(bm.verts.new(pos))
        ring_verts.append(verts)
    for r in range(n - 1):
        v0, v1 = ring_verts[r], ring_verts[r + 1]
        for s in range(segs):
            ns = (s + 1) % segs
            bm.faces.new((v0[s], v0[ns], v1[ns], v1[s]))
    bm.faces.new(list(reversed(ring_verts[0])))
    bm.faces.new(ring_verts[-1])
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    smooth_all(obj)
    return obj

def make_subdiv_box(name, loc, scale, rot=(0, 0, 0), subsurf_lv=2):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    o.rotation_euler = rot
    bpy.ops.object.transform_apply(scale=True, rotation=False)
    add_subsurf(o, subsurf_lv)
    return o

def make_mats(turban_rgb, shirt_rgb, vest_rgb, pants_rgb, commander=False):
    return {
        "skin":      make_pbr_mat("Skin", (0.76, 0.52, 0.34, 1.0), metallic=0.0, roughness=0.66),
        "skin_warm": make_pbr_mat("SkinWarm", (0.70, 0.44, 0.28, 1.0), metallic=0.0, roughness=0.68),
        "shirt":     make_pbr_mat("Shirt", (*shirt_rgb, 1.0), metallic=0.0, roughness=0.84),
        "vest":      make_pbr_mat("Vest", (*vest_rgb, 1.0), metallic=0.05, roughness=0.78),
        "pouch":     make_pbr_mat("Pouch", (0.42, 0.36, 0.24, 1.0), metallic=0.0, roughness=0.82),
        "pants":     make_pbr_mat("Pants", (*pants_rgb, 1.0), metallic=0.0, roughness=0.86),
        "boots":     make_pbr_mat("Boots", (0.14, 0.10, 0.08, 1.0), metallic=0.06, roughness=0.62),
        "sole":      make_pbr_mat("Sole", (0.07, 0.06, 0.06, 1.0), metallic=0.0, roughness=0.85),
        "gloves":    make_pbr_mat("Gloves", (0.16, 0.14, 0.12, 1.0), metallic=0.04, roughness=0.72),
        "belt":      make_pbr_mat("Belt", (0.18, 0.12, 0.08, 1.0), metallic=0.05, roughness=0.65),
        "brass":     make_pbr_mat("Brass", (0.88, 0.68, 0.22, 1.0), metallic=0.82, roughness=0.32),
        "beard":     make_pbr_mat("Beard", (0.07, 0.05, 0.05, 1.0), metallic=0.0, roughness=0.86),
        "turban":    make_pbr_mat("Turban", (*turban_rgb, 1.0), metallic=0.0, roughness=0.78),
        "turban_dk": make_pbr_mat("TurbanDk", (turban_rgb[0]*0.74, turban_rgb[1]*0.74, turban_rgb[2]*0.74, 1.0), metallic=0.0, roughness=0.84),
        "trim":      make_pbr_mat("Trim", (0.92, 0.74, 0.24, 1.0) if commander else (0.18, 0.18, 0.18, 1.0), metallic=0.78 if commander else 0.1, roughness=0.32 if commander else 0.75),
        "eye_white": make_pbr_mat("EyeW", (0.98, 0.97, 0.95, 1.0), metallic=0.0, roughness=0.22),
        "pupil":     make_pbr_mat("Pupil", (0.04, 0.03, 0.03, 1.0), metallic=0.0, roughness=0.14),
        "gun_metal": make_pbr_mat("GunMetal", (0.15, 0.16, 0.19, 1.0), metallic=0.84, roughness=0.34),
        "gun_dark":  make_pbr_mat("GunDark", (0.09, 0.10, 0.12, 1.0), metallic=0.75, roughness=0.45),
        "gun_wood":  make_pbr_mat("GunWood", (0.44, 0.24, 0.11, 1.0), metallic=0.0, roughness=0.58),
    }

def add_part(parts, bone_name, obj, mat):
    assign_mat(obj, mat)
    smooth_all(obj)
    parts.append((bone_name, obj))
    return obj

def build_fighter(out_name, turban_rgb, shirt_rgb, vest_rgb, pants_rgb, w_mult=1.0, sniper_scope=False, commander=False):
    reset_scene()
    mats = make_mats(turban_rgb, shirt_rgb, vest_rgb, pants_rgb, commander=commander)
    parts = []

    # ── 1. CHUNKY SCULPTED COMBAT BOOTS & BAGGY CARGO TROUSERS ──
    for side, sname in [(-1, "L"), (1, "R")]:
        sx = side * 0.145 * w_mult

        # Thick lugged boot sole
        sole = make_subdiv_box(f"Sole_{sname}", (sx, -0.045, 0.032), (0.165, 0.28, 0.064), subsurf_lv=2)
        add_part(parts, f"Shin_{sname}", sole, mats["sole"])

        # Sculpted boot upper + rounded toe cap
        boot_up = make_loft_mesh(f"Boot_{sname}", [
            (0.055, 0.080, 0.130, sx, -0.045),
            (0.110, 0.078, 0.115, sx, -0.035),
            (0.175, 0.075, 0.088, sx, -0.012),
            (0.245, 0.082, 0.084, sx, -0.005),
        ])
        add_part(parts, f"Shin_{sname}", boot_up, mats["boots"])

        # Rounded toe cap bumper
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=12, radius=0.074, location=(sx, -0.115, 0.095))
        toe = bpy.context.active_object
        toe.scale = (1.02, 1.05, 0.72)
        add_part(parts, f"Shin_{sname}", toe, mats["boots"])

        # Baggy tucked-in lower trouser with cloth crease folds
        shin_pants = make_loft_mesh(f"ShinPants_{sname}", [
            (0.220, 0.078*w_mult, 0.080*w_mult, sx, 0.0),
            (0.270, 0.106*w_mult, 0.102*w_mult, sx, -0.005, lambda a: 1.0 + 0.07*math.sin(a*5.0)),
            (0.360, 0.098*w_mult, 0.095*w_mult, sx, 0.0),
            (0.455, 0.094*w_mult, 0.096*w_mult, sx, -0.008),
        ])
        add_part(parts, f"Shin_{sname}", shin_pants, mats["pants"])

        # Sculpted knee pad / knee fold
        knee = make_subdiv_box(f"Knee_{sname}", (sx, -0.082*w_mult, 0.455), (0.11*w_mult, 0.055, 0.10), subsurf_lv=2)
        add_part(parts, f"Thigh_{sname}", knee, mats["vest"])

        # Baggy upper cargo thigh
        thigh = make_loft_mesh(f"Thigh_{sname}", [
            (0.440, 0.096*w_mult, 0.096*w_mult, sx, 0.0),
            (0.560, 0.116*w_mult, 0.110*w_mult, sx, 0.0, lambda a: 1.0 + 0.05*math.cos(a*4.0)),
            (0.690, 0.122*w_mult, 0.114*w_mult, sx*0.95, 0.0),
            (0.785, 0.118*w_mult, 0.108*w_mult, sx*0.88, 0.0),
        ])
        add_part(parts, f"Thigh_{sname}", thigh, mats["pants"])

        # Cargo thigh pocket
        cp = make_subdiv_box(f"CargoPkt_{sname}", (sx + side*0.108*w_mult, 0.0, 0.58), (0.045, 0.11, 0.14), subsurf_lv=2)
        add_part(parts, f"Thigh_{sname}", cp, mats["pants"])

    # ── 2. HIPS, TACTICAL BELT & BRASS BUCKLE ──
    hips = make_loft_mesh("Hips", [
        (0.70, 0.21*w_mult, 0.135*w_mult, 0, 0),
        (0.79, 0.225*w_mult, 0.145*w_mult, 0, 0),
        (0.86, 0.218*w_mult, 0.140*w_mult, 0, 0),
    ])
    add_part(parts, "Hips", hips, mats["pants"])

    belt = make_loft_mesh("Belt", [
        (0.825, 0.232*w_mult, 0.152*w_mult, 0, 0),
        (0.860, 0.236*w_mult, 0.155*w_mult, 0, 0),
        (0.895, 0.232*w_mult, 0.152*w_mult, 0, 0),
    ])
    add_part(parts, "Hips", belt, mats["belt"])

    buckle = make_subdiv_box("Buckle", (0, -0.156*w_mult, 0.86), (0.095, 0.032, 0.078), subsurf_lv=2)
    add_part(parts, "Hips", buckle, mats["brass"])

    # Side utility pouches on belt
    for side in (-1, 1):
        sp = make_subdiv_box(f"SidePouch_{side}", (side*0.232*w_mult, -0.02, 0.84), (0.068, 0.105, 0.115), subsurf_lv=2)
        add_part(parts, "Hips", sp, mats["pouch"])

    # ── 3. HEROIC SCULPTED TORSO, OLIVE SHIRT & LAYERED TACTICAL VEST ──
    torso = make_loft_mesh("Torso", [
        (0.85, 0.215*w_mult, 0.138*w_mult, 0, 0),
        (0.98, 0.235*w_mult, 0.155*w_mult, 0, -0.005),
        (1.13, 0.265*w_mult, 0.165*w_mult, 0, -0.008),
        (1.23, 0.240*w_mult, 0.145*w_mult, 0, 0),
        (1.28, 0.115*w_mult, 0.105*w_mult, 0, 0),
    ])
    add_part(parts, "Chest", torso, mats["shirt"])

    # Shirt collar + tanned neck
    neck = make_loft_mesh("Neck", [
        (1.22, 0.095, 0.092, 0, 0),
        (1.31, 0.088, 0.086, 0, -0.005),
    ])
    add_part(parts, "Chest", neck, mats["skin_warm"])

    # Layered sculpted tactical vest body
    vest = make_loft_mesh("Vest", [
        (0.885, 0.238*w_mult, 0.160*w_mult, 0, -0.002),
        (1.010, 0.256*w_mult, 0.175*w_mult, 0, -0.008),
        (1.145, 0.272*w_mult, 0.178*w_mult, 0, -0.008),
        (1.225, 0.235*w_mult, 0.148*w_mult, 0, 0),
    ])
    add_part(parts, "Chest", vest, mats["vest"])

    # Padded tactical shoulder straps / commander gold epaulettes
    for side in (-1, 1):
        strap = make_subdiv_box(f"Strap_{side}", (side*0.165*w_mult, -0.005, 1.225), (0.11, 0.24, 0.048), subsurf_lv=2)
        add_part(parts, "Chest", strap, mats["trim"] if commander else mats["vest"])

    # 4 Plump sculpted chest ammo pouches with top flaps!
    for idx, px in enumerate((-0.135, -0.046, 0.046, 0.135)):
        pch = make_subdiv_box(f"Pouch_{idx}", (px*w_mult, -0.178*w_mult, 0.99), (0.076, 0.068, 0.125), subsurf_lv=2)
        add_part(parts, "Chest", pch, mats["pouch"])
        flap = make_subdiv_box(f"Flap_{idx}", (px*w_mult, -0.188*w_mult, 1.032), (0.080, 0.056, 0.048), subsurf_lv=2)
        add_part(parts, "Chest", flap, mats["vest"])

    # Upper chest radio / grenade pouch
    radio = make_subdiv_box("ChestRadio", (-0.13*w_mult, -0.175*w_mult, 1.135), (0.072, 0.058, 0.088), subsurf_lv=2)
    add_part(parts, "Chest", radio, mats["pouch"])

    # ── 4. SCULPTED ARMS, ROLLED SLEEVES, TANNED FOREARMS & GLOVED HANDS ──
    for side, sname in [(-1, "L"), (1, "R")]:
        sh_pos = Vector((side*0.265*w_mult, 0.0, 1.165))
        el_pos = Vector((side*0.305*w_mult, -0.075, 0.995))
        wr_pos = Vector((side*0.165*w_mult, -0.295, 0.965))

        # Sculpted shoulder cap + upper sleeve
        u_arm = make_tube_along_points(
            f"UpperArm_{sname}",
            [sh_pos, sh_pos.lerp(el_pos, 0.35), sh_pos.lerp(el_pos, 0.72), el_pos],
            [0.102*w_mult, 0.095*w_mult, 0.086*w_mult, 0.084*w_mult],
            segs=16,
            ridge_fn=lambda t, a: 1.0 + 0.05*math.sin(t*12.0 + a*2.0)
        )
        add_part(parts, f"Arm_{sname}", u_arm, mats["shirt"])

        # Rolled-up shirt cuff near elbow!
        cuff_p = el_pos.lerp(wr_pos, 0.14)
        cuff = make_tube_along_points(
            f"Cuff_{sname}",
            [el_pos, cuff_p],
            [0.092*w_mult, 0.090*w_mult],
            segs=16
        )
        add_part(parts, f"Forearm_{sname}", cuff, mats["shirt"])

        # Muscular tanned forearm
        forearm = make_tube_along_points(
            f"Forearm_{sname}",
            [cuff_p, cuff_p.lerp(wr_pos, 0.50), wr_pos],
            [0.074*w_mult, 0.068*w_mult, 0.056*w_mult],
            segs=16
        )
        add_part(parts, f"Forearm_{sname}", forearm, mats["skin"])

        # Fingerless tactical gloved hand gripping rifle
        glove = make_subdiv_box(f"Glove_{sname}", wr_pos + Vector((0, -0.025, 0)), (0.092, 0.105, 0.088), subsurf_lv=2)
        add_part(parts, f"Forearm_{sname}", glove, mats["gloves"])

    # ── 5. DETAILED STYLIZED AK-STYLE ASSAULT RIFLE ──
    # Contoured steel receiver
    rec = make_subdiv_box("RifleReceiver", (0.04, -0.34, 0.975), (0.34, 0.062, 0.088), subsurf_lv=2)
    add_part(parts, "Forearm_R", rec, mats["gun_metal"])

    # Top dust cover ridge
    dust = make_subdiv_box("RifleDust", (0.05, -0.34, 1.015), (0.28, 0.050, 0.036), subsurf_lv=2)
    add_part(parts, "Forearm_R", dust, mats["gun_dark"])

    # Wooden contoured buttstock
    stock_pts = [(0.19, -0.34, 0.975), (0.28, -0.34, 0.960), (0.36, -0.34, 0.942)]
    stock = make_tube_along_points("RifleStock", stock_pts, [(0.032, 0.042), (0.034, 0.052), (0.034, 0.066)], segs=12)
    add_part(parts, "Forearm_R", stock, mats["gun_wood"])

    # Pistol grip
    grip = make_tube_along_points("RifleGrip", [(0.14, -0.34, 0.945), (0.17, -0.34, 0.855)], [0.028, 0.024], segs=12)
    add_part(parts, "Forearm_R", grip, mats["gun_wood"])

    # Wooden handguard
    hg = make_subdiv_box("RifleHandguard", (-0.16, -0.34, 0.978), (0.18, 0.068, 0.072), subsurf_lv=2)
    add_part(parts, "Forearm_R", hg, mats["gun_wood"])

    # Steel barrel + upper gas tube + muzzle brake + front sight post
    brl = make_tube_along_points("RifleBarrel", [(-0.22, -0.34, 0.985), (-0.46, -0.34, 0.985)], [0.018, 0.016], segs=14)
    add_part(parts, "Forearm_R", brl, mats["gun_metal"])
    gtube = make_tube_along_points("RifleGas", [(-0.18, -0.34, 1.012), (-0.33, -0.34, 1.012)], [0.014, 0.013], segs=12)
    add_part(parts, "Forearm_R", gtube, mats["gun_dark"])
    muzzle = make_tube_along_points("RifleMuzzle", [(-0.45, -0.34, 0.985), (-0.50, -0.34, 0.985)], [0.024, 0.022], segs=12)
    add_part(parts, "Forearm_R", muzzle, mats["gun_dark"])
    fsight = make_subdiv_box("RifleFSight", (-0.41, -0.34, 1.028), (0.024, 0.018, 0.055), subsurf_lv=1)
    add_part(parts, "Forearm_R", fsight, mats["gun_dark"])

    # Truly CURVED banana magazine!
    mag_pts = [
        (-0.02, -0.34, 0.940),
        (-0.04, -0.34, 0.875),
        (-0.08, -0.34, 0.815),
        (-0.13, -0.34, 0.770),
    ]
    mag = make_tube_along_points("RifleMag", mag_pts, [(0.024, 0.036)]*4, segs=12)
    add_part(parts, "Forearm_R", mag, mats["gun_dark"])

    if sniper_scope:
        scope = make_tube_along_points("SniperScope", [(0.10, -0.34, 1.062), (-0.12, -0.34, 1.062)], [0.026, 0.030], segs=14)
        add_part(parts, "Forearm_R", scope, mats["gun_dark"])

    # ── 6. EXPRESSIVE SCULPTED HEAD, FACE, EYES, FURROWED BROWS & LUSH BEARD ──
    HZ = 1.43
    # Sculpted anatomical cartoon head (slightly narrower jaw, rounded cheeks, defined brow)
    head_mesh = make_loft_mesh("SculptHead", [
        (HZ - 0.165, 0.115, 0.115, 0, -0.010),
        (HZ - 0.105, 0.162, 0.158, 0, -0.012),
        (HZ - 0.025, 0.184, 0.180, 0, -0.008),
        (HZ + 0.055, 0.186, 0.182, 0, -0.004),
        (HZ + 0.135, 0.170, 0.168, 0, 0.002),
        (HZ + 0.185, 0.115, 0.115, 0, 0.005),
    ])
    add_part(parts, "Head", head_mesh, mats["skin"])

    # Ears
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.046, location=(side*0.182, 0.005, HZ - 0.005))
        ear = bpy.context.active_object
        ear.scale = (0.55, 0.85, 1.12)
        add_part(parts, "Head", ear, mats["skin_warm"])

    # Sculpted cartoon nose (bridge + rounded tip)
    nose = make_tube_along_points(
        "Nose",
        [(0, -0.170, HZ + 0.032), (0, -0.198, HZ - 0.005), (0, -0.186, HZ - 0.024)],
        [0.022, 0.036, 0.026],
        segs=14
    )
    add_part(parts, "Head", nose, mats["skin_warm"])

    # Expressive eyes (white sclera + dark iris + tiny white specular catchlight) + furrowed brows
    for side in (-1, 1):
        ex = side * 0.064
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=12, radius=0.034, location=(ex, -0.164, HZ + 0.034))
        ew = bpy.context.active_object
        ew.scale = (1.05, 0.72, 1.02)
        add_part(parts, "Head", ew, mats["eye_white"])

        bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.020, location=(ex, -0.184, HZ + 0.033))
        ep = bpy.context.active_object
        ep.scale = (1.0, 0.65, 1.0)
        add_part(parts, "Head", ep, mats["pupil"])

        # Tiny specular catchlight dot in upper corner of eye
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=8, radius=0.0065, location=(ex - 0.008, -0.196, HZ + 0.042))
        add_part(parts, "Head", bpy.context.active_object, mats["eye_white"])

        # Thick sculpted furrowed eyebrow (curved organic tube!)
        brow = make_tube_along_points(
            f"Brow_{side}",
            [(side*0.020, -0.182, HZ + 0.062), (side*0.066, -0.186, HZ + 0.078), (side*0.114, -0.168, HZ + 0.072)],
            [0.017, 0.021, 0.015],
            segs=12
        )
        add_part(parts, "Head", brow, mats["beard"])

    # Lush sculpted full beard with hair-tuft ridge sculpting!
    beard = make_loft_mesh("SculptBeard", [
        (HZ - 0.235, 0.075, 0.068, 0, -0.078, lambda a: 1.0 + 0.09*math.sin(a*10.0)),
        (HZ - 0.185, 0.135, 0.115, 0, -0.082, lambda a: 1.0 + 0.08*math.sin(a*12.0)),
        (HZ - 0.115, 0.174, 0.145, 0, -0.072, lambda a: 1.0 + 0.07*math.sin(a*14.0)),
        (HZ - 0.055, 0.182, 0.148, 0, -0.055, lambda a: 1.0 + 0.05*math.sin(a*12.0)),
    ])
    add_part(parts, "Head", beard, mats["beard"])

    # Sideburns connecting beard up to turban
    for side in (-1, 1):
        sb = make_tube_along_points(
            f"Sideburn_{side}",
            [(side*0.155, -0.055, HZ - 0.075), (side*0.168, -0.035, HZ + 0.010), (side*0.165, -0.010, HZ + 0.085)],
            [0.044, 0.042, 0.038],
            segs=12
        )
        add_part(parts, "Head", sb, mats["beard"])

    # Thick sculpted mustache framing the nose & mouth!
    for side in (-1, 1):
        stache = make_tube_along_points(
            f"Mustache_{side}",
            [(0.0, -0.188, HZ - 0.042), (side*0.055, -0.185, HZ - 0.046), (side*0.115, -0.156, HZ - 0.068)],
            [0.028, 0.034, 0.026],
            segs=12
        )
        add_part(parts, "Head", stache, mats["beard"])

    # ── 7. MULTI-LAYERED WRAPPED CLOTH TURBAN (Organic sculpted folds + brow V + draped tail!) ──
    # Inner cloth dome
    dome = make_loft_mesh("TurbanDome", [
        (HZ + 0.110, 0.195, 0.195, 0, 0.010),
        (HZ + 0.185, 0.215, 0.218, 0, 0.012, lambda a: 1.0 + 0.03*math.sin(a*8.0)),
        (HZ + 0.260, 0.185, 0.188, 0, 0.015),
        (HZ + 0.305, 0.105, 0.105, 0, 0.015),
    ])
    add_part(parts, "Head", dome, mats["turban_dk"])

    # 5 Overlapping diagonal wrapped cloth coils with sinusoidal cloth-fold creases!
    coil_specs = [
        # (z_center, rad_x, rad_y, tube_r, tilt_x_deg, tilt_y_deg, mat_key)
        (HZ + 0.135, 0.195, 0.198, 0.058,  10,  12, "turban"),
        (HZ + 0.168, 0.205, 0.208, 0.056, -8,  -14, "turban"),
        (HZ + 0.205, 0.192, 0.196, 0.054,  12, -10, "turban_dk"),
        (HZ + 0.242, 0.168, 0.172, 0.050, -9,   11, "turban"),
        (HZ + 0.275, 0.125, 0.128, 0.044,  6,   -8, "turban"),
    ]
    for ci, (cz, rx, ry, tr, tx, ty, mkey) in enumerate(coil_specs):
        pts = []
        rads = []
        n_seg = 28
        rot_m = Euler((math.radians(tx), math.radians(ty), 0), "XYZ").to_matrix()
        for k in range(n_seg + 1):
            ang = (k / n_seg) * math.tau
            p_local = Vector((math.cos(ang)*rx, math.sin(ang)*ry, math.sin(ang*2.0 + ci)*0.014))
            p_world = rot_m @ p_local + Vector((0, 0.010, cz))
            pts.append(p_world)
            r_var = tr * (1.0 + 0.14 * math.sin(ang * 3.0 + ci * 1.4))
            rads.append((r_var * 0.92, r_var * 1.15))
        coil = make_tube_along_points(
            f"TurbanCoil_{ci}", pts, rads, segs=14,
            ridge_fn=lambda t, a: 1.0 + 0.08 * math.sin(a * 4.0 + t * 18.0)
        )
        add_part(parts, "Head", coil, mats[mkey])

    # Central V-shaped overlapping brow fold on forehead (signature look from concept art!)
    for side in (-1, 1):
        vfold = make_tube_along_points(
            f"TurbanBrowV_{side}",
            [(0.0, -0.215, HZ + 0.118), (side*0.105, -0.192, HZ + 0.148), (side*0.188, -0.095, HZ + 0.175)],
            [(0.042, 0.048), (0.048, 0.052), (0.042, 0.046)],
            segs=14
        )
        add_part(parts, "Head", vfold, mats["turban"])

    # Short draped turban fabric tail on the right-back side
    tail_pts = [
        (0.165, 0.095, HZ + 0.145),
        (0.195, 0.125, HZ + 0.075),
        (0.205, 0.140, HZ - 0.005),
        (0.195, 0.148, HZ - 0.075),
    ]
    tail = make_tube_along_points("TurbanTail", tail_pts, [(0.046, 0.022), (0.052, 0.020), (0.056, 0.018), (0.044, 0.014)], segs=12)
    add_part(parts, "Head", tail, mats["turban_dk"])

    if commander:
        # Gold braided commander turban band
        gpts = []
        for k in range(25):
            ang = (k / 24) * math.tau
            gpts.append((math.cos(ang)*0.212, math.sin(ang)*0.215 + 0.010, HZ + 0.155 + math.sin(ang)*0.018))
        gband = make_tube_along_points("CommanderBand", gpts, [0.016]*25, segs=10)
        add_part(parts, "Head", gband, mats["trim"])

    # ── 8. ARMATURE + VERTEX GROUPS + 5 SMOOTH NLA CLIPS ──
    bpy.ops.object.armature_add(enter_editmode=True, location=(0, 0, 0))
    arm = bpy.context.active_object
    arm.name = "FighterRig"
    eb = arm.data.edit_bones
    eb.remove(eb[0])

    def add_bone(name, head, tail, parent=None):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent:
            b.parent = eb[parent]
        return b

    add_bone("Hips", (0, 0, 0.78), (0, 0, 0.90))
    add_bone("Chest", (0, 0, 0.90), (0, 0, 1.25), "Hips")
    add_bone("Head", (0, 0, 1.25), (0, 0, 1.72), "Chest")
    for side, sname in [(-1, "L"), (1, "R")]:
        add_bone(f"Arm_{sname}", (side*0.26*w_mult, 0, 1.16), (side*0.30*w_mult, -0.075, 0.99), "Chest")
        add_bone(f"Forearm_{sname}", (side*0.30*w_mult, -0.075, 0.99), (side*0.16*w_mult, -0.295, 0.96), f"Arm_{sname}")
        add_bone(f"Thigh_{sname}", (side*0.145*w_mult, 0, 0.76), (side*0.145*w_mult, 0, 0.45), "Hips")
        add_bone(f"Shin_{sname}", (side*0.145*w_mult, 0, 0.45), (side*0.145*w_mult, 0, 0.04), f"Thigh_{sname}")
    bpy.ops.object.mode_set(mode="OBJECT")

    mesh_objs = []
    for bname, obj in parts:
        vg = obj.vertex_groups.new(name=bname)
        vg.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
        mesh_objs.append(obj)

    bpy.ops.object.select_all(action="DESELECT")
    for o in mesh_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = mesh_objs[0]
    bpy.ops.object.join()
    body = bpy.context.active_object
    body.name = "FighterMesh"
    body.parent = arm
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = arm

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
        arm.animation_data.action = None

    make_action("idle", {
        1:  {"Hips": {"loc": (0,0,-0.025)}, "Chest": {"rot": (3,0,2)}, "Head": {"rot": (-2,0,-12)}, "Arm_R": {"rot": (3,0,0)}},
        24: {"Hips": {"loc": (0,0, 0.020)}, "Chest": {"rot": (-3,0,-2)}, "Head": {"rot": (3,0, 12)}, "Arm_R": {"rot": (-3,0,0)}},
        48: {"Hips": {"loc": (0,0,-0.025)}, "Chest": {"rot": (3,0,2)}, "Head": {"rot": (-2,0,-12)}, "Arm_R": {"rot": (3,0,0)}},
    })
    make_action("taunt", {
        1:  {"Chest": {"rot": (0,0,0)}, "Arm_R": {"rot": (0,0,0)}, "Head": {"rot": (0,0,0)}},
        12: {"Chest": {"rot": (-10,0,6)}, "Arm_R": {"rot": (-46,0,12)}, "Head": {"rot": (-10,0,8)}},
        24: {"Chest": {"rot": (0,0,0)}, "Arm_R": {"rot": (0,0,0)}, "Head": {"rot": (0,0,0)}},
    })
    make_action("panic", {
        1:  {"Chest": {"rot": (-8,0,0)}, "Arm_L": {"rot": (-65,0,-18)}, "Arm_R": {"rot": (-65,0,18)}, "Head": {"rot": (-12,0,-18)}},
        10: {"Chest": {"rot": (-12,0,0)}, "Arm_L": {"rot": (-80,0,-24)}, "Arm_R": {"rot": (-80,0,24)}, "Head": {"rot": (-12,0, 18)}},
        20: {"Chest": {"rot": (-8,0,0)}, "Arm_L": {"rot": (-65,0,-18)}, "Arm_R": {"rot": (-65,0,18)}, "Head": {"rot": (-12,0,-18)}},
    })
    make_action("fall", {
        1:  {"Chest": {"rot": (-18,0,0)}, "Arm_L": {"rot": (-85,0,-30)}, "Arm_R": {"rot": (-85,0,30)}, "Thigh_L": {"rot": (-25,0,0)}, "Thigh_R": {"rot": (20,0,0)}},
        12: {"Chest": {"rot": (-24,0,0)}, "Arm_L": {"rot": (-70,0,-40)}, "Arm_R": {"rot": (-95,0,40)}, "Thigh_L": {"rot": (20,0,0)}, "Thigh_R": {"rot": (-25,0,0)}},
        24: {"Chest": {"rot": (-18,0,0)}, "Arm_L": {"rot": (-85,0,-30)}, "Arm_R": {"rot": (-85,0,30)}, "Thigh_L": {"rot": (-25,0,0)}, "Thigh_R": {"rot": (20,0,0)}},
    })
    make_action("death", {
        1:  {"Hips": {"loc": (0,0,0), "rot": (0,0,0)}, "Chest": {"rot": (0,0,0)}},
        18: {"Hips": {"loc": (0,0,-0.55), "rot": (82,0,0)}, "Chest": {"rot": (18,0,0)}, "Arm_L": {"rot": (-30,0,-40)}, "Arm_R": {"rot": (-30,0,40)}},
    })

    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = arm
    export_glb(os.path.join(MODEL_DIR, out_name), selected_only=True, export_animations=True)
    print(f"Exported sculpted {out_name} (verts={len(body.data.vertices)})")

# Export all 4 sculpted concept-art fighter colorways!
# 1. Emerald Green (#3E8E3A)
build_fighter("fighter_grunt.glb",     (0.18, 0.54, 0.19), (0.38, 0.43, 0.22), (0.20, 0.24, 0.16), (0.28, 0.32, 0.19), w_mult=1.00)
# 2. Royal Purple (#7D3EA8)
build_fighter("fighter_heavy.glb",     (0.49, 0.22, 0.66), (0.32, 0.34, 0.28), (0.22, 0.18, 0.24), (0.22, 0.24, 0.34), w_mult=1.10)
# 3. Burnt Orange (#D96F24)
build_fighter("fighter_sniper.glb",    (0.85, 0.43, 0.14), (0.44, 0.40, 0.24), (0.26, 0.22, 0.16), (0.32, 0.30, 0.20), w_mult=0.98, sniper_scope=True)
# 4. Crimson Red (#C22D25) + Gold Trim
build_fighter("fighter_commander.glb", (0.76, 0.16, 0.14), (0.34, 0.38, 0.21), (0.24, 0.17, 0.14), (0.25, 0.26, 0.18), w_mult=1.07, commander=True)
print("All 4 sculpted v0.13.0 fighters built!")
