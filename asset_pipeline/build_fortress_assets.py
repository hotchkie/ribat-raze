"""
Build all 12 Fortress Blocks & Props (.glb) with embedded PBR textures
and render fortress_props_preview.png.
"""
import sys
import os
import math
import random
import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0, "/workspace/ribat-raze/asset_pipeline")
from blender_utils import (
    reset_scene, set_smooth, add_bevel, apply_modifiers, box_uv_project,
    make_pbr_mat, make_textured_mat, assign_mat, join_objects, export_glb,
    setup_studio_render, add_camera, add_sand_ground, MODEL_DIR, PREVIEW_DIR
)

def make_fortress_mats():
    return {
        "mudbrick": make_textured_mat("MatMudbrick", "mudbrick", metallic=0.0, normal_strength=1.4),
        "adobe": make_textured_mat("MatAdobe", "adobe", metallic=0.0, normal_strength=1.1),
        "stone": make_textured_mat("MatStone", "stone", metallic=0.0, normal_strength=1.4),
        "armor": make_textured_mat("MatArmor", "armor_metal", metallic=0.82, normal_strength=1.4),
        "bunker": make_textured_mat("MatBunker", "bunker_concrete", metallic=0.05, normal_strength=1.4),
        "wood": make_textured_mat("MatWood", "wood", metallic=0.0, normal_strength=1.3),
        "banner": make_textured_mat("MatBanner", "banner_skull", metallic=0.0, normal_strength=0.9),
        "iron": make_pbr_mat("MatIron", (0.14, 0.15, 0.18, 1.0), metallic=0.85, roughness=0.45),
        "burlap": make_textured_mat("MatBurlap", "adobe", metallic=0.0, roughness_mult=1.15, normal_strength=1.2),
        "rope": make_pbr_mat("MatRope", (0.46, 0.34, 0.19, 1.0), metallic=0.0, roughness=0.88),
    }

def build_block_mudbrick(mats):
    """1x1x1m centered beveled mudbrick block with protruding hand-laid brick accents."""
    parts = []
    bpy.ops.mesh.primitive_cube_add(size=0.96, location=(0, 0, 0))
    core = bpy.context.active_object
    add_bevel(core, 0.045, 2)
    assign_mat(core, mats["mudbrick"])
    parts.append(core)

    # Add sculpted slightly protruding staggered mudbricks on front/back/sides for rich 3D silhouette
    rng = random.Random(101)
    for row in range(4):
        z = -0.36 + row * 0.24
        offset = 0.18 if row % 2 else 0.0
        for col in range(2):
            x = -0.24 + col * 0.48 + (offset - 0.09)
            if abs(x) > 0.34:
                continue
            for side in (-1, 1):
                bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x, side * 0.485, z))
                b = bpy.context.active_object
                b.scale = (0.38 + rng.uniform(-0.03, 0.02), 0.055, 0.19)
                add_bevel(b, 0.015, 2)
                assign_mat(b, mats["mudbrick"])
                parts.append(b)

    for p in parts:
        apply_modifiers(p)
        box_uv_project(p, scale=1.0)
        set_smooth(p, 35)
    return join_objects(parts, "block_mudbrick")

def build_block_adobe(mats):
    """1x1x1m centered sun-baked adobe plaster block with soft rounded edges & subtle relief."""
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0))
    obj = bpy.context.active_object
    # Subdivide slightly and apply organic plaster displacement
    sub = obj.modifiers.new("Subd", "SUBSURF")
    sub.subdivision_type = "SIMPLE"
    sub.levels = 2
    add_bevel(obj, 0.06, 3)
    apply_modifiers(obj)
    rng = random.Random(202)
    for v in obj.data.vertices:
        # Subtle organic hand-plastered wobble
        w = 0.014 * math.sin(v.co.x * 7.0 + v.co.z * 5.0) * math.cos(v.co.y * 6.0)
        v.co += v.normal * (w + rng.uniform(-0.005, 0.005))
    box_uv_project(obj, scale=1.0)
    assign_mat(obj, mats["adobe"])
    set_smooth(obj, 45)
    obj.name = "block_adobe"
    return obj

