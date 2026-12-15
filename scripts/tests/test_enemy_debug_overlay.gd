extends XenoTestScene
## Test: the F3 debug overlay. Off at the start; F3 (action debug_overlay) shows the director's
## threat meter, phase and next spawn, and over every enemy (a disguised Mimic too) its name, state,
## health and target; F3 again hides it. The debug HUD (FPS, points) follows the same key and is
## hidden at the start too (data/view.json debug_hud_visible).
## Play (F6): press F3. Pulse (Space): the Drifter in the corridor switches to INVESTIGATING with a
## line to where you pulsed, and the threat goes up. The Mimic in Room B shows as DISGUISED.

const SETTLE_FRAMES: int = 10
const INPUT_FRAMES: int = 3

@onready var _player: Player = $Player
@onready var _director: Director = $Director
@onready var _drifter: Drifter = $Drifter
@onready var _mimic: Mimic = $Mimic
@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _hud: DebugHud = $DebugHud


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var overlay: EnemyDebugOverlay = _director.overlay
	check(overlay != null and not overlay.shown and not overlay.visible, "the director's overlay starts hidden")
	check(_hud.visible == Data.flag("view", "debug_hud_visible"), "the debug HUD starts as data/view.json says (%s)" % _hud.visible)
	var hud_before: bool = _hud.visible

	await _press_f3()
	check(overlay.shown and overlay.visible, "F3 shows it")
	check(_hud.visible != hud_before, "F3 toggles the debug HUD too")
	var header: String = "\n".join(overlay.header_lines())
	check(header.contains("THREAT %.2f" % _director.threat) and header.contains(_director.phase_name()),
		"it shows the threat meter and the phase:\n%s" % header)
	check(header.contains("next stalker in"), "and the time to the next spawn")

	var listed: Array[Enemy] = overlay.enemies()
	check(listed.has(_drifter) and listed.has(_mimic), "it lists every enemy, the disguised Mimic too")
	check(overlay.enemy_line(_mimic).contains("MIMIC DISGUISED"), "the Mimic's line: %s" % overlay.enemy_line(_mimic))
	check(overlay.enemy_line(_drifter).contains("DRIFTER IDLE"), "the Drifter's line: %s" % overlay.enemy_line(_drifter))

	var before: float = _director.threat
	check(_player.emitter.try_pulse(), "the player pulses")
	await wait_physics_frames(2)
	var line: String = overlay.enemy_line(_drifter)
	var origin: Vector3 = _player.global_position
	check(line.contains("INVESTIGATING") and line.contains("(%.1f, %.1f)" % [origin.x, origin.z]),
		"the Drifter's line shows its new state and target: %s" % line)
	check(_director.threat > before and "\n".join(overlay.header_lines()).contains("THREAT %.2f" % _director.threat),
		"the meter follows the threat")

	await _press_f3()
	check(not overlay.shown and not overlay.visible, "F3 again hides it")
	check(_hud.visible == hud_before, "and puts the debug HUD back")


func _press_f3() -> void:
	var event := InputEventAction.new()
	event.action = EnemyDebugOverlay.ACTION
	event.pressed = true
	Input.parse_input_event(event)
	await wait_physics_frames(INPUT_FRAMES)
	var release := InputEventAction.new()
	release.action = EnemyDebugOverlay.ACTION
	release.pressed = false
	Input.parse_input_event(release)
	await wait_physics_frames(INPUT_FRAMES)
