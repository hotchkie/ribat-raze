#!/usr/bin/env python3
"""Build weathered hand-crafted ribat masonry, props & sculpted desert vista scenery GLBs for v0.13.0."""
import sys, os, math, random
import bpy
import bmesh
from mathutils import Vector, Euler, noise

sys.path.insert(0, "/workspace/ribat-raze/asset_pipeline")
from blender_utils import (
    reset_scene, set_smooth, add_bevel, box_uv_project,
    make_pbr_mat, make_textured_mat, assign_mat, join_objects, export_glb, MODEL_DIR
)

def smooth_all(obj):
    if obj.type != "MESH":
        return
    for p in obj.data.polygons:
        p.use_smooth = True

def apply_mods(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    for m in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)

def displace_organic(obj, amp=0.015, freq=4.5, seed=0):
    mesh = obj.data
    off = Vector((seed * 13.7, seed * 7.3, seed * 19.1))
    for v in mesh.vertices:
        p = v.co * freq + off
        n = noise.noise_vector(p)
        v.co += n * amp
    mesh.update()

def make_mats():
    return {
        "mudbrick":  make_textured_mat("MatMudbrick", "mudbrick", metallic=0.0, normal_strength=1.45),
        "adobe":     make_textured_mat("MatAdobe", "adobe", metallic=0.0, normal_strength=1.25),
        "wood":      make_textured_mat("MatWood", "wood", metallic=0.0, normal_strength=1.45),
        "banner":    make_textured_mat("MatBanner", "banner_skull", metallic=0.0, normal_strength=1.0),
        "burlap":    make_textured_mat("MatBurlap", "burlap", metallic=0.0, normal_strength=1.2),
        "sand":      make_textured_mat("MatSand", "desert_sand", metallic=0.0, normal_strength=0.9),
        "sandstone": make_textured_mat("MatSandstone", "sandstone_mesa", metallic=0.0, normal_strength=1.5),
        "iron":      make_pbr_mat("MatIron", (0.14, 0.15, 0.17, 1.0), metallic=0.82, roughness=0.40),
        "rope":      make_pbr_mat("MatRope", (0.64, 0.50, 0.30, 1.0), metallic=0.0, roughness=0.92),
        "agave":     make_pbr_mat("MatAgave", (0.24, 0.50, 0.22, 1.0), metallic=0.0, roughness=0.66),
        "agave_tip": make_pbr_mat("MatAgaveTip", (0.34, 0.60, 0.26, 1.0), metallic=0.0, roughness=0.62),
        "clay":      make_pbr_mat("MatClay", (0.72, 0.36, 0.20, 1.0), metallic=0.0, roughness=0.72),
        "palm_bark": make_pbr_mat("MatPalmBark", (0.42, 0.28, 0.16, 1.0), metallic=0.0, roughness=0.88),
        "palm_leaf": make_pbr_mat("MatPalmLeaf", (0.25, 0.52, 0.20, 1.0), metallic=0.0, roughness=0.65),
        "cloud":     make_pbr_mat("MatCloud", (0.99, 0.98, 0.95, 1.0), metallic=0.0, roughness=0.95),
    }

def finalize_and_export(parts, filename, uv_scale=1.0, skip_uv=False):
    obj = join_objects(parts, filename.replace(".glb", ""))
    if not skip_uv:
        box_uv_project(obj, scale=uv_scale)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    export_glb(os.path.join(MODEL_DIR, filename), selected_only=True, export_animations=False)

# ═════════════════════════════════════════════════════════════════════════════
# PART A: WEATHERED HAND-CRAFTED RIBAT MASONRY & PROPS
# ═════════════════════════════════════════════════════════════════════════════

# 1. block_mudbrick.glb — Solid core + protruding staggered 3D sculpted bricks + chipped corners!
reset_scene(); mats = make_mats(); parts = []
rng = random.Random(101)
bpy.ops.mesh.primitive_cube_add(size=0.94, location=(0, 0, 0))
core = bpy.context.active_object
add_bevel(core, 0.035, 2); apply_mods(core)
assign_mat(core, mats["mudbrick"]); parts.append(core)

# Staggered 3D bricks along front/back & left/right faces
rows = 4
for r in range(rows):
    z = -0.36 + r * 0.24
    stagger = 0.15 if (r % 2 == 1) else 0.0
    for c in range(3):
        bx = -0.32 + c * 0.32 + (stagger if c < 2 else -0.14)
        bx = max(-0.37, min(0.37, bx))
        bw = rng.uniform(0.24, 0.30)
        bh = rng.uniform(0.18, 0.21)
        for sy in (-0.47, 0.47):
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(bx, sy + rng.uniform(-0.015, 0.015), z))
            b = bpy.context.active_object
            b.scale = (bw, 0.08, bh)
            b.rotation_euler = (rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03))
            bpy.ops.object.transform_apply(scale=True)
            add_bevel(b, 0.022, 1); apply_mods(b)
            displace_organic(b, amp=0.008, freq=6.0, seed=r*10+c)
            smooth_all(b); assign_mat(b, mats["mudbrick"]); parts.append(b)
    # Side bricks
    for sx in (-0.47, 0.47):
        for sc in (-0.24, 0.24):
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, sc + (0.08 if r%2 else -0.08), z))
            b = bpy.context.active_object
            b.scale = (0.08, 0.34, 0.19)
            bpy.ops.object.transform_apply(scale=True)
            add_bevel(b, 0.02, 1); apply_mods(b)
            smooth_all(b); assign_mat(b, mats["mudbrick"]); parts.append(b)
