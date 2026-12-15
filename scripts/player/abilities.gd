class_name Abilities
extends Node
## The character's ability on the "ability" input (Q / LB), picked by data/characters.json
## "<character>.ability" (docs/04-characters.md):
##   overclock (WARDEN-7): the next overclock_pulses pulses cost no heat and cool down in only
##     overclock_pulse_cooldown_s. They must be used within overclock_window_s. Once per room.
##   survey_beacon (Ines Varga): drops a SurveyBeacon where she stands; it pulses on its own and
##     draws enemies to it. She carries beacon_carry of them; used ones come back in the next new
##     room. Standing within beacon_pickup_radius_m of a live beacon, the same input picks it back
##     up (the beacon comes back at once).
##   flare_gun (Sgt. Okafor): fires a Flare along the aim; it lands at the first wall within
##     flare_range_m and lights flare_radius_m around it with silent scans for flare_lifetime_s.
##     The shot is a noise of flare_noise_radius_m. Once per room.
##   scream (Subject 9): one huge pulse (her pulse range x scream_range_mult, skipping the cooldown,
##     free), a noise of scream_noise_radius_m, and every enemy within scream_stun_radius_m is
##     stunned for scream_stun_s (Enemy.on_stun; bosses shrug it off). Once per room.
## "Once per room" (docs/04-characters.md): there is no timer. A RoomTracker child watches the
## player; walking into a room for the first time on a floor (one whose kind recharges, data/
## levels.json rooms.recharge_on_entry) calls reset_recharge(), which makes Overclock, the flare and the Scream ready and
## refills the beacons. A scene without rooms (tests, the grey box) never recharges.
## Child of the Player; the player calls setup() once its character is known.

signal ability_used(kind: String)
signal ability_ended(kind: String)
signal beacon_picked_up(beacon: SurveyBeacon)

const DATA_FILE: String = "characters"
const OVERCLOCK: String = "overclock"
const SURVEY_BEACON: String = "survey_beacon"
const FLARE_GUN: String = "flare_gun"
const SCREAM: String = "scream"
const ENEMY_GROUP: StringName = &"enemy"
const STUN_METHOD: StringName = &"on_stun"
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
const AUDIO_FILE: String = "audio"
const SFX_BUS: StringName = &"SFX"
const NEXT_ROOM_TEXT: String = "NEXT ROOM"

## Which ability this character has ("" for none).
var kind: String = ""
## Overclock was used in this room; it is ready again in the next new room.
var spent: bool = false
var uses: int = 0
## Times a new room made the ability ready again.
var room_recharges: int = 0
var room_tracker: RoomTracker

## Overclock state.
var overclock_active: bool = false
var overclock_pulses: int = 0
var overclock_cooldown_s: float = 0.0
var overclock_window_s: float = 0.0
var _window_left: float = 0.0

## Survey beacons dropped so far, and the latest one (null once it is gone).
var beacons_dropped: int = 0
var beacons_picked_up: int = 0
var last_beacon: SurveyBeacon
## Beacons she carries at most, and has now.
var beacon_carry: int = 0
var beacons_left: int = 0
var beacon_pickup_radius: float = 0.0
## Her beacons still out in the level.
var live_beacons: Array[SurveyBeacon] = []

## Flares fired so far, and the latest one (null once it has burnt out).
var flares_fired: int = 0
var last_flare: Flare
## Enemies the last Scream stunned.
var last_stunned: int = 0

var _player: Player
var _audio: AudioStreamPlayer
var _pickup_audio: AudioStreamPlayer


