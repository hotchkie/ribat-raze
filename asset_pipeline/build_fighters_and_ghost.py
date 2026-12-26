"""
Build 4 stylized rigged & animated 3D Desert Fighters (fighter_green, fighter_purple,
fighter_tan, fighter_black) with embedded idle/fall/death glTF animations, plus ghost.glb,
and render fighters_v04_preview.png.
"""
import sys
import os
import math
import bpy
import bmesh
from mathutils import Vector, Euler

sys.path.insert(0, "/workspace/ribat-raze/asset_pipeline")
from blender_utils import (
    reset_scene, set_smooth, add_bevel, apply_modifiers,
    make_pbr_mat, assign_mat, join_objects, export_glb,
    setup_studio_render, add_camera, add_sand_ground, MODEL_DIR, PREVIEW_DIR
)

VARIANTS = {
    "fighter_green": {
        "turban": (0.10, 0.36, 0.10, 1.0),
        "scarf": (0.07, 0.26, 0.07, 1.0),
        "tunic": (0.055, 0.065, 0.06, 1.0),
        "vest": (0.18, 0.16, 0.09, 1.0),
    },
    "fighter_purple": {
        "turban": (0.34, 0.08, 0.48, 1.0),
        "scarf": (0.24, 0.05, 0.34, 1.0),
        "tunic": (0.055, 0.045, 0.07, 1.0),
        "vest": (0.16, 0.12, 0.11, 1.0),
    },
    "fighter_tan": {
        "turban": (0.64, 0.42, 0.16, 1.0),
        "scarf": (0.48, 0.30, 0.11, 1.0),
        "tunic": (0.07, 0.075, 0.06, 1.0),
        "vest": (0.24, 0.19, 0.10, 1.0),
    },
    "fighter_black": {
        "turban": (0.03, 0.035, 0.045, 1.0),
        "scarf": (0.025, 0.025, 0.035, 1.0),
        "tunic": (0.04, 0.045, 0.05, 1.0),
        "vest": (0.15, 0.13, 0.09, 1.0),
    },
}

def make_fighter_mats(v):
    return {
        "skin": make_pbr_mat("Skin", (0.58, 0.34, 0.20, 1.0), metallic=0.0, roughness=0.58),
        "beard": make_pbr_mat("Beard", (0.025, 0.02, 0.02, 1.0), metallic=0.0, roughness=0.92),
        "eye_white": make_pbr_mat("EyeWhite", (0.94, 0.92, 0.88, 1.0), metallic=0.0, roughness=0.25),
        "pupil": make_pbr_mat("Pupil", (0.04, 0.03, 0.02, 1.0), metallic=0.0, roughness=0.15),
        "teeth": make_pbr_mat("Teeth", (0.92, 0.88, 0.80, 1.0), metallic=0.0, roughness=0.35),
        "turban": make_pbr_mat("Turban", v["turban"], metallic=0.0, roughness=0.86),
        "turban_band": make_pbr_mat("TurbanBand", (0.08, 0.08, 0.10, 1.0), metallic=0.0, roughness=0.80),
        "scarf": make_pbr_mat("Scarf", v["scarf"], metallic=0.0, roughness=0.88),
        "skull": make_pbr_mat("SkullMedallion", (0.90, 0.84, 0.72, 1.0), metallic=0.05, roughness=0.45),
        "tunic": make_pbr_mat("Tunic", v["tunic"], metallic=0.0, roughness=0.85),
        "vest": make_pbr_mat("Vest", v["vest"], metallic=0.0, roughness=0.80),
        "leather": make_pbr_mat("Leather", (0.16, 0.09, 0.04, 1.0), metallic=0.0, roughness=0.55),
        "brass": make_pbr_mat("Brass", (0.80, 0.62, 0.22, 1.0), metallic=0.88, roughness=0.30),
        "pants": make_pbr_mat("Pants", (0.06, 0.06, 0.06, 1.0), metallic=0.0, roughness=0.88),
        "boots": make_pbr_mat("Boots", (0.05, 0.035, 0.025, 1.0), metallic=0.08, roughness=0.48),
        "gun_steel": make_pbr_mat("GunSteel", (0.14, 0.15, 0.18, 1.0), metallic=0.85, roughness=0.36),
        "gun_wood": make_pbr_mat("GunWood", (0.46, 0.22, 0.09, 1.0), metallic=0.0, roughness=0.48),
    }

def tag_bone_group(obj, bone_name):
    vg = obj.vertex_groups.new(name=bone_name)
    verts = [v.index for v in obj.data.vertices]
    vg.add(verts, 1.0, "REPLACE")

def add_part(parts, bone_name, obj, mat, smooth_angle=45.0):
    assign_mat(obj, mat)
    apply_modifiers(obj)
    set_smooth(obj, smooth_angle)
    apply_modifiers(obj)
    tag_bone_group(obj, bone_name)
    parts.append(obj)

