extends Node

const MODEL_DIR := "res://assets/models/"
const TEXTURE_DIR := "res://assets/textures/"
const UI_DIR := "res://assets/ui/"
const TOON_SHADER_PATH := "res://assets/shaders/stylized_toon.gdshader"
const TOON_FADE_SHADER_PATH := "res://assets/shaders/stylized_toon_fade.gdshader"
const INK_OUTLINE_SHADER_PATH := "res://assets/shaders/ink_outline.gdshader"

const MATERIAL_TEXTURE_MAP := {
	"mudbrick": ["mudbrick"],
	"adobe": ["adobe"],
	"sandstone": ["sandstone_mesa", "stone"],
	"brick": ["mudbrick", "stone"],
	"wood": ["wood"],
	"thatch": ["burlap", "wood"],
	"sandbag": ["burlap", "adobe"],
	"stone": ["stone"],
	"concrete": ["bunker_concrete", "stone"],
	"reinforced": ["bunker_concrete", "armor_metal"],
	"corrugated": ["armor_metal", "bunker_concrete"],
	"steel": ["armor_metal"],
	"iron": ["armor_metal"],
	"bunker": ["bunker_concrete"],
	"glass": ["stone"],
	"crate": ["wood"],
	"barrel": ["armor_metal"],
	"desert_sand": ["desert_sand"],
	"banner": ["banner_skull"]
}

var _scene_cache: Dictionary = {}
var _texture_cache: Dictionary = {}
var _material_cache: Dictionary = {}
var _toon_shader: Shader = null
var _toon_fade_shader: Shader = null
var _ink_shader: Shader = null
var _outline_mat_cache: Dictionary = {}

func _get_toon_shader() -> Shader:
	if _toon_shader == null and ResourceLoader.exists(TOON_SHADER_PATH):
		_toon_shader = ResourceLoader.load(TOON_SHADER_PATH) as Shader
	return _toon_shader

func _get_toon_fade_shader() -> Shader:
	if _toon_fade_shader == null and ResourceLoader.exists(TOON_FADE_SHADER_PATH):
		_toon_fade_shader = ResourceLoader.load(TOON_FADE_SHADER_PATH) as Shader
	return _toon_fade_shader

func _get_ink_shader() -> Shader:
	if _ink_shader == null and ResourceLoader.exists(INK_OUTLINE_SHADER_PATH):
		_ink_shader = ResourceLoader.load(INK_OUTLINE_SHADER_PATH) as Shader
	return _ink_shader

func get_outline_material(outline_width: float = 0.024) -> ShaderMaterial:
	var key := snappedf(outline_width, 0.001)
	if _outline_mat_cache.has(key):
		return _outline_mat_cache[key]
	var sh := _get_ink_shader()
	if sh == null:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("outline_color", Color(0.141, 0.082, 0.043, 1.0)) # #24150B dark umber
	mat.set_shader_parameter("outline_width", outline_width)
	mat.set_shader_parameter("distance_scale", 0.00075)
	_outline_mat_cache[key] = mat
	return mat

func convert_material_to_toon(src_mat: Material, outline_width: float = 0.024) -> ShaderMaterial:
	var sh := _get_toon_shader()
	if sh == null:
		return null
	var tmat := ShaderMaterial.new()
	tmat.shader = sh

	var mat_name := src_mat.resource_name.to_lower() if src_mat != null else ""
	var skip_outline := mat_name.contains("eyew") or mat_name.contains("pupil")

	if src_mat is StandardMaterial3D:
		var sm: StandardMaterial3D = src_mat
		tmat.set_shader_parameter("albedo_color", sm.albedo_color)
		if sm.albedo_texture != null:
			tmat.set_shader_parameter("albedo_texture", sm.albedo_texture)
			tmat.set_shader_parameter("use_albedo_texture", true)
		else:
			tmat.set_shader_parameter("use_albedo_texture", false)
		if sm.normal_enabled and sm.normal_texture != null:
			tmat.set_shader_parameter("normal_texture", sm.normal_texture)
			tmat.set_shader_parameter("use_normal_texture", true)
			tmat.set_shader_parameter("normal_strength", clampf(sm.normal_scale, 0.2, 1.4))
		else:
			tmat.set_shader_parameter("use_normal_texture", false)
		tmat.set_shader_parameter("roughness_val", clampf(sm.roughness, 0.65, 1.0))
		tmat.set_shader_parameter("uv1_scale", sm.uv1_scale)
		tmat.set_shader_parameter("use_triplanar", sm.uv1_triplanar)
	else:
		tmat.set_shader_parameter("albedo_color", Color.WHITE)
		tmat.set_shader_parameter("use_albedo_texture", false)
		tmat.set_shader_parameter("use_normal_texture", false)

	if outline_width > 0.001 and not skip_outline:
		var omat := get_outline_material(outline_width)
		if omat != null:
			tmat.next_pass = omat

	return tmat

