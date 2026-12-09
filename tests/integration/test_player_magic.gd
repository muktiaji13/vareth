extends EnemyTestCase
## Spell casting: mana, cooldowns, projectiles, bursts, aim, status, world reactions.

const BARRIER_SCENE := preload("res://scenes/interactables/burnable_barrier.tscn")
const FROST := 0 # slot indices in data/magic/player_magic.tres
const FLAME := 1


func _ready_player(position: Vector3 = Vector3(0, 0.05, 0)) -> PlayerController:
	var player := spawn_player(position)
	await ticks(15)
	player.spell_caster.aim_override = Vector3(0, 0, -1)
	return player


func _cast(player: PlayerController, slot: int) -> void:
	player.input.press_combat(PlayerInput.SPELL_ACTIONS[slot])


func _count(type: Variant) -> int:
	var count := 0
	for child in world.get_children():
		if is_instance_of(child, type):
			count += 1
	return count


func _failures(player: PlayerController) -> Array:
	var seen: Array = []
	player.spell_caster.cast_failed.connect(func(_slot: int, reason: StringName) -> void: seen.append(reason))
	return seen


# --- Casting basics ---------------------------------------------------------------

func test_frost_bolt_costs_mana_damages_the_target_and_starts_the_cooldown() -> void:
	var player := await _ready_player()
	var dummy := spawn_dummy(Vector3(0, 0, -8))
	var released := count_signal(player.spell_caster.spell_released)
	_cast(player, FROST)
	await ticks(60)
	check_near(player.mana.current, 88.0, 0.001, "12 mana spent")
	check_near(dummy_health(dummy).current, 86.0, 0.001, "14 frost damage")
	check_eq(released[0], 1, "released once")
	check_eq(_count(SpellProjectile), 0, "the projectile is gone after hitting")
	player.spell_caster.reset_cooldowns()
	_cast(player, FROST)
	await ticks(25)
	check(player.spell_caster.get_cooldown_fraction(FROST) > 0.4, "cooldown running after a cast (%.2f)" % player.spell_caster.get_cooldown_fraction(FROST))


func test_the_bolt_leaves_after_the_cast_time_not_instantly() -> void:
	var player := await _ready_player()
	_cast(player, FROST)
	await ticks(6) # 0.1 s of the 0.18 s cast time
	check_eq(_count(SpellProjectile), 0, "nothing has been fired during the windup")
	check_eq(player.state_machine.current_name, &"Cast", "casting")
	await ticks(8)
	check(_count(SpellProjectile) == 1 or _count(SpellImpactVfx) > 0, "bolt in flight after the cast time")


func test_cooldown_blocks_a_recast_and_reports_why() -> void:
	var player := await _ready_player()
	var failures := _failures(player)
	_cast(player, FROST)
	await ticks(30) # cast finished (0.38 s); 0.8 s cooldown still running
	_cast(player, FROST)
	await ticks(2)
	check_eq(failures, [&"cooldown"], "recast refused with the cooldown reason")
	check_near(player.mana.current, 88.0, 0.001, "a refused cast costs no mana")
	await ticks(40)
	_cast(player, FROST)
	await ticks(2)
	check_near(player.mana.current, 76.0 + 0.0, 1.0, "castable again after the cooldown")


func test_not_enough_mana_fails_and_costs_nothing() -> void:
	var player := await _ready_player()
	var failures := _failures(player)
	player.mana.spend(95.0) # 5 left; spending also pauses regeneration for the rest of the test
	_cast(player, FLAME)
	await ticks(4)
	check_eq(failures, [&"no_mana"], "refused for mana")
	check_near(player.mana.current, 5.0, 0.001, "mana untouched")
	check_eq(player.state_machine.current_name, &"Idle", "no cast started")
	check_near(player.spell_caster.get_cooldown_fraction(FLAME), 0.0, 0.0001, "no cooldown started")


func test_an_empty_slot_reports_empty() -> void:
	var player := await _ready_player()
	player.spell_caster.set_slot(2, null)
	var failures := _failures(player)
	_cast(player, 2)
	await ticks(3)
	check_eq(failures, [&"empty"], "empty slot")
	check_near(player.mana.current, 100.0, 0.001, "nothing spent")


