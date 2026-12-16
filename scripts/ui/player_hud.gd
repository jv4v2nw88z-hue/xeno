class_name PlayerHud
extends CanvasLayer
## The player's own HUD: small sensor plates (UiTheme HudPanel with corner brackets) over the black
## point-cloud view. Child of the Player scene; reads the player it belongs to and listens to
## Events.player_damaged / player_died.
##   Bottom left: the vitals plate. HULL with a segmented bar (red and pulsing when low), and under
##     it the scanner: HEAT for a heat scanner (WARDEN-7; "OVERHEAT n" while it is shut down) or
##     BATTERY for everyone else. The character's ability sits above the plate ("OVERCLOCK READY
##     [Q]", amber while ready).
##   Bottom right: the ammo plate. A big magazine count over the reserve, a thin magazine bar (the
##     reload progress while reloading), RELOADING / EMPTY, and carried decoys. LOW AMMO in red
##     with the counts, bar and brackets blinking red while Gun.is_low_on_ammo() (data/weapons.json
##     low_ammo).
##   Top centre: running power-ups in amber; one that just started shows bright for a moment. The
##     plate moves under a showing boss bar (BossHealthBar).
##   Top right: the minimap and the objective line above it (Minimap; data/hud.json minimap_enabled).
##   Full screen: an EMP flash, a red flash on every hit, a soft green flash on healing; red wedges
##     on a ring round the screen centre pointing where each hit came from (Events.player_damaged
##     source_position), fading over damage_indicator_s; and "SIGNAL LOST" large and centred on
##     death, over a dim backdrop, with the restart key outside a run.
## Look: the shared UI theme (UiTheme, data/ui.json; recolours with the sensor palette) and
## data/hud.json layout.* / look.*. Flashes and the damage wedges' size: data/view.json and
## data/feedback.json. Thresholds: view.json health_bar_low_fraction, feedback.json
## heat_bar_hot_fraction.

const VIEW_FILE: String = "view"
const FEEDBACK_FILE: String = "feedback"
const HUD_FILE: String = "hud"
const HULL_CAPTION: String = "HULL"
const HEAT_CAPTION: String = "HEAT"
const OVERHEAT_CAPTION: String = "OVERHEAT"
const BATTERY_CAPTION: String = "BATTERY"
const AMMO_CAPTION: String = "AMMO"
const RELOADING_TEXT: String = "RELOADING"
const EMPTY_TEXT: String = "EMPTY"
const LOW_AMMO_TEXT: String = "LOW AMMO"
const DECOY_TEXT: String = "DECOY x%d  [G]"
const FLARE_TEXT: String = "FLARE x%d  [F]"
const REGEN_TEXT: String = "+%d"
const PERCENT_TEXT: String = "%d%%"
const RESERVE_TEXT: String = "/ %d"
const DEATH_TITLE: String = "SIGNAL LOST"
const DEATH_HINT: String = "R / Back to restart"
## The whole death message outside a run (title and restart key).
const DEATH_TEXT: String = DEATH_TITLE + "\n\n" + DEATH_HINT
## In a run the summary (RunSummary) follows, so no restart hint.
const RUN_DEATH_TEXT: String = DEATH_TITLE
const PERCENT: float = 100.0

var flash_left: float = 0.0

var _player: Player
var _flash: ColorRect
var _emp_color: Color
var _emp_alpha: float
var _emp_s: float
var _hurt_color: Color
var _hurt_alpha: float
var _hurt_s: float
var _heal_color: Color
var _heal_alpha: float
var _heal_s: float
## The flash now showing: hurt or heal.
var _flash_color: Color
var _flash_alpha: float
var _flash_s: float = 1.0
var _bar_low_fraction: float
var _heat_hot_fraction: float
var _battery_low_fraction: float
var _blink_hz: float
var _blink_min_alpha: float
var _new_power_s: float
var _clock: float = 0.0
var _margin: float
var _boss_gap: float

