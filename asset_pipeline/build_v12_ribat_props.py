import sys, os, math
import bpy

sys.path.insert(0, "/workspace/ribat-raze/asset_pipeline")
from blender_utils import (
    reset_scene, set_smooth, add_bevel, box_uv_project,
    make_pbr_mat, make_textured_mat, assign_mat, join_objects, export_glb, MODEL_DIR
)

def make_mats():
    return {
        "mudbrick": make_textured_mat("MatMudbrick", "mudbrick", metallic=0.0, normal_strength=1.5),
        "adobe":    make_textured_mat("MatAdobe", "adobe", metallic=0.0, normal_strength=1.1),
        "wood":     make_textured_mat("MatWood", "wood", metallic=0.0, normal_strength=1.4),
        "banner":   make_textured_mat("MatBanner", "banner_skull", metallic=0.0, normal_strength=0.9),
        "iron":     make_pbr_mat("MatIron", (0.14, 0.15, 0.17, 1.0), metallic=0.82, roughness=0.45),
        "burlap":   make_pbr_mat("MatBurlap", (0.76, 0.62, 0.42, 1.0), metallic=0.0, roughness=0.92),
        "agave":    make_pbr_mat("MatAgave", (0.24, 0.46, 0.20, 1.0), metallic=0.0, roughness=0.72),
        "clay":     make_pbr_mat("MatClay", (0.68, 0.34, 0.20, 1.0), metallic=0.0, roughness=0.78),
        "rock":     make_pbr_mat("MatRock", (0.58, 0.42, 0.25, 1.0), metallic=0.0, roughness=0.92),
    }

def finalize_and_export(parts, filename):
    obj = join_objects(parts, filename.replace(".glb", ""))
    box_uv_project(obj, scale=1.0)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    export_glb(os.path.join(MODEL_DIR, filename), selected_only=True, export_animations=False)

# 1. mudbrick_merlon.glb (crenellated mudbrick battlement parapet)
reset_scene(); mats = make_mats(); parts = []
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, -0.22))
base = bpy.context.active_object; base.scale = (1.0, 0.55, 0.54); add_bevel(base, 0.03, 2); assign_mat(base, mats["mudbrick"]); parts.append(base)
for mx in (-0.34, 0.0, 0.34):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(mx, 0, 0.24))
    m = bpy.context.active_object; m.scale = (0.22, 0.52, 0.42); add_bevel(m, 0.03, 2); assign_mat(m, mats["mudbrick"]); parts.append(m)
finalize_and_export(parts, "mudbrick_merlon.glb")

# 2. timber_kneebrace.glb (sturdy dark-wood vertical post + diagonal knee-brace supports / & \)
reset_scene(); mats = make_mats(); parts = []
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0))
post = bpy.context.active_object; post.scale = (0.24, 0.24, 1.0); add_bevel(post, 0.02, 1); assign_mat(post, mats["wood"]); parts.append(post)
for side in (-1, 1):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side*0.26, 0, 0.24))
    br = bpy.context.active_object; br.scale = (0.14, 0.16, 0.62); br.rotation_euler.y = math.radians(side * 42)
    add_bevel(br, 0.015, 1); assign_mat(br, mats["wood"]); parts.append(br)
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.44))
cap = bpy.context.active_object; cap.scale = (0.96, 0.28, 0.14); add_bevel(cap, 0.02, 1); assign_mat(cap, mats["wood"]); parts.append(cap)
finalize_and_export(parts, "timber_kneebrace.glb")

# 3. timber_railing.glb (wooden handrail & fence posts for upper walkways)
reset_scene(); mats = make_mats(); parts = []
for px in (-0.44, 0.0, 0.44):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, 0, 0))
    p = bpy.context.active_object; p.scale = (0.10, 0.10, 0.96); add_bevel(p, 0.015, 1); assign_mat(p, mats["wood"]); parts.append(p)
for rz in (0.36, -0.04):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, rz))
    r = bpy.context.active_object; r.scale = (1.0, 0.11, 0.11); add_bevel(r, 0.015, 1); assign_mat(r, mats["wood"]); parts.append(r)
finalize_and_export(parts, "timber_railing.glb")

# 4. wooden_ladder.glb (rustic timber ladder)
reset_scene(); mats = make_mats(); parts = []
for rx in (-0.28, 0.28):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(rx, 0, 0))
    rail = bpy.context.active_object; rail.scale = (0.09, 0.11, 1.0); add_bevel(rail, 0.015, 1); assign_mat(rail, mats["wood"]); parts.append(rail)
for i in range(6):
    rz = -0.40 + i * 0.16
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.036, depth=0.58, location=(0, 0, rz))
    rung = bpy.context.active_object; rung.rotation_euler.y = math.radians(90); assign_mat(rung, mats["wood"]); parts.append(rung)
