class_name AdminMenu
extends CanvasLayer
## The admin menu panel (F8, docs/admin-menu.md): a dark glass panel on the right with seven tabs
## (PLAYER, ENEMIES, WORLD, LIGHT, CAMERA, DEBUG, DEFAULTS). Every switch and slider talks to the
## Admin autoload, which applies it to the game; this script only draws and animates.
##
## Everything animates and ignores the game's time scale (the menu still moves with time frozen):
## the panel slides and fades in, the active tab's highlight slides under it, a new page slides in
## with its rows fading in one after another, switches slide their knob, buttons swell on hover and
## dip when pressed, values flash when they change, and notices pop up as toasts at the bottom.
##
## While the menu is open the mouse is the menu's: the player can still walk (WASD) but doesn't aim,
## fire or pulse (blocks_actions). While the fly camera is on the player doesn't move at all
## (blocks_move). No control takes keyboard focus, because Space is the pulse key.

const DATA_FILE: String = "admin"
const FIRE_ACTION: StringName = &"fire"
const TABS: PackedStringArray = ["PLAYER", "ENEMIES", "WORLD", "LIGHT", "CAMERA", "DEBUG", "DEFAULTS"]
const RESET_GLYPH: String = "↺"
const CLOSE_GLYPH: String = "✕"
const NO_VALUE: String = "—"
const HALF: float = 0.5
const HOVER_SCALE: float = 1.03
const FLASH_LIGHTEN: float = 0.6
const SHADOW_OFFSET_PX: Vector2 = Vector2(0.0, 6.0)
const INDICATOR_HEIGHT_PX: float = 3.0
const ROW_SIDE_PAD_PX: int = 14
const TAB_PAD_PX: int = 10
const CHIP_PAD_PX: int = 14
const TOAST_BOTTOM_PX: float = 48.0
const SPACER_PX: float = 4.0
const USEC_PER_S: float = 1000000.0
const MS_PER_S: float = 1000.0
const BYTES_PER_MB: float = 1048576.0
const LOG_EPSILON: float = 0.0001
## Labels and one-line hints for each control id.
const LABELS: Dictionary = {
	"god": ["GOD MODE", "No damage from anything"],
	"infinite_ammo": ["INFINITE AMMO", "Magazine and reserve stay full"],
	"infinite_battery": ["INFINITE BATTERY", "Battery full, no scanner heat"],
	"no_pulse_cooldown": ["NO PULSE COOLDOWN", "Pulse as fast as you press"],
	"one_hit_kills": ["ONE-HIT KILLS", "Every shot kills (bosses too)"],
	"noclip": ["NOCLIP", "Walk through walls, no gravity"],
	"max_health": ["HEALTH", "Max and current health"],
	"magazine_size": ["MAGAZINE", "Rounds per magazine"],
	"reserve": ["RESERVE AMMO", "Rounds in reserve"],
	"battery_pct": ["BATTERY %", "Scanner battery"],
	"move_speed_mult": ["MOVE SPEED ×", "Times the character's speed"],
	"pulse_range_mult": ["PULSE RANGE ×", "Times the scan's reach"],
	"freeze_enemies": ["FREEZE ENEMIES", "Every enemy stops where it is"],
	"director_spawning": ["DIRECTOR SPAWNS", "The director keeps sending enemies"],
	"time_scale": ["TIME SCALE", "Game speed (1 = normal)"],
	"freeze_time": ["FREEZE TIME", "Stops everything; step one frame below"],
	"reveal_all": ["REVEAL ALL (F1)", "Show every hidden mesh"],
	"player_light": ["PLAYER LIGHT", "The warm light at your feet"],
	"player_light_energy": ["LIGHT ENERGY ×", "How bright that light is"],
	"glow_enabled": ["GLOW", "Bloom on bright points"],
	"glow_intensity": ["GLOW INTENSITY", ""],
	"glow_bloom": ["GLOW BLOOM", ""],
	"fog_enabled": ["FOG", "Depth fog"],
	"fog_density": ["FOG DENSITY", ""],
	"volumetric_fog_enabled": ["VOLUMETRIC FOG", "Fog that catches light"],
	"volumetric_fog_density": ["VOLUMETRIC DENSITY", ""],
	"vignette_strength": ["VIGNETTE", "Dark screen edges"],
	"grain_mult": ["FILM GRAIN ×", "Times the settings' grain"],
	"gamma": ["GAMMA", ""],
	"saturation": ["SATURATION", ""],
	"contrast": ["CONTRAST", ""],
	"cam_override": ["CAMERA OVERRIDE", "Use the three sliders below"],
	"cam_pitch_deg": ["PITCH °", "89 = straight down"],
	"cam_distance_mult": ["DISTANCE ×", "Times the camera's distance"],
	"cam_fov_deg": ["FIELD OF VIEW °", ""],
	"free_cam": ["FLY CAMERA", "Right mouse look · WASD · Q/E · Shift/Alt"],
	"free_cam_speed": ["FLY SPEED m/s", "Mouse wheel changes it too"],
	"free_cam_fov": ["FLY FOV °", ""],
	"stats": ["STATS OVERLAY", "FPS, frame times, draw calls, enemies"],
}