# Vitals plate (bottom left).
var _vitals: VBoxContainer
var _ability: Label
var _vitals_plate: PanelContainer
var _vitals_brackets: UiBrackets
var _hull_caption: Label
var _label: Label
var _regen: Label
var _bar: UiBar
var _scanner_row: VBoxContainer
var _scanner_caption: Label
var _heat_label: Label
var _heat_bar: UiBar
# Ammo plate (bottom right).
var _ammo_plate: PanelContainer
var _decoys: Label
var _flares: Label
var _ammo_status: Label
var _ammo: Label
var _reserve: Label
var _mag_bar: UiBar
var _ammo_brackets: UiBrackets
# Power-ups (top centre).
var _power: Label
var _power_kinds: PackedStringArray = PackedStringArray()
var _power_new_left: float = 0.0
var _power_top: float = 0.0
# Death.
var _death_backdrop: ColorRect
var _death: Label
var _death_hint: Label

var _arrows: DamageArrows
var _minimap: Minimap

# Theme colours, read again when the palette changes.
var _c_text: Color
var _c_bright: Color
var _c_dim: Color
var _c_accent: Color
var _c_danger: Color
var _c_ok: Color
## Last colour put on each label by code, so the override is only set when it changes.
var _label_colors: Dictionary[Label, Color] = {}


func _ready() -> void:
	UiTheme.ensure()
	_player = get_parent() as Player
	_hurt_color = Data.color(VIEW_FILE, "hurt_flash_color")
	_hurt_alpha = Data.num(VIEW_FILE, "hurt_flash_alpha")
	_hurt_s = Data.num(VIEW_FILE, "hurt_flash_s")
	_heal_color = Data.color(VIEW_FILE, "heal_flash_color")
	_heal_alpha = Data.num(VIEW_FILE, "heal_flash_alpha")
	_heal_s = Data.num(VIEW_FILE, "heal_flash_s")
	_emp_color = Data.color(VIEW_FILE, "emp_flash_color")
	_emp_alpha = Data.num(VIEW_FILE, "emp_flash_alpha")
	_emp_s = Data.num(VIEW_FILE, "emp_flash_s")
	_flash_color = _hurt_color
	_bar_low_fraction = Data.num(VIEW_FILE, "health_bar_low_fraction")
	_heat_hot_fraction = Data.num(FEEDBACK_FILE, "heat_bar_hot_fraction")
	_battery_low_fraction = Data.num(HUD_FILE, "look.battery_low_fraction")
	_blink_hz = Data.num(HUD_FILE, "look.low_blink_hz")
	_blink_min_alpha = Data.num(HUD_FILE, "look.low_blink_min_alpha")
	_new_power_s = Data.num(HUD_FILE, "look.new_power_up_s")
	_margin = Data.num(HUD_FILE, "layout.margin_px")
	_boss_gap = Data.num(HUD_FILE, "layout.boss_gap_px")
	_read_colors()
	_build()
	Events.player_damaged.connect(_on_player_damaged)
	Events.player_healed.connect(_on_player_healed)
	Events.player_regen_started.connect(_on_player_regen_started)
	Events.player_died.connect(_on_player_died)
	Events.emp_fired.connect(_on_emp_fired)
	Events.palette_changed.connect(_on_palette_changed)


func _process(delta: float) -> void:
	_clock += delta
	flash_left = maxf(flash_left - delta, 0.0)
	_flash.color = Color(_flash_color, _flash_alpha * flash_left / _flash_s if _flash_s > 0.0 else 0.0)
	if _player == null:
		return
	_update_hull()
	_update_scanner()
	_update_ammo()
	_update_power(delta)
	_update_ability()


func health_text() -> String:
	var text: String = "%s %s" % [HULL_CAPTION, _hull_value_text()]
	var regen: String = _regen_text()
	if not regen.is_empty():
		text += "  " + regen
	return text


## "HEAT 45%", or "OVERHEAT 4" (seconds left) while the scanner is shut down; "" with no heat.
func heat_text() -> String:
	var heat: ScannerHeat = _player.heat
	if heat == null:
		return ""
	if heat.is_overheated():
		return "%s %d" % [OVERHEAT_CAPTION, ceili(heat.shutdown_left)]
	return "%s %s" % [HEAT_CAPTION, PERCENT_TEXT % roundi(heat.fraction() * PERCENT)]


