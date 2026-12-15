class_name InkPost
extends MeshInstance3D
## The comic ink pass for the menu backdrop (shaders/ink_post.gdshader): a quad that covers the
## whole screen of the camera it is put under, inking depth and normal edges and darkening grime
## and the corners. Needs Forward+ (the
## normal-roughness buffer); on other renderers available() is false and the hull outlines of
## ToonStyle draw the ink instead. Uniforms: data/lab.json ink.

const DATA_FILE: String = "lab"
const SHADER_PATH: String = "res://shaders/ink_post.gdshader"
const FORWARD_PLUS: String = "forward_plus"
## The quad must never be culled: its vertices are moved to the screen in the shader.
const CULL_MARGIN: float = 16384.0
## A quad 2 x 2 covers clip space from -1 to 1.
const QUAD_SIZE: Vector2 = Vector2(2.0, 2.0)
const PRIVATE_KEY_PREFIX: String = "_"
## Drawn after everything else in the transparent pass (the highest render priority).
const LAST: int = 127


func _init() -> void:
	name = "InkPost"
	var quad := QuadMesh.new()
	quad.size = QUAD_SIZE
	quad.flip_faces = true
	mesh = quad
	extra_cull_margin = CULL_MARGIN
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_PATH) as Shader
	for entry: Variant in Data.section(DATA_FILE, "ink").keys():
		var key: String = str(entry)
		if key.begins_with(PRIVATE_KEY_PREFIX):
			continue
		var path: String = "ink." + key
		var value: Variant = Data.section(DATA_FILE, "ink")[entry]
		if value is String:
			mat.set_shader_parameter(StringName(key), Data.color(DATA_FILE, path))
		else:
			mat.set_shader_parameter(StringName(key), Data.num(DATA_FILE, path))
	mat.render_priority = LAST
	material_override = mat


## Whether the ink pass can run on this renderer.
static func available() -> bool:
	return RenderingServer.get_current_rendering_method() == FORWARD_PLUS