static var _open: bool = false
static var _flying: bool = false
static var _swallow_fire: bool = false

var tab: int = 0
var root: Control
var panel: PanelContainer
var backdrop: ColorRect
var stats_panel: PanelContainer
var stats_label: Label
var selected_type: String = ""
var spawn_count: int = 1
## While true the next left click on the floor spawns the selected enemy there.
var placing: bool = false

var _tab_buttons: Array[Button] = []
var _indicator: Panel
var _page_holder: MarginContainer
var _page: VBoxContainer
var _scroll: ScrollContainer
var _toasts: VBoxContainer
var _panel_tween: Tween
var _page_tween: Tween
var _indicator_tween: Tween
## id -> {toggle or slider, value label, reset button} for the rows on the current page.
var _rows: Dictionary = {}
var _stats_left: float = 0.0
var _last_usec: int = 0
var _place_button: Button
var _defaults_info: Label


## True while the menu is open.
static func is_open() -> bool:
	return _open


## True while the menu (or the fly camera) has the mouse: the player doesn't aim, fire or pulse.
static func blocks_actions() -> bool:
	return _open or _flying


## True while the fly camera has the move keys.
static func blocks_move() -> bool:
	return _flying


## True while fire belongs to the menu: open, flying, or the click that closed it is still held.
static func blocks_fire() -> bool:
	return _open or _flying or _swallow_fire


static func set_flying(on: bool) -> void:
	_flying = on


func _ready() -> void:
	layer = Data.integer(DATA_FILE, "canvas_layer")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_usec = Time.get_ticks_usec()
	_build()
	root.visible = false
	Admin.value_changed.connect(_on_value_changed)
	Admin.notice.connect(toast)


func _exit_tree() -> void:
	_open = false


# --- Open and close ---------------------------------------------------------------------------

func set_open(value: bool) -> void:
	if value == _open:
		return
	_open = value
	if _panel_tween != null:
		_panel_tween.kill()
	var open_x: float = _panel_open_x()
	var slide: float = Data.num(DATA_FILE, "anim.slide_px")
	_panel_tween = _tween().set_parallel(true)
	if value:
		root.visible = true
		panel.position.x = open_x + slide
		panel.modulate.a = 0.0
		backdrop.modulate.a = 0.0
		_panel_tween.tween_property(panel, "position:x", open_x, Data.num(DATA_FILE, "anim.open_s")) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_panel_tween.tween_property(panel, "modulate:a", 1.0, Data.num(DATA_FILE, "anim.open_s"))
		_panel_tween.tween_property(backdrop, "modulate:a", 1.0, Data.num(DATA_FILE, "anim.backdrop_s"))
		show_tab(tab, true)
	else:
		placing = false
		_swallow_fire = Input.is_action_pressed(FIRE_ACTION)
		var close_s: float = Data.num(DATA_FILE, "anim.close_s")
		_panel_tween.tween_property(panel, "position:x", open_x + slide, close_s) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_panel_tween.tween_property(panel, "modulate:a", 0.0, close_s)
		_panel_tween.tween_property(backdrop, "modulate:a", 0.0, close_s)
		_panel_tween.chain().tween_callback(func() -> void: root.visible = _open)


func _panel_open_x() -> float:
	var view: Vector2 = root.get_viewport_rect().size
	var width: float = maxf(Data.num(DATA_FILE, "panel.width_px"), panel.size.x if panel else 0.0)
	return view.x - width - Data.num(DATA_FILE, "panel.margin_px")


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var step: float = float(now - _last_usec) / USEC_PER_S
	_last_usec = now
	if _swallow_fire and not Input.is_action_pressed(FIRE_ACTION):
		_swallow_fire = false
	if stats_panel.visible:
		_stats_left -= step
		if _stats_left <= 0.0:
			_stats_left = Data.num(DATA_FILE, "stats_refresh_s")
			stats_label.text = stats_text()
	if root.visible:
		var margin: float = Data.num(DATA_FILE, "panel.margin_px")
		panel.size.y = root.get_viewport_rect().size.y - margin * 2.0
		panel.position.y = margin


