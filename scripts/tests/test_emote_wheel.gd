extends XenoTestScene
## Test: the emote wheel and its emotes (Brian, 2026-12-17; data/emotes.json, EmoteWheel,
## EmotePlayer, EmoteRetarget). Checks:
##  - the six slots' clips load (motion only, plain-text EmoteClips) and retarget onto WARDEN-7's
##    skeleton as an Animation with a track per bone and the hips' movement;
##  - the emote_wheel key (V, right stick click) opens the wheel over the running game and the same
##    key closes it; while it is open the crosshair hides so the mouse pointer shows, and the game
##    is not paused;
##  - the mouse lights the slot under it, a left click plays that emote on WARDEN-7 and closes the
##    wheel, and that click doesn't fire the gun; the weapon hides and the arms follow the clip;
##  - a looping dance keeps going, the backflip plays once; moving, firing or a hit stops a dance;
##  - the wheel won't open while paused or dead, and pausing closes it.
## Play (F6): walk about with WARDEN-7, press V for the wheel, click a dance.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const ID: String = "warden_7"
const EMOTES_FILE: String = "emotes"
const SETTLE_FRAMES: int = 6
const TAP_FRAMES: int = 2
const MOVE_FRAMES: int = 30
const STEP_S: float = 1.0 / 60.0
const SPARE_S: float = 0.3
const LOOPS_HELD: float = 2.0
const HIT_AMOUNT: float = 1.0
const SLOT_COUNT: int = 6
const KEY_V: int = 86
const PAD_RIGHT_STICK: int = 8
const FLAIR_DEG: float = 30.0
## A slot's figure keeps at least this share of the frame's half size as its half size.
const MIN_ICON_FRAC: float = 0.08
## An arm bone that the stance holds on the rifle and FLAIR swings, and how far (radians) it must move.
const ARM_BONE: String = "mixamorig_LeftArm"
const MIN_SWING_RAD: float = 0.3
const ART_KEYS: Array[String] = ["wheel.plate", "wheel.figures"]

var _player: Player
var _wheel: EmoteWheel
var _rig: CharacterRig
var _emotes: EmotePlayer


func setup() -> void:
	_player = PLAYER_SCENE.instantiate() as Player
	_player.character_id = ID
	_player.name = "Player"
	add_child(_player)


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	_wheel = _player.get_node_or_null("EmoteWheel") as EmoteWheel
	var avatar := _player.get_node("Pivot/Avatar") as PlayerAvatar
	_rig = avatar.rig
	_emotes = avatar.emotes
	check(_wheel != null and _emotes != null and _rig != null and _rig.skinned,
		"the player has an EmoteWheel and WARDEN-7's skinned rig an EmotePlayer")
	if _wheel == null or _emotes == null or _rig == null or not _rig.skinned:
		return
	_check_clips()
	_check_input()
	await _check_toggle()
	await _check_pick()
	await _check_loops_and_oneshot()
	await _check_cancels()
	await _check_blocked()


func _check_clips() -> void:
	var ids: PackedStringArray = EmotePlayer.ids()
	check(ids.size() == SLOT_COUNT, "six emotes on the wheel (%s)" % ", ".join(ids))
	for id: String in ids:
		var path: String = str(EmotePlayer.slot(id).get("clip", ""))
		var clip := load(path) as EmoteClip
		check(clip != null and clip.frame_count() > 1 and clip.bones.size() > 0,
			"%s's clip is a baked EmoteClip (%d frames)" % [id, clip.frame_count() if clip != null else 0])
		check(FileAccess.get_file_as_string(path).begins_with("[gd_resource"), "%s's clip is a text resource" % id)
		var started: int = Time.get_ticks_msec()
		var anim: Animation = _emotes.animation_for(id)
		var ms: int = Time.get_ticks_msec() - started
		check(anim != null and anim.get_track_count() == _rig.skeleton.get_bone_count() + 1
			and absf(anim.length - clip.length) < STEP_S,
			"%s retargets onto WARDEN-7 (%d tracks, %.2f s, built in %d ms)" % [
				id, anim.get_track_count() if anim != null else 0, anim.length if anim != null else 0.0, ms])
		if anim == null:
			continue
		var hips_track: int = anim.find_track(NodePath("%s:%s" % [_rig.clip_mixer().get_node(_rig.clip_mixer().root_node).get_path_to(_rig.skeleton), EmoteRetarget.HIPS]), Animation.TYPE_POSITION_3D)
		check(hips_track >= 0, "%s moves the hips" % id)
		var loops: bool = bool(EmotePlayer.slot(id).get("loop", false))
		check((anim.loop_mode == Animation.LOOP_LINEAR) == loops, "%s %s" % [id, "loops" if loops else "plays once"])
	check(_emotes.animation_for("flair") == _emotes.animation_for("flair"), "a retargeted clip is built once per model")