finalize_and_export(parts, "wooden_ladder.glb")

# 5. sandbag_wall.glb (stacked tan burlap sandbag barricade)
reset_scene(); mats = make_mats(); parts = []
for row in range(3):
    rz = -0.32 + row * 0.31
    cnt = 3 if row % 2 == 0 else 2
    for c in range(cnt):
        cx = (c - (cnt - 1) * 0.5) * 0.34
        bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.19, location=(cx, 0, rz))
        bag = bpy.context.active_object; bag.scale = (1.05, 0.82, 0.82); set_smooth(bag, 60); assign_mat(bag, mats["burlap"]); parts.append(bag)
finalize_and_export(parts, "sandbag_wall.glb")

# 6. supply_crate.glb (wooden crate with framed edges & diagonal plank)
reset_scene(); mats = make_mats(); parts = []
bpy.ops.mesh.primitive_cube_add(size=0.92, location=(0, 0, 0))
box = bpy.context.active_object; add_bevel(box, 0.03, 1); assign_mat(box, mats["wood"]); parts.append(box)
for sy in (-0.47, 0.47):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, sy, 0))
    diag = bpy.context.active_object; diag.scale = (0.98, 0.06, 0.14); diag.rotation_euler.y = math.radians(45)
    assign_mat(diag, mats["wood"]); parts.append(diag)
finalize_and_export(parts, "supply_crate.glb")

# 7. wood_barrel.glb (wooden barrel with dark iron bands)
reset_scene(); mats = make_mats(); parts = []
bpy.ops.mesh.primitive_cylinder_add(vertices=18, radius=0.40, depth=0.96, location=(0, 0, 0))
bar = bpy.context.active_object; set_smooth(bar, 50); assign_mat(bar, mats["wood"]); parts.append(bar)
for bz in (-0.30, 0.0, 0.30):
    bpy.ops.mesh.primitive_torus_add(major_radius=0.405, minor_radius=0.028, location=(0, 0, bz))
    band = bpy.context.active_object; assign_mat(band, mats["iron"]); parts.append(band)
finalize_and_export(parts, "wood_barrel.glb")

# 8. desert_agave.glb (spiky green desert agave tuft + terracotta clay pot + rocks)
reset_scene(); mats = make_mats(); parts = []
for i in range(9):
    ang = i * (2.0 * math.pi / 9.0)
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.09, radius2=0.01, depth=0.58, location=(math.cos(ang)*0.16, math.sin(ang)*0.16, 0.24))
    lf = bpy.context.active_object
    lf.rotation_euler = (math.sin(ang)*0.55, -math.cos(ang)*0.55, ang)
    assign_mat(lf, mats["agave"]); parts.append(lf)
# Terracotta clay pot beside agave
bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.22, location=(0.46, 0.08, 0.20))
pot = bpy.context.active_object; pot.scale = (1.0, 1.0, 1.15); set_smooth(pot, 60); assign_mat(pot, mats["clay"]); parts.append(pot)
bpy.ops.mesh.primitive_torus_add(major_radius=0.14, minor_radius=0.035, location=(0.46, 0.08, 0.42))
rim = bpy.context.active_object; assign_mat(rim, mats["clay"]); parts.append(rim)
finalize_and_export(parts, "desert_agave.glb")

# Refresh block_mudbrick, block_adobe, slab_mudbrick, beam_wood, banner_skull with the upgraded PBR textures!
for fname, mkey, sz in [
    ("block_mudbrick.glb", "mudbrick", (0.98, 0.98, 0.98)),
    ("block_adobe.glb",    "adobe",    (0.98, 0.98, 0.98)),
    ("slab_mudbrick.glb",  "mudbrick", (1.00, 1.00, 0.96)),
    ("beam_wood.glb",      "wood",     (1.00, 0.96, 0.96)),
]:
    reset_scene(); mats = make_mats(); parts = []
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0))
    c = bpy.context.active_object; c.scale = sz; add_bevel(c, 0.04, 2); assign_mat(c, mats[mkey]); parts.append(c)
    finalize_and_export(parts, fname)

# Refresh banner_skull.glb with the new vibrant crimson skull emblem
reset_scene(); mats = make_mats(); parts = []
bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.035, depth=0.96, location=(0, 0, 0.48))
rod = bpy.context.active_object; rod.rotation_euler.y = math.radians(90); assign_mat(rod, mats["wood"]); parts.append(rod)
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.0))
cloth = bpy.context.active_object; cloth.scale = (0.82, 0.04, 0.94); assign_mat(cloth, mats["banner"]); parts.append(cloth)
finalize_and_export(parts, "banner_skull.glb")

print("Exported all 8 new concept-art prop GLBs + refreshed core blocks!")
