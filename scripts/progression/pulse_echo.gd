class_name PulseEcho
extends Node3D
## The echo upgrade (data/mods.json "echo"): echo_delay_s after each of the player's own pulses,
## a free second wave starts from the same spot, out to echo_range_mult of that pulse's range.
## It is silent (the enemies already heard the pulse) and costs no battery or heat.
## RunUpgrades adds it and calls set_level() when the build changes.

const MOD_ID: String = "echo"

var level: int = 0
var delay_s: float = 0.0
var range_mult: float = 0.0
var echoes: int = 0
var emitter: PulseEmitter

var _player: Player
## Pulse origins waiting for their echo, with the seconds left.
var _pending: Array[Vector3] = []
var _pending_left: PackedFloat32Array = PackedFloat32Array()
var _pending_range: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	emitter = PulseEmitter.new()
	emitter.name = "EchoWave"
	emitter.silent = true
	emitter.uses_battery = false
	emitter.ignore_cooldown = true
	add_child(emitter)
	Events.pulse_emitted.connect(_on_pulse_emitted)


func set_player(player: Player) -> void:
	_player = player


func set_level(new_level: int) -> void:
	level = new_level
	delay_s = UpgradeRules.level_value(MOD_ID, level, "echo_delay_s", 0.0)
	range_mult = UpgradeRules.level_value(MOD_ID, level, "echo_range_mult", 0.0)


func pending_count() -> int:
	return _pending.size()


func _on_pulse_emitted(origin: Vector3, _noise_radius: float, source: Node) -> void:
	if level <= 0 or _player == null or not is_instance_valid(_player) or source != _player.emitter:
		return
	_pending.append(origin)
	_pending_left.append(delay_s)
	_pending_range.append(_player.emitter.pulse_range_m * range_mult)


func _physics_process(delta: float) -> void:
	if _pending.is_empty():
		return
	for i: int in _pending_left.size():
		_pending_left[i] -= delta
	if _pending_left[0] > 0.0 or emitter.active:
		return
	if _player == null or not is_instance_valid(_player) or _player.dead:
		_pending.clear()
		_pending_left.clear()
		_pending_range.clear()
		return
	emitter.range_m = _pending_range[0]
	emitter.wave_speed = _player.emitter.wave_speed
	emitter.dot_lifetime = _player.emitter.dot_lifetime
	emitter.global_position = _pending[0]
	_pending.remove_at(0)
	_pending_left.remove_at(0)
	_pending_range.remove_at(0)
	if emitter.try_pulse():
		echoes += 1
