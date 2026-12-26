"""
Build v0.3.0 high-detail architectural GLB models + upgraded Hero Foreground Cannon
for Ribat Raze portrait over-the-cannon 3D gameplay.
"""
import sys
import os
import math
import bpy
from mathutils import Vector

sys.path.insert(0, "/workspace/ribat-raze/asset_pipeline")
from blender_utils import (
    reset_scene, set_smooth, add_bevel, apply_modifiers, box_uv_project,
    make_pbr_mat, make_textured_mat, assign_mat, join_objects, export_glb, MODEL_DIR
)

def make_box(name, size, loc, mat, bevel_w=0.018, uv_scale=1.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel_w > 0:
        add_bevel(o, bevel_w, 2)
    apply_modifiers(o)
    set_smooth(o, 38.0)
    box_uv_project(o, uv_scale)
    assign_mat(o, mat)
    return o

def build_scaffold_xbrace():
    """1.0 x 1.0 x 1.0m wooden scaffolding bay with 4 corner posts + X-braces on all 4 sides."""
    reset_scene()
    wood_mat = make_textured_mat("ScaffoldWood", "wood", roughness_mult=0.85, normal_strength=0.9)
    dark_wood = make_pbr_mat("ScaffoldJoint", (0.28, 0.18, 0.10, 1.0), metallic=0.05, roughness=0.85)
    parts = []

    post_r = 0.085
    offset = 0.42
    # 4 vertical corner posts (centered at z=0.5, height 1.0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(make_box(f"Post_{sx}_{sy}", (post_r, post_r, 1.0), (sx * offset, sy * offset, 0.5), wood_mat, 0.012, 1.2))
            # Corner iron/timber collars
            parts.append(make_box(f"CollarB_{sx}_{sy}", (post_r * 1.3, post_r * 1.3, 0.07), (sx * offset, sy * offset, 0.04), dark_wood, 0.008))
            parts.append(make_box(f"CollarT_{sx}_{sy}", (post_r * 1.3, post_r * 1.3, 0.07), (sx * offset, sy * offset, 0.96), dark_wood, 0.008))

    # Top & bottom horizontal perimeter rails
    for z in (0.06, 0.94):
        for sy in (-1, 1):
            parts.append(make_box(f"RailX_{z}_{sy}", (0.86, 0.06, 0.06), (0, sy * offset, z), wood_mat, 0.008, 1.2))
        for sx in (-1, 1):
            parts.append(make_box(f"RailY_{z}_{sx}", (0.06, 0.86, 0.06), (sx * offset, 0, z), wood_mat, 0.008, 1.2))

    # Diagonal X-braces on all 4 vertical faces (front/back Y=+-offset, left/right X=+-offset)
    diag_len = math.sqrt(0.84 * 0.84 + 0.88 * 0.88)
    for sy in (-1, 1):
        for ang in (44.0, -44.0):
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, sy * offset, 0.5))
            o = bpy.context.active_object
            o.scale = (diag_len, 0.055, 0.075)
            o.rotation_euler.y = math.radians(ang)
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
            add_bevel(o, 0.008, 1)
            apply_modifiers(o)
            set_smooth(o, 40.0)
            box_uv_project(o, 1.2)
            assign_mat(o, wood_mat)
            parts.append(o)

    for sx in (-1, 1):
        for ang in (44.0, -44.0):
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx * offset, 0, 0.5))
            o = bpy.context.active_object
            o.scale = (0.055, diag_len, 0.075)
            o.rotation_euler.x = math.radians(ang)
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
            add_bevel(o, 0.008, 1)
            apply_modifiers(o)
            set_smooth(o, 40.0)
            box_uv_project(o, 1.2)
            assign_mat(o, wood_mat)
            parts.append(o)

    merged = join_objects(parts, "scaffold_xbrace")
    export_glb(os.path.join(MODEL_DIR, "scaffold_xbrace.glb"), selected_only=True)

