"""
Build Cannon (cannon_base.glb, cannon_barrel.glb) and all 10 Weapon Shells (shell_*.glb)
matching Ribat Raze concept art #3 and #4.
Also renders cannon_preview.png, shells_preview.png, and transparent weapon UI thumbnails.
"""
import sys
import os
import math
import bpy
import bmesh
from mathutils import Vector, Matrix

sys.path.insert(0, "/workspace/ribat-raze/asset_pipeline")
from blender_utils import (
    reset_scene, set_smooth, add_bevel, apply_modifiers, box_uv_project,
    make_pbr_mat, make_textured_mat, assign_mat, join_objects, export_glb,
    setup_studio_render, add_camera, add_sand_ground, MODEL_DIR, PREVIEW_DIR, UI_DIR
)

def make_cannon_materials():
    return {
        "steel": make_pbr_mat("CannonSteel", (0.24, 0.28, 0.34, 1.0), metallic=0.82, roughness=0.34),
        "steel_dark": make_pbr_mat("CannonSteelDark", (0.11, 0.13, 0.17, 1.0), metallic=0.85, roughness=0.42),
        "gold": make_pbr_mat("CannonGold", (0.92, 0.68, 0.18, 1.0), metallic=0.92, roughness=0.22),
        "gold_dark": make_pbr_mat("CannonGoldDark", (0.68, 0.46, 0.10, 1.0), metallic=0.88, roughness=0.32),
        "bore": make_pbr_mat("CannonBore", (0.02, 0.02, 0.03, 1.0), metallic=0.2, roughness=0.85),
    }

def build_cannon_base(mats):
    parts = []
    # 1. Heavy octagonal lower pedestal plate (origin z=0 at bottom)
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.72, depth=0.14, location=(0, 0, 0.07))
    o = bpy.context.active_object
    o.rotation_euler.z = math.radians(22.5)
    add_bevel(o, 0.018, 2)
    assign_mat(o, mats["steel_dark"])
    parts.append(o)

    # 2. Stepped upper octagonal turret plinth
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.60, depth=0.22, location=(0, 0, 0.24))
    o = bpy.context.active_object
    o.rotation_euler.z = math.radians(22.5)
    add_bevel(o, 0.02, 2)
    assign_mat(o, mats["steel"])
    parts.append(o)

    # 3. Gold ring trim around turret collar
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.46, depth=0.07, location=(0, 0, 0.38))
    o = bpy.context.active_object
    add_bevel(o, 0.01, 2)
    assign_mat(o, mats["gold"])
    parts.append(o)

    # 4. Upper swivel deck
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.43, depth=0.12, location=(0, 0, 0.46))
    o = bpy.context.active_object
    add_bevel(o, 0.015, 2)
    assign_mat(o, mats["steel"])
    parts.append(o)

    # 5. Four heavy gold corner clamp feet around base
    for ang_deg in [45, 135, 225, 315]:
        ang = math.radians(ang_deg)
        r = 0.65
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(math.cos(ang) * r, math.sin(ang) * r, 0.11))
        clamp = bpy.context.active_object
        clamp.scale = (0.20, 0.24, 0.18)
        clamp.rotation_euler.z = ang
        add_bevel(clamp, 0.025, 2)
        assign_mat(clamp, mats["gold"])
        parts.append(clamp)

        # Steel bolt on top of each clamp
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.032, depth=0.04,
                                            location=(math.cos(ang) * (r + 0.02), math.sin(ang) * (r + 0.02), 0.21))
        bolt = bpy.context.active_object
        assign_mat(bolt, mats["steel_dark"])
        parts.append(bolt)

    # 6. Front (+X) gold diamond emblem on housing
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.56, 0, 0.23))
    housing = bpy.context.active_object
    housing.scale = (0.14, 0.28, 0.22)
    add_bevel(housing, 0.018, 2)
    assign_mat(housing, mats["steel_dark"])
    parts.append(housing)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.64, 0, 0.23))
    diamond = bpy.context.active_object
    diamond.scale = (0.05, 0.14, 0.14)
    diamond.rotation_euler.x = math.radians(45)
    add_bevel(diamond, 0.012, 2)
    assign_mat(diamond, mats["gold"])
    parts.append(diamond)

    # 7. Twin heavy trunnion yoke arms (left -Y and right +Y in Blender -> +Z/-Z in Godot)
    TRUNNION_Z = 0.85
    for side in (-1, 1):
        # Main angled yoke cheek
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.02, side * 0.38, 0.65))
        arm = bpy.context.active_object
        arm.scale = (0.30, 0.11, 0.44)
        add_bevel(arm, 0.02, 2)
        assign_mat(arm, mats["steel"])
        parts.append(arm)

        # Gold reinforcement plate on arm
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.02, side * 0.44, 0.60))
        plate = bpy.context.active_object
        plate.scale = (0.18, 0.03, 0.26)
        add_bevel(plate, 0.008, 2)
        assign_mat(plate, mats["gold_dark"])
        parts.append(plate)

        # Trunnion circular gold bearing hub at z = 0.85
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.14, depth=0.16,
                                            location=(0.0, side * 0.41, TRUNNION_Z),
                                            rotation=(math.radians(90), 0, 0))
        hub = bpy.context.active_object
        add_bevel(hub, 0.015, 2)
        assign_mat(hub, mats["gold"])
        parts.append(hub)

        # Inner dark steel trunnion bolt cap
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.075, depth=0.19,
                                            location=(0.0, side * 0.41, TRUNNION_Z),
                                            rotation=(math.radians(90), 0, 0))
        cap = bpy.context.active_object
        add_bevel(cap, 0.008, 2)
        assign_mat(cap, mats["steel_dark"])
        parts.append(cap)

    # 8. Side elevation crank on -Y side (camera-facing side in Godot +Z)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.025, depth=0.18,
                                        location=(-0.22, -0.46, 0.68),
                                        rotation=(math.radians(90), 0, 0))
    shaft = bpy.context.active_object
    assign_mat(shaft, mats["gold_dark"])
    parts.append(shaft)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.31, -0.54, 0.61))
    crank_arm = bpy.context.active_object
    crank_arm.scale = (0.20, 0.03, 0.05)
    crank_arm.rotation_euler.y = math.radians(-38)
    add_bevel(crank_arm, 0.006, 2)
    assign_mat(crank_arm, mats["gold"])
    parts.append(crank_arm)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=0.045, location=(-0.38, -0.59, 0.55))
    knob = bpy.context.active_object
    assign_mat(knob, mats["gold"])
    parts.append(knob)

    for p in parts:
        set_smooth(p, 35)
    base = join_objects(parts, "cannon_base")
    base.location = (0, 0, 0)
    return base

