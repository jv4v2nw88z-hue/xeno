extends XenoTestScene
## Test: the director's horror tools. A fake blip (Events.fake_blip) lands on walkable floor at
## fake_blip_min..max_m from the player; a distant sound plays behind the player (against their
## aim), on the Enemies bus, where nothing is. The director fires them on its own only while the
## threat builds and is high enough: not at low threat, not during a surge.
## Play (F6): the director here spawns nothing. Pulse and shoot to raise the threat (F3 shows it);
## past distant_sound_min_threat you start hearing things behind you, past fake_blip_min_threat the
## sensor HUD shows blips that aren't there.

const SETTLE_FRAMES: int = 10
const WATCH_FRAMES: int = 30
const SNAP_TOLERANCE_M: float = 0.1
const RANGE_TOLERANCE_M: float = 1.0
const ANGLE_TOLERANCE_RAD: float = 0.05
## Threat between the two tools' thresholds and the surge, and below both.
const HIGH_THREAT: float = 0.6
const LOW_THREAT: float = 0.1

var _blips: Array[Vector3] = []

@onready var _player: Player = $Player
@onready var _director: Director = $Director
@onready var _level: GreyBoxLevel = $GreyBox01


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	Events.fake_blip.connect(func(pos: Vector3) -> void: _blips.append(pos))
	var horror: HorrorTools = _director.horror
	var key: String = "director."
	check(horror != null, "the director has its horror tools")

	# A fake blip by hand.
	var pos: Vector3 = horror.fake_blip()
	check(_blips.size() == 1 and _blips[0] == pos, "fake_blip() fires Events.fake_blip with its position")
	var distance: float = _flat(pos).distance_to(_flat(_player.global_position))
	check(distance <= _num(key + "fake_blip_max_m") + RANGE_TOLERANCE_M, "it is within fake_blip_max_m of the player (%.1f m)" % distance)
	var map: RID = get_world_3d().navigation_map
	var on_mesh: Vector3 = NavigationServer3D.map_get_closest_point(map, pos)
	check(_flat(on_mesh).distance_to(_flat(pos)) < SNAP_TOLERANCE_M, "it lands on walkable floor, where something could stand")

	# A distant sound by hand: behind the player.
	var aim: Vector3 = _player.aim_direction
	var sound: AudioStreamPlayer3D = horror.distant_sound()
	check(sound != null and sound.playing and sound.bus == &"Enemies", "distant_sound() plays a 3D sound on the Enemies bus")
	var offset: Vector3 = sound.global_position - _player.global_position
	offset.y = 0.0
	check(offset.length() >= _num(key + "distant_sound_min_m") - SNAP_TOLERANCE_M and offset.length() <= _num(key + "distant_sound_max_m") + SNAP_TOLERANCE_M,
		"it is distant_sound_min..max_m away (%.1f m)" % offset.length())
	var angle: float = offset.normalized().angle_to(-aim)
	check(angle <= deg_to_rad(_num(key + "distant_sound_spread_deg")) + ANGLE_TOLERANCE_RAD,
		"it is behind the player, within distant_sound_spread_deg of straight back (%.0f deg)" % rad_to_deg(angle))

	# On its own: nothing at low threat.
	var blips: int = horror.fake_blips
	var sounds: int = horror.sounds_played
	_director.pressure = LOW_THREAT
	horror.blip_left = 0.0
	horror.sound_left = 0.0
	await wait_physics_frames(WATCH_FRAMES)
	check(horror.fake_blips == blips and horror.sounds_played == sounds, "at low threat neither tool fires")

	# High threat while it builds: both fire when their timers run out.
	_director.pressure = HIGH_THREAT
	await wait_physics_frames(2)
	check(horror.fake_blips == blips + 1 and _blips.size() == 2, "past fake_blip_min_threat a fake blip fires")
	check(horror.sounds_played == sounds + 1, "past distant_sound_min_threat a distant sound plays")
	check(horror.blip_left >= _num(key + "fake_blip_interval_min_s") - SNAP_TOLERANCE_M, "then waits at least fake_blip_interval_min_s")

	# Not during a surge.
	_director.pressure = _num(key + "surge_threshold")
	await wait_physics_frames(2)
	check(_director.phase == Director.Phase.SURGE, "a surge starts")
	horror.blip_left = 0.0
	horror.sound_left = 0.0
	await wait_physics_frames(WATCH_FRAMES)
	check(horror.fake_blips == blips + 1 and horror.sounds_played == sounds + 1, "during a surge the tricks stop")


func _num(path: String) -> float:
	return Data.num("enemies", path)


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
