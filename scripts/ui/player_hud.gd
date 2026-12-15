class_name PlayerHud
extends CanvasLayer
## The player's own HUD (prototype): a health bar bottom-left, ammo and carried decoys
## bottom-right, running power-ups top-centre, an EMP flash, a red flash on every hit, a soft
## green flash on healing, and a
## "signal lost" message on death with the restart key. Child of the Player scene; reads the
## player it belongs to and listens to Events.player_damaged / player_died.
## A heat scanner (WARDEN-7) adds a heat bar above the hull read-out, and "OVERHEAT n" while the
## scanner is shut down. The character's ability shows above that ("OVERCLOCK READY [Q]").
## Damage direction: each hit puts a red wedge on a ring around the screen centre, pointing where
## the blow came from (Events.player_damaged source_position), fading over damage_indicator_s.
## Look: data/view.json (hurt_flash_*, heal_flash_*, health_bar_*); new read-outs in
## data/feedback.json (heat_*, overheat_*).
## Top right: the minimap and the objective line above it (Minimap; data/hud.json minimap_enabled).

const VIEW_FILE: String = "view"
const FEEDBACK_FILE: String = "feedback"
const HUD_FILE: String = "hud"
const HEAT_BAR_HEIGHT_PX: float = 8.0
const BAR_SIZE: Vector2 = Vector2(260.0, 14.0)
const MARGIN: Vector2 = Vector2(24.0, 24.0)
const LABEL_GAP_PX: float = 6.0
const FONT_SIZE: int = 18
const DEATH_FONT_SIZE: int = 44
const BAR_BACK_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const TEXT_COLOR: Color = Color(0.55, 1.0, 0.65, 1.0)
const DEATH_TEXT: String = "SIGNAL LOST\n\nR / Back to restart"
## In a run the summary (RunSummary) follows, so no restart hint.
const RUN_DEATH_TEXT: String = "SIGNAL LOST"

var flash_left: float = 0.0

var _player: Player
var _flash: ColorRect
var _bar_fill: ColorRect
var _label: Label
var _ammo: Label
var _power: Label
var _emp_color: Color
var _emp_alpha: float
var _emp_s: float
var _death: Label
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
var _bar_color: Color
var _bar_low_color: Color
var _bar_low_fraction: float
var _heat_back: ColorRect
var _heat_fill: ColorRect
var _heat_label: Label
var _ability: Label
var _arrows: DamageArrows
var _heat_color: Color
var _heat_hot_color: Color
var _heat_hot_fraction: float
var _overheat_color: Color
var _minimap: Minimap


func _ready() -> void:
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
	_bar_color = Data.color(VIEW_FILE, "health_bar_color")
	_bar_low_color = Data.color(VIEW_FILE, "health_bar_low_color")
	_bar_low_fraction = Data.num(VIEW_FILE, "health_bar_low_fraction")
	_heat_color = Data.color(FEEDBACK_FILE, "heat_bar_color")
	_heat_hot_color = Data.color(FEEDBACK_FILE, "heat_bar_hot_color")
	_heat_hot_fraction = Data.num(FEEDBACK_FILE, "heat_bar_hot_fraction")
	_overheat_color = Data.color(FEEDBACK_FILE, "overheat_color")
	_build()
	Events.player_damaged.connect(_on_player_damaged)
	Events.player_healed.connect(_on_player_healed)
	Events.player_regen_started.connect(_on_player_regen_started)
	Events.player_died.connect(_on_player_died)
	Events.emp_fired.connect(_on_emp_fired)


func _process(delta: float) -> void:
	flash_left = maxf(flash_left - delta, 0.0)
	_flash.color = Color(_flash_color, _flash_alpha * flash_left / _flash_s if _flash_s > 0.0 else 0.0)
	if _player == null:
		return
	var fraction: float = _player.health_fraction()
	_bar_fill.size.x = BAR_SIZE.x * fraction
	_bar_fill.color = _bar_low_color if fraction <= _bar_low_fraction else _bar_color
	_label.text = health_text()
	_ammo.text = ammo_text()
	_power.text = power_text()
	_update_heat()
	_ability.text = _player.abilities.status_text()


func health_text() -> String:
	var text: String = "HULL %d / %d" % [floori(_player.health), roundi(_player.max_health)]
	if _player.regen_pending > 0.0:
		text += "  +%d" % ceili(minf(_player.regen_pending, _player.max_health - _player.health))
	return text


## "HEAT 45%", or "OVERHEAT 4" (seconds left) while the scanner is shut down; "" with no heat.
func heat_text() -> String:
	var heat: ScannerHeat = _player.heat
	if heat == null:
		return ""
	if heat.is_overheated():
		return "OVERHEAT %d" % ceili(heat.shutdown_left)
	return "HEAT %d%%" % roundi(heat.fraction() * 100.0)


func _update_heat() -> void:
	var heat: ScannerHeat = _player.heat
	_heat_back.visible = heat != null
	_heat_label.visible = heat != null
	if heat == null:
		return
	var fraction: float = heat.fraction()
	_heat_fill.size.x = BAR_SIZE.x * fraction
	var hot: bool = heat.is_overheated() or fraction >= _heat_hot_fraction
	_heat_fill.color = _overheat_color if heat.is_overheated() else (_heat_hot_color if hot else _heat_color)
	_heat_label.text = heat_text()
	_heat_label.add_theme_color_override(&"font_color", _overheat_color if heat.is_overheated() else TEXT_COLOR)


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
		decoys = "DECOY x%d  [G]\n" % _player.power_ups.decoys
	return decoys + _gun_text(gun)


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
		return "RELOADING\n%d / %d" % [gun.magazine, gun.reserve]
	if gun.magazine == 0 and gun.reserve == 0:
		return "EMPTY\n0 / 0"
	return "%d / %d" % [gun.magazine, gun.reserve]


