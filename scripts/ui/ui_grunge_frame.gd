class_name UiGrungeFrame
extends UiBrackets
## The rusted metal frame over a menu panel, with slime dripping from its top edge and
## hanging below its bottom edge (shaders/ui_grunge_frame.gdshader). It takes the place of the corner
## brackets on menu panels (UiTheme.panel), so it is a UiBrackets: it fills its parent the same way
## and draws nothing itself; a ColorRect child carries the shader, one draw call. The frame sits on
## the panel's outer edge, the drips run past its bottom edge by grunge.frame.bottom_drip_px.
## `style` is a data/ui.json "grunge" section: "frame" (menu panels), "plate" (slim plates: tab
## bars, hint strips; no drips), "settings" or "logo"; a style lists only what differs from "frame". Colours follow
## the theme, so the sensor palettes recolour it.

const DATA_FILE: String = "ui"
const SECTION: String = "grunge."
const SHADER_PATH: String = "res://shaders/ui_grunge_frame.gdshader"
const STYLE_FRAME: String = "frame"
const STYLE_PLATE: String = "plate"
## The title logo's older riveted frame (kept as approved; see data/ui.json grunge.logo).
const STYLE_LOGO: String = "logo"
## Keys of a grunge section that are not shader uniforms, or are pairs.
const PAIR_KEYS: PackedStringArray = ["drip_width_px", "code_cell_px", "code_speed"]
const PRIVATE_KEY_PREFIX: String = "_"
## Uniform -> data/ui.json colour key.
const COLOR_UNIFORMS: Dictionary = {
	&"steel": "steel", &"steel_dark": "steel_dark", &"rust": "rust", &"rust_dark": "rust_dark",
	&"lip_color": "border_bright", &"glass": "glass", &"slime": "slime", &"slime_dark": "slime_dark",
	&"code": "code",
}

static var _shader: Shader
static var _seed_counter: int = 0

## Which data/ui.json "grunge" section to draw with.
@export var style: String = STYLE_FRAME
## A data/ui.json colour key for the inner lip (border_bright; danger for a danger panel).
@export var lip_key: String = "border_bright"

var art: ColorRect
var material_ref: ShaderMaterial


func _ready() -> void:
	super._ready()
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	art = ColorRect.new()
	art.name = "Art"
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	material_ref = ShaderMaterial.new()
	material_ref.shader = _shader
	_seed_counter += 1
	material_ref.set_shader_parameter(&"seed", float(_seed_counter % 97))
	art.material = material_ref
	add_child(art, false, Node.INTERNAL_MODE_FRONT)
	_apply_style()
	_apply_colors()
	item_rect_changed.connect(_place)
	var parent := get_parent() as Control
	if parent != null:
		parent.resized.connect(_place)
	_place()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_apply_colors()
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_THEME_CHANGED:
		_place()


## How far the drips run below the panel (0 for plates).
func drip_px() -> float:
	return _num("bottom_drip_px") if _num("drip_chance") > 0.0 else 0.0


func _num(key: String) -> float:
	var own: String = SECTION + style + "." + key
	if Data.has_value(DATA_FILE, own):
		return Data.num(DATA_FILE, own)
	return Data.num(DATA_FILE, SECTION + STYLE_FRAME + "." + key)


func _apply_style() -> void:
	# The plate section lists only what differs from the frame, so read the frame first.
	for section: String in [STYLE_FRAME, style]:
		for entry: Variant in Data.section(DATA_FILE, SECTION + section).keys():
			var key: String = str(entry)
			if key.begins_with(PRIVATE_KEY_PREFIX):
				continue
			var path: String = SECTION + section + "." + key
			if PAIR_KEYS.has(key):
				var pair: PackedFloat32Array = Data.floats(DATA_FILE, path)
				material_ref.set_shader_parameter(StringName(key), Vector2(pair[0], pair[1]))
			else:
				material_ref.set_shader_parameter(StringName(key), Data.num(DATA_FILE, path))
	material_ref.set_shader_parameter(&"bottom_drip_px", drip_px())


func _apply_colors() -> void:
	if material_ref == null:
		return
	for uniform: StringName in COLOR_UNIFORMS:
		var key: String = COLOR_UNIFORMS[uniform]
		if uniform == &"lip_color":
			key = lip_key
		material_ref.set_shader_parameter(uniform, UiTheme.color(key))


## The art covers the parent's whole rectangle (not its padding) plus the hanging drips.
func _place() -> void:
	if art == null:
		return
	var frame: Rect2 = _frame()
	var extra: float = drip_px()
	art.position = frame.position
	art.size = frame.size + Vector2(0.0, extra)
	material_ref.set_shader_parameter(&"rect_px", art.size)


## Draws nothing itself (no brackets): the art child does it.
func _draw() -> void:
	pass