func _unhandled_input(event: InputEvent) -> void:
	if not placing or selected_type.is_empty():
		return
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var point: Variant = floor_point(click.position)
	if point != null:
		for i: int in spawn_count:
			var spread: float = Data.num(DATA_FILE, "spawn.spread_m")
			Admin.spawn_at(selected_type, (point as Vector3) + Vector3.RIGHT * spread * float(i))
		toast("Placed %d %s" % [spawn_count, Admin.display_name(selected_type)])
		get_viewport().set_input_as_handled()


## Where a screen point meets the floor at the player's height (null without a camera).
func floor_point(screen: Vector2) -> Variant:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return null
	var p: Player = Admin.player()
	var height: float = p.global_position.y if p != null else 0.0
	return Plane(Vector3.UP, height).intersects_ray(cam.project_ray_origin(screen), cam.project_ray_normal(screen))


# --- Building -----------------------------------------------------------------------------------

func _build() -> void:
	root = Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	backdrop = ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = _color("backdrop")
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(backdrop)
	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override(&"panel", _glass())
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var width: float = Data.num(DATA_FILE, "panel.width_px")
	panel.custom_minimum_size = Vector2(width, 0.0)
	panel.size = Vector2(width, root.get_viewport_rect().size.y)
	root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", int(Data.num(DATA_FILE, "panel.row_gap_px")))
	panel.add_child(column)
	column.add_child(_header())
	column.add_child(_tab_bar())
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.focus_mode = Control.FOCUS_NONE
	column.add_child(_scroll)
	_page_holder = MarginContainer.new()
	_page_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_page_holder)
	var foot := _label("F8 close  ·  Settings save from DEFAULTS", "font_small_px", "text_dim")
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(foot)
	_build_stats()
	_toasts = VBoxContainer.new()
	_toasts.name = "Toasts"
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.alignment = BoxContainer.ALIGNMENT_END
	_toasts.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	var toast_w: float = Data.num(DATA_FILE, "panel.toast_width_px")
	_toasts.offset_left = -toast_w * HALF
	_toasts.offset_right = toast_w * HALF
	_toasts.offset_top = -TOAST_BOTTOM_PX
	_toasts.offset_bottom = -TOAST_BOTTOM_PX
	_toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_toasts)


func _header() -> Control:
	var row := HBoxContainer.new()
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override(&"separation", 0)
	var title := _label("ADMIN", "font_title_px", "text", true)
	titles.add_child(title)
	titles.add_child(_label("Developer and playtest tools", "font_small_px", "text_dim"))
	row.add_child(titles)
	var close := _button(CLOSE_GLYPH, func() -> void: set_open(false))
	close.custom_minimum_size = Vector2(Data.num(DATA_FILE, "panel.button_height_px"),
		Data.num(DATA_FILE, "panel.button_height_px"))
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(close)
	return row


func _tab_bar() -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0.0, Data.num(DATA_FILE, "panel.tab_height_px"))
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.add_theme_constant_override(&"separation", 2)
	_indicator = Panel.new()
	_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ind := StyleBoxFlat.new()
	ind.bg_color = _color("tab_active")
	ind.border_color = _color("accent")
	ind.border_width_bottom = int(INDICATOR_HEIGHT_PX)
	ind.set_corner_radius_all(int(Data.num(DATA_FILE, "panel.tab_corner_px")))
	_indicator.add_theme_stylebox_override(&"panel", ind)
	holder.add_child(_indicator)
	holder.add_child(bar)
	for i: int in TABS.size():
		var b := _flat_button(TABS[i], "font_tab_px")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		var pad := StyleBoxEmpty.new()
		pad.content_margin_left = Data.num(DATA_FILE, "panel.tab_padding_px")
		pad.content_margin_right = pad.content_margin_left
		for state: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"hover_pressed"]:
			b.add_theme_stylebox_override(state, pad)
		b.pressed.connect(show_tab.bind(i))
		bar.add_child(b)
		_tab_buttons.append(b)
	bar.resized.connect(func() -> void: _move_indicator(true))
	return holder


func _build_stats() -> void:
	stats_panel = PanelContainer.new()
	stats_panel.name = "Stats"
	stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_panel.add_theme_stylebox_override(&"panel", _glass())
	var margin: float = Data.num(DATA_FILE, "panel.margin_px")
	stats_panel.position = Vector2(margin, margin)
	stats_panel.custom_minimum_size = Vector2(Data.num(DATA_FILE, "panel.stats_width_px"), 0.0)
	stats_label = _label("", "font_small_px", "text")
	stats_panel.add_child(stats_label)
	stats_panel.visible = false
	add_child(stats_panel)


