class_name UpgradePickScreen
extends CanvasLayer
## The upgrade screens of a run (RunUpgrades drives them; rules in UpgradeRules, data/mods.json).
##   Pick: pauses the game and deals up to three cards (UpgradeCard), each a new upgrade or the next
##     level of one you hold, plus Skip (picks.allow_skip). The cards fly in face down from below,
##     flip face up one by one, lift and glow under the pointer or the focus, and rare ones shine.
##     Pick with a click, 1 / 2 / 3, or the arrows / d-pad and Enter / A; input waits until every
##     card is face up. The chosen card punches and flies to the HUD upgrade list while the others
##     fall away; the game resumes at once and the cards finish leaving over it. Shows how many
##     picked upgrades you hold of max_held.
##   Story banner: a short notice at the top of the screen that the story gave you an upgrade. It
##     doesn't pause and fades by itself after story.banner_s.
## Runs while the tree is paused (PROCESS_MODE_ALWAYS). If the pause menu unpauses the game while a
## pick is open, the pick pauses it again. Look and timing: data/mods.json cards (all placeholders).

## The player chose offer `index` (an index into the offers shown), or -1 to skip.
signal picked(index: int)
## Every card is face up and the pick takes input.
signal dealt()

const SCREEN_LAYER: int = 40
const DATA_FILE: String = "mods"
const CARDS: String = "cards."
const COLORS: String = "cards.colors."
const SOUNDS: String = "cards.sounds."
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
const SFX_BUS: StringName = &"SFX"
const NO_CHOICE: int = -1
const FONT_SIZE: int = 18
const SMALL_FONT_SIZE: int = 15
const BANNER_TOP_PX: float = 70.0
const BANNER_SIZE: Vector2 = Vector2(640.0, 96.0)
const TEXT_COLOR: Color = Color(0.55, 1.0, 0.65, 1.0)
const BANNER_BG: Color = Color(0.0, 0.0, 0.0, 0.8)
## Where the title, the held line, the hint and Skip sit, as fractions of the screen height.
const TITLE_Y: float = 0.12
const HELD_Y: float = 0.82
const HINT_Y: float = 0.86
const SKIP_Y: float = 0.9
const CARDS_CENTER_Y: float = 0.5
## The HUD upgrade list the chosen card flies to is about this wide (UpgradeListHud's label).
const HUD_LIST_HALF_WIDTH_PX: float = 130.0
const SKIP_SIZE: Vector2 = Vector2(180.0, 44.0)
const PICK_TITLE: String = "CHOOSE AN UPGRADE"
const SKIP_LABEL: String = "SKIP"
const HELD_LINE: String = "UPGRADES HELD %d / %d   (STORY UPGRADES DON'T COUNT)"
const HINT_LINE: String = "CLICK A CARD, PRESS 1-%d, OR MOVE AND CONFIRM"
const CARD_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]
## Look of the lines around the cards (alphas, the scanline spacing in line widths, how far a
## dismissed card drifts sideways as a share of its drop).
const HINT_ALPHA: float = 0.6
const SKIP_BORDER_ALPHA: float = 0.5
const SCANLINE_GAP_LINES: float = 4.0
const DISMISS_SIDEWAYS: float = 0.25

var offers: Array[Dictionary] = []
## The cards on the table now (UpgradeCard), in offer order. Kept as Buttons for callers.
var card_buttons: Array[Button] = []
var skip_button: Button
var banner_label: Label

var _picking: bool = false
var _accepting: bool = false
var _pick_root: Control
var _dim: ColorRect
var _scan: Control
var _title: Label
var _held_label: Label
var _hint_label: Label
var _banner: PanelContainer
var _banner_left: float = 0.0
var _tween: Tween
var _cfg: Dictionary = {}
var _sounds: Dictionary[String, AudioStreamPlayer] = {}
var _scan_time: float = 0.0


func _ready() -> void:
	layer = SCREEN_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cfg = _read_config()
	_build_pick()
	_build_banner()
	_build_sounds()


## A pick is open (cards on the table and waiting; false once one is chosen, while they leave).
func is_picking() -> bool:
	return _picking


## Every card is face up and presses count.
func is_accepting() -> bool:
	return _accepting


## Cards are still moving (dealing in or leaving).
func is_animating() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()


## The "UPGRADES HELD n / max" line of the open (or last) pick.
func held_text() -> String:
	return _held_label.text


