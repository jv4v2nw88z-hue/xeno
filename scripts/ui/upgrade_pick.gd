class_name UpgradePickScreen
extends CanvasLayer
## The upgrade screens of a run (RunUpgrades drives them; rules in UpgradeRules, data/mods.json).
##   Pick: pauses the game and shows up to three cards, each a new upgrade or the next level of one
##     you hold, plus Skip (picks.allow_skip). Click a card, press 1 / 2 / 3, or move with the
##     arrows or the d-pad and press Enter / A. Shows how many picked upgrades you hold of max_held.
##   Story banner: a short notice at the top of the screen that the story gave you an upgrade. It
##     doesn't pause and fades by itself after story.banner_s.
## Runs while the tree is paused (PROCESS_MODE_ALWAYS). If the pause menu unpauses the game while a
## pick is open, the pick pauses it again.

## The player chose offer `index` (an index into the offers shown), or -1 to skip.
signal picked(index: int)

const SCREEN_LAYER: int = 40
const PANEL_SIZE: Vector2 = Vector2(860.0, 360.0)
const CARD_SIZE: Vector2 = Vector2(260.0, 200.0)
const CARD_GAP_PX: int = 16
const ROW_GAP_PX: int = 14
const FONT_SIZE: int = 18
const SMALL_FONT_SIZE: int = 15
const TITLE_FONT_SIZE: int = 30
const BANNER_TOP_PX: float = 70.0
const BANNER_SIZE: Vector2 = Vector2(640.0, 96.0)
const TEXT_COLOR: Color = Color(0.55, 1.0, 0.65, 1.0)
const NEW_COLOR: Color = Color(1.0, 0.75, 0.25, 1.0)
const DIM_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const BANNER_BG: Color = Color(0.0, 0.0, 0.0, 0.8)
const PICK_TITLE: String = "CHOOSE AN UPGRADE"
const SKIP_LABEL: String = "SKIP"
const NEW_TAG: String = "NEW"
const LEVEL_TAG: String = "LEVEL %d"
const HELD_LINE: String = "UPGRADES HELD %d / %d   (STORY UPGRADES DON'T COUNT)"
const CARD_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]
const DATA_FILE: String = "mods"

var offers: Array[Dictionary] = []
var card_buttons: Array[Button] = []
var skip_button: Button
var banner_label: Label

var _pick_root: Control
var _cards_row: HBoxContainer
var _held_label: Label
var _banner: PanelContainer
var _banner_left: float = 0.0


func _ready() -> void:
	layer = SCREEN_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_pick()
	_build_banner()


func is_picking() -> bool:
	return _pick_root.visible


## The "UPGRADES HELD n / max" line of the open (or last) pick.
func held_text() -> String:
	return _held_label.text


func is_banner_shown() -> bool:
	return _banner.visible


## Shows a pick and pauses. `held`/`max_held`: picked upgrades held now, and the cap.
func show_pick(new_offers: Array[Dictionary], held: int, max_held: int, allow_skip: bool) -> void:
	offers = new_offers
	for button: Button in card_buttons:
		button.queue_free()
	card_buttons.clear()
	for i: int in offers.size():
		var button := _make_card(i, offers[i])
		_cards_row.add_child(button)
		card_buttons.append(button)
	_held_label.text = HELD_LINE % [held, max_held]
	skip_button.visible = allow_skip
	_pick_root.visible = true
	get_tree().paused = true
	if not card_buttons.is_empty():
		card_buttons[0].grab_focus()


## Picks offer `index` (or -1 to skip) as if pressed. Closes and unpauses.
func choose(index: int) -> void:
	if not is_picking():
		return
	if index >= offers.size():
		return
	close_pick()
	picked.emit(index)


func close_pick() -> void:
	if not _pick_root.visible:
		return
	_pick_root.visible = false
	get_tree().paused = false


func show_banner(title: String, text: String) -> void:
	banner_label.text = "%s\n%s" % [title, text]
	_banner.visible = true
	_banner_left = Data.num(DATA_FILE, "story.banner_s")


func _process(delta: float) -> void:
	if is_picking() and not get_tree().paused and not _pause_menu_open():
		get_tree().paused = true
	if _banner.visible:
		_banner_left -= delta
		if _banner_left <= 0.0:
			_banner.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not is_picking() or not event is InputEventKey or not event.is_pressed() or event.is_echo():
		return
	var index: int = CARD_KEYS.find((event as InputEventKey).keycode)
	if index >= 0 and index < offers.size():
		get_viewport().set_input_as_handled()
		choose(index)


func _pause_menu_open() -> bool:
	for node: Node in get_tree().root.find_children("*", "PauseMenu", true, false):
		if (node as PauseMenu).is_open():
			return true
	return false


func _make_card(index: int, offer: Dictionary) -> Button:
	var id: String = offer[UpgradeRules.OFFER_ID]
	var level: int = offer[UpgradeRules.OFFER_LEVEL]
	var is_new: bool = offer[UpgradeRules.OFFER_NEW]
	var tag: String = NEW_TAG if is_new else LEVEL_TAG % level
	var button := Button.new()
	button.name = "Card%d" % (index + 1)
	button.custom_minimum_size = CARD_SIZE
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.text = "[%d]  %s\n%s\n\n%s\n\n%s" % [index + 1, UpgradeRules.display_name(id), tag,
		UpgradeRules.description(id), UpgradeRules.level_text(id, level)]
	button.add_theme_font_size_override(&"font_size", SMALL_FONT_SIZE)
	button.add_theme_color_override(&"font_color", NEW_COLOR if is_new else TEXT_COLOR)
	button.add_theme_color_override(&"font_focus_color", NEW_COLOR if is_new else TEXT_COLOR)
	button.pressed.connect(choose.bind(index))
	return button


func _build_pick() -> void:
	_pick_root = Control.new()
	_pick_root.name = "Pick"
	_pick_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_pick_root)
	var dim := ColorRect.new()
	dim.color = DIM_COLOR
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pick_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pick_root.add_child(center)
	var column := VBoxContainer.new()
	column.custom_minimum_size = PANEL_SIZE
	column.add_theme_constant_override(&"separation", ROW_GAP_PX)
	center.add_child(column)
	column.add_child(_label(PICK_TITLE, TITLE_FONT_SIZE))
	_cards_row = HBoxContainer.new()
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override(&"separation", CARD_GAP_PX)
	column.add_child(_cards_row)
	_held_label = _label("", SMALL_FONT_SIZE)
	column.add_child(_held_label)
	skip_button = Button.new()
	skip_button.name = "Skip"
	skip_button.text = SKIP_LABEL
	skip_button.add_theme_font_size_override(&"font_size", FONT_SIZE)
	skip_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skip_button.pressed.connect(choose.bind(-1))
	column.add_child(skip_button)
	_pick_root.visible = false


func _build_banner() -> void:
	_banner = PanelContainer.new()
	_banner.name = "StoryBanner"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.custom_minimum_size = BANNER_SIZE
	_banner.position = Vector2(-BANNER_SIZE.x * 0.5, BANNER_TOP_PX)
	var style := StyleBoxFlat.new()
	style.bg_color = BANNER_BG
	_banner.add_theme_stylebox_override(&"panel", style)
	banner_label = _label("", FONT_SIZE)
	banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner.add_child(banner_label)
	add_child(_banner)
	_banner.visible = false


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", TEXT_COLOR)
	return label
