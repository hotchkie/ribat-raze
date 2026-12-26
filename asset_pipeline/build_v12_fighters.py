import sys, os, math
import bpy
from mathutils import Vector, Euler

sys.path.insert(0, "/workspace/ribat-raze/asset_pipeline")
from blender_utils import (
    reset_scene, set_smooth, add_bevel, make_pbr_mat, assign_mat,
    export_glb, MODEL_DIR
)

# Import the proven skeleton + animation builder by exec'ing helper parts from build_fighters_and_ghost.py
# Actually let's build cleanly right here so it's 100% self-contained & matches the concept art!
def add_part(parts, bone_name, obj, mat, smooth_angle=50):
    assign_mat(obj, mat)
    if smooth_angle is not None:
        set_smooth(obj, smooth_angle)
    parts.append((bone_name, obj))
    return obj

def make_mats(turban_rgb, heavy=False, commander=False):
    return {
        "skin":      make_pbr_mat("Skin", (0.64, 0.44, 0.29, 1.0), metallic=0.0, roughness=0.72),
        "tunic":     make_pbr_mat("Tunic", (0.36, 0.42, 0.22, 1.0) if not heavy else (0.28, 0.34, 0.24, 1.0), metallic=0.0, roughness=0.86),
        "vest":      make_pbr_mat("Vest", (0.20, 0.24, 0.16, 1.0) if not commander else (0.24, 0.18, 0.14, 1.0), metallic=0.05, roughness=0.82),
        "pouch":     make_pbr_mat("Pouch", (0.48, 0.38, 0.22, 1.0), metallic=0.0, roughness=0.86),
        "pants":     make_pbr_mat("Pants", (0.26, 0.30, 0.18, 1.0), metallic=0.0, roughness=0.88),
        "boots":     make_pbr_mat("Boots", (0.14, 0.11, 0.09, 1.0), metallic=0.08, roughness=0.68),
        "beard":     make_pbr_mat("Beard", (0.05, 0.05, 0.06, 1.0), metallic=0.0, roughness=0.92),
        "turban":    make_pbr_mat("Turban", (*turban_rgb, 1.0), metallic=0.0, roughness=0.82),
        "trim":      make_pbr_mat("Trim", (0.86, 0.68, 0.22, 1.0) if commander else (0.14, 0.14, 0.16, 1.0), metallic=0.65 if commander else 0.0, roughness=0.42 if commander else 0.85),
        "eye_white": make_pbr_mat("EyeW", (0.96, 0.95, 0.92, 1.0), metallic=0.0, roughness=0.35),
        "pupil":     make_pbr_mat("Pupil", (0.03, 0.03, 0.04, 1.0), metallic=0.0, roughness=0.25),
        "gun_metal": make_pbr_mat("GunMetal", (0.13, 0.14, 0.16, 1.0), metallic=0.85, roughness=0.38),
        "gun_wood":  make_pbr_mat("GunWood", (0.36, 0.20, 0.10, 1.0), metallic=0.0, roughness=0.72),
    }

