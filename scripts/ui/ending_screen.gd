class_name EndingScreen
extends CanvasLayer
## The run's end (docs/07-story-world.md "Ending"): after the run's last floor (the Act 4 boss),
## RunScene opens this at "the core". The player picks an ending (up / down, E / Enter), reads its
## lines one screen at a time (E / Enter), and then the run ends as cleared with that ending
## (GameState.end_run(true, id)): RunSummary shows it, and R takes the player back to the hub with
## the run's data, the ending's data bonus and the win in the meta save.
## Endings (data/endings.json, ALL PLACEHOLDER): "seal" and "pulse" are always open; "third" opens
## once a run has been cleared with every character in data/characters.json (the current run's
## character counts), standing in for "all four characters' arcs are done".
## RunScene adds one of these to the run scene in code, so no run scene file needs it.
## Look (UiTheme, layout in data/screens.json ending): the dim backdrop and a bracketed panel with
## the title in display size. Choosing: the prompt, then one plate per ending (the selected one a
## BannerPanel with its name in amber, locked ones dimmed). Reading: the line, "n / total", the hint.

## The player picked ending `id` (before its lines).
signal ending_chosen(id: String)
## The last line was read; the run has ended with ending `id`.
signal finished(id: String)

enum Step { HIDDEN, CHOOSING, READING, DONE }

const DATA_FILE: String = "endings"
const CHARACTERS_FILE: String = "characters"
const UNLOCK_ALL_CHARACTERS: String = "all_characters_cleared"
const LAYER: int = 6
const SCREENS_KEY: String = "ending."
const PAGE_TEXT: String = "%d / %d"
const SELECTED_PREFIX: String = "> "
const UNSELECTED_PREFIX: String = "  "

var step: Step = Step.HIDDEN
## The ending ids offered, in data order (locked ones included, shown as locked).
var offered: PackedStringArray = PackedStringArray()
var selected: int = 0
var chosen: String = ""
var line_index: int = 0

var _panel: Control
var _title: Label
var _body: Label
var _hint: Label
var _page: Label
var _choices: VBoxContainer
## What body_text() returns: the choice list as text while choosing, the line while reading.
var _body_text: String = ""


func _ready() -> void:
	layer = LAYER
	UiTheme.ensure()
	_build()


## Shows the choice at the core.
func open() -> void:
	offered = Data.texts(DATA_FILE, "order")
	selected = maxi(offered.find(available()[0]) if not available().is_empty() else 0, 0)
	chosen = ""
	line_index = 0
	step = Step.CHOOSING
	_panel.visible = true
	EndScreenKit.fade_in(_panel)
	_refresh()


func is_open() -> bool:
	return step == Step.CHOOSING or step == Step.READING


## Whether ending `id` can be picked now.
static func is_unlocked(id: String) -> bool:
	var rule: String = Data.text(DATA_FILE, "endings.%s.unlock" % id)
	if rule.is_empty():
		return true
	if rule == UNLOCK_ALL_CHARACTERS:
		var cleared: Array = GameState.meta.get(GameState.META_CLEARED_WITH, [])
		for character: String in Data.entries(CHARACTERS_FILE):
			if character != GameState.selected_character and not cleared.has(character):
				return false
		return true
	push_error("EndingScreen: unknown unlock rule '%s' for ending %s" % [rule, id])
	return false


## The offered endings that can be picked now.
func available() -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in offered:
		if is_unlocked(id):
			out.append(id)
	return out


## Moves the selection by `by` among the open endings (locked ones are skipped).
func move_selection(by: int) -> void:
	if step != Step.CHOOSING or offered.is_empty():
		return
	for _i: int in offered.size():
		selected = posmod(selected + by, offered.size())
		if is_unlocked(offered[selected]):
			break
	_refresh()


## Picks ending `id` and shows its first line. Returns false if it isn't offered or is locked.
func choose(id: String) -> bool:
	if step != Step.CHOOSING or not offered.has(id) or not is_unlocked(id):
		return false
	chosen = id
	line_index = 0
	step = Step.READING
	ending_chosen.emit(id)
	_refresh()
	return true


## Next line of the chosen ending; after the last, finish().
func advance() -> void:
	if step != Step.READING:
		return
	line_index += 1
	if line_index >= _lines().size():
		finish()
	else:
		_refresh()


## Ends the run as cleared with the chosen ending.
func finish() -> void:
	if step != Step.READING:
		return
	step = Step.DONE
	_panel.visible = false
	GameState.end_run(true, chosen)
	finished.emit(chosen)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	if step == Step.CHOOSING:
		if event.is_action_pressed(&"move_up") or event.is_action_pressed(&"ui_up"):
			get_viewport().set_input_as_handled()
			move_selection(-1)
		elif event.is_action_pressed(&"move_down") or event.is_action_pressed(&"ui_down"):
			get_viewport().set_input_as_handled()
			move_selection(1)
		elif _is_confirm(event):
			get_viewport().set_input_as_handled()
			choose(offered[selected])
	elif _is_confirm(event):
		get_viewport().set_input_as_handled()
		advance()


