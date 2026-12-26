#!/usr/bin/env python3
"""Build 4 combat-stance, high-contrast stylized 3D fighters for Ribat Raze v0.14.0."""
import sys, os, math
import bpy
import bmesh
from mathutils import Vector, Euler, Matrix

sys.path.insert(0, "/workspace/ribat-raze/asset_pipeline")
from blender_utils import reset_scene, make_pbr_mat, assign_mat, export_glb, MODEL_DIR

def hex_to_lin(h):
    h = h.lstrip("#")
    r = int(h[0:2], 16) / 255.0
    g = int(h[2:4], 16) / 255.0
    b = int(h[4:6], 16) / 255.0
    def to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (to_lin(r), to_lin(g), to_lin(b), 1.0)

def scale_lin(rgba, f):
    return (rgba[0] * f, rgba[1] * f, rgba[2] * f, rgba[3])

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

def make_loft_mesh(name, rings, closed_caps=True, segs=20):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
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
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    smooth_all(obj)
    return obj

def make_tube_along_points(name, pts, radii, segs=16, ridge_fn=None):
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
        binorm = tangent.cross(side).normalized()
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
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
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

def make_mats(turban_hex, shirt_hex, vest_hex, pants_hex, commander=False):
    turban_lin = hex_to_lin(turban_hex)
    return {
        "skin":      make_pbr_mat("Skin", hex_to_lin("#D6915E"), metallic=0.0, roughness=0.82),
        "skin_warm": make_pbr_mat("SkinWarm", hex_to_lin("#BD7848"), metallic=0.0, roughness=0.84),
        "shirt":     make_pbr_mat("Shirt", hex_to_lin(shirt_hex), metallic=0.0, roughness=0.88),
        "vest":      make_pbr_mat("Vest", hex_to_lin(vest_hex), metallic=0.0, roughness=0.86),
        "pouch":     make_pbr_mat("Pouch", hex_to_lin("#9A7638"), metallic=0.0, roughness=0.84),
        "pouch_dk":  make_pbr_mat("PouchDk", hex_to_lin("#7A5A28"), metallic=0.0, roughness=0.86),
        "pants":     make_pbr_mat("Pants", hex_to_lin(pants_hex), metallic=0.0, roughness=0.90),
        "boots":     make_pbr_mat("Boots", hex_to_lin("#422C1A"), metallic=0.0, roughness=0.80),
        "sole":      make_pbr_mat("Sole", hex_to_lin("#24170E"), metallic=0.0, roughness=0.90),
        "gloves":    make_pbr_mat("Gloves", hex_to_lin("#3B2B1E"), metallic=0.0, roughness=0.82),
        "belt":      make_pbr_mat("Belt", hex_to_lin("#5E411C"), metallic=0.0, roughness=0.78),
        "brass":     make_pbr_mat("Brass", hex_to_lin("#D4A537"), metallic=0.35, roughness=0.45),
        "beard":     make_pbr_mat("Beard", hex_to_lin("#14100E"), metallic=0.0, roughness=0.92),
        "turban":    make_pbr_mat("Turban", turban_lin, metallic=0.0, roughness=0.86),
        "turban_dk": make_pbr_mat("TurbanDk", scale_lin(turban_lin, 0.68), metallic=0.0, roughness=0.90),
        "trim":      make_pbr_mat("Trim", hex_to_lin("#D4A537") if commander else hex_to_lin("#333824"), metallic=0.35 if commander else 0.0, roughness=0.48 if commander else 0.85),
        "eye_white": make_pbr_mat("EyeW", hex_to_lin("#FAF6EE"), metallic=0.0, roughness=0.50),
        "pupil":     make_pbr_mat("Pupil", hex_to_lin("#120E0C"), metallic=0.0, roughness=0.45),
        "gun_metal": make_pbr_mat("GunMetal", hex_to_lin("#252930"), metallic=0.18, roughness=0.65),
        "gun_dark":  make_pbr_mat("GunDark", hex_to_lin("#16191E"), metallic=0.12, roughness=0.75),
        "gun_accent":make_pbr_mat("GunAccent", hex_to_lin("#3A404A"), metallic=0.22, roughness=0.60),
    }