finalize_and_export(parts, "block_mudbrick.glb", uv_scale=0.95)

# 2. block_adobe.glb — Organically sculpted hand-troweled adobe block with exposed corner bricks
reset_scene(); mats = make_mats(); parts = []
bpy.ops.mesh.primitive_cube_add(size=0.98, location=(0, 0, 0))
ad = bpy.context.active_object
sub = ad.modifiers.new("Sub", "SUBSURF"); sub.subdivision_type = "SIMPLE"; sub.levels = 2
apply_mods(ad)
add_bevel(ad, 0.045, 2); apply_mods(ad)
displace_organic(ad, amp=0.018, freq=3.2, seed=202)
smooth_all(ad); assign_mat(ad, mats["adobe"]); parts.append(ad)
# A few exposed terracotta mudbricks peeking out of eroded corners
for pos in [(-0.42, -0.45, -0.32), (0.40, -0.45, 0.28), (-0.38, 0.45, 0.22)]:
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=pos)
    eb = bpy.context.active_object; eb.scale = (0.24, 0.10, 0.16)
    bpy.ops.object.transform_apply(scale=True)
    add_bevel(eb, 0.02, 1); apply_mods(eb)
    smooth_all(eb); assign_mat(eb, mats["mudbrick"]); parts.append(eb)
finalize_and_export(parts, "block_adobe.glb", uv_scale=0.9)

# 3. slab_mudbrick.glb — Timber-joist & weathered mudbrick floor deck (matches concept art!)
reset_scene(); mats = make_mats(); parts = []
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.06))
top = bpy.context.active_object; top.scale = (1.0, 0.96, 0.84)
bpy.ops.object.transform_apply(scale=True)
add_bevel(top, 0.04, 2); apply_mods(top)
displace_organic(top, amp=0.012, freq=4.0, seed=303)
smooth_all(top); assign_mat(top, mats["mudbrick"]); parts.append(top)
# Dark timber plank edge fascia + protruding joist ends
for sy in (-0.49, 0.49):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, sy, -0.26))
    fascia = bpy.context.active_object; fascia.scale = (1.02, 0.07, 0.36)
    bpy.ops.object.transform_apply(scale=True)
    add_bevel(fascia, 0.015, 1); apply_mods(fascia)
    assign_mat(fascia, mats["wood"]); parts.append(fascia)
for jx in (-0.40, -0.20, 0.0, 0.20, 0.40):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(jx, 0, -0.26))
    joist = bpy.context.active_object; joist.scale = (0.08, 1.10, 0.28)
    bpy.ops.object.transform_apply(scale=True)
    add_bevel(joist, 0.015, 1); apply_mods(joist)
    assign_mat(joist, mats["wood"]); parts.append(joist)
finalize_and_export(parts, "slab_mudbrick.glb", uv_scale=1.1)

# 4. mudbrick_merlon.glb — Rugged chipped crenellated parapet built from individual mudbricks
reset_scene(); mats = make_mats(); parts = []
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, -0.22))
base = bpy.context.active_object; base.scale = (1.0, 0.56, 0.52)
bpy.ops.object.transform_apply(scale=True)
add_bevel(base, 0.035, 2); apply_mods(base)
displace_organic(base, amp=0.012, freq=4.5, seed=401)
smooth_all(base); assign_mat(base, mats["mudbrick"]); parts.append(base)
for idx, mx in enumerate((-0.34, 0.0, 0.34)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(mx, 0, 0.24))
    m = bpy.context.active_object; m.scale = (0.23, 0.52, 0.44)
    bpy.ops.object.transform_apply(scale=True)
    add_bevel(m, 0.032, 2); apply_mods(m)
    displace_organic(m, amp=0.014, freq=5.5, seed=410+idx)
    smooth_all(m); assign_mat(m, mats["mudbrick"]); parts.append(m)
finalize_and_export(parts, "mudbrick_merlon.glb", uv_scale=1.0)

# 5. beam_wood.glb — Hand-hewn timber beam with iron end straps
reset_scene(); mats = make_mats(); parts = []
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0))
bm = bpy.context.active_object; bm.scale = (1.0, 0.94, 0.94)
bpy.ops.object.transform_apply(scale=True)
add_bevel(bm, 0.045, 2); apply_mods(bm)
displace_organic(bm, amp=0.012, freq=4.0, seed=501)
smooth_all(bm); assign_mat(bm, mats["wood"]); parts.append(bm)
for ex in (-0.42, 0.42):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(ex, 0, 0))
    band = bpy.context.active_object; band.scale = (0.06, 0.98, 0.98)
    bpy.ops.object.transform_apply(scale=True)
    add_bevel(band, 0.01, 1); apply_mods(band)
    assign_mat(band, mats["iron"]); parts.append(band)
