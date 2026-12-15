extends XenoTestScene
## Test: the cel-shaded look and the player's close light (ToonStyle, PlayerLight, data/fx.json toon
## and lit.player). A small flickering light follows the player and shows the floor at their feet
## and a monster within arm's reach as a lit, cel-shaded model with an ink outline; a monster a few
## metres off stays in the dark. The player's own model is drawn in toon bands with an outline. The
## point cloud is untouched, and with toon.enabled off the lit layer is the smooth look again.
## Play (F6): grey box, a Drifter frozen 1.4 m east of you and one 6 m north. Walk up to the far one
## to see it come out of the dark. U lets both Drifters move. Scan (right mouse or Space) for points.
## Command-line options for screenshots (tools/godot/camera_shot.gd ... -- toon=0 player_light=0):
## toon=0 the smooth look from before; player_light=0 no close light.

const SETTLE_FRAMES: int = 30
const FLICKER_FRAMES: int = 90
const DEATH_FRAMES: int = 150
const NEAR_OFFSET := Vector3(1.4, 0.0, 0.0)
const FAR_OFFSET := Vector3(0.0, 0.0, -6.0)
const RELEASE_KEY: Key = KEY_U
const LAYER_SEEN: int = 1 << 0
const LAYER_UNSEEN: int = 1 << 1
const ARG_TOON: String = "toon"
const ARG_LIGHT: String = "player_light"
const HEIGHT_TOLERANCE_M: float = 0.05
const KIND: String = "player"

var _fx: VisualFx

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _near: Drifter = $NearDrifter
@onready var _far: Drifter = $FarDrifter


func setup() -> void:
	var args: Dictionary = _user_args()
	if args.has(ARG_TOON):
		ToonStyle.override_enabled = int(args[ARG_TOON])
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_near.global_position = _player.global_position + NEAR_OFFSET
	_far.global_position = _player.global_position + FAR_OFFSET
	# Face the player and hold still: the look is under test, not the AI.
	for d: Drifter in [_near, _far]:
		d.look_at(_player.global_position, Vector3.UP, true)
		d.set_physics_process(false)
	if args.get(ARG_LIGHT, "1") == "0":
		_disable_light.call_deferred()


func _disable_light() -> void:
	var fx := get_tree().get_first_node_in_group(VisualFx.GROUP) as VisualFx
	if fx != null:
		fx.player_light.enabled = false


func _user_args() -> Dictionary:
	var out: Dictionary = {}
	for arg: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = arg.split("=", true, 1)
		if parts.size() == 2:
			out[parts[0]] = parts[1]
	return out


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == RELEASE_KEY:
		_near.set_physics_process(true)
		_far.set_physics_process(true)


func run_checks() -> void:
	ToonStyle.override_enabled = -1
	await wait_physics_frames(SETTLE_FRAMES)
	_fx = get_tree().get_first_node_in_group(VisualFx.GROUP) as VisualFx
	check(_fx != null and _fx.player_light != null, "VisualFx carries a PlayerLight")
	if _fx == null or _fx.player_light == null:
		return
	check(ToonStyle.enabled(), "data/fx.json turns the cel look on")
	_check_player_light()
	_check_close_monster()
	_check_player_model()
	_check_point_cloud()
	await _check_flicker()
	_check_toggle()
	await _check_death()


func _check_player_light() -> void:
	var m: LitMoment = _fx.player_light.moment
	check(m != null and m.kind == KIND, "a lit moment of kind 'player' follows the player")
	if m == null:
		return
	var radius: float = Data.num("fx", "lit.player.radius_m")
	var height: float = Data.num("fx", "lit.player.height_m")
	check(radius >= 1.5 and radius <= 2.5, "the close light reaches only %.1f m (1.5 to 2.5)" % radius)
	check(is_equal_approx(m.radius, radius), "the moment's reveal radius is lit.player.radius_m")
	check(absf(m.global_position.y - (_player.global_position.y + height)) < HEIGHT_TOLERANCE_M
		and Vector2(m.global_position.x, m.global_position.z).distance_to(Vector2(_player.global_position.x, _player.global_position.z)) < HEIGHT_TOLERANCE_M,
		"the light sits %.1f m above the player's feet" % height)
	check(m.light.light_energy > 0.0 and m.light.omni_range < radius * 1.5, "its real light is on and short (%.2f m)" % m.light.omni_range)
	var floor_copies: int = 0
	for c: MeshInstance3D in m.copies:
		if c.top_level:
			floor_copies += 1
	check(floor_copies > 0, "it shows the room at the player's feet (%d lit copies)" % floor_copies)
	for c: MeshInstance3D in m.copies:
		if c.layers != LAYER_SEEN:
			check(false, "every lit copy is on the seen layer only")
			return