# --- Tabs ---------------------------------------------------------------------------------------

## Shows tab `index` with its slide and row fade-in.
func show_tab(index: int, from_open: bool = false) -> void:
	var changed: bool = index != tab or _page == null
	tab = clampi(index, 0, TABS.size() - 1)
	for i: int in _tab_buttons.size():
		_tab_buttons[i].add_theme_color_override(&"font_color", _color("text") if i == tab else _color("text_dim"))
	_move_indicator(false)
	if not changed and not from_open:
		return
	if _page != null:
		_page.queue_free()
	_rows.clear()
	_place_button = null
	_defaults_info = null
	_page = VBoxContainer.new()
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override(&"separation", int(Data.num(DATA_FILE, "panel.row_gap_px")))
	_page_holder.add_child(_page)
	match TABS[tab]:
		"PLAYER": _page_player()
		"ENEMIES": _page_enemies()
		"WORLD": _page_world()
		"LIGHT": _page_light()
		"CAMERA": _page_camera()
		"DEBUG": _page_debug()
		"DEFAULTS": _page_defaults()
	_scroll.scroll_vertical = 0
	_animate_page()


func _animate_page() -> void:
	if _page_tween != null:
		_page_tween.kill()
	var slide: float = Data.num(DATA_FILE, "anim.tab_slide_px")
	var fade_s: float = Data.num(DATA_FILE, "anim.tab_fade_s")
	_page_tween = _tween().set_parallel(true)
	_page_holder.modulate.a = 0.0
	_page_tween.tween_property(_page_holder, "modulate:a", 1.0, fade_s)
	_page_tween.tween_method(_set_page_margin, slide, 0.0, fade_s).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var stagger: float = Data.num(DATA_FILE, "anim.row_stagger_s")
	var row_s: float = Data.num(DATA_FILE, "anim.row_in_s")
	var i: int = 0
	for child: Node in _page.get_children():
		var item := child as CanvasItem
		item.modulate.a = 0.0
		_page_tween.tween_property(item, "modulate:a", 1.0, row_s).set_delay(stagger * float(i))
		i += 1


func _set_page_margin(px: float) -> void:
	_page_holder.add_theme_constant_override(&"margin_left", int(px))
	_page_holder.add_theme_constant_override(&"margin_right", int(-px))


func _move_indicator(instant: bool) -> void:
	if _tab_buttons.is_empty():
		return
	var b: Button = _tab_buttons[tab]
	var goal := Rect2(b.position, b.size)
	if _indicator_tween != null:
		_indicator_tween.kill()
	if instant or _indicator.size.x <= 0.0:
		_indicator.position = goal.position
		_indicator.size = goal.size
		return
	var s: float = Data.num(DATA_FILE, "anim.indicator_s")
	_indicator_tween = _tween().set_parallel(true).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_indicator_tween.tween_property(_indicator, "position", goal.position, s)
	_indicator_tween.tween_property(_indicator, "size", goal.size, s)


func _page_player() -> void:
	_section("CHEATS")
	for id: String in ["god", "infinite_ammo", "infinite_battery", "no_pulse_cooldown", "one_hit_kills", "noclip"]:
		_toggle_row(id)
	_section("STATS")
	for id: String in ["max_health", "magazine_size", "reserve", "battery_pct", "move_speed_mult", "pulse_range_mult"]:
		_slider_row(id)
	_section("GIVE")
	_chips([
		["HEAL", Admin.heal_full], ["REFILL", Admin.refill],
		["OVERCHARGE", Admin.give_power_up.bind(PowerUps.KIND_OVERCHARGE)],
		["FLOODLIGHT", Admin.give_power_up.bind(PowerUps.KIND_FLOODLIGHT)],
		["+ DECOYS", Admin.give_decoys], ["FIRE EMP", Admin.fire_emp],
	])


func _page_enemies() -> void:
	_section("SPAWN")
	var types: PackedStringArray = Data.texts(DATA_FILE, "spawn.types")
	if selected_type.is_empty() and not types.is_empty():
		selected_type = types[0]
	var group := ButtonGroup.new()
	_type_chips(types, group)
	_section("BOSSES")
	_type_chips(Data.texts(DATA_FILE, "spawn.bosses"), group)
	_count_row()
	_place_button = null
	_chips([["SPAWN", func() -> void: Admin.spawn(selected_type, spawn_count)],
		["PLACE WITH CLICK", _toggle_placing], ["KILL ALL", Admin.kill_all]])
	_place_button = _page.get_child(_page.get_child_count() - 1).get_child(1) as Button
	_refresh_place_button()
	_section("AI")
	_toggle_row("freeze_enemies")
	_toggle_row("director_spawning")