finalize_and_export(parts, "beam_wood.glb", uv_scale=1.0)

# 6. timber_kneebrace.glb — Hand-hewn vertical post + diagonal braces + rope/iron lashings
reset_scene(); mats = make_mats(); parts = []
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0))
post = bpy.context.active_object; post.scale = (0.24, 0.24, 1.0)
bpy.ops.object.transform_apply(scale=True); add_bevel(post, 0.025, 2); apply_mods(post)
displace_organic(post, amp=0.008, freq=5.0, seed=601)
smooth_all(post); assign_mat(post, mats["wood"]); parts.append(post)
for side in (-1, 1):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side*0.26, 0, 0.22))
    br = bpy.context.active_object; br.scale = (0.14, 0.16, 0.64); br.rotation_euler.y = math.radians(side * 42)
    bpy.ops.object.transform_apply(scale=True); add_bevel(br, 0.018, 2); apply_mods(br)
    smooth_all(br); assign_mat(br, mats["wood"]); parts.append(br)
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.44))
cap = bpy.context.active_object; cap.scale = (0.98, 0.28, 0.14)
bpy.ops.object.transform_apply(scale=True); add_bevel(cap, 0.02, 2); apply_mods(cap)
smooth_all(cap); assign_mat(cap, mats["wood"]); parts.append(cap)
# Iron bracket collar at top joint
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.36))
col = bpy.context.active_object; col.scale = (0.28, 0.28, 0.08)
bpy.ops.object.transform_apply(scale=True); add_bevel(col, 0.01, 1); apply_mods(col)
assign_mat(col, mats["iron"]); parts.append(col)
finalize_and_export(parts, "timber_kneebrace.glb", uv_scale=1.2)

# 7. timber_railing.glb — Rustic wooden handrail & posts with lashed joints
reset_scene(); mats = make_mats(); parts = []
for px in (-0.44, 0.0, 0.44):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, 0, 0))
    p = bpy.context.active_object; p.scale = (0.11, 0.11, 0.96)
    bpy.ops.object.transform_apply(scale=True); add_bevel(p, 0.018, 2); apply_mods(p)
    smooth_all(p); assign_mat(p, mats["wood"]); parts.append(p)
for rz in (0.36, -0.04):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, rz))
    r = bpy.context.active_object; r.scale = (1.0, 0.12, 0.11)
    bpy.ops.object.transform_apply(scale=True); add_bevel(r, 0.018, 2); apply_mods(r)
    smooth_all(r); assign_mat(r, mats["wood"]); parts.append(r)
    for px in (-0.44, 0.0, 0.44):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.072, minor_radius=0.016, location=(px, 0, rz))
        lp = bpy.context.active_object; lp.rotation_euler.x = math.radians(45)
        smooth_all(lp); assign_mat(lp, mats["rope"]); parts.append(lp)
finalize_and_export(parts, "timber_railing.glb", uv_scale=1.2)

# 8. wooden_ladder.glb — Rustic hand-hewn ladder with rounded rungs & rope lashings
reset_scene(); mats = make_mats(); parts = []
for rx in (-0.28, 0.28):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(rx, 0, 0))
    rail = bpy.context.active_object; rail.scale = (0.095, 0.115, 1.0)
    bpy.ops.object.transform_apply(scale=True); add_bevel(rail, 0.02, 2); apply_mods(rail)
    smooth_all(rail); assign_mat(rail, mats["wood"]); parts.append(rail)
for i in range(6):
    rz = -0.40 + i * 0.16
    bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.038, depth=0.60, location=(0, 0, rz))
    rung = bpy.context.active_object; rung.rotation_euler.y = math.radians(90)
    smooth_all(rung); assign_mat(rung, mats["wood"]); parts.append(rung)
    for rx in (-0.28, 0.28):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.056, minor_radius=0.014, location=(rx, 0, rz))
        rp = bpy.context.active_object; rp.rotation_euler.y = math.radians(45)
        smooth_all(rp); assign_mat(rp, mats["rope"]); parts.append(rp)
finalize_and_export(parts, "wooden_ladder.glb", uv_scale=1.3)

# 9. sandbag_wall.glb — Plump, creased, organically sagged stacked burlap sandbags!
reset_scene(); mats = make_mats(); parts = []
for row in range(3):
    rz = -0.32 + row * 0.30
    cnt = 3 if row % 2 == 0 else 2
    for c in range(cnt):
        cx = (c - (cnt - 1) * 0.5) * 0.34
        bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=14, radius=0.20, location=(cx, 0, rz))
        bag = bpy.context.active_object
        bag.scale = (1.12, 0.88, 0.78)
        bpy.ops.object.transform_apply(scale=True)
        # Flatten bottom, pinch ends, add organic cloth creases
        for v in bag.data.vertices:
            lx = v.co.x - cx
            lz = v.co.z - rz
            # Sag slightly downward & flatten bottom
            if lz < -0.09:
                v.co.z = rz - 0.09 + (lz + 0.09) * 0.35
            # Pinch left/right stitched seams
            end_factor = min(1.0, abs(lx) / 0.20)
            v.co.z -= end_factor * end_factor * 0.025
            # Subtle burlap creases
            v.co += Vector((0, math.sin(lx * 28.0 + row) * 0.008, math.cos(lx * 22.0 + c) * 0.006))
        bag.data.update()
        smooth_all(bag); assign_mat(bag, mats["burlap"]); parts.append(bag)