func is_banner_shown() -> bool:
	return _banner.visible


func card(i: int) -> UpgradeCard:
	return card_buttons[i] as UpgradeCard if i >= 0 and i < card_buttons.size() else null


## Shows a pick and pauses. `held`/`max_held`: picked upgrades held now, and the cap.
func show_pick(new_offers: Array[Dictionary], held: int, max_held: int, allow_skip: bool) -> void:
	_kill_tween()
	_clear_table()
	offers = new_offers
	_held_label.text = HELD_LINE % [held, max_held]
	_hint_label.text = HINT_LINE % offers.size()
	skip_button.visible = allow_skip
	skip_button.disabled = true
	var view: Vector2 = _view_size()
	var card_size: Vector2 = _cfg["size"]
	var gap: float = _cfg["gap_px"]
	var total: float = offers.size() * card_size.x + maxf(offers.size() - 1, 0) * gap
	var left: float = (view.x - total) * 0.5
	var top: float = view.y * CARDS_CENTER_Y - card_size.y * 0.5
	var deck: Vector2 = Vector2(view.x * 0.5 - card_size.x * 0.5, view.y + float(_cfg["deal_below_px"]))
	var middle: float = (offers.size() - 1) * 0.5
	for i: int in offers.size():
		var c := UpgradeCard.new()
		c.setup(i, offers[i], _cfg)
		c.slot = Vector2(left + i * (card_size.x + gap), top)
		c.travel = deck - c.slot
		c.spin_deg = (float(i) - middle) * float(_cfg["deal_spin_deg"]) + float(_cfg["deal_spin_deg"])
		c.position = c.slot + c.travel
		c.pressed.connect(choose.bind(i))
		c.focus_entered.connect(_on_card_focus.bind(c, true))
		c.focus_exited.connect(_on_card_focus.bind(c, false))
		_pick_root.add_child(c)
		card_buttons.append(c)
	_link_focus()
	_pick_root.visible = true
	_pick_root.modulate.a = 1.0
	_picking = true
	_accepting = false
	get_tree().paused = true
	_play_deal()


## Picks offer `index` (or -1 to skip) as if pressed. Closes and unpauses.
func choose(index: int) -> void:
	if not is_picking():
		return
	if index >= offers.size():
		return
	close_pick(index)
	picked.emit(index)


## Closes the pick and unpauses; `chosen` (an offer index, or -1 for none) flies to the HUD list,
## the rest fall away. Safe to call twice.
func close_pick(chosen: int = NO_CHOICE) -> void:
	if not _picking:
		return
	_picking = false
	_accepting = false
	get_tree().paused = false
	skip_button.visible = false
	for b: Button in card_buttons:
		(b as UpgradeCard).set_live(false)
		b.release_focus()
	_play_exit(chosen)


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
	if _pick_root.visible:
		_scan_time += delta
		_scan.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not _accepting or not event is InputEventKey or not event.is_pressed() or event.is_echo():
		return
	var index: int = CARD_KEYS.find((event as InputEventKey).keycode)
	if index >= 0 and index < offers.size():
		get_viewport().set_input_as_handled()
		choose(index)


# --- Animation -----------------------------------------------------------------------------------

## Deal in from below (staggered, spinning to rest), then flip face up one by one, then take input.
func _play_deal() -> void:
	_dim.color = Color(_cfg["dim"], 0.0)
	_title.visible_ratio = 0.0
	_tween = create_tween().set_parallel(true)
	var fade: float = _cfg["backdrop_fade_s"]
	_tween.tween_property(_dim, ^"color", _cfg["dim"] as Color, fade)
	_tween.tween_property(_title, ^"visible_ratio", 1.0, fade + float(_cfg["deal_s"]))
	var stagger: float = _cfg["deal_stagger_s"]
	var deal_s: float = _cfg["deal_s"]
	for i: int in card_buttons.size():
		var c := card_buttons[i] as UpgradeCard
		var at: float = i * stagger
		_tween.tween_property(c, ^"travel", Vector2.ZERO, deal_s).set_delay(at) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tween.tween_property(c, ^"spin_deg", 0.0, deal_s).set_delay(at) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_callback(_play_sound.bind("deal")).set_delay(at)
	var flips_at: float = maxf(card_buttons.size() - 1, 0) * stagger + deal_s
	var flip_s: float = _cfg["flip_s"]
	var flip_stagger: float = _cfg["flip_stagger_s"]
	for i: int in card_buttons.size():
		var at: float = flips_at + i * flip_stagger
		_tween.tween_property(card_buttons[i], ^"flip_t", 1.0, flip_s).set_delay(at) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_tween.tween_callback(_play_sound.bind("flip")).set_delay(at + flip_s * 0.5)
	var ready_at: float = flips_at + maxf(card_buttons.size() - 1, 0) * flip_stagger + flip_s
	_tween.tween_callback(_on_dealt).set_delay(ready_at)


