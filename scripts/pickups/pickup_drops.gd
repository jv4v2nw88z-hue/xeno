class_name PickupDrops
extends Node3D
## Where medkits, ammo and battery come from on a floor (docs/06-progression.md; drop rates were an
## open question, so every number in data/drops.json is a placeholder). A FloorLevel adds one of
## these as a child; it works under any Node3D level.
## It wakes when the run enters its floor (Events.floor_entered with its floor_id, or go_live()):
## - Spawn fill: each empty pickup_spawn marker of the floor gets a pickup with probability
##   spawn_fill.chance (a weighted pick from spawn_fill.weights). Markers that already hold a pickup
##   are left alone, so hand-placed pickups stay as they are.
## - Kill drops: each Events.enemy_killed on this floor (within half a floor height of it, so the
##   floor above or below during the descent doesn't count) drops a pickup where the enemy died
##   with probability kill_drops.chance.<enemy_type> (else .default). The medkit is likelier when
##   the player is hurt; after pity_kills dry kills the next one always drops; at most max_alive
##   kill drops lie on the floor at once. A drop draws its case once, like a pulse hit, so a kill
##   in the dark shows what it left behind.
## When the run enters another floor it goes quiet again.
## Heat (HeatRules): the spawn fill and kill-drop chances are scaled by the heat level's
## drop_chance_mult (1.0 at heat 0). The pity rule still guarantees a drop.
## Tuning: data/drops.json.

## A kill dropped `pickup` (tests, debug).
signal pickup_dropped(pickup: Pickup, enemy_type: StringName)

const DATA_FILE: String = "drops"
const PICKUP_SCENE: String = "res://scenes/pickups/%s.tscn"
const PICKUP_SPAWN_GROUP: StringName = &"pickup_spawn"
const DEFAULT_CHANCE_KEY: String = "default"
const MEDKIT_ID: String = "medkit"
## Kills further than this fraction of floor_height_m above or below the floor are another floor's.
const FLOOR_BAND_FRACTION: float = 0.5
const RUN_FILE: String = "run"
const FLOOR_HEIGHT_KEY: String = "floor_transition.floor_height_m"
## The heat modifier on drop chances (data/heat.json).
const HEAT_DROP_KEY: String = "drop_chance_mult"

## The floor this belongs to (FloorLevel.floor_id); "" wakes only on go_live().
@export var floor_id: String = ""

var enabled: bool
var fill_chance: float
var fill_weights: Dictionary = {}
var kill_chances: Dictionary = {}
var kill_weights: Dictionary = {}
var low_health_fraction: float
var low_health_medkit_mult: float
var pity_kills: int
var max_alive: int
## Rolls go through this, so a test can seed it.
var rng := RandomNumberGenerator.new()

var live: bool = false
## Counters, for tests and debugging.
var spawns_filled: int = 0
var kills_seen: int = 0
var drops_made: int = 0
## Kills in a row that dropped nothing.
var dry_kills: int = 0

var _floor_band: float
var _drops: Array[Pickup] = []
var _scenes: Dictionary[String, PackedScene] = {}


func _ready() -> void:
	enabled = Data.flag(DATA_FILE, "enabled")
	fill_chance = Data.num(DATA_FILE, "spawn_fill.chance") * HeatRules.mult(HEAT_DROP_KEY)
	fill_weights = Data.section(DATA_FILE, "spawn_fill.weights")
	kill_chances = Data.section(DATA_FILE, "kill_drops.chance")
	kill_weights = Data.section(DATA_FILE, "kill_drops.weights")
	low_health_fraction = Data.num(DATA_FILE, "kill_drops.low_health_fraction")
	low_health_medkit_mult = Data.num(DATA_FILE, "kill_drops.low_health_medkit_mult")
	pity_kills = Data.integer(DATA_FILE, "kill_drops.pity_kills")
	max_alive = Data.integer(DATA_FILE, "kill_drops.max_alive")
	_floor_band = Data.num(RUN_FILE, FLOOR_HEIGHT_KEY) * FLOOR_BAND_FRACTION
	rng.randomize()
	Events.floor_entered.connect(_on_floor_entered)
	Events.enemy_killed.connect(_on_enemy_killed)


## Wakes it: fills the floor's empty pickup spawns once, then drops on kills.
func go_live() -> void:
	if live or not enabled:
		return
	live = true
	fill_empty_spawns()