def build_cannon_barrel(mats):
    """Built with origin at trunnion pivot (0, 0, 0), barrel pointing along +X."""
    parts = []
    # Main stepped heavy steel barrel along +X (from x=-0.52 to x=+1.08)
    # Rear breech chamber
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.31, depth=0.58,
                                        location=(-0.20, 0, 0), rotation=(0, math.radians(90), 0))
    o = bpy.context.active_object
    add_bevel(o, 0.015, 2)
    assign_mat(o, mats["steel"])
    parts.append(o)

    # Rear dome cap (dark steel)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=14, radius=0.29, location=(-0.49, 0, 0))
    o = bpy.context.active_object
    o.scale = (0.55, 1.0, 1.0)
    assign_mat(o, mats["steel_dark"])
    parts.append(o)

    # Rear gold trim ring
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.33, depth=0.075,
                                        location=(-0.46, 0, 0), rotation=(0, math.radians(90), 0))
    o = bpy.context.active_object
    add_bevel(o, 0.012, 2)
    assign_mat(o, mats["gold"])
    parts.append(o)

    # Top gold pressure dome on rear breech (visible in concept art #3!)
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.13, depth=0.10, location=(-0.26, 0, 0.30))
    o = bpy.context.active_object
    assign_mat(o, mats["gold_dark"])
    parts.append(o)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=0.125, location=(-0.26, 0, 0.35))
    o = bpy.context.active_object
    o.scale = (1.0, 1.0, 0.65)
    assign_mat(o, mats["gold"])
    parts.append(o)

    # Rear side cooling vent slots (3 dark bars on each side)
    for side in (-1, 1):
        for i, vx in enumerate([-0.38, -0.30, -0.22]):
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(vx, side * 0.305, 0.0))
            v = bpy.context.active_object
            v.scale = (0.03, 0.025, 0.16)
            assign_mat(v, mats["steel_dark"])
            parts.append(v)

    # Mid heavy gold band around trunnion
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.345, depth=0.11,
                                        location=(0.06, 0, 0), rotation=(0, math.radians(90), 0))
    o = bpy.context.active_object
    add_bevel(o, 0.016, 2)
    assign_mat(o, mats["gold"])
    parts.append(o)

    # Front tapered steel barrel tube
    bpy.ops.mesh.primitive_cone_add(vertices=32, radius1=0.30, radius2=0.255, depth=0.92,
                                    location=(0.56, 0, 0), rotation=(0, math.radians(90), 0))
    o = bpy.context.active_object
    add_bevel(o, 0.012, 2)
    assign_mat(o, mats["steel"])
    parts.append(o)

    # Forward steel rib collar
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.295, depth=0.10,
                                        location=(0.88, 0, 0), rotation=(0, math.radians(90), 0))
    o = bpy.context.active_object
    add_bevel(o, 0.012, 2)
    assign_mat(o, mats["steel_dark"])
    parts.append(o)

    # Gleaming thick gold muzzle ring (torus + flanged collar)
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.32, depth=0.16,
                                        location=(1.04, 0, 0), rotation=(0, math.radians(90), 0))
    o = bpy.context.active_object
    add_bevel(o, 0.025, 3)
    assign_mat(o, mats["gold"])
    parts.append(o)

    # Deep dark recessed bore inside muzzle
    bpy.ops.mesh.primitive_cylinder_add(vertices=28, radius=0.195, depth=0.05,
                                        location=(1.105, 0, 0), rotation=(0, math.radians(90), 0))
    o = bpy.context.active_object
    assign_mat(o, mats["bore"])
    parts.append(o)

    # Raised 3D gold explosion-burst emblem on both sides (+Y and -Y) of barrel
    for side in (-1, 1):
        emblem_x = 0.48
        emblem_y = side * 0.285
        # Create 7-spike starburst mesh
        bm = bmesh.new()
        n_spikes = 7
        verts_f = []
        verts_b = []
        thickness = 0.024
        for i in range(n_spikes * 2):
            ang = math.radians(-100 + i * (200.0 / (n_spikes * 2 - 1)))
            r = 0.145 if i % 2 == 0 else 0.058
            x = emblem_x + math.sin(ang) * r
            z = math.cos(ang) * r * 0.95 + 0.02
            verts_f.append(bm.verts.new((x, emblem_y + side * thickness, z)))
            verts_b.append(bm.verts.new((x, emblem_y - side * 0.01, z)))
        # Bottom point
        vf_bot = bm.verts.new((emblem_x, emblem_y + side * thickness, -0.10))
        vb_bot = bm.verts.new((emblem_x, emblem_y - side * 0.01, -0.10))
        verts_f.append(vf_bot)
        verts_b.append(vb_bot)
        bm.faces.new(verts_f if side > 0 else list(reversed(verts_f)))
        bm.faces.new(list(reversed(verts_b)) if side > 0 else verts_b)
        m = len(verts_f)
        for i in range(m):
            ni = (i + 1) % m
            bm.faces.new([verts_b[i], verts_b[ni], verts_f[ni], verts_f[i]])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        mesh = bpy.data.meshes.new(f"BurstEmblem_{side}")
        bm.to_mesh(mesh)
        bm.free()
        emb = bpy.data.objects.new(f"BurstEmblem_{side}", mesh)
        bpy.context.scene.collection.objects.link(emb)
        assign_mat(emb, mats["gold"])
        parts.append(emb)

    for p in parts:
        set_smooth(p, 35)
    barrel = join_objects(parts, "cannon_barrel")
    barrel.location = (0, 0, 0)
    return barrel

