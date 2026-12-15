class_name PostFx
extends CanvasLayer
## The full-screen look pass (shaders/post_fx.gdshader): colour grade, vignette, grain, scanlines,
## a chromatic split, a red edge and a band glitch. It sits on a CanvasLayer under the HUD
## (data/fx.json post.canvas_layer, below the HUD's layer 1), so the HUD stays crisp.
## A hit (Events.player_damaged) spikes the split, the red edge and the glitch for post.hit_s; an
## EMP (Events.emp_fired) glitches the screen; below post.low_health_fraction of the player's
## health the edge pulses red and the colour drains. Added by VisualFx.
## The player's settings scale it (Settings.current, re-read on Events.settings_applied): FILM GRAIN
## multiplies the grain, scanlines and flicker; SCREEN EFFECTS the chromatic split and the glitch.

const DATA_FILE: String = "fx"
const SHADER: Shader = preload("res://shaders/post_fx.gdshader")
## Uniforms set straight from data/fx.json "post" (number keys).
const NUMBER_UNIFORMS: PackedStringArray = [
	"vignette_strength", "vignette_radius", "vignette_softness", "grain_amount", "grain_size_px",
	"scanline_amount", "scanline_period_px", "scanline_roll_speed", "flicker_amount", "flicker_hz",
	"chroma_base_px", "chroma_hit_px", "gamma", "saturation", "contrast", "hit_edge_alpha",
	"glitch_bands", "low_health_pulse_hz", "low_health_edge_alpha", "low_health_desaturate",
]
const COLOR_UNIFORMS: PackedStringArray = ["hit_color"]
## Colour keys passed as vec3.
const VEC3_UNIFORMS: PackedStringArray = ["lift", "gain"]
## Uniforms the FILM GRAIN setting scales, and the ones SCREEN EFFECTS scales (with the glitch).
const GRAIN_UNIFORMS: PackedStringArray = ["grain_amount", "scanline_amount", "flicker_amount"]
const EFFECT_UNIFORMS: PackedStringArray = ["chroma_base_px", "chroma_hit_px"]

## 1 just after a hit, falling to 0 over hit_s (tests read it).
var hit: float = 0.0
var glitch: float = 0.0
var low_health: float = 0.0
var hits_seen: int = 0

var rect: ColorRect
var material: ShaderMaterial

var _hit_s: float
var _hit_glitch: float
var _emp_glitch: float
var _emp_s: float
var _emp_left: float = 0.0
var _low_fraction: float
var _clock: float = 0.0
## The SCREEN EFFECTS setting (0..1), applied to the glitch.
var _effects_scale: float = 1.0


func _ready() -> void:
	layer = Data.integer(DATA_FILE, "post.canvas_layer")
	_hit_s = Data.num(DATA_FILE, "post.hit_s")
	_hit_glitch = Data.num(DATA_FILE, "post.hit_glitch")
	_emp_glitch = Data.num(DATA_FILE, "post.emp_glitch")
	_emp_s = Data.num(DATA_FILE, "post.emp_s")
	_low_fraction = Data.num(DATA_FILE, "post.low_health_fraction")
	material = ShaderMaterial.new()
	material.shader = SHADER
	for key: String in NUMBER_UNIFORMS:
		material.set_shader_parameter(StringName(key), Data.num(DATA_FILE, "post." + key))
	for key: String in COLOR_UNIFORMS:
		material.set_shader_parameter(StringName(key), Data.color(DATA_FILE, "post." + key))
	for key: String in VEC3_UNIFORMS:
		var c: Color = Data.color(DATA_FILE, "post." + key)
		material.set_shader_parameter(StringName(key), Vector3(c.r, c.g, c.b))
	material.set_shader_parameter(&"glitch_px", Data.num(DATA_FILE, "post.hit_glitch_px"))
	rect = ColorRect.new()
	rect.name = "PostRect"
	rect.material = material
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(rect)
	Events.player_damaged.connect(_on_player_damaged)
	Events.emp_fired.connect(_on_emp_fired)
	Events.settings_applied.connect(apply_settings)
	apply_settings()
	# Keeps running under the pause menu, so the look doesn't freeze half-glitched.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	_clock += delta
	hit = maxf(hit - delta / maxf(_hit_s, 0.001), 0.0)
	_emp_left = maxf(_emp_left - delta, 0.0)
	var emp: float = _emp_left / maxf(_emp_s, 0.001)
	glitch = maxf(hit * _hit_glitch, emp * _emp_glitch) * _effects_scale
	low_health = _low_health_amount()
	material.set_shader_parameter(&"time", _clock)
	material.set_shader_parameter(&"hit", hit)
	material.set_shader_parameter(&"glitch", glitch)
	material.set_shader_parameter(&"low_health", low_health)


## Scales the grain and the screen effects by the player's settings (Settings.current).
func apply_settings() -> void:
	var grain: float = Settings.num(PauseSettings.FILM_GRAIN_KEY)
	_effects_scale = Settings.num(PauseSettings.SCREEN_EFFECTS_KEY)
	for key: String in GRAIN_UNIFORMS:
		material.set_shader_parameter(StringName(key), Data.num(DATA_FILE, "post." + key) * grain)
	for key: String in EFFECT_UNIFORMS:
		material.set_shader_parameter(StringName(key), Data.num(DATA_FILE, "post." + key) * _effects_scale)


func _low_health_amount() -> float:
	var player := get_tree().get_first_node_in_group(Player.GROUP) as Player
	if player == null or player.max_health <= 0.0 or _low_fraction <= 0.0:
		return 0.0
	var fraction: float = player.health / player.max_health
	if player.health <= 0.0:
		return 0.0
	return clampf(1.0 - fraction / _low_fraction, 0.0, 1.0)


func _on_player_damaged(_amount: float, _health: float, _source: Vector3) -> void:
	hits_seen += 1
	hit = 1.0


func _on_emp_fired(_origin: Vector3, _radius: float, _killed: int) -> void:
	_emp_left = _emp_s