func body_text() -> String:
	return _body_text


func _is_confirm(event: InputEvent) -> bool:
	return event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_accept")


func _lines() -> PackedStringArray:
	return Data.texts(DATA_FILE, "endings.%s.lines" % chosen)


func _refresh() -> void:
	if step == Step.CHOOSING:
		_title.text = Data.text(DATA_FILE, "title")
		var rows := PackedStringArray([Data.text(DATA_FILE, "prompt"), ""])
		for i: int in offered.size():
			var id: String = offered[i]
			var prefix: String = SELECTED_PREFIX if i == selected else UNSELECTED_PREFIX
			if is_unlocked(id):
				rows.append(prefix + Data.text(DATA_FILE, "endings.%s.display_name" % id))
				rows.append(UNSELECTED_PREFIX + Data.text(DATA_FILE, "endings.%s.choice" % id))
			else:
				rows.append(UNSELECTED_PREFIX + Data.text(DATA_FILE, "locked_text"))
			rows.append("")
		_body_text = "\n".join(rows)
		_body.text = Data.text(DATA_FILE, "prompt")
		_hint.text = Data.text(DATA_FILE, "choose_text")
		_page.visible = false
		_choices.visible = true
		_show_choices()
	elif step == Step.READING:
		_title.text = Data.text(DATA_FILE, "endings.%s.display_name" % chosen)
		_body_text = _lines()[line_index]
		_body.text = _body_text
		_hint.text = Data.text(DATA_FILE, "continue_text")
		_page.text = PAGE_TEXT % [line_index + 1, _lines().size()]
		_page.visible = true
		_choices.visible = false


## One plate per offered ending: the selected one a BannerPanel (amber bar) with its name in amber,
## the others soft plates; a locked one shows only the locked line, dimmed.
func _show_choices() -> void:
	for child: Node in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	for i: int in offered.size():
		var id: String = offered[i]
		var is_selected: bool = i == selected
		var plate: PanelContainer = UiTheme.panel(UiTheme.BANNER_PANEL if is_selected else UiTheme.HUD_PANEL, false)
		plate.name = "Choice%d" % (i + 1)
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_choices.add_child(plate)
		var rows := EndScreenKit.column_box(EndScreenKit.integer(SCREENS_KEY + "choice_row_gap_px"))
		plate.add_child(rows)
		if not is_unlocked(id):
			var locked: Label = UiTheme.label(Data.text(DATA_FILE, "locked_text"), UiTheme.DIM_LABEL)
			locked.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rows.add_child(locked)
			continue
		var title: Label = UiTheme.label(Data.text(DATA_FILE, "endings.%s.display_name" % id),
			UiTheme.ACCENT_LABEL if is_selected else UiTheme.HEADER_LABEL)
		EndScreenKit.enlarge(title, "header", false)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rows.add_child(title)
		var line: Label = UiTheme.label(Data.text(DATA_FILE, "endings.%s.choice" % id),
			UiTheme.BODY_LABEL if is_selected else UiTheme.DIM_LABEL)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rows.add_child(line)


func _build() -> void:
	_panel = EndScreenKit.full_screen("Ending", &"", EndScreenKit.num(SCREENS_KEY + "panel_width_px"),
		EndScreenKit.integer(SCREENS_KEY + "row_gap_px"))
	_panel.visible = false
	add_child(_panel)
	var column: VBoxContainer = EndScreenKit.column_of(_panel)
	_title = EndScreenKit.text_label("", UiTheme.DISPLAY_LABEL)
	_title.name = "Title"
	column.add_child(_title)
	var rule := HSeparator.new()
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(rule)
	_body = EndScreenKit.text_label("", UiTheme.BODY_LABEL)
	_body.name = "Body"
	_body.add_theme_font_size_override(&"font_size", UiTheme.font_size("header"))
	column.add_child(_body)
	_choices = EndScreenKit.column_box(EndScreenKit.integer(SCREENS_KEY + "choice_gap_px"))
	_choices.name = "Choices"
	column.add_child(_choices)
	_page = EndScreenKit.text_label("", UiTheme.DIM_LABEL, false)
	_page.name = "Page"
	column.add_child(_page)
	_hint = EndScreenKit.text_label("", UiTheme.DIM_LABEL, false)
	_hint.name = "Hint"
	column.add_child(_hint)
