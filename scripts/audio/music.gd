extends Node
## Autoload "Music". The game's music (docs/08-art-audio.md, Music): one looping cue at a time,
## kept across scene changes, changed with a crossfade. Tuning and the cue list: data/music.json.
##
## A cue is a set of stems (assets/audio/music/<cue>_<stem>.ogg, tools/gen_music.py) that start
## together and stay in step. Each cue plays in its own deck (a Node with one AudioStreamPlayer per
## stem); a new cue fades in while the old deck fades out and is freed.
##
## What starts a cue:
## - A scene listed in music.json "scenes" becoming the current scene (title, hub).
## - In a run: Events.floor_entered (the floor's act cue, or its boss cue on a kill_boss floor), a
##   boss's death (Events.enemy_killed of a node in group "boss": after_boss_cue, or ending_cue on
##   the run's last floor), Events.loadout_opened (loadout_cue), Events.run_ended (ending_cue if
##   cleared, run_over_cue if not).
## - play_if_idle() from MusicDirector when a player spawns and nothing driven plays.
##
## Run cues are "driven": MusicDirector (on the player) sets the gain of each stem from the threat,
## a surge, a close Stalker, a scare or death (set_layers). Without it, a driven cue plays its bed
## only. Scene cues play every stem at full.
## Each lidar pulse and tracker ping ducks the music (duck_*) so the ping and its echoes read.
## Everything runs on the Music bus and keeps playing while the tree is paused (menus, loadout).

const DATA_FILE: String = "music"
const LEVELS_FILE: String = "levels"
const MUSIC_BUS: StringName = &"Music"
const BOSS_GROUP: StringName = &"boss"
const BOSS_OBJECTIVE: String = "kill_boss"
const CLEARED_KEY: String = "cleared"
## Gain at or below this counts as silent.
const SILENT_GAIN: float = 0.0001
const BED: int = 0


## One cue playing: its players (in the cue's stem order) and its own fade.
class Deck extends Node:
	var cue: String = ""
	var driven: bool = false
	var players: Array[AudioStreamPlayer] = []
	var base_db: PackedFloat32Array = PackedFloat32Array()
	## 0..1, moving toward target at rate per second.
	var fade: float = 0.0
	var target: float = 1.0
	var rate: float = 1.0
	## The gain of each stem (0..1) before the fade and the duck.
	var gains: PackedFloat32Array = PackedFloat32Array()


## The cue playing now (the newest deck), "" for none.
var cue: String = ""
## Gain (0..1) the ducking leaves now.
var duck: float = 1.0
## How many times a cue was started (tests).
var cues_started: int = 0

var _decks: Array[Deck] = []
var _driver_gains: PackedFloat32Array = PackedFloat32Array()
var _has_driver: bool = false
var _duck_left: float = 0.0
var _duck_gain: float = 1.0
var _duck_attack: float = 0.0
var _duck_release: float = 0.0
var _duck_hold: float = 0.0
var _last_floor: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RoomAcoustics.apply()
	_duck_gain = db_to_linear(Data.num(DATA_FILE, "duck_db"))
	_duck_attack = Data.num(DATA_FILE, "duck_attack_s")
	_duck_hold = Data.num(DATA_FILE, "duck_hold_s")
	_duck_release = Data.num(DATA_FILE, "duck_release_s")
	get_tree().scene_changed.connect(_on_scene_changed)
	Events.floor_entered.connect(_on_floor_entered)
	Events.enemy_killed.connect(_on_enemy_killed)
	Events.loadout_opened.connect(_on_loadout_opened)
	Events.run_ended.connect(_on_run_ended)
	Events.pulse_emitted.connect(_on_pulse)
	Events.tracker_pinged.connect(_on_tracker_pinged)
	# The main scene is already current before the first scene_changed.
	_on_scene_changed.call_deferred()


