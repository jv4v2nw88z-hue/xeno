class_name ActClearedScreen
extends CanvasLayer
## The act-cleared screen between acts (docs/02-core-loop.md: winning the boss clears the act).
## Two parts, both PLACEHOLDER text and timings (data/levels.json act_screen):
## - A banner across the top when a Boss dies (Events.enemy_killed): "ACT N CLEARED", "<BOSS> IS
##   DOWN" and "THE WAY DOWN IS OPEN" (on the run's last floor, the last-act line instead). It
##   stays banner_s, then fades over banner_fade_s.
## - A card over the screen while the player walks down into the next act
##   (Events.floor_transition_started between two acts): "ACT N CLEARED" and "NEXT: ACT N+1 <NAME>".
##   It holds card_hold_s after Events.floor_entered, then fades over card_fade_s.
## It hides while the game is paused (the upgrade pick, the pause menu) and when the run ends.
## RunScene adds one in _ready, so every run scene has it. Sound: sound_cue fires for the audio agent.

signal sound_cue(cue: StringName)

const DATA_FILE: String = "levels"
const KEY: String = "act_screen."
const ENEMIES_FILE: String = "enemies"
const TITLE_SIZE: int = 40
const LINE_SIZE: int = 24
const TITLE_COLOR: Color = Color(0.55, 1.0, 0.65, 1.0)
const LINE_COLOR: Color = Color(0.55, 1.0, 0.65, 0.85)
const BANNER_TOP_PX: float = 90.0
const CUE_BANNER: StringName = &"act_cleared"
const CUE_CARD: StringName = &"act_next"

## Seconds left on the banner / card (-1 = not counting down). The card waits (holding) until floor_entered.
var banner_left: float = -1.0
var card_left: float = -1.0
var card_waiting: bool = false

var _banner: VBoxContainer
var _banner_title: Label
var _banner_boss: Label
var _banner_line: Label
var _card: ColorRect
var _card_title: Label
var _card_next: Label
var _banner_fade_s: float = 0.0
var _card_fade_s: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = Data.integer(DATA_FILE, KEY + "canvas_layer")
	_banner_fade_s = Data.num(DATA_FILE, KEY + "banner_fade_s")
	_card_fade_s = Data.num(DATA_FILE, KEY + "card_fade_s")
	_build()
	Events.enemy_killed.connect(_on_enemy_killed)
	Events.floor_transition_started.connect(_on_floor_transition_started)
	Events.floor_entered.connect(_on_floor_entered)
	Events.run_ended.connect(func(_summary: Dictionary) -> void: _hide_all())


func _process(delta: float) -> void:
	var paused: bool = get_tree().paused
	visible = not paused
	if paused:
		return
	if banner_left >= 0.0:
		banner_left -= delta
		_banner.modulate.a = _fade(banner_left, _banner_fade_s)
		if banner_left <= 0.0:
			banner_left = -1.0
			_banner.visible = false
	if card_left >= 0.0 and not card_waiting:
		card_left -= delta
		_card.modulate.a = _fade(card_left, _card_fade_s)
		if card_left <= 0.0:
			card_left = -1.0
			_card.visible = false


func banner_showing() -> bool:
	return _banner.visible


func card_showing() -> bool:
	return _card.visible


## The banner's lines, joined by "\n" (for tests).
func banner_text() -> String:
	return "\n".join([_banner_title.text, _banner_boss.text, _banner_line.text])


## The card's lines, joined by "\n" (for tests).
func card_text() -> String:
	return "\n".join([_card_title.text, _card_next.text])


## Shows the banner for `boss` dying in `act`; `last` = the run's last floor.
func show_banner(act: int, boss_name: String, last: bool) -> void:
	_banner_title.text = _text("title") % act
	_banner_boss.text = _text("boss_down") % boss_name
	_banner_line.text = _text("last_act") if last else _text("way_down")
	_banner.visible = true
	_banner.modulate.a = 1.0
	banner_left = Data.num(DATA_FILE, KEY + "banner_s") + _banner_fade_s
	sound_cue.emit(CUE_BANNER)


## Shows the card going from act `from_act` into `to_act`; it waits until the next floor_entered.
func show_card(from_act: int, to_act: int) -> void:
	_card_title.text = _text("title") % from_act
	_card_next.text = _text("next") % [to_act, ActRules.display_name(to_act)]
	_card.visible = true
	_card.modulate.a = 1.0
	card_waiting = true
	card_left = Data.num(DATA_FILE, KEY + "card_hold_s") + _card_fade_s
	# The banner's job is done once the card is up.
	_banner.visible = false
	banner_left = -1.0
	sound_cue.emit(CUE_CARD)


func _on_enemy_killed(enemy: Node, _position: Vector3) -> void:
	if not enemy is Boss:
		return
	var boss := enemy as Boss
	var floor_id: String = _floor_of(boss)
	var act: int = ActRules.act_of(floor_id) if not floor_id.is_empty() else ActRules.current_act
	var last: bool = not floor_id.is_empty() and FloorLevel.next_floor_id(floor_id).is_empty()
	show_banner(act, boss.display_name, last)


func _on_floor_transition_started(from_id: String, to_id: String) -> void:
	var from_act: int = ActRules.act_of(from_id)
	var to_act: int = ActRules.act_of(to_id)
	if from_act != to_act:
		show_card(from_act, to_act)


func _on_floor_entered(_floor_id: String) -> void:
	card_waiting = false


func _hide_all() -> void:
	banner_left = -1.0
	card_left = -1.0
	card_waiting = false
	_banner.visible = false
	_card.visible = false


func _floor_of(node: Node) -> String:
	var at: Node = node.get_parent()
	while at != null:
		if at is FloorLevel:
			return (at as FloorLevel).floor_id
		at = at.get_parent()
	return ""


func _fade(left: float, fade_s: float) -> float:
	if fade_s <= 0.0:
		return 1.0
	return clampf(left / fade_s, 0.0, 1.0)


func _text(key: String) -> String:
	return Data.text(DATA_FILE, KEY + key)


func _build() -> void:
	_banner = VBoxContainer.new()
	_banner.name = "Banner"
	_banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_banner.offset_top = BANNER_TOP_PX
	_banner.alignment = BoxContainer.ALIGNMENT_BEGIN
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	add_child(_banner)
	_banner_title = _make_label(TITLE_SIZE, TITLE_COLOR)
	_banner.add_child(_banner_title)
	_banner_boss = _make_label(LINE_SIZE, LINE_COLOR)
	_banner.add_child(_banner_boss)
	_banner_line = _make_label(LINE_SIZE, LINE_COLOR)
	_banner.add_child(_banner_line)

	_card = ColorRect.new()
	_card.name = "Card"
	_card.color = Color(0.0, 0.0, 0.0, Data.num(DATA_FILE, KEY + "card_backdrop_alpha"))
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	add_child(_card)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(column)
	_card_title = _make_label(TITLE_SIZE, TITLE_COLOR)
	column.add_child(_card_title)
	_card_next = _make_label(LINE_SIZE, LINE_COLOR)
	column.add_child(_card_next)


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_font_size_override(&"font_size", font_size)
	return label
