class_name HandFlares
extends Node
## The hand flares a character carries (docs/03-lidar-system.md "Light is rare", docs/05: the Sponge
## is shown by flares and fire). Every character can carry them, Okafor's Flare gun aside. Found as
## pickups (data/drops.json weights "flare", kind "flare") and a few at the start of a run
## (start_carried); carried between floors by RunSave. The "throw_flare" action (F / D-pad down)
## throws one along the aim: it lands throw_m away or just short of the first wall (HandFlare).
## Throwing is silent; the landing is a small noise. One throw per throw_cooldown_s.
## Made by Player in code. Tuning: data/pickups.json "flare".
## Crafting flares from scrap at workbenches (docs/06-progression.md) waits for the workbench system.

const DATA_FILE: String = "pickups"
const KEY: String = "flare."
const AUDIO_FILE: String = "audio"
const ACTION: StringName = &"throw_flare"
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
const SFX_BUS: StringName = &"SFX"
## Physics layer 1 (world): what stops a thrown flare.
const WORLD_MASK: int = 1

var carried: int = 0
var thrown: int = 0
var last_flare: HandFlare
var cooldown_left: float = 0.0

var _player: Player
var _throw_audio: AudioStreamPlayer


func setup(player: Player) -> void:
	_player = player
	carried = clampi(Data.integer(DATA_FILE, KEY + "start_carried"), 0, max_carried())
	_throw_audio = AudioStreamPlayer.new()
	_throw_audio.name = "ThrowSound"
	_throw_audio.stream = load(SOUND_PATH % Data.text(DATA_FILE, KEY + "throw_sound")) as AudioStream
	_throw_audio.volume_db = Data.num(AUDIO_FILE, "flare_throw_volume_db")
	_throw_audio.bus = SFX_BUS
	add_child(_throw_audio)


func max_carried() -> int:
	return Data.integer(DATA_FILE, KEY + "max_carried")


## Adds flares to carry, up to max_carried. Returns how many were taken (0 if full).
func add(count: int) -> int:
	var taken: int = clampi(max_carried() - carried, 0, maxi(count, 0))
	carried += taken
	return taken


## Sets the count outright (RunSave), kept within 0..max_carried.
func set_carried(count: int) -> void:
	carried = clampi(count, 0, max_carried())


func _physics_process(delta: float) -> void:
	cooldown_left = maxf(cooldown_left - delta, 0.0)


## Where a flare thrown from the player along `direction` comes down: throw_m away, or
## wall_margin_m short of the first wall on the way, at the player's floor height.
func landing_point(direction: Vector3) -> Vector3:
	var from: Vector3 = _hand_position()
	var reach: float = Data.num(DATA_FILE, KEY + "throw_m")
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * reach, WORLD_MASK)
	var hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		reach = maxf(from.distance_to(hit["position"]) - Data.num(DATA_FILE, KEY + "wall_margin_m"), 0.0)
	return _player.global_position + direction * reach


## Throws a carried flare along `direction` (default: where the player aims). Returns the flare, or
## null if none is carried, the player is dead or the last throw was too recent.
func throw(direction: Vector3 = Vector3.ZERO) -> HandFlare:
	if carried <= 0 or _player == null or _player.dead or cooldown_left > 0.0:
		return null
	if direction == Vector3.ZERO:
		direction = _player.aim_direction
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return null
	direction = direction.normalized()
	var flare := HandFlare.new()
	thrown += 1
	flare.name = "HandFlare%d" % thrown
	flare.launch(_hand_position(), landing_point(direction))
	carried -= 1
	cooldown_left = Data.num(DATA_FILE, KEY + "throw_cooldown_s")
	get_tree().current_scene.add_child(flare)
	last_flare = flare
	_throw_audio.play()
	Events.flare_thrown.emit(flare.start, flare.target)
	return flare


func _hand_position() -> Vector3:
	return _player.global_position + Vector3(0.0, Data.num(DATA_FILE, KEY + "throw_height_m"), 0.0)