func test_mana_regenerates_after_the_delay() -> void:
	var player := await _ready_player()
	_cast(player, FROST)
	await ticks(60 * 1)
	var after_cast := player.mana.current
	check_near(after_cast, 88.0, 0.001, "no regeneration in the first second")
	await ticks(60 * 2) # past the 1.5 s delay, then regenerating at 8 / s
	check(player.mana.current > after_cast + 3.0, "regenerating (%.1f)" % player.mana.current)


func test_casting_slows_movement_but_does_not_root_the_player() -> void:
	var player := await _ready_player()
	player.input.move_vector = Vector2(0, -1)
	await ticks(20)
	_cast(player, FROST)
	await ticks(8)
	check_eq(player.state_machine.current_name, &"Cast", "casting")
	var speed := horizontal_speed(player)
	check(speed > 1.5 and speed < 3.2, "slowed but moving (%.2f m/s, run is 5)" % speed)


func test_cast_is_interrupted_by_a_hit_but_the_mana_is_gone() -> void:
	var player := await _ready_player()
	var attacker := spawn_dummy(Vector3(0, 0, -3))
	var released := count_signal(player.spell_caster.spell_released)
	_cast(player, FROST)
	await ticks(3)
	player.hurtbox.receive_hit(make_attack(5.0, 2.0, 0.3), attacker, Vector3.BACK)
	await ticks(20)
	check_eq(released[0], 0, "the interrupted cast never released")
	check_eq(_count(SpellProjectile), 0, "no projectile spawned")
	check_near(dummy_health(attacker).current, 100.0, 0.001, "attacker was never hit by an interrupted bolt")
	check_near(player.mana.current, 88.0, 0.001, "mana was spent")
	check(player.spell_caster.get_cooldown_fraction(FROST) > 0.0, "cooldown still runs after interruption")


func test_dead_players_cannot_cast() -> void:
	var player := await _ready_player()
	player.hurtbox.receive_hit(make_attack(500.0), spawn_dummy(Vector3(0, 0, -3)), Vector3.BACK)
	await ticks(3)
	_cast(player, FROST)
	await ticks(30)
	check_eq(_count(SpellProjectile), 0, "no projectile from a corpse")
	check_near(player.mana.current, 100.0, 0.001, "no mana spent")


func test_dodge_can_cancel_a_cast_recovery() -> void:
	var player := await _ready_player()
	_cast(player, FLAME)
	await ticks(22) # past the 0.3 s cast time, inside the 0.35 s recovery
	player.input.press_combat(&"dodge")
	await ticks(3)
	check_eq(player.state_machine.current_name, &"Dodge", "dodge interrupts the recovery")


func test_revive_restores_mana_and_cooldowns() -> void:
	var player := await _ready_player()
	_cast(player, FLAME)
	await ticks(30)
	player.revive()
	check_near(player.mana.current, 100.0, 0.001, "mana restored")
	check_near(player.spell_caster.get_cooldown_fraction(FLAME), 0.0, 0.0001, "cooldowns cleared")


# --- Frost: projectile, chill ----------------------------------------------------------

func test_a_bolt_stops_at_a_wall() -> void:
	var player := await _ready_player(Vector3(0, 0.05, -5))
	var behind_wall := spawn_dummy(Vector3(0, 0, -20)) # the wall spans z = -15.5..-14.5
	_cast(player, FROST)
	await ticks(120)
	check_near(dummy_health(behind_wall).current, 100.0, 0.001, "the wall protected the target")
	check_eq(_count(SpellProjectile), 0, "the bolt was consumed by the wall")


func test_a_bolt_fizzles_beyond_its_range() -> void:
	var player := await _ready_player()
	player.spell_caster.aim_override = Vector3(0, 0, 1)
	var far := spawn_dummy(Vector3(0, 0, 40)) # range is 28 m
	var near := spawn_dummy(Vector3(0, 0, 20))
	_cast(player, FROST)
	await ticks(150)
	check_near(dummy_health(near).current, 86.0, 0.001, "target inside the range is hit")
	check_near(dummy_health(far).current, 100.0, 0.001, "target beyond the range is not")

	# Without anything in the way, the projectile expires on its own.
	player.spell_caster.reset_cooldowns()
	player.mana.refill()
	player.spell_caster.aim_override = Vector3(1, 0, 0)
	await ticks(30)
	_cast(player, FROST)
	await ticks(120)
	check_eq(_count(SpellProjectile), 0, "an unobstructed bolt is removed at the end of its range")