def build_shell(name, style):
    """Build a distinct 3D artillery shell oriented along +X, centered at (0,0,0), length ~0.68m."""
    parts = []
    # Materials per shell style
    body_mat = make_pbr_mat(f"{name}_body", style["body"], metallic=style.get("body_metal", 0.6), roughness=style.get("body_rough", 0.35))
    nose_mat = make_pbr_mat(f"{name}_nose", style["nose"], metallic=style.get("nose_metal", 0.8), roughness=style.get("nose_rough", 0.25))
    accent_mat = make_pbr_mat(
        f"{name}_accent", style["accent"], metallic=style.get("accent_metal", 0.85),
        roughness=0.25, emission=style.get("emission"), emission_strength=style.get("emission_str", 0.0)
    )
    fin_mat = make_pbr_mat(f"{name}_fin", style.get("fin", (0.22, 0.25, 0.22, 1.0)), metallic=0.75, roughness=0.38)

    r_body = style.get("radius", 0.115)
    body_len = style.get("body_len", 0.34)
    nose_len = style.get("nose_len", 0.22)

    # 1. Main cylindrical/tapered body
    bpy.ops.mesh.primitive_cylinder_add(vertices=28, radius=r_body, depth=body_len,
                                        location=(-0.03, 0, 0), rotation=(0, math.radians(90), 0))
    body = bpy.context.active_object
    add_bevel(body, 0.008, 2)
    assign_mat(body, body_mat)
    parts.append(body)

    # 2. Nose cone (ogive or pointed or ribbed drill)
    if style.get("nose_type") == "drill":
        # Bunker buster heavy stepped drill rings
        for i in range(4):
            ri1 = r_body * (1.0 - i * 0.18)
            ri2 = r_body * (0.82 - i * 0.18)
            bpy.ops.mesh.primitive_cone_add(vertices=24, radius1=ri1, radius2=max(0.015, ri2), depth=0.065,
                                            location=(0.15 + i * 0.055, 0, 0), rotation=(0, math.radians(90), 0))
            c = bpy.context.active_object
            assign_mat(c, nose_mat if i % 2 == 0 else accent_mat)
            parts.append(c)
    elif style.get("nose_type") == "round":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=14, radius=r_body, location=(0.14, 0, 0))
        n = bpy.context.active_object
        n.scale = (nose_len / r_body, 1.0, 1.0)
        assign_mat(n, nose_mat)
        parts.append(n)
    else:
        # Smooth pointed ogive nose
        bpy.ops.mesh.primitive_cone_add(vertices=28, radius1=r_body, radius2=0.012, depth=nose_len,
                                        location=(body_len * 0.5 - 0.03 + nose_len * 0.5, 0, 0),
                                        rotation=(0, math.radians(90), 0))
        n = bpy.context.active_object
        assign_mat(n, nose_mat)
        parts.append(n)
        # Rounded tip cap
        bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=8, radius=0.016,
                                             location=(body_len * 0.5 - 0.03 + nose_len, 0, 0))
        tip = bpy.context.active_object
        assign_mat(tip, accent_mat)
        parts.append(tip)

    # 3. Decorative / glowing accent bands
    for bx in style.get("bands", [-0.14, 0.08]):
        bpy.ops.mesh.primitive_cylinder_add(vertices=28, radius=r_body * 1.09, depth=0.042,
                                            location=(bx, 0, 0), rotation=(0, math.radians(90), 0))
        band = bpy.context.active_object
        add_bevel(band, 0.006, 2)
        assign_mat(band, accent_mat)
        parts.append(band)

    # 4. Rear tapered tail cone + thruster nozzle
    bpy.ops.mesh.primitive_cone_add(vertices=24, radius1=r_body * 0.62, radius2=r_body * 0.98, depth=0.14,
                                    location=(-body_len * 0.5 - 0.09, 0, 0), rotation=(0, math.radians(90), 0))
    tail = bpy.context.active_object
    assign_mat(tail, fin_mat)
    parts.append(tail)

    # 5. Four stabilizing tail fins (if enabled)
    if style.get("fins", True):
        for i in range(4):
            ang = math.radians(45 + i * 90)
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-body_len * 0.5 - 0.11, math.cos(ang) * (r_body * 0.92), math.sin(ang) * (r_body * 0.92)))
            fin = bpy.context.active_object
            fin.scale = (0.14, 0.12, 0.022)
            fin.rotation_euler.x = ang
            add_bevel(fin, 0.004, 1)
            assign_mat(fin, fin_mat)
            parts.append(fin)

    # Optional glowing rear core ring for explosive/energy shells
    if style.get("emission") is not None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=r_body * 0.55, depth=0.03,
                                            location=(-body_len * 0.5 - 0.165, 0, 0), rotation=(0, math.radians(90), 0))
        glow = bpy.context.active_object
        assign_mat(glow, accent_mat)
        parts.append(glow)

    for p in parts:
        set_smooth(p, 35)
    shell_obj = join_objects(parts, name)
    shell_obj.location = (0, 0, 0)
    return shell_obj