def build_slab(name, tex_key):
    """Beveled thick floor slab with carved edge lip & mortar seam detail (1.0 x 1.0 x 0.35m)."""
    reset_scene()
    mat = make_textured_mat(f"{name}_mat", tex_key, roughness_mult=0.9, normal_strength=1.0)
    parts = []
    # Main beveled slab core
    parts.append(make_box("Core", (0.96, 0.96, 0.28), (0, 0, 0.14), mat, 0.025, 0.8))
    # Upper overhanging lip cap
    parts.append(make_box("Cap", (1.0, 1.0, 0.10), (0, 0, 0.30), mat, 0.022, 0.8))
    # Subtle side stone blocks along edges for visual masonry detail
    for sx in (-0.32, 0.0, 0.32):
        parts.append(make_box(f"EdgeF_{sx}", (0.28, 0.05, 0.16), (sx, -0.49, 0.16), mat, 0.012, 1.0))
        parts.append(make_box(f"EdgeB_{sx}", (0.28, 0.05, 0.16), (sx, 0.49, 0.16), mat, 0.012, 1.0))
    merged = join_objects(parts, name)
    export_glb(os.path.join(MODEL_DIR, f"{name}.glb"), selected_only=True)

def build_pedestal_heavy():
    """Stepped heavy desert foundation pedestal (1.0 x 1.0 x 1.0m)."""
    reset_scene()
    stone_mat = make_textured_mat("PedestalStone", "stone", roughness_mult=0.88, normal_strength=1.0)
    mud_mat = make_textured_mat("PedestalMud", "mudbrick", roughness_mult=0.92, normal_strength=0.9)
    parts = []
    parts.append(make_box("PlinthBase", (1.0, 1.0, 0.34), (0, 0, 0.17), stone_mat, 0.03, 0.7))
    parts.append(make_box("MidStep", (0.86, 0.86, 0.44), (0, 0, 0.56), mud_mat, 0.028, 0.8))
    parts.append(make_box("TopCap", (0.94, 0.94, 0.22), (0, 0, 0.89), stone_mat, 0.026, 0.75))
    merged = join_objects(parts, "pedestal_heavy")
    export_glb(os.path.join(MODEL_DIR, "pedestal_heavy.glb"), selected_only=True)

def build_heavy_beam():
    """Massive carved desert stone/concrete overhead lintel beam (1.0 x 1.0 x 1.0m unit scalable)."""
    reset_scene()
    mat = make_textured_mat("HeavyBeamMat", "bunker_concrete", roughness_mult=0.86, normal_strength=1.0)
    trim = make_textured_mat("HeavyBeamTrim", "stone", roughness_mult=0.88, normal_strength=0.9)
    parts = []
    parts.append(make_box("BeamMain", (1.0, 0.92, 0.76), (0, 0, 0.48), mat, 0.03, 0.7))
    parts.append(make_box("BeamTop", (1.02, 1.0, 0.18), (0, 0, 0.91), trim, 0.025, 0.7))
    parts.append(make_box("BeamBot", (1.02, 0.98, 0.14), (0, 0, 0.07), trim, 0.02, 0.7))
    merged = join_objects(parts, "heavy_beam")
    export_glb(os.path.join(MODEL_DIR, "heavy_beam.glb"), selected_only=True)

def _hero_mats():
    return (
        make_pbr_mat("HeroSteel", (0.14, 0.17, 0.22, 1.0), metallic=0.78, roughness=0.34),
        make_pbr_mat("HeroSteelDark", (0.12, 0.14, 0.18, 1.0), metallic=0.88, roughness=0.38),
        make_pbr_mat("HeroGold", (0.80, 0.54, 0.10, 1.0), metallic=0.86, roughness=0.28),
        make_textured_mat("HeroCarriageWood", "wood", roughness_mult=0.78, normal_strength=0.85),
        make_pbr_mat("HeroBore", (0.02, 0.02, 0.03, 1.0), metallic=0.1, roughness=0.9),
    )

