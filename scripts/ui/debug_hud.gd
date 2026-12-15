class_name DebugHud
extends CanvasLayer
## Prototype overlay: FPS, frame times, live points, pulse state, battery and pulse cost.
## Finds the point cloud and the pulse emitter by group, so it works in any test scene.
## Refresh rate: data/view.json hud_refresh_s. Look: the UI theme's outlined HUD text (UiTheme
## HudLabel), so it uses the game's font and follows the sensor palette; the scene's old colour,
## size and outline overrides are dropped here.
## Hidden at the start unless data/view.json debug_hud_visible; F3 (action debug_overlay) toggles it.

const MS_PER_S: float = 1000.0
const USEC_PER_MS: float = 1000.0
const TOGGLE_ACTION: StringName = &"debug_overlay"

var _refresh_s: float
var _timer: float = 0.0
var _viewport_rid: RID

@onready var _label: Label = $Label


func _ready() -> void:
	UiTheme.ensure()
	for color: StringName in [&"font_color", &"font_outline_color"]:
		_label.remove_theme_color_override(color)
	_label.remove_theme_constant_override(&"outline_size")
	_label.remove_theme_font_size_override(&"font_size")
	_label.theme_type_variation = UiTheme.HUD_LABEL
	_refresh_s = Data.num("view", "hud_refresh_s")
	_viewport_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_viewport_rid, true)
	visible = Data.flag("view", "debug_hud_visible")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(TOGGLE_ACTION):
		visible = not visible


func _process(delta: float) -> void:
	if not visible:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = _refresh_s
	_label.text = build_text()


func build_text() -> String:
	var lines := PackedStringArray()
	var fps: float = Engine.get_frames_per_second()
	var cpu_ms: float = RenderingServer.viewport_get_measured_render_time_cpu(_viewport_rid) + RenderingServer.get_frame_setup_time_cpu()
	var gpu_ms: float = RenderingServer.viewport_get_measured_render_time_gpu(_viewport_rid)
	lines.append("FPS %d   frame %.1f ms   render cpu %.1f ms   gpu %.1f ms" % [roundi(fps), MS_PER_S / maxf(fps, 1.0), cpu_ms, gpu_ms])
	var cloud := get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	if cloud != null:
		lines.append("POINTS %s live / %s   written %s" % [group_digits(cloud.live_count()), group_digits(cloud.capacity), group_digits(cloud.total_written)])
	var emitter := get_tree().get_first_node_in_group(PulseEmitter.GROUP) as PulseEmitter
	if emitter != null:
		var state: String = "READY"
		if emitter.active:
			state = "WAVE %.1f m" % emitter.front_m
		elif emitter.cooldown_left > 0.0:
			state = "COOLDOWN %.1f s" % emitter.cooldown_left
		lines.append("PULSE %s   BATTERY %d%%" % [state, roundi(emitter.battery_pct)])
		lines.append("RAYS %d / frame   pulse script %.2f ms" % [emitter.last_frame_rays, emitter.last_frame_usec / USEC_PER_MS])
	var sweep := get_tree().get_first_node_in_group(PassiveSweep.GROUP) as PassiveSweep
	if sweep != null:
		lines.append("SWEEP %s" % ("ON" if sweep.enabled else "OFF"))
	lines.append("SPACE pulse   LMB fire   TAB sweep on/off   WASD move   mouse aim   R reload (restart when dead)   G throw decoy   F1 show grey box")
	return "\n".join(lines)


## 200000 -> "200,000"
static func group_digits(value: int) -> String:
	var digits: String = str(absi(value))
	var out: String = ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if value < 0 else "") + digits + out