func _check_input() -> void:
	var action: String = Data.text(EMOTES_FILE, "action")
	check(InputMap.has_action(action), "the %s action exists" % action)
	var has_v: bool = false
	var has_pad: bool = false
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_V:
			has_v = true
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == PAD_RIGHT_STICK:
			has_pad = true
	check(has_v and has_pad, "it is on V and the right stick click")
	check(action in InputBindings.actions(), "it can be rebound in CONTROLS")
	for key: String in ART_KEYS:
		check(load(Data.text(EMOTES_FILE, key)) is Texture2D, "the wheel's art %s loads" % key)
	for i: int in SLOT_COUNT:
		var place: Dictionary = _wheel.slot_layout(i)
		var box: Rect2 = place.box
		check(place.half > _wheel.radius() * MIN_ICON_FRAC
			and _wheel.slot_at_point(place.label) == i
			and _wheel.slot_at_point(place.icon) == i
			and _wheel.slot_at_point(place.hint) == i
			and not box.has_point(place.label),
			"slot %d's figure, name and hint sit in its own slot (figure %.0f px)" % [i, place.half * 2.0])
	check(_wheel.slot_at_angle(FLAIR_DEG) == EmotePlayer.ids().find("flair")
		and _wheel.slot_at_angle(-FLAIR_DEG) == EmotePlayer.ids().find("backflip"),
		"slots run clockwise: BACKFLIP top left, FLAIR top right")


func _press_toggle() -> void:
	var event := InputEventAction.new()
	event.action = StringName(Data.text(EMOTES_FILE, "action"))
	event.pressed = true
	Input.parse_input_event(event)
	await _frames(TAP_FRAMES)
	var release := InputEventAction.new()
	release.action = event.action
	release.pressed = false
	Input.parse_input_event(release)
	await _frames(TAP_FRAMES)


## Waits `count` rendered frames (input and _process run per rendered frame).
func _frames(count: int) -> void:
	for _i: int in count:
		await get_tree().process_frame