## Starts `cue_id` (a key of music.json cues) with a crossfade (fade_s < 0: the cue's fade_in_s,
## else crossfade_s). Playing the cue already on does nothing. "" fades the music out.
func play(cue_id: String, fade_s: float = -1.0) -> void:
	if cue_id == cue:
		return
	if cue_id == "":
		stop(fade_s)
		return
	if not Data.has_value(DATA_FILE, "cues." + cue_id):
		push_error("Music: no cue %s in data/music.json" % cue_id)
		return
	var seconds: float = fade_s
	if seconds < 0.0:
		var own: String = "cues.%s.fade_in_s" % cue_id
		seconds = Data.num(DATA_FILE, own) if Data.has_value(DATA_FILE, own) else Data.num(DATA_FILE, "crossfade_s")
	_fade_out_all(seconds)
	var deck := _build_deck(cue_id)
	deck.rate = 1.0 / seconds if seconds > 0.0 else INF
	_decks.append(deck)
	cue = cue_id
	cues_started += 1
	for player: AudioStreamPlayer in deck.players:
		player.play()
	_apply(deck)


## Fades every cue out (fade_s < 0: stop_fade_s).
func stop(fade_s: float = -1.0) -> void:
	_fade_out_all(fade_s if fade_s >= 0.0 else Data.num(DATA_FILE, "stop_fade_s"))
	cue = ""


## Starts `cue_id` only if no driven cue plays now (a player spawned outside a run's floor flow).
func play_if_idle(cue_id: String) -> void:
	if not is_driven(cue):
		play(cue_id)


## MusicDirector: the gain (0..1) of each stem of a driven cue, in the stems order of music.json.
func set_layers(gains: PackedFloat32Array) -> void:
	_driver_gains = gains
	_has_driver = true


## MusicDirector leaving the tree: a driven cue goes back to its bed.
func release_layers() -> void:
	_has_driver = false


func is_driven(cue_id: String) -> bool:
	return cue_id != "" and Data.has_value(DATA_FILE, "cues." + cue_id) and Data.flag(DATA_FILE, "cues.%s.driven" % cue_id)


## The cue a floor plays (data/levels.json floors.<id>), "" if the floor is unknown.
static func cue_for_floor(floor_id: String) -> String:
	var key: String = "floors." + floor_id
	if not Data.has_value(LEVELS_FILE, key):
		return ""
	var act: int = Data.integer(LEVELS_FILE, key + ".act")
	var boss: bool = Data.text(LEVELS_FILE, key + ".objective") == BOSS_OBJECTIVE
	return Data.text(DATA_FILE, "boss_cue" if boss else "act_cue") % act


## The cue a scene file starts, "" if it starts none.
static func cue_for_scene(scene_path: String) -> String:
	var scenes: Dictionary = Data.section(DATA_FILE, "scenes")
	return String(scenes.get(scene_path, ""))


## The deck of the cue playing now (null for none).
func current_deck() -> Deck:
	return _decks.back() if not _decks.is_empty() and _decks.back().target > 0.0 else null


func deck_count() -> int:
	return _decks.size()


## The gain (0..1) a stem of the current cue plays at now, after its fade and the duck (tests).
func stem_gain(index: int) -> float:
	var deck := current_deck()
	if deck == null or index >= deck.gains.size():
		return 0.0
	return deck.gains[index] * deck.fade * duck


## How many stems of the current cue are audible now.
func audible_stems() -> int:
	var count: int = 0
	var deck := current_deck()
	if deck != null:
		for i: int in deck.players.size():
			if stem_gain(i) > SILENT_GAIN:
				count += 1
	return count


