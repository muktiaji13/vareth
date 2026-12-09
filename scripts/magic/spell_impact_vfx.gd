class_name SpellImpactVfx
extends Node3D
## One-shot impact flash: a translucent sphere that grows and fades, plus its sound.
## The material's flags are fixed in the scene; only colour/alpha and scale animate.

const MIN_LIFETIME := 0.7

@onready var _sphere: MeshInstance3D = $Sphere
@onready var _audio: AudioStreamPlayer3D = $Audio


func play(color: Color, radius: float, sound: AudioStream) -> void:
	var material := (_sphere.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	material.albedo_color = Color(color, 0.7)
	_sphere.material_override = material
	_sphere.scale = Vector3.ONE * 0.2
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_sphere, "scale", Vector3.ONE * radius * 2.0, 0.3) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.3)
	var lifetime := MIN_LIFETIME
	if sound != null:
		_audio.stream = sound
		_audio.pitch_scale = randf_range(0.95, 1.05)
		_audio.play()
		lifetime = maxf(lifetime, sound.get_length() / _audio.pitch_scale)
	# Node-owned tween pauses with the tree and cleans up automatically if freed early.
	var cleanup := create_tween()
	cleanup.tween_interval(lifetime)
	cleanup.tween_callback(queue_free)
