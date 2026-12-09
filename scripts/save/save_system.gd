class_name SaveSystem
extends RefCounted
## Crash-safe, versioned JSON save/load system.
## Writes atomically via `.tmp` + `.bak` backup, falls back to `.bak` if primary is corrupt,
## validates schema and version, and never serializes live engine Objects or Nodes.

const SAVE_VERSION := 2
const MANUAL_SLOT_PATH := "user://save_slot_1.json"
const AUTOSAVE_PATH := "user://autosave.json"
const REQUIRED_KEYS: Array[String] = [
	"version", "zone_id", "player", "inventory", "quests", "world_flags", "progression",
]


static func has_save(path: String) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


## Writes `data` atomically to `path` (temp file -> rotate old to .bak -> rename temp into place).
static func save_atomic(path: String, data: Dictionary) -> Error:
	var stamped := data.duplicate(true)
	stamped["version"] = SAVE_VERSION
	var problems := validate_data(stamped)
	if not problems.is_empty():
		push_warning("SaveSystem: refusing to save invalid payload: %s" % ", ".join(problems))
		return ERR_INVALID_DATA
	var abs_path := ProjectSettings.globalize_path(path)
	var parent_dir := abs_path.get_base_dir()
	var mk_err := DirAccess.make_dir_recursive_absolute(parent_dir)
	if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
		return mk_err
	var tmp_path := path + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	if not file.store_string(JSON.stringify(stamped, "\t")):
		file.close()
		return ERR_FILE_CANT_WRITE
	file.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_bak := ProjectSettings.globalize_path(path + ".bak")
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".bak"):
			DirAccess.remove_absolute(abs_bak) # Windows rename fails if destination exists
		var bak_err := DirAccess.rename_absolute(abs_path, abs_bak)
		if bak_err != OK:
			return bak_err
	return DirAccess.rename_absolute(abs_tmp, abs_path)


## Loads, migrates, and validates a save from `path`, falling back to `path + ".bak"` on failure.
## Returns `{"ok": true, "data": Dictionary, "used_backup": bool}` or `{"ok": false, "error": String}`.
static func load_validated(path: String) -> Dictionary:
	var saw_newer := false
	for idx in 2:
		var candidate := path if idx == 0 else path + ".bak"
		if not FileAccess.file_exists(candidate):
			continue
		var raw := FileAccess.get_file_as_string(candidate)
		var parser := JSON.new()
		if parser.parse(raw) != OK or not (parser.data is Dictionary):
			continue
		var data := parser.data as Dictionary
		if not data.has("version"):
			continue
		var version := int(data["version"])
		data["version"] = version
		if version < 1:
			continue
		if version > SAVE_VERSION:
			saw_newer = true
			continue
		while version < SAVE_VERSION:
			data = _migrate(data, version)
			version += 1
			data["version"] = version
		var problems := validate_data(data)
		if not problems.is_empty():
			continue
		return {"ok": true, "data": data, "used_backup": idx == 1}
	if saw_newer:
		return {"ok": false, "error": "newer_version"}
	return {"ok": false, "error": "no_valid_save"}


static func validate_data(data: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	for key in REQUIRED_KEYS:
		if not data.has(key):
			problems.append("missing key '%s'" % key)
	if not problems.is_empty():
		return problems
	if not (data["zone_id"] is String) or String(data["zone_id"]).is_empty():
		problems.append("zone_id must be a non-empty String")
	if not (data["player"] is Dictionary):
		problems.append("player must be a Dictionary")
	else:
		var p := data["player"] as Dictionary
		if not (p.get("pos", null) is Array) or (p["pos"] as Array).size() != 3:
			problems.append("player.pos must be a 3-element array")
		if not p.has("hp") or not p.has("mana"):
			problems.append("player must include hp and mana")
	if not (data["inventory"] is Dictionary):
		problems.append("inventory must be a Dictionary")
	if not (data["quests"] is Dictionary):
		problems.append("quests must be a Dictionary")
	if not (data["world_flags"] is Dictionary):
		problems.append("world_flags must be a Dictionary")
	if not (data["progression"] is Dictionary):
		problems.append("progression must be a Dictionary")
	return problems


static func _migrate(data: Dictionary, from_version: int) -> Dictionary:
	var out := data.duplicate(true)
	if from_version == 1:
		# v1 -> v2: add progression block and migrate single equipped_weapon into equipment map.
		if not out.has("progression") or not (out["progression"] is Dictionary):
			out["progression"] = {
				"level": 1,
				"xp": 0,
				"attribute_points": 0,
				"skill_points": 0,
				"attributes": {"vitality": 0, "intelligence": 0, "agility": 0, "strength": 0},
				"unlocked_skills": [],
			}
		if out.get("inventory", null) is Dictionary:
			var inv: Dictionary = out["inventory"]
			if not inv.has("equipment"):
				var eq_map: Dictionary = {}
				var weapon_id := String(inv.get("equipped_weapon", ""))
				if not weapon_id.is_empty():
					eq_map["weapon"] = weapon_id
				inv["equipment"] = eq_map
	return out


static func delete_save(path: String) -> void:
	for suffix: String in ["", ".bak", ".tmp"]:
		var full := path + suffix
		if FileAccess.file_exists(full):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(full))