func setup(player: Player) -> void:
	_player = player
	var key: String = player.character_id + "."
	kind = Data.text(DATA_FILE, key + "ability")
	if kind == OVERCLOCK:
		overclock_pulses = Data.integer(DATA_FILE, key + "overclock_pulses")
		overclock_cooldown_s = Data.num(DATA_FILE, key + "overclock_pulse_cooldown_s")
		overclock_window_s = Data.num(DATA_FILE, key + "overclock_window_s")
	elif kind == SURVEY_BEACON:
		beacon_carry = Data.integer(DATA_FILE, key + "beacon_carry")
		beacons_left = beacon_carry
		beacon_pickup_radius = Data.num(DATA_FILE, key + "beacon_pickup_radius_m")
	_audio = AudioStreamPlayer.new()
	_audio.name = "AbilitySound"
	_audio.bus = SFX_BUS
	if Data.has_value(AUDIO_FILE, "ability_%s_sound" % kind):
		_audio.stream = load(SOUND_PATH % Data.text(AUDIO_FILE, "ability_%s_sound" % kind)) as AudioStream
		_audio.volume_db = Data.num(AUDIO_FILE, "ability_%s_volume_db" % kind)
	add_child(_audio)
	_pickup_audio = AudioStreamPlayer.new()
	_pickup_audio.name = "PickupSound"
	_pickup_audio.bus = SFX_BUS
	if Data.has_value(AUDIO_FILE, "ability_%s_pickup_sound" % kind):
		_pickup_audio.stream = load(SOUND_PATH % Data.text(AUDIO_FILE, "ability_%s_pickup_sound" % kind)) as AudioStream
		_pickup_audio.volume_db = Data.num(AUDIO_FILE, "ability_%s_pickup_volume_db" % kind)
	add_child(_pickup_audio)
	room_tracker = RoomTracker.new()
	room_tracker.name = "RoomTracker"
	room_tracker.setup(player)
	room_tracker.room_entered.connect(_on_room_entered)
	add_child(room_tracker)


func is_ready() -> bool:
	if kind == SURVEY_BEACON:
		return beacons_left > 0 or nearby_beacon() != null
	return not kind.is_empty() and not spent and not is_active()


func is_active() -> bool:
	return overclock_active


## Uses the ability if it is ready. Returns true if it did something.
func try_use() -> bool:
	if _player == null or _player.dead or not is_ready():
		return false
	if kind == SURVEY_BEACON:
		var near: SurveyBeacon = nearby_beacon()
		if near != null:
			return _pick_up(near)
	var used: bool = false
	match kind:
		OVERCLOCK:
			used = _start_overclock()
		SURVEY_BEACON:
			used = _drop_beacon()
		FLARE_GUN:
			used = _fire_flare()
		SCREAM:
			used = _scream()
	if not used:
		return false
	uses += 1
	if kind != SURVEY_BEACON:
		spent = true
	if _audio.stream != null:
		_audio.play()
	ability_used.emit(kind)
	return true


## A new room: the ability is ready again ("once per room").
func reset_recharge() -> void:
	spent = false
	beacons_left = beacon_carry


## Her live beacon within beacon_pickup_radius_m, or null.
func nearby_beacon() -> SurveyBeacon:
	if _player == null:
		return null
	_forget_dead_beacons()
	for beacon: SurveyBeacon in live_beacons:
		if beacon.is_queued_for_deletion():
			continue
		var flat: Vector3 = beacon.global_position - _player.global_position
		flat.y = 0.0
		if flat.length() <= beacon_pickup_radius:
			return beacon
	return null


## "OVERCLOCK READY [Q]", "OVERCLOCK x3" while running, "OVERCLOCK NEXT ROOM" once used.
## Survey beacon: "SURVEY BEACON [Q] x2" (beacons left), "PICK UP BEACON [Q]" beside one of hers,
## "SURVEY BEACON x0 NEXT ROOM" with none left.
func status_text() -> String:
	if kind.is_empty():
		return ""
	var label: String = kind.replace("_", " ").to_upper()
	if kind == SURVEY_BEACON:
		if nearby_beacon() != null:
			return "PICK UP BEACON [Q]"
		if beacons_left > 0:
			return "%s [Q] x%d" % [label, beacons_left]
		return "%s x0 %s" % [label, NEXT_ROOM_TEXT]
	if overclock_active:
		return "%s x%d" % [label, _player.heat.free_pulses if _player.heat != null else 0]
	if spent:
		return "%s %s" % [label, NEXT_ROOM_TEXT]
	return "%s READY [Q]" % label


func _physics_process(delta: float) -> void:
	if overclock_active:
		_window_left -= delta
		var heat: ScannerHeat = _player.heat
		if _window_left <= 0.0 or heat == null or heat.free_pulses <= 0:
			_end_overclock()
	elif kind == SURVEY_BEACON:
		_forget_dead_beacons()