def build_fighter(out_name, turban_rgb, heavy=False, commander=False):
    reset_scene()
    mats = make_mats(turban_rgb, heavy=heavy, commander=commander)
    parts = []
    w_mult = 1.12 if heavy else (1.06 if commander else 1.0)

    # Chunky hypercasual stylized proportions (height ~ 1.62m)
    # 1. Boots & Legs
    for side, sname in [(-1, "L"), (1, "R")]:
        sx = side * 0.14 * w_mult
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, -0.04, 0.11))
        boot = bpy.context.active_object
        boot.scale = (0.14, 0.24, 0.18)
        add_bevel(boot, 0.035, 2)
        add_part(parts, f"Shin_{sname}", boot, mats["boots"], 50)

        bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.075*w_mult, depth=0.32, location=(sx, 0.0, 0.34))
        add_part(parts, f"Shin_{sname}", bpy.context.active_object, mats["pants"], 50)

        bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.088*w_mult, depth=0.34, location=(sx, 0.0, 0.62))
        add_part(parts, f"Thigh_{sname}", bpy.context.active_object, mats["pants"], 50)

    # 2. Hips & Belt
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.78))
    hips = bpy.context.active_object
    hips.scale = (0.38*w_mult, 0.24*w_mult, 0.16)
    add_bevel(hips, 0.04, 2)
    add_part(parts, "Hips", hips, mats["pants"], 50)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.85))
    belt = bpy.context.active_object
    belt.scale = (0.41*w_mult, 0.27*w_mult, 0.06)
    add_bevel(belt, 0.015, 1)
    add_part(parts, "Hips", belt, mats["boots"], 45)

    # 3. Chest Tunic + Tactical Vest + 4 Chest Ammo Pouches!
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 1.04))
    torso = bpy.context.active_object
    torso.scale = (0.44*w_mult, 0.27*w_mult, 0.38)
    add_bevel(torso, 0.055, 2)
    add_part(parts, "Chest", torso, mats["tunic"], 50)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 1.05))
    vest = bpy.context.active_object
    vest.scale = (0.47*w_mult, 0.30*w_mult, 0.33)
    add_bevel(vest, 0.04, 2)
    add_part(parts, "Chest", vest, mats["vest"], 50)

    # Gold/dark shoulder trim
    for side in (-1, 1):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side*0.18*w_mult, 0, 1.22))
        ep = bpy.context.active_object
        ep.scale = (0.11, 0.26, 0.045)
        add_bevel(ep, 0.012, 1)
        add_part(parts, "Chest", ep, mats["trim"], 45)

    # 4 Chest Ammo Pouches (exact concept art detail!)
    for px in (-0.13, -0.045, 0.045, 0.13):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px*w_mult, -0.165*w_mult, 0.99))
        pch = bpy.context.active_object
        pch.scale = (0.068, 0.055, 0.11)
        add_bevel(pch, 0.012, 2)
        add_part(parts, "Chest", pch, mats["pouch"], 45)

    # 4. Arms & Hands holding compact assault rifle ready
    for side, sname in [(-1, "L"), (1, "R")]:
        ax = side * 0.28 * w_mult
        bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.092*w_mult, location=(ax, 0.0, 1.17))
        add_part(parts, f"Arm_{sname}", bpy.context.active_object, mats["tunic"], 60)

        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.072*w_mult, depth=0.25, location=(ax, -0.04, 1.04))
        ua = bpy.context.active_object
        ua.rotation_euler.x = math.radians(18)
        add_part(parts, f"Arm_{sname}", ua, mats["tunic"], 50)

        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.062*w_mult, depth=0.24, location=(ax*0.78, -0.18, 0.98))
        fa = bpy.context.active_object
        fa.rotation_euler = (math.radians(74), 0, math.radians(-side*24))
        add_part(parts, f"Forearm_{sname}", fa, mats["tunic"], 50)

        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.058, location=(ax*0.58, -0.29, 0.96))
        add_part(parts, f"Forearm_{sname}", bpy.context.active_object, mats["skin"], 60)

    # Compact steel-and-wood assault rifle attached to Forearm_R
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.04, -0.34, 0.97))
    rec = bpy.context.active_object
    rec.scale = (0.36, 0.055, 0.08)
    add_bevel(rec, 0.01, 1)
    add_part(parts, "Forearm_R", rec, mats["gun_metal"], 40)

    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.016, depth=0.28, location=(-0.24, -0.34, 0.985))
    brl = bpy.context.active_object
    brl.rotation_euler.y = math.radians(90)
    add_part(parts, "Forearm_R", brl, mats["gun_metal"], 50)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.09, -0.34, 0.975))
    hg = bpy.context.active_object
    hg.scale = (0.14, 0.062, 0.065)
    add_bevel(hg, 0.01, 1)
    add_part(parts, "Forearm_R", hg, mats["gun_wood"], 45)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.26, -0.34, 0.955))
    stk = bpy.context.active_object
    stk.scale = (0.16, 0.052, 0.09)
    add_bevel(stk, 0.01, 1)
    add_part(parts, "Forearm_R", stk, mats["gun_wood"], 45)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.02, -0.34, 0.87))
    mag = bpy.context.active_object
    mag.scale = (0.055, 0.04, 0.14)
    mag.rotation_euler.y = math.radians(-16)
    add_part(parts, "Forearm_R", mag, mats["gun_metal"], 40)

    # 5. Slightly larger expressive stylized Head + Sculpted Beard + Vibrant Wrapped Turban
    HZ = 1.41
    bpy.ops.mesh.primitive_uv_sphere_add(segments=22, ring_count=16, radius=0.175, location=(0, 0, HZ))
    hd = bpy.context.active_object
    hd.scale = (1.02, 0.98, 1.06)
    add_part(parts, "Head", hd, mats["skin"], 60)

    # Nose
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.036, location=(0, -0.172, HZ - 0.005))
    add_part(parts, "Head", bpy.context.active_object, mats["skin"], 60)

    # Expressive eyes + furrowed brows
    for side in (-1, 1):
        ex = side * 0.058
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.028, location=(ex, -0.152, HZ + 0.032))
        add_part(parts, "Head", bpy.context.active_object, mats["eye_white"], 60)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=8, radius=0.015, location=(ex, -0.174, HZ + 0.032))
        add_part(parts, "Head", bpy.context.active_object, mats["pupil"], 60)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(ex, -0.165, HZ + 0.065))
        br = bpy.context.active_object
        br.scale = (0.075, 0.032, 0.026)
        br.rotation_euler = (0, math.radians(side * -20), math.radians(side * 8))
        add_bevel(br, 0.006, 1)
        add_part(parts, "Head", br, mats["beard"], 45)

    # Thick sculpted full black beard
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=14, radius=0.168, location=(0, -0.062, HZ - 0.105))
    bd = bpy.context.active_object
    bd.scale = (1.02, 0.90, 1.06)
    add_part(parts, "Head", bd, mats["beard"], 60)
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.085, location=(side*0.108, -0.075, HZ - 0.060))
        add_part(parts, "Head", bpy.context.active_object, mats["beard"], 60)

    # Vibrant layered wrapped turban matching concept art
    bpy.ops.mesh.primitive_uv_sphere_add(segments=22, ring_count=14, radius=0.195, location=(0, 0.01, HZ + 0.185))
    cr = bpy.context.active_object
    cr.scale = (1.08, 1.08, 0.78)
    add_part(parts, "Head", cr, mats["turban"], 60)
    for tz, tx, ty, maj, mn in [
        (HZ + 0.155, 10, 7, 0.172, 0.060),
        (HZ + 0.205, 12, -9, 0.165, 0.056),
        (HZ + 0.255, 6, 5, 0.125, 0.048),
    ]:
        bpy.ops.mesh.primitive_torus_add(major_radius=maj, minor_radius=mn, location=(0, 0.008, tz))
        fl = bpy.context.active_object
        fl.rotation_euler = (math.radians(tx), math.radians(ty), 0)
        add_part(parts, "Head", fl, mats["turban"], 60)

    # Build Armature + Vertex Groups + 5 NLA clips (idle, taunt, panic, fall, death)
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
    add_bone("Chest", (0, 0, 0.90), (0, 0, 1.24), "Hips")
    add_bone("Head", (0, 0, 1.24), (0, 0, 1.66), "Chest")
    for side, sname in [(-1, "L"), (1, "R")]:
        add_bone(f"Arm_{sname}", (side*0.24, 0, 1.18), (side*0.28, -0.06, 0.98), "Chest")
        add_bone(f"Forearm_{sname}", (side*0.28, -0.06, 0.98), (side*0.16, -0.29, 0.96), f"Arm_{sname}")
        add_bone(f"Thigh_{sname}", (side*0.14, 0, 0.76), (side*0.14, 0, 0.46), "Hips")
        add_bone(f"Shin_{sname}", (side*0.14, 0, 0.46), (side*0.14, 0, 0.05), f"Thigh_{sname}")
    bpy.ops.object.mode_set(mode="OBJECT")

    # Join all parts into one skinned mesh with rigid per-bone vertex groups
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

    # Animations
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
        1:  {"Hips": {"loc": (0,0,-0.03)}, "Chest": {"rot": (4,0,2)}, "Head": {"rot": (-3,0,-14)}},
        24: {"Hips": {"loc": (0,0, 0.02)}, "Chest": {"rot": (-4,0,-2)}, "Head": {"rot": (4,0, 14)}},
        48: {"Hips": {"loc": (0,0,-0.03)}, "Chest": {"rot": (4,0,2)}, "Head": {"rot": (-3,0,-14)}},
    })
    make_action("taunt", {
        1:  {"Chest": {"rot": (0,0,0)}, "Arm_R": {"rot": (0,0,0)}, "Head": {"rot": (0,0,0)}},
        12: {"Chest": {"rot": (-10,0,6)}, "Arm_R": {"rot": (-48,0,12)}, "Head": {"rot": (-10,0,8)}},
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

# Export all 4 concept-art fighter colorways!
build_fighter("fighter_grunt.glb",     (0.14, 0.56, 0.28), heavy=False, commander=False)  # Emerald Green
build_fighter("fighter_heavy.glb",     (0.50, 0.20, 0.66), heavy=True,  commander=False)  # Royal Purple
build_fighter("fighter_sniper.glb",    (0.88, 0.46, 0.12), heavy=False, commander=False)  # Burnt Orange / Ochre
build_fighter("fighter_commander.glb", (0.78, 0.15, 0.13), heavy=False, commander=True)   # Crimson Red + Gold Trim
print("Exported 4 concept-art fighter GLBs!")
