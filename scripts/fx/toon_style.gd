class_name ToonStyle
extends RefCounted
## The cel-shaded look (docs/08-art-audio.md, "Cel-shaded lit layer"), switched by data/fx.json
## toon.enabled. Two halves:
##   - Lit copies (LitMoment): toon_material() builds the lit_reveal_toon material and its ink
##     outline pass (lit_outline) instead of the smooth lit_reveal one.
##   - Character, weapon and scanner models, which are always drawn lit (CharacterRig): toonify()
##     turns their own StandardMaterial3Ds to the engine's toon diffuse and specular, adds a rim and
##     puts a shared ink outline (toon_outline) as their next pass. It changes the materials in place,
##     so outfits and weapon skins (duplicates of them) keep the look and nothing else changes which
##     material a surface uses.
## The point cloud and its shaders are never touched.

const DATA_FILE: String = "fx"
const KEY: String = "toon."
const TOON_SHADER: Shader = preload("res://shaders/lit_reveal_toon.gdshader")
const SMOOTH_SHADER: Shader = preload("res://shaders/lit_reveal.gdshader")
const LIT_OUTLINE_SHADER: Shader = preload("res://shaders/lit_outline.gdshader")
const MODEL_OUTLINE_SHADER: Shader = preload("res://shaders/toon_outline.gdshader")
## Set on a material toonify() has done, so it is done once.
const DONE_META: StringName = &"xeno_toon"
## Kinds of lit copy, for which ones get an outline (toon.outline_<kind>).
const KIND_FLESH: String = "flesh"
const KIND_PROPS: String = "props"
const KIND_ENV: String = "env"
## -1: follow data/fx.json; 0 or 1: forced (tests, a future settings toggle).
static var override_enabled: int = -1

static var _model_outline: ShaderMaterial = null


static func enabled() -> bool:
	if override_enabled >= 0:
		return override_enabled == 1
	return Data.flag(DATA_FILE, KEY + "enabled")


## The shader a lit copy uses now.
static func lit_shader() -> Shader:
	return TOON_SHADER if enabled() else SMOOTH_SHADER


## Sets the toon uniforms on a lit_reveal_toon material (no-op when toon is off).
static func configure_lit(mat: ShaderMaterial) -> void:
	if not enabled():
		return
	mat.set_shader_parameter(&"toon_bands", Data.num(DATA_FILE, KEY + "bands"))
	mat.set_shader_parameter(&"toon_softness", Data.num(DATA_FILE, KEY + "softness"))
	mat.set_shader_parameter(&"toon_gain", Data.num(DATA_FILE, KEY + "gain"))
	mat.set_shader_parameter(&"rim_amount", Data.num(DATA_FILE, KEY + "rim_amount"))
	mat.set_shader_parameter(&"rim_width", Data.num(DATA_FILE, KEY + "rim_width"))
	mat.set_shader_parameter(&"rim_color", Data.color(DATA_FILE, KEY + "rim_color"))
	mat.set_shader_parameter(&"spec_size", Data.num(DATA_FILE, KEY + "spec_size"))
	mat.set_shader_parameter(&"spec_strength", Data.num(DATA_FILE, KEY + "spec_strength"))
	mat.set_shader_parameter(&"hatch_amount", Data.num(DATA_FILE, KEY + "hatch_amount"))
	mat.set_shader_parameter(&"hatch_scale", Data.num(DATA_FILE, KEY + "hatch_scale"))
	mat.set_shader_parameter(&"grunge_amount", Data.num(DATA_FILE, KEY + "grunge_amount"))
	mat.set_shader_parameter(&"grunge_scale", Data.num(DATA_FILE, KEY + "grunge_scale"))
	mat.set_shader_parameter(&"flesh_source_mix", Data.num(DATA_FILE, KEY + "enemy_model_color_mix"))


## Whether lit copies of `kind` (KIND_*) get an ink outline now.
static func outlines(kind: String) -> bool:
	return enabled() and Data.flag(DATA_FILE, KEY + "outline_" + kind)


## A fresh ink outline pass for lit copies (its cut-off uniforms are set by the caller each frame).
static func lit_outline(radius: float, edge_dither_m: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = LIT_OUTLINE_SHADER
	mat.set_shader_parameter(&"radius", radius)
	mat.set_shader_parameter(&"strength", 0.0)
	mat.set_shader_parameter(&"edge_dither_m", edge_dither_m)
	mat.set_shader_parameter(&"outline_width_m", Data.num(DATA_FILE, KEY + "outline_width_m"))
	mat.set_shader_parameter(&"ink_color", Data.color(DATA_FILE, KEY + "ink_color"))
	return mat


## The shared ink outline for character models.
static func model_outline() -> ShaderMaterial:
	if _model_outline == null:
		_model_outline = ShaderMaterial.new()
		_model_outline.shader = MODEL_OUTLINE_SHADER
		_model_outline.set_shader_parameter(&"outline_width_m", Data.num(DATA_FILE, KEY + "model_outline_width_m"))
		_model_outline.set_shader_parameter(&"ink_color", Data.color(DATA_FILE, KEY + "ink_color"))
	return _model_outline


## Gives one model material the cel look, in place. Returns true if it was changed now. Only
## lit, opaque StandardMaterial3Ds are touched: unshaded glows, lights and see-through glass keep
## their own look.
static func toonify(mat: Material) -> bool:
	var base := mat as BaseMaterial3D
	if base == null or not enabled() or base.has_meta(DONE_META):
		return false
	if base.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return false
	base.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	base.specular_mode = BaseMaterial3D.SPECULAR_TOON
	base.rim_enabled = true
	base.rim = Data.num(DATA_FILE, KEY + "model_rim")
	base.rim_tint = Data.num(DATA_FILE, KEY + "model_rim_tint")
	if base.next_pass == null:
		base.next_pass = model_outline()
	base.set_meta(DONE_META, true)
	return true


## toonify() on every material every surface of `meshes` draws with now (own and overrides).
## Returns how many were changed.
static func toonify_meshes(meshes: Array[MeshInstance3D]) -> int:
	var changed: int = 0
	if not enabled():
		return 0
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		for i: int in mi.mesh.get_surface_count():
			if toonify(mi.mesh.surface_get_material(i)):
				changed += 1
			if toonify(mi.get_surface_override_material(i)):
				changed += 1
	return changed


## Whether a model material has the cel look (tests).
static func is_toon(mat: Material) -> bool:
	return mat != null and mat.has_meta(DONE_META)
