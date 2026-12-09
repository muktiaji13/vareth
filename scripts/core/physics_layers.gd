class_name PhysicsLayers
extends RefCounted
## Collision layer bit values. Names must match [layer_names] in project.godot.
## A body is ON its layer and SCANS its mask.

const WORLD := 1 << 0        # layer 1: static level geometry
const PLAYER := 1 << 1       # layer 2
const ENEMY := 1 << 2        # layer 3
const INTERACTABLE := 1 << 3 # layer 4: Area3D triggers the player can interact with
const PLAYER_HITBOX := 1 << 4  # layer 5: player attacks (Area3D, scans ENEMY_HURTBOX)
const ENEMY_HITBOX := 1 << 5   # layer 6: enemy attacks (Area3D, scans PLAYER_HURTBOX)
const PLAYER_HURTBOX := 1 << 6 # layer 7: where the player can be hurt
const ENEMY_HURTBOX := 1 << 7  # layer 8: where enemies can be hurt
const SPELL_TARGET := 1 << 8   # layer 9: world objects that react to spells (SpellReceptor)