## "BATTERY 80%" for a battery character; "" with a heat scanner (or no emitter).
func battery_text() -> String:
	if _player.heat != null or _player.emitter == null:
		return ""
	return "%s %s" % [BATTERY_CAPTION, PERCENT_TEXT % roundi(_battery_fraction() * PERCENT)]


## The minimap (null when data/hud.json minimap_enabled is off).
func minimap() -> Minimap:
	return _minimap


func is_death_shown() -> bool:
	return _death.visible


func _on_player_damaged(_amount: float, _health: float, source: Vector3) -> void:
	_start_flash(_hurt_color, _hurt_alpha, _hurt_s)
	if _player != null:
		_arrows.add(_player.global_position, source)


## Directions (screen space, unit) of the damage indicators now showing, newest last (tests).
func damage_directions() -> Array[Vector2]:
	return _arrows.directions()


func _on_player_healed(_amount: float, _health: float) -> void:
	_start_flash(_heal_color, _heal_alpha, _heal_s)


func _on_player_regen_started(_total: float, _rate: float) -> void:
	_start_flash(_heal_color, _heal_alpha, _heal_s)


## Which flash is showing (for tests): "hurt", "heal" or "" when none.
func flash_kind() -> String:
	if flash_left <= 0.0:
		return ""
	return "heal" if _flash_color == _heal_color else "hurt"


## "30 / 60" (magazine / reserve), "RELOADING" while reloading, "EMPTY" with nothing left.
func ammo_text() -> String:
	var gun: Gun = _player.gun
	var decoys: String = ""
	if _player.power_ups.decoys > 0:
		decoys = (DECOY_TEXT % _player.power_ups.decoys) + "\n"
	return decoys + _gun_text(gun)


## "FLARE x2  [F]" while hand flares are carried, else "".
func flare_text() -> String:
	if _player.hand_flares == null or _player.hand_flares.carried <= 0:
		return ""
	return FLARE_TEXT % _player.hand_flares.carried


## Running power-ups with whole seconds left, e.g. "OVERCHARGE 7   FLOODLIGHT 3".
func power_text() -> String:
	var parts: PackedStringArray = []
	for kind: String in _player.power_ups.timers.keys():
		parts.append("%s %d" % [kind.to_upper(), ceili(_player.power_ups.time_left(kind))])
	if _player.tracker != null:
		parts.append(_player.tracker.status_text())
	return "   ".join(parts)


func _on_emp_fired(_origin: Vector3, _radius: float, _killed: int) -> void:
	_start_flash(_emp_color, _emp_alpha, _emp_s)


func _gun_text(gun: Gun) -> String:
	if gun.is_reloading():
		return "%s\n%d / %d" % [RELOADING_TEXT, gun.magazine, gun.reserve]
	if gun.magazine == 0 and gun.reserve == 0:
		return "%s\n0 / 0" % EMPTY_TEXT
	if gun.is_low_on_ammo():
		return "%s\n%d / %d" % [LOW_AMMO_TEXT, gun.magazine, gun.reserve]
	return "%d / %d" % [gun.magazine, gun.reserve]


func _hull_value_text() -> String:
	return "%d / %d" % [floori(_player.health), roundi(_player.max_health)]


func _regen_text() -> String:
	if _player.regen_pending <= 0.0:
		return ""
	return REGEN_TEXT % ceili(minf(_player.regen_pending, _player.max_health - _player.health))


func _battery_fraction() -> float:
	var emitter: PulseEmitter = _player.emitter
	return clampf(emitter.battery_pct / emitter.battery_max, 0.0, 1.0) if emitter.battery_max > 0.0 else 0.0


func _start_flash(color: Color, alpha: float, seconds: float) -> void:
	_flash_color = color
	_flash_alpha = alpha
	_flash_s = seconds
	flash_left = seconds


func _on_player_died(_position: Vector3) -> void:
	var in_run: bool = GameState.is_in_run()
	_death.text = RUN_DEATH_TEXT if in_run else DEATH_TITLE
	_death_hint.visible = not in_run
	_death.visible = true
	# The dim waits for the slow-motion death camera, so you see what got you.
	_show_death_backdrop.call_deferred()


