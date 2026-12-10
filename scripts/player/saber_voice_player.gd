class_name SaberVoicePlayer
extends Node
## Plays Artoria Pendragon (Saber) OGG voice lines from assets/audio/saber/ and layered combat SFX.
## Runs with PROCESS_MODE_ALWAYS so voice lines and Excalibur SFX continue seamlessly during Global Stasis.

const VOICE_DIR := "res://assets/audio/saber/"
const SFX_DIR := "res://assets/audio/sfx/"

const VOICE_POOLS: Dictionary = {
	&"start": ["S002_Start1.ogg", "S002_Start2.ogg", "S002_Start3.ogg", "S002_Start4.ogg"],
	&"attack": ["S002_Attack1.ogg", "S002_Attack2.ogg", "S002_Attack3.ogg", "S002_Attack4.ogg",
			"S002_Attack5.ogg", "S002_Attack6.ogg", "S002_Attack7.ogg"],
	&"extra": ["S002_ExtraAttack1.ogg", "S002_ExtraAttack2.ogg", "S002_ExtraAttack3.ogg", "S002_ExtraAttack4.ogg"],
	&"skill_1": ["S002_Skill1.ogg", "S002_Skill2.ogg"],
	&"skill_2": ["S002_Skill3.ogg", "S002_Skill4.ogg"],
	&"skill_3": ["S002_Skill5.ogg", "S002_Skill6.ogg"],
	&"damage": ["S002_Damage.ogg"],
	&"defeated": ["S002_Defeated1.ogg", "S002_Defeated2.ogg"],
	&"level_up": ["S002_LvUp.ogg"],
	&"finish": ["S002_Finish1.ogg", "S002_Finish2.ogg", "S002_Finish3.ogg", "S002_Finish4.ogg"],
}

## Synchronized start offsets so Saber's iconic "EXCALIBUR!!" shout peaks right on Phase 2 -> Phase 3 impact (~2.0s).
const NP_CLIPS: Array[Dictionary] = [
	{"file": "S002_NP1.ogg", "offset": 5.55},
	{"file": "S002_NP2.ogg", "offset": 6.45},
	{"file": "S002_NP3.ogg", "offset": 7.05},
	{"file": "S002_NP_Old.ogg", "offset": 0.0},
]

var _voice: AudioStreamPlayer
var _sfx: AudioStreamPlayer
var _last_index: Dictionary = {}
var _np_cursor := 0
var _stream_cache: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_voice = AudioStreamPlayer.new()
	_voice.name = &"VoiceChannel"
	_voice.bus = &"SFX"
	_voice.volume_db = 2.5
	_voice.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_voice)

	_sfx = AudioStreamPlayer.new()
	_sfx.name = &"SaberSfxChannel"
	_sfx.bus = &"SFX"
	_sfx.max_polyphony = 6
	_sfx.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_sfx)


func play_voice(category: StringName, interrupt: bool = true) -> void:
	if not VOICE_POOLS.has(category):
		return
	if not interrupt and _voice.playing:
		return
	var pool: Array = VOICE_POOLS[category]
	if pool.is_empty():
		return
	var idx := randi() % pool.size()
	if pool.size() > 1 and idx == int(_last_index.get(category, -1)):
		idx = (idx + 1) % pool.size()
	_last_index[category] = idx
	var stream := _load_stream(VOICE_DIR + String(pool[idx]))
	if stream != null:
		_voice.stream = stream
		_voice.play(0.0)


func play_excalibur_voice() -> void:
	var entry: Dictionary = NP_CLIPS[_np_cursor % NP_CLIPS.size()]
	_np_cursor += 1
	var stream := _load_stream(VOICE_DIR + String(entry["file"]))
	if stream != null:
		_voice.stream = stream
		_voice.play(float(entry["offset"]))


func play_sfx(filename: String, pitch_jitter: float = 0.04, volume_db: float = 0.0) -> void:
	var stream := _load_stream(SFX_DIR + filename)
	if stream == null:
		return
	_sfx.stream = stream
	_sfx.volume_db = volume_db
	_sfx.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	_sfx.play()


func _load_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStream
	if not ResourceLoader.exists(path):
		return null
	var res := load(path) as AudioStream
	if res != null:
		_stream_cache[path] = res
	return res