def build_ak_rifle(parts, mats, bone_name, base_loc, base_rot):
    """Build detailed stylized AK-style rifle attached to bone_name."""
    rifle_objs = []
    # Receiver
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.0, 0.0))
    o = bpy.context.active_object
    o.scale = (0.34, 0.055, 0.085)
    add_bevel(o, 0.008, 1)
    assign_mat(o, mats["gun_steel"])
    rifle_objs.append(o)

    # Wooden stock (extending -X)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.27, 0.0, -0.025))
    o = bpy.context.active_object
    o.scale = (0.24, 0.048, 0.095)
    o.rotation_euler.y = math.radians(10)
    add_bevel(o, 0.01, 1)
    assign_mat(o, mats["gun_wood"])
    rifle_objs.append(o)

    # Pistol grip
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.09, 0.0, -0.09))
    o = bpy.context.active_object
    o.scale = (0.055, 0.042, 0.12)
    o.rotation_euler.y = math.radians(22)
    add_bevel(o, 0.008, 1)
    assign_mat(o, mats["gun_wood"])
    rifle_objs.append(o)

    # Curved banana magazine (2 angled segments)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.055, 0.0, -0.11))
    o = bpy.context.active_object
    o.scale = (0.068, 0.038, 0.14)
    o.rotation_euler.y = math.radians(-14)
    add_bevel(o, 0.006, 1)
    assign_mat(o, mats["gun_steel"])
    rifle_objs.append(o)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.095, 0.0, -0.22))
    o = bpy.context.active_object
    o.scale = (0.065, 0.036, 0.13)
    o.rotation_euler.y = math.radians(-30)
    add_bevel(o, 0.006, 1)
    assign_mat(o, mats["gun_steel"])
    rifle_objs.append(o)

    # Wooden handguard (+X)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.27, 0.0, 0.015))
    o = bpy.context.active_object
    o.scale = (0.22, 0.052, 0.072)
    add_bevel(o, 0.01, 1)
    assign_mat(o, mats["gun_wood"])
    rifle_objs.append(o)

    # Barrel + gas tube
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.016, depth=0.38,
                                        location=(0.48, 0.0, 0.015), rotation=(0, math.radians(90), 0))
    o = bpy.context.active_object
    assign_mat(o, mats["gun_steel"])
    rifle_objs.append(o)

    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.013, depth=0.22,
                                        location=(0.38, 0.0, 0.042), rotation=(0, math.radians(90), 0))
    o = bpy.context.active_object
    assign_mat(o, mats["gun_steel"])
    rifle_objs.append(o)

    # Front sight post
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.61, 0.0, 0.05))
    o = bpy.context.active_object
    o.scale = (0.025, 0.02, 0.06)
    assign_mat(o, mats["gun_steel"])
    rifle_objs.append(o)

    gun = join_objects(rifle_objs, "AKRifle")
    gun.location = base_loc
    gun.rotation_euler = base_rot
    bpy.context.view_layer.objects.active = gun
    bpy.ops.object.select_all(action="DESELECT")
    gun.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    set_smooth(gun, 35)
    apply_modifiers(gun)
    tag_bone_group(gun, bone_name)
    parts.append(gun)

