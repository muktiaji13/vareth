class_name DamageInfo
extends RefCounted
## The resolved result of one hit, passed to everything that reacts to it.

var attack: AttackDefinition
var attacker: Node
## Unit vector from attacker toward the victim on the XZ plane.
var direction := Vector3.FORWARD
## Final damage after multipliers, resistance and armor.
var amount := 0.0
var knockback := Vector3.ZERO
var stagger_time := 0.0
