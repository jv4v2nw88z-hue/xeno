class_name BossHealthBar
extends CanvasLayer
## The act boss's health bar: a wide segmented bar across the top of the screen, on a HUD plate with
## red corner brackets, the boss's name above it in the header font. Shown from the moment it wakes
## until it dies. The fill is the theme's danger red, and turns gold while the boss is exposed (a
## pulse or the focus beam touched it, so hits do full damage); in phase 2 the name gains a suffix
## and the name turns red too.
## Exposure cue (data/hud.json boss_bar): the caption reads ARMOURED, or EXPOSED in gold while the
## boss is exposed; then the fill and caption pulse, a thin gold strip under the bar counts the
## exposure down, and a sound plays as it opens. Under the bar a hint says how to break the armour
## (the boss's exposed_by, the player's scanner) until the player has exposed it a few times.
## A child of the boss scene (scenes/enemies/boss_act1.tscn); it reads its parent Boss.
## Tuning (PLACEHOLDER): data/enemies.json <boss>.health_bar (layer, width, height, top margin,
## exposed colour, phase 2 suffix). Look: the shared UI theme (UiTheme, data/ui.json); colours follow
## the sensor palette.

const GROUP: StringName = &"boss_health_bar"
const DATA_FILE: String = "enemies"
const BAR_KEY: String = "%s.health_bar."
const HUD_FILE: String = "hud"
const AUDIO_FILE: String = "audio"
const CUE: String = "boss_bar."
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
const SFX_BUS: StringName = &"SFX"
const PLAYER_GROUP: StringName = &"player"
const PERCENT_TEXT: String = "%d%%"
const PERCENT: float = 100.0

var boss: Boss

var _root: PanelContainer
var _name_label: Label
var _percent: Label
var _caption: Label
var _fill: Fill
var _key: String
var _width: float
var _exposed_color: Color
var _phase2_suffix: String
var _danger: Color
var _bright: Color
var _timer: UiBar
var _hint: Label
var _audio: AudioStreamPlayer
var _caption_armoured: String
var _caption_exposed: String
var _pulse_hz: float
var _pulse_min: float
var _hint_until: int
var _clock: float = 0.0
var _was_exposed: bool = false
## Times the player opened its armour (tests; the hint hides after hint_until_exposes).
var exposes: int = 0


func _ready() -> void:
	add_to_group(GROUP)
	boss = get_parent() as Boss
	if boss == null:
		push_error("BossHealthBar: its parent is not a Boss")
		return
	UiTheme.ensure()
	_key = BAR_KEY % boss.enemy_type
	layer = Data.integer(DATA_FILE, _key + "canvas_layer")
	_width = Data.num(DATA_FILE, _key + "width_px")
	_exposed_color = Data.color(DATA_FILE, _key + "exposed_fill_color")
	_phase2_suffix = Data.text(DATA_FILE, _key + "phase2_suffix")
	_caption_armoured = Data.text(HUD_FILE, CUE + "caption_armoured")
	_caption_exposed = Data.text(HUD_FILE, CUE + "caption_exposed")
	_pulse_hz = Data.num(HUD_FILE, CUE + "exposed_pulse_hz")
	_pulse_min = Data.num(HUD_FILE, CUE + "exposed_pulse_min_alpha")
	_hint_until = Data.integer(HUD_FILE, CUE + "hint_until_exposes")
	_read_colors()
	_build()
	_audio = AudioStreamPlayer.new()
	_audio.name = "ExposedSound"
	_audio.stream = load(SOUND_PATH % Data.text(HUD_FILE, CUE + "exposed_sound")) as AudioStream
	_audio.volume_db = Data.num(AUDIO_FILE, "boss_exposed_volume_db")
	_audio.pitch_scale = Data.num(AUDIO_FILE, "boss_exposed_pitch_scale")
	_audio.bus = SFX_BUS
	add_child(_audio)
	Events.palette_changed.connect(_on_palette_changed)
	visible = false


func _process(delta: float) -> void:
	if boss == null:
		return
	visible = boss.awake and not boss.dead
	if not visible:
		return
	_clock += delta
	var fraction: float = boss.health_fraction()
	var exposed: bool = boss.is_exposed()
	if exposed and not _was_exposed:
		exposes += 1
		if _audio.stream != null:
			_audio.play()
	_was_exposed = exposed
	_fill.value = fraction
	_fill.color = _exposed_color if exposed else _danger
	var glow: float = _pulse(exposed)
	_fill.modulate.a = glow
	_caption.text = _caption_exposed if exposed else _caption_armoured
	_caption.add_theme_color_override(&"font_color", _exposed_color if exposed else _danger)
	_caption.modulate.a = glow
	_timer.value = boss.exposed_left / boss.exposed_s if exposed and boss.exposed_s > 0.0 else 0.0
	_timer.modulate.a = 1.0 if exposed else 0.0
	var hint: String = hint_text()
	# The hint keeps its row while the boss is exposed (faded out), so the plate doesn't jump.
	_hint.visible = not hint.is_empty()
	_hint.modulate.a = 0.0 if exposed else 1.0
	if _hint.text != hint:
		_hint.text = hint
	var phase_two: bool = boss.phase == Boss.PHASE_TWO
	var name_text: String = boss.display_name + (_phase2_suffix if phase_two else "")
	if _name_label.text != name_text:
		_name_label.text = name_text
		_name_label.add_theme_color_override(&"font_color", _danger if phase_two else _bright)
	var percent: String = PERCENT_TEXT % ceili(fraction * PERCENT)
	if _percent.text != percent:
		_percent.text = percent