## Dims the screen behind SIGNAL LOST, once a running death camera (DeathCam) has finished.
func _show_death_backdrop() -> void:
	for node: Node in get_tree().get_nodes_in_group(DeathCam.GROUP):
		var cam := node as DeathCam
		if cam != null and cam.running:
			if not Events.death_cam_ended.is_connected(_on_death_cam_ended):
				Events.death_cam_ended.connect(_on_death_cam_ended, CONNECT_ONE_SHOT)
			return
	_death_backdrop.visible = true


func _on_death_cam_ended() -> void:
	if _death.visible:
		_death_backdrop.visible = true


func _on_palette_changed(_palette: String) -> void:
	_read_colors()
	_label_colors.clear()
	_restyle()
	_arrows.read_color()


## The colours set by code that don't change while playing (the rest are set every frame by _tint).
func _restyle() -> void:
	_power.add_theme_stylebox_override(&"normal", ThemeDB.get_project_theme().get_stylebox(&"panel", UiTheme.HUD_PANEL))
	_death.add_theme_color_override(&"font_color", _c_danger)
	_regen.add_theme_color_override(&"font_color", _c_ok)
	_decoys.add_theme_color_override(&"font_color", _c_accent)
	_flares.add_theme_color_override(&"font_color", _c_accent)


func _read_colors() -> void:
	_c_text = UiTheme.color("text")
	_c_bright = UiTheme.color("text_bright")
	_c_dim = UiTheme.color("text_dim")
	_c_accent = UiTheme.color("accent")
	_c_danger = UiTheme.color("danger")
	_c_ok = UiTheme.color("ok")


## Sets `label`'s font colour only when it changed (a theme override costs a theme update).
func _tint(label: Label, color: Color) -> void:
	if _label_colors.get(label, Color.TRANSPARENT) == color:
		return
	_label_colors[label] = color
	label.add_theme_color_override(&"font_color", color)


## 1 most of the time; between low_blink_min_alpha and 1 at low_blink_hz while `on`.
func _blink(on: bool) -> float:
	if not on:
		return 1.0
	var wave: float = 0.5 + 0.5 * cos(_clock * TAU * _blink_hz)
	return lerpf(_blink_min_alpha, 1.0, wave)


func _set_text(label: Label, text: String) -> bool:
	if label.text == text:
		return false
	label.text = text
	return true


func _update_hull() -> void:
	var fraction: float = _player.health_fraction()
	var low: bool = fraction <= _bar_low_fraction
	_bar.value = fraction
	_bar.fill_color = Color(_c_danger if low else _c_text, _blink(low))
	_set_text(_label, _hull_value_text())
	var regen: String = _regen_text()
	_regen.visible = not regen.is_empty()
	_set_text(_regen, regen)
	_tint(_label, _c_danger if low else _c_bright)
	_tint(_hull_caption, _c_danger if low else _c_dim)
	var key: String = "danger" if low else "border_bright"
	if _vitals_brackets.color_key != key:
		_vitals_brackets.color_key = key
		_vitals_brackets.queue_redraw()


func _update_scanner() -> void:
	var heat: ScannerHeat = _player.heat
	var battery: bool = heat == null and _player.emitter != null
	var shown: bool = heat != null or battery
	if _scanner_row.visible != shown:
		_scanner_row.visible = shown
		_vitals.reset_size()
	if not shown:
		return
	if heat != null:
		var fraction: float = heat.fraction()
		var over: bool = heat.is_overheated()
		var hot: bool = over or fraction >= _heat_hot_fraction
		_heat_bar.value = 1.0 if over else fraction
		_heat_bar.fill_color = Color(_c_danger if hot else _c_accent, _blink(hot))
		_set_text(_scanner_caption, OVERHEAT_CAPTION if over else HEAT_CAPTION)
		_set_text(_heat_label, ("%d s" % ceili(heat.shutdown_left)) if over else PERCENT_TEXT % roundi(fraction * PERCENT))
		_tint(_scanner_caption, _c_danger if over else _c_dim)
		_tint(_heat_label, _c_danger if hot else _c_bright)
		return
	var charge: float = _battery_fraction()
	var low: bool = charge <= _battery_low_fraction
	_heat_bar.value = charge
	_heat_bar.fill_color = Color(_c_accent if low else _c_text, _blink(low and charge > 0.0))
	_set_text(_scanner_caption, BATTERY_CAPTION)
	_set_text(_heat_label, PERCENT_TEXT % roundi(charge * PERCENT))
	_tint(_scanner_caption, _c_dim)
	_tint(_heat_label, _c_accent if low else _c_bright)


