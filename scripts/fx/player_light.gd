class_name PlayerLight
extends Node
## The player's close light (docs/08-art-audio.md, "The player's close light"): a small, warm,
## flickering pool of real light that follows the player, so the floor at their feet and anything
## that gets within arm's reach shows as a lit, cel-shaded model. It is a LitMoment of kind
## "player" (data/fx.json lit.player), kept on while the player is alive and fading out when they
## die. It makes no noise and enemies don't see it (docs/open-questions.md). Added by VisualFx.
## Floors are the sensor grid, with no stand-in to copy, so the light brings its own patch of
## floor (FloorPool, lit.player.floor_pool): a flat plane at the player's feet drawn with the
## moment's floor material, so it shows only inside the light's reach.

const DATA_FILE: String = "fx"
const KIND: String = "player"
const KEY: String = "lit.player."
const SEEN_LAYER_BIT: int = 1
## The floor patch sits this far above the grid, so the two never fight.
const POOL_LIFT_M: float = 0.02

var enabled: bool = true
## The live moment (null while there is no living player).
var moment: LitMoment = null
var lit_layer: LitLayer = null
## The patch of lit floor under the player (a child of the moment), or null.
var floor_pool: MeshInstance3D = null

var _radius: float
var _offset: Vector3
var _pool: bool


func _ready() -> void:
	enabled = Data.flag(DATA_FILE, KEY + "enabled")
	_radius = Data.num(DATA_FILE, KEY + "radius_m")
	_offset = Vector3.UP * Data.num(DATA_FILE, KEY + "height_m")
	_pool = Data.flag(DATA_FILE, KEY + "floor_pool")


func _process(_delta: float) -> void:
	if not enabled or lit_layer == null:
		return
	var player := get_tree().get_first_node_in_group(Player.GROUP) as Player
	if player == null or player.dead:
		# The moment's hold runs out and it fades by itself.
		moment = null
		return
	var m: LitMoment = lit_layer.light(player, KIND, player.global_position + _offset, _radius, player)
	m.follow_offset = _offset
	if m != moment:
		moment = m
		floor_pool = _make_pool(m) if _pool else null


func _make_pool(m: LitMoment) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(_radius, _radius) * 2.0
	var pool := MeshInstance3D.new()
	pool.name = "FloorPool"
	pool.mesh = plane
	pool.layers = SEEN_LAYER_BIT
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.material_override = m.floor_material()
	pool.position = -_offset + Vector3.UP * POOL_LIFT_M
	m.add_child(pool)
	return pool