func _on_dealt() -> void:
	if not _picking:
		return
	_accepting = true
	skip_button.disabled = false
	for b: Button in card_buttons:
		var c := b as UpgradeCard
		c.flip_t = 1.0
		c.travel = Vector2.ZERO
		c.spin_deg = 0.0
		c.set_live(true)
	if not card_buttons.is_empty():
		card_buttons[0].grab_focus()
	dealt.emit()


## The chosen card punches then flies to the HUD upgrade list and shrinks away; the others drop
## and fade. With no choice (Skip, the run ended) every card drops.
func _play_exit(chosen: int) -> void:
	_kill_tween()
	if card_buttons.is_empty():
		_clear_table()
		return
	_tween = create_tween().set_parallel(true)
	var dismiss_s: float = _cfg["dismiss_s"]
	var drop: float = _cfg["dismiss_drop_px"]
	for i: int in card_buttons.size():
		var c := card_buttons[i] as UpgradeCard
		if i == chosen:
			_fly_to_hud(c)
			continue
		var side: float = signf(float(i) - float(maxi(chosen, 0))) if chosen >= 0 else signf(float(i) - (card_buttons.size() - 1) * 0.5)
		_tween.tween_property(c, ^"travel", c.travel + Vector2(side * drop * DISMISS_SIDEWAYS, drop), dismiss_s) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween.tween_property(c, ^"spin_deg", float(_cfg["deal_spin_deg"]) * (side if side != 0.0 else 1.0), dismiss_s)
		_tween.tween_property(c, ^"lift", 0.0, dismiss_s)
		_tween.tween_property(c, ^"modulate:a", 0.0, dismiss_s)
	if chosen >= 0:
		_play_sound("pick")
	var end_s: float = dismiss_s
	if chosen >= 0 and chosen < card_buttons.size():
		end_s = maxf(dismiss_s, float(_cfg["pick_punch_s"]) + float(_cfg["pick_fly_s"]))
	_tween.tween_property(_dim, ^"color", Color(_cfg["dim"], 0.0), end_s)
	_tween.tween_property(_title, ^"modulate:a", 0.0, dismiss_s)
	_tween.tween_property(_held_label, ^"modulate:a", 0.0, dismiss_s)
	_tween.tween_property(_hint_label, ^"modulate:a", 0.0, dismiss_s)
	_tween.tween_callback(_clear_table).set_delay(end_s)


func _fly_to_hud(c: UpgradeCard) -> void:
	var view: Vector2 = _view_size()
	var target_center := Vector2(view.x - Data.num(DATA_FILE, "hud_list.margin_px") - HUD_LIST_HALF_WIDTH_PX,
		Data.num(DATA_FILE, "hud_list.top_px"))
	var card_center: Vector2 = c.slot + c.size * 0.5
	var punch_s: float = _cfg["pick_punch_s"]
	var fly_s: float = _cfg["pick_fly_s"]
	_tween.tween_property(c, ^"punch", float(_cfg["pick_punch_scale"]), punch_s) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(c, ^"lift", 1.0, punch_s)
	# Picked before it turned over (a key press during the deal can't, but code can): show its face.
	_tween.tween_property(c, ^"flip_t", 1.0, punch_s)
	_tween.tween_property(c, ^"spin_deg", 0.0, punch_s)
	_tween.tween_property(c, ^"travel", target_center - card_center, fly_s).set_delay(punch_s) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(c, ^"fly_scale", float(_cfg["pick_fly_scale"]), fly_s).set_delay(punch_s) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(c, ^"modulate:a", 0.0, fly_s * 0.5).set_delay(punch_s + fly_s * 0.5)


func _on_card_focus(c: UpgradeCard, focused: bool) -> void:
	if not is_instance_valid(c) or not c.live:
		return
	var t := c.create_tween()
	t.tween_property(c, ^"lift", 1.0 if focused else 0.0, float(_cfg["hover_s"])) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if focused:
		_play_sound("hover")


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