def build_fighter_mesh(name, v_cfg):
    mats = make_fighter_mats(v_cfg)
    parts = []

    # === 1. LEGS & COMBAT BOOTS (Origin z=0 at sole bottom, facing -Y) ===
    for side, s_lbl in [(-1, "L"), (1, "R")]:
        sx = side * 0.145
        # Boot sole + foot (Shin)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, -0.04, 0.055))
        boot = bpy.context.active_object
        boot.scale = (0.135, 0.25, 0.11)
        add_bevel(boot, 0.025, 2)
        add_part(parts, f"Shin_{s_lbl}", boot, mats["boots"], 45)

        # Boot ankle cuff
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.072, depth=0.18, location=(sx, 0.0, 0.16))
        cuff = bpy.context.active_object
        add_part(parts, f"Shin_{s_lbl}", cuff, mats["boots"], 45)

        # Lower trouser shin
        bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=0.085, radius2=0.098, depth=0.26, location=(sx, 0.0, 0.34))
        shin = bpy.context.active_object
        add_part(parts, f"Shin_{s_lbl}", shin, mats["pants"], 50)

        # Upper baggy trouser thigh
        bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=0.102, radius2=0.125, depth=0.34, location=(sx, 0.0, 0.62))
        thigh = bpy.context.active_object
        add_part(parts, f"Thigh_{s_lbl}", thigh, mats["pants"], 50)

    # === 2. HIPS, BELT & 6 AMMO POUCHES ===
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.225, depth=0.24, location=(0, 0, 0.84))
    hips = bpy.context.active_object
    hips.scale = (1.12, 0.82, 1.0)
    add_bevel(hips, 0.03, 2)
    add_part(parts, "Hips", hips, mats["tunic"], 50)

    # Leather belt
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.242, depth=0.08, location=(0, 0, 0.89))
    belt = bpy.context.active_object
    belt.scale = (1.12, 0.84, 1.0)
    add_bevel(belt, 0.012, 2)
    add_part(parts, "Hips", belt, mats["leather"], 40)

    # Brass belt buckle (front -Y)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -0.215, 0.89))
    buckle = bpy.context.active_object
    buckle.scale = (0.09, 0.035, 0.075)
    add_bevel(buckle, 0.008, 2)
    add_part(parts, "Hips", buckle, mats["brass"], 35)

    # 6 Tactical 3D Ammo Pouches around front & sides of belt
    for ang_deg in [-130, -102, -74, -46, -155, -25]:
        ang = math.radians(ang_deg)
        px = math.cos(ang) * 0.275
        py = math.sin(ang) * 0.215
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, 0.87))
        pouch = bpy.context.active_object
        pouch.scale = (0.072, 0.055, 0.12)
        pouch.rotation_euler.z = ang + math.pi * 0.5
        add_bevel(pouch, 0.012, 2)
        add_part(parts, "Hips", pouch, mats["leather"], 40)

    # === 3. SPINE, CHEST, TUNIC & TACTICAL VEST ===
    bpy.ops.mesh.primitive_cone_add(vertices=20, radius1=0.23, radius2=0.285, depth=0.44, location=(0, 0, 1.13))
    chest = bpy.context.active_object
    chest.scale = (1.10, 0.78, 1.0)
    add_part(parts, "Chest", chest, mats["tunic"], 50)

    # Tactical vest armor overlay
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 1.14))
    vest = bpy.context.active_object
    vest.scale = (0.46, 0.36, 0.38)
    add_bevel(vest, 0.05, 2)
    add_part(parts, "Chest", vest, mats["vest"], 45)

    # Vest shoulder straps
    for sx in (-0.15, 0.15):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, 0, 1.32))
        strap = bpy.context.active_object
        strap.scale = (0.085, 0.30, 0.09)
        add_bevel(strap, 0.015, 2)
        add_part(parts, "Chest", strap, mats["leather"], 40)

    # Wrapped scarf around neck
    bpy.ops.mesh.primitive_torus_add(major_radius=0.145, minor_radius=0.058, location=(0, -0.01, 1.35))
    scarf = bpy.context.active_object
    scarf.scale = (1.15, 1.05, 0.85)
    add_part(parts, "Chest", scarf, mats["scarf"], 60)

    # === 4. ARMS & HANDS (Holding AK-Rifle in ready stance) ===
    # Left arm (supporting AK handguard with rounded elbow & dark sleeve)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.098, location=(-0.29, 0.0, 1.28))
    add_part(parts, "Arm_L", bpy.context.active_object, mats["tunic"], 55)

    bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.074, depth=0.24,
                                        location=(-0.31, -0.05, 1.16), rotation=(math.radians(22), math.radians(10), 0))
    add_part(parts, "Arm_L", bpy.context.active_object, mats["tunic"], 55)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.074, location=(-0.31, -0.10, 1.05))
    add_part(parts, "Forearm_L", bpy.context.active_object, mats["tunic"], 55)

    bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.058, depth=0.24,
                                        location=(-0.22, -0.19, 1.04), rotation=(math.radians(82), 0, math.radians(-42)))
    add_part(parts, "Forearm_L", bpy.context.active_object, mats["tunic"], 55)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.055, location=(-0.14, -0.27, 1.04))
    add_part(parts, "Forearm_L", bpy.context.active_object, mats["skin"], 55)

    # Right arm (gripping AK stock/pistol grip with rounded elbow & dark sleeve)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.098, location=(0.29, 0.0, 1.28))
    add_part(parts, "Arm_R", bpy.context.active_object, mats["tunic"], 55)

    bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.074, depth=0.24,
                                        location=(0.31, -0.05, 1.16), rotation=(math.radians(22), math.radians(-10), 0))
    add_part(parts, "Arm_R", bpy.context.active_object, mats["tunic"], 55)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.074, location=(0.31, -0.10, 1.05))
    add_part(parts, "Forearm_R", bpy.context.active_object, mats["tunic"], 55)

    bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.058, depth=0.23,
                                        location=(0.23, -0.18, 1.04), rotation=(math.radians(82), 0, math.radians(38)))
    add_part(parts, "Forearm_R", bpy.context.active_object, mats["tunic"], 55)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.055, location=(0.15, -0.26, 1.04))
    add_part(parts, "Forearm_R", bpy.context.active_object, mats["skin"], 55)

    # AK Rifle held across chest/hands (pointing forward-left, attached to Forearm_R)
    build_ak_rifle(parts, mats, "Forearm_R", base_loc=(0.02, -0.29, 1.07),
                   base_rot=(0.0, math.radians(-10), math.radians(170)))

    # === 5. SCULPTED EXPRESSIVE HEAD, ANGRY FACE, FULL BEARD & WRAPPED TURBAN ===
    HEAD_Z = 1.50
    # Base sculpted head
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=16, radius=0.145, location=(0, -0.01, HEAD_Z))
    head = bpy.context.active_object
    head.scale = (0.94, 1.02, 1.15)
    add_part(parts, "Head", head, mats["skin"], 60)

    # Pronounced ears
    for sx in (-0.135, 0.135):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=8, radius=0.036, location=(sx, 0.0, HEAD_Z))
        ear = bpy.context.active_object
        ear.scale = (0.55, 0.85, 1.2)
        add_part(parts, "Head", ear, mats["skin"], 55)

    # Pronounced nose
    bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=0.034, radius2=0.016, depth=0.075,
                                    location=(0, -0.155, HEAD_Z - 0.005), rotation=(math.radians(-68), 0, 0))
    nose = bpy.context.active_object
    add_part(parts, "Head", nose, mats["skin"], 55)

    # Eyes (whites + angry dark pupils) + thick furrowed V-shaped eyebrows
    for side in (-1, 1):
        ex = side * 0.048
        bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.024, location=(ex, -0.132, HEAD_Z + 0.028))
        eye = bpy.context.active_object
        add_part(parts, "Head", eye, mats["eye_white"], 60)

        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.013, location=(ex, -0.151, HEAD_Z + 0.028))
        pupil = bpy.context.active_object
        add_part(parts, "Head", pupil, mats["pupil"], 60)

        # Angry V-angled thick bushy eyebrow
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(ex, -0.145, HEAD_Z + 0.056))
        brow = bpy.context.active_object
        brow.scale = (0.068, 0.028, 0.022)
        brow.rotation_euler = (0, math.radians(side * -22), math.radians(side * 10))
        add_bevel(brow, 0.006, 2)
        add_part(parts, "Head", brow, mats["beard"], 45)

    # Grimacing teeth strip
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -0.145, HEAD_Z - 0.055))
    teeth = bpy.context.active_object
    teeth.scale = (0.072, 0.022, 0.020)
    add_bevel(teeth, 0.004, 1)
    add_part(parts, "Head", teeth, mats["teeth"], 40)

    # Full sculpted layered beard + mustache
    # Main lower beard mass
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=14, radius=0.145, location=(0, -0.055, HEAD_Z - 0.095))
    beard = bpy.context.active_object
    beard.scale = (0.98, 0.88, 1.05)
    add_part(parts, "Head", beard, mats["beard"], 60)

    # Sideburn/cheek beard flares
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.075, location=(side * 0.095, -0.07, HEAD_Z - 0.055))
        sb = bpy.context.active_object
        sb.scale = (0.75, 0.9, 1.25)
        add_part(parts, "Head", sb, mats["beard"], 60)

    # Bushy arched mustache
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.036, location=(side * 0.032, -0.148, HEAD_Z - 0.034))
        ms = bpy.context.active_object
        ms.scale = (1.35, 0.7, 0.65)
        ms.rotation_euler.y = math.radians(side * -18)
        add_part(parts, "Head", ms, mats["beard"], 60)

    # === 6. LAYERED WRAPPED TURBAN WITH SKULL MEDALLION (sits cleanly above brow!) ===
    # Main turban crown dome
    bpy.ops.mesh.primitive_uv_sphere_add(segments=22, ring_count=14, radius=0.172, location=(0, 0.01, HEAD_Z + 0.175))
    crown = bpy.context.active_object
    crown.scale = (1.05, 1.06, 0.78)
    add_part(parts, "Head", crown, mats["turban"], 60)

    # 3 Overlapping wrapped cloth folds sitting above the furrowed eyebrows
    for tz, tilt_x, tilt_y, maj_r, min_r in [
        (HEAD_Z + 0.150, 8, 6, 0.152, 0.052),
        (HEAD_Z + 0.195, 10, -8, 0.148, 0.050),
        (HEAD_Z + 0.240, 6, 5, 0.115, 0.044),
    ]:
        bpy.ops.mesh.primitive_torus_add(major_radius=maj_r, minor_radius=min_r, location=(0, 0.008, tz))
        fold = bpy.context.active_object
        fold.rotation_euler = (math.radians(tilt_x), math.radians(tilt_y), 0)
        add_part(parts, "Head", fold, mats["turban"], 60)

    # Dark wrap band across front of turban
    bpy.ops.mesh.primitive_torus_add(major_radius=0.165, minor_radius=0.024, location=(0, 0.0, HEAD_Z + 0.155))
    tband = bpy.context.active_object
    tband.rotation_euler = (math.radians(12), math.radians(-8), 0)
    add_part(parts, "Head", tband, mats["turban_band"], 55)

    # Sculpted 3D cream skull medallion centered on turban front (-Y)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.032, location=(0, -0.184, HEAD_Z + 0.168))
    sk = bpy.context.active_object
    sk.scale = (1.0, 0.65, 1.15)
    add_part(parts, "Head", sk, mats["skull"], 55)
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=6, radius=0.009, location=(side * 0.011, -0.204, HEAD_Z + 0.170))
        ske = bpy.context.active_object
        add_part(parts, "Head", ske, mats["pupil"], 45)

    # Join all parts into one clean skinned mesh (vertex groups preserved automatically by Blender join!)
    fighter_mesh = join_objects(parts, f"{name}_mesh")
    return fighter_mesh

