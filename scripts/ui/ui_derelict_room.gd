class_name UiDerelictRoom
extends ColorRect
## The derelict control room behind the hub and the title (shaders/ui_derelict_room.gdshader): rusted
## wall panels, ceiling pipes, sagging cables, old CRT monitors glowing green, a dark floor and a
## vignette, with falling code (UiCodeRain) over it. Fills its parent, ignores the mouse. Tuning:
## data/ui.json grunge.room; colours follow the theme, so the sensor palettes recolour it.

const DATA_FILE: String = "ui"
const SECTION: String = "grunge.room."
const SHADER_PATH: String = "res://shaders/ui_derelict_room.gdshader"
## The shader's monitor array size.
const MAX_MONITORS: int = 8
const COLOR_UNIFORMS: Dictionary = {
	&"steel": "steel", &"steel_dark": "steel_dark", &"rust": "rust", &"rust_dark": "rust_dark",
	&"crt": "crt", &"crt_bezel": "crt_bezel", &"slime": "slime",
}

static var _shader: Shader

var material_ref: ShaderMaterial
var rain: UiCodeRain


func _init() -> void:
	name = "DerelictRoom"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.BLACK
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	material_ref = ShaderMaterial.new()
	material_ref.shader = _shader
	var monitors: Array = Data.list(DATA_FILE, SECTION + "monitors")
	var packed: Array[Vector4] = []
	for entry: Variant in monitors.slice(0, MAX_MONITORS):
		var m: Array = entry as Array
		packed.append(Vector4(float(m[0]), float(m[1]), float(m[2]), float(m[3])))
	while packed.size() < MAX_MONITORS:
		packed.append(Vector4.ZERO)
	material_ref.set_shader_parameter(&"monitors", packed)
	material_ref.set_shader_parameter(&"monitor_count", mini(monitors.size(), MAX_MONITORS))
	for key: String in ["crt_flicker", "cable_count", "vignette"]:
		material_ref.set_shader_parameter(StringName(key), Data.num(DATA_FILE, SECTION + key))
	material = material_ref
	rain = UiCodeRain.new(Data.num(DATA_FILE, SECTION + "rain_alpha"))
	add_child(rain)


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
	for uniform: StringName in COLOR_UNIFORMS:
		material_ref.set_shader_parameter(uniform, UiTheme.color(COLOR_UNIFORMS[uniform]))
