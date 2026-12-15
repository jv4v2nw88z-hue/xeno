class_name UiCodeRain
extends ColorRect
## Falling code behind the menus (shaders/ui_code_rain.gdshader): the Matrix half of the menu look.
## Fills its parent and ignores the mouse; one draw call. `strength` scales the brightest glyph's
## alpha (data/ui.json grunge.code_rain.alpha for the hub and title, backdrop_rain_alpha over a
## dimmed game). Colours follow the theme ("code", head "text_bright").

const DATA_FILE: String = "ui"
const SECTION: String = "grunge.code_rain."
const SHADER_PATH: String = "res://shaders/ui_code_rain.gdshader"
const PAIR_KEYS: PackedStringArray = ["cell_px", "speed_cells_s"]
const NUMBER_KEYS: PackedStringArray = ["trail_cells", "change_hz", "active"]

static var _shader: Shader

## Alpha of the brightest glyph (0..1).
@export var strength: float = 0.5

var material_ref: ShaderMaterial


func _init(alpha: float = -1.0) -> void:
	name = "CodeRain"
	if alpha >= 0.0:
		strength = alpha
	else:
		strength = Data.num(DATA_FILE, SECTION + "alpha")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.WHITE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	material_ref = ShaderMaterial.new()
	material_ref.shader = _shader
	for key: String in PAIR_KEYS:
		var pair: PackedFloat32Array = Data.floats(DATA_FILE, SECTION + key)
		material_ref.set_shader_parameter(StringName(key), Vector2(pair[0], pair[1]))
	for key: String in NUMBER_KEYS:
		material_ref.set_shader_parameter(StringName(key), Data.num(DATA_FILE, SECTION + key))
	material_ref.set_shader_parameter(&"alpha", strength)
	material = material_ref


func _ready() -> void:
	resized.connect(_on_resized)
	_apply_colors()
	_on_resized()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_apply_colors()


func _on_resized() -> void:
	material_ref.set_shader_parameter(&"rect_px", size)


func _apply_colors() -> void:
	material_ref.set_shader_parameter(&"code_color", UiTheme.color("code"))
	material_ref.set_shader_parameter(&"head_color", UiTheme.color("text_bright"))