## `point` (viewport coordinates) in the window's coordinates, where parsed mouse events start
## (the project stretches its 1920x1080 canvas to the window).
func _on_window(point: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * point


func _mouse_to(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = _on_window(point)
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await _frames(TAP_FRAMES)


func _click(point: Vector2, pressed: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	click.position = _on_window(point)
	click.global_position = click.position
	Input.parse_input_event(click)
	await _frames(TAP_FRAMES)


func _check_toggle() -> void:
	var cross := _player.get_node("Crosshair") as Crosshair
	check(not EmoteWheel.is_open() and not _wheel.get_node("Wheel").visible, "the wheel starts shut")
	await _press_toggle()
	check(EmoteWheel.is_open() and (_wheel.get_node("Wheel") as Control).visible, "the key opens the wheel")
	check(not get_tree().paused, "the game keeps running behind it")
	check(not cross.active() and not cross.pointer_hidden, "the crosshair hides so the mouse pointer shows")
	var alpha: float = (_wheel.get_node("Wheel") as Control).modulate.a
	check(alpha < 1.0 and alpha > 0.5, "the wheel is slightly see-through (%.2f)" % alpha)
	await _press_toggle()
	check(not EmoteWheel.is_open() and not (_wheel.get_node("Wheel") as Control).visible, "the same key shuts it")
	await get_tree().process_frame
	check(cross.active(), "the crosshair comes back")


func _check_pick() -> void:
	var robot: int = EmotePlayer.ids().find("robot")
	var rounds: int = _player.gun.magazine
	await _press_toggle()
	var spot: Vector2 = _wheel.slot_layout(robot).icon
	await _mouse_to(spot)
	check(_wheel.hovered == robot, "the mouse lights the slot under it (%d)" % _wheel.hovered)
	await _mouse_to(_wheel.centre())
	check(_wheel.hovered == -1, "nothing is lit over the hub")
	await _click(spot, true)
	check(not EmoteWheel.is_open(), "a left click on a slot shuts the wheel")
	check(_emotes.playing == "robot" and _rig.action_state == EmotePlayer.STATE
		and _now_playing() == "emotes/robot", "and plays THE ROBOT on WARDEN-7 (%s)" % _now_playing())
	check(EmoteWheel.blocks_fire(), "the button that picked it still belongs to the wheel")
	await wait_physics_frames(MOVE_FRAMES)
	check(_player.gun.magazine == rounds, "the click doesn't fire the gun")
	check(_emotes.playing == "robot", "holding the click doesn't stop the dance")
	check(not _rig.mount.visible and _rig.arms_free(), "the weapon hides and the arms follow the clip")
	await _click(spot, false)
	await get_tree().process_frame
	check(not EmoteWheel.blocks_fire(), "letting go gives the fire button back")
	_emotes.stop()
	check(_rig.mount.visible and _rig.action_state.is_empty(), "stopping shows the weapon again")


## The full-body clip WARDEN-7 plays now: the movement tree's outside clip when the model has
## one (it plays the dance in its full-body slot), else the model's own player's clip.
func _now_playing() -> String:
	if _rig.locomotion != null:
		var slot: String = str(_rig.locomotion.get(LocomotionTree.P_ACT_NOW))
		return _rig.locomotion.outside_clip if slot == LocomotionTree.ACT_CLIP else ""
	return _rig.anim.current_animation


## Steps the rig by hand (headless frames run faster than real time).
func _wait_rig(seconds: float) -> void:
	_rig.set_process(false)
	for _i: int in ceili(seconds / STEP_S):
		_rig._update_pose(STEP_S)
	_rig.set_process(true)


func _check_loops_and_oneshot() -> void:
	var arm: int = _rig.skeleton.find_bone(ARM_BONE)
	var stance: Quaternion = _rig.skeleton.get_bone_global_pose(arm).basis.get_rotation_quaternion()
	check(_emotes.play("flair"), "FLAIR plays")
	var flair_s: float = _rig.clip_mixer().get_animation("emotes/flair").length
	_wait_rig(flair_s * LOOPS_HELD + flair_s / 2.0)
	var swung: float = stance.angle_to(_rig.skeleton.get_bone_global_pose(arm).basis.get_rotation_quaternion())
	check(swung > MIN_SWING_RAD, "the dance moves WARDEN-7's body (left arm turned %.2f rad)" % swung)
	await wait_physics_frames(TAP_FRAMES)
	check(_emotes.playing == "flair" and _now_playing() == "emotes/flair", "a dance keeps looping")
	_emotes.stop()
	await wait_physics_frames(TAP_FRAMES)
	check(_emotes.play("backflip"), "BACKFLIP plays")
	_wait_rig(_rig.clip_mixer().get_animation("emotes/backflip").length + SPARE_S)
	await wait_physics_frames(TAP_FRAMES)
	check(_emotes.playing.is_empty() and _rig.anim_state != EmotePlayer.STATE, "the backflip plays once (%s)" % _rig.anim_state)


func _check_cancels() -> void:
	_emotes.play("salsa")
	Input.action_press(&"move_right")
	await wait_physics_frames(MOVE_FRAMES)
	Input.action_release(&"move_right")
	check(_emotes.playing.is_empty() and _rig.mount.visible, "walking off stops the dance")
	await wait_physics_frames(MOVE_FRAMES)
	_emotes.play("twerk")
	Input.action_press(&"fire")
	await wait_physics_frames(TAP_FRAMES)
	Input.action_release(&"fire")
	check(_emotes.playing.is_empty(), "firing stops the dance")
	await wait_physics_frames(TAP_FRAMES)
	_emotes.play("thriller")
	Events.player_damaged.emit(HIT_AMOUNT, _player.health, _player.global_position)
	check(_emotes.playing.is_empty() and _rig.action_state != EmotePlayer.STATE, "a hit stops the dance")


func _check_blocked() -> void:
	get_tree().paused = true
	await _press_toggle()
	check(not EmoteWheel.is_open(), "the wheel won't open while paused")
	get_tree().paused = false
	await _press_toggle()
	check(EmoteWheel.is_open(), "it opens again after")
	get_tree().paused = true
	await get_tree().process_frame
	await get_tree().process_frame
	check(not EmoteWheel.is_open(), "pausing shuts it")
	get_tree().paused = false
	_player.take_damage(_player.health + HIT_AMOUNT, _player.global_position)
	await wait_physics_frames(TAP_FRAMES)
	await _press_toggle()
	check(not EmoteWheel.is_open(), "a dead player can't open it")
	check(not _emotes.play("flair"), "a dead WARDEN-7 doesn't dance")
