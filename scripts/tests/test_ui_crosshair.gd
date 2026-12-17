extends XenoTestScene
## Test: the in-run crosshair (Crosshair, data/ui.json "crosshair") replaces the aim line and the
## mouse cursor, and the floor grid draws no lines (data/view.json floor_grid_visible).
## The centre stays still, the grey ring and the yellow plates turn opposite ways, all see-through.
## Play (F6): move the mouse to see the crosshair follow it; push the right stick to see it sit on
## the aim; Esc opens the pause menu and the normal arrow comes back.

const SETTLE_FRAMES: int = 10
const PICK_OPACITY: float = 0.4
const STICK_FRAMES: int = 20
## The reticle's centre may sit this far (px) from the projected aim point.
const PLACE_TOLERANCE_PX: float = 2.0
const AIM_ACTION: StringName = &"aim_right"
## Where the test puts the mouse crosshair (viewport px).
const MOUSE_POINT: Vector2 = Vector2(700.0, 400.0)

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
		for layer_name: String in Crosshair.LAYERS:
			var tex: Texture2D = Crosshair.texture_for(int(s), layer_name)
			check(tex != null and tex.get_width() == int(s) and tex.get_height() == int(s),
				"crosshair %s art at %d px loads at that size" % [layer_name, int(s)])
	check(cross.mouse_cursor_set and cross.reticle.visible, "in play the crosshair stands in for the mouse")
	check(cross.pointer_hidden, "the OS pointer hides behind the crosshair")
	cross.place_at(MOUSE_POINT)
	check((cross.reticle.position + cross.reticle.size / 2.0).is_equal_approx(MOUSE_POINT),
		"the crosshair's centre is its aim point")

	var ring: Control = cross.layers[Crosshair.LAYER_RING]
	var plates: Control = cross.layers[Crosshair.LAYER_PLATES]
	var centre_layer: Control = cross.layers[Crosshair.LAYER_CENTRE]
	var ring_start: float = ring.rotation
	var plates_start: float = plates.rotation
	await wait_physics_frames(SETTLE_FRAMES)
	var ring_turn: float = angle_difference(ring_start, ring.rotation)
	var plates_turn: float = angle_difference(plates_start, plates.rotation)
	check(is_zero_approx(centre_layer.rotation), "the yellow centre stays still")
	check(absf(ring_turn) > 0.0 and absf(plates_turn) > 0.0, "the grey ring and the yellow plates turn")
	check(signf(ring_turn) != signf(plates_turn), "the ring and the plates turn opposite ways")
	check(ring.pivot_offset.is_equal_approx(ring.size / 2.0) and plates.pivot_offset.is_equal_approx(plates.size / 2.0),
		"the turning layers turn about the aim point")
	check(ring.modulate.a < 1.0 and plates.modulate.a < 1.0 and centre_layer.modulate.a < 1.0,
		"every layer is see-through")
	var default_scale: float = Settings.num(PauseSettings.CROSSHAIR_OPACITY_KEY)
	check(default_scale < 1.0, "the CROSSHAIR setting starts below the art's own opacity (%.2f)" % default_scale)
	check(is_equal_approx(ring.modulate.a, Data.num(Crosshair.UI_FILE, Crosshair.SECTION + "outer_alpha") * default_scale)
		and is_equal_approx(centre_layer.modulate.a, Data.num(Crosshair.UI_FILE, Crosshair.SECTION + "centre_alpha") * default_scale),
		"the CROSSHAIR setting scales every layer's opacity")
	var picked: Dictionary = Settings.current.duplicate(true)
	picked[PauseSettings.CROSSHAIR_OPACITY_KEY] = PICK_OPACITY
	Settings.apply(picked)
	check(is_equal_approx(plates.modulate.a, Data.num(Crosshair.UI_FILE, Crosshair.SECTION + "outer_alpha") * PICK_OPACITY),
		"changing the CROSSHAIR setting changes the crosshair at once")
	Settings.apply(PauseSettings.defaults())

	get_tree().paused = true
	await get_tree().process_frame
	await get_tree().process_frame
	check(not cross.mouse_cursor_set and not cross.reticle.visible and not cross.pointer_hidden,
		"paused, the crosshair hides and the normal arrow comes back")
	get_tree().paused = false
	await get_tree().process_frame
	await get_tree().process_frame
	check(cross.mouse_cursor_set, "unpaused, the crosshair is back")

	Input.action_press(AIM_ACTION, 1.0)
	await wait_physics_frames(STICK_FRAMES)
	await get_tree().process_frame
	check(_player.using_stick(), "the right stick drives the aim")
	check(cross.reticle.visible and not cross.mouse_cursor_set, "aiming with the stick, the crosshair leaves the mouse")
	var want: Vector2 = _camera.unproject_position(cross.reticle_world_point())
	var centre: Vector2 = cross.reticle.position + cross.reticle.size / 2.0
	check(centre.distance_to(want) <= PLACE_TOLERANCE_PX,
		"the reticle sits on the aim point (%.1f px off)" % centre.distance_to(want))
	check(cross.reticle_world_point().x > _player.global_position.x, "the reticle is on the aim side (screen right)")
	Input.action_release(AIM_ACTION)

	_player.dead = true
	await get_tree().process_frame
	await get_tree().process_frame
	check(not cross.mouse_cursor_set and not cross.reticle.visible, "dead, no crosshair")
	_player.dead = false

	var grid: ShaderMaterial = SensorPalette.grid_material()
	check(grid.get_shader_parameter(&"lines_visible") == Data.flag("view", "floor_grid_visible"),
		"the floor grid's lines follow view.json floor_grid_visible")
	check(not Data.flag("view", "floor_grid_visible"), "the green floor grid is off (Brian, 2026-12-17)")
