class_name Flare
extends Node3D
## Sgt. Okafor's flare (docs/04-characters.md, "Flare gun: lights a large area with real light for
## 8 s"). PLACEHOLDER design: numbers in data/characters.json "<id>.flare_*".
## Abilities fires it along his aim: it lands at the first wall within flare_range_m (or at full
## range) and burns for flare_lifetime_s. The world is only ever seen through scans, so "real light"
## is a silent scan, like the Floodlight power-up: every flare_interval_s a short silent ring of
## flare_radius_m paints the walls and tags enemies around it. Nothing hears the light (no
## noise_made), and light shows a Sponge like any enemy. The shot itself is a noise of
## flare_noise_radius_m where he stands (Abilities makes it).
## The ring is a helper emitter (no battery, after the player's pulse in the ray budget).

const DATA_FILE: String = "characters"
## data/fx.json lit.emitter_kinds keys the flare gun's light by this name.
const EMITTER_NAME: String = "FlareLight"
## The flare burns this high off the floor.
const BURN_HEIGHT_M: float = 0.3

var character_id: String = ""
var lifetime_left: float = 0.0
var scans: int = 0
var emitter: PulseEmitter

var _interval: float = 0.0
var _next_scan: float = 0.0
var _radius: float = 0.0
var _wave_speed: float = 0.0
var _dot_lifetime: float = 0.0


## Reads the flare numbers of character `id`. Call before adding it to the tree.
func setup(id: String) -> void:
	character_id = id
	setup_from(DATA_FILE, id + ".flare_", EMITTER_NAME)


## Reads lifetime_s, interval_s, radius_m, wave_speed_mps and dot_lifetime_s from `file` under
## `key` (a prefix such as "okafor.flare_" or "flare.") and names the light emitter
## `emitter_name`, which data/fx.json lit.emitter_kinds maps to a lit kind. HandFlare uses this.
func setup_from(file: String, key: String, emitter_name: String) -> void:
	lifetime_left = Data.num(file, key + "lifetime_s")
	_interval = Data.num(file, key + "interval_s")
	_radius = Data.num(file, key + "radius_m")
	_wave_speed = Data.num(file, key + "wave_speed_mps")
	_dot_lifetime = Data.num(file, key + "dot_lifetime_s")
	emitter = PulseEmitter.new()
	emitter.name = emitter_name
	emitter.silent = true
	emitter.uses_battery = false
	emitter.ignore_cooldown = true
	emitter.position = Vector3(0.0, BURN_HEIGHT_M, 0.0)
	add_child(emitter)


func _ready() -> void:
	# The emitter read data/pulse.json in its own _ready (which runs first); the flare's own
	# light replaces that.
	emitter.range_m = _radius
	emitter.wave_speed = _wave_speed
	emitter.dot_lifetime = _dot_lifetime


## Where a flare fired from `from` along `dir` lands: the first wall within `range_m`, pulled back
## a little so the light isn't inside the wall, else the end of its flight.
static func landing_point(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, range_m: float) -> Vector3:
	var to: Vector3 = from + dir * range_m
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return to
	return (hit["position"] as Vector3) - dir * BURN_HEIGHT_M


func _physics_process(delta: float) -> void:
	_burn(delta)


## One physics step of burning: counts the lifetime down and fires the next light ring when due.
func _burn(delta: float) -> void:
	lifetime_left -= delta
	if lifetime_left <= 0.0:
		queue_free()
		return
	_next_scan -= delta
	if _next_scan <= 0.0 and not emitter.active:
		_next_scan = _interval
		if emitter.try_pulse():
			scans += 1