func _check_close_monster() -> void:
	var m: LitMoment = _fx.player_light.moment
	var near_copy: MeshInstance3D = _first_copy_under(_near)
	check(near_copy != null, "the Drifter 1.4 m away is shown as a lit model")
	var far_part: float = INF
	for node: Node in _far.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.layers == LAYER_UNSEEN and mi.is_visible_in_tree():
			far_part = minf(far_part, mi.global_position.distance_to(m.global_position))
	check(m != null and far_part > m.radius, "the Drifter 6 m away stays in the dark (nearest part %.1f m, light reaches %.1f m)" % [far_part, m.radius])
	if near_copy == null:
		return
	var mat := near_copy.material_override as ShaderMaterial
	check(mat != null and mat.shader == ToonStyle.TOON_SHADER, "its copy is drawn with the toon shader")
	check(mat != null and mat.next_pass is ShaderMaterial and (mat.next_pass as ShaderMaterial).shader == ToonStyle.LIT_OUTLINE_SHADER,
		"and has an ink outline pass")
	check(mat != null and mat.get_shader_parameter(&"use_source") == true and float(mat.get_shader_parameter(&"flesh")) > 0.5,
		"it is flesh that keeps some of the model's own paint")
	check(mat != null and is_equal_approx(float(mat.get_shader_parameter(&"toon_bands")), Data.num("fx", "toon.bands")),
		"the bands come from data/fx.json")
	var stand_in: MeshInstance3D = near_copy.get_parent() as MeshInstance3D
	check(stand_in != null and stand_in.layers == LAYER_UNSEEN, "the model part itself stays on the unseen layer")
	check(m != null and m.copies.has(near_copy), "the copy belongs to the player's light")


func _first_copy_under(enemy: Node) -> MeshInstance3D:
	for node: Node in enemy.find_children("LitCopy", "MeshInstance3D", true, false):
		# The hidden capsule stand-in gets a copy too, which is never drawn: look at the model's.
		if not node.is_queued_for_deletion() and (node.get_parent() as Node3D).is_visible_in_tree():
			return node as MeshInstance3D
	return null


func _check_player_model() -> void:
	var avatar: PlayerAvatar = _player.find_child("Avatar", true, false) as PlayerAvatar
	check(avatar != null and avatar.rig != null, "the player has a model")
	if avatar == null or avatar.rig == null:
		return
	var total: int = 0
	var toon: int = 0
	for mi: MeshInstance3D in avatar.rig.meshes():
		for i: int in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as BaseMaterial3D
			if mat == null or mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			total += 1
			if ToonStyle.is_toon(mat) and mat.diffuse_mode == BaseMaterial3D.DIFFUSE_TOON and mat.next_pass == ToonStyle.model_outline():
				toon += 1
	check(total > 0 and toon == total, "every lit material of the player's model is cel-shaded with an outline (%d of %d)" % [toon, total])


func _check_point_cloud() -> void:
	var cloud := get_tree().get_first_node_in_group(&"point_cloud") as GeometryInstance3D
	check(cloud != null and not (cloud.material_override is ShaderMaterial and (cloud.material_override as ShaderMaterial).shader == ToonStyle.TOON_SHADER),
		"the point cloud keeps its own shader")


func _check_flicker() -> void:
	var m: LitMoment = _fx.player_light.moment
	if m == null:
		return
	var lo: float = INF
	var hi: float = 0.0
	for i: int in FLICKER_FRAMES:
		await get_tree().process_frame
		lo = minf(lo, m.light.light_energy)
		hi = maxf(hi, m.light.light_energy)
	check(hi > lo and lo > 0.0, "the light flickers but never goes fully out (%.2f to %.2f)" % [lo, hi])


func _check_toggle() -> void:
	ToonStyle.override_enabled = 0
	var off := LitMoment.new()
	off.setup(_fx.lit, KIND, 2.0, null)
	var mat := off._env_material
	check(mat.shader == LitMoment.REVEAL_SHADER and mat.next_pass == null, "toon off: lit copies use the smooth shader, no outline")
	var fresh := StandardMaterial3D.new()
	check(not ToonStyle.toonify(fresh) and fresh.diffuse_mode == BaseMaterial3D.DIFFUSE_BURLEY, "toon off: model materials are left alone")
	off.free()
	ToonStyle.override_enabled = -1
	var on := StandardMaterial3D.new()
	check(ToonStyle.toonify(on) and on.diffuse_mode == BaseMaterial3D.DIFFUSE_TOON and not ToonStyle.toonify(on), "toon on: a material is done once")


func _check_death() -> void:
	var m: LitMoment = _fx.player_light.moment
	_player.take_damage(_player.health + 1.0, _player.global_position)
	await wait_physics_frames(DEATH_FRAMES)
	check(_player.dead, "the player died")
	check(m == null or not is_instance_valid(m) or m.is_queued_for_deletion(), "the close light fades out when the player dies")