func _page_world() -> void:
	_section("TIME")
	_slider_row("time_scale")
	_toggle_row("freeze_time")
	_chips([["STEP 1 FRAME", Admin.step_frame], ["NORMAL SPEED", func() -> void:
		Admin.set_value("freeze_time", false)
		Admin.reset_value("time_scale")]])
	_section("MAP")
	_toggle_row("reveal_all")
	_chips([["NEXT FLOOR", Admin.next_floor], ["RESTART RUN", Admin.restart_run],
		["TO HUB", Admin.go_to_hub], ["+ DATA", Admin.give_data]])


func _page_light() -> void:
	_section("PLAYER LIGHT")
	_toggle_row("player_light")
	_slider_row("player_light_energy")
	_section("GLOW AND FOG")
	for id: String in ["glow_enabled", "glow_intensity", "glow_bloom", "fog_enabled", "fog_density",
			"volumetric_fog_enabled", "volumetric_fog_density"]:
		_row(id)
	_section("SCREEN")
	for id: String in ["vignette_strength", "grain_mult", "gamma", "saturation", "contrast"]:
		_slider_row(id)


func _page_camera() -> void:
	_section("GAME CAMERA")
	_toggle_row("cam_override")
	for id: String in ["cam_pitch_deg", "cam_distance_mult", "cam_fov_deg"]:
		_slider_row(id)
	_section("FLY CAMERA")
	_toggle_row("free_cam")
	_slider_row("free_cam_speed")
	_slider_row("free_cam_fov")


func _page_debug() -> void:
	_section("OVERLAYS")
	_toggle_row("stats")
	_chips([["DEBUG HUD (F3)", Admin.toggle_debug_overlay]])
	_section("BUILD")
	_page.add_child(_label("Godot %s  ·  %s" % [Engine.get_version_info().string,
		"debug" if OS.is_debug_build() else "release"], "font_small_px", "text_dim"))


func _page_defaults() -> void:
	_section("SAVED DEFAULTS")
	var info := _label("", "font_body_px", "text")
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_page.add_child(info)
	_defaults_info = info
	_refresh_defaults_info()
	_chips([["SAVE AS DEFAULT", func() -> void:
		Admin.save_defaults()
		_refresh_defaults_info()],
		["REVERT TO SAVED", func() -> void:
		Admin.load_saved()
		_refresh_defaults_info()],
		["RESET TO GAME", func() -> void:
		Admin.reset_defaults()
		_refresh_defaults_info()]])
	var path := _label(ProjectSettings.globalize_path(Admin.defaults_path), "font_small_px", "text_dim")
	path.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_page.add_child(path)


func _refresh_defaults_info() -> void:
	if _defaults_info == null:
		return
	var changed: Dictionary = AdminRules.changed(Admin.values, Admin.bases)
	var lines: PackedStringArray = []
	lines.append("SAVE AS DEFAULT keeps every value you've changed and puts it back on each new run.")
	lines.append("Changed now: %d  ·  In the saved file: %d" % [changed.size(), Admin.saved.size()])
	for id: String in changed:
		var label: String = (LABELS[id] as Array)[0] if LABELS.has(id) else id
		lines.append("  • %s = %s" % [label, _format(id, changed[id])])
	_defaults_info.text = "\n".join(lines)


# --- Rows ---------------------------------------------------------------------------------------

func _row(id: String) -> void:
	if AdminRules.is_toggle(id):
		_toggle_row(id)
	else:
		_slider_row(id)


func _section(text: String) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, Data.num(DATA_FILE, "panel.section_gap_px") - SPACER_PX)
	_page.add_child(spacer)
	_page.add_child(_label(text, "font_header_px", "accent", true))


func _toggle_row(id: String) -> void:
	var row: HBoxContainer = _row_box(id)
	var toggle := AdminToggle.new()
	row.add_child(toggle)
	toggle.set_on(Admin.is_on(id), true)
	toggle.toggled.connect(func(on: bool) -> void: Admin.set_value(id, on))
	_rows[id] = {"control": toggle, "reset": row.get_child(0)}
	_refresh_reset(id)


