extends CombatTestCase
## Player attacks, dodge, taking hits and dying.


func _ready_player(position: Vector3 = Vector3(0, 0.05, 0)) -> PlayerController:
	var player := spawn_player(position)
	if player.saber_kit != null:
		player.saber_kit.auto_extra_attack = false # legacy Phase 2 raw-melee checks
	await ticks(15)
	return player


# --- Attacks ----------------------------------------------------------------

func test_light_attack_hits_a_target_in_front_exactly_once() -> void:
	var player := await _ready_player()
	var dummy := spawn_dummy(Vector3(0, 0, -1.3))
	var landed: Array = []
	player.hit_landed.connect(func(_h: Hurtbox, info: DamageInfo) -> void: landed.append(info.amount))
	player.input.press_combat(&"attack_light")
	await ticks(40)
	check_near(dummy_health(dummy).current, 90.0, 0.001, "one 10 damage hit despite a multi-tick active window")
	check_eq(landed.size(), 1, "hit_landed emitted once per swing")


func test_attack_misses_targets_out_of_reach_and_behind() -> void:
	var player := await _ready_player()
	var far := spawn_dummy(Vector3(0, 0, -5.0))
	var behind := spawn_dummy(Vector3(0, 0, 1.5))
	player.input.press_combat(&"attack_light")
	await ticks(40)
	check_near(dummy_health(far).current, 100.0, 0.001, "too far away")
	check_near(dummy_health(behind).current, 100.0, 0.001, "behind the player")


func test_attack_has_a_windup_before_damage() -> void:
	var player := await _ready_player()
	var dummy := spawn_dummy(Vector3(0, 0, -1.3))
	player.input.press_combat(&"attack_light")
	await ticks(3) # 0.05 s: inside the 0.10 s windup
	check_near(dummy_health(dummy).current, 100.0, 0.001, "no damage during windup")
	check_eq(player.state_machine.current_name, &"Attack", "attacking")
	await ticks(30)
	check_near(dummy_health(dummy).current, 90.0, 0.001, "damage lands afterwards")


func test_light_combo_chains_three_hits_with_rising_damage() -> void:
	var player := await _ready_player()
	var dummy := spawn_dummy(Vector3(0, 0, -1.3))
	var attacks := count_state_entries(player, &"Attack")
	for i in 3:
		player.input.press_combat(&"attack_light")
		await ticks(20)
	await ticks(30)
	check_eq(attacks[0], 3, "three swings")
	check_near(dummy_health(dummy).current, 100.0 - 10.0 - 10.0 - 14.0, 0.001, "10 + 10 + 14 damage")
	check_eq(player.state_machine.current_name, &"Idle", "combo ends in Idle")
	# The chain is over: the next press starts again at the first hit.
	player.input.press_combat(&"attack_light")
	await ticks(40)
	check_near(dummy_health(dummy).current, 100.0 - 34.0 - 10.0, 0.001, "fresh combo starts at hit one")


func test_press_during_the_swing_is_buffered_into_the_next_hit() -> void:
	var player := await _ready_player()
	var dummy := spawn_dummy(Vector3(0, 0, -1.3))
	player.input.press_combat(&"attack_light")
	await ticks(8) # inside the active window
	player.input.press_combat(&"attack_light")
	await ticks(60)
	check_near(dummy_health(dummy).current, 80.0, 0.001, "buffered press produced the second hit")


func test_heavy_attack_deals_more_damage_and_staggers_longer() -> void:
	var player := await _ready_player()
	var dummy := spawn_dummy(Vector3(0, 0, -1.4))
	var infos: Array = []
	player.hit_landed.connect(func(_h: Hurtbox, info: DamageInfo) -> void: infos.append(info))
	player.input.press_combat(&"attack_heavy")
	await ticks(60)
	check_near(dummy_health(dummy).current, 72.0, 0.001, "28 damage")
	check_eq(infos.size(), 1, "one hit")
	if infos.size() == 1:
		check_near(infos[0].stagger_time, 0.7, 0.001, "heavy hit staggers for 0.7 s")
		check(infos[0].knockback.z < 0.0, "knockback pushes away from the player (-Z)")