func _process(delta: float) -> void:
	# The duck: down fast while held, back slowly.
	_duck_left = maxf(_duck_left - delta, 0.0)
	var duck_target: float = _duck_gain if _duck_left > 0.0 else 1.0
	var duck_s: float = _duck_attack if duck_target < duck else _duck_release
	duck = move_toward(duck, duck_target, absf(1.0 - _duck_gain) * delta / duck_s if duck_s > 0.0 else 1.0)
	for deck: Deck in _decks.duplicate():
		deck.fade = move_toward(deck.fade, deck.target, deck.rate * delta)
		if deck == current_deck() and deck.driven:
			_take_driver_gains(deck)
		if deck.target <= 0.0 and deck.fade <= 0.0:
			_decks.erase(deck)
			for player: AudioStreamPlayer in deck.players:
				player.stop()
			deck.queue_free()
		else:
			_apply(deck)


func _take_driver_gains(deck: Deck) -> void:
	for i: int in deck.gains.size():
		if _has_driver:
			deck.gains[i] = _driver_gains[i] if i < _driver_gains.size() else 0.0
		else:
			deck.gains[i] = 1.0 if i == BED else 0.0


func _apply(deck: Deck) -> void:
	for i: int in deck.players.size():
		var gain: float = deck.gains[i] * deck.fade * duck
		deck.players[i].volume_db = deck.base_db[i] + linear_to_db(maxf(gain, SILENT_GAIN))


func _fade_out_all(seconds: float) -> void:
	for deck: Deck in _decks:
		deck.target = 0.0
		deck.rate = 1.0 / seconds if seconds > 0.0 else INF


func _build_deck(cue_id: String) -> Deck:
	var deck := Deck.new()
	deck.name = "Deck_" + cue_id
	deck.cue = cue_id
	deck.driven = Data.flag(DATA_FILE, "cues.%s.driven" % cue_id)
	var dir: String = Data.text(DATA_FILE, "dir")
	for stem: String in Data.texts(DATA_FILE, "cues.%s.stems" % cue_id):
		var player := AudioStreamPlayer.new()
		player.name = stem
		player.bus = MUSIC_BUS
		var stream := load(dir + "%s_%s.ogg" % [cue_id, stem]) as AudioStreamOggVorbis
		if stream == null:
			push_error("Music: no stem %s_%s.ogg in %s" % [cue_id, stem, dir])
			continue
		stream.loop = true
		player.stream = stream
		player.volume_db = linear_to_db(SILENT_GAIN)
		deck.add_child(player)
		deck.players.append(player)
		deck.base_db.append(Data.num(DATA_FILE, "cues.%s.volume_db.%s" % [cue_id, stem]))
		deck.gains.append(1.0)
	if deck.driven:
		_take_driver_gains(deck)
	add_child(deck)
	return deck


func _on_scene_changed() -> void:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return
	var cue_id: String = cue_for_scene(scene.scene_file_path)
	if cue_id != "":
		play(cue_id)


func _on_floor_entered(floor_id: String) -> void:
	_last_floor = floor_id
	var cue_id: String = cue_for_floor(floor_id)
	if cue_id != "":
		play(cue_id)


func _on_enemy_killed(enemy: Node3D, _position: Vector3) -> void:
	if enemy == null or not enemy.is_in_group(BOSS_GROUP):
		return
	var key: String = "floors.%s.next" % _last_floor
	var last_floor: bool = Data.has_value(LEVELS_FILE, key) and Data.text(LEVELS_FILE, key) == ""
	play(Data.text(DATA_FILE, "ending_cue" if last_floor else "after_boss_cue"))


func _on_loadout_opened(_cleared_act: int, _next_floor_id: String) -> void:
	play(Data.text(DATA_FILE, "loadout_cue"))


func _on_run_ended(summary: Dictionary) -> void:
	var cleared: bool = bool(summary.get(CLEARED_KEY, false))
	play(Data.text(DATA_FILE, "ending_cue" if cleared else "run_over_cue"))


func _on_pulse(_origin: Vector3, _noise_radius: float, _source: Node) -> void:
	_duck_left = _duck_hold


func _on_tracker_pinged(_origin: Vector3, _found: int, _source: Node) -> void:
	_duck_left = _duck_hold