func _update_ammo() -> void:
	var gun: Gun = _player.gun
	var changed: bool = false
	var decoys: int = _player.power_ups.decoys
	if _decoys.visible != (decoys > 0):
		_decoys.visible = decoys > 0
		changed = true
	changed = _set_text(_decoys, DECOY_TEXT % decoys) or changed
	var flares: String = flare_text()
	if _flares.visible == flares.is_empty():
		_flares.visible = not flares.is_empty()
		changed = true
	changed = _set_text(_flares, flares) or changed
	var reloading: bool = gun.is_reloading()
	var empty: bool = not reloading and gun.magazine == 0 and gun.reserve == 0
	var low: bool = gun.is_low_on_ammo()
	var status: String = RELOADING_TEXT if reloading else (EMPTY_TEXT if empty else (LOW_AMMO_TEXT if low else ""))
	changed = _set_text(_ammo_status, status) or changed
	if _ammo_status.visible == status.is_empty():
		_ammo_status.visible = not status.is_empty()
		changed = true
	_tint(_ammo_status, _c_danger if empty or (low and not reloading) else _c_accent)
	_ammo_status.modulate.a = _blink(low and not reloading)
	changed = _set_text(_ammo, str(gun.magazine)) or changed
	changed = _set_text(_reserve, RESERVE_TEXT % gun.reserve) or changed
	var dry: bool = gun.magazine == 0
	_tint(_ammo, _c_danger if (dry or low) and not reloading else _c_bright)
	_tint(_reserve, _c_danger if low or empty else _c_dim)
	if reloading:
		_mag_bar.value = 1.0 - gun.reload_left / gun.reload_time if gun.reload_time > 0.0 else 1.0
		_mag_bar.fill_color = _c_accent
	else:
		_mag_bar.value = float(gun.magazine) / float(gun.magazine_size) if gun.magazine_size > 0 else 0.0
		_mag_bar.fill_color = Color(_c_danger, _blink(low)) if dry or low else _c_text
	var key: String = "danger" if low or empty else "border_bright"
	if _ammo_brackets.color_key != key:
		_ammo_brackets.color_key = key
		_ammo_brackets.queue_redraw()
	if changed:
		_ammo_plate.reset_size()


func _update_power(delta: float) -> void:
	var kinds := PackedStringArray(_player.power_ups.timers.keys())
	for kind: String in kinds:
		if not _power_kinds.has(kind):
			_power_new_left = _new_power_s
	_power_kinds = kinds
	_power_new_left = maxf(_power_new_left - delta, 0.0)
	var text: String = power_text()
	var shown: bool = not text.is_empty()
	_power.visible = shown
	if _set_text(_power, text):
		_power.reset_size()
	if not shown:
		return
	var fresh: float = _power_new_left / _new_power_s if _new_power_s > 0.0 else 0.0
	_tint(_power, _c_accent.lerp(_c_bright, fresh))
	# Out of the boss bar's way.
	var top: float = _margin
	for node: Node in get_tree().get_nodes_in_group(BossHealthBar.GROUP):
		var bar := node as BossHealthBar
		if bar != null and bar.is_showing():
			top = maxf(top, bar.bottom_px() + _boss_gap)
	if not is_equal_approx(top, _power_top):
		_power_top = top
		_power.offset_top = top
		_power.offset_bottom = top
		_power.reset_size()


func _update_ability() -> void:
	var text: String = _player.abilities.status_text()
	_ability.visible = not text.is_empty()
	if _set_text(_ability, text):
		_vitals.reset_size()
	_tint(_ability, _c_accent if _player.abilities.is_ready() else _c_text)