finalize_and_export(parts, "sandbag_wall.glb", uv_scale=1.8)

# 10. supply_crate.glb — Framed wooden crate with recessed panels, diagonal plank & iron corners
reset_scene(); mats = make_mats(); parts = []
bpy.ops.mesh.primitive_cube_add(size=0.86, location=(0, 0, 0))
inner = bpy.context.active_object; add_bevel(inner, 0.02, 1); apply_mods(inner)
assign_mat(inner, mats["wood"]); parts.append(inner)
# Outer frame rails on all 12 edges
for sx in (-0.45, 0.45):
    for sy in (-0.45, 0.45):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, sy, 0))
        p = bpy.context.active_object; p.scale = (0.10, 0.10, 0.98)
        bpy.ops.object.transform_apply(scale=True); add_bevel(p, 0.015, 1); apply_mods(p)
        assign_mat(p, mats["wood"]); parts.append(p)
for sz in (-0.45, 0.45):
    for sy in (-0.45, 0.45):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, sy, sz))
        p = bpy.context.active_object; p.scale = (0.98, 0.10, 0.10)
        bpy.ops.object.transform_apply(scale=True); add_bevel(p, 0.015, 1); apply_mods(p)
        assign_mat(p, mats["wood"]); parts.append(p)
    for sx in (-0.45, 0.45):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, 0, sz))
        p = bpy.context.active_object; p.scale = (0.10, 0.98, 0.10)
        bpy.ops.object.transform_apply(scale=True); add_bevel(p, 0.015, 1); apply_mods(p)
        assign_mat(p, mats["wood"]); parts.append(p)
for sy in (-0.45, 0.45):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, sy, 0))
    diag = bpy.context.active_object; diag.scale = (0.94, 0.07, 0.13); diag.rotation_euler.y = math.radians(45)
    bpy.ops.object.transform_apply(scale=True); add_bevel(diag, 0.012, 1); apply_mods(diag)
    assign_mat(diag, mats["wood"]); parts.append(diag)
# Iron corner brackets
for sx in (-0.47, 0.47):
    for sy in (-0.47, 0.47):
        for sz in (-0.47, 0.47):
            bpy.ops.mesh.primitive_cube_add(size=0.11, location=(sx, sy, sz))
            ic = bpy.context.active_object; add_bevel(ic, 0.01, 1); apply_mods(ic)
            assign_mat(ic, mats["iron"]); parts.append(ic)
finalize_and_export(parts, "supply_crate.glb", uv_scale=1.1)

# 11. wood_barrel.glb — Curved oak barrel with iron hoops
reset_scene(); mats = make_mats(); parts = []
mesh = bpy.data.meshes.new("BarrelBody")
obj = bpy.data.objects.new("BarrelBody", mesh)
bpy.context.collection.objects.link(obj)
bm = bmesh.new()
segs = 20
rings = [(-0.48, 0.34), (-0.30, 0.41), (0.0, 0.44), (0.30, 0.41), (0.48, 0.34)]
rv = []
for z, r in rings:
    rv.append([bm.verts.new((math.cos(i/segs*math.tau)*r, math.sin(i/segs*math.tau)*r, z)) for i in range(segs)])
for ri in range(len(rv)-1):
    for i in range(segs):
        ni = (i+1)%segs
        bm.faces.new((rv[ri][i], rv[ri][ni], rv[ri+1][ni], rv[ri+1][i]))
bm.faces.new(list(reversed(rv[0]))); bm.faces.new(rv[-1])
bm.normal_update(); bm.to_mesh(mesh); bm.free()
smooth_all(obj); assign_mat(obj, mats["wood"]); parts.append(obj)
for hz, hr in [(-0.34, 0.405), (0.0, 0.448), (0.34, 0.405)]:
    bpy.ops.mesh.primitive_torus_add(major_radius=hr, minor_radius=0.022, location=(0, 0, hz))
    hoop = bpy.context.active_object; smooth_all(hoop); assign_mat(hoop, mats["iron"]); parts.append(hoop)
finalize_and_export(parts, "wood_barrel.glb", uv_scale=1.2)

# 12. banner_skull.glb — Wind-billowed crimson cloth banner with swallowtail notch & crisp UV skull!
reset_scene(); mats = make_mats(); parts = []
bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.045, depth=1.18, location=(0, 0, 0.50))
rod = bpy.context.active_object; rod.rotation_euler.y = math.radians(90)
smooth_all(rod); assign_mat(rod, mats["wood"]); box_uv_project(rod, scale=1.5); parts.append(rod)

