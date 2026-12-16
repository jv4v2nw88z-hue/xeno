class_name HandFlare
extends Flare
## A hand-thrown flare (HandFlares.throw): any character can carry and throw one. It flies along a
## low arc to where it was aimed (or just short of the first wall), clatters down, and then burns
## like Okafor's flare: a silent light ring every interval_s (Flare._burn) that paints the walls,
## tags enemies and shows a Sponge, and a sputtering sodium LitMoment that shows the real room
## (data/fx.json lit.hand_flare, keyed by the emitter name HandFlareLight). Nothing hears the light;
## only the landing is a small noise (land_noise_radius_m). While it flies it is a bright speck
## that lights nothing. Tuning: data/pickups.json "flare"; sounds: data/audio.json flare_*.

const PICKUP_FILE: String = "pickups"
const KEY: String = "flare."
const AUDIO_FILE: String = "audio"
const HAND_EMITTER_NAME: String = "HandFlareLight"
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
const SFX_BUS: StringName = &"SFX"
## The flying speck is drawn this much brighter than the light colour (it is added on top).
const SPECK_BRIGHTNESS: float = 4.0

var landed: bool = false
var flight_s: float = 0.0
var start: Vector3
var target: Vector3

var _flight_t: float = 0.0
var _arc_height: float = 0.0
var _lit_in_flight: bool = false
var _speck: MeshInstance3D
var _land_audio: AudioStreamPlayer3D
var _burn_audio: AudioStreamPlayer3D


## Sets the flight from `from` (hand height) to `to` (on the floor). Call before adding it to the
## tree; the flare starts at `from`.
func launch(from: Vector3, to: Vector3) -> void:
	setup_from(PICKUP_FILE, KEY, HAND_EMITTER_NAME)
	start = from
	target = to
	_arc_height = Data.num(PICKUP_FILE, KEY + "arc_height_m")
	_lit_in_flight = Data.flag(PICKUP_FILE, KEY + "lit_in_flight")
	var speed: float = maxf(Data.num(PICKUP_FILE, KEY + "throw_speed_mps"), 0.1)
	flight_s = Vector2(to.x - from.x, to.z - from.z).length() / speed
	_speck = _make_speck(Data.num(PICKUP_FILE, KEY + "speck_size_m"))
	add_child(_speck)
	_land_audio = _make_audio("LandSound", "land_sound", "flare_land")
	_burn_audio = _make_audio("BurnSound", "burn_sound", "flare_burn")
	_loop(_burn_audio)
	if flight_s <= 0.0:
		_land.call_deferred()


func _ready() -> void:
	super._ready()
	global_position = start


func _physics_process(delta: float) -> void:
	if not landed:
		_flight_t += delta
		var f: float = clampf(_flight_t / flight_s, 0.0, 1.0) if flight_s > 0.0 else 1.0
		var pos: Vector3 = start.lerp(target, f)
		pos.y += _arc_height * 4.0 * f * (1.0 - f)
		global_position = pos
		if f >= 1.0:
			_land()
		elif not _lit_in_flight:
			return
	_burn(delta)


func _land() -> void:
	if landed:
		return
	landed = true
	global_position = target
	if _speck != null:
		_speck.queue_free()
		_speck = null
	_land_audio.play()
	_burn_audio.play()
	Events.noise_made.emit(global_position, Data.num(PICKUP_FILE, KEY + "land_noise_radius_m"), self)
	Events.flare_landed.emit(global_position)


func _make_speck(size: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Data.color("fx", "lit.hand_flare.color") * SPECK_BRIGHTNESS
	mat.disable_fog = true
	quad.material = mat
	var speck := MeshInstance3D.new()
	speck.name = "Speck"
	speck.mesh = quad
	speck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return speck


func _make_audio(node_name: String, sound_key: String, volume_prefix: String) -> AudioStreamPlayer3D:
	var audio := AudioStreamPlayer3D.new()
	audio.name = node_name
	audio.stream = load(SOUND_PATH % Data.text(PICKUP_FILE, KEY + sound_key)) as AudioStream
	audio.volume_db = Data.num(AUDIO_FILE, volume_prefix + "_volume_db")
	audio.max_distance = Data.num(AUDIO_FILE, volume_prefix + "_max_distance_m")
	audio.bus = SFX_BUS
	add_child(audio)
	return audio


## The burn hiss loops for as long as the flare burns (the file itself has no loop points).
func _loop(audio: AudioStreamPlayer3D) -> void:
	var wav := audio.stream as AudioStreamWAV
	if wav == null:
		return
	wav = wav.duplicate() as AudioStreamWAV
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = roundi(wav.get_length() * float(wav.mix_rate))
	audio.stream = wav
