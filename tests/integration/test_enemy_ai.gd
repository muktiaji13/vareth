extends EnemyTestCase
## Enemy perception, chase, attack telegraph, stagger, death, return and navigation.

const FACE_SOUTH := PI # yaw PI turns an enemy to face +Z


func test_shipped_definition_is_valid() -> void:
	var definition := load("res://data/enemies/corrupted_beast.tres") as EnemyDefinition
	check(definition != null, "definition loads")
	if definition != null:
		check_eq(definition.validate().size(), 0, "no validation problems")


func test_enemy_ignores_a_player_outside_sight_range() -> void:
	var enemy := spawn_enemy(Vector3(0, 0.05, -5), FACE_SOUTH)
	await spawn_settled_player(Vector3(0, 0.05, 25))
	await ticks(180)
	check_eq(enemy_state(enemy), &"Idle", "stays idle")
	check_eq(enemy.perception_ray_count, 0, "out of range costs no raycasts")


func test_enemy_notices_a_visible_player_only_after_a_reaction_delay() -> void:
	var enemy := spawn_enemy(Vector3(0, 0.05, -5), FACE_SOUTH)
	spawn_player(Vector3(0, 0.05, 5))
	var first_seen := -1
	var chase_started := -1
	for i in 300:
		await tree.physics_frame
		if first_seen < 0 and enemy.can_see_target:
			first_seen = i
		if enemy_state(enemy) == &"Chase":
			chase_started = i
			break
	check(first_seen >= 0 and chase_started >= 0, "enemy saw the player and then chased")
	var delay := (chase_started - first_seen) / 60.0
	check(delay >= 0.3, "fair reaction delay between first sight and chase (%.2f s)" % delay)
	check(delay <= 0.7, "but not slow to react (%.2f s)" % delay)


func test_enemy_cannot_see_through_a_wall() -> void:
	# Wall spans x -10..10 at z = -15. Enemy faces the player; only the wall is in the way.
	var enemy := spawn_enemy(Vector3(0, 0.05, -20), FACE_SOUTH)
	await spawn_settled_player(Vector3(0, 0.05, -10))
	await ticks(240)
	check_eq(enemy_state(enemy), &"Idle", "no reaction through the wall")
	check(enemy.perception_ray_count > 0, "sight was actually tested with rays")


func test_enemy_ignores_a_player_behind_it_unless_very_close() -> void:
	var enemy := spawn_enemy(Vector3(0, 0.05, -5), 0.0) # faces -Z; player will be at +Z (behind)
	var player := await spawn_settled_player(Vector3(0, 0.05, 3))
	await ticks(120)
	check_eq(enemy_state(enemy), &"Idle", "8 m behind: not noticed")
	player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -2.5)))
	await ticks(90)
	check(enemy_state(enemy) in [&"Chase", &"Attack"], "2.5 m away: noticed from behind (%s)" % enemy_state(enemy))


func test_enemy_chases_telegraphs_then_hits() -> void:
	var enemy := spawn_enemy(Vector3(0, 0.05, -6), FACE_SOUTH)
	var player := await spawn_settled_player(Vector3(0, 0.05, 4))
	var attack_started := [-1]
	var damaged_at := [-1]
	var tick := [0]
	enemy.state_machine.state_changed.connect(func(_p: StringName, c: StringName) -> void:
		if c == &"Attack" and attack_started[0] < 0:
			attack_started[0] = tick[0])
	player.damaged.connect(func(_i: DamageInfo) -> void:
		if damaged_at[0] < 0:
			damaged_at[0] = tick[0])
	for i in 600:
		await tree.physics_frame
		tick[0] += 1
		if damaged_at[0] >= 0:
			break
	check(attack_started[0] >= 0, "enemy started an attack")
	check(damaged_at[0] >= 0, "the attack connected with a passive player")
	var warning_seconds: float = (damaged_at[0] - attack_started[0]) / 60.0
	check(warning_seconds >= enemy.definition.attack.windup - 0.05,
			"telegraph gave %.2f s of warning (windup %.2f s)" % [warning_seconds, enemy.definition.attack.windup])
	check_near(player.health.current, 100.0 - enemy.definition.attack.base_damage, 0.001, "damage matches the attack data")