# Cloth mesh with planar UVs + gentle wind wave + pointed/notched bottom edge
cmesh = bpy.data.meshes.new("BannerCloth")
cobj = bpy.data.objects.new("BannerCloth", cmesh)
bpy.context.collection.objects.link(cobj)
bm = bmesh.new()
nx, nz = 10, 14
grid = []
for iz in range(nz + 1):
    v_frac = iz / nz  # 0 at top, 1 at bottom
    row = []
    for ix in range(nx + 1):
        u_frac = ix / nx  # 0 left, 1 right
        x = (u_frac - 0.5) * 0.96
        # Pointed pennant / notched bottom edge like concept art!
        notch = (1.0 - abs(u_frac - 0.5) * 2.0) * 0.16 if v_frac > 0.78 else 0.0
        z = 0.48 - v_frac * 1.02 - notch * ((v_frac - 0.78) / 0.22 if v_frac > 0.78 else 0.0)
        y = math.sin(v_frac * math.pi * 1.6) * 0.045 * v_frac + math.cos(u_frac * math.pi * 2.0) * 0.015 * v_frac
        row.append(bm.verts.new((x, y, z)))
    grid.append(row)
uv_layer = bm.loops.layers.uv.new("UVMap")
for iz in range(nz):
    for ix in range(nx):
        f = bm.faces.new((grid[iz][ix], grid[iz][ix+1], grid[iz+1][ix+1], grid[iz+1][ix]))
        for loop in f.loops:
            co = loop.vert.co
            u = (co.x / 0.96) + 0.5
            v = 1.0 - ((0.48 - co.z) / 1.16)
            loop[uv_layer].uv = (max(0.01, min(0.99, u)), max(0.01, min(0.99, v)))
bm.normal_update(); bm.to_mesh(cmesh); bm.free()
solid = cobj.modifiers.new("Solid", "SOLIDIFY"); solid.thickness = 0.025
apply_mods(cobj)
smooth_all(cobj); assign_mat(cobj, mats["banner"]); parts.append(cobj)
finalize_and_export(parts, "banner_skull.glb", skip_uv=True)

# 13. desert_agave.glb — Lush curved sculpted fleshy agave rosette + companion terracotta clay pot
reset_scene(); mats = make_mats(); parts = []
for tier, (cnt, tilt, length, width) in enumerate([(8, 52, 0.78, 0.14), (7, 30, 0.65, 0.12), (5, 14, 0.48, 0.10)]):
    for i in range(cnt):
        ang = (i / cnt) * math.tau + tier * 0.42
        lmesh = bpy.data.meshes.new(f"AgaveLeaf_{tier}_{i}")
        lobj = bpy.data.objects.new(f"AgaveLeaf_{tier}_{i}", lmesh)
        bpy.context.collection.objects.link(lobj)
        bm = bmesh.new()
        steps = 6
        prev = None
        for s in range(steps + 1):
            t = s / steps
            r_out = t * length * math.sin(math.radians(tilt + t * 22))
            z_up = t * length * math.cos(math.radians(tilt + t * 22))
            w = width * math.sin(t * math.pi * 0.85 + 0.15) * (1.0 - t * 0.85)
            th = 0.032 * (1.0 - t * 0.85)
            dir_v = Vector((math.cos(ang), math.sin(ang), 0))
            perp = Vector((-math.sin(ang), math.cos(ang), 0))
            c_pos = dir_v * r_out + Vector((0, 0, z_up + 0.05))
            v_l = bm.verts.new(c_pos - perp * w)
            v_t = bm.verts.new(c_pos + Vector((0, 0, th)))
            v_r = bm.verts.new(c_pos + perp * w)
            v_b = bm.verts.new(c_pos - Vector((0, 0, th * 0.6)))
            cur = [v_l, v_t, v_r, v_b]
            if prev is not None:
                for k in range(4):
                    nk = (k + 1) % 4
                    bm.faces.new((prev[k], prev[nk], cur[nk], cur[k]))
            prev = cur
        bm.normal_update(); bm.to_mesh(lmesh); bm.free()
        smooth_all(lobj); assign_mat(lobj, mats["agave"] if tier < 2 else mats["agave_tip"]); parts.append(lobj)
# Companion clay terracotta pot nestled beside the agave
pmesh = bpy.data.meshes.new("ClayPot")
pobj = bpy.data.objects.new("ClayPot", pmesh)
bpy.context.collection.objects.link(pobj)
bm = bmesh.new()
segs = 16
pot_r = [(0.0, 0.16), (0.12, 0.24), (0.28, 0.26), (0.40, 0.17), (0.48, 0.20), (0.52, 0.19)]
prv = []
for pz, pr in pot_r:
    prv.append([bm.verts.new((0.55 + math.cos(i/segs*math.tau)*pr, 0.15 + math.sin(i/segs*math.tau)*pr, pz)) for i in range(segs)])
