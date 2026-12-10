class_name SaberCombatKit
extends Node
## Solo Saber (Altria Pendragon) Energy, Ultimate Gauge, Active Self-Buffs, and Skill Cooldowns.
## - Ultimate Gauge starts at 100% (Full) immediately at session start.
## - Passively regenerates 1% Energy per minute (1.0 / 60.0 per second) while alive.
## - Active generation: Skill 3 (+50% instant) and combat hits (+4 Light, +8 Heavy, +6 Extra).
## - Strictly solo: all buffs apply exclusively to the player.

signal changed
signal skill_triggered(skill_id: StringName)
signal ultimate_ready

const MAX_ENERGY := 100.0
const PASSIVE_REGEN_PER_SEC := 1.0 / 60.0 # 1% Energy per minute

## Skill 1: Command of the King (Self Attack Buff)
@export var skill_1_cooldown := 14.0
@export var attack_buff_bonus := 0.35 # +35% attack damage
@export var attack_buff_duration := 18.0

## Skill 2: Dragon's Core / Mana Burst (Next Ultimate Damage Boost, consumed on Ultimate)
@export var skill_2_cooldown := 16.0
@export var ult_buff_bonus := 0.60 # +60% Ultimate damage

## Skill 3: Shining Path (+50% Instant Ultimate Energy)
@export var skill_3_cooldown := 18.0
@export var skill_3_energy_restore := 50.0

## Extra Attack: Invisible Air Thrust (Auto follow-up after Basic Attack)
@export var auto_extra_attack := true
@export var extra_attack_cooldown := 2.5
@export var extra_attack_damage := 26.0
@export var extra_attack_knockback := 15.0
@export var extra_attack_stagger := 0.85

## Ultimate: Excalibur (Sword of Promised Victory)
@export var ult_base_damage := 120.0
@export var ult_length := 18.0
@export var ult_half_width := 3.2
@export var ult_knockback := 18.0
@export var ult_stagger := 1.6

var energy := MAX_ENERGY
var skill_cooldowns: Array[float] = [0.0, 0.0, 0.0]
var extra_cooldown_left := 0.0
var attack_buff_left := 0.0
var dragons_core_active := false
var ultimate_in_progress := false
var _was_full := true


func _ready() -> void:
	energy = MAX_ENERGY
	_was_full = true


func tick(delta: float, alive: bool) -> void:
	var dirty := false
	for i in skill_cooldowns.size():
		if skill_cooldowns[i] > 0.0:
			skill_cooldowns[i] = maxf(skill_cooldowns[i] - delta, 0.0)
			dirty = true
	if extra_cooldown_left > 0.0:
		extra_cooldown_left = maxf(extra_cooldown_left - delta, 0.0)
	if attack_buff_left > 0.0:
		attack_buff_left = maxf(attack_buff_left - delta, 0.0)
		dirty = true
	if alive and not ultimate_in_progress and energy < MAX_ENERGY:
		var prev := energy
		energy = minf(energy + PASSIVE_REGEN_PER_SEC * delta, MAX_ENERGY)
		if not is_equal_approx(prev, energy):
			dirty = true
			_check_ready_edge()
	if dirty:
		changed.emit()


func add_energy(amount: float) -> void:
	if amount <= 0.0:
		return
	var prev := energy
	energy = clampf(energy + amount, 0.0, MAX_ENERGY)
	if not is_equal_approx(prev, energy):
		_check_ready_edge()
		changed.emit()


func is_ultimate_ready() -> bool:
	return energy >= MAX_ENERGY - 0.001 and not ultimate_in_progress


func is_skill_ready(slot: int) -> bool:
	if slot < 0 or slot >= skill_cooldowns.size():
		return false
	return skill_cooldowns[slot] <= 0.0 and not ultimate_in_progress


func get_skill_cooldown(slot: int) -> float:
	if slot < 0 or slot >= skill_cooldowns.size():
		return 0.0
	return skill_cooldowns[slot]


func get_attack_multiplier() -> float:
	return 1.0 + (attack_buff_bonus if attack_buff_left > 0.0 else 0.0)


func is_attack_buff_active() -> bool:
	return attack_buff_left > 0.0


func can_trigger_extra_attack() -> bool:
	return auto_extra_attack and extra_cooldown_left <= 0.0 and not ultimate_in_progress


func start_extra_attack_cooldown() -> void:
	extra_cooldown_left = extra_attack_cooldown


func activate_skill_1() -> bool:
	if not is_skill_ready(0):
		return false
	skill_cooldowns[0] = skill_1_cooldown
	attack_buff_left = attack_buff_duration
	skill_triggered.emit(&"command_of_the_king")
	changed.emit()
	return true


func activate_skill_2() -> bool:
	if not is_skill_ready(1):
		return false
	skill_cooldowns[1] = skill_2_cooldown
	dragons_core_active = true
	skill_triggered.emit(&"dragons_core")
	changed.emit()
	return true


func activate_skill_3() -> bool:
	if not is_skill_ready(2):
		return false
	skill_cooldowns[2] = skill_3_cooldown
	add_energy(skill_3_energy_restore)
	skill_triggered.emit(&"shining_path")
	changed.emit()
	return true


## Consumes 100% Ultimate Energy and (if active) Skill 2's Dragon's Core buff.
## Returns {"damage_multiplier": float, "had_dragons_core": bool}.
func consume_ultimate() -> Dictionary:
	var had_core := dragons_core_active
	var mult := get_attack_multiplier() * (1.0 + ult_buff_bonus if had_core else 1.0)
	energy = 0.0
	_was_full = false
	dragons_core_active = false
	changed.emit()
	return {"damage_multiplier": mult, "had_dragons_core": had_core}


func reset_for_revive() -> void:
	ultimate_in_progress = false
	changed.emit()


func _check_ready_edge() -> void:
	var now_full := energy >= MAX_ENERGY - 0.001
	if now_full and not _was_full:
		ultimate_ready.emit()
	_was_full = now_full
