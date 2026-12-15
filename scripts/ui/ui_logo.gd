class_name UiLogo
extends TextureRect
## The glitchy XENO wordmark (assets/ui/logo.svg) with its scan, glow, green chromatic split, scan
## rows and tears (shaders/ui_logo_scan.gdshader). Used by the title screen and the hub. Uniforms:
## data/title.json "logo"; colours: the theme (text, text_bright, slime, slime_dark), re-read when the
## sensor palette changes.

const LOGO_PATH: String = "res://assets/ui/logo.svg"
const SHADER_PATH: String = "res://shaders/ui_logo_scan.gdshader"
const TITLE_FILE: String = "title"
const SECTION: String = "logo"
## Keys such as "_doc" are notes, not uniforms.
const PRIVATE_KEY_PREFIX: String = "_"

var shader_material: ShaderMaterial


## A logo `width_px` wide; its height keeps the SVG's aspect.
func _init(width_px: float = 0.0) -> void:
	name = "Logo"
	texture = load(LOGO_PATH) as Texture2D
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var aspect: float = float(texture.get_height()) / float(texture.get_width()) if texture != null else 0.0
	custom_minimum_size = Vector2(width_px, width_px * aspect)
	shader_material = ShaderMaterial.new()
	shader_material.shader = load(SHADER_PATH) as Shader
	for entry: Variant in Data.section(TITLE_FILE, SECTION).keys():
		var key: String = str(entry)
		if not key.begins_with(PRIVATE_KEY_PREFIX):
			shader_material.set_shader_parameter(StringName(key), Data.num(TITLE_FILE, SECTION + "." + key))
	material = shader_material
	apply_colors()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and shader_material != null:
		apply_colors()


func apply_colors() -> void:
	shader_material.set_shader_parameter(&"tint", UiTheme.color("text"))
	shader_material.set_shader_parameter(&"band_color", UiTheme.color("text_bright"))
	shader_material.set_shader_parameter(&"glow_color", UiTheme.color("slime"))
	shader_material.set_shader_parameter(&"ghost_color", UiTheme.color("slime_dark"))
