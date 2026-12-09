extends VarethTestCase
## Unit tests for SaveSystem: atomic writes, round-trip, backup fallback on corruption,
## newer-version rejection, and invalid-payload rejection.

const TEST_SAVE := "user://vareth_unit_test_save.json"


func after_each() -> void:
	SaveSystem.delete_save(TEST_SAVE)


func _sample_save(hp: float = 85.0) -> Dictionary:
	return {
		"version": SaveSystem.SAVE_VERSION,
		"zone_id": "eldoria_vault",
		"player": {"pos": [1.5, 0.05, -35.0], "yaw": 1.25, "hp": hp, "mana": 64.0},
		"checkpoint": {"zone_id": "eldoria_vault", "pos": [-3.8, 0.05, -33.2]},
		"inventory": {"items": [{"id": "health_potion", "count": 3}], "equipped_weapon": ""},
		"quests": {"eldoria_shards": {"state": 2, "progress": {"enter_vault": 1}}},
		"world_flags": {"barrier_vault_passage": true},
	}


func test_atomic_save_roundtrip_and_backup_recovery_on_corruption() -> void:
	var first := _sample_save(90.0)
	var second := _sample_save(42.0)
	check_eq(SaveSystem.save_atomic(TEST_SAVE, first), OK, "first save succeeds")
	check_eq(SaveSystem.save_atomic(TEST_SAVE, second), OK, "second save succeeds and rotates .bak")

	var loaded := SaveSystem.load_validated(TEST_SAVE)
	check(bool(loaded.get("ok", false)), "primary save loads")
	check(not bool(loaded.get("used_backup", true)), "used primary file")
	var data: Dictionary = loaded["data"]
	check(data["version"] is int and data["version"] == SaveSystem.SAVE_VERSION, "version decoded as int")
	check_near(float(data["player"]["hp"]), 42.0, 0.001, "latest HP loaded")
	check_eq(data["world_flags"]["barrier_vault_passage"], true, "world flags preserved")

	# Truncate primary file to simulate a crash mid-write; loader must recover from .bak.
	var f := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f.store_string("{\"version\": 1, \"zone_id\": \"broken")
	f.close()

	var recovered := SaveSystem.load_validated(TEST_SAVE)
	check(bool(recovered.get("ok", false)), "fell back to .bak after corruption")
	check(bool(recovered.get("used_backup", false)), "reported backup recovery")
	check_near(float((recovered["data"] as Dictionary)["player"]["hp"]), 90.0, 0.001, "backup HP recovered")


func test_newer_save_version_is_refused_and_invalid_payload_rejected() -> void:
	var invalid := {"version": 1, "zone_id": "eldoria"} # missing required keys
	check(SaveSystem.save_atomic(TEST_SAVE, invalid) != OK, "invalid payload refused by save_atomic")

	var future := _sample_save(100.0)
	future["version"] = SaveSystem.SAVE_VERSION + 5
	var f := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(future))
	f.close()

	var res := SaveSystem.load_validated(TEST_SAVE)
	check(not bool(res.get("ok", true)), "newer save version refused")
	check_eq(res.get("error", ""), "newer_version", "reports newer_version error")
