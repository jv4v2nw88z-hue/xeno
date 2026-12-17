extends XenoTestScene
## Test: the in-run crosshair (Crosshair, data/ui.json "crosshair") replaces the aim line and the
## mouse cursor, and the floor grid draws no lines (data/view.json floor_grid_visible).
## Play (F6): move the mouse to see the crosshair cursor; push the right stick to see the HUD
## reticle; Esc opens the pause menu and the normal arrow comes back.

const SETTLE_FRAMES: int = 10
const STICK_FRAMES: int = 20
## The reticle's centre may sit this far (px) from the projected aim point.
const PLACE_TOLERANCE_PX: float = 2.0
const AIM_ACTION: StringName = &"aim_right"

@onready var _player: Player = $Player
@onready var _camera: TopDownCamera = $Camera


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var cross := _player.get_node_or_null("Crosshair") as Crosshair
	check(_player.get_node_or_null("Pivot/AimLine") == null, "the old aim line is gone from the player")
	check(cross != null, "the player has a Crosshair")
	if cross == null:
		return
	for s: float in Data.floats("ui", "crosshair.sizes_px"):
		var tex: Texture2D = Crosshair.texture_for(int(s))
		check(tex != null and tex.get_width() == int(s) and tex.get_height() == int(s),
			"crosshair art at %d px loads at that size" % int(s))
	check(cross.mouse_cursor_set, "in play the crosshair is the mouse cursor")
	check(not cross.reticle.visible, "the gamepad reticle hides while aiming with the mouse")

	get_tree().paused = true
	await get_tree().process_frame
	await get_tree().process_frame
	check(not cross.mouse_cursor_set, "paused, the normal arrow comes back")
	get_tree().paused = false
	await get_tree().process_frame
	await get_tree().process_frame
	check(cross.mouse_cursor_set, "unpaused, the crosshair is the cursor again")

	Input.action_press(AIM_ACTION, 1.0)
	await wait_physics_frames(STICK_FRAMES)
	await get_tree().process_frame
	check(_player.using_stick(), "the right stick drives the aim")
	check(cross.reticle.visible, "aiming with the stick shows the HUD reticle")
	var want: Vector2 = _camera.unproject_position(cross.reticle_world_point())
	var centre: Vector2 = cross.reticle.position + cross.reticle.size / 2.0
	check(centre.distance_to(want) <= PLACE_TOLERANCE_PX,
		"the reticle sits on the aim point (%.1f px off)" % centre.distance_to(want))
	check(cross.reticle_world_point().x > _player.global_position.x, "the reticle is on the aim side (screen right)")
	Input.action_release(AIM_ACTION)

	_player.dead = true
	await get_tree().process_frame
	await get_tree().process_frame
	check(not cross.mouse_cursor_set and not cross.reticle.visible, "dead, no crosshair and the arrow is back")
	_player.dead = false

	var grid: ShaderMaterial = SensorPalette.grid_material()
	check(grid.get_shader_parameter(&"lines_visible") == Data.flag("view", "floor_grid_visible"),
		"the floor grid's lines follow view.json floor_grid_visible")
	check(not Data.flag("view", "floor_grid_visible"), "the green floor grid is off (Brian, 2026-12-17)")