func _on_room_entered(room: RoomModule, first_visit: bool) -> void:
	if not first_visit or kind.is_empty() or not RoomTracker.recharges(room):
		return
	reset_recharge()
	room_recharges += 1


func _start_overclock() -> bool:
	var heat: ScannerHeat = _player.heat
	# Overclock needs a heat scanner that is running.
	if heat == null or not heat.can_scan():
		return false
	heat.start_free_pulses(overclock_pulses)
	overclock_active = true
	_window_left = overclock_window_s
	_player.refresh_overcharge()
	return true


func _drop_beacon() -> bool:
	if beacons_left <= 0:
		return false
	beacons_left -= 1
	var beacon := SurveyBeacon.new()
	beacons_dropped += 1
	beacon.name = "SurveyBeacon%d" % beacons_dropped
	beacon.setup(_player.character_id)
	get_tree().current_scene.add_child(beacon)
	beacon.global_position = _player.global_position
	last_beacon = beacon
	live_beacons.append(beacon)
	return true


## Drops beacons that died (lifetime over) from live_beacons. Freed ones can't be typed, so this
## walks the list by index.
func _forget_dead_beacons() -> void:
	for i: int in range(live_beacons.size() - 1, -1, -1):
		var entry: Variant = live_beacons[i]
		if not is_instance_valid(entry) or (entry as Node).is_queued_for_deletion():
			live_beacons.remove_at(i)


func _pick_up(beacon: SurveyBeacon) -> bool:
	live_beacons.erase(beacon)
	beacon.queue_free()
	beacons_left = mini(beacons_left + 1, beacon_carry)
	beacons_picked_up += 1
	if _pickup_audio.stream != null:
		_pickup_audio.play()
	beacon_picked_up.emit(beacon)
	return true


func _fire_flare() -> bool:
	var key: String = _player.character_id + "."
	var from: Vector3 = _player.global_position + Vector3.UP * _player.aim_height
	var landing: Vector3 = Flare.landing_point(_player.get_world_3d().direct_space_state, from,
		_player.aim_direction, Data.num(DATA_FILE, key + "flare_range_m"))
	var flare := Flare.new()
	flares_fired += 1
	flare.name = "Flare%d" % flares_fired
	flare.setup(_player.character_id)
	get_tree().current_scene.add_child(flare)
	flare.global_position = Vector3(landing.x, _player.global_position.y, landing.z)
	last_flare = flare
	Events.noise_made.emit(_player.global_position, Data.num(DATA_FILE, key + "flare_noise_radius_m"), _player)
	return true


func _scream() -> bool:
	var key: String = _player.character_id + "."
	var emitter: PulseEmitter = _player.emitter
	var skip: bool = emitter.ignore_cooldown
	emitter.ignore_cooldown = true
	_player.pulse_range_boost = Data.num(DATA_FILE, key + "scream_range_mult")
	var fired: bool = emitter.try_pulse()
	_player.pulse_range_boost = 1.0
	emitter.ignore_cooldown = skip
	if not fired:
		return false
	var origin: Vector3 = _player.global_position
	Events.noise_made.emit(origin, Data.num(DATA_FILE, key + "scream_noise_radius_m"), _player)
	var radius: float = Data.num(DATA_FILE, key + "scream_stun_radius_m")
	var seconds: float = Data.num(DATA_FILE, key + "scream_stun_s")
	last_stunned = 0
	for node: Node in get_tree().get_nodes_in_group(ENEMY_GROUP):
		var enemy := node as Node3D
		if enemy == null or not enemy.has_method(STUN_METHOD):
			continue
		var flat: Vector3 = enemy.global_position - origin
		flat.y = 0.0
		if flat.length() <= radius and enemy.call(STUN_METHOD, seconds):
			last_stunned += 1
	return true


func _end_overclock() -> void:
	overclock_active = false
	if _player.heat != null:
		_player.heat.end_free_pulses()
	_player.refresh_overcharge()
	ability_ended.emit(OVERCLOCK)