func test_facing_is_locked_during_an_attack() -> void:
	var player := await _ready_player()
	player.input.press_combat(&"attack_light")
	await ticks(2)
	var facing := player.get_facing_direction()
	player.input.move_vector = Vector2(1, 0)
	await ticks(10)
	check(player.get_facing_direction().dot(facing) > 0.99, "model does not turn mid-swing")


func test_attacks_cannot_start_in_the_air() -> void:
	var player := spawn_player(Vector3(0, 6.0, 0))
	await ticks(5)
	var attacks := count_state_entries(player, &"Attack")
	player.input.press_combat(&"attack_light")
	await ticks(10)
	check_eq(attacks[0], 0, "no air attack in this phase")


func test_attack_swing_visual_follows_the_hitbox() -> void:
	var player := await _ready_player()
	check(not player.swing_visual.visible, "hidden at rest")
	player.input.press_combat(&"attack_light")
	var seen_visible := false
	for i in 30:
		await tree.physics_frame
		seen_visible = seen_visible or player.swing_visual.visible
	check(seen_visible, "visible while the hitbox is live")
	await ticks(30)
	check(not player.swing_visual.visible, "hidden again afterwards")


# --- Dodge ------------------------------------------------------------------

func test_dodge_invulnerability_window_matches_config() -> void:
	var player := await _ready_player()
	var cfg := player.combat
	player.input.press_combat(&"dodge")
	var invulnerable_ticks := 0
	var dodge_ticks := 0
	for i in 60:
		await tree.physics_frame
		if player.state_machine.current_name == &"Dodge":
			dodge_ticks += 1
			if player.health.is_invulnerable():
				invulnerable_ticks += 1
	var expected := (cfg.dodge_iframe_end - cfg.dodge_iframe_start) * 60.0
	check_near(invulnerable_ticks, expected, 2.0, "i-frame ticks (%d of %d dodge ticks)" % [invulnerable_ticks, dodge_ticks])
	check_near(dodge_ticks, cfg.dodge_duration * 60.0, 2.0, "dodge duration in ticks")
	check(not player.health.is_invulnerable(), "vulnerable again after the dodge")


func test_hit_inside_the_i_frame_window_is_ignored() -> void:
	var player := await _ready_player()
	var attacker := spawn_dummy(Vector3(0, 0, -3))
	player.input.press_combat(&"dodge")
	await ticks(10) # 0.17 s: inside 0.04 - 0.30 s
	check_eq(player.state_machine.current_name, &"Dodge", "still dodging")
	check(player.hurtbox.receive_hit(make_attack(10.0), attacker, Vector3.BACK) == null, "hit ignored")
	check_near(player.health.current, 100.0, 0.001, "no damage taken")
	check_eq(player.state_machine.current_name, &"Dodge", "an ignored hit does not interrupt the roll")


func test_hit_before_the_i_frames_start_lands_and_interrupts_the_dodge() -> void:
	var player := await _ready_player()
	var attacker := spawn_dummy(Vector3(0, 0, -3))
	player.input.press_combat(&"dodge")
	await ticks(1) # 0.017 s: before the 0.04 s i-frame start
	check_eq(player.state_machine.current_name, &"Dodge", "dodging")
	check(player.hurtbox.receive_hit(make_attack(10.0), attacker, Vector3.BACK) != null, "hit lands")
	await ticks(2)
	check_eq(player.state_machine.current_name, &"Hit", "dodge interrupted by the hit")
	check_near(player.health.current, 90.0, 0.001, "the 10 damage was taken")


func test_hit_after_the_dodge_ends_lands() -> void:
	var player := await _ready_player()
	var attacker := spawn_dummy(Vector3(0, 0, -3))
	player.input.press_combat(&"dodge")
	await ticks(35) # 0.58 s: past the 0.45 s roll
	check(player.state_machine.current_name != &"Dodge", "dodge over")
	check(player.hurtbox.receive_hit(make_attack(10.0), attacker, Vector3.BACK) != null, "hit lands")
	check_near(player.health.current, 90.0, 0.001, "10 damage taken")


func test_dodge_moves_the_player_in_the_input_direction() -> void:
	var player := await _ready_player()
	var start := player.global_position
	player.input.move_vector = Vector2(1, 0)
	player.input.press_combat(&"dodge")
	await ticks(35)
	var moved := player.global_position - start
	check(moved.x > 2.0 and moved.x < 3.6, "rolled about 2.7 m to +X (%.2f m)" % moved.x)
	check(absf(moved.z) < 0.3, "no sideways drift")


