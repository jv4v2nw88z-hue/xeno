class_name LitMoment
extends Node3D
## One lit moment (docs/08-art-audio.md, "Lit layer"): a real OmniLight3D, an optional glowing
## core, and lit copies of the unseen stand-in meshes in its reach, drawn with
## shaders/lit_reveal.gdshader and cut off at the light's radius. The stand-ins stay on render
## layer 2; only the copies are drawn (layer 1), so the rule "nothing black covers the grid" holds.
## Made and refreshed by LitLayer; tuning in data/fx.json lit.<kind>.
##
## Lifetime: refresh() turns it full on (after fade_in_s) and holds it for hold_s; with nothing
## new it fades out over fade_out_s and frees itself. While `follow` is alive the light moves with
## it (raised by follow_offset), and the copies are rebuilt once it has moved rebuild_move_m.
##
## Cel look (data/fx.json toon.enabled, ToonStyle): copies use the banded toon shader and, by kind,
## an ink outline pass; an enemy's copy keeps some of its model's own paint (toon.enemy_model_color_mix).
## A kind may also drop out now and then (dropout_chance_per_s, dropout_s, dropout_level), like a
## failing bulb.

const DATA_FILE: String = "fx"
const REVEAL_SHADER: Shader = preload("res://shaders/lit_reveal.gdshader")
const SEEN_LAYER_BIT: int = 1
## The light reaches a little past the reveal edge, so the edge is lit, not cut on a lit wall.
const LIGHT_RANGE_PAD: float = 1.15
## Enemies walking into the light get their copy this often.
const DYNAMIC_REFRESH_S: float = 0.2
const CORE_BRIGHTNESS: float = 6.0
const DROPOUT_CHANCE_KEY: String = "dropout_chance_per_s"

var kind: String = ""
var radius: float = 8.0
var follow: Node3D = null
## Added to the followed node's position (the player's light sits above its feet).
var follow_offset: Vector3 = Vector3.ZERO
var light: OmniLight3D
## 0..1, how far the light is on.
var strength: float = 0.0
## Scales the light's energy (the admin menu's PLAYER LIGHT slider; 1 = as tuned).
var energy_mult: float = 1.0
## Lit copies alive now (tests).
var copies: Array[MeshInstance3D] = []
var builds: int = 0

var layer: LitLayer
var _energy: float
var _color: Color
var _hold_s: float
var _fade_in_s: float
var _fade_out_s: float
var _flicker: float
var _flicker_hz: float
var _reveal: bool
var _shadows: bool
var _dropout_chance: float = 0.0
var _dropout_s: float = 0.0
var _dropout_level: float = 1.0
var _dropout_left: float = 0.0
var _rng := RandomNumberGenerator.new()
var _toon: bool = false
var _edge_dither_m: float
var _hold_left: float = 0.0
var _rising: bool = true
var _clock: float = 0.0
var _built_at: Vector3 = Vector3.INF
var _dynamic_left: float = 0.0
var _env_material: ShaderMaterial
var _flesh_material: ShaderMaterial
var _source_materials: Dictionary = {}
## Meshes that already have a copy (instance id -> copy).
var _copied: Dictionary = {}
var _core: MeshInstance3D


func setup(p_layer: LitLayer, p_kind: String, p_radius: float, p_follow: Node3D) -> void:
	layer = p_layer
	kind = p_kind
	radius = p_radius
	follow = p_follow
	var key: String = "lit." + kind + "."
	_energy = Data.num(DATA_FILE, key + "energy")
	_color = Data.color(DATA_FILE, key + "color")
	_hold_s = Data.num(DATA_FILE, key + "hold_s")
	_fade_in_s = Data.num(DATA_FILE, key + "fade_in_s")
	_fade_out_s = Data.num(DATA_FILE, key + "fade_out_s")
	_flicker = Data.num(DATA_FILE, key + "flicker")
	_flicker_hz = Data.num(DATA_FILE, key + "flicker_hz")
	_reveal = Data.flag(DATA_FILE, key + "reveal")
	_shadows = Data.flag(DATA_FILE, key + "shadows")
	if Data.has_value(DATA_FILE, key + DROPOUT_CHANCE_KEY):
		_dropout_chance = Data.num(DATA_FILE, key + DROPOUT_CHANCE_KEY)
		_dropout_s = Data.num(DATA_FILE, key + "dropout_s")
		_dropout_level = Data.num(DATA_FILE, key + "dropout_level")
	_rng.randomize()
	_toon = ToonStyle.enabled()
	# A kind may have its own reveal edge (the small player light needs a tight one).
	_edge_dither_m = Data.num(DATA_FILE, key + "edge_dither_m") if Data.has_value(DATA_FILE, key + "edge_dither_m") else Data.num(DATA_FILE, "lit.edge_dither_m")
	var core_size: float = Data.num(DATA_FILE, key + "core_size_m")
	light = OmniLight3D.new()
	light.name = "Light"
	light.light_color = _color
	light.omni_range = radius * LIGHT_RANGE_PAD
	light.shadow_enabled = _shadows
	light.light_energy = 0.0
	add_child(light)
	if core_size > 0.0:
		_core = _make_core(core_size)
		add_child(_core)
	_env_material = _make_material(false, ToonStyle.KIND_ENV)
	_flesh_material = _make_material(true, ToonStyle.KIND_FLESH)
	_hold_left = _hold_s


