class_name AutoScanner
extends Node3D
## The auto scanner upgrade (data/mods.json "auto_scanner", the first story upgrade): every
## interval_s it sends a short scan ring from where the player stands, at no battery or heat cost.
## Walls and enemies it touches show as with a pulse (enemies are tagged). It is quiet, not silent:
## each scan is a noise of noise_radius_m (Events.noise_made), so enemies close by hear it, but
## it is not a pulse (no Events.pulse_emitted: Listeners, the camera zoom and the pulse count ignore
## it). It waits while the player is dead or walking down the stairs, and while the player's own pulse is under way.
## RunUpgrades adds it and calls set_level() when the build changes.

const MOD_ID: String = "auto_scanner"

## The level of the upgrade (0 = off).
var level: int = 0
var interval_s: float = 0.0
var noise_radius_m: float = 0.0
var scans: int = 0
## The scan wave itself: a helper emitter (no battery, after the player's pulse in the ray budget).
var emitter: PulseEmitter

var _player: Player
var _next_s: float = 0.0


func _ready() -> void:
	emitter = PulseEmitter.new()
	emitter.name = "AutoScanWave"
	emitter.silent = true
	emitter.uses_battery = false
	emitter.ignore_cooldown = true
	add_child(emitter)


## Follows `player` (its position and death).
func set_player(player: Player) -> void:
	_player = player


func set_level(new_level: int) -> void:
	var was_off: bool = level <= 0
	level = new_level
	if level <= 0:
		return
	interval_s = UpgradeRules.level_value(MOD_ID, level, "interval_s", 0.0)
	noise_radius_m = UpgradeRules.level_value(MOD_ID, level, "noise_radius_m", 0.0)
	emitter.range_m = UpgradeRules.level_value(MOD_ID, level, "range_m", 0.0)
	emitter.dot_lifetime = UpgradeRules.level_value(MOD_ID, level, "dot_lifetime_s", emitter.dot_lifetime)
	if was_off:
		_next_s = interval_s


## Seconds until the next scan.
func time_to_next() -> float:
	return _next_s


func _physics_process(delta: float) -> void:
	if level <= 0 or _player == null or not is_instance_valid(_player) or _player.dead or _player.descending:
		return
	_next_s -= delta
	if _next_s > 0.0:
		return
	# Never on top of the player's own wave: wait for it to finish.
	if emitter.active or (_player.emitter != null and _player.emitter.active):
		return
	emitter.wave_speed = _player.emitter.wave_speed if _player.emitter != null else emitter.wave_speed
	emitter.global_position = _player.global_position
	if emitter.try_pulse():
		scans += 1
		_next_s = interval_s
		if noise_radius_m > 0.0:
			Events.noise_made.emit(_player.global_position, noise_radius_m, self)