def build_block_stone(mats):
    """1x1x1m centered chiseled sandstone ashlar block with stepped bevel courses."""
    parts = []
    # Two stacked heavy chiseled stone courses
    for sz in (-0.25, 0.25):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, sz))
        c = bpy.context.active_object
        c.scale = (0.99, 0.99, 0.48)
        add_bevel(c, 0.04, 2)
        assign_mat(c, mats["stone"])
        parts.append(c)
    # Recessed mortar core
    bpy.ops.mesh.primitive_cube_add(size=0.92, location=(0, 0, 0))
    m = bpy.context.active_object
    assign_mat(m, mats["stone"])
    parts.append(m)
    for p in parts:
        apply_modifiers(p)
        box_uv_project(p, scale=1.0)
        set_smooth(p, 35)
    return join_objects(parts, "block_stone")

def build_block_armor(mats):
    """1x1x1m centered riveted dark steel armor block with heavy frame & bolt heads."""
    parts = []
    bpy.ops.mesh.primitive_cube_add(size=0.92, location=(0, 0, 0))
    core = bpy.context.active_object
    add_bevel(core, 0.03, 2)
    assign_mat(core, mats["armor"])
    parts.append(core)

    # Heavy chamfered outer steel ribs on all 12 edges
    for sx in (-0.45, 0.45):
        for sy in (-0.45, 0.45):
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, sy, 0))
            r = bpy.context.active_object
            r.scale = (0.10, 0.10, 1.0)
            add_bevel(r, 0.015, 2)
            assign_mat(r, mats["iron"])
            parts.append(r)
    for sx in (-0.45, 0.45):
        for sz in (-0.45, 0.45):
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, 0, sz))
            r = bpy.context.active_object
            r.scale = (0.10, 1.0, 0.10)
            add_bevel(r, 0.015, 2)
            assign_mat(r, mats["iron"])
            parts.append(r)
    for sy in (-0.45, 0.45):
        for sz in (-0.45, 0.45):
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, sy, sz))
            r = bpy.context.active_object
            r.scale = (1.0, 0.10, 0.10)
            add_bevel(r, 0.015, 2)
            assign_mat(r, mats["iron"])
            parts.append(r)

    # Corner rivets on front/back faces
    for side in (-1, 1):
        for rx in (-0.32, 0.0, 0.32):
            for rz in (-0.32, 0.32):
                bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.032, depth=0.04,
                                                    location=(rx, side * 0.47, rz),
                                                    rotation=(math.radians(90), 0, 0))
                rv = bpy.context.active_object
                assign_mat(rv, mats["iron"])
                parts.append(rv)

    for p in parts:
        apply_modifiers(p)
        box_uv_project(p, scale=1.0)
        set_smooth(p, 35)
    return join_objects(parts, "block_armor")

def build_block_bunker(mats):
    """1x1x1m centered reinforced concrete bunker block with corner steel brackets."""
    parts = []
    bpy.ops.mesh.primitive_cube_add(size=0.98, location=(0, 0, 0))
    core = bpy.context.active_object
    add_bevel(core, 0.055, 2)
    assign_mat(core, mats["bunker"])
    parts.append(core)

    # 8 heavy steel corner reinforcement caps
    for sx in (-0.43, 0.43):
        for sy in (-0.43, 0.43):
            for sz in (-0.43, 0.43):
                bpy.ops.mesh.primitive_cube_add(size=0.16, location=(sx, sy, sz))
                cap = bpy.context.active_object
                add_bevel(cap, 0.018, 2)
                assign_mat(cap, mats["iron"])
                parts.append(cap)

    # Horizontal steel tie band
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0))
    band = bpy.context.active_object
    band.scale = (1.01, 1.01, 0.11)
    add_bevel(band, 0.012, 2)
    assign_mat(band, mats["iron"])
    parts.append(band)

    for p in parts:
        apply_modifiers(p)
        box_uv_project(p, scale=1.0)
        set_smooth(p, 35)
    return join_objects(parts, "block_bunker")

def build_beam_wood(mats):
    """3.0 x 1.0 x 0.25m (X=3.0m, Y=1.0m, Z=0.25m in Blender -> 3.0 x 0.25 x 1.0m in Godot) centered deck beam."""
    parts = []
    # 4 heavy parallel timber planks
    for i in range(4):
        py = -0.375 + i * 0.25
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, py, 0.04))
        p = bpy.context.active_object
        p.scale = (3.0, 0.23, 0.14)
        add_bevel(p, 0.015, 2)
        assign_mat(p, mats["wood"])
        parts.append(p)
    # 3 underneath cross-joists
    for jx in (-1.25, 0.0, 1.25):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(jx, 0, -0.065))
        j = bpy.context.active_object
        j.scale = (0.18, 0.96, 0.11)
        add_bevel(j, 0.012, 2)
        assign_mat(j, mats["wood"])
        parts.append(j)
    # Iron end-straps
    for ex in (-1.42, 1.42):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(ex, 0, 0.0))
        st = bpy.context.active_object
        st.scale = (0.06, 1.01, 0.22)
        assign_mat(st, mats["iron"])
        parts.append(st)

    for p in parts:
        apply_modifiers(p)
        box_uv_project(p, scale=0.6)
        set_smooth(p, 35)
    return join_objects(parts, "beam_wood")