func test_dodge_without_input_rolls_forward() -> void:
	var player := await _ready_player()
	var start := player.global_position
	player.input.press_combat(&"dodge")
	await ticks(35)
	check(player.global_position.z < start.z - 2.0, "rolled in the facing direction (-Z)")


func test_dodge_cooldown_blocks_immediate_repeat() -> void:
	var player := await _ready_player()
	var dodges := count_state_entries(player, &"Dodge")
	player.input.press_combat(&"dodge")
	await wait_until(func() -> bool: return player.state_machine.current_name != &"Dodge" and dodges[0] == 1, 60)
	player.input.press_combat(&"dodge")
	await ticks(5) # well inside the 0.35 s cooldown
	check_eq(dodges[0], 1, "cooldown prevents an instant second dodge")
	await ticks(40)
	player.input.press_combat(&"dodge")
	await ticks(3)
	check_eq(dodges[0], 2, "dodge works again after the cooldown")


func test_dodge_can_cancel_attack_recovery() -> void:
	var player := await _ready_player()
	player.input.press_combat(&"attack_light")
	await ticks(14) # past windup + active, in recovery
	player.input.press_combat(&"dodge")
	await ticks(3)
	check_eq(player.state_machine.current_name, &"Dodge", "dodge interrupts recovery")


# --- Taking damage ------------------------------------------------------------

func test_taking_a_hit_flinches_knocks_back_and_grants_grace() -> void:
	var player := await _ready_player()
	var attacker := spawn_dummy(Vector3(0, 0, -3))
	var attack := make_attack(15.0, 6.0, 0.3)
	var info := player.hurtbox.receive_hit(attack, attacker, Vector3(0, 0, 1))
	check(info != null, "hit landed")
	check_near(player.health.current, 85.0, 0.001, "15 damage taken")
	await ticks(1)
	check_eq(player.state_machine.current_name, &"Hit", "flinching")
	check(player.velocity.z > 1.0, "knocked back along +Z (vz %.2f)" % player.velocity.z)
	check(player.hurtbox.receive_hit(attack, attacker, Vector3.BACK) == null, "grace period blocks a second hit")
	await ticks(45)
	check_eq(player.state_machine.current_name, &"Idle", "recovers to Idle")
	await ticks(10)
	check(player.hurtbox.receive_hit(attack, attacker, Vector3.BACK) != null, "vulnerable after the grace period")


func test_being_hit_interrupts_an_attack() -> void:
	var player := await _ready_player()
	var attacker := spawn_dummy(Vector3(0, 0, -3))
	var target := spawn_dummy(Vector3(0, 0, -1.3))
	player.input.press_combat(&"attack_light")
	await ticks(4)
	player.hurtbox.receive_hit(make_attack(5.0, 2.0, 0.3), attacker, Vector3.BACK)
	await ticks(2)
	check_eq(player.state_machine.current_name, &"Hit", "attack interrupted")
	check(not player.hitbox.is_active(), "hitbox switched off")
	await ticks(40)
	check_near(dummy_health(target).current, 100.0, 0.001, "interrupted swing never dealt damage")


func test_dying_disables_control_and_revive_restores_it() -> void:
	var player := await _ready_player()
	var attacker := spawn_dummy(Vector3(0, 0, -3))
	var deaths := [0]
	player.died.connect(func() -> void: deaths[0] += 1)
	player.hurtbox.receive_hit(make_attack(500.0), attacker, Vector3.BACK)
	await ticks(2)
	check_eq(deaths[0], 1, "died emitted once")
	check(player.is_dead(), "dead")
	check_eq(player.state_machine.current_name, &"Dead", "Dead state")
	var attacks := count_state_entries(player, &"Attack")
	player.input.press_combat(&"attack_light")
	player.input.move_vector = Vector2(0, -1)
	await ticks(20)
	check_eq(attacks[0], 0, "cannot attack while dead")
	check(horizontal_speed(player) < 0.05, "cannot move while dead")

	player.revive()
	player.input.move_vector = Vector2.ZERO
	await ticks(40)
	check(not player.is_dead(), "alive again")
	check_near(player.health.current, 100.0, 0.001, "full health")
	check_eq(player.state_machine.current_name, &"Idle", "idle after revive")
	check_near(player.model.rotation_degrees.x, 0.0, 0.001, "model upright again")


