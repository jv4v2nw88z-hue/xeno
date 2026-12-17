class_name Crosshair
extends CanvasLayer
## The in-run crosshair, after Brian's reference (docs/references/cursor-reference.jpg, 2026-12-17).
## It replaces the old aim line (Player/Pivot/AimLine, removed) as the only aim cue.
##
## Mouse: the OS cursor becomes the crosshair (a hardware cursor, so it never lags the mouse) with its
## hotspot at the centre. Right stick: the mouse is hidden and the same art sits on the HUD,
## pad_distance_m along the aim at aim height. Whenever the game is paused (pause menu, upgrade pick,
## loadout) or the player is dead, the normal arrow comes back and the HUD reticle hides, so the menus
## keep their usual pointer. Leaving the run puts the arrow back too.
##
## Child of the Player scene; reads its parent Player. Tuning: data/ui.json "crosshair". Art:
## tools/gen_cursor.py (assets/ui/cursor/).

const UI_FILE: String = "ui"
const SECTION: String = "crosshair."
## Above the player HUD (layer 1), under the pause menu and the run screens.
const RETICLE_LAYER: int = 2

## True while the crosshair is the mouse cursor (tests read it).
var mouse_cursor_set: bool = false
## The HUD reticle shown while aiming with the right stick.
var reticle: TextureRect

var _player: Player
var _mouse_texture: Texture2D
var _pad_distance_m: float
var _mouse_hidden: bool = false


func _ready() -> void:
	layer = RETICLE_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_parent() as Player
	_pad_distance_m = Data.num(UI_FILE, SECTION + "pad_distance_m")
	_mouse_texture = texture_for(Data.integer(UI_FILE, SECTION + "mouse_size_px"))
	var pad_size: int = Data.integer(UI_FILE, SECTION + "pad_size_px")
	reticle = TextureRect.new()
	reticle.name = "Reticle"
	reticle.texture = texture_for(pad_size)
	reticle.size = Vector2(pad_size, pad_size)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reticle.modulate.a = Data.num(UI_FILE, SECTION + "pad_alpha")
	reticle.visible = false
	add_child(reticle)


## The crosshair art of the listed size nearest to `size_px` (data/ui.json crosshair.sizes_px).
static func texture_for(size_px: int) -> Texture2D:
	var sizes: PackedFloat32Array = Data.floats(UI_FILE, SECTION + "sizes_px")
	var best: int = int(sizes[0])
	for s: float in sizes:
		if absi(int(s) - size_px) < absi(best - size_px):
			best = int(s)
	return load(Data.text(UI_FILE, SECTION + "texture_pattern") % best) as Texture2D


## True when the crosshair should show: in play, not paused, the player alive.
func active() -> bool:
	return _player != null and not _player.dead and not get_tree().paused


func _process(_delta: float) -> void:
	var on: bool = active()
	_set_mouse_cursor(on)
	var stick: bool = on and _player.using_stick()
	_set_mouse_hidden(stick)
	reticle.visible = stick
	if stick:
		_place_reticle()


func _exit_tree() -> void:
	_set_mouse_cursor(false)
	_set_mouse_hidden(false)


func _set_mouse_cursor(on: bool) -> void:
	if on == mouse_cursor_set:
		return
	mouse_cursor_set = on
	if on:
		Input.set_custom_mouse_cursor(_mouse_texture, Input.CURSOR_ARROW, _mouse_texture.get_size() / 2.0)
	else:
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)


func _set_mouse_hidden(hidden: bool) -> void:
	if hidden == _mouse_hidden:
		return
	_mouse_hidden = hidden
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if hidden else Input.MOUSE_MODE_VISIBLE


## Puts the HUD reticle's centre on the aim point: pad_distance_m along the aim, at aim height.
func _place_reticle() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		reticle.visible = false
		return
	var point: Vector3 = reticle_world_point()
	if camera.is_position_behind(point):
		reticle.visible = false
		return
	reticle.position = camera.unproject_position(point) - reticle.size / 2.0


## Where the gamepad reticle points in the world.
func reticle_world_point() -> Vector3:
	return _player.global_position + _player.aim_direction * _pad_distance_m + Vector3.UP * _player.aim_height