## Turns the light full on again (a new shot, the flare's next ring) at `pos`.
func refresh(pos: Vector3) -> void:
	global_position = pos
	_hold_left = _hold_s
	_rising = true
	if _fade_in_s <= 0.0:
		strength = 1.0


## The material its copies of plain walls and floors use (PlayerLight's floor patch).
func floor_material() -> ShaderMaterial:
	return _env_material


func is_fading() -> bool:
	return not _rising and _hold_left <= 0.0


func _process(delta: float) -> void:
	_clock += delta
	if follow != null and is_instance_valid(follow):
		global_position = follow.global_position + follow_offset
	elif follow != null:
		# The flare burnt out or the emitter is gone: let the light die.
		follow = null
		_hold_left = 0.0
		_rising = false
	if _rising:
		strength = 1.0 if _fade_in_s <= 0.0 else minf(strength + delta / _fade_in_s, 1.0)
		if strength >= 1.0:
			_rising = false
	elif _hold_left > 0.0:
		_hold_left -= delta
	else:
		strength = 0.0 if _fade_out_s <= 0.0 else maxf(strength - delta / _fade_out_s, 0.0)
		if strength <= 0.0:
			queue_free()
			return
	var wobble: float = 1.0
	if _flicker > 0.0:
		var t: float = _clock * _flicker_hz
		wobble = 1.0 - _flicker * (0.5 + 0.25 * sin(t * TAU) + 0.25 * sin(t * 2.3 * TAU + 1.7))
	if _dropout_chance > 0.0:
		if _dropout_left > 0.0:
			_dropout_left -= delta
			wobble *= _dropout_level
		elif _rng.randf() < _dropout_chance * delta:
			_dropout_left = _dropout_s
	light.light_energy = _energy * energy_mult * strength * wobble
	if _core != null:
		_core.visible = strength > 0.0
	if _reveal:
		if global_position.distance_to(_built_at) > layer.rebuild_move_m:
			_build()
		_dynamic_left -= delta
		if _dynamic_left <= 0.0:
			_dynamic_left = DYNAMIC_REFRESH_S
			_add_dynamic()
		_update_materials(wobble)


func _update_materials(wobble: float) -> void:
	var reach: float = clampf(strength * (0.85 + 0.15 * wobble), 0.0, 1.0)
	for mat: ShaderMaterial in _all_materials():
		mat.set_shader_parameter(&"light_pos", global_position)
		mat.set_shader_parameter(&"strength", reach)
		var outline := mat.next_pass as ShaderMaterial
		if outline != null:
			outline.set_shader_parameter(&"light_pos", global_position)
			outline.set_shader_parameter(&"strength", reach)


func _all_materials() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = [_env_material, _flesh_material]
	for mat: ShaderMaterial in _source_materials.values():
		out.append(mat)
	return out


## Drops the static copies and copies what is in reach now.
func _build() -> void:
	builds += 1
	_built_at = global_position
	for id: int in _copied.keys():
		var copy_v: Variant = _copied[id]
		if is_instance_valid(copy_v) and (copy_v as MeshInstance3D).top_level:
			(copy_v as MeshInstance3D).queue_free()
			_copied.erase(id)
	var reach: float = radius + layer.reveal_margin_m
	for mi: MeshInstance3D in layer.static_meshes_near(global_position, reach):
		if copies.size() >= layer.max_reveal_meshes:
			break
		_copy(mi, false)
	_add_dynamic()
	_prune()