func _clear_table() -> void:
	for b: Button in card_buttons:
		b.queue_free()
	card_buttons.clear()
	if not _picking:
		_pick_root.visible = false
	_title.modulate.a = 1.0
	_held_label.modulate.a = 1.0
	_hint_label.modulate.a = 1.0


# --- Building ------------------------------------------------------------------------------------

func _link_focus() -> void:
	var n: int = card_buttons.size()
	for i: int in n:
		var b: Button = card_buttons[i]
		b.focus_neighbor_left = b.get_path_to(card_buttons[(i - 1 + n) % n])
		b.focus_neighbor_right = b.get_path_to(card_buttons[(i + 1) % n])
		b.focus_neighbor_bottom = b.get_path_to(skip_button)
		b.focus_neighbor_top = b.get_path()
	if n > 0:
		skip_button.focus_neighbor_top = skip_button.get_path_to(card_buttons[0])


func _view_size() -> Vector2:
	return get_viewport().get_visible_rect().size


func _read_config() -> Dictionary:
	var out: Dictionary = {
		"size": Vector2(Data.num(DATA_FILE, CARDS + "card_width_px"), Data.num(DATA_FILE, CARDS + "card_height_px")),
		"gap_px": Data.num(DATA_FILE, CARDS + "card_gap_px"),
		"corner_px": Data.num(DATA_FILE, CARDS + "card_corner_px"),
		"grid_px": Data.num(DATA_FILE, CARDS + "grid_px"),
		"dot_px": Data.num(DATA_FILE, CARDS + "border_dot_px"),
		"dot_size_px": Data.num(DATA_FILE, CARDS + "border_dot_size_px"),
		"title_font": Data.integer(DATA_FILE, CARDS + "title_font_size"),
		"name_font": Data.integer(DATA_FILE, CARDS + "name_font_size"),
		"tag_font": Data.integer(DATA_FILE, CARDS + "tag_font_size"),
		"body_font": Data.integer(DATA_FILE, CARDS + "body_font_size"),
		"icon_px": Data.num(DATA_FILE, CARDS + "icon_size_px"),
		"deal_s": Data.num(DATA_FILE, CARDS + "deal_s"),
		"deal_stagger_s": Data.num(DATA_FILE, CARDS + "deal_stagger_s"),
		"deal_spin_deg": Data.num(DATA_FILE, CARDS + "deal_spin_deg"),
		"deal_below_px": Data.num(DATA_FILE, CARDS + "deal_from_below_px"),
		"flip_s": Data.num(DATA_FILE, CARDS + "flip_s"),
		"flip_stagger_s": Data.num(DATA_FILE, CARDS + "flip_stagger_s"),
		"hover_s": Data.num(DATA_FILE, CARDS + "hover_s"),
		"hover_lift_px": Data.num(DATA_FILE, CARDS + "hover_lift_px"),
		"hover_scale": Data.num(DATA_FILE, CARDS + "hover_scale"),
		"tilt_deg": Data.num(DATA_FILE, CARDS + "tilt_deg"),
		"bob_px": Data.num(DATA_FILE, CARDS + "idle_bob_px"),
		"bob_period_s": Data.num(DATA_FILE, CARDS + "idle_bob_period_s"),
		"shine_period_s": Data.num(DATA_FILE, CARDS + "shine_period_s"),
		"shine_px": Data.num(DATA_FILE, CARDS + "shine_width_px"),
		"glow_px": Data.num(DATA_FILE, CARDS + "glow_px"),
		"pick_punch_scale": Data.num(DATA_FILE, CARDS + "pick_punch_scale"),
		"pick_punch_s": Data.num(DATA_FILE, CARDS + "pick_punch_s"),
		"pick_fly_s": Data.num(DATA_FILE, CARDS + "pick_fly_s"),
		"pick_fly_scale": Data.num(DATA_FILE, CARDS + "pick_fly_scale"),
		"dismiss_s": Data.num(DATA_FILE, CARDS + "dismiss_s"),
		"dismiss_drop_px": Data.num(DATA_FILE, CARDS + "dismiss_drop_px"),
		"backdrop_fade_s": Data.num(DATA_FILE, CARDS + "backdrop_fade_s"),
		"scanline_px": Data.num(DATA_FILE, CARDS + "scanline_px"),
		"scanline_speed": Data.num(DATA_FILE, CARDS + "scanline_speed_px_s"),
	}
	for key: String in ["dim", "panel", "grid", "edge", "text", "dim_text", "new", "back", "scanline"]:
		out[key] = Data.color(DATA_FILE, COLORS + key)
	return out


