class_name ScannerHeat
extends Node
## WARDEN-7's scanner heat (docs/04-characters.md: "runs on heat, not battery"; "overheating shuts
## the scanner off for 5 s"). Each pulse adds heat_per_pulse and each second of focus beam
## heat_per_focus_s. Heat cools at cool_per_s once cool_delay_s has passed since the last heat.
## Reaching heat_max overheats the scanner: can_scan() is false for overheat_shutdown_s while the
## heat bleeds away, then the scanner comes back.
##
## Joins group "scanner_power" (docs/contracts.md): Agent 1's PulseEmitter and FocusBeam ask it
## uses_battery() / can_scan() and report on_pulse_fired() / on_focus_tick(delta).
## Free pulses: an Overclock charge (start_free_pulses) is spent instead of heat; while the emitter
## is overcharged (the Overcharge power-up) a pulse costs nothing either.
## Bridge until the emitter calls on_pulse_fired() itself: the heat also listens to the emitter's
## pulse_started. A pulse reported both ways in the same physics frame counts once.
## Emits Events.heat_changed(0..1 of heat_max) whenever the heat changes.
## Tuning: data/characters.json, the character's heat_* and overheat_* keys.

signal overheated()
signal recovered()
## An Overclock charge was spent; `left` charges remain.
signal free_pulse_spent(left: int)

const GROUP: StringName = &"scanner_power"
const DATA_FILE: String = "characters"
## Heat changes smaller than this (as a fraction) are not re-sent on Events.heat_changed.
const REPORT_EPSILON: float = 0.001

var heat_max: float
var heat_per_pulse: float
var heat_per_focus_s: float
var cool_per_s: float
var cool_delay_s: float
var overheat_shutdown_s: float

var heat: float = 0.0
## Seconds left with the scanner off after an overheat.
var shutdown_left: float = 0.0
## Pulses that cost no heat (Overclock).
var free_pulses: int = 0
## Counters, for tests and the HUD.
var pulses_heated: int = 0
var overheats: int = 0

var _cool_wait: float = 0.0
var _last_pulse_frame: int = -1
var _reported: float = -1.0
var _emitter: PulseEmitter


func _ready() -> void:
	add_to_group(GROUP)


## Reads the character's heat numbers and listens to `emitter` (the bridge, see the class doc).
func setup(character_id: String, emitter: PulseEmitter) -> void:
	var key: String = character_id + "."
	heat_max = Data.num(DATA_FILE, key + "heat_max")
	heat_per_pulse = Data.num(DATA_FILE, key + "heat_per_pulse")
	heat_per_focus_s = Data.num(DATA_FILE, key + "heat_per_focus_s")
	cool_per_s = Data.num(DATA_FILE, key + "heat_cool_per_s")
	cool_delay_s = Data.num(DATA_FILE, key + "heat_cool_delay_s")
	overheat_shutdown_s = Data.num(DATA_FILE, key + "overheat_shutdown_s")
	_emitter = emitter
	if _emitter != null:
		_emitter.pulse_started.connect(_on_emitter_pulse_started)
	_report()


# --- scanner_power interface (docs/contracts.md) ---

func uses_battery() -> bool:
	return false


func can_scan() -> bool:
	return shutdown_left <= 0.0


func on_pulse_fired() -> void:
	var frame: int = Engine.get_physics_frames()
	if frame == _last_pulse_frame:
		return
	_last_pulse_frame = frame
	if free_pulses > 0:
		free_pulses -= 1
		free_pulse_spent.emit(free_pulses)
		return
	if _emitter != null and _emitter.overcharged:
		return
	pulses_heated += 1
	add_heat(heat_per_pulse)


func on_focus_tick(delta: float) -> void:
	add_heat(heat_per_focus_s * delta)


# --- the rest ---

func is_overheated() -> bool:
	return shutdown_left > 0.0


## Heat as 0..1 of heat_max (what the HUD and Events.heat_changed carry).
func fraction() -> float:
	return clampf(heat / heat_max, 0.0, 1.0) if heat_max > 0.0 else 0.0


## Adds heat; reaching heat_max overheats. Does nothing while already overheated.
func add_heat(amount: float) -> void:
	if amount <= 0.0 or is_overheated():
		return
	heat = minf(heat + amount, heat_max)
	_cool_wait = cool_delay_s
	if heat >= heat_max:
		_overheat()
	_report()


## Takes away up to `amount` heat at once (a battery case on a heat scanner). Returns how much it
## took (0 if already cold). It does not end an overheat early: the shutdown always runs its time.
func vent(amount: float) -> float:
	if amount <= 0.0:
		return 0.0
	var before: float = heat
	heat = maxf(heat - amount, 0.0)
	_report()
	return before - heat


## Gives `count` pulses that cost no heat (Overclock). Replaces any left over.
func start_free_pulses(count: int) -> void:
	free_pulses = maxi(count, 0)


func end_free_pulses() -> void:
	free_pulses = 0


func _physics_process(delta: float) -> void:
	if shutdown_left > 0.0:
		shutdown_left = maxf(shutdown_left - delta, 0.0)
		# The heat bleeds away over the shutdown, so the scanner comes back cold.
		heat = heat_max * shutdown_left / overheat_shutdown_s if overheat_shutdown_s > 0.0 else 0.0
		if shutdown_left <= 0.0:
			heat = 0.0
			recovered.emit()
		_report()
		return
	if _cool_wait > 0.0:
		_cool_wait = maxf(_cool_wait - delta, 0.0)
		return
	if heat > 0.0:
		heat = maxf(heat - cool_per_s * delta, 0.0)
		_report()


func _overheat() -> void:
	heat = heat_max
	shutdown_left = overheat_shutdown_s
	free_pulses = 0
	overheats += 1
	overheated.emit()


func _on_emitter_pulse_started(_origin: Vector3) -> void:
	on_pulse_fired()


func _report() -> void:
	var value: float = fraction()
	if absf(value - _reported) < REPORT_EPSILON and not (value == 0.0 and _reported != 0.0):
		return
	_reported = value
	Events.heat_changed.emit(value)