func test_frost_bolt_chills_and_staggers_an_enemy() -> void:
	var player := await _ready_player()
	var enemy := spawn_enemy(Vector3(0, 0.05, -8), PI, false)
	await ticks(3)
	_cast(player, FROST)
	await ticks(50)
	check_near(enemy.health.current, enemy.health.max_health - 14.0, 0.001, "14 damage")
	check(enemy.status.has(StatusEffects.CHILL), "chilled")
	check_near(enemy.status.get_speed_multiplier(), 0.6, 0.0001, "40 % slower")


func test_chill_really_slows_a_chasing_enemy() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 14))
	var normal := spawn_enemy(Vector3(-4, 0.05, 2), 0.0)
	var chilled := spawn_enemy(Vector3(4, 0.05, 2), 0.0)
	chilled.status.apply(StatusEffects.CHILL, 20.0, 0.5)
	normal.rotation.y = PI
	chilled.rotation.y = PI
	await ticks(60 * 2)
	var normal_progress := normal.global_position.z - 2.0
	var chilled_progress := chilled.global_position.z - 2.0
	check(normal_progress > 4.0, "the unchilled enemy is hunting (%.1f m)" % normal_progress)
	check(chilled_progress < normal_progress * 0.8, "the chilled enemy covers clearly less ground (%.1f vs %.1f m)" % [chilled_progress, normal_progress])
	check_near(player.health.current, 100.0, 0.001, "nothing reached the player yet")


# --- Flame: burst ------------------------------------------------------------------------

func test_flame_burst_hits_everything_in_its_radius_and_nothing_else() -> void:
	var player := await _ready_player()
	var in_front := spawn_dummy(Vector3(0, 0, -2))
	var off_to_the_side := spawn_dummy(Vector3(1.5, 0, -3.5))
	var too_far := spawn_dummy(Vector3(0, 0, -8))
	var behind := spawn_dummy(Vector3(0, 0, 2))
	_cast(player, FLAME)
	await ticks(40)
	check_near(dummy_health(in_front).current, 74.0, 0.001, "target in front: 26 damage")
	check_near(dummy_health(off_to_the_side).current, 74.0, 0.001, "second target inside the radius")
	check_near(dummy_health(too_far).current, 100.0, 0.001, "target beyond the radius untouched")
	check_near(dummy_health(behind).current, 100.0, 0.001, "target behind untouched")
	check_near(player.mana.current, 78.0, 0.001, "22 mana")


func test_flame_burst_knocks_an_enemy_back_and_interrupts_it() -> void:
	var player := await _ready_player()
	var enemy := spawn_enemy(Vector3(0, 0.05, -2.6), PI)
	await ticks(3)
	_cast(player, FLAME)
	var staggered := false
	var start_z := enemy.global_position.z
	for i in 40:
		await tree.physics_frame
		staggered = staggered or enemy_state(enemy) == &"Stagger"
	check(staggered, "burst staggers the enemy")
	check_near(enemy.health.current, enemy.health.max_health - 26.0, 0.001, "26 damage")
	check(enemy.global_position.z < start_z - 0.3, "pushed away from the caster")


func test_spell_damage_uses_the_target_s_resistances() -> void:
	var player := await _ready_player()
	var fire_proof := spawn_dummy(Vector3(0, 0, -2))
	dummy_hurtbox(fire_proof).resistances = {&"flame": 0.5}
	var plain := spawn_dummy(Vector3(1.0, 0, -2))
	_cast(player, FLAME)
	await ticks(40)
	check_near(dummy_health(fire_proof).current, 87.0, 0.001, "flame resisted by half: 13")
	check_near(dummy_health(plain).current, 74.0, 0.001, "unresisted: 26")


# --- Utility: the burnable barricade -----------------------------------------------------------

func _spawn_barrier(position: Vector3) -> BurnableBarrier:
	var barrier := BARRIER_SCENE.instantiate() as BurnableBarrier
	barrier.position = position
	world.add_child(barrier)
	return barrier


func test_flame_burns_the_barricade_but_frost_does_not() -> void:
	var player := await _ready_player()
	var barrier := _spawn_barrier(Vector3(0, 0, -5))
	var burned := count_signal(barrier.burned)
	await ticks(3)
	_cast(player, FROST)
	await ticks(60)
	check(not barrier.is_burning and not barrier.is_burned, "frost does nothing to a wooden barricade")
	check_eq(_count(SpellProjectile), 0, "the bolt was stopped by the solid barricade")
	_cast(player, FLAME)
	await ticks(24) # 0.3 s cast time, then the burst
	check(barrier.is_burning or barrier.is_burned, "flame sets it alight")
	await ticks(90)
	check_eq(burned[0], 1, "burned exactly once")
	check(not is_instance_valid(barrier), "the barricade is gone afterwards")