func _start_flash(color: Color, alpha: float, seconds: float) -> void:
	_flash_color = color
	_flash_alpha = alpha
	_flash_s = seconds
	flash_left = seconds


func _on_player_died(_position: Vector3) -> void:
	_death.text = RUN_DEATH_TEXT if GameState.is_in_run() else DEATH_TEXT
	_death.visible = true


func _build() -> void:
	_flash = ColorRect.new()
	_flash.name = "HurtFlash"
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(_flash_color, 0.0)
	add_child(_flash)

	var back := ColorRect.new()
	back.name = "HealthBack"
	back.color = BAR_BACK_COLOR
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	# Anchored bottom-left, so the offsets are measured from that corner.
	back.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	back.offset_top = -MARGIN.y - BAR_SIZE.y
	back.offset_bottom = -MARGIN.y
	back.offset_left = MARGIN.x
	back.offset_right = MARGIN.x + BAR_SIZE.x

	_bar_fill = ColorRect.new()
	_bar_fill.name = "HealthFill"
	_bar_fill.size = BAR_SIZE
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(_bar_fill)

	_label = _make_label(FONT_SIZE)
	_label.name = "HealthLabel"
	_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_label.offset_left = MARGIN.x
	_label.offset_bottom = -MARGIN.y - BAR_SIZE.y - LABEL_GAP_PX
	_label.offset_top = _label.offset_bottom - FONT_SIZE * 2.0
	_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(_label)

	# Heat: a thin bar and its label above the hull read-out.
	var heat_bottom: float = _label.offset_top - LABEL_GAP_PX
	_heat_back = ColorRect.new()
	_heat_back.name = "HeatBack"
	_heat_back.color = BAR_BACK_COLOR
	_heat_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_heat_back)
	_heat_back.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_heat_back.offset_bottom = heat_bottom
	_heat_back.offset_top = heat_bottom - HEAT_BAR_HEIGHT_PX
	_heat_back.offset_left = MARGIN.x
	_heat_back.offset_right = MARGIN.x + BAR_SIZE.x
	_heat_fill = ColorRect.new()
	_heat_fill.name = "HeatFill"
	_heat_fill.size = Vector2(0.0, HEAT_BAR_HEIGHT_PX)
	_heat_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heat_back.add_child(_heat_fill)
	_heat_label = _make_label(FONT_SIZE)
	_heat_label.name = "HeatLabel"
	_heat_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_heat_label.offset_left = MARGIN.x
	_heat_label.offset_bottom = _heat_back.offset_top - LABEL_GAP_PX
	_heat_label.offset_top = _heat_label.offset_bottom - FONT_SIZE * 2.0
	_heat_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(_heat_label)
	_ability = _make_label(FONT_SIZE)
	_ability.name = "AbilityLabel"
	_ability.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_ability.offset_left = MARGIN.x
	_ability.offset_bottom = _heat_label.offset_top
	_ability.offset_top = _ability.offset_bottom - FONT_SIZE * 2.0
	_ability.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(_ability)

	_ammo = _make_label(FONT_SIZE)
	_ammo.name = "AmmoLabel"
	_ammo.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_ammo.offset_right = -MARGIN.x
	_ammo.offset_left = _ammo.offset_right - BAR_SIZE.x
	_ammo.offset_bottom = -MARGIN.y
	_ammo.offset_top = _ammo.offset_bottom - FONT_SIZE * 4.0
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(_ammo)

	_power = _make_label(FONT_SIZE)
	_power.name = "PowerUpLabel"
	_power.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_power.offset_left = -BAR_SIZE.x * 2.0
	_power.offset_right = BAR_SIZE.x * 2.0
	_power.offset_top = MARGIN.y
	_power.offset_bottom = MARGIN.y + FONT_SIZE * 2.0
	_power.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_power)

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

	_death = _make_label(DEATH_FONT_SIZE)
	_death.name = "DeathMessage"
	_death.text = DEATH_TEXT
	_death.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_death.add_theme_color_override(&"font_color", _bar_low_color)
	_death.visible = false
	add_child(_death)


func _make_label(font_size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override(&"font_color", TEXT_COLOR)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", 4)
	label.add_theme_font_size_override(&"font_size", font_size)
	return label


## Red wedges on a ring around the player, one per recent hit, pointing at its source.
## The camera looks down -Z with +X to the right (docs: screen up is world -Z), so a world
## direction (x, z) on the ground is the screen direction (x, y). The ring sits on the player's
## spot on screen, not the screen centre: the adaptive camera leans away from the player.
class DamageArrows:
	extends Control

	const FEEDBACK_FILE: String = "feedback"
	const PLAYER_GROUP: StringName = &"player"
	## A source closer than this to the player (on the ground) has no direction to show.
	const MIN_DISTANCE_M: float = 0.05

	var _lifetime: float
	var _radius: float
	var _length: float
	var _width: float
	var _color: Color
	## Each entry: [direction: Vector2, seconds_left: float].
	var _hits: Array[Array] = []

	func _ready() -> void:
		_lifetime = Data.num(FEEDBACK_FILE, "damage_indicator_s")
		_radius = Data.num(FEEDBACK_FILE, "damage_indicator_radius_px")
		_length = Data.num(FEEDBACK_FILE, "damage_indicator_length_px")
		_width = Data.num(FEEDBACK_FILE, "damage_indicator_width_px")
		_color = Color(Data.color(FEEDBACK_FILE, "damage_indicator_color"), Data.num(FEEDBACK_FILE, "damage_indicator_alpha"))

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
			draw_colored_polygon(PackedVector2Array([base - side, tip, base + side]), Color(_color, _color.a * alpha))