func _build() -> void:
	var margin: float = _margin
	var row_gap: int = Data.integer(HUD_FILE, "layout.row_gap_px")
	_flash = ColorRect.new()
	_flash.name = "HurtFlash"
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(_flash_color, 0.0)
	add_child(_flash)

	_build_vitals(margin, row_gap)
	_build_ammo(margin, row_gap)

	# Power-ups: a small plate (the label drawn on the HudPanel box), top centre, sized to its text.
	_power = UiTheme.label("", UiTheme.HUD_LABEL)
	_power.name = "PowerUpLabel"
	_power.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_power.add_theme_color_override(&"font_color", _c_accent)
	_label_colors[_power] = _c_accent
	UiTheme.add_brackets(_power, "accent")
	add_child(_power)
	_power.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_power.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_power.offset_left = 0.0
	_power.offset_right = 0.0
	_power_top = margin
	_power.offset_top = margin
	_power.offset_bottom = margin
	_power.visible = false

	# Top right is the one corner nothing else uses (debug HUD top left, power-ups top centre).
	if Data.flag(HUD_FILE, "minimap_enabled"):
		_minimap = Minimap.new()
		_minimap.name = "Minimap"
		_minimap.follow = _player
		add_child(_minimap)

	_arrows = DamageArrows.new()
	_arrows.name = "DamageArrows"
	_arrows.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arrows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_arrows)

	_build_death()
	_restyle()


## Bottom left: the ability line over a plate holding the hull bar and the scanner bar.
func _build_vitals(margin: float, row_gap: int) -> void:
	_vitals = VBoxContainer.new()
	_vitals.name = "Vitals"
	_vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vitals.add_theme_constant_override(&"separation", Data.integer(HUD_FILE, "layout.plate_gap_px"))
	add_child(_vitals)
	_vitals.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_vitals.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_vitals.offset_left = margin
	_vitals.offset_bottom = -margin
	_vitals.offset_top = -margin
	_vitals.custom_minimum_size.x = Data.num(HUD_FILE, "layout.vitals_width_px")

	_ability = UiTheme.label("", UiTheme.HUD_LABEL)
	_ability.name = "AbilityLabel"
	_slot(_vitals, _ability)

	_vitals_plate = UiTheme.panel(UiTheme.HUD_PANEL, false)
	_vitals_plate.name = "HealthBack"
	_vitals_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vitals_brackets = UiTheme.add_brackets(_vitals_plate)
	# The plate moves its brackets inside its padding when it lays out; redraw them after that.
	_vitals_plate.sort_children.connect(_vitals_brackets.queue_redraw)
	_vitals.add_child(_vitals_plate)
	var rows := _rows(row_gap)
	_vitals_plate.add_child(rows)

	var hull := _caption_row(HULL_CAPTION)
	_hull_caption = hull.get_child(0) as Label
	_label = UiTheme.label("", UiTheme.HUD_LABEL)
	_label.name = "HealthLabel"
	_slot(hull, _label)
	_regen = UiTheme.label("", UiTheme.HUD_LABEL)
	_regen.name = "RegenLabel"
	_regen.visible = false
	hull.add_child(_regen)
	rows.add_child(hull)
	_bar = _make_bar("HealthFill", Data.num(HUD_FILE, "layout.hull_bar_px"))
	rows.add_child(_bar)

	_scanner_row = _rows(row_gap)
	_scanner_row.name = "HeatBack"
	var scanner := _caption_row(HEAT_CAPTION)
	_scanner_caption = scanner.get_child(0) as Label
	_scanner_caption.name = "HeatCaption"
	_heat_label = UiTheme.label("", UiTheme.HUD_LABEL)
	_heat_label.name = "HeatLabel"
	scanner.add_child(_heat_label)
	_scanner_row.add_child(scanner)
	_heat_bar = _make_bar("HeatFill", Data.num(HUD_FILE, "layout.scanner_bar_px"))
	_scanner_row.add_child(_heat_bar)
	rows.add_child(_scanner_row)


