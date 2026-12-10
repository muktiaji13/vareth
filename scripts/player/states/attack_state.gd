extends PlayerState
## One swing, light or heavy, driven entirely by an AttackDefinition:
## windup (no damage) -> active (hitbox live) -> recovery (dodge/combo cancel allowed).
## Payload: {"attack": AttackDefinition, "combo_index": int, "kind": &"light" | &"heavy"}.

const LIGHT := &"attack_light"
const HEAVY := &"attack_heavy"

var _attack: AttackDefinition
var _combo_index := 0
var _kind: StringName = &"light"
var _time := 0.0
var _hit_live := false


func enter(_previous: StringName, payload: Dictionary) -> void:
	_attack = payload["attack"]
	_combo_index = payload.get("combo_index", 0)
	_kind = payload.get("kind", &"light")
	_time = 0.0
	_hit_live = false
	player.facing_locked = true
	player.snap_facing(player.wish_direction)
	if player.sword_trail != null:
		var pal := SaberSwordTrail.Palette.GOLDEN_EXCALIBUR if _kind == &"heavy" \
				else SaberSwordTrail.Palette.CYAN_WIND
		player.sword_trail.begin_trail(pal)
	if player.saber_voice != null and (_kind == &"heavy" or _combo_index == 2 or randf() < 0.65):
		player.saber_voice.play_voice(&"attack", false)


func exit() -> void:
	player.hitbox.deactivate()
	player.facing_locked = false
	if player.sword_trail != null:
		player.sword_trail.end_trail()


func physics_update(delta: float) -> void:
	if not player.is_grounded():
		machine.transition_to(&"Fall")
		return
	_time += delta
	var active_start := _attack.windup
	var active_end := _attack.windup + _attack.active
	if not _hit_live and _time >= active_start and _time < active_end:
		_hit_live = true
		player.hitbox.activate(_attack, player)
	elif _hit_live and _time >= active_end:
		_hit_live = false
		player.hitbox.deactivate()

	if _time >= active_end and _try_cancel_or_chain():
		return
	if _time >= _attack.get_total_time():
		# Automatically trigger Extra Attack: Invisible Air Thrust right after a Basic Attack!
		if _kind == &"light" and player.saber_kit != null and player.saber_kit.can_trigger_extra_attack():
			machine.transition_to(&"ExtraAttack")
			return
		machine.transition_to(&"Move" if player.has_move_input() else &"Idle")
		return

	if _hit_live and _attack.lunge_speed > 0.0:
		player.accelerate_ground(player.get_facing_direction(), _attack.lunge_speed, delta)
	else:
		var speed := player.get_gait_speed() * _attack.move_multiplier
		player.accelerate_ground(player.wish_direction, speed, delta)
	player.apply_gravity(delta)


## During recovery: dodge, the next combo hit, or a heavy attack can interrupt.
func _try_cancel_or_chain() -> bool:
	if player.try_dodge():
		return true
	if player.input.consume_combat(HEAVY):
		machine.transition_to(&"Attack", {"attack": player.combat.heavy_attack, "combo_index": 0, "kind": &"heavy"})
		return true
	var next_index := _combo_index + 1 if _kind == &"light" else 0
	if next_index < player.combat.light_combo.size() and player.input.consume_combat(LIGHT):
		player.start_light_attack(next_index)
		return true
	return false