SHELL_SPECS = {
    "shell_standard": {
        "body": (0.28, 0.36, 0.22, 1.0), "nose": (0.86, 0.68, 0.24, 1.0),
        "accent": (0.88, 0.70, 0.24, 1.0), "fin": (0.22, 0.28, 0.18, 1.0),
        "radius": 0.115, "bands": [-0.14, 0.10], "fins": True,
    },
    "shell_he": {
        "body": (0.48, 0.42, 0.18, 1.0), "nose": (0.62, 0.52, 0.20, 1.0),
        "accent": (1.0, 0.38, 0.06, 1.0), "fin": (0.34, 0.30, 0.16, 1.0),
        "emission": (1.0, 0.35, 0.04, 1.0), "emission_str": 3.5,
        "radius": 0.12, "bands": [-0.15, 0.06], "fins": True,
    },
    "shell_ap": {
        "body": (0.18, 0.20, 0.25, 1.0), "nose": (0.72, 0.76, 0.84, 1.0),
        "accent": (0.58, 0.20, 0.82, 1.0), "fin": (0.16, 0.18, 0.22, 1.0),
        "emission": (0.52, 0.18, 0.85, 1.0), "emission_str": 1.6,
        "radius": 0.095, "body_len": 0.38, "nose_len": 0.28, "bands": [-0.12, 0.04], "fins": True,
    },
    "shell_incendiary": {
        "body": (0.76, 0.56, 0.18, 1.0), "nose": (0.78, 0.14, 0.10, 1.0),
        "accent": (1.0, 0.48, 0.05, 1.0), "fin": (0.52, 0.16, 0.10, 1.0),
        "emission": (1.0, 0.42, 0.02, 1.0), "emission_str": 4.0,
        "radius": 0.118, "bands": [-0.10, 0.08], "fins": True,
    },
    "shell_bunker_buster": {
        "body": (0.22, 0.26, 0.20, 1.0), "nose": (0.34, 0.38, 0.34, 1.0),
        "accent": (0.16, 0.20, 0.16, 1.0), "fin": (0.18, 0.22, 0.16, 1.0),
        "nose_type": "drill", "radius": 0.142, "body_len": 0.32, "bands": [-0.14, 0.02], "fins": True,
    },
    "shell_smoke": {
        "body": (0.38, 0.46, 0.56, 1.0), "nose": (0.64, 0.70, 0.78, 1.0),
        "accent": (0.88, 0.92, 0.96, 1.0), "fin": (0.26, 0.32, 0.40, 1.0),
        "nose_type": "round", "radius": 0.12, "nose_len": 0.16, "bands": [-0.12, 0.04], "fins": False,
    },
    "shell_emp": {
        "body": (0.16, 0.38, 0.62, 1.0), "nose": (0.24, 0.54, 0.84, 1.0),
        "accent": (0.15, 0.88, 1.0, 1.0), "fin": (0.14, 0.26, 0.42, 1.0),
        "emission": (0.10, 0.82, 1.0, 1.0), "emission_str": 4.5,
        "radius": 0.115, "bands": [-0.14, -0.02, 0.10], "fins": True,
    },
    "shell_cluster": {
        "body": (0.46, 0.44, 0.24, 1.0), "nose": (0.58, 0.50, 0.22, 1.0),
        "accent": (0.88, 0.62, 0.16, 1.0), "fin": (0.32, 0.30, 0.18, 1.0),
        "radius": 0.125, "bands": [-0.16, -0.04, 0.08], "fins": True,
    },
    "shell_thermite": {
        "body": (0.32, 0.18, 0.12, 1.0), "nose": (0.56, 0.24, 0.12, 1.0),
        "accent": (1.0, 0.34, 0.04, 1.0), "fin": (0.22, 0.14, 0.10, 1.0),
        "emission": (1.0, 0.30, 0.02, 1.0), "emission_str": 5.0,
        "radius": 0.122, "bands": [-0.12, 0.02, 0.12], "fins": True,
    },
    "shell_flash": {
        "body": (0.32, 0.36, 0.42, 1.0), "nose": (0.76, 0.78, 0.82, 1.0),
        "accent": (1.0, 0.96, 0.72, 1.0), "fin": (0.24, 0.28, 0.34, 1.0),
        "emission": (1.0, 0.95, 0.68, 1.0), "emission_str": 5.5,
        "nose_type": "round", "radius": 0.118, "nose_len": 0.15, "bands": [-0.08, 0.06], "fins": False,
    },
}