func apply_stylized_toon_to_node(node: Node, outline_width: float = 0.024) -> Array[ShaderMaterial]:
	var mats: Array[ShaderMaterial] = []
	_apply_toon_recursive(node, outline_width, mats)
	return mats

func _apply_toon_recursive(node: Node, outline_width: float, out_mats: Array[ShaderMaterial]) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node
		if mi.material_override != null:
			if mi.material_override is ShaderMaterial:
				out_mats.append(mi.material_override as ShaderMaterial)
			else:
				var tm := convert_material_to_toon(mi.material_override, outline_width)
				if tm != null:
					mi.material_override = tm
					out_mats.append(tm)
		elif mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var active_mat := mi.get_active_material(s)
				if active_mat is ShaderMaterial:
					out_mats.append(active_mat as ShaderMaterial)
				else:
					var tm := convert_material_to_toon(active_mat, outline_width)
					if tm != null:
						mi.set_surface_override_material(s, tm)
						out_mats.append(tm)
	for child in node.get_children():
		_apply_toon_recursive(child, outline_width, out_mats)

func prepare_toon_material_for_fade(tmat: ShaderMaterial) -> void:
	if tmat == null:
		return
	var fade_sh := _get_toon_fade_shader()
	if fade_sh == null:
		return
	var col = tmat.get_shader_parameter("albedo_color")
	var tex = tmat.get_shader_parameter("albedo_texture")
	var use_tex = tmat.get_shader_parameter("use_albedo_texture")
	var uv_sc = tmat.get_shader_parameter("uv1_scale")
	var use_trip = tmat.get_shader_parameter("use_triplanar")
	tmat.next_pass = null
	tmat.shader = fade_sh
	if col != null:
		tmat.set_shader_parameter("albedo_color", col)
	if tex != null:
		tmat.set_shader_parameter("albedo_texture", tex)
	if use_tex != null:
		tmat.set_shader_parameter("use_albedo_texture", use_tex)
	if uv_sc != null:
		tmat.set_shader_parameter("uv1_scale", uv_sc)
	if use_trip != null:
		tmat.set_shader_parameter("use_triplanar", use_trip)
	tmat.set_shader_parameter("alpha", 1.0)

func instantiate_model(aliases: Array[String], target_height: float = 0.0) -> Node3D:
	for alias in aliases:
		var scene := _load_model_scene(alias)
		if scene != null:
			var inst := scene.instantiate()
			if inst is Node3D:
				if target_height > 0.0:
					_normalize_model_to_height(inst, target_height)
				return inst
	return null

func instantiate_model_fit_box(aliases: Array[String], target_size: Vector3) -> Node3D:
	for alias in aliases:
		var scene := _load_model_scene(alias)
		if scene != null:
			var inst := scene.instantiate()
			if inst is Node3D:
				_normalize_model_to_box(inst, target_size)
				return inst
	return null

func _load_model_scene(name_or_file: String) -> PackedScene:
	var candidates: Array[String] = []
	if name_or_file.ends_with(".glb") or name_or_file.ends_with(".gltf") or name_or_file.ends_with(".tscn"):
		candidates.append(MODEL_DIR + name_or_file)
	else:
		candidates.append(MODEL_DIR + name_or_file + ".glb")
		candidates.append(MODEL_DIR + name_or_file + ".gltf")
		candidates.append(MODEL_DIR + name_or_file + ".tscn")
	for path in candidates:
		if _scene_cache.has(path):
			return _scene_cache[path]
		if ResourceLoader.exists(path):
			var res := ResourceLoader.load(path)
			if res is PackedScene:
				_scene_cache[path] = res
				return res
	return null