def build_pillar_wood(mats):
    """0.3 x 0.3 x 2.0m centered vertical timber support post with top diagonal knee braces."""
    parts = []
    # Main timber post
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0))
    post = bpy.context.active_object
    post.scale = (0.24, 0.24, 2.0)
    add_bevel(post, 0.02, 2)
    assign_mat(post, mats["wood"])
    parts.append(post)

    # Top & bottom heavy timber collars + iron bands
    for sz in (-0.88, 0.88):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, sz))
        c = bpy.context.active_object
        c.scale = (0.30, 0.30, 0.14)
        add_bevel(c, 0.015, 2)
        assign_mat(c, mats["iron"])
        parts.append(c)

    # Two angled knee braces at top (+X and -X)
    for sx in (-1, 1):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx * 0.24, 0, 0.72))
        br = bpy.context.active_object
        br.scale = (0.12, 0.14, 0.56)
        br.rotation_euler.y = math.radians(sx * -42)
        add_bevel(br, 0.012, 2)
        assign_mat(br, mats["wood"])
        parts.append(br)

    for p in parts:
        apply_modifiers(p)
        box_uv_project(p, scale=0.8)
        set_smooth(p, 35)
    return join_objects(parts, "pillar_wood")

def build_ladder_wood(mats):
    """Wooden ladder, 0.56m wide x 2.2m tall, origin at bottom center (z=0)."""
    parts = []
    for sx in (-0.24, 0.24):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, 0, 1.1))
        rail = bpy.context.active_object
        rail.scale = (0.07, 0.09, 2.2)
        add_bevel(rail, 0.01, 2)
        assign_mat(rail, mats["wood"])
        parts.append(rail)

    for i in range(7):
        rz = 0.24 + i * 0.29
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.028, depth=0.52,
                                            location=(0, 0, rz), rotation=(0, math.radians(90), 0))
        rung = bpy.context.active_object
        assign_mat(rung, mats["wood"])
        parts.append(rung)
        # Rope lashings on ends
        for sx in (-0.24, 0.24):
            bpy.ops.mesh.primitive_torus_add(major_radius=0.045, minor_radius=0.014,
                                             location=(sx, 0, rz), rotation=(0, math.radians(90), 0))
            tie = bpy.context.active_object
            assign_mat(tie, mats["rope"])
            parts.append(tie)

    for p in parts:
        apply_modifiers(p)
        box_uv_project(p, scale=1.0)
        set_smooth(p, 35)
    return join_objects(parts, "ladder_wood")

def build_sandbag_wall(mats):
    """Stacked sculpted sandbags (1.2m wide x 0.72m tall x 0.48m deep), origin at bottom center (z=0)."""
    parts = []
    rng = random.Random(303)
    rows = [
        (3, 0.12, 0.36),
        (3, 0.34, 0.36),
        (2, 0.56, 0.38),
    ]
    for r_idx, (count, z, spacing) in enumerate(rows):
        for i in range(count):
            x = (i - (count - 1) * 0.5) * spacing + rng.uniform(-0.02, 0.02)
            y = rng.uniform(-0.03, 0.03)
            bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=12, radius=1.0, location=(x, y, z))
            bag = bpy.context.active_object
            bag.scale = (0.23, 0.18, 0.105)
            bag.rotation_euler = (rng.uniform(-0.06, 0.06), rng.uniform(-0.08, 0.08), rng.uniform(-0.15, 0.15))
            apply_modifiers(bag)
            # Pinch ends slightly and flatten bottom for plump sandbag feel
            for v in bag.data.vertices:
                if v.co.z < -0.5:
                    v.co.z = -0.5 + (v.co.z + 0.5) * 0.35
                # Center sag
                v.co.z -= 0.08 * math.cos(v.co.x * math.pi)
            assign_mat(bag, mats["burlap"])
            parts.append(bag)

    for p in parts:
        box_uv_project(p, scale=1.5)
        set_smooth(p, 55)
    return join_objects(parts, "sandbag_wall")