## Bottom right: decoys, AMMO and its status, the big magazine count over the reserve, the bar.
func _build_ammo(margin: float, row_gap: int) -> void:
	_ammo_plate = UiTheme.panel(UiTheme.HUD_PANEL, false)
	_ammo_plate.name = "AmmoBack"
	_ammo_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo_brackets = UiTheme.add_brackets(_ammo_plate)
	_ammo_plate.sort_children.connect(_ammo_brackets.queue_redraw)
	add_child(_ammo_plate)
	_ammo_plate.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_ammo_plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_ammo_plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_ammo_plate.offset_right = -margin
	_ammo_plate.offset_left = -margin
	_ammo_plate.offset_bottom = -margin
	_ammo_plate.offset_top = -margin
	_ammo_plate.custom_minimum_size.x = Data.num(HUD_FILE, "layout.ammo_width_px")
	var rows := _rows(row_gap)
	_ammo_plate.add_child(rows)

	_decoys = UiTheme.label("", UiTheme.HUD_SMALL)
	_decoys.name = "DecoyLabel"
	_decoys.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_decoys.visible = false
	rows.add_child(_decoys)
	_flares = UiTheme.label("", UiTheme.HUD_SMALL)
	_flares.name = "FlareLabel"
	_flares.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_flares.visible = false
	rows.add_child(_flares)
	_ammo_status = UiTheme.label("", UiTheme.HUD_LABEL)
	_ammo_status.name = "AmmoStatus"
	_ammo_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_status.visible = false
	rows.add_child(_ammo_status)
	var count := _caption_row(AMMO_CAPTION)
	count.name = "Count"
	(count.get_child(0) as Label).vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_ammo = UiTheme.label("", UiTheme.HUD_VALUE)
	_ammo.name = "AmmoLabel"
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_slot(count, _ammo)
	_reserve = UiTheme.label("", UiTheme.HUD_LABEL)
	_reserve.name = "ReserveLabel"
	_reserve.size_flags_vertical = Control.SIZE_SHRINK_END
	count.add_child(_reserve)
	rows.add_child(count)
	_mag_bar = _make_bar("MagazineFill", Data.num(HUD_FILE, "layout.magazine_bar_px"))
	rows.add_child(_mag_bar)


func _build_death() -> void:
	_death_backdrop = UiTheme.backdrop()
	_death_backdrop.name = "DeathBackdrop"
	_death_backdrop.visible = false
	add_child(_death_backdrop)
	var centre := CenterContainer.new()
	centre.name = "DeathScreen"
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	centre.add_child(lines)
	_death = UiTheme.label(DEATH_TITLE, UiTheme.DISPLAY_LABEL)
	_death.name = "DeathMessage"
	_death.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death.visible = false
	_slot(lines, _death)
	_death_hint = UiTheme.label(DEATH_HINT, UiTheme.HUD_LABEL)
	_death_hint.name = "DeathHint"
	_death_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_hint.visible = false
	lines.add_child(_death_hint)


## Puts `label` straight under the HUD (tests and other scripts find it by name there) and holds
## its place in `container` with a Slot that keeps it on that spot.
func _slot(container: Container, label: Label) -> void:
	add_child(label)
	container.add_child(Slot.new(label))


func _rows(gap: int) -> VBoxContainer:
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override(&"separation", gap)
	return rows


