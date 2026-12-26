extends Node

var weapons: Array = []
var weapons_by_id: Dictionary = {}
var materials: Dictionary = {}
var levels: Array = []
var bosses: Array = []
var economy: Dictionary = {}

func _ready() -> void:
	weapons = _load_json("res://data/weapons.json", [])
	for w in weapons:
		weapons_by_id[w["id"]] = w
	materials = _load_json("res://data/materials.json", {})
	levels = _load_json("res://data/levels.json", [])
	bosses = _load_json("res://data/bosses.json", [])
	economy = _load_json("res://data/economy.json", {})

func _load_json(path: String, fallback):
	if not FileAccess.file_exists(path):
		push_warning("GameData: Missing file " + path)
		return fallback
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return fallback
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed == null:
		push_warning("GameData: Failed to parse " + path)
		return fallback
	return parsed

func get_weapon(id: String) -> Dictionary:
	return weapons_by_id.get(id, weapons[0] if weapons.size() > 0 else {})

func get_level(level_num: int) -> Dictionary:
	var idx := clampi(level_num - 1, 0, max(0, levels.size() - 1))
	if levels.is_empty():
		return {"level": 1, "name": "Desert Ribat", "archetype": "desert_ribat", "materials": ["mudbrick", "wood"], "figures": 6, "shot_budget": 10, "stronghold_hp": 1000, "armor": 200, "base_dinar": 100, "difficulty_factor": 1.0, "is_boss": false, "boss_index": -1}
	return levels[idx]

func get_material(mat_id: String) -> Dictionary:
	return materials.get(mat_id, materials.get("mudbrick", {"name": "Mudbrick", "hp": 110, "mass": 2.2, "friction": 0.85, "bounce": 0.05, "color": "#C68642", "armor": 0}))

func get_boss_for_level(level_num: int) -> Dictionary:
	for b in bosses:
		if int(b.get("level", -1)) == level_num:
			return b
	return {}