def build_crate_wood(mats):
    """0.75x0.75x0.75m centered detailed wooden supply crate with diagonal braces & metal corners."""
    parts = []
    # Inner plank box
    bpy.ops.mesh.primitive_cube_add(size=0.67, location=(0, 0, 0))
    inner = bpy.context.active_object
    assign_mat(inner, mats["wood"])
    parts.append(inner)

    # Outer frame rails (12 edges)
    s = 0.345
    t = 0.075
    L = 0.75
    for a in (-s, s):
        for b in (-s, s):
            for axis in range(3):
                loc = [a, b, 0] if axis == 2 else ([a, 0, b] if axis == 1 else [0, a, b])
                sc = [t, t, L] if axis == 2 else ([t, L, t] if axis == 1 else [L, t, t])
                bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
                r = bpy.context.active_object
                r.scale = sc
                add_bevel(r, 0.008, 1)
                assign_mat(r, mats["wood"])
                parts.append(r)

    # Diagonal cross-braces on 4 vertical faces
    for side in (-1, 1):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, side * 0.35, 0))
        d = bpy.context.active_object
        d.scale = (0.76, 0.04, 0.075)
        d.rotation_euler.y = math.radians(45)
        assign_mat(d, mats["wood"])
        parts.append(d)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side * 0.35, 0, 0))
        d2 = bpy.context.active_object
        d2.scale = (0.04, 0.76, 0.075)
        d2.rotation_euler.x = math.radians(45)
        assign_mat(d2, mats["wood"])
        parts.append(d2)

    # 8 metal corner brackets
    for sx in (-0.34, 0.34):
        for sy in (-0.34, 0.34):
            for sz in (-0.34, 0.34):
                bpy.ops.mesh.primitive_cube_add(size=0.10, location=(sx, sy, sz))
                br = bpy.context.active_object
                assign_mat(br, mats["iron"])
                parts.append(br)

    for p in parts:
        apply_modifiers(p)
        box_uv_project(p, scale=1.2)
        set_smooth(p, 35)
    return join_objects(parts, "crate_wood")