func _slider_row(id: String) -> void:
	var row: HBoxContainer = _row_box(id)
	var ends: PackedFloat32Array = AdminRules.range_of(id)
	var slider := HSlider.new()
	slider.min_value = ends[AdminRules.RANGE_MIN]
	slider.max_value = ends[AdminRules.RANGE_MAX]
	slider.step = ends[AdminRules.RANGE_STEP]
	slider.custom_minimum_size = Vector2(Data.num(DATA_FILE, "panel.slider_width_px"), 0.0)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_slider(slider)
	var v: float = float(Admin.get_value(id))
	slider.editable = not is_nan(v)
	slider.set_value_no_signal(v if not is_nan(v) else slider.min_value)
	slider.value_changed.connect(func(value: float) -> void: Admin.set_value(id, value))
	row.add_child(slider)
	var value_label := _label(_format(id, v), "font_body_px", "text")
	value_label.custom_minimum_size = Vector2(Data.num(DATA_FILE, "panel.value_width_px"), 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	_rows[id] = {"control": slider, "value": value_label, "reset": row.get_child(0)}
	_refresh_reset(id)


## A row: the reset button (hidden until the value differs), the label and hint, then the control.
func _row_box(id: String) -> HBoxContainer:
	var card := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = _color("row")
	box.set_corner_radius_all(int(Data.num(DATA_FILE, "panel.row_corner_px")))
	box.content_margin_left = ROW_SIDE_PAD_PX
	box.content_margin_right = ROW_SIDE_PAD_PX
	card.add_theme_stylebox_override(&"panel", box)
	card.custom_minimum_size = Vector2(0.0, Data.num(DATA_FILE, "panel.row_height_px"))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.mouse_entered.connect(func() -> void: _fade_color(box, _color("row_hover")))
	card.mouse_exited.connect(func() -> void: _fade_color(box, _color("row")))
	_page.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", TAB_PAD_PX)
	card.add_child(row)
	var reset := _flat_button(RESET_GLYPH, "font_body_px")
	reset.tooltip_text = "Back to the game default"
	reset.pressed.connect(func() -> void: Admin.reset_value(id))
	reset.add_theme_color_override(&"font_color", _color("accent_2"))
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override(&"separation", 0)
	var words: Array = LABELS.get(id, [id.to_upper(), ""])
	names.add_child(_fit(_label(words[0], "font_body_px", "text", true)))
	if not String(words[1]).is_empty():
		names.add_child(_fit(_label(words[1], "font_small_px", "text_dim")))
	row.add_child(reset)
	row.add_child(names)
	return row


func _count_row() -> void:
	var row: HBoxContainer = _row_box("count")
	(row.get_child(0) as Control).visible = false
	((row.get_child(1) as VBoxContainer).get_child(0) as Label).text = "COUNT"
	var ends := Vector2(1.0, Data.num(DATA_FILE, "spawn.count_max"))
	var slider := HSlider.new()
	slider.min_value = ends.x
	slider.max_value = ends.y
	slider.step = 1.0
	slider.value = spawn_count
	slider.focus_mode = Control.FOCUS_NONE
	slider.custom_minimum_size = Vector2(Data.num(DATA_FILE, "panel.slider_width_px"), 0.0)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_slider(slider)
	row.add_child(slider)
	var value_label := _label(str(spawn_count), "font_body_px", "text")
	value_label.custom_minimum_size = Vector2(Data.num(DATA_FILE, "panel.value_width_px"), 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	slider.value_changed.connect(func(value: float) -> void:
		spawn_count = int(value)
		value_label.text = str(spawn_count)
		_flash(value_label))


func _type_chips(types: PackedStringArray, group: ButtonGroup) -> void:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override(&"h_separation", int(Data.num(DATA_FILE, "panel.row_gap_px")))
	flow.add_theme_constant_override(&"v_separation", int(Data.num(DATA_FILE, "panel.row_gap_px")))
	_page.add_child(flow)
	for type: String in types:
		var chip := _button(Admin.display_name(type), func() -> void: selected_type = type)
		chip.toggle_mode = true
		chip.button_group = group
		chip.button_pressed = type == selected_type
		flow.add_child(chip)


## A row of buttons: each entry is [label, callable].
func _chips(entries: Array) -> void:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override(&"h_separation", int(Data.num(DATA_FILE, "panel.row_gap_px")))
	flow.add_theme_constant_override(&"v_separation", int(Data.num(DATA_FILE, "panel.row_gap_px")))
	_page.add_child(flow)
	for entry: Array in entries:
		var action: Callable = entry[1]
		flow.add_child(_button(entry[0], func() -> void: action.call()))


func _toggle_placing() -> void:
	placing = not placing
	_refresh_place_button()
	toast("Click the floor to place %s" % Admin.display_name(selected_type) if placing else "Placing off")


func _refresh_place_button() -> void:
	if _place_button != null:
		_place_button.add_theme_color_override(&"font_color", _color("ok") if placing else _color("text"))


func _on_value_changed(id: String, value: Variant) -> void:
	if id == "stats":
		stats_panel.visible = bool(value)
		_stats_left = 0.0
	if not _rows.has(id):
		_refresh_defaults_info()
		return
	var row: Dictionary = _rows[id]
	var control: Control = row["control"]
	if control is AdminToggle:
		(control as AdminToggle).set_on(bool(value))
	elif control is HSlider:
		var slider := control as HSlider
		var v: float = float(value)
		slider.editable = not is_nan(v)
		if not is_nan(v):
			slider.set_value_no_signal(v)
		var label := row["value"] as Label
		label.text = _format(id, v)
		_flash(label)
	_refresh_reset(id)
	_refresh_defaults_info()


func _refresh_reset(id: String) -> void:
	var reset := (_rows[id] as Dictionary)["reset"] as Control
	var base: Variant = Admin.get_base(id)
	var has_base: bool = not (base is float and is_nan(float(base)))
	reset.modulate.a = 1.0 if has_base and Admin.differs(id) else 0.0
	reset.mouse_filter = Control.MOUSE_FILTER_STOP if reset.modulate.a > 0.0 else Control.MOUSE_FILTER_IGNORE


func _format(id: String, value: Variant) -> String:
	if value is bool:
		return "ON" if value else "OFF"
	var v: float = float(value)
	if is_nan(v):
		return NO_VALUE
	var step: float = AdminRules.range_of(id)[AdminRules.RANGE_STEP] if AdminRules.is_slider(id) else 1.0
	if step >= 1.0:
		return str(int(roundf(v)))
	var digits: int = maxi(0, -floori(log(step) / log(10.0) + LOG_EPSILON))
	return String.num(v, digits)


# --- Stats --------------------------------------------------------------------------------------

## The stats overlay's text: frame rate and times, rendering, memory, enemies, player, time.
func stats_text() -> String:
	var lines: PackedStringArray = []
	lines.append("FPS  %d" % Engine.get_frames_per_second())
	lines.append("Frame  %.2f ms   Physics  %.2f ms" % [Performance.get_monitor(Performance.TIME_PROCESS) * MS_PER_S,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * MS_PER_S])
	lines.append("Draw calls  %d   Objects  %d" % [
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))])
	lines.append("Nodes  %d   Memory  %.0f MB" % [int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		Performance.get_monitor(Performance.MEMORY_STATIC) / BYTES_PER_MB])
	lines.append("Enemies alive  %d" % Admin.alive_enemies())
	var p: Player = Admin.player()
	if p != null:
		var at: Vector3 = p.global_position
		lines.append("Player  %.1f, %.1f, %.1f   HP %.0f/%.0f" % [at.x, at.y, at.z, p.health, p.max_health])
	lines.append("Time scale  %.2f%s" % [Engine.time_scale, "  (FROZEN)" if Admin.is_on("freeze_time") else ""])
	var run := get_tree().current_scene as RunScene
	if run != null:
		lines.append("Floor  %s" % run.current_floor_id())
	return "\n".join(lines)


