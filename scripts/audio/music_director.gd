class_name MusicDirector
extends Node
## Drives the run's music (docs/08-art-audio.md): "a low drone that layers in percussion as the
## threat meter rises", and "silence is a tool: the drone cuts out when a Stalker is close".
##
## The music itself plays in the Music autoload (scripts/audio/music.gd), which keeps it across
## scene changes and crossfades between cues. A run cue has three stems (data/music.json stems:
## bed, tension, danger) that start together and stay in step; this node only sets their gains,
## each frame, through Music.set_layers(). The bed is always up. Tension comes in at
## music_perc_1_threat, danger at music_perc_2_threat (threat from Events.threat_changed, 0..1, the
## director's meter). A surge brings every stem in. A Stalker (enemy_type &"stalker") within
## music_stalker_radius_m cuts everything to silence in music_cut_s; it fades back in when the
## Stalker is gone. drop_out() is a hook for a scare: silence for a moment, then back. Death fades
## everything out. Stems fade in over music_fade_in_s and out over music_fade_out_s.
## When the player spawns and no run cue plays (a test scene, a floor started without
## Events.floor_entered), it asks Music for music.json default_run_cue.
## Child of the Player (the Stalker distance is measured from its parent). It also sets up the rest
## of the player's soundscape: the room reverb on the buses (RoomAcoustics) and the room tone, drips
## and distant groans around the player (AmbientDread, child "Dread").
## Tuning: data/audio.json music_* (the layering), data/music.json (cues and their volumes).

const DATA_FILE: String = "audio"
const MUSIC_FILE: String = "music"
const ENEMY_GROUP: StringName = &"enemy"
const STALKER: StringName = &"stalker"
## Gain at or below this counts as silent.
const SILENT_GAIN: float = 0.0001

## The threat level heard last (0..1).
var threat: float = 0.0
var surging: bool = false
var stalker_near: bool = false
var dead: bool = false
## Gain (0..1) of each stem now, in music.json stems order.
var gains: PackedFloat32Array = PackedFloat32Array()

var _thresholds: PackedFloat32Array = PackedFloat32Array()
var _fade_in_s: float
var _fade_out_s: float
var _cut_s: float
var _stalker_radius: float
var _stalker_check_s: float
var _stalker_wait: float = 0.0
var _drop_left: float = 0.0
var _body: Node3D
var dread: AmbientDread


func _ready() -> void:
	_body = get_parent() as Node3D
	RoomAcoustics.apply()
	dread = AmbientDread.new()
	dread.name = "Dread"
	dread.body = _body
	add_child(dread)
	_fade_in_s = Data.num(DATA_FILE, "music_fade_in_s")
	_fade_out_s = Data.num(DATA_FILE, "music_fade_out_s")
	_cut_s = Data.num(DATA_FILE, "music_cut_s")
	_stalker_radius = Data.num(DATA_FILE, "music_stalker_radius_m")
	_stalker_check_s = Data.num(DATA_FILE, "music_stalker_check_s")
	# The bed has no threshold: it is always up.
	_thresholds = PackedFloat32Array([0.0, Data.num(DATA_FILE, "music_perc_1_threat"), Data.num(DATA_FILE, "music_perc_2_threat")])
	for _stem: String in Data.texts(MUSIC_FILE, "stems"):
		gains.append(0.0)
	Events.threat_changed.connect(set_threat)
	Events.surge_started.connect(_on_surge_started)
	Events.surge_ended.connect(_on_surge_ended)
	Events.player_died.connect(_on_player_died)
	# After the floor's own Events.floor_entered (same frame) has had its say.
	Music.play_if_idle.call_deferred(Data.text(MUSIC_FILE, "default_run_cue"))


func _exit_tree() -> void:
	Music.release_layers()


func set_threat(level: float) -> void:
	threat = clampf(level, 0.0, 1.0)


## Silence for `seconds` (a scare is coming), then the layers fade back.
func drop_out(seconds: float) -> void:
	_drop_left = maxf(_drop_left, seconds)


## Whether a stem should be up now (before fading), by index into music.json stems.
func layer_wanted(index: int) -> bool:
	if dead or stalker_near or _drop_left > 0.0:
		return false
	return surging or threat >= _thresholds[index]


## How many stems are wanted audible now (gain above silence), before Music's own fades.
func audible_layers() -> int:
	var count: int = 0
	for gain: float in gains:
		if gain > SILENT_GAIN:
			count += 1
	return count


func _process(delta: float) -> void:
	_drop_left = maxf(_drop_left - delta, 0.0)
	_stalker_wait -= delta
	if _stalker_wait <= 0.0:
		_stalker_wait = _stalker_check_s
		stalker_near = _find_close_stalker()
	# A Stalker or a scare cuts the music fast; everything else fades.
	var cutting: bool = stalker_near or _drop_left > 0.0
	for i: int in gains.size():
		var target: float = 1.0 if layer_wanted(i) else 0.0
		var seconds: float = _fade_in_s if target > gains[i] else (_cut_s if cutting else _fade_out_s)
		var step: float = delta / seconds if seconds > 0.0 else 1.0
		gains[i] = move_toward(gains[i], target, step)
	Music.set_layers(gains)


func _find_close_stalker() -> bool:
	if _body == null:
		return false
	for node: Node in get_tree().get_nodes_in_group(ENEMY_GROUP):
		var enemy := node as Node3D
		if enemy == null or not "enemy_type" in enemy or enemy.get(&"enemy_type") != STALKER:
			continue
		if enemy.global_position.distance_to(_body.global_position) <= _stalker_radius:
			return true
	return false


func _on_surge_started() -> void:
	surging = true


func _on_surge_ended() -> void:
	surging = false


func _on_player_died(_position: Vector3) -> void:
	dead = true