def build_barrel_wood(mats):
    """0.64m dia x 0.85m tall centered bulged wooden barrel with 3 iron hoops."""
    parts = []
    # Create bulged barrel body via lathe/bmesh
    bm = bmesh.new()
    segs = 20
    rings = [
        (-0.425, 0.255),
        (-0.32, 0.295),
        (-0.15, 0.32),
        (0.0, 0.325),
        (0.15, 0.32),
        (0.32, 0.295),
        (0.425, 0.255),
    ]
    ring_verts = []
    for z, r in rings:
        rv = []
        for i in range(segs):
            ang = i / segs * math.pi * 2
            rv.append(bm.verts.new((math.cos(ang) * r, math.sin(ang) * r, z)))
        ring_verts.append(rv)
    for r_i in range(len(ring_verts) - 1):
        for i in range(segs):
            ni = (i + 1) % segs
            bm.faces.new([ring_verts[r_i][i], ring_verts[r_i][ni], ring_verts[r_i + 1][ni], ring_verts[r_i + 1][i]])
    bm.faces.new(list(reversed(ring_verts[0])))
    bm.faces.new(ring_verts[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("BarrelBody")
    bm.to_mesh(mesh)
    bm.free()
    body = bpy.data.objects.new("BarrelBody", mesh)
    bpy.context.scene.collection.objects.link(body)
    assign_mat(body, mats["wood"])
    parts.append(body)

    # 3 iron hoops
    for hz, hr in [(-0.32, 0.305), (0.0, 0.332), (0.32, 0.305)]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=hr, depth=0.055, location=(0, 0, hz))
        hoop = bpy.context.active_object
        add_bevel(hoop, 0.006, 1)
        assign_mat(hoop, mats["iron"])
        parts.append(hoop)

    for p in parts:
        apply_modifiers(p)
        box_uv_project(p, scale=1.4)
        set_smooth(p, 40)
    return join_objects(parts, "barrel_wood")

def build_banner_skull(mats):
    """Hanging crimson skull banner (0.68m wide x 1.12m tall), origin at top hanging crossbar (z=0)."""
    parts = []
    # Top wooden crossbar + finials
    bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.032, depth=0.84,
                                        location=(0, 0, 0), rotation=(0, math.radians(90), 0))
    rod = bpy.context.active_object
    assign_mat(rod, mats["wood"])
    parts.append(rod)
    for sx in (-0.43, 0.43):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.048, location=(sx, 0, 0))
        fin = bpy.context.active_object
        assign_mat(fin, mats["iron"])
        parts.append(fin)

    # Wavy double-sided cloth banner with pointed V-hem and explicit 0..1 UVs
    bm = bmesh.new()
    nx, nz = 10, 14
    w, h = 0.66, 1.08
    grid = []
    for iz in range(nz + 1):
        v_frac = iz / nz  # 0 at top, 1 at bottom
        row = []
        for ix in range(nx + 1):
            u_frac = ix / nx
            x = (u_frac - 0.5) * w
            # Tapered pointed V bottom hem
            hem_drop = (1.0 - abs(u_frac - 0.5) * 2.0) * 0.18
            z = -v_frac * (h - 0.18 + hem_drop) - 0.02
            # Gentle desert wind wave
            y = math.sin(v_frac * math.pi * 1.6) * 0.045 * v_frac + math.cos(u_frac * math.pi * 2) * 0.012
            row.append(bm.verts.new((x, y, z)))
        grid.append(row)

    uv_layer = bm.loops.layers.uv.new("UVMap")
    for iz in range(nz):
        for ix in range(nx):
            f = bm.faces.new([grid[iz][ix], grid[iz][ix + 1], grid[iz + 1][ix + 1], grid[iz + 1][ix]])
            uvs = [
                (ix / nx, 1.0 - iz / nz),
                ((ix + 1) / nx, 1.0 - iz / nz),
                ((ix + 1) / nx, 1.0 - (iz + 1) / nz),
                (ix / nx, 1.0 - (iz + 1) / nz),
            ]
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("BannerCloth")
    bm.to_mesh(mesh)
    bm.free()
    cloth = bpy.data.objects.new("BannerCloth", mesh)
    bpy.context.scene.collection.objects.link(cloth)
    sol = cloth.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.018
    assign_mat(cloth, mats["banner"])
    apply_modifiers(cloth)
    set_smooth(cloth, 60)
    parts.append(cloth)

    for p in parts[:-1]:
        apply_modifiers(p)
        box_uv_project(p, scale=1.5)
        set_smooth(p, 35)
    return join_objects(parts, "banner_skull")

BUILDERS = [
    ("block_mudbrick", build_block_mudbrick, (-3.2, 0.8, 0.5)),
    ("block_adobe", build_block_adobe, (-2.0, 0.8, 0.5)),
    ("block_stone", build_block_stone, (-0.8, 0.8, 0.5)),
    ("block_armor", build_block_armor, (0.4, 0.8, 0.5)),
    ("block_bunker", build_block_bunker, (1.6, 0.8, 0.5)),
    ("beam_wood", build_beam_wood, (0.0, 0.8, 1.85)),
    ("pillar_wood", build_pillar_wood, (2.8, 0.8, 1.0)),
    ("ladder_wood", build_ladder_wood, (-3.8, -0.6, 0.0)),
    ("sandbag_wall", build_sandbag_wall, (-2.2, -0.9, 0.0)),
    ("crate_wood", build_crate_wood, (-0.6, -0.9, 0.375)),
    ("barrel_wood", build_barrel_wood, (0.5, -0.9, 0.425)),
    ("banner_skull", build_banner_skull, (1.7, -0.8, 1.35)),
]

def main():
    # Export each individual GLB cleanly at origin
    for name, fn, _ in BUILDERS:
        reset_scene()
        mats = make_fortress_mats()
        obj = fn(mats)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        export_glb(os.path.join(MODEL_DIR, f"{name}.glb"))

    # Render showcase preview of all 12 fortress assets arranged nicely
    reset_scene()
    mats = make_fortress_mats()
    for name, fn, pos in BUILDERS:
        obj = fn(mats)
        obj.location = pos
    scene = bpy.context.scene
    setup_studio_render(scene, width=1280, height=720, samples=28, transparent=False)
    add_sand_ground(scene, z=0.0)
    add_camera(scene, location=(-0.3, -8.4, 2.65), target=(-0.3, 0.0, 0.95), lens=38.0)
    scene.render.filepath = os.path.join(PREVIEW_DIR, "fortress_props_preview.png")
    bpy.ops.render.render(write_still=True)
    print("DONE: All 12 Fortress Blocks & Props + Preview")

if __name__ == "__main__":
    main()
