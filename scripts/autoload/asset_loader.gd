extends Node

const MODEL_DIR := "res://assets/models/"
const TEXTURE_DIR := "res://assets/textures/"
const UI_DIR := "res://assets/ui/"

const MATERIAL_TEXTURE_MAP := {
	"mudbrick": ["mudbrick"],
	"adobe": ["adobe"],
	"wood": ["wood"],
	"sandbag": ["adobe", "desert_sand"],
	"stone": ["stone"],
	"concrete": ["bunker_concrete", "stone"],
	"reinforced": ["bunker_concrete", "armor_metal"],
	"steel": ["armor_metal"],
	"bunker": ["bunker_concrete"],
	"crate": ["wood"],
	"barrel": ["armor_metal"],
	"desert_sand": ["desert_sand"],
	"banner": ["banner_skull"]
}

var _scene_cache: Dictionary = {}
var _texture_cache: Dictionary = {}
var _material_cache: Dictionary = {}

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
	mat.roughness = 0.84
	mat.metallic = 0.05
	if mat_id == "steel":
		mat.metallic = 0.65
		mat.roughness = 0.34
	elif mat_id == "bunker" or mat_id == "reinforced":
		mat.metallic = 0.2
		mat.roughness = 0.72
	elif mat_id == "barrel":
		mat.metallic = 0.45
		mat.roughness = 0.4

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
		mat.albedo_color = Color.WHITE if mat_id != "barrel" and mat_id != "sandbag" else base_color.lightened(0.25)
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3(0.48, 0.48, 0.48)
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