def main():
    # --- 1. Build & Export Cannon ---
    reset_scene()
    mats = make_cannon_materials()
    base = build_cannon_base(mats)
    bpy.ops.object.select_all(action="DESELECT")
    base.select_set(True)
    export_glb(os.path.join(MODEL_DIR, "cannon_base.glb"))

    reset_scene()
    mats = make_cannon_materials()
    barrel = build_cannon_barrel(mats)
    bpy.ops.object.select_all(action="DESELECT")
    barrel.select_set(True)
    export_glb(os.path.join(MODEL_DIR, "cannon_barrel.glb"))

    # Render Cannon Preview (assembled at pitch +22 deg + firing a glowing shell!)
    reset_scene()
    mats = make_cannon_materials()
    base = build_cannon_base(mats)
    barrel = build_cannon_barrel(mats)
    barrel.location = (0, 0, 0.85)
    barrel.rotation_euler = (0, math.radians(-22), 0)
    shell_demo = build_shell("shell_he_demo", SHELL_SPECS["shell_he"])
    shell_demo.location = (1.65, 0, 1.52)
    shell_demo.rotation_euler = (0, math.radians(-22), 0)

    scene = bpy.context.scene
    setup_studio_render(scene, width=1024, height=640, samples=28, transparent=False)
    add_sand_ground(scene, z=0.0)
    add_camera(scene, location=(0.85, -4.4, 1.65), target=(0.55, 0, 0.95), lens=44.0)
    scene.render.filepath = os.path.join(PREVIEW_DIR, "cannon_preview.png")
    bpy.ops.render.render(write_still=True)

    # --- 2. Build & Export all 10 Shells + transparent UI thumbnails ---
    for sname, spec in SHELL_SPECS.items():
        reset_scene()
        obj = build_shell(sname, spec)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        export_glb(os.path.join(MODEL_DIR, f"{sname}.glb"))

        # Render 256x256 transparent weapon thumbnail for UI
        scene = bpy.context.scene
        setup_studio_render(scene, width=256, height=256, samples=16, transparent=True)
        obj.rotation_euler = (0, math.radians(-24), math.radians(12))
        add_camera(scene, location=(0.05, -1.15, 0.35), target=(0.02, 0, 0.0), lens=50.0)
        ui_name = sname.replace("shell_", "weapon_") + ".png"
        scene.render.filepath = os.path.join(UI_DIR, ui_name)
        bpy.ops.render.render(write_still=True)

    # --- 3. Render 10-Shell Showcase Sheet ---
    reset_scene()
    for idx, (sname, spec) in enumerate(SHELL_SPECS.items()):
        row = idx // 5
        col = idx % 5
        obj = build_shell(sname, spec)
        obj.location = ((col - 2.0) * 0.92, 0.0, (0.5 - row) * 0.68 + 0.75)
        obj.rotation_euler = (0, math.radians(-18), math.radians(15))
    scene = bpy.context.scene
    setup_studio_render(scene, width=1280, height=640, samples=24, transparent=False)
    add_sand_ground(scene, z=0.0)
    add_camera(scene, location=(0.0, -5.8, 1.15), target=(0.0, 0, 0.78), lens=42.0)
    scene.render.filepath = os.path.join(PREVIEW_DIR, "shells_preview.png")
    bpy.ops.render.render(write_still=True)
    print("DONE: Cannon + 10 Shells + Previews + UI Thumbnails")

if __name__ == "__main__":
    main()
