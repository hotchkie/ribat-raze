"""Shared Blender 4.2 utilities for Ribat Raze 3D asset pipeline."""
import os
import math
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

TEX_DIR = "/workspace/ribat-raze/assets/textures"
MODEL_DIR = "/workspace/ribat-raze/assets/models"
PREVIEW_DIR = "/workspace/ribat-raze/assets/previews"
UI_DIR = "/workspace/ribat-raze/assets/ui"

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def ensure_collection(name):
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col

def set_smooth(obj, angle_deg=35.0):
    if obj.type != "MESH":
        return
    mesh = obj.data
    for poly in mesh.polygons:
        poly.use_smooth = True
    # Add EdgeSplit or WeightedNormal? Smooth + bevel looks clean in glTF!
    # In Blender 4.2, smooth by angle via modifier if needed:
    if angle_deg < 179.0:
        mod = obj.modifiers.new(name="EdgeSplit", type="EDGE_SPLIT")
        mod.split_angle = math.radians(angle_deg)
        mod.use_edge_angle = True

def add_bevel(obj, width=0.015, segments=2):
    mod = obj.modifiers.new(name="Bevel", type="BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(30.0)
    return mod

def apply_modifiers(obj):
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    for mod in list(obj.modifiers):
        if mod.type != "ARMATURE":
            try:
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except Exception as e:
                print(f"Warn: could not apply {mod.name} on {obj.name}: {e}")

def box_uv_project(obj, scale=1.0):
    """Assign clean cubic/box UV projection in meters so PBR textures tile cleanly."""
    if obj.type != "MESH":
        return
    mesh = obj.data
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_layer = mesh.uv_layers.active.data
    verts = mesh.vertices
    for poly in mesh.polygons:
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop_idx in poly.loop_indices:
            v = verts[mesh.loops[loop_idx].vertex_index].co
            if az >= ax and az >= ay:
                u, w = v.x * scale, v.y * scale
            elif ax >= ay and ax >= az:
                u, w = v.y * scale, v.z * scale
            else:
                u, w = v.x * scale, v.z * scale
            uv_layer[loop_idx].uv = (u + 0.5, w + 0.5)

def make_pbr_mat(name, base_color=(0.5, 0.5, 0.5, 1.0), metallic=0.0, roughness=0.5,
                 emission=None, emission_strength=0.0, alpha=1.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = base_color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = emission
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = "BLEND" if hasattr(mat, "blend_method") else "OPAQUE"
    return mat

def make_textured_mat(name, tex_prefix, metallic=0.0, roughness_mult=1.0, normal_strength=1.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = metallic

    albedo_path = os.path.join(TEX_DIR, f"{tex_prefix}_albedo.png")
    normal_path = os.path.join(TEX_DIR, f"{tex_prefix}_normal.png")
    rough_path = os.path.join(TEX_DIR, f"{tex_prefix}_roughness.png")

    if os.path.exists(albedo_path):
        tex = nt.nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(albedo_path, check_existing=True)
        img.pack()
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    if os.path.exists(rough_path):
        tex = nt.nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(rough_path, check_existing=True)
        img.colorspace_settings.name = "Non-Color"
        img.pack()
        tex.image = img
        if abs(roughness_mult - 1.0) > 0.01:
            math_n = nt.nodes.new("ShaderNodeMath")
            math_n.operation = "MULTIPLY"
            math_n.use_clamp = True
            math_n.inputs[1].default_value = roughness_mult
            nt.links.new(tex.outputs["Color"], math_n.inputs[0])
            nt.links.new(math_n.outputs["Value"], bsdf.inputs["Roughness"])
        else:
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Roughness"])

    if os.path.exists(normal_path):
        tex = nt.nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(normal_path, check_existing=True)
        img.colorspace_settings.name = "Non-Color"
        img.pack()
        tex.image = img
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = normal_strength
        nt.links.new(tex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    return mat

def assign_mat(obj, mat):
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)

def join_objects(objs, name="Mesh"):
    objs = [o for o in objs if o is not None and o.type == "MESH"]
    for o in objs:
        apply_modifiers(o)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    res = bpy.context.view_layer.objects.active
    # Move object origin to world (0,0,0) while preserving world vertex positions
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    res.name = name
    return res

def export_glb(filepath, selected_only=True, export_animations=False):
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=selected_only,
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_animations=export_animations,
        export_nla_strips=export_animations,
        export_skins=export_animations,
    )
    size_kb = os.path.getsize(filepath) / 1024.0
    print(f"Exported {os.path.basename(filepath)} ({size_kb:.1f} KB)")

def setup_studio_render(scene, width=1200, height=720, samples=28, transparent=False):
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    try:
        scene.cycles.denoiser = "OPENIMAGEDENOISE"
    except Exception:
        pass
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    scene.render.film_transparent = transparent
    scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"

    # Warm desert sky world
    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if transparent:
        bg.inputs["Color"].default_value = (0.85, 0.88, 0.94, 1.0)
        bg.inputs["Strength"].default_value = 0.8
    else:
        bg.inputs["Color"].default_value = (0.58, 0.74, 0.92, 1.0)
        bg.inputs["Strength"].default_value = 0.75

    # Key sun light (warm desert sun)
    sun_data = bpy.data.lights.new("SunKey", type="SUN")
    sun_data.energy = 3.5
    sun_data.color = (1.0, 0.94, 0.84)
    sun_data.angle = math.radians(2.5)
    sun = bpy.data.objects.new("SunKey", sun_data)
    scene.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(48), math.radians(15), math.radians(-35))

    # Cool sky fill area light
    fill_data = bpy.data.lights.new("FillLight", type="AREA")
    fill_data.energy = 120.0
    fill_data.color = (0.76, 0.88, 1.0)
    fill_data.size = 6.0
    fill = bpy.data.objects.new("FillLight", fill_data)
    scene.collection.objects.link(fill)
    fill.location = (-5.0, -5.0, 4.0)
    direction = Vector((0, 0, 0.8)) - fill.location
    fill.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    # Warm rim light
    rim_data = bpy.data.lights.new("RimLight", type="AREA")
    rim_data.energy = 180.0
    rim_data.color = (1.0, 0.85, 0.65)
    rim_data.size = 4.0
    rim = bpy.data.objects.new("RimLight", rim_data)
    scene.collection.objects.link(rim)
    rim.location = (4.0, 5.0, 3.5)
    direction = Vector((0, 0, 0.8)) - rim.location
    rim.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

def add_camera(scene, location, target, lens=45.0):
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.lens = lens
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = Vector(location)
    direction = Vector(target) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    return cam

def add_sand_ground(scene, z=0.0, size=30.0):
    bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, z))
    plane = bpy.context.active_object
    plane.name = "PreviewGround"
    box_uv_project(plane, scale=0.35)
    mat = make_textured_mat("PreviewSandMat", "desert_sand", metallic=0.0, normal_strength=0.8)
    assign_mat(plane, mat)
    return plane