func test_enemy_attack_is_telegraphed_visually() -> void:
	var enemy := spawn_enemy(Vector3(0, 0.05, -2.0), FACE_SOUTH)
	await spawn_settled_player(Vector3(0, 0.05, 0))
	var peak_emission := 0.0
	for i in 120:
		await tree.physics_frame
		if enemy_state(enemy) == &"Attack":
			var material := enemy.get_node("Model/Body").material_override as StandardMaterial3D
			peak_emission = maxf(peak_emission, material.emission_energy_multiplier if material.emission_enabled else 0.0)
	check(peak_emission > 1.5, "body glows during the windup (peak %.2f)" % peak_emission)


func test_a_well_timed_dodge_avoids_the_enemy_attack_entirely() -> void:
	var enemy := spawn_enemy(Vector3(0, 0.05, -2.2), FACE_SOUTH)
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	var swings := count_state_entries(enemy, &"Attack")
	var dodged := false
	var min_health := 100.0
	for i in 300:
		await tree.physics_frame
		min_health = minf(min_health, player.health.current)
		if not dodged and enemy_state(enemy) == &"Attack":
			# Windup is 0.55 s; start the dodge ~0.30 s in so the i-frames cover the active window.
			await ticks(18)
			player.input.move_vector = Vector2(0, 1)
			player.input.press_combat(&"dodge")
			dodged = true
		if dodged and swings[0] >= 1 and enemy_state(enemy) != &"Attack" and i > 150:
			break
	check(dodged, "an attack was dodged")
	check_near(min_health, 100.0, 0.001, "no damage taken from the dodged swing")


func test_stagger_interrupts_an_attack_then_grants_immunity() -> void:
	var enemy := spawn_enemy(Vector3(0, 0.05, -2.2), FACE_SOUTH)
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	await wait_until(func() -> bool: return enemy_state(enemy) == &"Attack", 300)
	check_eq(enemy_state(enemy), &"Attack", "enemy is winding up")
	var attack := make_attack(5.0, 4.0, 0.3)
	enemy.hurtbox.receive_hit(attack, player, Vector3(0, 0, -1))
	await ticks(2)
	check_eq(enemy_state(enemy), &"Stagger", "hit interrupts the windup")
	check(not enemy.hitbox.is_active(), "hitbox is off")
	await wait_until(func() -> bool: return enemy_state(enemy) != &"Stagger", 60)
	check(enemy.stagger_immunity_left > 0.0, "immunity after the stagger")
	var health_before := enemy.health.current
	enemy.hurtbox.receive_hit(attack, player, Vector3(0, 0, -1))
	await ticks(2)
	check(enemy_state(enemy) != &"Stagger", "cannot be stun-locked during immunity")
	check_near(enemy.health.current, health_before - 5.0, 0.001, "but still takes damage")


func test_enemy_dies_stops_attacking_and_is_removed() -> void:
	var enemy := spawn_enemy(Vector3(0, 0.05, -2.2), FACE_SOUTH)
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	var deaths := [0]
	enemy.died.connect(func(_e: EnemyController) -> void: deaths[0] += 1)
	await wait_until(func() -> bool: return enemy_state(enemy) == &"Attack", 300)
	enemy.hurtbox.receive_hit(make_attack(500.0), player, Vector3(0, 0, -1))
	await ticks(3)
	check_eq(deaths[0], 1, "died emitted once")
	check_eq(enemy_state(enemy), &"Dead", "Dead state")
	check_eq(enemy.collision_layer, 0, "corpse no longer collides")
	check(not enemy.hitbox.is_active(), "dead enemies cannot hit")
	check(enemy.hurtbox.receive_hit(make_attack(5.0), player, Vector3.FORWARD) == null, "cannot be hit again")
	await ticks(int(enemy.definition.corpse_time * 60.0) + 30)
	check(not is_instance_valid(enemy), "corpse removed after corpse_time")
	check_near(player.health.current, 100.0, 0.001, "the killed attack never landed")