func load_texture(aliases: Array[String], subdir: String = "textures") -> Texture2D:
	var base_dir := TEXTURE_DIR if subdir == "textures" else UI_DIR
	for alias in aliases:
		var candidates: Array[String] = []
		if alias.ends_with(".png") or alias.ends_with(".jpg") or alias.ends_with(".webp"):
			candidates.append(base_dir + alias)
		else:
			candidates.append(base_dir + alias + ".png")
			candidates.append(base_dir + alias + ".jpg")
			candidates.append(base_dir + alias + ".webp")
		for path in candidates:
			if _texture_cache.has(path):
				return _texture_cache[path]
			if ResourceLoader.exists(path):
				var res := ResourceLoader.load(path)
				if res is Texture2D:
					_texture_cache[path] = res
					return res
	return null

func get_block_material(mat_id: String, base_color: Color) -> StandardMaterial3D:
	if _material_cache.has(mat_id):
		return _material_cache[mat_id]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = base_color
	mat.roughness = 0.88
	mat.metallic = 0.0
	if mat_id == "steel":
		mat.metallic = 0.25
		mat.roughness = 0.55
	elif mat_id == "bunker" or mat_id == "reinforced":
		mat.metallic = 0.1
		mat.roughness = 0.78
	elif mat_id == "barrel":
		mat.metallic = 0.15
		mat.roughness = 0.65

	var tex_keys: Array = MATERIAL_TEXTURE_MAP.get(mat_id, [mat_id])
	var albedo_aliases: Array[String] = []
	var normal_aliases: Array[String] = []
	var rough_aliases: Array[String] = []
	for k in tex_keys:
		albedo_aliases.append(str(k) + "_albedo")
		albedo_aliases.append(str(k))
		normal_aliases.append(str(k) + "_normal")
		rough_aliases.append(str(k) + "_roughness")

	var albedo_tex := load_texture(albedo_aliases, "textures")
	if albedo_tex != null:
		mat.albedo_texture = albedo_tex
		match mat_id:
			"barrel":
				mat.albedo_color = base_color.lightened(0.18)
			"sandbag":
				mat.albedo_color = Color(0.92, 0.87, 0.78)
			"brick":
				mat.albedo_color = Color(0.86, 0.64, 0.54)
			"sandstone":
				mat.albedo_color = Color(0.96, 0.92, 0.85)
			"adobe":
				mat.albedo_color = Color(0.94, 0.90, 0.83)
			"wood":
				mat.albedo_color = Color(0.94, 0.89, 0.82)
			"thatch":
				mat.albedo_color = Color(0.90, 0.84, 0.68)
			"glass":
				mat.albedo_color = Color(0.62, 0.78, 0.84)
			_:
				mat.albedo_color = Color(0.95, 0.93, 0.89)
		mat.uv1_triplanar = true
		var tile := 0.42
		if mat_id in ["wood", "thatch", "brick", "mudbrick"]:
			tile = 0.48
		elif mat_id in ["sandstone", "adobe", "stone"]:
			tile = 0.38
		mat.uv1_scale = Vector3(tile, tile, tile)
	var normal_tex := load_texture(normal_aliases, "textures")
	if normal_tex != null:
		mat.normal_enabled = true
		mat.normal_texture = normal_tex
		mat.normal_scale = 0.95
	var rough_tex := load_texture(rough_aliases, "textures")
	if rough_tex != null:
		mat.roughness_texture = rough_tex
	_material_cache[mat_id] = mat
	return mat

func _normalize_model_to_height(root: Node3D, target_height: float) -> void:
	var aabb := _compute_aabb(root)
	if aabb.size.y > 0.001:
		var s := target_height / aabb.size.y
		root.scale = Vector3(s, s, s)
		root.position.y -= aabb.position.y * s

func _normalize_model_to_box(root: Node3D, target_size: Vector3) -> void:
	var aabb := _compute_aabb(root)
	if aabb.size.x > 0.001 and aabb.size.y > 0.001 and aabb.size.z > 0.001:
		var sx := target_size.x / aabb.size.x
		var sy := target_size.y / aabb.size.y
		var sz := target_size.z / aabb.size.z
		root.scale = Vector3(sx, sy, sz)
		var center := aabb.position + aabb.size * 0.5
		root.position = Vector3(-center.x * sx, -center.y * sy, -center.z * sz)

func _compute_aabb(node: Node) -> AABB:
	var result := AABB()
	var has_any := false
	if node is MeshInstance3D and node.mesh != null:
		result = node.mesh.get_aabb()
		has_any = true
	for child in node.get_children():
		var ca := _compute_aabb(child)
		if ca.size.length() > 0.0001:
			if not has_any:
				result = ca
				has_any = true
			else:
				result = result.merge(ca)
	return result