func test_the_barricade_blocks_the_player_until_it_is_burned() -> void:
	var player := await _ready_player()
	var barrier := _spawn_barrier(Vector3(0, 0, -5))
	await ticks(3)
	player.input.move_vector = Vector2(0, -1)
	await ticks(150)
	check(player.global_position.z > -4.6, "blocked by the barricade (z %.2f)" % player.global_position.z)
	player.input.move_vector = Vector2.ZERO
	_cast(player, FLAME)
	await ticks(120)
	check(not is_instance_valid(barrier), "burned away")
	player.input.move_vector = Vector2(0, -1)
	await ticks(150)
	check(player.global_position.z < -7.0, "walks through the gap once it is burned (z %.2f)" % player.global_position.z)


func test_barricade_glow_never_flips_a_material_flag() -> void:
	var player := await _ready_player()
	var barrier := _spawn_barrier(Vector3(0, 0, -5))
	await ticks(3)
	var material := barrier.get_node("Body/Mesh").material_override as StandardMaterial3D
	var flags_seen := {material.emission_enabled: true}
	var peak_glow := 0.0
	_cast(player, FLAME)
	for i in 120:
		await tree.physics_frame
		if is_instance_valid(barrier):
			flags_seen[material.emission_enabled] = true
			peak_glow = maxf(peak_glow, material.emission_energy_multiplier)
	check_eq(flags_seen.size(), 1, "emission_enabled stayed constant (a flip recompiles the shader)")
	check(peak_glow > 1.0, "the burn visibly glows (peak %.1f)" % peak_glow)


func test_two_barricades_burn_independently() -> void:
	var player := await _ready_player()
	var near_barrier := _spawn_barrier(Vector3(0, 0, -5))
	var far_barrier := _spawn_barrier(Vector3(12, 0, -5))
	await ticks(3)
	var near_mat := near_barrier.get_node("Body/Mesh").material_override as StandardMaterial3D
	var far_mat := far_barrier.get_node("Body/Mesh").material_override as StandardMaterial3D
	_cast(player, FLAME)
	await ticks(45)
	check(near_barrier.is_burning, "the barricade in range burns")
	check(not far_barrier.is_burning, "the one out of range does not")
	check(near_mat.emission_energy_multiplier > 0.5, "burning barricade glows")
	check_near(far_mat.emission_energy_multiplier, 0.0, 0.001, "other barricade material stays unlit")


# --- Aim ----------------------------------------------------------------------------------------

func test_aim_assist_targets_an_enemy_near_the_camera_direction() -> void:
	var player := await _ready_player()
	player.spell_caster.aim_override = Vector3.ZERO # use the real camera
	player.camera_rig.yaw = PI * 0.5 # looking toward -X
	var in_cone := spawn_dummy(Vector3(-9, 0, -1))
	var out_of_cone := spawn_dummy(Vector3(-9, 0, 6)) # ~34 degrees off
	var opposite := spawn_dummy(Vector3(9, 0, 0))
	await ticks(10) # the camera follows the new yaw
	_cast(player, FROST)
	await ticks(60)
	check_near(dummy_health(in_cone).current, 86.0, 0.001, "assist hit the enemy near the crosshair")
	check_near(dummy_health(out_of_cone).current, 100.0, 0.001, "an enemy outside the cone is not auto-targeted")
	check_near(dummy_health(opposite).current, 100.0, 0.001, "nothing fires the other way")


func test_aim_assist_does_not_target_through_walls() -> void:
	var player := await _ready_player(Vector3(0, 0.05, -5))
	player.spell_caster.aim_override = Vector3.ZERO
	var behind_wall := spawn_dummy(Vector3(0, 0, -20)) # straight ahead, behind wall at z = -15
	var in_front_off_axis := spawn_dummy(Vector3(1.2, 0, -11)) # visible, ~11 degrees off axis
	await ticks(10)
	_cast(player, FROST)
	await ticks(60)
	check_near(dummy_health(behind_wall).current, 100.0, 0.001, "target behind wall untouched")
	check_near(dummy_health(in_front_off_axis).current, 86.0, 0.001, "assist skipped the walled target and hit the visible one")