# --- Toasts -------------------------------------------------------------------------------------

## A short notice at the bottom of the screen: slides up, waits, fades.
func toast(text: String) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(&"panel", _glass())
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := _label(text, "font_body_px", "text")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(label)
	_toasts.add_child(card)
	card.modulate.a = 0.0
	var t: Tween = _tween()
	t.tween_property(card, "modulate:a", 1.0, Data.num(DATA_FILE, "anim.toast_in_s"))
	t.tween_interval(Data.num(DATA_FILE, "anim.toast_hold_s"))
	t.tween_property(card, "modulate:a", 0.0, Data.num(DATA_FILE, "anim.toast_out_s"))
	t.tween_callback(card.queue_free)


# --- Widgets and styles -------------------------------------------------------------------------

func _tween() -> Tween:
	return create_tween().set_ignore_time_scale(true)


func _color(key: String) -> Color:
	return Data.color(DATA_FILE, "colors." + key)


func _label(text: String, size_key: String, color_key: String, bold: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override(&"font", UiTheme.clean_font(bold))
	label.add_theme_font_size_override(&"font_size", int(Data.num(DATA_FILE, "panel." + size_key)))
	label.add_theme_color_override(&"font_color", _color(color_key))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## A row label that never widens the panel: long text ends in "…".
func _fit(label: Label) -> Label:
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label


func _glass() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = _color("glass")
	box.border_color = _color("glass_edge")
	box.set_border_width_all(int(Data.num(DATA_FILE, "panel.border_px")))
	box.set_corner_radius_all(int(Data.num(DATA_FILE, "panel.corner_px")))
	box.shadow_color = _color("shadow")
	box.shadow_size = int(Data.num(DATA_FILE, "panel.shadow_px"))
	box.shadow_offset = SHADOW_OFFSET_PX
	box.set_content_margin_all(Data.num(DATA_FILE, "panel.padding_px"))
	return box


func _button_box(color_key: String) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = _color(color_key)
	box.set_corner_radius_all(int(Data.num(DATA_FILE, "panel.row_corner_px")))
	box.content_margin_left = CHIP_PAD_PX
	box.content_margin_right = CHIP_PAD_PX
	return box


## A filled, rounded button that swells on hover and dips when pressed.
func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(Data.num(DATA_FILE, "panel.chip_min_width_px"),
		Data.num(DATA_FILE, "panel.button_height_px"))
	b.add_theme_font_override(&"font", UiTheme.clean_font(true))
	b.add_theme_font_size_override(&"font_size", int(Data.num(DATA_FILE, "panel.font_small_px")))
	b.add_theme_color_override(&"font_color", _color("text"))
	b.add_theme_color_override(&"font_hover_color", _color("text"))
	b.add_theme_color_override(&"font_pressed_color", _color("accent"))
	b.add_theme_stylebox_override(&"normal", _button_box("button"))
	b.add_theme_stylebox_override(&"hover", _button_box("button_hover"))
	b.add_theme_stylebox_override(&"pressed", _button_box("button_pressed"))
	b.add_theme_stylebox_override(&"hover_pressed", _button_box("button_pressed"))
	b.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	b.pressed.connect(action)
	_animate_button(b)
	return b


## A button with no fill (tabs, reset): text only, the same hover and press motion.
func _flat_button(text: String, size_key: String) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override(&"font", UiTheme.clean_font(true))
	b.add_theme_font_size_override(&"font_size", int(Data.num(DATA_FILE, "panel." + size_key)))
	b.add_theme_color_override(&"font_color", _color("text_dim"))
	b.add_theme_color_override(&"font_hover_color", _color("text"))
	b.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	_animate_button(b)
	return b


func _animate_button(b: Button) -> void:
	b.resized.connect(func() -> void: b.pivot_offset = b.size * HALF)
	var hover_s: float = Data.num(DATA_FILE, "anim.hover_s")
	b.mouse_entered.connect(func() -> void: _tween().tween_property(b, "scale", Vector2.ONE * HOVER_SCALE, hover_s))
	b.mouse_exited.connect(func() -> void: _tween().tween_property(b, "scale", Vector2.ONE, hover_s))
	b.button_down.connect(func() -> void:
		_tween().tween_property(b, "scale", Vector2.ONE * Data.num(DATA_FILE, "anim.press_scale"),
			Data.num(DATA_FILE, "anim.press_s")))
	b.button_up.connect(func() -> void:
		_tween().tween_property(b, "scale", Vector2.ONE * HOVER_SCALE, hover_s).set_trans(Tween.TRANS_BACK))


func _style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = _color("track")
	track.set_corner_radius_all(int(Data.num(DATA_FILE, "panel.toggle_height_px")))
	track.content_margin_top = SPACER_PX * HALF
	track.content_margin_bottom = SPACER_PX * HALF
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = _color("accent")
	slider.add_theme_stylebox_override(&"slider", track)
	slider.add_theme_stylebox_override(&"grabber_area", fill)
	slider.add_theme_stylebox_override(&"grabber_area_highlight", fill)


func _fade_color(box: StyleBoxFlat, to: Color) -> void:
	_tween().tween_property(box, "bg_color", to, Data.num(DATA_FILE, "anim.hover_s"))


## A value label flashes bright and settles back.
func _flash(label: Label) -> void:
	var base: Color = _color("text")
	label.add_theme_color_override(&"font_color", _color("accent").lightened(FLASH_LIGHTEN))
	_tween().tween_method(func(c: Color) -> void: label.add_theme_color_override(&"font_color", c),
		_color("accent"), base, Data.num(DATA_FILE, "anim.value_flash_s"))