def build_hero_cannon():
    """Upgraded high-poly Hero Foreground Cannon (64-seg barrel, rich gold bands, sturdy wooden/steel carriage).
    Oriented with barrel pointing along +Y in Blender -> -Z forward in Godot!"""
    # 1. Carriage Base (cannon_base.glb)
    reset_scene()
    steel, steel_dark, gold, wood, bore = _hero_mats()
    parts = []
    # Lower armored sled & wooden cheeks flanking the barrel (looks iconic from behind!)
    parts.append(make_box("BasePlate", (1.35, 1.45, 0.18), (0, 0, 0.09), steel_dark, 0.02))
    for sx in (-1, 1):
        parts.append(make_box(f"CheekWood_{sx}", (0.20, 1.25, 0.88), (sx * 0.56, -0.05, 0.58), wood, 0.022, 1.0))
        parts.append(make_box(f"CheekCap_{sx}", (0.24, 1.30, 0.10), (sx * 0.56, -0.05, 1.04), gold, 0.015))
        parts.append(make_box(f"Bracket_{sx}", (0.24, 0.38, 0.24), (sx * 0.56, 0.05, 0.94), steel, 0.018))
        # Decorative brass rivets
        for ry in (-0.42, 0.0, 0.42):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=0.04, location=(sx * 0.67, ry, 0.58))
            riv = bpy.context.active_object
            set_smooth(riv, 60.0)
            assign_mat(riv, gold)
            parts.append(riv)
    # Crossbeam
    parts.append(make_box("CrossBeam", (1.05, 0.35, 0.28), (0, -0.42, 0.32), wood, 0.018, 1.0))
    join_objects(parts, "cannon_base")
    export_glb(os.path.join(MODEL_DIR, "cannon_base.glb"), selected_only=True)

    # 2. High-Poly Hero Barrel (cannon_barrel.glb) — pivot at origin, barrel points +Y (Blender) = -Z (Godot)
    reset_scene()
    steel, steel_dark, gold, wood, bore = _hero_mats()
    bparts = []
    # Main tapered gunmetal barrel (64 segments!)
    bpy.ops.mesh.primitive_cone_add(vertices=64, radius1=0.52, radius2=0.38, depth=2.35, location=(0, 0.55, 0))
    o = bpy.context.active_object
    o.rotation_euler.x = math.radians(-90)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    set_smooth(o, 65.0)
    assign_mat(o, steel)
    bparts.append(o)

    # Rounded breech dome at rear (-Y) so back view looks sculpted and sleek!
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=0.52, location=(0, -0.62, 0))
    breech = bpy.context.active_object
    breech.scale = (1.0, 0.68, 1.0)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    set_smooth(breech, 70.0)
    assign_mat(breech, steel)
    bparts.append(breech)

    # Breech knob / cascabel
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.14, location=(0, -1.00, 0))
    knob = bpy.context.active_object
    set_smooth(knob, 70.0)
    assign_mat(knob, gold)
    bparts.append(knob)

    # Gold reinforcing rings along barrel (matches screenshot & concept art!)
    for y_pos, r_ring, thick in [(-0.42, 0.545, 0.12), (0.35, 0.485, 0.11), (1.42, 0.425, 0.12)]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=r_ring, depth=thick, location=(0, y_pos, 0))
        ring = bpy.context.active_object
        ring.rotation_euler.x = math.radians(90)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        add_bevel(ring, 0.014, 2)
        apply_modifiers(ring)
        set_smooth(ring, 65.0)
        assign_mat(ring, gold)
        bparts.append(ring)

    # Thick gold muzzle crown + dark inner bore at +Y
    bpy.ops.mesh.primitive_torus_add(major_segments=64, minor_segments=24, major_radius=0.39, minor_radius=0.075, location=(0, 1.72, 0))
    muzzle = bpy.context.active_object
    muzzle.rotation_euler.x = math.radians(90)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    set_smooth(muzzle, 70.0)
    assign_mat(muzzle, gold)
    bparts.append(muzzle)

    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=0.33, depth=0.12, location=(0, 1.70, 0))
    hole = bpy.context.active_object
    hole.rotation_euler.x = math.radians(90)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    set_smooth(hole, 60.0)
    assign_mat(hole, bore)
    bparts.append(hole)

    # Trunnion pins on left & right
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.13, depth=1.36, location=(0, 0.0, 0))
    trun = bpy.context.active_object
    trun.rotation_euler.y = math.radians(90)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    set_smooth(trun, 60.0)
    assign_mat(trun, gold)
    bparts.append(trun)

    join_objects(bparts, "cannon_barrel")
    export_glb(os.path.join(MODEL_DIR, "cannon_barrel.glb"), selected_only=True)

def main():
    build_scaffold_xbrace()
    build_slab("slab_mudbrick", "mudbrick")
    build_slab("slab_stone", "stone")
    build_pedestal_heavy()
    build_heavy_beam()
    build_hero_cannon()
    print("DONE: All v0.3.0 architectural GLBs + Hero Foreground Cannon exported!")

if __name__ == "__main__":
    main()