## "ARMOURED" or "EXPOSED" (tests).
func caption_text() -> String:
	return _caption.text


## How to break this boss's armour with the player's scanner, or "" once the player has exposed it
## hint_until_exposes times.
func hint_text() -> String:
	if boss == null or exposes >= _hint_until:
		return ""
	var player := get_tree().get_first_node_in_group(PLAYER_GROUP) as Player
	if player != null and player.tracker != null:
		return Data.text(HUD_FILE, CUE + "hint_tracker") if boss.exposed_by_tracker else ""
	if boss.exposed_by_pulse and boss.exposed_by_focus:
		return Data.text(HUD_FILE, CUE + "hint_both")
	if boss.exposed_by_pulse:
		return Data.text(HUD_FILE, CUE + "hint_pulse")
	return Data.text(HUD_FILE, CUE + "hint_focus") if boss.exposed_by_focus else ""


## The exposure countdown strip, 1 just exposed to 0 (tests).
func timer_fraction() -> float:
	return _timer.value


## 1, or between exposed_pulse_min_alpha and 1 at exposed_pulse_hz while exposed.
func _pulse(on: bool) -> float:
	if not on:
		return 1.0
	return lerpf(_pulse_min, 1.0, 0.5 + 0.5 * cos(_clock * TAU * _pulse_hz))


## The bar's fill as a fraction of the full bar (tests).
func fill_fraction() -> float:
	return _fill.value


func name_text() -> String:
	return _name_label.text


func is_showing() -> bool:
	return visible


## The bottom edge of the plate in screen pixels (the player HUD keeps its power-ups under it).
func bottom_px() -> float:
	return _root.get_global_rect().end.y if _root != null else 0.0


func _read_colors() -> void:
	_danger = UiTheme.color("danger")
	_bright = UiTheme.color("text_bright")


func _on_palette_changed(_palette: String) -> void:
	_read_colors()
	var phase_two: bool = boss != null and boss.phase == Boss.PHASE_TWO
	_name_label.add_theme_color_override(&"font_color", _danger if phase_two else _bright)


func _build() -> void:
	var height: float = Data.num(DATA_FILE, _key + "height_px")
	var top: float = Data.num(DATA_FILE, _key + "top_margin_px")
	_root = UiTheme.panel(UiTheme.HUD_PANEL, false)
	_root.name = "BossBar"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The plate moves its brackets inside its padding when it lays out; redraw them after that.
	_root.sort_children.connect(UiTheme.add_brackets(_root, "danger").queue_redraw)
	add_child(_root)
	_root.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_root.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_root.offset_left = 0.0
	_root.offset_right = 0.0
	_root.offset_top = top
	_root.offset_bottom = top
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(rows)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(head)
	_caption = UiTheme.label(Data.text(HUD_FILE, CUE + "caption_armoured"), UiTheme.HUD_SMALL)
	_caption.name = "Caption"
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.add_theme_color_override(&"font_color", _danger)
	head.add_child(_caption)
	_name_label = UiTheme.label("", UiTheme.HEADER_LABEL)
	_name_label.name = "Name"
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.add_theme_color_override(&"font_color", _bright)
	head.add_child(_name_label)
	_percent = UiTheme.label("", UiTheme.HUD_SMALL)
	_percent.name = "Percent"
	_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_percent.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_percent)
	# The caption and the percentage take the same width, so the name stays centred over the bar.
	var side: float = maxf(_caption.get_minimum_size().x, _percent.get_theme_font("font").get_string_size(
		PERCENT_TEXT % roundi(PERCENT), HORIZONTAL_ALIGNMENT_LEFT, -1.0, _percent.get_theme_font_size(&"font_size")).x)
	_caption.custom_minimum_size.x = side
	_percent.custom_minimum_size.x = side
	_fill = Fill.new()
	_fill.name = "Fill"
	_fill.custom_minimum_size = Vector2(_width, height)
	_fill.color = _danger
	rows.add_child(_fill)
	_timer = UiBar.new()
	_timer.name = "ExposedTimer"
	_timer.custom_minimum_size = Vector2(_width, Data.num(HUD_FILE, CUE + "timer_px"))
	_timer.fill_color = _exposed_color
	_timer.value = 0.0
	_timer.modulate.a = 0.0
	rows.add_child(_timer)
	_hint = UiTheme.label("", UiTheme.HUD_SMALL)
	_hint.name = "Hint"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_color_override(&"font_color", _exposed_color)
	_hint.visible = false
	rows.add_child(_hint)


## The boss bar: a UiBar whose `color` is its fill colour (tests read bar._fill.color).
class Fill:
	extends UiBar

	var color: Color:
		get:
			return fill_color
		set(c):
			fill_color = c