## Puts a pickup on each empty pickup_spawn marker under the level, with probability fill_chance.
## Returns how many it filled.
func fill_empty_spawns() -> int:
	var filled: int = 0
	var level: Node = get_parent()
	if level == null:
		return 0
	for node: Node in level.find_children("*", "Marker3D", true, false):
		if not node.is_in_group(PICKUP_SPAWN_GROUP) or _holds_pickup(node):
			continue
		if rng.randf() >= fill_chance:
			continue
		var pickup: Pickup = _make(_pick(fill_weights))
		if pickup == null:
			continue
		node.add_child(pickup)
		filled += 1
	spawns_filled += filled
	return filled


## Kill drops lying on the floor right now.
func alive_drops() -> int:
	# Untyped loop: a drop that was picked up is freed, and a typed lambda argument (or filter()'s
	# untyped result) can't take it.
	var alive: Array[Pickup] = []
	for p: Variant in _drops:
		if is_instance_valid(p) and not (p as Pickup).collected:
			alive.append(p as Pickup)
	_drops = alive
	return _drops.size()


## The chance that a kill of `type` drops something (before the pity rule).
func chance_for(type: StringName) -> float:
	var key: String = String(type)
	return float(kill_chances.get(key, kill_chances.get(DEFAULT_CHANCE_KEY, 0.0))) * HeatRules.mult(HEAT_DROP_KEY)


## Kill-drop weights for the player as they are now: the medkit likelier when they are hurt.
func weights_for(player: Player) -> Dictionary:
	var out: Dictionary = kill_weights.duplicate()
	if player != null and out.has(MEDKIT_ID) and player.health_fraction() < low_health_fraction:
		out[MEDKIT_ID] = float(out[MEDKIT_ID]) * low_health_medkit_mult
	return out


func _on_floor_entered(id: String) -> void:
	if id == floor_id and not floor_id.is_empty():
		go_live()
	else:
		live = false


func _on_enemy_killed(enemy: Node3D, pos: Vector3) -> void:
	if not live or absf(pos.y - _floor_y()) > _floor_band:
		return
	kills_seen += 1
	if alive_drops() >= max_alive:
		return
	var type: StringName = (enemy as Enemy).enemy_type if enemy is Enemy else &""
	if dry_kills < pity_kills and rng.randf() >= chance_for(type):
		dry_kills += 1
		return
	dry_kills = 0
	var player := get_tree().get_first_node_in_group(Player.GROUP) as Player
	var pickup: Pickup = _make(_pick(weights_for(player)))
	if pickup == null:
		return
	# Deferred: the kill may come from inside a physics callback (a shot, a strike).
	_place_drop.call_deferred(pickup, pos, type)


func _place_drop(pickup: Pickup, pos: Vector3, type: StringName) -> void:
	if not is_inside_tree():
		pickup.free()
		return
	add_child(pickup)
	pickup.global_position = pos
	_drops.append(pickup)
	drops_made += 1
	# Show the case once, as a pulse would, so the drop reads in the dark.
	pickup.on_pulse_hit(pos, pos)
	pickup_dropped.emit(pickup, type)


func _floor_y() -> float:
	var level := get_parent() as Node3D
	return level.global_position.y if level != null else global_position.y


## A weighted pick of a pickup id from `weights` ({id: weight}); "" if they are empty.
func _pick(weights: Dictionary) -> String:
	var total: float = 0.0
	for id: Variant in weights:
		total += maxf(float(weights[id]), 0.0)
	if total <= 0.0:
		return ""
	var roll: float = rng.randf() * total
	for id: Variant in weights:
		roll -= maxf(float(weights[id]), 0.0)
		if roll < 0.0:
			return String(id)
	return String(weights.keys().back())


func _make(id: String) -> Pickup:
	if id.is_empty():
		return null
	if not _scenes.has(id):
		var path: String = PICKUP_SCENE % id
		if not ResourceLoader.exists(path):
			push_error("PickupDrops: no pickup scene for %s (%s)" % [id, path])
			return null
		_scenes[id] = load(path) as PackedScene
	return _scenes[id].instantiate() as Pickup


static func _holds_pickup(marker: Node) -> bool:
	for child: Node in marker.get_children():
		if child is Pickup:
			return true
	return false