func test_enemy_gives_up_and_returns_home_healed() -> void:
	var enemy := spawn_enemy(Vector3(0, 0.05, -5), FACE_SOUTH)
	var player := await spawn_settled_player(Vector3(0, 0.05, 4))
	await wait_until(func() -> bool: return enemy_state(enemy) == &"Chase", 240)
	enemy.health.apply_damage(30.0)
	player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(30, 0.05, 20))) # far out of sight
	var states := count_state_entries(enemy, &"Return")
	await wait_until(func() -> bool: return states[0] > 0, 60 * 12)
	check(states[0] > 0, "enemy gives up the chase")
	await wait_until(func() -> bool: return enemy_state(enemy) == &"Idle", 60 * 20)
	check_eq(enemy_state(enemy), &"Idle", "back to Idle at home")
	check(enemy.distance_to_flat(enemy.home_position) < 1.0, "standing at home")
	check_near(enemy.health.current, enemy.health.max_health, 0.001, "healed on arrival")


func test_distant_enemies_stay_dormant_and_cheap() -> void:
	var enemy := spawn_enemy(Vector3(0, 0.05, -5), FACE_SOUTH)
	await spawn_settled_player(Vector3(0, 0.05, 200)) # beyond active_range (45 m)
	await ticks(300)
	check_eq(enemy.perception_ray_count, 0, "no raycasts while the player is far away")
	check_eq(enemy_state(enemy), &"Idle", "idle")


func test_enemy_paths_around_a_wall_using_the_navmesh() -> void:
	var enemy := spawn_enemy(Vector3(0, 0.05, -20), FACE_SOUTH)
	var player := await spawn_settled_player(Vector3(0, 0.05, -12))
	await ticks(30) # let the navigation map sync
	# The wall hides the player, so provoke the enemy with a hit and let it hunt the last known spot.
	enemy.hurtbox.receive_hit(make_attack(1.0, 0.0, 0.0), player, Vector3(0, 0, -1))
	var closest := INF
	for i in 60 * 16:
		await tree.physics_frame
		closest = minf(closest, enemy.global_position.distance_to(player.global_position))
		if closest < 3.0:
			break
	check(closest < 3.0, "enemy reached the player by walking around the wall (closest %.1f m)" % closest)


## Flipping StandardMaterial3D feature flags (like emission_enabled) at runtime makes Godot rebuild and
## recompile the material's shader: measured at 150-500 ms per flip (tools/material_toggle_probe.gd).
## Glow must therefore only ever change emission *strength*, never the flag.
func _emission_flag_values_seen_during(enemy: EnemyController, ticks_to_watch: int) -> Dictionary:
	var material := enemy.get_node("Model/Body").material_override as StandardMaterial3D
	var seen := {material.emission_enabled: true}
	for i in ticks_to_watch:
		await tree.physics_frame
		seen[material.emission_enabled] = true
	return seen


func test_enemy_glow_never_flips_a_material_flag_at_runtime() -> void:
	var enemy := spawn_enemy(Vector3(0, 0.05, -2.0), FACE_SOUTH)
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	var seen: Dictionary = await _emission_flag_values_seen_during(enemy, 60) # includes a windup glow
	enemy.hurtbox.receive_hit(make_attack(5.0, 1.0, 0.3), player, Vector3(0, 0, -1)) # hit flash
	var seen_after_hit: Dictionary = await _emission_flag_values_seen_during(enemy, 20)
	seen.merge(seen_after_hit)
	enemy.hurtbox.receive_hit(make_attack(500.0), player, Vector3(0, 0, -1)) # death
	var seen_after_death: Dictionary = await _emission_flag_values_seen_during(enemy, 20)
	seen.merge(seen_after_death)
	check_eq(seen.size(), 1, "emission_enabled never changed through windup, flash and death (saw %s)" % str(seen.keys()))


func test_enemy_flash_and_windup_still_glow_by_strength() -> void:
	var enemy := spawn_enemy(Vector3(0, 0.05, -2.0), FACE_SOUTH)
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	var material := enemy.get_node("Model/Body").material_override as StandardMaterial3D
	check_near(material.emission_energy_multiplier, 0.0, 0.0001, "no glow at rest")
	enemy.hurtbox.receive_hit(make_attack(1.0), player, Vector3(0, 0, -1))
	await ticks(2)
	check(material.emission_energy_multiplier > 1.0, "hit flash is visible (%.2f)" % material.emission_energy_multiplier)
	await ticks(30)
	check(material.emission_energy_multiplier < 0.5 or enemy_state(enemy) == &"Attack", "flash fades")