# --- Review follow-ups ----------------------------------------------------------

## Rolls INTO a stationary enemy (its body blocks the roll, so the player cannot escape the
## hit by distance) and has the enemy's hitbox go live at a chosen moment of the roll.
func _damage_taken_by_dodging_into_a_live_hitbox(iframe_start: float, iframe_end: float) -> float:
	var player := await _ready_player()
	player.combat = player.combat.duplicate()
	player.combat.dodge_iframe_start = iframe_start
	player.combat.dodge_iframe_end = iframe_end
	var enemy := preload("res://scenes/enemies/corrupted_beast.tscn").instantiate() as EnemyController
	enemy.ai_enabled = false
	enemy.position = Vector3(0, 0.05, -1.2)
	enemy.rotation.y = PI # facing the player
	world.add_child(enemy)
	await ticks(3)
	player.input.move_vector = Vector2(0, -1)
	player.input.press_combat(&"dodge")
	await ticks(8) # ~0.13 s into the roll: inside the default 0.04-0.30 s window
	enemy.hitbox.activate(make_attack(10.0), enemy)
	await ticks(6)
	enemy.hitbox.deactivate()
	await ticks(30)
	return 100.0 - player.health.current


func test_i_frames_are_what_protects_a_dodging_player() -> void:
	var protected_damage: float = await _damage_taken_by_dodging_into_a_live_hitbox(0.04, 0.30)
	check_near(protected_damage, 0.0, 0.001, "default i-frames absorb the hit")
	await after_each()
	before_each()
	var exposed_damage: float = await _damage_taken_by_dodging_into_a_live_hitbox(0.40, 0.44)
	check_near(exposed_damage, 10.0, 0.001, "negative control: with the i-frames moved away the same hit lands")


func test_a_dead_player_who_falls_out_of_the_world_stays_dead() -> void:
	var player := await _ready_player()
	player.set_spawn(Transform3D(Basis.IDENTITY, Vector3(5, 0.05, 5)))
	player.hurtbox.receive_hit(make_attack(500.0), spawn_dummy(Vector3(0, 0, -3)), Vector3.BACK)
	await ticks(3)
	check_eq(player.state_machine.current_name, &"Dead", "dead")
	player.global_position = Vector3(0, -40.0, 0) # the corpse fell off the world
	await ticks(10)
	check(player.global_position.y > -1.0, "respawn plane returned the corpse to the spawn point")
	check(player.is_dead(), "still dead")
	check_eq(player.state_machine.current_name, &"Dead", "still in the Dead state: no controls")
	player.input.move_vector = Vector2(0, -1)
	await ticks(20)
	check(horizontal_speed(player) < 0.05, "cannot walk around as a corpse")


func test_revive_clears_stale_combat_state() -> void:
	var player := await _ready_player()
	player.dodge_cooldown_left = 0.3
	player.camera_rig.add_trauma(0.8)
	player.revive()
	check_near(player.dodge_cooldown_left, 0.0, 0.0001, "no leftover dodge cooldown")
	check_near(player.camera_rig.trauma, 0.0, 0.0001, "no leftover camera shake")


func test_attack_active_windows_too_short_to_register_are_rejected() -> void:
	var attack := AttackDefinition.new()
	attack.active = 0.03 # < 3 physics ticks at 60 Hz: the hitbox could never see an overlap
	check(attack.validate().size() > 0, "validation rejects an unreliably short active window")
	attack.active = AttackDefinition.MIN_ACTIVE
	check_eq(attack.validate().size(), 0, "the minimum is accepted")
	# And at the minimum a swing really does connect.
	var player := await _ready_player()
	var dummy := spawn_dummy(Vector3(0, 0, -1.3))
	player.combat = player.combat.duplicate()
	player.combat.light_combo = [attack.duplicate()]
	(player.combat.light_combo[0] as AttackDefinition).base_damage = 10.0
	(player.combat.light_combo[0] as AttackDefinition).windup = 0.05
	player.input.press_combat(&"attack_light")
	await ticks(30)
	check_near(dummy_health(dummy).current, 90.0, 0.001, "a minimum-length active window still hits")
