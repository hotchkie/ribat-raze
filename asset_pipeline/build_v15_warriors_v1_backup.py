import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler, Matrix

MODEL_DIR = "/workspace/ribat-raze/assets/models"
os.makedirs(MODEL_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def srgb_to_linear(c):
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def hex_to_rgba(h, alpha=1.0):
    h = h.lstrip("#")
    r = srgb_to_linear(int(h[0:2], 16) / 255.0)
    g = srgb_to_linear(int(h[2:4], 16) / 255.0)
    b = srgb_to_linear(int(h[4:6], 16) / 255.0)
    return (r, g, b, alpha)


def make_mat(name, hex_col, roughness=0.82, metallic=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = hex_to_rgba(hex_col)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return mat


def shade_smooth(obj):
    if obj.type != "MESH":
        return
    for p in obj.data.polygons:
        p.use_smooth = True


def add_part(parts, bone_name, obj, mat):
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)
    shade_smooth(obj)
    parts.append((bone_name, obj))
    return obj


def make_loft(name, rings, segs=18, cap_bottom=True, cap_top=True):
    """
    rings: list of (z, rx, ry, cx, cy) or (z, rx, ry, cx, cy, mod_fn)
    mod_fn(angle) -> radial multiplier
    """
    bm = bmesh.new()
    ring_verts = []
    for r in rings:
        z, rx, ry, cx, cy = r[0], r[1], r[2], r[3], r[4]
        mod_fn = r[5] if len(r) > 5 else None
        verts = []
        for i in range(segs):
            ang = (i / segs) * math.tau
            m = mod_fn(ang) if mod_fn else 1.0
            vx = cx + math.cos(ang) * rx * m
            vy = cy + math.sin(ang) * ry * m
            verts.append(bm.verts.new((vx, vy, z)))
        ring_verts.append(verts)
    for ri in range(len(ring_verts) - 1):
        r0 = ring_verts[ri]
        r1 = ring_verts[ri + 1]
        for i in range(segs):
            ni = (i + 1) % segs
            bm.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
    if cap_bottom and len(ring_verts[0]) >= 3:
        bm.faces.new(list(reversed(ring_verts[0])))
    if cap_top and len(ring_verts[-1]) >= 3:
        bm.faces.new(ring_verts[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def make_tube(name, points, radii, segs=12, cap_start=True, cap_end=True, ridge_fn=None):
    """
    points: list of (x,y,z) or Vector
    radii: list of float or (rx, ry)
    """
    pts = [Vector(p) for p in points]
    n = len(pts)
    bm = bmesh.new()
    rings = []
    prev_up = Vector((0, 0, 1))
    for idx, p in enumerate(pts):
        if idx == 0:
            tang = (pts[1] - pts[0]).normalized()
        elif idx == n - 1:
            tang = (pts[-1] - pts[-2]).normalized()
        else:
            tang = (pts[idx + 1] - pts[idx - 1]).normalized()
        if tang.length < 1e-6:
            tang = Vector((0, 0, 1))
        if abs(tang.dot(prev_up)) > 0.96:
            ref = Vector((1, 0, 0))
        else:
            ref = prev_up
        side = tang.cross(ref).normalized()
        up = side.cross(tang).normalized()
        prev_up = up

        rad = radii[idx]
        rx, ry = (rad[0], rad[1]) if isinstance(rad, (tuple, list)) else (rad, rad)
        t = idx / max(1, n - 1)
        ring = []
        for s in range(segs):
            ang = (s / segs) * math.tau
            m = ridge_fn(t, ang) if ridge_fn else 1.0
            v = p + side * (math.cos(ang) * rx * m) + up * (math.sin(ang) * ry * m)
            ring.append(bm.verts.new(v))
        rings.append(ring)

    for ri in range(n - 1):
        r0 = rings[ri]
        r1 = rings[ri + 1]
        for s in range(segs):
            ns = (s + 1) % segs
            bm.faces.new((r0[s], r0[ns], r1[ns], r1[s]))
    if cap_start:
        bm.faces.new(list(reversed(rings[0])))
    if cap_end:
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def make_box(name, size, loc, rot_deg=(0, 0, 0), bevel=0.008):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    obj.rotation_euler = Euler([math.radians(a) for a in rot_deg], "XYZ")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if bevel > 0.0:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES")
        bm.to_mesh(obj.data)
        bm.free()
    return obj


def make_cyl(name, r1, r2, depth, loc, rot_deg=(0, 0, 0), segs=14):
    bpy.ops.mesh.primitive_cone_add(vertices=segs, radius1=r1, radius2=r2, depth=depth, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = Euler([math.radians(a) for a in rot_deg], "XYZ")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return obj


def make_sphere(name, radius, loc, scale=(1, 1, 1), rot_deg=(0, 0, 0), segs=14, rings=10):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=radius, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    obj.rotation_euler = Euler([math.radians(a) for a in rot_deg], "XYZ")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return obj


def rot_z(pt, deg):
    a = math.radians(deg)
    ca, sa = math.cos(a), math.sin(a)
    return Vector((pt[0] * ca - pt[1] * sa, pt[0] * sa + pt[1] * ca, pt[2]))


def orient_and_place(obj, origin, forward_dir, up_hint=Vector((0, 0, 1))):
    """Align local -Y to forward_dir, local +Z to up_hint, placed at origin."""
    fwd = forward_dir.normalized()
    right = fwd.cross(up_hint).normalized()
    if right.length < 1e-4:
        right = Vector((1, 0, 0))
    up = right.cross(fwd).normalized()
    # Local -Y -> fwd, so local +Y -> -fwd; local +X -> -right (since right = fwd x up, (-right) x (-fwd) = right x fwd = -up? Let's check!)
    # Standard right-handed basis: X = up.cross(-fwd) = (-fwd).cross(-up)... let's compute X = (-fwd).cross(up)? No: Y = -fwd, Z = up -> X = Y.cross(Z) = (-fwd).cross(up)
    y_axis = -fwd
    z_axis = up
    x_axis = y_axis.cross(z_axis).normalized()
    z_axis = x_axis.cross(y_axis).normalized()
    m = Matrix((
        (x_axis.x, y_axis.x, z_axis.x, origin.x),
        (x_axis.y, y_axis.y, z_axis.y, origin.y),
        (x_axis.z, y_axis.z, z_axis.z, origin.z),
        (0.0, 0.0, 0.0, 1.0),
    ))
    obj.matrix_world = m
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return obj


def build_weapon_parts(parts, bone_name, weapon_type, origin, fwd_dir, mats):
    """
    Build detailed weapon geometry in local space (buttstock at y=+0.22, grip at y=0, barrel pointing -Y),
    then orient & place at origin pointing along fwd_dir.
    Returns (grip_world, forehand_world) for exact hand placement!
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

        # Receiver
        add_w(make_box("W_Rec", (0.046, 0.24, 0.068), (0, -0.05, 0.02), bevel=0.006), rec_mat)
        # Buttstock (tucks back into shoulder at y=+0.22)
        add_w(make_box("W_Stock", (0.040, 0.22, 0.088), (0, 0.16, -0.008), rot_deg=(-5, 0, 0), bevel=0.007), stock_mat)
        # Pistol grip (y=0.02, z=-0.06)
        add_w(make_box("W_Grip", (0.036, 0.048, 0.105), (0, 0.025, -0.055), rot_deg=(18, 0, 0), bevel=0.006), gun_dark)
        # Curved Magazine
        mag_pts = [(0, -0.095, -0.015), (0, -0.108, -0.105), (0, -0.140, -0.185)]
        add_w(make_tube("W_Mag", mag_pts, [(0.016, 0.030), (0.015, 0.028), (0.014, 0.026)], segs=8), gun_mid if not is_ak else stock_mat)
        # Handguard
        add_w(make_box("W_HG", (0.048, 0.25, 0.056), (0, -0.29, 0.022), bevel=0.008), hg_mat)
        # Barrel + Gas tube + Muzzle brake
        add_w(make_cyl("W_Barrel", 0.013, 0.012, 0.34, (0, -0.52, 0.026), rot_deg=(90, 0, 0), segs=10), gun_dark)
        add_w(make_cyl("W_Muzzle", 0.018, 0.016, 0.055, (0, -0.70, 0.026), rot_deg=(90, 0, 0), segs=10), gun_mid)
        # Front sight post
        add_w(make_box("W_FSight", (0.014, 0.028, 0.055), (0, -0.54, 0.062), bevel=0.002), gun_dark)
        if not is_ak:
            # Iconic M16/M4 carry handle / top rail
            add_w(make_box("W_Handle", (0.026, 0.16, 0.038), (0, -0.05, 0.072), bevel=0.004), gun_dark)
        else:
            # AK gas block
            add_w(make_cyl("W_Gas", 0.011, 0.011, 0.16, (0, -0.34, 0.054), rot_deg=(90, 0, 0), segs=8), gun_dark)
        return wp((0, 0.025, -0.055)), wp((0, -0.28, -0.005))

    elif weapon_type in ("sniper", "sniper_heavy"):
        extra = 0.16 if weapon_type == "sniper_heavy" else 0.0
        add_w(make_box("W_Rec", (0.050, 0.28, 0.072), (0, -0.06, 0.02), bevel=0.006), gun_dark)
        add_w(make_box("W_Stock", (0.042, 0.24, 0.095), (0, 0.17, -0.005), bevel=0.007), gun_mid)
        add_w(make_box("W_Grip", (0.036, 0.048, 0.100), (0, 0.025, -0.055), rot_deg=(18, 0, 0), bevel=0.006), gun_dark)
        add_w(make_box("W_Mag", (0.032, 0.070, 0.110), (0, -0.10, -0.06), bevel=0.004), gun_mid)
        add_w(make_box("W_HG", (0.050, 0.30, 0.056), (0, -0.33, 0.020), bevel=0.008), gun_mid)
        add_w(make_cyl("W_Barrel", 0.015, 0.014, 0.44 + extra, (0, -0.62 - extra * 0.5, 0.026), rot_deg=(90, 0, 0), segs=10), gun_dark)
        add_w(make_cyl("W_Supp", 0.024, 0.024, 0.16, (0, -0.84 - extra, 0.026), rot_deg=(90, 0, 0), segs=12), gun_mid)
        # Sniper Scope + mounts
        add_w(make_cyl("W_Scope", 0.022, 0.026, 0.28, (0, -0.09, 0.092), rot_deg=(90, 0, 0), segs=12), gun_dark)
        add_w(make_cyl("W_ScopeLens", 0.028, 0.024, 0.05, (0, -0.23, 0.092), rot_deg=(90, 0, 0), segs=12), gun_mid)
        add_w(make_box("W_Mount1", (0.022, 0.024, 0.040), (0, -0.02, 0.066), bevel=0.002), gun_mid)
        add_w(make_box("W_Mount2", (0.022, 0.024, 0.040), (0, -0.15, 0.066), bevel=0.002), gun_mid)
        return wp((0, 0.025, -0.055)), wp((0, -0.30, -0.005))

    elif weapon_type == "lmg":
        # Heavy PKM / Belt-fed Machine Gun
        add_w(make_box("W_Rec", (0.072, 0.34, 0.092), (0, -0.08, 0.02), bevel=0.008), gun_dark)
        add_w(make_box("W_Stock", (0.052, 0.20, 0.095), (0, 0.17, 0.00), bevel=0.007), gun_wood)
        add_w(make_box("W_Grip", (0.038, 0.050, 0.110), (0, 0.03, -0.06), rot_deg=(16, 0, 0), bevel=0.006), gun_dark)
        # Big Ammo Box on side/under receiver
        add_w(make_box("W_AmmoBox", (0.105, 0.140, 0.135), (-0.02, -0.12, -0.085), bevel=0.008), mats["vest_alt"])
        # Brass ammo belt draped from box
        belt_pts = [(-0.06, -0.12, -0.04), (-0.08, -0.10, 0.01), (-0.04, -0.10, 0.04)]
        add_w(make_tube("W_Belt", belt_pts, [0.020, 0.020, 0.018], segs=8), mats["brass"])
        # Heavy barrel + shroud + bipod
        add_w(make_cyl("W_Shroud", 0.026, 0.024, 0.28, (0, -0.36, 0.030), rot_deg=(90, 0, 0), segs=12), gun_mid)
        add_w(make_cyl("W_Barrel", 0.018, 0.016, 0.30, (0, -0.60, 0.030), rot_deg=(90, 0, 0), segs=10), gun_dark)
        add_w(make_cyl("W_Muzzle", 0.024, 0.020, 0.06, (0, -0.76, 0.030), rot_deg=(90, 0, 0), segs=10), gun_mid)
        # Forward side handle
        add_w(make_box("W_ForeGrip", (0.032, 0.036, 0.110), (0.04, -0.32, -0.02), rot_deg=(0, 0, 15), bevel=0.005), gun_dark)
        return wp((0, 0.03, -0.06)), wp((0.04, -0.32, -0.02))

    elif weapon_type == "rpg":
        # Classic RPG-7 Shoulder Launcher
        add_w(make_cyl("W_Tube", 0.030, 0.030, 0.84, (0, 0.02, 0.0), rot_deg=(90, 0, 0), segs=14), gun_mid)
        # Wooden heat shield around middle
        add_w(make_cyl("W_Heat", 0.038, 0.038, 0.26, (0, 0.06, 0.0), rot_deg=(90, 0, 0), segs=14), gun_wood)
        # Flared rear exhaust cone
        add_w(make_cyl("W_Exhaust", 0.056, 0.030, 0.16, (0, 0.48, 0.0), rot_deg=(90, 0, 0), segs=14), gun_dark)
        # Iconic bulbous PG-7V olive warhead at front
        add_w(make_cyl("W_WarStem", 0.024, 0.024, 0.14, (0, -0.46, 0.0), rot_deg=(90, 0, 0), segs=12), mats["rpg_green"])
        add_w(make_cyl("W_WarRear", 0.024, 0.066, 0.10, (0, -0.56, 0.0), rot_deg=(90, 0, 0), segs=14), mats["rpg_green"])
        add_w(make_cyl("W_WarNose", 0.066, 0.014, 0.16, (0, -0.68, 0.0), rot_deg=(90, 0, 0), segs=14), mats["rpg_green"])
        add_w(make_cyl("W_WarTip", 0.014, 0.008, 0.05, (0, -0.78, 0.0), rot_deg=(90, 0, 0), segs=10), gun_mid)
        # Front & rear pistol grips under tube
        add_w(make_box("W_Grip1", (0.034, 0.044, 0.115), (0, -0.22, -0.075), rot_deg=(12, 0, 0), bevel=0.005), gun_wood)
        add_w(make_box("W_Grip2", (0.034, 0.044, 0.110), (0, 0.00, -0.072), rot_deg=(8, 0, 0), bevel=0.005), gun_dark)
        return wp((0, -0.10, -0.085)), wp((0, -0.30, -0.082))

    else:
        # Compact Shotgun / SMG / Tactical Carbine
        add_w(make_box("W_Rec", (0.046, 0.22, 0.068), (0, -0.04, 0.02), bevel=0.006), gun_dark)
        add_w(make_box("W_Stock", (0.038, 0.19, 0.082), (0, 0.15, -0.006), bevel=0.006), gun_mid)
        add_w(make_box("W_Grip", (0.035, 0.046, 0.100), (0, 0.02, -0.055), rot_deg=(16, 0, 0), bevel=0.005), gun_dark)
        if weapon_type == "shotgun":
            add_w(make_cyl("W_Barrel", 0.016, 0.016, 0.42, (0, -0.34, 0.032), rot_deg=(90, 0, 0), segs=10), gun_dark)
            add_w(make_cyl("W_Tube", 0.015, 0.015, 0.36, (0, -0.31, 0.004), rot_deg=(90, 0, 0), segs=10), gun_mid)
            add_w(make_box("W_Pump", (0.048, 0.16, 0.048), (0, -0.29, 0.004), bevel=0.008), gun_wood)
        else:
            add_w(make_box("W_Mag", (0.028, 0.042, 0.155), (0, -0.09, -0.08), rot_deg=(-8, 0, 0), bevel=0.004), gun_mid)
            add_w(make_box("W_HG", (0.046, 0.17, 0.054), (0, -0.22, 0.020), bevel=0.007), gun_mid)
            add_w(make_cyl("W_Barrel", 0.014, 0.014, 0.22, (0, -0.38, 0.024), rot_deg=(90, 0, 0), segs=10), gun_dark)
        return wp((0, 0.02, -0.055)), wp((0, -0.25, -0.005))


def build_headgear(parts, cfg, hz, mats):
    hg = cfg["headgear"]
    # Head sits around (0, 0, hz), radius ~0.135
    if hg == "keffiyeh_wrap":
        # Flowing wrapped keffiyeh with black agal ring and draped shoulder tails
        dome = make_loft("KefDome", [
            (hz + 0.03, 0.150, 0.155, 0, 0.012),
            (hz + 0.11, 0.156, 0.162, 0, 0.014),
            (hz + 0.17, 0.125, 0.130, 0, 0.012),
            (hz + 0.20, 0.065, 0.068, 0, 0.010),
        ], segs=20)
        add_part(parts, "Head", dome, mats["headgear"])
        # Agal twin black cord ring
        for dz in (0.095, 0.120):
            pts = [(math.cos(k/24*math.tau)*0.156, math.sin(k/24*math.tau)*0.162 + 0.012, hz + dz) for k in range(25)]
            add_part(parts, "Head", make_tube(f"Agal_{dz}", pts, [0.016]*25, segs=8), mats["agal"])
        # Draped side/back cloth folds
        for side in (-1, 1):
            tpts = [(side*0.140, 0.03, hz + 0.05), (side*0.165, 0.05, hz - 0.05), (side*0.172, 0.06, hz - 0.16)]
            add_part(parts, "Head", make_tube(f"KefSide_{side}", tpts, [(0.036, 0.055), (0.042, 0.062), (0.044, 0.058)], segs=10), mats["headgear"])
        back_pts = [(0, 0.13, hz + 0.05), (0, 0.155, hz - 0.06), (0, 0.165, hz - 0.17)]
        add_part(parts, "Head", make_tube("KefBack", back_pts, [(0.135, 0.032), (0.155, 0.030), (0.165, 0.026)], segs=12), mats["headgear_dk"])

    elif hg == "keffiyeh_mask":
        # Tactical shemagh wrapped over head AND lower face (fierce eyes visible!)
        dome = make_loft("MaskDome", [
            (hz + 0.04, 0.148, 0.152, 0, 0.008),
            (hz + 0.12, 0.154, 0.158, 0, 0.010),
            (hz + 0.18, 0.118, 0.122, 0, 0.010),
            (hz + 0.21, 0.055, 0.055, 0, 0.008),
        ], segs=20)
        add_part(parts, "Head", dome, mats["headgear"])
        # Lower face wrap covering nose/mouth/chin
        wrap = make_loft("FaceMask", [
            (hz - 0.145, 0.125, 0.125, 0, -0.028),
            (hz - 0.085, 0.146, 0.152, 0, -0.022),
            (hz - 0.022, 0.144, 0.156, 0, -0.018),
            (hz + 0.012, 0.136, 0.146, 0, -0.012),
        ], segs=20)
        add_part(parts, "Head", wrap, mats["headgear_dk"])
        # Diagonal brow band
        pts = [(math.cos(k/24*math.tau)*0.154, math.sin(k/24*math.tau)*0.156 + 0.004, hz + 0.085 + math.sin(k/24*math.tau)*0.015) for k in range(25)]
        add_part(parts, "Head", make_tube("MaskBand", pts, [0.026]*25, segs=10), mats["headgear"])

    elif hg == "boonie_hat":
        # Crown
        crown = make_loft("BoonieCrown", [
            (hz + 0.06, 0.145, 0.150, 0, 0.005),
            (hz + 0.15, 0.136, 0.142, 0, 0.005),
            (hz + 0.18, 0.115, 0.120, 0, 0.005),
        ], segs=20)
        add_part(parts, "Head", crown, mats["headgear"])
        # Band around crown
        pts = [(math.cos(k/24*math.tau)*0.146, math.sin(k/24*math.tau)*0.150 + 0.005, hz + 0.095) for k in range(25)]
        add_part(parts, "Head", make_tube("BoonieBand", pts, [0.016]*25, segs=8), mats["headgear_dk"])
        # Wide floppy brim
        brim = make_loft("BoonieBrim", [
            (hz + 0.065, 0.142, 0.146, 0, 0.005),
            (hz + 0.048, 0.235, 0.245, 0, -0.005, lambda a: 1.0 + 0.05*math.sin(a*3.0)),
            (hz + 0.042, 0.242, 0.252, 0, -0.005, lambda a: 1.0 + 0.05*math.sin(a*3.0)),
        ], segs=24, cap_bottom=False, cap_top=True)
        add_part(parts, "Head", brim, mats["headgear"])

    elif hg == "patrol_cap":
        crown = make_loft("CapCrown", [
            (hz + 0.06, 0.144, 0.152, 0, 0.006),
            (hz + 0.14, 0.138, 0.146, 0, 0.008),
            (hz + 0.165, 0.122, 0.130, 0, 0.010),
        ], segs=20)
        add_part(parts, "Head", crown, mats["headgear"])
        # Curved front visor bill
        visor = make_box("CapVisor", (0.20, 0.13, 0.018), (0, -0.175, hz + 0.068), rot_deg=(10, 0, 0), bevel=0.006)
        add_part(parts, "Head", visor, mats["headgear_dk"])

    elif hg == "pakol_hat":
        # Traditional Afghan wool pakol: flat crown + thick rolled circular brim
        crown = make_loft("PakolTop", [
            (hz + 0.08, 0.148, 0.152, 0, 0.005),
            (hz + 0.17, 0.162, 0.166, 0, 0.008),
            (hz + 0.195, 0.140, 0.144, 0, 0.008),
        ], segs=20)
        add_part(parts, "Head", crown, mats["headgear"])
        pts = [(math.cos(k/24*math.tau)*0.160, math.sin(k/24*math.tau)*0.164 + 0.006, hz + 0.105 + math.cos(k/24*math.tau)*0.012) for k in range(25)]
        add_part(parts, "Head", make_tube("PakolRoll", pts, [0.036]*25, segs=12), mats["headgear_dk"])

    elif hg in ("tactical_helmet", "boss_helmet"):
        is_boss_h = (hg == "boss_helmet")
        dome = make_loft("HelmDome", [
            (hz + 0.02, 0.158, 0.168, 0, 0.012),
            (hz + 0.10, 0.164, 0.174, 0, 0.010),
            (hz + 0.17, 0.142, 0.148, 0, 0.008),
            (hz + 0.21, 0.082, 0.086, 0, 0.006),
        ], segs=22)
        add_part(parts, "Head", dome, mats["headgear"])
        # Helmet rim + side rails
        pts = [(math.cos(k/24*math.tau)*0.162, math.sin(k/24*math.tau)*0.172 + 0.010, hz + 0.035) for k in range(25)]
        add_part(parts, "Head", make_tube("HelmRim", pts, [0.015]*25, segs=8), mats["headgear_dk"])
        # Goggles mounted on helmet brow
        for sx in (-0.058, 0.058):
            add_part(parts, "Head", make_box(f"HGog_{sx}", (0.088, 0.044, 0.052), (sx, -0.166, hz + 0.095), bevel=0.008), mats["goggles"])
        if is_boss_h:
            # Heavy ballistic mandible/visor guard
            add_part(parts, "Head", make_box("BossVisor", (0.24, 0.075, 0.085), (0, -0.155, hz - 0.055), bevel=0.012), mats["headgear_dk"])

    elif hg == "beret":
        # Tilted military officer beret + gold badge
        beret = make_sphere("Beret", 0.158, (-0.035, 0.010, hz + 0.125), scale=(1.12, 1.05, 0.52), rot_deg=(8, -18, 0), segs=20, rings=12)
        add_part(parts, "Head", beret, mats["headgear"])
        pts = [(math.cos(k/24*math.tau)*0.140, math.sin(k/24*math.tau)*0.144 + 0.004, hz + 0.078) for k in range(25)]
        add_part(parts, "Head", make_tube("BeretBand", pts, [0.014]*25, segs=8), mats["leather"])
        add_part(parts, "Head", make_box("BeretBadge", (0.032, 0.014, 0.034), (0.055, -0.144, hz + 0.105), bevel=0.003), mats["brass"])

    elif hg == "bandanna":
        # Sculpted tousled hair + tied combat headband
        hair = make_loft("HairDome", [
            (hz + 0.05, 0.142, 0.148, 0, 0.008, lambda a: 1.0 + 0.06*math.sin(a*9.0)),
            (hz + 0.13, 0.146, 0.152, 0, 0.010, lambda a: 1.0 + 0.07*math.sin(a*11.0)),
            (hz + 0.18, 0.112, 0.118, 0, 0.010),
        ], segs=20)
        add_part(parts, "Head", hair, mats["hair"])
        pts = [(math.cos(k/24*math.tau)*0.148, math.sin(k/24*math.tau)*0.154 + 0.008, hz + 0.076) for k in range(25)]
        add_part(parts, "Head", make_tube("Bandanna", pts, [(0.016, 0.030)]*25, segs=10), mats["headgear"])
        for side in (-1, 1):
            tpts = [(side*0.04, 0.158, hz + 0.070), (side*0.08, 0.210, hz + 0.015), (side*0.10, 0.235, hz - 0.060)]
            add_part(parts, "Head", make_tube(f"BandTie_{side}", tpts, [0.018, 0.020, 0.012], segs=8), mats["headgear_dk"])

    elif hg in ("turban", "turban_emir"):
        is_emir = (hg == "turban_emir")
        extra_h = 0.055 if is_emir else 0.0
        dome = make_loft("TurbDome", [
            (hz + 0.06, 0.152, 0.156, 0, 0.008),
            (hz + 0.14 + extra_h*0.4, 0.174, 0.178, 0, 0.010, lambda a: 1.0 + 0.04*math.sin(a*7.0)),
            (hz + 0.21 + extra_h*0.8, 0.148, 0.152, 0, 0.012),
            (hz + 0.25 + extra_h, 0.080, 0.082, 0, 0.012),
        ], segs=22)
        add_part(parts, "Head", dome, mats["headgear_dk"])
        for ci, (dz, rx, tr, tx, ty) in enumerate([
            (0.11, 0.160, 0.042, 10, 12),
            (0.15 + extra_h*0.3, 0.168, 0.042, -9, -13),
            (0.19 + extra_h*0.6, 0.154, 0.038, 11, -10),
        ]):
            rot_m = Euler((math.radians(tx), math.radians(ty), 0), "XYZ").to_matrix()
            pts = [rot_m @ Vector((math.cos(k/24*math.tau)*rx, math.sin(k/24*math.tau)*rx, 0)) + Vector((0, 0.008, hz + dz)) for k in range(25)]
            add_part(parts, "Head", make_tube(f"TCoil_{ci}", pts, [tr]*25, segs=10), mats["headgear" if ci != 1 else "headgear_dk"])
        if is_emir:
            # Gold trim band + ruby/emerald jewel ornament
            pts = [(math.cos(k/24*math.tau)*0.172, math.sin(k/24*math.tau)*0.176 + 0.008, hz + 0.115) for k in range(25)]
            add_part(parts, "Head", make_tube("EmirGold", pts, [0.016]*25, segs=8), mats["brass"])
            add_part(parts, "Head", make_sphere("EmirJewel", 0.032, (0, -0.175, hz + 0.165), scale=(0.85, 0.65, 1.35)), mats["brass"])

    elif hg == "ghillie_hood":
        # Sleek angled tactical sniper hood framing dark goggles & lower face mask!
        hood = make_loft("SniperHood", [
            (hz - 0.10, 0.180, 0.170, 0, 0.032),
            (hz + 0.03, 0.162, 0.168, 0, 0.024),
            (hz + 0.13, 0.156, 0.164, 0, 0.016),
            (hz + 0.19, 0.108, 0.124, 0, 0.022),
        ], segs=22)
        add_part(parts, "Head", hood, mats["headgear"])
        add_part(parts, "Head", make_box("HoodBrow", (0.24, 0.10, 0.042), (0, -0.142, hz + 0.095), rot_deg=(16, 0, 0), bevel=0.012), mats["headgear_dk"])
        wrap = make_loft("HoodMask", [
            (hz - 0.13, 0.128, 0.130, 0, -0.028),
            (hz - 0.01, 0.142, 0.150, 0, -0.022),
        ], segs=18)
        add_part(parts, "Head", wrap, mats["headgear_dk"])

    else:
        # Bareheaded rugged hair
        hair = make_loft("BareHair", [
            (hz + 0.05, 0.142, 0.148, 0, 0.008, lambda a: 1.0 + 0.06*math.sin(a*9.0)),
            (hz + 0.13, 0.148, 0.154, 0, 0.010, lambda a: 1.0 + 0.08*math.sin(a*12.0)),
            (hz + 0.185, 0.115, 0.120, 0, 0.008),
        ], segs=20)
        add_part(parts, "Head", hair, mats["hair"])


def build_warrior(cfg):
    clear_scene()
    parts = []

    w_mult = cfg.get("w_mult", 1.0)
    h_mult = cfg.get("h_mult", 1.0)
    twist = cfg.get("twist_deg", 26.0)
    is_boss = cfg.get("is_boss", False)

    # Rich, realistic desert & military palette
    mats = {
        "skin":        make_mat("Skin",        cfg.get("skin", "#C88E62"), 0.72),
        "skin_warm":   make_mat("SkinWarm",    cfg.get("skin_dk", "#B47A50"), 0.75),
        "eye_white":   make_mat("EyeWhite",    "#F4F0E8", 0.45),
        "pupil":       make_mat("Pupil",       "#151210", 0.25),
        "hair":        make_mat("Hair",        cfg.get("hair", "#1B1614"), 0.85),
        "shirt":       make_mat("Shirt",       cfg["shirt"], 0.86),
        "shirt_dk":    make_mat("ShirtDk",     cfg.get("shirt_dk", cfg["shirt"]), 0.88),
        "pants":       make_mat("Pants",       cfg["pants"], 0.88),
        "vest":        make_mat("Vest",        cfg["vest"], 0.82),
        "vest_alt":    make_mat("VestAlt",     cfg.get("vest_alt", "#5A523B"), 0.82),
        "headgear":    make_mat("Headgear",    cfg["headgear_col"], 0.84),
        "headgear_dk": make_mat("HeadgearDk",  cfg.get("headgear_dk", cfg["headgear_col"]), 0.86),
        "scarf":       make_mat("Scarf",       cfg.get("scarf_col", "#C8B89A"), 0.85),
        "leather":     make_mat("Leather",     cfg.get("leather", "#4E3422"), 0.74),
        "boot":        make_mat("Boot",        cfg.get("boot", "#3A2C22"), 0.78),
        "sole":        make_mat("Sole",        "#1D1A18", 0.90),
        "gun_metal":   make_mat("GunMetal",    "#22252A", 0.42, 0.45),
        "gun_mid":     make_mat("GunMid",      "#3A4048", 0.48, 0.35),
        "gun_wood":    make_mat("GunWood",     "#6E4224", 0.65, 0.0),
        "brass":       make_mat("Brass",       "#C89B3C", 0.36, 0.65),
        "goggles":     make_mat("Goggles",     "#1A222B", 0.20, 0.40),
        "agal":        make_mat("Agal",        "#141416", 0.85),
        "rpg_green":   make_mat("RpgGreen",    "#3F5432", 0.68),
        "cloak":       make_mat("Cloak",       cfg.get("cloak_col", "#7A1C1C"), 0.84),
        "weapon_accent": make_mat("WeaponAcc", cfg.get("weapon_accent", "#C89B3C"), 0.35, 0.65),
    }

    # Vertical landmarks (Heroic stylized adult proportions: head ~1/6.2 of total height!)
    Z_ANKLE = 0.13 * h_mult
    Z_KNEE  = 0.50 * h_mult
    Z_HIP   = 0.90 * h_mult
    Z_WAIST = 1.00 * h_mult
    Z_CHEST = 1.38 * h_mult
    Z_SHLDR = 1.44 * h_mult
    Z_NECK  = 1.50 * h_mult
    Z_HEAD  = 1.66 * h_mult

    # ── 1. ASYMMETRIC TACTICAL LEGS & BOOTS ──
    # Lead Left leg (+X, stepped forward -Y); Trailing Right leg (-X, braced back +Y)
    hip_l = rot_z((+0.125 * w_mult,  0.00, Z_HIP), twist * 0.5)
    hip_r = rot_z((-0.125 * w_mult,  0.00, Z_HIP), twist * 0.5)
    knee_l = Vector((+0.155 * w_mult, -0.115, Z_KNEE))
    knee_r = Vector((-0.165 * w_mult, +0.065, Z_KNEE))
    ank_l  = Vector((+0.165 * w_mult, -0.135, Z_ANKLE))
    ank_r  = Vector((-0.185 * w_mult, +0.125, Z_ANKLE))

    leg_specs = [
        ("L", hip_l, knee_l, ank_l, -14.0),
        ("R", hip_r, knee_r, ank_r, +26.0),
    ]
    loose_pants = cfg.get("upper_style") == "tunic_kameez"
    thigh_r = (0.105 if loose_pants else 0.092) * w_mult
    shin_r  = (0.082 if loose_pants else 0.072) * w_mult

    for sname, hp, kn, ak, foot_yaw in leg_specs:
        # Thigh
        th = make_tube(f"Thigh_{sname}", [hp, (hp + kn) * 0.5, kn], [thigh_r * 1.06, thigh_r * 0.98, thigh_r * 0.84], segs=14)
        add_part(parts, f"Thigh_{sname}", th, mats["pants"])
        # Cargo bellows pocket on outer thigh
        if not loose_pants:
            side_x = 1.0 if sname == "L" else -1.0
            pm = (hp * 0.55 + kn * 0.45) + Vector((side_x * thigh_r * 0.85, 0.0, 0.0))
            add_part(parts, f"Thigh_{sname}", make_box(f"Pocket_{sname}", (0.045, 0.105, 0.135), pm, rot_deg=(0, 0, foot_yaw), bevel=0.008), mats["pants"])
        # Articulated Knee Pad
        kp = kn + Vector((0, -thigh_r * 0.65, 0.01))
        add_part(parts, f"Shin_{sname}", make_sphere(f"KneePad_{sname}", 0.056 * w_mult, kp, scale=(1.05, 0.62, 1.15)), mats["leather"] if not loose_pants else mats["pants"])
        # Shin
        sh = make_tube(f"Shin_{sname}", [kn, (kn + ak) * 0.5, ak], [shin_r * 1.02, shin_r * 0.92, shin_r * 0.78], segs=14)
        add_part(parts, f"Shin_{sname}", sh, mats["pants"])
        # Tactical Laced Desert Boot (sole + vamp + ankle cuff)
        fdir = Vector((math.sin(math.radians(foot_yaw)), -math.cos(math.radians(foot_yaw)), 0.0))
        boot_c = Vector((ak.x, ak.y, 0.068)) + fdir * 0.048
        add_part(parts, f"Shin_{sname}", make_box(f"BootUpper_{sname}", (0.115 * w_mult, 0.245, 0.105), boot_c, rot_deg=(0, 0, foot_yaw), bevel=0.018), mats["boot"])
        add_part(parts, f"Shin_{sname}", make_box(f"BootSole_{sname}", (0.125 * w_mult, 0.262, 0.036), Vector((boot_c.x, boot_c.y, 0.018)), rot_deg=(0, 0, foot_yaw), bevel=0.008), mats["sole"])
        add_part(parts, f"Shin_{sname}", make_cyl(f"BootCuff_{sname}", 0.068 * w_mult, 0.072 * w_mult, 0.11, Vector((ak.x, ak.y, 0.125)), segs=12), mats["boot"])

    # ── 2. PELVIS, BELT & LAYERED TORSO ──
    pelvis = make_loft("Pelvis", [
        (Z_HIP - 0.06, 0.175 * w_mult, 0.125 * w_mult, 0, 0.0),
        (Z_HIP + 0.02, 0.188 * w_mult, 0.132 * w_mult, 0, 0.0),
        (Z_WAIST,      0.172 * w_mult, 0.120 * w_mult, 0, 0.0),
    ], segs=18)
    pelvis.rotation_euler.z = math.radians(twist * 0.5)
    bpy.ops.object.select_all(action="DESELECT"); pelvis.select_set(True); bpy.context.view_layer.objects.active = pelvis
    bpy.ops.object.transform_apply(rotation=True)
    add_part(parts, "Hips", pelvis, mats["pants"])

    # Utility Belt + Brass Buckle + Side Holster / Canteen
    belt = make_loft("UtilityBelt", [
        (Z_WAIST - 0.042, 0.185 * w_mult, 0.132 * w_mult, 0, 0.0),
        (Z_WAIST + 0.018, 0.185 * w_mult, 0.132 * w_mult, 0, 0.0),
    ], segs=20)
    belt.rotation_euler.z = math.radians(twist * 0.7)
    bpy.ops.object.select_all(action="DESELECT"); belt.select_set(True); bpy.context.view_layer.objects.active = belt
    bpy.ops.object.transform_apply(rotation=True)
    add_part(parts, "Hips", belt, mats["leather"])
    bpos = rot_z((0.0, -0.136 * w_mult, Z_WAIST - 0.012), twist * 0.7)
    add_part(parts, "Hips", make_box("BeltBuckle", (0.068, 0.026, 0.058), bpos, rot_deg=(0, 0, twist * 0.7), bevel=0.005), mats["brass"])
    # Side utility pouch & canteen on belt
    ppos = rot_z((+0.190 * w_mult, -0.02, Z_WAIST - 0.04), twist * 0.7)
    add_part(parts, "Hips", make_box("HipPouch", (0.055, 0.085, 0.105), ppos, rot_deg=(0, 0, twist * 0.7), bevel=0.008), mats["vest_alt"])

    # Upper body garment (tapered V-shaped athletic torso!)
    upper_style = cfg.get("upper_style", "combat_jacket")
    torso = make_loft("Torso", [
        (Z_WAIST - 0.02, 0.172 * w_mult, 0.120 * w_mult, 0, 0.0),
        (Z_WAIST + 0.14, 0.196 * w_mult, 0.132 * w_mult, 0, 0.0),
        (Z_CHEST,        0.232 * w_mult, 0.142 * w_mult, 0, 0.0),
        (Z_SHLDR + 0.02, 0.215 * w_mult, 0.126 * w_mult, 0, 0.0),
        (Z_NECK,         0.105 * w_mult, 0.092 * w_mult, 0, 0.0),
    ], segs=20)
    torso.rotation_euler.z = math.radians(twist)
    bpy.ops.object.select_all(action="DESELECT"); torso.select_set(True); bpy.context.view_layer.objects.active = torso
    bpy.ops.object.transform_apply(rotation=True)
    add_part(parts, "Chest", torso, mats["shirt"])

    # Tunic / Kameez draped thigh skirt OR Jacket hem / Coat tail
    if upper_style in ("tunic_kameez", "trench_coat"):
        hem_bot = Z_KNEE + (0.04 if upper_style == "trench_coat" else 0.16)
        skirt = make_loft("TunicHem", [
            (hem_bot,        0.268 * w_mult, 0.215 * w_mult, 0, -0.015, lambda a: 1.0 + 0.04*math.sin(a*6.0)),
            (Z_HIP - 0.04,   0.228 * w_mult, 0.178 * w_mult, 0, -0.008, lambda a: 1.0 + 0.03*math.sin(a*6.0)),
            (Z_WAIST - 0.01, 0.192 * w_mult, 0.140 * w_mult, 0,  0.000),
        ], segs=22)
        skirt.rotation_euler.z = math.radians(twist * 0.65)
        bpy.ops.object.select_all(action="DESELECT"); skirt.select_set(True); bpy.context.view_layer.objects.active = skirt
        bpy.ops.object.transform_apply(rotation=True)
        add_part(parts, "Hips", skirt, mats["shirt"] if upper_style == "tunic_kameez" else mats["cloak"])
    elif upper_style == "combat_jacket":
        # Open jacket collar lapels on chest
        for sx in (-1, 1):
            lp = rot_z((sx * 0.088 * w_mult, -0.135 * w_mult, Z_SHLDR - 0.04), twist)
            add_part(parts, "Chest", make_box(f"Lapel_{sx}", (0.068, 0.028, 0.140), lp, rot_deg=(12, sx*14, twist), bevel=0.006), mats["shirt_dk"])

    # ── 3. TACTICAL RIG / ARMOR / CLOAK / BANDOLIER ──
    rig = cfg.get("rig", "plate_carrier")
    if rig in ("plate_carrier", "vest_pockets", "armored_cuirass"):
        vest = make_loft("TacVest", [
            (Z_WAIST + 0.04, 0.194 * w_mult, 0.140 * w_mult, 0, 0.0),
            (Z_WAIST + 0.18, 0.214 * w_mult, 0.150 * w_mult, 0, 0.0),
            (Z_CHEST + 0.02, 0.228 * w_mult, 0.152 * w_mult, 0, 0.0),
        ], segs=18)
        vest.rotation_euler.z = math.radians(twist)
        bpy.ops.object.select_all(action="DESELECT"); vest.select_set(True); bpy.context.view_layer.objects.active = vest
        bpy.ops.object.transform_apply(rotation=True)
        add_part(parts, "Chest", vest, mats["vest"])
        # Shoulder straps
        for sx in (-1, 1):
            spts = [
                rot_z((sx * 0.125 * w_mult, -0.135 * w_mult, Z_CHEST), twist),
                rot_z((sx * 0.130 * w_mult,  0.000,          Z_SHLDR + 0.035), twist),
                rot_z((sx * 0.125 * w_mult, +0.135 * w_mult, Z_CHEST), twist),
            ]
            add_part(parts, "Chest", make_tube(f"VStrap_{sx}", spts, [(0.038, 0.016)]*3, segs=8), mats["vest_alt"])
        # 3 Front MOLLE Magazine Pouches
        for pi, px in enumerate((-0.095, 0.0, 0.095)):
            pp = rot_z((px * w_mult, -0.158 * w_mult, Z_WAIST + 0.135), twist)
            add_part(parts, "Chest", make_box(f"MagPouch_{pi}", (0.068, 0.044, 0.118), pp, rot_deg=(0, 0, twist), bevel=0.007), mats["vest_alt"])
        # Chest radio + antenna on left shoulder
        rpos = rot_z((+0.135 * w_mult, -0.148 * w_mult, Z_CHEST - 0.04), twist)
        add_part(parts, "Chest", make_box("Radio", (0.048, 0.036, 0.088), rpos, rot_deg=(0, 0, twist), bevel=0.005), mats["gun_metal"])
        apos = rot_z((+0.148 * w_mult, -0.148 * w_mult, Z_CHEST + 0.09), twist)
        add_part(parts, "Chest", make_cyl("Antenna", 0.005, 0.003, 0.20, apos, segs=6), mats["gun_metal"])

    if rig in ("bandolier_x", "demo_bandoliers"):
        # Crossed leather ammo/grenade bandoliers across chest
        for sx in (-1, 1):
            bpts = [
                rot_z(( sx * 0.165 * w_mult, -0.125 * w_mult, Z_SHLDR + 0.02), twist),
                rot_z(( 0.0,                 -0.156 * w_mult, Z_WAIST + 0.20), twist),
                rot_z((-sx * 0.180 * w_mult, -0.110 * w_mult, Z_WAIST + 0.02), twist),
            ]
            add_part(parts, "Chest", make_tube(f"Bandolier_{sx}", bpts, [(0.034, 0.016)]*3, segs=8), mats["leather"])
            for k in range(4):
                t = 0.18 + k * 0.21
                gp = bpts[0].lerp(bpts[2], t) + rot_z((0, -0.022, 0), twist)
                if rig == "demo_bandoliers":
                    add_part(parts, "Chest", make_sphere(f"Gren_{sx}_{k}", 0.030, gp, scale=(0.85, 0.85, 1.25)), mats["rpg_green"])
                else:
                    add_part(parts, "Chest", make_cyl(f"Shell_{sx}_{k}", 0.009, 0.008, 0.055, gp, rot_deg=(0, sx*35, twist), segs=8), mats["brass"])

    if rig == "armored_cuirass":
        # Sleek angled ballistic shoulder plates + heavy armored chest plate
        for sx in (-1, 1):
            sp = rot_z((sx * 0.255 * w_mult, 0.0, Z_SHLDR - 0.01), twist)
            add_part(parts, "Chest", make_box(f"Pauldron_{sx}", (0.14 * w_mult, 0.20 * w_mult, 0.16), sp, rot_deg=(0, sx * 22, twist), bevel=0.022), mats["vest_alt"])
            sp2 = rot_z((sx * 0.268 * w_mult, 0.0, Z_SHLDR - 0.10), twist)
            add_part(parts, "Chest", make_box(f"PauldronLow_{sx}", (0.11 * w_mult, 0.17 * w_mult, 0.08), sp2, rot_deg=(0, sx * 14, twist), bevel=0.014), mats["vest"])
        cp = rot_z((0.0, -0.168 * w_mult, Z_CHEST - 0.06), twist)
        add_part(parts, "Chest", make_box("ChestPlate", (0.29 * w_mult, 0.058, 0.26), cp, rot_deg=(0, 0, twist), bevel=0.016), mats["vest_alt"])

    if cfg.get("has_cloak"):
        # Flowing desert commander / sniper cloak draped over shoulders & back!
        cloak = make_loft("BossCloak", [
            (Z_KNEE - 0.10, 0.34 * w_mult, 0.12, 0, 0.22, lambda a: 1.0 + 0.08*math.sin(a*5.0)),
            (Z_HIP,         0.30 * w_mult, 0.11, 0, 0.18, lambda a: 1.0 + 0.06*math.sin(a*5.0)),
            (Z_CHEST,       0.27 * w_mult, 0.10, 0, 0.13),
            (Z_SHLDR + 0.03,0.23 * w_mult, 0.13, 0, 0.04),
        ], segs=20)
        cloak.rotation_euler.z = math.radians(twist)
        bpy.ops.object.select_all(action="DESELECT"); cloak.select_set(True); bpy.context.view_layer.objects.active = cloak
        bpy.ops.object.transform_apply(rotation=True)
        add_part(parts, "Chest", cloak, mats["cloak"])

    if cfg.get("has_saber"):
        # Grand Emir curved ceremonial saber in scabbard at left hip + royal waist sash
        sash = make_loft("EmirSash", [
            (Z_WAIST - 0.06, 0.198 * w_mult, 0.145 * w_mult, 0, 0.0),
            (Z_WAIST + 0.05, 0.196 * w_mult, 0.142 * w_mult, 0, 0.0),
        ], segs=20)
        add_part(parts, "Hips", sash, mats["cloak"])
        sb_pts = [
            rot_z((+0.21 * w_mult, -0.02, Z_WAIST - 0.02), twist * 0.7),
            rot_z((+0.24 * w_mult, +0.16, Z_HIP - 0.20), twist * 0.7),
            rot_z((+0.26 * w_mult, +0.36, Z_KNEE - 0.02), twist * 0.7),
        ]
        add_part(parts, "Hips", make_tube("SaberScabbard", sb_pts, [0.020, 0.018, 0.014], segs=8), mats["brass"])
        add_part(parts, "Hips", make_cyl("SaberHilt", 0.016, 0.016, 0.13, sb_pts[0] + Vector((0, -0.05, 0.05)), rot_deg=(45, 0, twist), segs=8), mats["brass"])

    if cfg.get("backpack") == "rucksack":
        bp = rot_z((0.0, +0.205 * w_mult, Z_WAIST + 0.24), twist)
        add_part(parts, "Chest", make_box("Rucksack", (0.28 * w_mult, 0.14, 0.34), bp, rot_deg=(0, 0, twist), bevel=0.022), mats["vest_alt"])
        add_part(parts, "Chest", make_cyl("Bedroll", 0.055, 0.055, 0.30 * w_mult, bp + Vector((0, 0, 0.19)), rot_deg=(0, 90, twist), segs=12), mats["scarf"])
    elif cfg.get("backpack") == "rpg_pack":
        # Spare RPG-7 rockets strapped diagonally across back!
        for k, ox in enumerate((-0.07, 0.05)):
            rp = rot_z((ox * w_mult, +0.195 * w_mult, Z_WAIST + 0.28), twist)
            add_part(parts, "Chest", make_cyl(f"SpareRpg_{k}", 0.022, 0.022, 0.52, rp, rot_deg=(8, -18, twist), segs=10), mats["rpg_green"])
            add_part(parts, "Chest", make_cyl(f"SpareHead_{k}", 0.048, 0.014, 0.16, rp + Vector((0.08, 0, 0.26)), rot_deg=(8, -18, twist), segs=12), mats["rpg_green"])

    # Neck + Draped Shemagh Scarf (adds tons of layered realism!)
    neck = make_cyl("Neck", 0.068 * w_mult, 0.062 * w_mult, 0.14, (0, 0.0, Z_NECK + 0.04), segs=14)
    add_part(parts, "Head", neck, mats["skin_warm"])
    if cfg.get("has_scarf", True):
        s_pts = [(math.cos(k/22*math.tau)*0.118*w_mult, math.sin(k/22*math.tau)*0.115*w_mult, Z_NECK + 0.01 + math.sin(k/22*math.tau*2)*0.015) for k in range(23)]
        add_part(parts, "Chest", make_tube("ShemaghNeck", s_pts, [(0.042, 0.036)]*23, segs=10), mats["scarf"])
        tail_p = [
            rot_z((+0.06, -0.135*w_mult, Z_NECK - 0.01), twist),
            rot_z((+0.08, -0.162*w_mult, Z_CHEST - 0.08), twist),
            rot_z((+0.05, -0.165*w_mult, Z_WAIST + 0.16), twist),
        ]
        add_part(parts, "Chest", make_tube("ShemaghTail", tail_p, [(0.046, 0.016), (0.052, 0.015), (0.038, 0.012)], segs=8), mats["scarf"])

    # ── 4. REALISTIC SHOULDERED / TACTICAL WEAPON + ARMS SOLVED TO GRIPS! ──
    sh_r = rot_z((-0.245 * w_mult, 0.00, Z_SHLDR), twist)
    sh_l = rot_z((+0.245 * w_mult, 0.00, Z_SHLDR), twist)

    stance = cfg["stance"]
    wtype = cfg["weapon"]
    if stance == "rifle_shoulder":
        # Buttstock tucked firmly into right shoulder pocket; barrel angled 3/4 forward-left so full M16/AK profile reads cleanly!
        w_fwd = Vector((+0.64, -0.75, -0.10)).normalized()
        w_origin = sh_r + Vector((0.11, -0.19, -0.09))
        grip_r, grip_l = build_weapon_parts(parts, "Chest", wtype, w_origin, w_fwd, mats)
        el_r = sh_r + Vector((-0.08, -0.06, -0.23))
        el_l = sh_l + Vector((+0.07, -0.14, -0.22))
    elif stance == "sniper_aim":
        w_fwd = Vector((+0.58, -0.81, -0.05)).normalized()
        w_origin = sh_r + Vector((0.10, -0.20, -0.07))
        grip_r, grip_l = build_weapon_parts(parts, "Chest", wtype, w_origin, w_fwd, mats)
        el_r = sh_r + Vector((-0.09, -0.05, -0.21))
        el_l = sh_l + Vector((+0.06, -0.15, -0.22))
    elif stance == "lmg_hip":
        w_fwd = Vector((+0.56, -0.82, +0.04)).normalized()
        w_origin = rot_z((-0.14 * w_mult, -0.24, Z_WAIST + 0.14), twist * 0.8)
        grip_r, grip_l = build_weapon_parts(parts, "Chest", wtype, w_origin, w_fwd, mats)
        el_r = sh_r + Vector((-0.10, +0.01, -0.25))
        el_l = sh_l + Vector((+0.08, -0.12, -0.26))
    elif stance == "rpg_shoulder":
        w_fwd = Vector((+0.44, -0.89, +0.10)).normalized()
        w_origin = sh_r + Vector((0.02, -0.08, +0.09))
        grip_r, grip_l = build_weapon_parts(parts, "Chest", wtype, w_origin, w_fwd, mats)
        el_r = sh_r + Vector((-0.12, -0.12, -0.15))
        el_l = sh_l + Vector((+0.02, -0.22, -0.14))
    else:
        # carbine_compact / low-ready tactical breaching stance
        w_fwd = Vector((+0.68, -0.68, -0.26)).normalized()
        w_origin = sh_r + Vector((0.11, -0.19, -0.11))
        grip_r, grip_l = build_weapon_parts(parts, "Chest", wtype, w_origin, w_fwd, mats)
        el_r = sh_r + Vector((-0.08, -0.05, -0.23))
        el_l = sh_l + Vector((+0.07, -0.12, -0.24))

    rolled_sleeves = cfg.get("rolled_sleeves", False)
    arm_r_rad = 0.064 * w_mult
    fore_r_rad = 0.050 * w_mult
    arm_specs = [
        ("R", sh_r, el_r, grip_r),
        ("L", sh_l, el_l, grip_l),
    ]
    for sname, sh_p, el_p, wr_p in arm_specs:
        # Shoulder cap
        add_part(parts, f"Arm_{sname}", make_sphere(f"ShCap_{sname}", arm_r_rad * 1.12, sh_p), mats["shirt"])
        # Upper arm
        ua = make_tube(f"UpArm_{sname}", [sh_p, (sh_p + el_p) * 0.5, el_p], [arm_r_rad * 1.05, arm_r_rad * 0.96, arm_r_rad * 0.88], segs=12)
        add_part(parts, f"Arm_{sname}", ua, mats["shirt"])
        # Rolled sleeve cuff if rolled_sleeves
        if rolled_sleeves:
            cuff_p = el_p.lerp(wr_p, 0.12)
            add_part(parts, f"Forearm_{sname}", make_sphere(f"Cuff_{sname}", arm_r_rad * 0.96, cuff_p, scale=(1.0, 1.0, 0.72)), mats["shirt_dk"])
        # Forearm
        fa = make_tube(f"ForeArm_{sname}", [el_p, (el_p + wr_p) * 0.5, wr_p], [fore_r_rad * 1.05, fore_r_rad * 0.92, fore_r_rad * 0.78], segs=12)
        add_part(parts, f"Forearm_{sname}", fa, mats["skin"] if rolled_sleeves else mats["shirt"])
        # Tactical gloved or bare hand gripping the weapon!
        hmat = mats["leather"] if cfg.get("gloves", True) else mats["skin"]
        add_part(parts, f"Forearm_{sname}", make_sphere(f"Hand_{sname}", 0.044 * w_mult, wr_p, scale=(0.95, 1.15, 0.90)), hmat)

    # ── 5. EXPRESSIVE HEAD, FACIAL HAIR, EYEWEAR & INDIVIDUAL HEADGEAR ──
    hz = Z_HEAD
    head_mesh = make_loft("HeadMesh", [
        (hz - 0.130, 0.072, 0.078, 0, -0.012),
        (hz - 0.085, 0.116, 0.124, 0, -0.012),
        (hz - 0.015, 0.132, 0.138, 0, -0.008),
        (hz + 0.060, 0.136, 0.142, 0, -0.004),
        (hz + 0.125, 0.122, 0.128, 0,  0.000),
        (hz + 0.165, 0.080, 0.084, 0,  0.004),
    ], segs=20)
    add_part(parts, "Head", head_mesh, mats["skin"])

    for side in (-1, 1):
        add_part(parts, "Head", make_sphere(f"Ear_{side}", 0.032, (side * 0.134, 0.005, hz - 0.005), scale=(0.55, 0.85, 1.12)), mats["skin_warm"])

    nose = make_tube("Nose", [(0, -0.132, hz + 0.025), (0, -0.158, hz - 0.008), (0, -0.146, hz - 0.024)], [0.017, 0.026, 0.018], segs=10)
    add_part(parts, "Head", nose, mats["skin_warm"])

    # Intense eyes + angled brows
    for side in (-1, 1):
        ex = side * 0.048
        add_part(parts, "Head", make_sphere(f"EyeW_{side}", 0.024, (ex, -0.126, hz + 0.024), scale=(1.10, 0.65, 0.92)), mats["eye_white"])
        add_part(parts, "Head", make_sphere(f"EyeP_{side}", 0.014, (ex, -0.140, hz + 0.023), scale=(1.0, 0.60, 1.0)), mats["pupil"])
        brow = make_tube(f"Brow_{side}", [(side*0.010, -0.138, hz + 0.042), (side*0.048, -0.142, hz + 0.056), (side*0.090, -0.126, hz + 0.064)], [0.013, 0.016, 0.011], segs=8)
        add_part(parts, "Head", brow, mats["hair"])

    # Eyewear (sunglasses or goggles over eyes)
    eyewear = cfg.get("eyewear", "none")
    if eyewear == "sunglasses":
        for side in (-1, 1):
            add_part(parts, "Head", make_box(f"Lens_{side}", (0.058, 0.018, 0.038), (side * 0.048, -0.146, hz + 0.020), bevel=0.006), mats["goggles"])
        add_part(parts, "Head", make_box("Bridge", (0.036, 0.014, 0.010), (0, -0.146, hz + 0.028), bevel=0.002), mats["brass"])
    elif eyewear == "goggles_eyes":
        for side in (-1, 1):
            add_part(parts, "Head", make_box(f"Gog_{side}", (0.064, 0.032, 0.046), (side * 0.048, -0.144, hz + 0.022), bevel=0.008), mats["goggles"])
        pts = [(math.cos(k/22*math.tau)*0.142, math.sin(k/22*math.tau)*0.146, hz + 0.024) for k in range(23)]
        add_part(parts, "Head", make_tube("GogStrap", pts, [0.014]*23, segs=8), mats["leather"])

    # Facial hair (skipped if wearing face-covering mask)
    beard_style = cfg.get("beard", "full")
    if cfg["headgear"] not in ("keffiyeh_mask", "ghillie_hood"):
        if beard_style == "full":
            bd = make_loft("FullBeard", [
                (hz - 0.175, 0.062, 0.058, 0, -0.058, lambda a: 1.0 + 0.08*math.sin(a*9.0)),
                (hz - 0.125, 0.108, 0.095, 0, -0.062, lambda a: 1.0 + 0.07*math.sin(a*11.0)),
                (hz - 0.055, 0.134, 0.118, 0, -0.048, lambda a: 1.0 + 0.05*math.sin(a*10.0)),
            ], segs=18)
            add_part(parts, "Head", bd, mats["hair"])
            for side in (-1, 1):
                st = make_tube(f"Stache_{side}", [(0, -0.144, hz - 0.030), (side*0.042, -0.140, hz - 0.034), (side*0.088, -0.116, hz - 0.052)], [0.018, 0.022, 0.016], segs=8)
                add_part(parts, "Head", st, mats["hair"])
        elif beard_style == "goatee":
            gt = make_loft("Goatee", [
                (hz - 0.155, 0.042, 0.044, 0, -0.082),
                (hz - 0.105, 0.056, 0.052, 0, -0.092),
                (hz - 0.055, 0.048, 0.042, 0, -0.098),
            ], segs=14)
            add_part(parts, "Head", gt, mats["hair"])
            for side in (-1, 1):
                st = make_tube(f"Stache_{side}", [(0, -0.144, hz - 0.030), (side*0.040, -0.140, hz - 0.034), (side*0.072, -0.122, hz - 0.048)], [0.016, 0.019, 0.013], segs=8)
                add_part(parts, "Head", st, mats["hair"])
        elif beard_style == "mustache":
            for side in (-1, 1):
                st = make_tube(f"BigStache_{side}", [(0, -0.145, hz - 0.028), (side*0.048, -0.142, hz - 0.032), (side*0.098, -0.115, hz - 0.048)], [0.020, 0.025, 0.016], segs=8)
                add_part(parts, "Head", st, mats["hair"])
        # else "clean" -> sharp jawline already sculpted!

    build_headgear(parts, cfg, hz, mats)

    # ── 6. ARMATURE + SKINNING + 5 LIVELY WARRIOR ANIMATIONS ──
    bpy.ops.object.armature_add(enter_editmode=True, location=(0, 0, 0))
    arm = bpy.context.active_object
    arm.name = "WarriorRig"
    eb = arm.data.edit_bones
    eb.remove(eb[0])

    def add_bone(name, head, tail, parent=None):
        b = eb.new(name)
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
    body.name = "WarriorMesh"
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

    # Organic warrior idle: subtle breathing chest rise, weight shift, vigilant head scan!
    make_action("idle", {
        1:  {"Hips": {"loc": (0, 0, -0.014)}, "Chest": {"rot": (3, 0, 3)},  "Head": {"rot": (-2, 0, -10)}},
        20: {"Hips": {"loc": (0, 0,  0.012)}, "Chest": {"rot": (-2, 0, -2)}, "Head": {"rot": (1, 0,  9)}},
        40: {"Hips": {"loc": (0, 0, -0.008)}, "Chest": {"rot": (2, 0, 1)},  "Head": {"rot": (-1, 0, -3)}},
        56: {"Hips": {"loc": (0, 0, -0.014)}, "Chest": {"rot": (3, 0, 3)},  "Head": {"rot": (-2, 0, -10)}},
    })
    # Energetic warrior taunt: chest-up battle cry, weapon shake & torso twist!
    make_action("taunt", {
        1:  {"Hips": {"loc": (0, 0, 0)},      "Chest": {"rot": (0, 0, 0)},    "Head": {"rot": (0, 0, 0)}},
        10: {"Hips": {"loc": (0, 0, 0.032)},  "Chest": {"rot": (-14, 0, 10)}, "Head": {"rot": (-14, 0, -8)}},
        18: {"Hips": {"loc": (0, 0, 0.018)},  "Chest": {"rot": (-8, 0, -8)},  "Head": {"rot": (-8, 0, 8)}},
        28: {"Hips": {"loc": (0, 0, 0)},      "Chest": {"rot": (0, 0, 0)},    "Head": {"rot": (0, 0, 0)}},
    })
    # Balance-recovery panic when the ribat shakes!
    make_action("panic", {
        1:  {"Hips": {"loc": (0, 0, -0.03)}, "Chest": {"rot": (-10, 8, -8)},  "Head": {"rot": (-10, 0, -16)}, "Arm_L": {"rot": (-24, 0, -18)}},
        9:  {"Hips": {"loc": (0, 0, -0.05)}, "Chest": {"rot": (-12, -8, 8)},  "Head": {"rot": (-12, 0,  16)}, "Arm_L": {"rot": (-34, 0, -24)}},
        18: {"Hips": {"loc": (0, 0, -0.03)}, "Chest": {"rot": (-10, 8, -8)},  "Head": {"rot": (-10, 0, -16)}, "Arm_L": {"rot": (-24, 0, -18)}},
    })
    # Dynamic mid-air tumble
    make_action("fall", {
        1:  {"Chest": {"rot": (-20, 0, 0)}, "Arm_L": {"rot": (-58, 0, -28)}, "Arm_R": {"rot": (-42, 0, 22)}, "Thigh_L": {"rot": (-26, 0, 0)}, "Thigh_R": {"rot": (22, 0, 0)}},
        12: {"Chest": {"rot": (-26, 0, 0)}, "Arm_L": {"rot": (-40, 0, -36)}, "Arm_R": {"rot": (-62, 0, 32)}, "Thigh_L": {"rot": (22, 0, 0)},  "Thigh_R": {"rot": (-26, 0, 0)}},
        24: {"Chest": {"rot": (-20, 0, 0)}, "Arm_L": {"rot": (-58, 0, -28)}, "Arm_R": {"rot": (-42, 0, 22)}, "Thigh_L": {"rot": (-26, 0, 0)}, "Thigh_R": {"rot": (22, 0, 0)}},
    })
    # Collapse
    make_action("death", {
        1:  {"Hips": {"loc": (0, 0, 0),     "rot": (0, 0, 0)},  "Chest": {"rot": (0, 0, 0)}},
        18: {"Hips": {"loc": (0, 0, -0.68), "rot": (84, 0, 0)}, "Chest": {"rot": (16, 0, 0)}, "Arm_L": {"rot": (-30, 0, -35)}, "Arm_R": {"rot": (-24, 0, 32)}},
    })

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
        export_apply=False,
    )
    print(f"Exported {cfg['file']:28s} verts={len(body.data.vertices):5d} stance={stance:14s} weapon={wtype:12s} hg={cfg['headgear']}")


# ═══════════════════════════════════════════════════════════════════════════════
# 16 UNIQUE REGULAR FIGHTERS (Diverse clothes, headgear, faces, builds, weapons!)
# ═══════════════════════════════════════════════════════════════════════════════
REGULAR_FIGHTERS = [
    {"file": "fighter_01.glb", "w_mult": 1.00, "h_mult": 1.00, "stance": "rifle_shoulder", "weapon": "m16",
     "upper_style": "combat_jacket", "rig": "plate_carrier", "rolled_sleeves": True, "has_scarf": True, "gloves": True,
     "headgear": "keffiyeh_mask", "beard": "full", "eyewear": "none",
     "shirt": "#A89166", "shirt_dk": "#8B754E", "pants": "#6D6249", "vest": "#4E5636", "vest_alt": "#6B6144",
     "headgear_col": "#B83B2E", "headgear_dk": "#8C2920", "scarf_col": "#C8B89A"},

    {"file": "fighter_02.glb", "w_mult": 0.94, "h_mult": 1.02, "stance": "rifle_shoulder", "weapon": "ak47",
     "upper_style": "tunic_kameez", "rig": "bandolier_x", "rolled_sleeves": False, "has_scarf": True, "gloves": False,
     "headgear": "pakol_hat", "beard": "full", "eyewear": "none",
     "shirt": "#C7BDA6", "shirt_dk": "#ACA088", "pants": "#5C5447", "vest": "#5A4634", "vest_alt": "#6E5840",
     "headgear_col": "#6E5B45", "headgear_dk": "#524231", "scarf_col": "#47544A"},

    {"file": "fighter_03.glb", "w_mult": 1.05, "h_mult": 1.00, "stance": "rifle_shoulder", "weapon": "m4",
     "upper_style": "combat_jacket", "rig": "plate_carrier", "rolled_sleeves": False, "has_scarf": False, "gloves": True,
     "headgear": "boonie_hat", "beard": "goatee", "eyewear": "sunglasses", "backpack": "rucksack",
     "shirt": "#55613B", "shirt_dk": "#424D2D", "pants": "#7A6A4E", "vest": "#9A845C", "vest_alt": "#7B6846",
     "headgear_col": "#8A7A58", "headgear_dk": "#6B5D40", "scarf_col": "#8A7A58"},

    {"file": "fighter_04.glb", "w_mult": 0.92, "h_mult": 1.05, "stance": "sniper_aim", "weapon": "sniper",
     "upper_style": "field_shirt", "rig": "vest_pockets", "rolled_sleeves": True, "has_scarf": True, "gloves": True,
     "headgear": "keffiyeh_wrap", "beard": "mustache", "eyewear": "goggles_eyes",
     "shirt": "#8C7856", "shirt_dk": "#726042", "pants": "#594E3E", "vest": "#4B4538", "vest_alt": "#685D49",
     "headgear_col": "#D4C9B2", "headgear_dk": "#9E927B", "scarf_col": "#B8A98E"},

    {"file": "fighter_05.glb", "w_mult": 1.14, "h_mult": 1.01, "stance": "lmg_hip", "weapon": "lmg",
     "upper_style": "combat_jacket", "rig": "bandolier_x", "rolled_sleeves": True, "has_scarf": True, "gloves": True,
     "headgear": "tactical_helmet", "beard": "full", "eyewear": "none",
     "shirt": "#444B52", "shirt_dk": "#32383E", "pants": "#4F4A3E", "vest": "#3E4A36", "vest_alt": "#5B613E",
     "headgear_col": "#4C543B", "headgear_dk": "#373E2A", "scarf_col": "#7D6E55"},

    {"file": "fighter_06.glb", "w_mult": 1.04, "h_mult": 0.98, "stance": "rpg_shoulder", "weapon": "rpg",
     "upper_style": "field_shirt", "rig": "plate_carrier", "rolled_sleeves": False, "has_scarf": True, "gloves": True,
     "headgear": "bandanna", "beard": "goatee", "eyewear": "none", "backpack": "rpg_pack",
     "shirt": "#76543C", "shirt_dk": "#5D412E", "pants": "#5E5B4C", "vest": "#4B5238", "vest_alt": "#6A5C44",
     "headgear_col": "#8E2F26", "headgear_dk": "#682019", "scarf_col": "#A8987A"},

    {"file": "fighter_07.glb", "w_mult": 0.98, "h_mult": 1.00, "stance": "carbine_compact", "weapon": "shotgun",
     "upper_style": "combat_jacket", "rig": "vest_pockets", "rolled_sleeves": True, "has_scarf": False, "gloves": True,
     "headgear": "patrol_cap", "beard": "mustache", "eyewear": "sunglasses",
     "shirt": "#3D4E5E", "shirt_dk": "#2D3B48", "pants": "#6E604A", "vest": "#4A443A", "vest_alt": "#665E50",
     "headgear_col": "#3B4A58", "headgear_dk": "#28343E", "scarf_col": "#7A7060"},

    {"file": "fighter_08.glb", "w_mult": 1.02, "h_mult": 1.02, "stance": "rifle_shoulder", "weapon": "ak47",
     "upper_style": "tunic_kameez", "rig": "plate_carrier", "rolled_sleeves": False, "has_scarf": True, "gloves": False,
     "headgear": "turban", "beard": "full", "eyewear": "none",
     "shirt": "#4B5648", "shirt_dk": "#3B4538", "pants": "#3E423C", "vest": "#7C6848", "vest_alt": "#615036",
     "headgear_col": "#386B35", "headgear_dk": "#274F25", "scarf_col": "#B8A682"},

    {"file": "fighter_09.glb", "w_mult": 0.95, "h_mult": 0.99, "stance": "carbine_compact", "weapon": "smg",
     "upper_style": "field_shirt", "rig": "plate_carrier", "rolled_sleeves": True, "has_scarf": True, "gloves": True,
     "headgear": "keffiyeh_mask", "beard": "clean", "eyewear": "goggles_eyes",
     "shirt": "#383B40", "shirt_dk": "#282A2E", "pants": "#585247", "vest": "#6F6248", "vest_alt": "#524834",
     "headgear_col": "#D0C8B8", "headgear_dk": "#2C2E32", "scarf_col": "#4A4D52"},

    {"file": "fighter_10.glb", "w_mult": 1.08, "h_mult": 1.00, "stance": "rifle_shoulder", "weapon": "m16",
     "upper_style": "combat_jacket", "rig": "vest_pockets", "rolled_sleeves": False, "has_scarf": True, "gloves": True,
     "headgear": "beret", "beard": "goatee", "eyewear": "none", "backpack": "rucksack",
     "shirt": "#6E5E44", "shirt_dk": "#564833", "pants": "#4E4D3C", "vest": "#424A34", "vest_alt": "#5C543E",
     "headgear_col": "#6E2E68", "headgear_dk": "#50204C", "scarf_col": "#B6A484"},

    {"file": "fighter_11.glb", "w_mult": 0.96, "h_mult": 1.04, "stance": "sniper_aim", "weapon": "sniper",
     "upper_style": "tunic_kameez", "rig": "bandolier_x", "rolled_sleeves": False, "has_scarf": True, "gloves": True,
     "headgear": "boonie_hat", "beard": "full", "eyewear": "none",
     "shirt": "#B49B72", "shirt_dk": "#967F5A", "pants": "#6B5A42", "vest": "#544736", "vest_alt": "#74624B",
     "headgear_col": "#7C6E4E", "headgear_dk": "#5E5238", "scarf_col": "#8A6D4A"},

    {"file": "fighter_12.glb", "w_mult": 1.12, "h_mult": 0.98, "stance": "lmg_hip", "weapon": "lmg",
     "upper_style": "field_shirt", "rig": "plate_carrier", "rolled_sleeves": True, "has_scarf": False, "gloves": True,
     "headgear": "bare_hair", "beard": "mustache", "eyewear": "sunglasses",
     "shirt": "#685842", "shirt_dk": "#504331", "pants": "#474B44", "vest": "#5E533E", "vest_alt": "#4A5236",
     "headgear_col": "#2A2420", "headgear_dk": "#1D1815", "scarf_col": "#7A6A52"},

    {"file": "fighter_13.glb", "w_mult": 1.00, "h_mult": 1.01, "stance": "rpg_shoulder", "weapon": "rpg",
     "upper_style": "combat_jacket", "rig": "vest_pockets", "rolled_sleeves": False, "has_scarf": True, "gloves": True,
     "headgear": "tactical_helmet", "beard": "full", "eyewear": "none", "backpack": "rpg_pack",
     "shirt": "#8E7A56", "shirt_dk": "#726042", "pants": "#5A5040", "vest": "#524C3C", "vest_alt": "#6C644E",
     "headgear_col": "#7B6C50", "headgear_dk": "#5C503A", "scarf_col": "#9C4A2E"},

    {"file": "fighter_14.glb", "w_mult": 0.95, "h_mult": 1.00, "stance": "rifle_shoulder", "weapon": "ak47",
     "upper_style": "tunic_kameez", "rig": "vest_pockets", "rolled_sleeves": False, "has_scarf": True, "gloves": False,
     "headgear": "keffiyeh_wrap", "beard": "full", "eyewear": "none",
     "shirt": "#52483E", "shirt_dk": "#3E362E", "pants": "#403A34", "vest": "#867050", "vest_alt": "#6A563C",
     "headgear_col": "#C86A28", "headgear_dk": "#964C1A", "scarf_col": "#D2C4A8"},

    {"file": "fighter_15.glb", "w_mult": 1.03, "h_mult": 1.00, "stance": "carbine_compact", "weapon": "shotgun",
     "upper_style": "combat_jacket", "rig": "bandolier_x", "rolled_sleeves": True, "has_scarf": True, "gloves": True,
     "headgear": "pakol_hat", "beard": "clean", "eyewear": "none",
     "shirt": "#565E46", "shirt_dk": "#424936", "pants": "#625444", "vest": "#4D3B2C", "vest_alt": "#6B523C",
     "headgear_col": "#4E4A42", "headgear_dk": "#38342E", "scarf_col": "#8A7A5E"},

    {"file": "fighter_16.glb", "w_mult": 1.06, "h_mult": 1.03, "stance": "rifle_shoulder", "weapon": "m4",
     "upper_style": "field_shirt", "rig": "plate_carrier", "rolled_sleeves": True, "has_scarf": True, "gloves": True,
     "headgear": "turban", "beard": "goatee", "eyewear": "sunglasses", "backpack": "rucksack",
     "shirt": "#7B4A32", "shirt_dk": "#603824", "pants": "#5A5444", "vest": "#444A38", "vest_alt": "#665E4A",
     "headgear_col": "#2E4C6E", "headgear_dk": "#1E344E", "scarf_col": "#C4B496"},
]

# ═══════════════════════════════════════════════════════════════════════════════
# 6 UNIQUE BOSS MODELS (Distinct silhouettes, cloaks, armor, gear & weapons!)
# ═══════════════════════════════════════════════════════════════════════════════
BOSS_FIGHTERS = [
    # Boss 1: Desert Warlord — Crimson & gold cloak, heavy plate carrier, black-and-gold keffiyeh, gold-accented AK!
    {"file": "boss_01_warlord.glb", "is_boss": True, "w_mult": 1.15, "h_mult": 1.06,
     "stance": "rifle_shoulder", "weapon": "ak_gold",
     "upper_style": "combat_jacket", "rig": "plate_carrier", "has_cloak": True, "has_scarf": True, "gloves": True,
     "headgear": "keffiyeh_wrap", "beard": "full", "eyewear": "none",
     "shirt": "#2C2E32", "shirt_dk": "#1E2024", "pants": "#38342E", "vest": "#4A3A2C", "vest_alt": "#6B543C",
     "headgear_col": "#1E2024", "headgear_dk": "#141518", "scarf_col": "#C89B3C", "cloak_col": "#8A1D1B", "weapon_accent": "#D4A438"},

    # Boss 2: Armored Juggernaut — Ballistic pauldrons, armored chest plate, visor helmet, heavy belt-fed LMG!
    {"file": "boss_02_juggernaut.glb", "is_boss": True, "w_mult": 1.28, "h_mult": 1.05,
     "stance": "lmg_hip", "weapon": "lmg",
     "upper_style": "combat_jacket", "rig": "armored_cuirass", "has_scarf": False, "gloves": True,
     "headgear": "boss_helmet", "beard": "clean", "eyewear": "none", "backpack": "rucksack",
     "shirt": "#3C4042", "shirt_dk": "#2B2E30", "pants": "#42443E", "vest": "#343A34", "vest_alt": "#565B52",
     "headgear_col": "#3A4038", "headgear_dk": "#242824", "scarf_col": "#4A4E48"},

    # Boss 3: Grand Emir — Regal layered desert robes, embroidered sash, curved ceremonial saber, jeweled tall turban!
    {"file": "boss_03_emir.glb", "is_boss": True, "w_mult": 1.10, "h_mult": 1.08,
     "stance": "carbine_compact", "weapon": "smg",
     "upper_style": "tunic_kameez", "rig": "vest_pockets", "has_cloak": True, "has_saber": True, "has_scarf": True, "gloves": True,
     "headgear": "turban_emir", "beard": "full", "eyewear": "none",
     "shirt": "#E0D4BC", "shirt_dk": "#C2B49A", "pants": "#5C5040", "vest": "#4B3A2A", "vest_alt": "#6A5038",
     "headgear_col": "#2B4A38", "headgear_dk": "#1D3426", "scarf_col": "#C89B3C", "cloak_col": "#3B244C"},

    # Boss 4: Ghost Marksman — Hooded desert sniper cloak, face-wrapped mask + goggles, long suppressed anti-materiel rifle!
    {"file": "boss_04_sniper_captain.glb", "is_boss": True, "w_mult": 1.04, "h_mult": 1.08,
     "stance": "sniper_aim", "weapon": "sniper_heavy",
     "upper_style": "field_shirt", "rig": "plate_carrier", "has_cloak": True, "has_scarf": True, "gloves": True,
     "headgear": "ghillie_hood", "beard": "clean", "eyewear": "goggles_eyes",
     "shirt": "#7A6E54", "shirt_dk": "#5E543E", "pants": "#585040", "vest": "#4D4838", "vest_alt": "#6A6048",
     "headgear_col": "#9C8A66", "headgear_dk": "#4A4336", "scarf_col": "#8A7A58", "cloak_col": "#8C7A58"},

    # Boss 5: Siege Sapper — Double cross-chest grenade bandoliers, blast goggles, shoulder RPG-7 + spare rockets on back!
    {"file": "boss_05_demolitionist.glb", "is_boss": True, "w_mult": 1.20, "h_mult": 1.04,
     "stance": "rpg_shoulder", "weapon": "rpg",
     "upper_style": "combat_jacket", "rig": "demo_bandoliers", "rolled_sleeves": True, "has_scarf": True, "gloves": True,
     "headgear": "tactical_helmet", "beard": "full", "eyewear": "goggles_eyes", "backpack": "rpg_pack",
     "shirt": "#6E4A34", "shirt_dk": "#523624", "pants": "#4A463E", "vest": "#444A34", "vest_alt": "#605842",
     "headgear_col": "#484238", "headgear_dk": "#302C24", "scarf_col": "#A44628"},

    # Boss 6: Veteran General — Tailored officer's trench coat, crimson beret, aviator sunglasses, gray-streaked beard!
    {"file": "boss_06_general.glb", "is_boss": True, "w_mult": 1.12, "h_mult": 1.06,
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