## A row with a small dim caption on the left; add the value labels after it (they sit right).
func _caption_row(caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", Data.integer(HUD_FILE, "layout.value_gap_px"))
	var label: Label = UiTheme.label(caption, UiTheme.HUD_SMALL)
	label.name = caption.capitalize() + "Caption"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	return row


func _make_bar(bar_name: String, height: float) -> UiBar:
	var bar := UiBar.new()
	bar.name = bar_name
	bar.custom_minimum_size.y = height
	bar.fill_color = _c_text
	return bar


## A stand-in inside a container for a Control that lives elsewhere (straight under the HUD): it
## takes the target's minimum size (none while the target is hidden), and keeps the target on its
## own screen rectangle as the containers move it.
class Slot:
	extends Control

	var target: Control

	func _init(owner_target: Control) -> void:
		target = owner_target
		name = String(owner_target.name) + "Slot"
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		set_notify_transform(true)
		target.minimum_size_changed.connect(update_minimum_size)
		target.visibility_changed.connect(update_minimum_size)
		_place()

	func _get_minimum_size() -> Vector2:
		return target.get_combined_minimum_size() if target.visible else Vector2.ZERO

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED or what == NOTIFICATION_RESIZED:
			_place()

	func _place() -> void:
		if target == null or not is_inside_tree():
			return
		target.global_position = global_position
		target.size = size


## Red wedges on a ring around the player, one per recent hit, pointing at its source.
## The camera looks down -Z with +X to the right (docs: screen up is world -Z), so a world
## direction (x, z) on the ground is the screen direction (x, y). The ring sits on the player's
## spot on screen, not the screen centre: the adaptive camera leans away from the player.
## Colour: the theme's danger colour (so it follows the palette) with a dark edge to read over
## bright points.
class DamageArrows:
	extends Control

	const FEEDBACK_FILE: String = "feedback"
	const HUD_FILE: String = "hud"
	const PLAYER_GROUP: StringName = &"player"
	## A source closer than this to the player (on the ground) has no direction to show.
	const MIN_DISTANCE_M: float = 0.05

	var _lifetime: float
	var _radius: float
	var _length: float
	var _width: float
	var _alpha: float
	var _outline_px: float
	var _color: Color
	var _outline: Color
	## Each entry: [direction: Vector2, seconds_left: float].
	var _hits: Array[Array] = []

	func _ready() -> void:
		_lifetime = Data.num(FEEDBACK_FILE, "damage_indicator_s")
		_radius = Data.num(FEEDBACK_FILE, "damage_indicator_radius_px")
		_length = Data.num(FEEDBACK_FILE, "damage_indicator_length_px")
		_width = Data.num(FEEDBACK_FILE, "damage_indicator_width_px")
		_alpha = Data.num(FEEDBACK_FILE, "damage_indicator_alpha")
		_outline_px = Data.num(HUD_FILE, "look.damage_arrow_outline_px")
		read_color()

	func read_color() -> void:
		_color = Color(UiTheme.color("danger"), _alpha)
		_outline = UiTheme.color("outline")
		queue_redraw()

	func add(player_position: Vector3, source: Vector3) -> void:
		var flat := Vector2(source.x - player_position.x, source.z - player_position.z)
		if flat.length() < MIN_DISTANCE_M:
			return
		_hits.append([flat.normalized(), _lifetime])
		queue_redraw()

	func directions() -> Array[Vector2]:
		var out: Array[Vector2] = []
		for hit: Array in _hits:
			out.append(hit[0])
		return out

	func _process(delta: float) -> void:
		if _hits.is_empty():
			return
		for hit: Array in _hits:
			hit[1] = float(hit[1]) - delta
		_hits = _hits.filter(func(hit: Array) -> bool: return float(hit[1]) > 0.0)
		queue_redraw()

	## Where the ring is drawn: the player's spot on screen, or the middle when there is none.
	func centre() -> Vector2:
		var camera: Camera3D = get_viewport().get_camera_3d()
		var player := get_tree().get_first_node_in_group(PLAYER_GROUP) as Node3D
		if camera == null or player == null or camera.is_position_behind(player.global_position):
			return size * 0.5
		return camera.unproject_position(player.global_position) - get_global_rect().position

	func _draw() -> void:
		var mid: Vector2 = centre()
		for hit: Array in _hits:
			var dir: Vector2 = hit[0]
			var side := Vector2(-dir.y, dir.x) * _width * 0.5
			var base: Vector2 = mid + dir * _radius
			var tip: Vector2 = mid + dir * (_radius + _length)
			var alpha: float = clampf(float(hit[1]) / _lifetime, 0.0, 1.0) if _lifetime > 0.0 else 0.0
			var wedge := PackedVector2Array([base - side, tip, base + side])
			draw_colored_polygon(wedge, Color(_color, _color.a * alpha))
			var edge := PackedVector2Array([base - side, tip, base + side, base - side])
			draw_polyline(edge, Color(_outline, _outline.a * alpha), _outline_px, true)