def build_armature_and_animations(fighter_mesh, name):
    """Create clean humanoid Armature, bind fighter_mesh, and bake idle/fall/death NLA actions."""
    arm_data = bpy.data.armatures.new(f"{name}_Armature")
    arm = bpy.data.objects.new(f"{name}_Armature", arm_data)
    bpy.context.scene.collection.objects.link(arm)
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

    add_bone("Root", (0, 0, 0.0), (0, 0, 0.25))
    add_bone("Hips", (0, 0, 0.84), (0, 0, 0.98), "Root")
    add_bone("Chest", (0, 0, 0.98), (0, 0, 1.34), "Hips")
    add_bone("Head", (0, 0, 1.36), (0, 0, 1.72), "Chest")
    add_bone("Arm_L", (-0.31, 0, 1.28), (-0.33, -0.05, 1.04), "Chest")
    add_bone("Forearm_L", (-0.33, -0.05, 1.04), (-0.12, -0.27, 1.03), "Arm_L")
    add_bone("Arm_R", (0.31, 0, 1.28), (0.33, -0.05, 1.04), "Chest")
    add_bone("Forearm_R", (0.33, -0.05, 1.04), (0.15, -0.25, 1.03), "Arm_R")
    add_bone("Thigh_L", (-0.145, 0, 0.80), (-0.145, 0, 0.45), "Hips")
    add_bone("Shin_L", (-0.145, 0, 0.45), (-0.145, 0, 0.05), "Thigh_L")
    add_bone("Thigh_R", (0.145, 0, 0.80), (0.145, 0, 0.45), "Hips")
    add_bone("Shin_R", (0.145, 0, 0.45), (0.145, 0, 0.05), "Thigh_R")

    bpy.ops.object.mode_set(mode="OBJECT")

    # Parent mesh to armature with Armature modifier
    sub = fighter_mesh.modifiers.new("SubsurfSmooth", "SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    apply_modifiers(fighter_mesh)
    for poly in fighter_mesh.data.polygons:
        poly.use_smooth = True
    fighter_mesh.parent = arm
    mod = fighter_mesh.modifiers.new("Armature", "ARMATURE")
    mod.object = arm

    # Ensure Euler XYZ rotation mode on all pose bones
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"

    arm.animation_data_create()

    def make_action(act_name, keyframes):
        act = bpy.data.actions.new(name=act_name)
        arm.animation_data.action = act
        # Reset pose
        for pb in arm.pose.bones:
            pb.location = (0, 0, 0)
            pb.rotation_euler = (0, 0, 0)
        for frame, bone_poses in keyframes.items():
            bpy.context.scene.frame_set(frame)
            for bname, vals in bone_poses.items():
                pb = arm.pose.bones[bname]
                if "loc" in vals:
                    pb.location = Vector(vals["loc"])
                    pb.keyframe_insert(data_path="location", frame=frame)
                if "rot" in vals:
                    pb.rotation_euler = Euler([math.radians(a) for a in vals["rot"]], "XYZ")
                    pb.keyframe_insert(data_path="rotation_euler", frame=frame)
        # Push to NLA track so glTF exports all 3 clips!
        track = arm.animation_data.nla_tracks.new()
        track.name = act_name
        strip = track.strips.new(act_name, int(act.frame_range[0]), act)
        strip.name = act_name
        arm.animation_data.action = None

    # 1. IDLE (2.0s loop at 24fps: expressive tactical stance, chest breathing, weight shift, alert head scan, rifle bob)
    make_action("idle", {
        1:  {"Hips": {"loc": (0.0, 0, -0.04), "rot": (4, 0, 0)}, "Chest": {"rot": (6, 0, 3)}, "Head": {"rot": (-4, 0, -18)}, "Arm_L": {"rot": (-12, 0, -6)}, "Forearm_L": {"rot": (-18, 0, 0)}, "Arm_R": {"rot": (-10, 0, 6)}, "Forearm_R": {"rot": (-16, 0, 0)}, "Thigh_L": {"rot": (-14, 0, 0)}, "Shin_L": {"rot": (22, 0, 0)}, "Thigh_R": {"rot": (-10, 0, 0)}, "Shin_R": {"rot": (16, 0, 0)}},
        12: {"Hips": {"loc": (0.03, 0, 0.02), "rot": (-2, 0, 4)}, "Chest": {"rot": (-6, 0, -5)}, "Head": {"rot": (6, 0, -28)}, "Arm_L": {"rot": (-24, 0, -10)}, "Forearm_L": {"rot": (-26, 0, 0)}, "Arm_R": {"rot": (-22, 0, 10)}, "Forearm_R": {"rot": (-24, 0, 0)}, "Thigh_L": {"rot": (-8, 0, 0)}, "Shin_L": {"rot": (12, 0, 0)}, "Thigh_R": {"rot": (-16, 0, 0)}, "Shin_R": {"rot": (24, 0, 0)}},
        24: {"Hips": {"loc": (0.0, 0, -0.04), "rot": (4, 0, 0)}, "Chest": {"rot": (6, 0, -3)}, "Head": {"rot": (-4, 0, 16)}, "Arm_L": {"rot": (-12, 0, -6)}, "Forearm_L": {"rot": (-18, 0, 0)}, "Arm_R": {"rot": (-10, 0, 6)}, "Forearm_R": {"rot": (-16, 0, 0)}, "Thigh_L": {"rot": (-14, 0, 0)}, "Shin_L": {"rot": (22, 0, 0)}, "Thigh_R": {"rot": (-10, 0, 0)}, "Shin_R": {"rot": (16, 0, 0)}},
        36: {"Hips": {"loc": (-0.03, 0, 0.02), "rot": (-2, 0, -4)}, "Chest": {"rot": (-6, 0, 5)}, "Head": {"rot": (8, 0, 28)}, "Arm_L": {"rot": (-24, 0, -10)}, "Forearm_L": {"rot": (-26, 0, 0)}, "Arm_R": {"rot": (-22, 0, 10)}, "Forearm_R": {"rot": (-24, 0, 0)}, "Thigh_L": {"rot": (-16, 0, 0)}, "Shin_L": {"rot": (24, 0, 0)}, "Thigh_R": {"rot": (-8, 0, 0)}, "Shin_R": {"rot": (12, 0, 0)}},
        48: {"Hips": {"loc": (0.0, 0, -0.04), "rot": (4, 0, 0)}, "Chest": {"rot": (6, 0, 3)}, "Head": {"rot": (-4, 0, -18)}, "Arm_L": {"rot": (-12, 0, -6)}, "Forearm_L": {"rot": (-18, 0, 0)}, "Arm_R": {"rot": (-10, 0, 6)}, "Forearm_R": {"rot": (-16, 0, 0)}, "Thigh_L": {"rot": (-14, 0, 0)}, "Shin_L": {"rot": (22, 0, 0)}, "Thigh_R": {"rot": (-10, 0, 0)}, "Shin_R": {"rot": (16, 0, 0)}},
    })

    # 1b. TAUNT (1.25s: teasing/jeering the player — pumps rifle/fists overhead & shakes hips mockingly!)
    make_action("taunt", {
        1:  {"Hips": {"loc": (0, 0, -0.04), "rot": (4, 0, 0)}, "Chest": {"rot": (6, 0, 0)}, "Head": {"rot": (-4, 0, 0)}, "Arm_L": {"rot": (-15, 0, -8)}, "Arm_R": {"rot": (-15, 0, 8)}, "Thigh_L": {"rot": (-12, 0, 0)}, "Shin_L": {"rot": (18, 0, 0)}, "Thigh_R": {"rot": (-12, 0, 0)}, "Shin_R": {"rot": (18, 0, 0)}},
        7:  {"Hips": {"loc": (0.06, 0, 0.05), "rot": (-6, 0, 14)}, "Chest": {"rot": (-14, 0, -16)}, "Head": {"rot": (-16, 0, 12)}, "Arm_L": {"rot": (-148, 0, -28)}, "Forearm_L": {"rot": (-25, 0, 0)}, "Arm_R": {"rot": (-152, 0, 28)}, "Forearm_R": {"rot": (-25, 0, 0)}, "Thigh_L": {"rot": (-22, 0, 0)}, "Shin_L": {"rot": (32, 0, 0)}, "Thigh_R": {"rot": (-6, 0, 0)}, "Shin_R": {"rot": (10, 0, 0)}},
        14: {"Hips": {"loc": (-0.06, 0, -0.08), "rot": (10, 0, -14)}, "Chest": {"rot": (12, 0, 16)}, "Head": {"rot": (8, 0, -14)}, "Arm_L": {"rot": (-110, 0, -35)}, "Forearm_L": {"rot": (-40, 0, 0)}, "Arm_R": {"rot": (-115, 0, 35)}, "Forearm_R": {"rot": (-40, 0, 0)}, "Thigh_L": {"rot": (-8, 0, 0)}, "Shin_L": {"rot": (12, 0, 0)}, "Thigh_R": {"rot": (-26, 0, 0)}, "Shin_R": {"rot": (38, 0, 0)}},
        22: {"Hips": {"loc": (0.05, 0, 0.06), "rot": (-8, 0, 12)}, "Chest": {"rot": (-16, 0, -14)}, "Head": {"rot": (-14, 0, 10)}, "Arm_L": {"rot": (-155, 0, -24)}, "Forearm_L": {"rot": (-20, 0, 0)}, "Arm_R": {"rot": (-155, 0, 24)}, "Forearm_R": {"rot": (-20, 0, 0)}, "Thigh_L": {"rot": (-18, 0, 0)}, "Shin_L": {"rot": (26, 0, 0)}, "Thigh_R": {"rot": (-10, 0, 0)}, "Shin_R": {"rot": (16, 0, 0)}},
        30: {"Hips": {"loc": (0, 0, -0.04), "rot": (4, 0, 0)}, "Chest": {"rot": (6, 0, 0)}, "Head": {"rot": (-4, 0, 0)}, "Arm_L": {"rot": (-15, 0, -8)}, "Forearm_L": {"rot": (-18, 0, 0)}, "Arm_R": {"rot": (-15, 0, 8)}, "Forearm_R": {"rot": (-16, 0, 0)}, "Thigh_L": {"rot": (-12, 0, 0)}, "Shin_L": {"rot": (18, 0, 0)}, "Thigh_R": {"rot": (-12, 0, 0)}, "Shin_R": {"rot": (18, 0, 0)}},
    })

    # 2. PANIC / FLINCH (0.65s: crouches & shields head when a shell explodes nearby!)
    make_action("panic", {
        1:  {"Hips": {"loc": (0, 0, -0.04), "rot": (4, 0, 0)}, "Chest": {"rot": (6, 0, 0)}, "Head": {"rot": (0, 0, 0)}, "Arm_L": {"rot": (-12, 0, -6)}, "Arm_R": {"rot": (-12, 0, 6)}, "Thigh_L": {"rot": (-14, 0, 0)}, "Shin_L": {"rot": (22, 0, 0)}, "Thigh_R": {"rot": (-14, 0, 0)}, "Shin_R": {"rot": (22, 0, 0)}},
        6:  {"Hips": {"loc": (0, 0, -0.26), "rot": (18, 0, 0)}, "Chest": {"rot": (34, 0, -8)}, "Head": {"rot": (26, 0, 14)}, "Arm_L": {"rot": (-115, 0, -30)}, "Forearm_L": {"rot": (-75, 0, 0)}, "Arm_R": {"rot": (-105, 0, 30)}, "Forearm_R": {"rot": (-70, 0, 0)}, "Thigh_L": {"rot": (-52, 0, 0)}, "Shin_L": {"rot": (78, 0, 0)}, "Thigh_R": {"rot": (-46, 0, 0)}, "Shin_R": {"rot": (70, 0, 0)}},
        16: {"Hips": {"loc": (0, 0, -0.04), "rot": (4, 0, 0)}, "Chest": {"rot": (6, 0, 0)}, "Head": {"rot": (0, 0, 0)}, "Arm_L": {"rot": (-12, 0, -6)}, "Forearm_L": {"rot": (-18, 0, 0)}, "Arm_R": {"rot": (-12, 0, 6)}, "Forearm_R": {"rot": (-16, 0, 0)}, "Thigh_L": {"rot": (-14, 0, 0)}, "Shin_L": {"rot": (22, 0, 0)}, "Thigh_R": {"rot": (-14, 0, 0)}, "Shin_R": {"rot": (22, 0, 0)}},
    })

    # 3. FALL (0.75s loop at 24fps: wild flailing arms, kicking bent knees, twisting torso!)
    make_action("fall", {
        1:  {"Hips": {"rot": (-16, 12, -10)}, "Chest": {"rot": (-18, -14, 12)}, "Arm_L": {"rot": (-145, 0, -45)}, "Forearm_L": {"rot": (-45, 0, 0)}, "Arm_R": {"rot": (-70, 0, 40)}, "Forearm_R": {"rot": (-55, 0, 0)}, "Thigh_L": {"rot": (-55, 0, -10)}, "Shin_L": {"rot": (75, 0, 0)}, "Thigh_R": {"rot": (30, 0, 10)}, "Shin_R": {"rot": (25, 0, 0)}, "Head": {"rot": (26, 0, -18)}},
        9:  {"Hips": {"rot": (-22, -12, 12)}, "Chest": {"rot": (-12, 16, -14)}, "Arm_L": {"rot": (-65, 0, -42)}, "Forearm_L": {"rot": (-60, 0, 0)}, "Arm_R": {"rot": (-150, 0, 48)}, "Forearm_R": {"rot": (-40, 0, 0)}, "Thigh_L": {"rot": (32, 0, -8)}, "Shin_L": {"rot": (22, 0, 0)}, "Thigh_R": {"rot": (-58, 0, 12)}, "Shin_R": {"rot": (80, 0, 0)}, "Head": {"rot": (32, 0, 20)}},
        18: {"Hips": {"rot": (-16, 12, -10)}, "Chest": {"rot": (-18, -14, 12)}, "Arm_L": {"rot": (-145, 0, -45)}, "Forearm_L": {"rot": (-45, 0, 0)}, "Arm_R": {"rot": (-70, 0, 40)}, "Forearm_R": {"rot": (-55, 0, 0)}, "Thigh_L": {"rot": (-55, 0, -10)}, "Shin_L": {"rot": (75, 0, 0)}, "Thigh_R": {"rot": (30, 0, 10)}, "Shin_R": {"rot": (25, 0, 0)}, "Head": {"rot": (26, 0, -18)}},
    })

    # 4. DEATH (0.85s articulated crumple — bent knees, slumped torso, splayed arms, lolled head, NOT a stiff board!)
    make_action("death", {
        1:  {"Hips": {"loc": (0, 0, -0.04), "rot": (4, 0, 0)}, "Chest": {"rot": (6, 0, 0)}, "Head": {"rot": (0, 0, 0)}, "Arm_L": {"rot": (-15, 0, -10)}, "Arm_R": {"rot": (-15, 0, 10)}, "Thigh_L": {"rot": (-14, 0, 0)}, "Shin_L": {"rot": (22, 0, 0)}, "Thigh_R": {"rot": (-14, 0, 0)}, "Shin_R": {"rot": (22, 0, 0)}},
        8:  {"Hips": {"loc": (0, 0.08, -0.32), "rot": (-22, 12, 10)}, "Chest": {"rot": (28, -10, -12)}, "Head": {"rot": (34, 0, -24)}, "Arm_L": {"rot": (-65, 0, -52)}, "Forearm_L": {"rot": (-35, 0, 0)}, "Arm_R": {"rot": (-48, 0, 58)}, "Forearm_R": {"rot": (-42, 0, 0)}, "Thigh_L": {"rot": (-68, 0, -14)}, "Shin_L": {"rot": (98, 0, 0)}, "Thigh_R": {"rot": (-54, 0, 16)}, "Shin_R": {"rot": (84, 0, 0)}},
        20: {"Hips": {"loc": (0, 0.22, -0.58), "rot": (-68, 18, 22)}, "Chest": {"rot": (38, -14, -18)}, "Head": {"rot": (42, 12, -36)}, "Arm_L": {"rot": (-28, 0, -78)}, "Forearm_L": {"rot": (-50, 0, 0)}, "Arm_R": {"rot": (-35, 0, 74)}, "Forearm_R": {"rot": (-55, 0, 0)}, "Thigh_L": {"rot": (-44, 0, -24)}, "Shin_L": {"rot": (76, 0, 0)}, "Thigh_R": {"rot": (-62, 0, 22)}, "Shin_R": {"rot": (92, 0, 0)}},
    })

    # Reset pose to neutral idle frame 1 for clean preview
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_euler = (0, 0, 0)
    return arm

def build_ghost():
    """Stylized translucent glowing cartoon ghost with wavy skirt + floating animation."""
    parts = []
    ghost_mat = make_pbr_mat(
        "GhostMat", (0.78, 0.94, 1.0, 1.0), metallic=0.0, roughness=0.25,
        emission=(0.55, 0.88, 1.0, 1.0), emission_strength=1.4, alpha=0.72
    )
    dark_mat = make_pbr_mat("GhostEyeMat", (0.04, 0.06, 0.10, 1.0), metallic=0.0, roughness=0.4)

    # Smooth teardrop/sheet body with wavy bottom hem via bmesh
    bm = bmesh.new()
    segs = 28
    rings = [
        (0.0, 0.27, True),
        (0.18, 0.25, False),
        (0.38, 0.23, False),
        (0.56, 0.21, False),
        (0.72, 0.16, False),
        (0.84, 0.08, False),
    ]
    ring_verts = []
    for z, r, wavy in rings:
        rv = []
        for i in range(segs):
            ang = i / segs * math.pi * 2
            wave_z = math.sin(ang * 5.0) * 0.06 if wavy else 0.0
            wave_r = r + (math.cos(ang * 5.0) * 0.025 if wavy else 0.0)
            rv.append(bm.verts.new((math.cos(ang) * wave_r, math.sin(ang) * wave_r, z + wave_z)))
        ring_verts.append(rv)
    for ri in range(len(ring_verts) - 1):
        for i in range(segs):
            ni = (i + 1) % segs
            bm.faces.new([ring_verts[ri][i], ring_verts[ri][ni], ring_verts[ri + 1][ni], ring_verts[ri + 1][i]])
    top_v = bm.verts.new((0, 0, 0.88))
    for i in range(segs):
        ni = (i + 1) % segs
        bm.faces.new([ring_verts[-1][i], ring_verts[-1][ni], top_v])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("GhostBody")
    bm.to_mesh(mesh)
    bm.free()
    body = bpy.data.objects.new("GhostBody", mesh)
    bpy.context.scene.collection.objects.link(body)
    assign_mat(body, ghost_mat)
    set_smooth(body, 65)
    parts.append(body)

    # Cute stubby ghost arms
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.07, location=(side * 0.25, -0.04, 0.48))
        arm_g = bpy.context.active_object
        arm_g.scale = (1.35, 0.8, 0.75)
        arm_g.rotation_euler.y = math.radians(side * -28)
        assign_mat(arm_g, ghost_mat)
        set_smooth(arm_g, 60)
        parts.append(arm_g)

    # Expressive hollow oval eyes & "O" mouth facing -Y
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.036, location=(side * 0.075, -0.195, 0.62))
        e = bpy.context.active_object
        e.scale = (0.85, 0.6, 1.35)
        assign_mat(e, dark_mat)
        set_smooth(e, 60)
        parts.append(e)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.032, location=(0, -0.21, 0.51))
    m = bpy.context.active_object
    m.scale = (0.85, 0.55, 1.25)
    assign_mat(m, dark_mat)
    set_smooth(m, 60)
    parts.append(m)

    ghost_mesh = join_objects(parts, "ghost_mesh")
    vg = ghost_mesh.vertex_groups.new(name="Root")
    vg.add([v.index for v in ghost_mesh.data.vertices], 1.0, "REPLACE")

    # Simple single-bone float animation
    arm_data = bpy.data.armatures.new("ghost_Armature")
    arm = bpy.data.objects.new("ghost_Armature", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    b = arm_data.edit_bones.new("Root")
    b.head = Vector((0, 0, 0))
    b.tail = Vector((0, 0, 0.4))
    bpy.ops.object.mode_set(mode="OBJECT")

    ghost_mesh.parent = arm
    mod = ghost_mesh.modifiers.new("Armature", "ARMATURE")
    mod.object = arm

    arm.animation_data_create()
    act = bpy.data.actions.new(name="float")
    arm.animation_data.action = act
    pb = arm.pose.bones["Root"]
    pb.rotation_mode = "XYZ"
    for f, z, rz in [(1, 0.0, -5), (12, 0.14, 5), (24, 0.0, -5)]:
        bpy.context.scene.frame_set(f)
        pb.location = (0, 0, z)
        pb.rotation_euler = (0, 0, math.radians(rz))
        pb.keyframe_insert(data_path="location", frame=f)
        pb.keyframe_insert(data_path="rotation_euler", frame=f)
    track = arm.animation_data.nla_tracks.new()
    track.name = "float"
    track.strips.new("float", 1, act)
    arm.animation_data.action = None
    pb.location = (0, 0, 0)
    pb.rotation_euler = (0, 0, 0)
    return arm, ghost_mesh

def main():
    # 1. Export all 4 rigged & animated fighters
    for fname, v_cfg in VARIANTS.items():
        reset_scene()
        mesh_obj = build_fighter_mesh(fname, v_cfg)
        arm_obj = build_armature_and_animations(mesh_obj, fname)
        bpy.ops.object.select_all(action="DESELECT")
        arm_obj.select_set(True)
        mesh_obj.select_set(True)
        export_glb(os.path.join(MODEL_DIR, f"{fname}.glb"), selected_only=True, export_animations=True)

    # 2. Export ghost.glb
    reset_scene()
    g_arm, g_mesh = build_ghost()
    bpy.ops.object.select_all(action="DESELECT")
    g_arm.select_set(True)
    g_mesh.select_set(True)
    export_glb(os.path.join(MODEL_DIR, "ghost.glb"), selected_only=True, export_animations=True)

    if os.environ.get('SKIP_PREVIEW') == '1':
        print('DONE: Re-exported all 4 Fighters + Ghost (preview skipped)')
        return
    # 3. Render lineup preview of all 4 fighters + ghost
    reset_scene()
    x_positions = [-2.10, -1.05, 0.0, 1.05]
    for (fname, v_cfg), xpos in zip(VARIANTS.items(), x_positions):
        mesh_obj = build_fighter_mesh(fname, v_cfg)
        mesh_obj.location = (xpos, 0.0, 0.0)
        # Slight heroic turn toward camera
        mesh_obj.rotation_euler.z = math.radians(10 if xpos < 0 else -10)
    g_arm, g_mesh = build_ghost()
    g_arm.location = (2.05, 0.0, 0.55)

    scene = bpy.context.scene
    setup_studio_render(scene, width=1024, height=540, samples=16, transparent=False)
    add_sand_ground(scene, z=0.0)
    add_camera(scene, location=(0.0, -6.2, 1.35), target=(0.0, 0.0, 0.95), lens=42.0)
    scene.render.filepath = os.path.join(PREVIEW_DIR, "fighters_preview.png")
    bpy.ops.render.render(write_still=True)
    print("DONE: All 4 Fighters + Ghost + Preview")

if __name__ == "__main__":
    main()
