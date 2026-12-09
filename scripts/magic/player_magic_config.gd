class_name PlayerMagicConfig
extends Resource
## Player mana and spell loadout (data/magic/player_magic.tres).

@export_range(1.0, 1000.0, 1.0) var max_mana := 100.0
@export_range(0.0, 100.0, 0.1) var mana_regen_per_second := 8.0
## Regeneration pauses for this long after mana is spent.
@export_range(0.0, 10.0, 0.1) var mana_regen_delay := 1.5
## Spell slots 1-4 (null = empty slot).
@export var slots: Array[SpellDefinition] = [null, null, null, null]
## Height above the feet where spells leave the caster.
@export_range(0.5, 2.5, 0.05) var cast_origin_height := 1.3
## Aim ray length from the camera.
@export_range(5.0, 200.0, 1.0) var aim_distance := 60.0
## Soft aim assist: an enemy within this angle of the camera direction (and in line of sight)
## is targeted even if the crosshair is not exactly on it. 0 disables it.
@export_range(0.0, 45.0, 0.5) var aim_assist_degrees := 15.0
@export_range(1.0, 100.0, 1.0) var aim_assist_range := 30.0


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if max_mana <= 0.0:
		problems.append("max_mana must be positive")
	if slots.size() != 4:
		problems.append("exactly four spell slots are expected, found %d" % slots.size())
	for spell in slots:
		if spell != null:
			problems.append_array(spell.validate())
			if spell.mana_cost > max_mana:
				problems.append("%s costs more mana than the player has" % spell.id)
	return problems
