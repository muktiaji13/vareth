extends VarethTestCase
## Unit tests for QuestSystem and DialogueRunner (including graph validation).


func test_shipped_quests_load_validate_and_progress() -> void:
	var inv := InventorySystem.new()
	inv.load_default_items()
	var quests := QuestSystem.new()
	quests.load_default_quests()

	for path in QuestSystem.DEFAULT_QUEST_PATHS:
		var q := load(path) as QuestDefinition
		check(q != null, "quest loads: " + path)
		if q != null:
			check_eq(q.validate().size(), 0, "quest '%s' valid" % q.id)

	check_eq(quests.get_npc_marker(&"elder_rowan"), "!", "Rowan offers main quest")
	check(quests.start_quest(&"eldoria_shards", inv), "started main quest")
	check_eq(quests.get_npc_marker(&"elder_rowan"), "", "marker clears while active")
	check(not quests.is_ready_to_turn_in(&"eldoria_shards"), "not ready yet")

	quests.notify_zone_entered(&"eldoria_vault")
	check(not quests.is_ready_to_turn_in(&"eldoria_shards"), "still needs boss defeat")
	quests.notify_boss_defeated(&"fractured_warden")
	check(quests.is_ready_to_turn_in(&"eldoria_shards"), "ready to turn in after boss")
	check_eq(quests.get_npc_marker(&"elder_rowan"), "?", "Rowan shows turn-in marker")

	var snapshot := quests.to_dict()
	var restored := QuestSystem.new()
	restored.load_default_quests()
	restored.from_dict(snapshot)
	check(restored.is_ready_to_turn_in(&"eldoria_shards"), "serialized quest stays ready to turn in")
	check(restored.complete_quest(&"eldoria_shards", inv), "completing quest succeeds")
	check_eq(restored.get_state(&"eldoria_shards"), QuestSystem.QuestState.COMPLETED, "marked completed")
	check(inv.has_item(&"warden_blade", 1), "Warden's Blade rewarded")
	check_eq(inv.get_count(&"health_potion"), 2, "reward health potions added")
	check_eq(restored.get_npc_marker(&"elder_rowan"), "!", "Rowan immediately offers follow-up branching quest")
	check(restored.start_quest(&"fate_of_the_shard", inv), "follow-up branching quest can be accepted")
	check(not restored.is_ready_to_turn_in(&"fate_of_the_shard"),
			"fate_of_the_shard is NOT ready without origin_shard_eldoria")
	inv.add_item(&"origin_shard_eldoria", 1)
	restored.sync_inventory(inv)
	check(restored.is_ready_to_turn_in(&"fate_of_the_shard"),
			"fate_of_the_shard ready to turn in once player holds Origin Shard")
	check(restored.complete_quest(&"fate_of_the_shard", inv, "restoration"), "completed Restoration branch")
	check_eq(inv.get_count(&"origin_shard_eldoria"), 0, "Origin Shard consumed on turn-in")
	check(inv.has_item(&"warden_aegis", 1), "Restoration branch rewarded Warden's Aegis")
	check_eq(restored.get_npc_marker(&"elder_rowan"), "", "Rowan marker clears once all quests done")

	inv.free()
	quests.free()
	restored.free()


func test_collect_quest_syncs_and_consumes_items_on_turn_in() -> void:
	var inv := InventorySystem.new()
	inv.load_default_items()
	var quests := QuestSystem.new()
	quests.load_default_quests()

	# Picking up an herb BEFORE accepting Kael's quest should still count when accepted.
	inv.add_item(&"moonleaf_herb", 1)
	check(quests.start_quest(&"woods_herbs", inv), "started Kael's quest")
	check_eq(quests.get_objective_progress(&"woods_herbs", &"gather_moonleaf"), 1, "pre-collected herb counted")
	check(not quests.is_ready_to_turn_in(&"woods_herbs"), "still needs 1 more herb")

	inv.add_item(&"moonleaf_herb", 1)
	quests.sync_inventory(inv)
	check(quests.is_ready_to_turn_in(&"woods_herbs"), "2 herbs -> ready to turn in")
	check(quests.complete_quest(&"woods_herbs", inv), "turn in succeeds")
	check_eq(inv.get_count(&"moonleaf_herb"), 0, "herbs consumed on turn-in")
	check_eq(inv.get_count(&"mana_potion"), 2, "reward mana potions granted")

	inv.free()
	quests.free()


func test_shipped_dialogue_graphs_validate_cleanly_and_invalid_graphs_fail() -> void:
	var strings := DialogueRunner.load_json(DialogueRunner.STRINGS_PATH)
	check(not strings.is_empty(), "strings_en.json loads")
	for path in [
		"res://data/dialogue/elder_rowan.json",
		"res://data/dialogue/kael_apothecary.json",
		"res://data/dialogue/scout_veyra.json",
		"res://data/dialogue/envoy_lyra.json",
		"res://data/dialogue/origin_nexus.json",
	]:
		var graph := DialogueRunner.load_json(path)
		var problems := DialogueRunner.validate_graph(graph, strings)
		check_eq(problems.size(), 0, "%s validates cleanly (%s)" % [path, ", ".join(problems)])

	# Negative control: dead end + broken link + missing string ID + unknown action must be flagged.
	var broken := {
		"start": "missing_start",
		"nodes": {
			"dead": {"speaker": "Test", "line": "NO_SUCH_KEY"},
			"bad_link": {
				"speaker": "Test",
				"line": "ROWAN_INTRO",
				"actions": [{"complete_quest_brach": ["fate_of_the_shard", "restoration"]}],
				"next": "nowhere",
			},
			"bad_choice_action": {
				"speaker": "Test",
				"line": "ROWAN_INTRO",
				"choices": [
					{"text": "OPT_FAREWELL", "to": "end", "actions": [{"give_item": "not_an_array"}]},
				],
			},
			"end": {"end": true},
		},
	}
	var broken_problems := DialogueRunner.validate_graph(broken, strings)
	check(broken_problems.size() >= 6,
			"validator caught start, dead end, missing string, bad link, unknown action, and malformed action (%d)" % broken_problems.size())