func test_aim_assist_can_be_turned_off() -> void:
	var player := await _ready_player()
	player.spell_caster.aim_override = Vector3.ZERO
	player.spell_caster.config = player.spell_caster.config.duplicate()
	player.spell_caster.config.aim_assist_degrees = 0.0
	player.camera_rig.yaw = PI * 0.5
	var target := spawn_dummy(Vector3(-9, 0, -1.5))
	await ticks(10)
	_cast(player, FROST)
	await ticks(60)
	check_near(dummy_health(target).current, 100.0, 0.001, "without assist the bolt follows the crosshair ray (into the ground ahead)")


# --- Presentation ----------------------------------------------------------------------------------

func test_impacts_show_a_flash_that_cleans_itself_up() -> void:
	var player := await _ready_player()
	spawn_dummy(Vector3(0, 0, -6))
	_cast(player, FROST)
	var saw_vfx := false
	for i in 40:
		await tree.physics_frame
		saw_vfx = saw_vfx or _count(SpellImpactVfx) > 0
	check(saw_vfx, "an impact flash appeared")
	await ticks(90)
	check_eq(_count(SpellImpactVfx), 0, "and was removed after its lifetime")


func test_spell_hits_drive_the_hud_target_bar_and_mana_widgets() -> void:
	var player := await _ready_player()
	var hud := preload("res://scenes/ui/hud.tscn").instantiate() as Hud
	world.add_child(hud)
	hud.bind_player(player)
	var dummy := spawn_dummy(Vector3(0, 0, -8))
	await ticks(2)
	var spell_bar := hud.get_node("SpellBar")
	check_eq(spell_bar.get_child_count(), 4, "four spell slots on the HUD")
	var mana_bar := hud.get_node("ManaBar") as ProgressBar
	check_near(mana_bar.value, 100.0, 0.001, "mana bar full")
	_cast(player, FROST)
	await ticks(40)
	check_near(mana_bar.value, 88.0, 0.5, "mana bar follows spending")
	var target_bar := hud.get_node("TargetBar") as ProgressBar
	check(target_bar.visible, "a spell hit shows the target bar")
	check_near(target_bar.value, 86.0, 0.001, "target health shown")
	var frost_slot := spell_bar.get_child(FROST) as SpellSlotWidget
	check_eq(frost_slot.modulate, SpellSlotWidget.READY_TINT, "frost slot shown as affordable")
	check_near(dummy_health(dummy).current, 86.0, 0.001, "damage applied")
	player.mana.spend(player.mana.current - 1.0)
	await ticks(2)
	check_eq(frost_slot.modulate, SpellSlotWidget.NO_MANA_TINT, "frost slot dims when unaffordable")
	_cast(player, FLAME)
	await ticks(3)
	check((hud.get_node("MessageLabel") as Label).text == "Not enough mana", "the player is told why the cast failed")


# --- Review regression tests ----------------------------------------------------------------------

func test_flame_burst_cannot_hit_enemies_or_barricades_through_a_wall() -> void:
	# Wall in PlayerTestCase spans z = -15.5..-14.5.
	var player := await _ready_player(Vector3(0, 0.05, -13.6))
	var behind_wall := spawn_dummy(Vector3(0, 0, -16.5))
	var barrier_behind := _spawn_barrier(Vector3(1.5, 0, -16.5))
	await ticks(3)
	_cast(player, FLAME)
	await ticks(40)
	check_near(dummy_health(behind_wall).current, 100.0, 0.001, "wall blocks Flame Burst damage to enemy")
	check(not barrier_behind.is_burning and not barrier_behind.is_burned, "wall blocks Flame Burst from igniting barricade")


func test_frost_bolt_passes_through_dead_hurtbox_to_hit_live_target_behind() -> void:
	var player := await _ready_player()
	var dead_dummy := spawn_dummy(Vector3(0, 0, -5))
	dummy_hurtbox(dead_dummy).receive_hit(make_attack(999.0), player, Vector3.FORWARD)
	var live_dummy := spawn_dummy(Vector3(0, 0, -10))
	await ticks(2)
	_cast(player, FROST)
	await ticks(60)
	check_near(dummy_health(live_dummy).current, 86.0, 0.001, "bolt passed through dead hurtbox and hit the live target")