for ri in range(len(prv)-1):
    for i in range(segs):
        ni = (i+1)%segs
        bm.faces.new((prv[ri][i], prv[ri][ni], prv[ri+1][ni], prv[ri+1][i]))
bm.faces.new(list(reversed(prv[0])))
bm.normal_update(); bm.to_mesh(pmesh); bm.free()
smooth_all(pobj); assign_mat(pobj, mats["clay"]); parts.append(pobj)
finalize_and_export(parts, "desert_agave.glb", uv_scale=1.5)


# ═════════════════════════════════════════════════════════════════════════════
# PART B: SCULPTED DESERT VISTA SCENERY (NO CONES, NO CHESSBOARD!)
# ═════════════════════════════════════════════════════════════════════════════

# 14. desert_mesa_range.glb — Dramatic jagged erosion-carved sandstone canyon mountain range!
def build_mesa_range(filename, seed=1, peak_specs=None, span_x=36.0, span_y=18.0):
    reset_scene(); mats = make_mats()
    mesh = bpy.data.meshes.new("MesaRange")
    obj = bpy.data.objects.new("MesaRange", mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    nx, ny = 64, 32
    grid = []
    for iy in range(ny + 1):
        row = []
        v_y = (iy / ny - 0.5) * span_y
        for ix in range(nx + 1):
            v_x = (ix / nx - 0.5) * span_x
            # Accumulate jagged multi-peak sandstone ridges & stepped strata!
            h = 0.0
            for px, py, rad_x, rad_y, max_h, flat_top in peak_specs:
                dx = (v_x - px) / rad_x
                dy = (v_y - py) / rad_y
                d2 = dx * dx + dy * dy
                if d2 < 2.2:
                    falloff = math.exp(-d2 * 1.45)
                    # Add jagged ridged multifractal noise
                    n1 = abs(noise.noise(Vector((v_x * 0.16 + seed*5, v_y * 0.16, 1.3))))
                    n2 = noise.noise(Vector((v_x * 0.42 + seed*9, v_y * 0.42, 3.7))) * 0.5 + 0.5
                    ridge = (1.0 - n1) * 0.72 + n2 * 0.28
                    pk_h = max_h * falloff * (0.55 + 0.70 * ridge)
                    if flat_top:
                        pk_h = min(pk_h, max_h * 0.78 + n2 * 1.1)
                    h = max(h, pk_h)
            # Stepped horizontal sandstone strata terraces (subtle stair-stepping on cliffs)
            if h > 0.8:
                strata = math.sin(h * 1.45) * 0.22
                h = max(0.0, h + strata)
            # Taper smoothly to 0 at edges
            ex = max(0.0, 1.0 - abs(v_x) / (span_x * 0.5))
            ey = max(0.0, 1.0 - abs(v_y) / (span_y * 0.5))
            edge_fade = min(1.0, min(ex, ey) * 4.5)
            h *= edge_fade
            row.append(bm.verts.new((v_x, v_y, h - 0.3)))
        grid.append(row)
    for iy in range(ny):
        for ix in range(nx):
            bm.faces.new((grid[iy][ix], grid[iy][ix+1], grid[iy+1][ix+1], grid[iy+1][ix]))
    bm.normal_update(); bm.to_mesh(mesh); bm.free()
    smooth_all(obj)
    assign_mat(obj, mats["sandstone"])
    box_uv_project(obj, scale=0.11)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    export_glb(os.path.join(MODEL_DIR, filename), selected_only=True, export_animations=False)

build_mesa_range("desert_mesa_range.glb", seed=11, peak_specs=[
    (-9.0,  1.0, 6.5, 5.5, 11.5, False),
    (-2.0, -0.5, 7.0, 6.0, 16.5, False),
    ( 5.5,  0.8, 6.5, 5.5, 19.5, False),
    (11.5, -0.6, 5.8, 5.0, 13.5, True),
])

build_mesa_range("desert_mesa_left.glb", seed=27, peak_specs=[
    (-10.0,  0.5, 7.5, 6.0, 13.0, True),
    ( -1.5, -0.5, 8.0, 6.0, 15.5, False),
    (  7.5,  1.0, 6.8, 5.5, 10.5, True),
])

# 15. desert_dune_ridge.glb — Sweeping S-curved golden sand dune with crisp wind crestline!
reset_scene(); mats = make_mats()
dmesh = bpy.data.meshes.new("DuneRidge")
dobj = bpy.data.objects.new("DuneRidge", dmesh)
bpy.context.collection.objects.link(dobj)
bm = bmesh.new()
nx, ny = 56, 24
span_x, span_y = 48.0, 18.0
grid = []
for iy in range(ny + 1):
    row = []
    v_y = (iy / ny - 0.5) * span_y
    for ix in range(nx + 1):
        v_x = (ix / nx - 0.5) * span_x
        # Sweeping S-curve crestline
        crest_y = math.sin(v_x * 0.11) * 3.2
        dy = v_y - crest_y
        # Asymmetric windward/leeward sand dune profile (sharper slipface on front!)
        if dy < 0:
            prof = math.exp(-(dy * dy) / 14.0)
        else:
            prof = math.exp(-(dy * dy) / 36.0)
        # Undulating height along X
        x_env = math.cos((v_x / (span_x * 0.5)) * math.pi * 0.5)
        x_env = max(0.0, x_env)
        h = (4.8 + 1.8 * math.sin(v_x * 0.16 + 0.8)) * prof * (x_env ** 0.75)
        row.append(bm.verts.new((v_x, v_y, h - 0.25)))
    grid.append(row)
for iy in range(ny):
    for ix in range(nx):
        bm.faces.new((grid[iy][ix], grid[iy][ix+1], grid[iy+1][ix+1], grid[iy+1][ix]))
bm.normal_update(); bm.to_mesh(dmesh); bm.free()
smooth_all(dobj); assign_mat(dobj, mats["sand"]); box_uv_project(dobj, scale=0.08)
bpy.ops.object.select_all(action="DESELECT"); dobj.select_set(True); bpy.context.view_layer.objects.active = dobj
export_glb(os.path.join(MODEL_DIR, "desert_dune_ridge.glb"), selected_only=True, export_animations=False)

# 16. desert_palm.glb — Stylized curved desert date palm with ringed trunk & 10 arching fronds!
reset_scene(); mats = make_mats(); parts = []
tmesh = bpy.data.meshes.new("PalmTrunk")
tobj = bpy.data.objects.new("PalmTrunk", tmesh)
bpy.context.collection.objects.link(tobj)
bm = bmesh.new()
segs = 12
steps = 16
prev_ring = None
top_pos = Vector((0, 0, 0))
for s in range(steps + 1):
    t = s / steps
    # Graceful curved trunk
    cx = math.sin(t * math.pi * 0.65) * 0.95
    cy = math.sin(t * math.pi * 0.45) * 0.35
    cz = t * 5.8
    top_pos = Vector((cx, cy, cz))
    # Ringed bark bulge every step
    r = (0.34 * (1.0 - t * 0.48)) * (1.0 + 0.12 * (s % 2))
    ring = [bm.verts.new((cx + math.cos(i/segs*math.tau)*r, cy + math.sin(i/segs*math.tau)*r, cz)) for i in range(segs)]
    if prev_ring is not None:
        for i in range(segs):
            ni = (i + 1) % segs
            bm.faces.new((prev_ring[i], prev_ring[ni], ring[ni], ring[i]))
    prev_ring = ring
bm.normal_update(); bm.to_mesh(tmesh); bm.free()
smooth_all(tobj); assign_mat(tobj, mats["palm_bark"]); parts.append(tobj)

# 10 Arching sculpted palm fronds!
for tier, (cnt, z_off, arch_len, droop) in enumerate([(6, 0.0, 2.75, 1.35), (4, 0.22, 2.15, 0.72)]):
    for i in range(cnt):
        ang = (i / cnt) * math.tau + tier * 0.55
        fmesh = bpy.data.meshes.new(f"Frond_{tier}_{i}")
        fobj = bpy.data.objects.new(f"Frond_{tier}_{i}", fmesh)
        bpy.context.collection.objects.link(fobj)
        bm = bmesh.new()
        dir_v = Vector((math.cos(ang), math.sin(ang), 0))
        perp = Vector((-math.sin(ang), math.cos(ang), 0))
        prev = None
        fsteps = 8
        for s in range(fsteps + 1):
            t = s / fsteps
            r_out = t * arch_len
            z_arch = z_off + math.sin(t * math.pi * 0.75) * 0.85 - (t * t) * droop
            w = 0.46 * math.sin(t * math.pi * 0.92 + 0.08) * (1.0 - t * 0.35)
            # V-shaped palm leaflet fold
            center = top_pos + dir_v * r_out + Vector((0, 0, z_arch))
            v_l = bm.verts.new(center - perp * w - Vector((0, 0, w * 0.35)))
            v_m = bm.verts.new(center + Vector((0, 0, 0.06)))
            v_r = bm.verts.new(center + perp * w - Vector((0, 0, w * 0.35)))
            cur = [v_l, v_m, v_r]
            if prev is not None:
                bm.faces.new((prev[0], prev[1], cur[1], cur[0]))
                bm.faces.new((prev[1], prev[2], cur[2], cur[1]))
            prev = cur
        bm.normal_update(); bm.to_mesh(fmesh); bm.free()
        solid = fobj.modifiers.new("Sol", "SOLIDIFY"); solid.thickness = 0.035
        apply_mods(fobj)
        smooth_all(fobj); assign_mat(fobj, mats["palm_leaf"]); parts.append(fobj)
finalize_and_export(parts, "desert_palm.glb", uv_scale=0.8)

# 17. desert_boulder.glb — Sculpted stratified sandstone boulder cluster
reset_scene(); mats = make_mats(); parts = []
for bi, (loc, sc, sd) in enumerate([
    ((0.0, 0.0, 0.32), (0.85, 0.68, 0.52), 701),
    ((0.68, 0.22, 0.20), (0.48, 0.42, 0.34), 702),
    ((-0.55, -0.25, 0.16), (0.42, 0.36, 0.26), 703),
]):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=1.0, location=loc)
    rk = bpy.context.active_object
    rk.scale = sc
    bpy.ops.object.transform_apply(scale=True)
    displace_organic(rk, amp=0.14, freq=1.9, seed=sd)
    # Flatten bottom slightly
    for v in rk.data.vertices:
        if v.co.z < 0.0:
            v.co.z *= 0.2
    rk.data.update()
    smooth_all(rk); assign_mat(rk, mats["sandstone"]); parts.append(rk)