func _build_pick() -> void:
	_pick_root = Control.new()
	_pick_root.name = "Pick"
	_pick_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_pick_root)
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = _cfg["dim"]
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pick_root.add_child(_dim)
	_scan = Control.new()
	_scan.name = "Scanlines"
	_scan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scan.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scan.draw.connect(_draw_scanlines)
	_pick_root.add_child(_scan)
	_title = _line(PICK_TITLE, int(_cfg["title_font"]), _cfg["text"], TITLE_Y)
	_held_label = _line("", SMALL_FONT_SIZE, _cfg["dim_text"], HELD_Y)
	_hint_label = _line("", SMALL_FONT_SIZE, Color(_cfg["dim_text"], HINT_ALPHA), HINT_Y)
	skip_button = Button.new()
	skip_button.name = "Skip"
	skip_button.text = SKIP_LABEL
	skip_button.add_theme_font_size_override(&"font_size", FONT_SIZE)
	skip_button.add_theme_color_override(&"font_color", _cfg["dim_text"])
	skip_button.add_theme_color_override(&"font_focus_color", _cfg["text"])
	skip_button.add_theme_color_override(&"font_hover_color", _cfg["text"])
	var normal := StyleBoxFlat.new()
	normal.bg_color = _cfg["panel"]
	normal.border_color = Color(_cfg["dim_text"], SKIP_BORDER_ALPHA)
	normal.set_border_width_all(1)
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = _cfg["edge"]
	skip_button.add_theme_stylebox_override(&"normal", normal)
	skip_button.add_theme_stylebox_override(&"hover", focus)
	skip_button.add_theme_stylebox_override(&"focus", focus)
	skip_button.add_theme_stylebox_override(&"pressed", focus)
	skip_button.add_theme_stylebox_override(&"disabled", normal)
	skip_button.set_anchors_preset(Control.PRESET_CENTER_TOP)
	skip_button.anchor_top = SKIP_Y
	skip_button.anchor_bottom = SKIP_Y
	skip_button.offset_left = -SKIP_SIZE.x * 0.5
	skip_button.offset_right = SKIP_SIZE.x * 0.5
	skip_button.offset_top = 0.0
	skip_button.offset_bottom = SKIP_SIZE.y
	skip_button.pressed.connect(choose.bind(NO_CHOICE))
	_pick_root.add_child(skip_button)
	_pick_root.visible = false


## A full-width centred line of text at `y_frac` of the screen height.
func _line(words: String, font_size: int, color: Color, y_frac: float) -> Label:
	var label := _label(words, font_size)
	label.add_theme_color_override(&"font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	label.anchor_top = y_frac
	label.anchor_bottom = y_frac
	_pick_root.add_child(label)
	return label


## Faint horizontal scanlines drifting down the backdrop.
func _draw_scanlines() -> void:
	var view: Vector2 = _scan.size
	var gap: float = float(_cfg["scanline_px"]) * SCANLINE_GAP_LINES
	var offset: float = fmod(_scan_time * float(_cfg["scanline_speed"]), gap)
	var color: Color = _cfg["scanline"]
	var y: float = offset
	while y < view.y:
		_scan.draw_line(Vector2(0.0, y), Vector2(view.x, y), color, float(_cfg["scanline_px"]))
		y += gap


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


func _build_sounds() -> void:
	for cue: String in ["deal", "flip", "hover", "pick"]:
		var file: String = SOUND_PATH % Data.text(DATA_FILE, SOUNDS + cue)
		if not ResourceLoader.exists(file):
			continue
		var player := AudioStreamPlayer.new()
		player.name = "Sound_" + cue
		player.stream = load(file) as AudioStream
		player.volume_db = Data.num(DATA_FILE, SOUNDS + cue + "_volume_db")
		player.bus = SFX_BUS
		player.max_polyphony = card_buttons.size() + CARD_KEYS.size()
		add_child(player)
		_sounds[cue] = player


func _play_sound(cue: String) -> void:
	if _sounds.has(cue):
		_sounds[cue].play()


func _pause_menu_open() -> bool:
	for node: Node in get_tree().root.find_children("*", "PauseMenu", true, false):
		if (node as PauseMenu).is_open():
			return true
	return false


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", TEXT_COLOR)
	return label