func test_revive_clears_in_flight_projectiles() -> void:
	var player := await _ready_player()
	var distant := spawn_dummy(Vector3(0, 0, -12)) # in front of the z = -15 wall
	_cast(player, FROST)
	await ticks(14) # bolt in flight
	check_eq(_count(SpellProjectile), 1, "bolt is in flight before revive")
	player.revive()
	await ticks(60)
	check_eq(_count(SpellProjectile), 0, "revive removed the old in-flight bolt")
	check_near(dummy_health(distant).current, 100.0, 0.001, "cleared bolt never hit after retry")


func test_enemy_chill_clears_on_death_and_reset_to_home() -> void:
	var player := await _ready_player()
	var enemy := spawn_enemy(Vector3(0, 0.05, -6), PI, false)
	await ticks(3)
	enemy.status.apply(StatusEffects.CHILL, 10.0, 0.4)
	enemy.reset_to_home()
	check(not enemy.status.has(StatusEffects.CHILL), "reset_to_home clears chill")
	# Now kill the enemy with Frost Bolt: a killing bolt must not leave a chilled corpse.
	enemy.health.current = 10.0
	_cast(player, FROST)
	await ticks(45)
	check(enemy.health.is_dead(), "enemy killed by Frost Bolt")
	check(not enemy.status.has(StatusEffects.CHILL), "killing Frost Bolt leaves no chill on the corpse")


func test_two_projectiles_with_different_radii_do_not_overwrite_each_other() -> void:
	var player := await _ready_player()
	var big := player.spell_caster.get_spell(FROST).duplicate() as SpellDefinition
	big.projectile_radius = 0.6
	big.cooldown = 0.0
	big.cast_time = 0.02
	big.recovery = 0.02
	var small := big.duplicate() as SpellDefinition
	small.projectile_radius = 0.15
	player.spell_caster.config = player.spell_caster.config.duplicate()
	player.spell_caster.config.slots = [big, small, null, null]
	_cast(player, 0)
	await ticks(5)
	_cast(player, 1)
	await ticks(5)
	var radii: Array[float] = []
	for child in world.get_children():
		if child is SpellProjectile:
			var shape := (child.get_node("CollisionShape3D") as CollisionShape3D).shape as SphereShape3D
			radii.append(shape.radius)
	radii.sort()
	check_eq(radii.size(), 2, "both projectiles in flight")
	if radii.size() == 2:
		check_near(radii[0], 0.15, 0.001, "small projectile kept its radius")
		check_near(radii[1], 0.6, 0.001, "big projectile kept its radius")


func test_impact_vfx_does_not_expire_while_paused() -> void:
	var player := await _ready_player()
	spawn_dummy(Vector3(0, 0, -4))
	_cast(player, FROST)
	await ticks(25)
	check(_count(SpellImpactVfx) > 0, "impact VFX spawned")
	tree.paused = true
	await tree.create_timer(0.85, true).timeout # > 0.7 s MIN_LIFETIME while paused
	var still_there := _count(SpellImpactVfx) > 0
	tree.paused = false
	check(still_there, "impact VFX did not expire while the game was paused")


func test_point_blank_frost_bolt_into_wall_does_not_hit_behind() -> void:
	var player := await _ready_player(Vector3(0, 0.05, -14.1)) # right in front of wall at z = -14.5
	var behind := spawn_dummy(Vector3(0, 0, -16.5))
	_cast(player, FROST)
	await ticks(30)
	check_near(dummy_health(behind).current, 100.0, 0.001, "point-blank wall cast never clips through")
	check_eq(_count(SpellProjectile), 0, "fizzled at the wall without spawning a stray bolt")


func test_aim_ignores_enemy_behind_player_between_camera_and_player() -> void:
	var player := await _ready_player()
	player.spell_caster.aim_override = Vector3.ZERO
	player.camera_rig.yaw = 0.0 # looking toward -Z; camera sits at +Z ~4.5 m
	player.camera_rig.pitch = 0.0 # level ray directly through z = +2 toward player
	var behind_player := spawn_dummy(Vector3(0, 0.6, 2.0)) # directly on camera ray behind player
	var ahead_off_axis := spawn_dummy(Vector3(1.0, 0, -9.0)) # visible ahead inside assist cone
	await ticks(10)
	_cast(player, FROST)
	await ticks(60)
	check_near(dummy_health(behind_player).current, 100.0, 0.001, "enemy behind player not hit")
	check_near(dummy_health(ahead_off_axis).current, 86.0, 0.001, "assist still locked onto the enemy ahead")