finalize_and_export(parts, "desert_boulder.glb", uv_scale=0.6)

# 18. desert_bluff.glb — Natural irregular rocky desert plateau / stone-rimmed sand mound under ribat!
# CRITICAL: Top surface is flat at z <= -0.01 so fortress physics at y=0.0 is 100% undisturbed!
reset_scene(); mats = make_mats(); parts = []
rng_b = random.Random(808)
# Central slightly irregular sandy plateau mound (top flat at z=-0.015, gently slopes down at outer rim)
pmesh = bpy.data.meshes.new("BluffMound")
pobj = bpy.data.objects.new("BluffMound", pmesh)
bpy.context.collection.objects.link(pobj)
bm = bmesh.new()
segs = 36
rings_b = [
    (0.0, -0.015),
    (4.8, -0.015),
    (6.8, -0.025),
    (8.0, -0.18),
    (9.4, -0.45),
]
rv = []
center_v = bm.verts.new((0, 0, -0.015))
for ri, (rad, z) in enumerate(rings_b[1:]):
    ring = []
    for i in range(segs):
        ang = (i / segs) * math.tau
        wob = 1.0 + 0.08 * math.sin(ang * 3.0 + 0.5) + 0.05 * math.cos(ang * 5.0)
        rx = rad * 1.12 * wob
        ry = rad * 0.78 * wob
        ring.append(bm.verts.new((math.cos(ang) * rx, math.sin(ang) * ry, z)))
    rv.append(ring)