func test_dialogue_walkthrough_sets_flags_gives_gift_once_and_runs_quests() -> void:
	var ws := WorldState.new()
	var inv := InventorySystem.new()
	inv.load_default_items()
	var quests := QuestSystem.new()
	quests.load_default_quests()

	# Kael first talk: gives 2 Health Potions once, then offers quest.
	var kael := DialogueRunner.new()
	check(kael.load_dialogue("res://data/dialogue/kael_apothecary.json"), "Kael dialogue loads")
	kael.bind_context(ws, quests, inv)
	var step := kael.start()
	check_eq(step["id"], "intro_gift", "first visit starts at intro_gift")
	check_eq(inv.get_count(&"health_potion"), 2, "Kael gifted 2 health potions")
	step = kael.advance()
	check_eq(step["id"], "quest_offer", "advances to quest_offer")
	step = kael.choose(step["choices"][1]) # "Not right now."
	check(step["end"], "ended cleanly")

	# Second talk: must NOT gift potions a second time!
	step = kael.start()
	check_eq(step["id"], "quest_offer", "second visit skips intro_gift")
	check_eq(inv.get_count(&"health_potion"), 2, "gift was not duplicated")

	# Rowan walkthrough: accept -> active -> turn in -> after.
	var rowan := DialogueRunner.new()
	check(rowan.load_dialogue("res://data/dialogue/elder_rowan.json"), "Rowan dialogue loads")
	rowan.bind_context(ws, quests, inv)
	step = rowan.start()
	check_eq(step["id"], "intro", "Rowan starts at intro")
	step = rowan.choose(step["choices"][1]) # "I'll clear the Sunken Vault."
	check_eq(quests.get_state(&"eldoria_shards"), QuestSystem.QuestState.ACTIVE, "accepting starts main quest")
	step = rowan.advance()
	check(step["end"], "accepted line finishes cleanly")

	step = rowan.start()
	check_eq(step["id"], "active", "shows active reminder while quest in progress")

	quests.notify_zone_entered(&"eldoria_vault")
	quests.notify_boss_defeated(&"fractured_warden")
	step = rowan.start()
	check_eq(step["id"], "turn_in", "routes to turn_in when ready")
	step = rowan.choose(step["choices"][0])
	check(step["end"], "turn_in completes dialogue")
	check_eq(quests.get_state(&"eldoria_shards"), QuestSystem.QuestState.COMPLETED, "main quest completed")
	check(inv.has_item(&"warden_blade", 1), "received Warden's Blade")
	check(ws.has_flag("eldoria_saved"), "world flag set")

	step = rowan.start()
	check_eq(step["id"], "after", "post-completion dialogue routed")

	ws.free()
	inv.free()
	quests.free()


func test_kael_gift_and_herbs_quest_remain_reachable_after_faction_choice() -> void:
	for faction in ["restoration", "arcanists"]:
		var ws := WorldState.new()
		var inv := InventorySystem.new()
		inv.load_default_items()
		var quests := QuestSystem.new()
		quests.load_default_quests()
		ws.set_flag("faction_choice", faction)

		var kael := DialogueRunner.new()
		check(kael.load_dialogue("res://data/dialogue/kael_apothecary.json"), "Kael loads for " + faction)
		kael.bind_context(ws, quests, inv)

		# First visit after faction choice still grants Kael's welcome gift and offers woods_herbs.
		var step := kael.start()
		check_eq(step["id"], "intro_gift", "Kael intro_gift not shadowed by faction_choice=%s" % faction)
		check_eq(inv.get_count(&"health_potion"), 2, "Kael still gifts 2 health potions (%s)" % faction)
		step = kael.advance()
		check_eq(step["id"], "quest_offer", "advances to quest_offer (%s)" % faction)
		step = kael.choose(step["choices"][1]) # decline for now -> test post-gift faction greeting
		check(step["end"], "ended cleanly (%s)" % faction)

		# Second visit shows faction reaction, AND still exposes OPT_ACCEPT_HERBS while woods_herbs is available!
		step = kael.start()
		check_eq(step["id"], "chose_" + faction, "routes to chose_%s after gift" % faction)
		var choices: Array = step["choices"]
		check(choices.size() >= 2, "chose_%s exposes herb quest choice + farewell" % faction)
		step = kael.choose(choices[0]) # OPT_ACCEPT_HERBS
		check_eq(step["id"], "accepted", "accepting herbs from chose_%s goes to accepted" % faction)
		check_eq(quests.get_state(&"woods_herbs"), QuestSystem.QuestState.ACTIVE,
				"woods_herbs activated after faction_choice=%s" % faction)

		ws.free()
		inv.free()
		quests.free()