func _add_dynamic() -> void:
	var reach: float = radius + layer.reveal_margin_m
	for entry: Array in layer.dynamic_meshes_near(global_position, reach):
		var mi: MeshInstance3D = entry[0]
		if _copied.has(mi.get_instance_id()) or copies.size() >= layer.max_reveal_meshes:
			continue
		_copy(mi, entry[1])
	_prune()


func _prune() -> void:
	var alive: Array[MeshInstance3D] = []
	for id: int in _copied.keys():
		var copy_v: Variant = _copied[id]
		if is_instance_valid(copy_v) and not (copy_v as MeshInstance3D).is_queued_for_deletion():
			alive.append(copy_v as MeshInstance3D)
		else:
			_copied.erase(id)
	copies = alive


## A lit copy of `mi`. Static ones live under this moment (top level, at the original's place);
## moving ones (enemies) are children of the original, so they move and animate with it.
func _copy(mi: MeshInstance3D, flesh: bool) -> void:
	if mi.mesh == null:
		return
	var copy := MeshInstance3D.new()
	copy.name = "LitCopy"
	copy.mesh = mi.mesh
	copy.layers = SEEN_LAYER_BIT
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	copy.material_override = _material_for(mi, flesh)
	if flesh:
		mi.add_child(copy)
		if mi.skin != null:
			copy.skin = mi.skin
			if not mi.skeleton.is_empty():
				copy.skeleton = NodePath("../" + String(mi.skeleton))
		copy.tree_exiting.connect(_on_copy_gone.bind(mi.get_instance_id()))
	else:
		copy.top_level = true
		add_child(copy)
		copy.global_transform = mi.global_transform
	_copied[mi.get_instance_id()] = copy
	copies.append(copy)


func _on_copy_gone(id: int) -> void:
	_copied.erase(id)


func _material_for(mi: MeshInstance3D, flesh: bool) -> ShaderMaterial:
	var source := mi.get_active_material(0) as StandardMaterial3D
	if flesh:
		# The cel look keeps some of the enemy model's own paint; else one dark flesh for all.
		if not _toon or source == null or LitLayer.is_stand_in_material(source):
			return _flesh_material
	elif source == null or LitLayer.is_stand_in_material(source):
		return _env_material
	var id: int = source.get_instance_id()
	if not _source_materials.has(id):
		var mat: ShaderMaterial = _make_material(flesh, ToonStyle.KIND_FLESH if flesh else ToonStyle.KIND_PROPS)
		mat.set_shader_parameter(&"use_source", true)
		mat.set_shader_parameter(&"src_color", source.albedo_color)
		if source.albedo_texture != null:
			mat.set_shader_parameter(&"source_tex", source.albedo_texture)
			mat.set_shader_parameter(&"has_source_tex", true)
		_source_materials[id] = mat
	return _source_materials[id]


func _make_material(flesh: bool, outline_kind: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = ToonStyle.lit_shader() if _toon else REVEAL_SHADER
	mat.set_shader_parameter(&"radius", radius)
	mat.set_shader_parameter(&"strength", 0.0)
	mat.set_shader_parameter(&"edge_dither_m", _edge_dither_m)
	mat.set_shader_parameter(&"wall_color", Data.color(DATA_FILE, "lit.wall_color"))
	mat.set_shader_parameter(&"floor_color", Data.color(DATA_FILE, "lit.floor_color"))
	mat.set_shader_parameter(&"rust_color", Data.color(DATA_FILE, "lit.rust_color"))
	mat.set_shader_parameter(&"plate_scale", Data.num(DATA_FILE, "lit.plate_scale"))
	mat.set_shader_parameter(&"grime_scale", Data.num(DATA_FILE, "lit.grime_scale"))
	mat.set_shader_parameter(&"flesh_color", Data.color(DATA_FILE, "lit.enemy_color"))
	mat.set_shader_parameter(&"flesh_specular", Data.num(DATA_FILE, "lit.enemy_specular"))
	mat.set_shader_parameter(&"flesh", 1.0 if flesh else 0.0)
	if _toon:
		ToonStyle.configure_lit(mat)
		if ToonStyle.outlines(outline_kind):
			mat.next_pass = ToonStyle.lit_outline(radius, _edge_dither_m)
	return mat


func _make_core(size: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = _color * CORE_BRIGHTNESS
	mat.disable_fog = true
	quad.material = mat
	var core := MeshInstance3D.new()
	core.name = "Core"
	core.mesh = quad
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return core