# Center fan
for i in range(segs):
    ni = (i + 1) % segs
    bm.faces.new((center_v, rv[0][i], rv[0][ni]))
for ri in range(len(rv) - 1):
    for i in range(segs):
        ni = (i + 1) % segs
        bm.faces.new((rv[ri][i], rv[ri][ni], rv[ri+1][ni], rv[ri+1][i]))
bm.normal_update(); bm.to_mesh(pmesh); bm.free()
smooth_all(pobj); assign_mat(pobj, mats["sand"]); parts.append(pobj)

# Ring of 30 irregular sculpted sandstone curb boulders framing the natural desert bluff!
for i in range(30):
    ang = (i / 30.0) * math.tau + rng_b.uniform(-0.04, 0.04)
    wob = 1.0 + 0.08 * math.sin(ang * 3.0 + 0.5) + 0.05 * math.cos(ang * 5.0)
    rx = 7.45 * 1.12 * wob
    ry = 7.45 * 0.78 * wob
    bx = math.cos(ang) * rx
    by = math.sin(ang) * ry
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1.0, location=(bx, by, -0.06))
    st = bpy.context.active_object
    st.scale = (rng_b.uniform(0.62, 1.05), rng_b.uniform(0.45, 0.78), rng_b.uniform(0.24, 0.42))
    st.rotation_euler.z = ang + rng_b.uniform(-0.3, 0.3)
    bpy.ops.object.transform_apply(scale=True)
    displace_organic(st, amp=0.09, freq=2.4, seed=900 + i)
    smooth_all(st); assign_mat(st, mats["sandstone"]); parts.append(st)
finalize_and_export(parts, "desert_bluff.glb", uv_scale=0.18)

# 19. fluffy_cloud.glb — Smooth stylized cartoon cumulus cloud (flat bottom, puffy multi-lobe top!)
reset_scene(); mats = make_mats(); parts = []
puff_specs = [
    ((-2.6, 0.0, 0.25), (1.55, 1.15, 0.95)),
    ((-1.1, 0.15, 0.75), (1.85, 1.30, 1.35)),
    (( 0.4, -0.10, 1.05), (2.15, 1.40, 1.65)),
    (( 1.9, 0.12, 0.60), (1.65, 1.20, 1.18)),
    (( 3.1, 0.0, 0.20), (1.25, 1.00, 0.80)),
]
for loc, sc in puff_specs:
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=14, radius=1.0, location=loc)
    pf = bpy.context.active_object
    pf.scale = sc
    bpy.ops.object.transform_apply(scale=True)
    # Gently flatten cloud underside like stylized illustrated clouds!
    for v in pf.data.vertices:
        if v.co.z < -0.15:
            v.co.z = -0.15 + (v.co.z + 0.15) * 0.22
    pf.data.update()
    smooth_all(pf); assign_mat(pf, mats["cloud"]); parts.append(pf)
finalize_and_export(parts, "fluffy_cloud.glb", uv_scale=0.2)

print("All v0.13.0 weathered masonry, props & desert vista scenery GLBs built!")
