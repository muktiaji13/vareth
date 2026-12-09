class_name SpellReceptor
extends Area3D
## A world object that reacts to spells (a burnable barrier, freezable water, an artefact...).
## Spells find receptors on the SPELL_TARGET layer. Subclasses override accepts()/_on_spell().

signal spell_received(spell: SpellDefinition, caster: Node)


func _ready() -> void:
	collision_layer = PhysicsLayers.SPELL_TARGET
	collision_mask = 0
	monitoring = false
	monitorable = true


func accepts(_spell: SpellDefinition) -> bool:
	return true


## Returns true if the spell had an effect here.
func apply_spell(spell: SpellDefinition, caster: Node) -> bool:
	if not accepts(spell):
		return false
	_on_spell(spell, caster)
	spell_received.emit(spell, caster)
	return true


func _on_spell(_spell: SpellDefinition, _caster: Node) -> void:
	pass