def add_part(parts, bone_name, obj, mat):
    assign_mat(obj, mat)
    smooth_all(obj)
    parts.append((bone_name, obj))
    return obj

def build_fighter(out_name, turban_hex, shirt_hex, vest_hex, pants_hex, w_mult=1.0, sniper_scope=False, commander=False):
    reset_scene()
    mats = make_mats(turban_hex, shirt_hex, vest_hex, pants_hex, commander=commander)
    parts = []

    # ── 1. DYNAMIC BRACED COMBAT STANCE: WIDE BENT-KNEE LEGS & RUGGED BOOTS ──
    # Left leg planted forward-left, right leg braced back-right (matching zoomed-in combat stance!)
    leg_specs = [
        # (side, sname, hip_xy, knee_xy, ankle_xy, foot_yaw_deg)
        (-1, "L", (-0.14*w_mult,  0.00), (-0.21*w_mult, -0.10), (-0.23*w_mult, -0.05),  16.0),
        ( 1, "R", ( 0.14*w_mult,  0.02), ( 0.21*w_mult, -0.04), ( 0.24*w_mult,  0.06), -20.0),
    ]
    for side, sname, (hx, hy), (kx, ky), (ax, ay), fyaw in leg_specs:
        # Rugged lugged combat boot sole & upper angled outward in combat stance
        sole = make_subdiv_box(f"Sole_{sname}", (ax, ay - 0.045, 0.035), (0.175, 0.30, 0.070), rot=(0, 0, math.radians(fyaw)), subsurf_lv=2)
        add_part(parts, f"Shin_{sname}", sole, mats["sole"])

        boot_pts = [
            (ax, ay - 0.035, 0.055),
            (ax, ay - 0.015, 0.140),
            (ax, ay + 0.000, 0.235),
        ]
        boot_up = make_tube_along_points(f"Boot_{sname}", boot_pts, [(0.088, 0.125), (0.082, 0.098), (0.086, 0.088)], segs=16)
        add_part(parts, f"Shin_{sname}", boot_up, mats["boots"])

        # Rounded armored toe cap pointing along foot_yaw
        tx = ax - math.sin(math.radians(fyaw)) * 0.11
        ty = ay - math.cos(math.radians(fyaw)) * 0.11
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=12, radius=0.078, location=(tx, ty, 0.098))
        toe = bpy.context.active_object
        toe.scale = (1.05, 1.08, 0.72)
        add_part(parts, f"Shin_{sname}", toe, mats["boots"])

        # Baggy tucked-in lower trouser from boot cuff up to bent knee!
        shin_pts = [
            (ax, ay, 0.215),
            (ax * 0.7 + kx * 0.3, ay * 0.7 + ky * 0.3, 0.295),
            (ax * 0.3 + kx * 0.7, ay * 0.3 + ky * 0.7, 0.380),
            (kx, ky, 0.445),
        ]
        shin_pants = make_tube_along_points(
            f"ShinPants_{sname}", shin_pts,
            [0.085*w_mult, 0.118*w_mult, 0.110*w_mult, 0.104*w_mult],
            segs=16,
            ridge_fn=lambda t, a: 1.0 + 0.06*math.sin(a*5.0 + t*6.0)
        )
        add_part(parts, f"Shin_{sname}", shin_pants, mats["pants"])

        # Sculpted knee pad on bent knee
        knee = make_subdiv_box(f"Knee_{sname}", (kx, ky - 0.085*w_mult, 0.440), (0.115*w_mult, 0.060, 0.105), subsurf_lv=2)
        add_part(parts, f"Thigh_{sname}", knee, mats["vest"])

        # Baggy upper cargo thigh from bent knee up to lowered hips!
        thigh_pts = [
            (kx, ky, 0.430),
            (kx * 0.65 + hx * 0.35, ky * 0.65 + hy * 0.35, 0.545),
            (kx * 0.25 + hx * 0.75, ky * 0.25 + hy * 0.75, 0.655),
            (hx, hy, 0.745),
        ]
        thigh = make_tube_along_points(
            f"Thigh_{sname}", thigh_pts,
            [0.106*w_mult, 0.128*w_mult, 0.132*w_mult, 0.124*w_mult],
            segs=16,
            ridge_fn=lambda t, a: 1.0 + 0.05*math.cos(a*4.0)
        )
        add_part(parts, f"Thigh_{sname}", thigh, mats["pants"])

        # Cargo pocket on outer thigh
        cp_x = (kx + hx) * 0.5 + side * 0.115 * w_mult
        cp_y = (ky + hy) * 0.5
        cp = make_subdiv_box(f"CargoPkt_{sname}", (cp_x, cp_y, 0.565), (0.052, 0.115, 0.145), subsurf_lv=2)
        add_part(parts, f"Thigh_{sname}", cp, mats["pants"])

    # ── 2. LOWERED ATHLETIC HIPS, TACTICAL BELT & TAN LEATHER POUCHES ──
    hips = make_loft_mesh("Hips", [
        (0.66, 0.225*w_mult, 0.145*w_mult, 0, -0.005),
        (0.75, 0.240*w_mult, 0.155*w_mult, 0, -0.008),
        (0.83, 0.232*w_mult, 0.148*w_mult, 0, -0.008),
    ])
    add_part(parts, "Hips", hips, mats["pants"])

    belt = make_loft_mesh("Belt", [
        (0.790, 0.248*w_mult, 0.162*w_mult, 0, -0.008),
        (0.825, 0.252*w_mult, 0.166*w_mult, 0, -0.008),
        (0.860, 0.248*w_mult, 0.162*w_mult, 0, -0.008),
    ])
    add_part(parts, "Hips", belt, mats["belt"])

    buckle = make_subdiv_box("Buckle", (0, -0.172*w_mult, 0.825), (0.100, 0.036, 0.080), subsurf_lv=2)
    add_part(parts, "Hips", buckle, mats["brass"])

    # Chunky tan-brown leather side utility pouches (prominent in close-up!)
    for side in (-1, 1):
        sp = make_subdiv_box(f"SidePouch_{side}", (side*0.248*w_mult, -0.035, 0.815), (0.082, 0.125, 0.130), subsurf_lv=2)
        add_part(parts, "Hips", sp, mats["pouch"])
        sflap = make_subdiv_box(f"SideFlap_{side}", (side*0.255*w_mult, -0.035, 0.858), (0.086, 0.128, 0.044), subsurf_lv=2)
        add_part(parts, "Hips", sflap, mats["pouch_dk"])

    # ── 3. STOCKY HEROIC TORSO, OLIVE SHIRT & LAYERED TACTICAL VEST ──
    torso = make_loft_mesh("Torso", [
        (0.82, 0.228*w_mult, 0.148*w_mult, 0, -0.008),
        (0.95, 0.250*w_mult, 0.168*w_mult, 0, -0.015),
        (1.10, 0.282*w_mult, 0.178*w_mult, 0, -0.018),
        (1.20, 0.252*w_mult, 0.155*w_mult, 0, -0.010),
        (1.25, 0.120*w_mult, 0.110*w_mult, 0, -0.008),
    ])
    add_part(parts, "Chest", torso, mats["shirt"])

    neck = make_loft_mesh("Neck", [
        (1.19, 0.102, 0.098, 0, -0.008),
        (1.28, 0.094, 0.092, 0, -0.012),
    ])
    add_part(parts, "Chest", neck, mats["skin_warm"])

    vest = make_loft_mesh("Vest", [
        (0.855, 0.252*w_mult, 0.170*w_mult, 0, -0.010),
        (0.980, 0.272*w_mult, 0.186*w_mult, 0, -0.016),
        (1.115, 0.288*w_mult, 0.190*w_mult, 0, -0.018),
        (1.195, 0.248*w_mult, 0.158*w_mult, 0, -0.010),
    ])
    add_part(parts, "Chest", vest, mats["vest"])

    for side in (-1, 1):
        strap = make_subdiv_box(f"Strap_{side}", (side*0.175*w_mult, -0.015, 1.195), (0.115, 0.25, 0.052), subsurf_lv=2)
        add_part(parts, "Chest", strap, mats["trim"] if commander else mats["vest"])

    # 4 Plump tan-brown chest ammo pouches with overlapping flaps
    for idx, px in enumerate((-0.142, -0.048, 0.048, 0.142)):
        pch = make_subdiv_box(f"Pouch_{idx}", (px*w_mult, -0.192*w_mult, 0.955), (0.082, 0.072, 0.132), subsurf_lv=2)
        add_part(parts, "Chest", pch, mats["pouch"])
        flap = make_subdiv_box(f"Flap_{idx}", (px*w_mult, -0.202*w_mult, 1.000), (0.086, 0.060, 0.050), subsurf_lv=2)
        add_part(parts, "Chest", flap, mats["pouch_dk"])

    # ── 4. MUSCULAR COMBAT ARMS, ROLLED SLEEVES & HANDS GRIPPING RIFLE ──
    # Asymmetric rifle-ready grip: right hand on pistol grip, left hand forward on handguard!
    arm_specs = [
        # (side, sname, shoulder, elbow, wrist)
        (-1, "L", Vector((-0.285*w_mult, -0.015, 1.135)), Vector((-0.345*w_mult, -0.115, 0.955)), Vector((-0.165*w_mult, -0.335, 0.935))),
        ( 1, "R", Vector(( 0.285*w_mult, -0.010, 1.135)), Vector(( 0.340*w_mult, -0.095, 0.950)), Vector(( 0.145*w_mult, -0.325, 0.925))),
    ]
    for side, sname, sh_pos, el_pos, wr_pos in arm_specs:
        u_arm = make_tube_along_points(
            f"UpperArm_{sname}",
            [sh_pos, sh_pos.lerp(el_pos, 0.35), sh_pos.lerp(el_pos, 0.72), el_pos],
            [0.112*w_mult, 0.104*w_mult, 0.096*w_mult, 0.092*w_mult],
            segs=16,
            ridge_fn=lambda t, a: 1.0 + 0.05*math.sin(t*12.0 + a*2.0)
        )
        add_part(parts, f"Arm_{sname}", u_arm, mats["shirt"])

        cuff_p = el_pos.lerp(wr_pos, 0.15)
        cuff = make_tube_along_points(f"Cuff_{sname}", [el_pos, cuff_p], [0.100*w_mult, 0.096*w_mult], segs=16)
        add_part(parts, f"Forearm_{sname}", cuff, mats["shirt"])

        forearm = make_tube_along_points(
            f"Forearm_{sname}",
            [cuff_p, cuff_p.lerp(wr_pos, 0.50), wr_pos],
            [0.084*w_mult, 0.078*w_mult, 0.064*w_mult],
            segs=16
        )
        add_part(parts, f"Forearm_{sname}", forearm, mats["skin"])

        # Rugged hand gripping rifle
        hand = make_subdiv_box(f"Hand_{sname}", wr_pos + Vector((0, -0.025, 0)), (0.096, 0.108, 0.090), subsurf_lv=2)
        add_part(parts, f"Forearm_{sname}", hand, mats["skin_warm"])

    # ── 5. DARK MATTE-GUNMETAL TACTICAL ASSAULT RIFLE (Matching Close-Up!) ──
    RZ = 0.945
    RY = -0.355
    rec = make_subdiv_box("RifleReceiver", (0.03, RY, RZ), (0.36, 0.068, 0.094), subsurf_lv=2)
    add_part(parts, "Forearm_R", rec, mats["gun_metal"])

    rail = make_subdiv_box("RifleRail", (0.02, RY, RZ + 0.050), (0.28, 0.046, 0.032), subsurf_lv=2)
    add_part(parts, "Forearm_R", rail, mats["gun_dark"])

    # Reflex sight / carry optic on top rail (matches close-up!)
    optic = make_subdiv_box("RifleOptic", (0.04, RY, RZ + 0.082), (0.095, 0.042, 0.046), subsurf_lv=2)
    add_part(parts, "Forearm_R", optic, mats["gun_accent"])

    # Tactical buttstock
    stock_pts = [(0.19, RY, RZ), (0.29, RY, RZ - 0.012), (0.38, RY, RZ - 0.026)]
    stock = make_tube_along_points("RifleStock", stock_pts, [(0.034, 0.046), (0.036, 0.058), (0.038, 0.074)], segs=12)
    add_part(parts, "Forearm_R", stock, mats["gun_dark"])

    # Pistol grip
    grip = make_tube_along_points("RifleGrip", [(0.14, RY, RZ - 0.030), (0.175, RY, RZ - 0.125)], [0.030, 0.026], segs=12)
    add_part(parts, "Forearm_R", grip, mats["gun_dark"])

    # Tactical ribbed handguard
    hg = make_subdiv_box("RifleHandguard", (-0.19, RY, RZ + 0.004), (0.21, 0.072, 0.078), subsurf_lv=2)
    add_part(parts, "Forearm_R", hg, mats["gun_accent"])

    # Heavy barrel + gas block + front sight post + flash hider
    brl = make_tube_along_points("RifleBarrel", [(-0.26, RY, RZ + 0.010), (-0.52, RY, RZ + 0.010)], [0.020, 0.018], segs=14)
    add_part(parts, "Forearm_R", brl, mats["gun_metal"])
    muzzle = make_tube_along_points("RifleMuzzle", [(-0.50, RY, RZ + 0.010), (-0.56, RY, RZ + 0.010)], [0.026, 0.024], segs=12)
    add_part(parts, "Forearm_R", muzzle, mats["gun_dark"])
    fsight = make_subdiv_box("RifleFSight", (-0.43, RY, RZ + 0.052), (0.028, 0.020, 0.062), subsurf_lv=1)
    add_part(parts, "Forearm_R", fsight, mats["gun_dark"])

    # Curved tactical magazine
    mag_pts = [
        (-0.02, RY, RZ - 0.035),
        (-0.04, RY, RZ - 0.105),
        (-0.08, RY, RZ - 0.170),
        (-0.12, RY, RZ - 0.215),
    ]
    mag = make_tube_along_points("RifleMag", mag_pts, [(0.026, 0.040)]*4, segs=12)
    add_part(parts, "Forearm_R", mag, mats["gun_dark"])

    if sniper_scope:
        scope = make_tube_along_points("SniperScope", [(0.12, RY, RZ + 0.105), (-0.16, RY, RZ + 0.105)], [0.028, 0.034], segs=14)
        add_part(parts, "Forearm_R", scope, mats["gun_dark"])

    # ── 6. EXPRESSIVE HEROIC HEAD, SHARP EYES, INTENSE V-BROWS & PITCH-BLACK BEARD ──
    HZ = 1.41
    head_mesh = make_loft_mesh("SculptHead", [
        (HZ - 0.170, 0.125, 0.122, 0, -0.015),
        (HZ - 0.105, 0.176, 0.172, 0, -0.018),
        (HZ - 0.020, 0.198, 0.192, 0, -0.012),
        (HZ + 0.060, 0.200, 0.194, 0, -0.006),
        (HZ + 0.140, 0.182, 0.178, 0,  0.000),
        (HZ + 0.190, 0.122, 0.122, 0,  0.005),
    ])
    add_part(parts, "Head", head_mesh, mats["skin"])

    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.050, location=(side*0.196, 0.000, HZ - 0.005))
        ear = bpy.context.active_object
        ear.scale = (0.55, 0.85, 1.12)
        add_part(parts, "Head", ear, mats["skin_warm"])

    nose = make_tube_along_points(
        "Nose",
        [(0, -0.185, HZ + 0.032), (0, -0.218, HZ - 0.008), (0, -0.204, HZ - 0.028)],
        [0.024, 0.040, 0.028],
        segs=14
    )
    add_part(parts, "Head", nose, mats["skin_warm"])

    # Sharp expressive eyes + intense angled V-brows (matching close-up!)
    for side in (-1, 1):
        ex = side * 0.070
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=12, radius=0.038, location=(ex, -0.178, HZ + 0.032))
        ew = bpy.context.active_object
        ew.scale = (1.08, 0.72, 1.00)
        add_part(parts, "Head", ew, mats["eye_white"])

        bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.023, location=(ex, -0.200, HZ + 0.031))
        ep = bpy.context.active_object
        ep.scale = (1.0, 0.65, 1.0)
        add_part(parts, "Head", ep, mats["pupil"])

        # Intense downward-angled V-eyebrow!
        brow = make_tube_along_points(
            f"Brow_{side}",
            [(side*0.014, -0.198, HZ + 0.056), (side*0.070, -0.202, HZ + 0.076), (side*0.128, -0.180, HZ + 0.088)],
            [0.020, 0.024, 0.017],
            segs=12
        )
        add_part(parts, "Head", brow, mats["beard"])

    # Lush sculpted pitch-black full beard
    beard = make_loft_mesh("SculptBeard", [
        (HZ - 0.245, 0.082, 0.076, 0, -0.085, lambda a: 1.0 + 0.09*math.sin(a*10.0)),
        (HZ - 0.190, 0.148, 0.126, 0, -0.088, lambda a: 1.0 + 0.08*math.sin(a*12.0)),
        (HZ - 0.118, 0.190, 0.158, 0, -0.078, lambda a: 1.0 + 0.07*math.sin(a*14.0)),
        (HZ - 0.055, 0.198, 0.160, 0, -0.060, lambda a: 1.0 + 0.05*math.sin(a*12.0)),
    ])
    add_part(parts, "Head", beard, mats["beard"])

    for side in (-1, 1):
        sb = make_tube_along_points(
            f"Sideburn_{side}",
            [(side*0.168, -0.062, HZ - 0.078), (side*0.182, -0.040, HZ + 0.010), (side*0.178, -0.012, HZ + 0.092)],
            [0.048, 0.046, 0.042],
            segs=12
        )
        add_part(parts, "Head", sb, mats["beard"])

        stache = make_tube_along_points(
            f"Mustache_{side}",
            [(0.0, -0.204, HZ - 0.044), (side*0.060, -0.200, HZ - 0.048), (side*0.124, -0.168, HZ - 0.072)],
            [0.030, 0.038, 0.028],
            segs=12
        )
        add_part(parts, "Head", stache, mats["beard"])

    # ── 7. CHUNKY MULTI-LAYERED WRAPPED TURBAN WITH DEEP FOLDS ──
    dome = make_loft_mesh("TurbanDome", [
        (HZ + 0.112, 0.210, 0.210, 0, 0.008),
        (HZ + 0.192, 0.232, 0.235, 0, 0.010, lambda a: 1.0 + 0.035*math.sin(a*8.0)),
        (HZ + 0.272, 0.200, 0.202, 0, 0.012),
        (HZ + 0.320, 0.115, 0.115, 0, 0.014),
    ])
    add_part(parts, "Head", dome, mats["turban_dk"])

    coil_specs = [
        (HZ + 0.172, 0.212, 0.215, 0.064,  11,  13, "turban"),
        (HZ + 0.208, 0.224, 0.226, 0.062,  -9, -15, "turban"),
        (HZ + 0.244, 0.210, 0.214, 0.060,  13, -11, "turban_dk"),
        (HZ + 0.280, 0.182, 0.186, 0.056, -10,  12, "turban"),
        (HZ + 0.312, 0.136, 0.140, 0.048,   7,  -9, "turban"),
    ]
    for ci, (cz, rx, ry, tr, tx, ty, mkey) in enumerate(coil_specs):
        pts, rads = [], []
        n_seg = 28
        rot_m = Euler((math.radians(tx), math.radians(ty), 0), "XYZ").to_matrix()
        for k in range(n_seg + 1):
            ang = (k / n_seg) * math.tau
            p_local = Vector((math.cos(ang)*rx, math.sin(ang)*ry, math.sin(ang*2.0 + ci)*0.016))
            pts.append(rot_m @ p_local + Vector((0, 0.008, cz)))
            r_var = tr * (1.0 + 0.15 * math.sin(ang * 3.0 + ci * 1.4))
            rads.append((r_var * 0.92, r_var * 1.18))
        coil = make_tube_along_points(
            f"TurbanCoil_{ci}", pts, rads, segs=14,
            ridge_fn=lambda t, a: 1.0 + 0.09 * math.sin(a * 4.0 + t * 18.0)
        )
        add_part(parts, "Head", coil, mats[mkey])

    for side in (-1, 1):
        vfold = make_tube_along_points(
            f"TurbanBrowV_{side}",
            [(0.0, -0.232, HZ + 0.150), (side*0.115, -0.208, HZ + 0.182), (side*0.204, -0.102, HZ + 0.208)],
            [(0.046, 0.052), (0.052, 0.056), (0.046, 0.050)],
            segs=14
        )
        add_part(parts, "Head", vfold, mats["turban"])

    tail_pts = [
        (0.178, 0.102, HZ + 0.150),
        (0.210, 0.134, HZ + 0.075),
        (0.220, 0.148, HZ - 0.005),
        (0.208, 0.156, HZ - 0.080),
    ]
    tail = make_tube_along_points("TurbanTail", tail_pts, [(0.050, 0.024), (0.056, 0.022), (0.060, 0.020), (0.048, 0.016)], segs=12)
    add_part(parts, "Head", tail, mats["turban_dk"])

    if commander:
        gpts = []
        for k in range(25):
            ang = (k / 24) * math.tau
            gpts.append((math.cos(ang)*0.228, math.sin(ang)*0.232 + 0.008, HZ + 0.162 + math.sin(ang)*0.020))
        gband = make_tube_along_points("CommanderBand", gpts, [0.018]*25, segs=10)
        add_part(parts, "Head", gband, mats["trim"])

    # ── 8. ARMATURE + VERTEX GROUPS + 5 COMBAT-STANCE NLA CLIPS ──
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

    add_bone("Hips", (0, 0, 0.74), (0, 0, 0.87))
    add_bone("Chest", (0, 0, 0.87), (0, 0, 1.22), "Hips")
    add_bone("Head", (0, 0, 1.22), (0, 0, 1.72), "Chest")
    for side, sname, sh, el, wr in arm_specs:
        add_bone(f"Arm_{sname}", sh, el, "Chest")
        add_bone(f"Forearm_{sname}", el, wr, f"Arm_{sname}")
    for side, sname, (hx, hy), (kx, ky), (ax, ay), _ in leg_specs:
        add_bone(f"Thigh_{sname}", (hx, hy, 0.73), (kx, ky, 0.44), "Hips")
        add_bone(f"Shin_{sname}", (kx, ky, 0.44), (ax, ay, 0.04), f"Thigh_{sname}")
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

    # Braced combat-stance idle with subtle breathing & rifle sway!
    make_action("idle", {
        1:  {"Hips": {"loc": (0,0,-0.018)}, "Chest": {"rot": (4,0,6)},  "Head": {"rot": (-2,0,-10)}, "Arm_R": {"rot": (3,0,2)},  "Arm_L": {"rot": (2,0,-2)}},
        24: {"Hips": {"loc": (0,0, 0.014)}, "Chest": {"rot": (-2,0,2)}, "Head": {"rot": (2,0,  8)},  "Arm_R": {"rot": (-3,0,-2)}, "Arm_L": {"rot": (-2,0,2)}},
        48: {"Hips": {"loc": (0,0,-0.018)}, "Chest": {"rot": (4,0,6)},  "Head": {"rot": (-2,0,-10)}, "Arm_R": {"rot": (3,0,2)},  "Arm_L": {"rot": (2,0,-2)}},
    })
    make_action("taunt", {
        1:  {"Chest": {"rot": (0,0,0)},    "Arm_R": {"rot": (0,0,0)},    "Head": {"rot": (0,0,0)}},
        12: {"Chest": {"rot": (-10,0,8)},  "Arm_R": {"rot": (-44,0,14)}, "Head": {"rot": (-10,0,8)}},
        24: {"Chest": {"rot": (0,0,0)},    "Arm_R": {"rot": (0,0,0)},    "Head": {"rot": (0,0,0)}},
    })
    make_action("panic", {
        1:  {"Chest": {"rot": (-8,0,0)},  "Arm_L": {"rot": (-62,0,-18)}, "Arm_R": {"rot": (-62,0,18)}, "Head": {"rot": (-10,0,-16)}},
        10: {"Chest": {"rot": (-12,0,0)}, "Arm_L": {"rot": (-78,0,-24)}, "Arm_R": {"rot": (-78,0,24)}, "Head": {"rot": (-10,0, 16)}},
        20: {"Chest": {"rot": (-8,0,0)},  "Arm_L": {"rot": (-62,0,-18)}, "Arm_R": {"rot": (-62,0,18)}, "Head": {"rot": (-10,0,-16)}},
    })
    make_action("fall", {
        1:  {"Chest": {"rot": (-18,0,0)}, "Arm_L": {"rot": (-82,0,-30)}, "Arm_R": {"rot": (-82,0,30)}, "Thigh_L": {"rot": (-25,0,0)}, "Thigh_R": {"rot": (20,0,0)}},
        12: {"Chest": {"rot": (-24,0,0)}, "Arm_L": {"rot": (-68,0,-40)}, "Arm_R": {"rot": (-92,0,40)}, "Thigh_L": {"rot": (20,0,0)},  "Thigh_R": {"rot": (-25,0,0)}},
        24: {"Chest": {"rot": (-18,0,0)}, "Arm_L": {"rot": (-82,0,-30)}, "Arm_R": {"rot": (-82,0,30)}, "Thigh_L": {"rot": (-25,0,0)}, "Thigh_R": {"rot": (20,0,0)}},
    })
    make_action("death", {
        1:  {"Hips": {"loc": (0,0,0),     "rot": (0,0,0)},  "Chest": {"rot": (0,0,0)}},
        18: {"Hips": {"loc": (0,0,-0.55), "rot": (82,0,0)}, "Chest": {"rot": (18,0,0)}, "Arm_L": {"rot": (-30,0,-40)}, "Arm_R": {"rot": (-30,0,40)}},
    })

    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = arm
    export_glb(os.path.join(MODEL_DIR, out_name), selected_only=True, export_animations=True)
    print(f"Exported v0.14.0 combat-stance {out_name} (verts={len(body.data.vertices)})")

# 4 Rich, Non-Pastel Combat-Stance Fighters (sRGB hex converted cleanly to linear!)
build_fighter("fighter_grunt.glb",     "#387A2B", "#5B6430", "#4F5829", "#646D35", w_mult=1.00)
build_fighter("fighter_heavy.glb",     "#6C3294", "#545C2E", "#4A5226", "#5E6632", w_mult=1.10)
build_fighter("fighter_sniper.glb",    "#C96018", "#5E6632", "#4F5829", "#646D35", w_mult=0.98, sniper_scope=True)
build_fighter("fighter_commander.glb", "#AD221E", "#555E2C", "#464F24", "#5B6430", w_mult=1.07, commander=True)
print("All 4 v0.14.0 combat-stance fighters built!")
