class_name VisualFx
extends Node
## The game's final look on top of the sensor view (docs/08-art-audio.md), one node per scene:
##   - PostFx: the full-screen grade, vignette, grain, scanlines, hit split and glitch.
##   - LitLayer: lit moments (flares, Floodlight, safe room, gunfire) that show the real room.
##   - WaveFronts: a glowing ring at each scan's wave front.
##   - CombatFx: muzzle flashes, hit sparks, death bursts and death imprints.
##   - PlayerLight: the small flickering light around the player (data/fx.json lit.player).
## It also sets glow and fog on the floor's environment from data/fx.json "environment" (again on
## each floor_entered, in case the new floor brings its own). data/fx.json "enabled" off: nothing.
## Added by the first PointCloud in a scene; it changes no gameplay.

const GROUP: StringName = &"visual_fx"
const DATA_FILE: String = "fx"
const ENV_KEY: String = "environment."

var post: PostFx
var lit: LitLayer
var waves: WaveFronts
var combat: CombatFx
var player_light: PlayerLight
## Environments set up so far (tests).
var environments_applied: int = 0


func _init() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	post = PostFx.new()
	post.name = "PostFx"
	add_child(post)
	lit = LitLayer.new()
	lit.name = "LitLayer"
	add_child(lit)
	waves = WaveFronts.new()
	waves.name = "WaveFronts"
	add_child(waves)
	combat = CombatFx.new()
	combat.name = "CombatFx"
	combat.lit_layer = lit
	combat.wave_fronts = waves
	add_child(combat)
	player_light = PlayerLight.new()
	player_light.name = "PlayerLight"
	player_light.lit_layer = lit
	add_child(player_light)
	Events.floor_entered.connect(_on_floor_entered)
	apply_environment.call_deferred()


func _on_floor_entered(_floor_id: String) -> void:
	apply_environment()


## Glow and fog on the active world's environment. Returns it (null without one).
func apply_environment() -> Environment:
	var world: World3D = get_viewport().find_world_3d() if get_viewport() != null else null
	var env: Environment = world.environment if world != null else null
	if env == null:
		return null
	env.glow_enabled = Data.flag(DATA_FILE, ENV_KEY + "glow_enabled")
	env.glow_intensity = Data.num(DATA_FILE, ENV_KEY + "glow_intensity")
	env.glow_strength = Data.num(DATA_FILE, ENV_KEY + "glow_strength")
	env.glow_bloom = Data.num(DATA_FILE, ENV_KEY + "glow_bloom")
	env.glow_hdr_threshold = Data.num(DATA_FILE, ENV_KEY + "glow_hdr_threshold")
	env.glow_hdr_scale = Data.num(DATA_FILE, ENV_KEY + "glow_hdr_scale")
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var levels: PackedFloat32Array = Data.floats(DATA_FILE, ENV_KEY + "glow_levels")
	for i: int in levels.size():
		env.set_glow_level(i, levels[i])
	env.volumetric_fog_enabled = Data.flag(DATA_FILE, ENV_KEY + "volumetric_fog_enabled")
	env.volumetric_fog_density = Data.num(DATA_FILE, ENV_KEY + "volumetric_fog_density")
	env.volumetric_fog_albedo = Data.color(DATA_FILE, ENV_KEY + "volumetric_fog_albedo")
	env.volumetric_fog_length = Data.num(DATA_FILE, ENV_KEY + "volumetric_fog_length_m")
	env.volumetric_fog_anisotropy = Data.num(DATA_FILE, ENV_KEY + "volumetric_fog_anisotropy")
	env.volumetric_fog_emission = Color.BLACK
	env.fog_enabled = Data.flag(DATA_FILE, ENV_KEY + "fog_enabled")
	env.fog_light_color = Data.color(DATA_FILE, ENV_KEY + "fog_light_color")
	env.fog_density = Data.num(DATA_FILE, ENV_KEY + "fog_density")
	environments_applied += 1
	return env
