class_name Crosshair
extends CanvasLayer
## The in-run crosshair, after Brian's reference (docs/references/cursor-reference.jpg, 2026-12-17).
## It replaces the old aim line (Player/Pivot/AimLine, removed) as the only aim cue.
##
## Three see-through layers (Brian, 2026-12-17): the yellow centre (circle, ticks, dot) stays still,
## the grey bolted steel ring turns one way and the yellow plates and arcs turn the other.
## Speeds and opacity: data/ui.json "crosshair". The player's CROSSHAIR setting (Settings
## crosshair_opacity, ACCESS tab) multiplies both layer opacities and applies at once.
##
## Drawn on the HUD, not as the OS cursor, because an OS cursor can't turn or fade smoothly. With the
## mouse, the OS pointer is hidden and the crosshair follows the mouse position each frame. With the
## right stick, the same crosshair sits pad_distance_m along the aim at aim height. Whenever the game
## is paused (pause menu, upgrade pick, loadout) or the player is dead, the crosshair hides and the
## normal arrow comes back, so the menus keep their usual pointer. Leaving the run puts it back too.
##
## Child of the Player scene; reads its parent Player. Art: tools/gen_cursor.py (assets/ui/cursor/).

const UI_FILE: String = "ui"
const SECTION: String = "crosshair."
## Above the player HUD (layer 1), under the pause menu and the run screens.
const RETICLE_LAYER: int = 2
## The art's layers, back to front (tools/gen_cursor.py LAYERS).
const LAYER_RING: String = "ring"
const LAYER_PLATES: String = "plates"
const LAYER_CENTRE: String = "centre"
const LAYERS: Array[String] = [LAYER_RING, LAYER_PLATES, LAYER_CENTRE]

## The crosshair: a square Control whose centre is the aim point; one TextureRect per layer.
var reticle: Control
## The layers by name (LAYER_RING, LAYER_PLATES, LAYER_CENTRE).
var layers: Dictionary = {}
## True while the crosshair stands in for the mouse pointer (tests read it).
var mouse_cursor_set: bool = false

var _player: Player
var _pad_distance_m: float
var _ring_spin: float
var _plates_spin: float
## True while the OS pointer is hidden behind the crosshair (tests read it).
var pointer_hidden: bool = false


func _ready() -> void:
	layer = RETICLE_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_parent() as Player
	_pad_distance_m = Data.num(UI_FILE, SECTION + "pad_distance_m")
	_ring_spin = deg_to_rad(Data.num(UI_FILE, SECTION + "ring_spin_deg_s"))
	_plates_spin = deg_to_rad(Data.num(UI_FILE, SECTION + "plates_spin_deg_s"))
	var size_px: int = Data.integer(UI_FILE, SECTION + "size_px")
	var box := Vector2(size_px, size_px)
	reticle = Control.new()
	reticle.name = "Reticle"
	reticle.size = box
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reticle.visible = false
	add_child(reticle)
	for layer_name: String in LAYERS:
		var rect := TextureRect.new()
		rect.name = layer_name.capitalize()
		rect.texture = texture_for(size_px, layer_name)
		rect.size = box
		rect.pivot_offset = box / 2.0
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		reticle.add_child(rect)
		layers[layer_name] = rect
	apply_opacity()
	Events.settings_applied.connect(apply_opacity)


## Sets each layer's opacity: its data/ui.json alpha times the player's crosshair_opacity setting.
func apply_opacity() -> void:
	var scale: float = Settings.num(PauseSettings.CROSSHAIR_OPACITY_KEY)
	for layer_name: String in LAYERS:
		var alpha_key: String = "centre_alpha" if layer_name == LAYER_CENTRE else "outer_alpha"
		(layers[layer_name] as Control).modulate.a = Data.num(UI_FILE, SECTION + alpha_key) * scale


## The art for `layer_name` at the listed size nearest to `size_px` (data/ui.json crosshair.sizes_px).
static func texture_for(size_px: int, layer_name: String) -> Texture2D:
	var sizes: PackedFloat32Array = Data.floats(UI_FILE, SECTION + "sizes_px")
	var best: int = int(sizes[0])
	for s: float in sizes:
		if absi(int(s) - size_px) < absi(best - size_px):
			best = int(s)
	return load(Data.text(UI_FILE, SECTION + "texture_pattern") % [best, layer_name]) as Texture2D


## True when the crosshair should show: in play, not paused, the player alive, the emote wheel shut
## (the wheel wants the normal pointer).
func active() -> bool:
	return _player != null and not _player.dead and not get_tree().paused and not EmoteWheel.is_open() \
		and not AdminMenu.blocks_actions()


func _process(delta: float) -> void:
	var on: bool = active()
	mouse_cursor_set = on and not _player.using_stick()
	_set_pointer_hidden(on)
	reticle.visible = on
	if not on:
		return
	(layers[LAYER_RING] as Control).rotation = wrapf(
		(layers[LAYER_RING] as Control).rotation + _ring_spin * delta, -PI, PI)
	(layers[LAYER_PLATES] as Control).rotation = wrapf(
		(layers[LAYER_PLATES] as Control).rotation + _plates_spin * delta, -PI, PI)
	if _player.using_stick():
		_place_on_aim()
	else:
		place_at(get_viewport().get_mouse_position())


func _exit_tree() -> void:
	_set_pointer_hidden(false)


func _set_pointer_hidden(hidden: bool) -> void:
	if hidden == pointer_hidden:
		return
	pointer_hidden = hidden
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if hidden else Input.MOUSE_MODE_VISIBLE


## Puts the crosshair's centre on `point` (viewport coordinates).
func place_at(point: Vector2) -> void:
	reticle.position = point - reticle.size / 2.0


## Puts the crosshair's centre on the aim point: pad_distance_m along the aim, at aim height.
func _place_on_aim() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		reticle.visible = false
		return
	var point: Vector3 = reticle_world_point()
	if camera.is_position_behind(point):
		reticle.visible = false
		return
	place_at(camera.unproject_position(point))


## Where the gamepad crosshair points in the world.
func reticle_world_point() -> Vector3:
	return _player.global_position + _player.aim_direction * _pad_distance_m + Vector3.UP * _player.aim_height
