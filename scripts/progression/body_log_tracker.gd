class_name BodyLogTracker
extends Node
## Puts a story log on a rare crew body (docs/07-story-world.md crew bodies; data/story.json
## body_logs). When a run enters a floor, each crew body in the floor's dressing (a kit piece listed
## in data/levels.json dressing.bodies) rolls HubRules.pick_body_log: most carry nothing; one that
## carries a log gets the body_log pickup lying beside it. The pulse paints that pickup in the
## pickup colour with its name, like every pickup; walking over it takes the log
## (GameState.record_body_log), which is kept for good and read in the hub once comms is built.
## Outside a run (test scenes) it does nothing. The Player adds one to itself.

signal log_placed(pickup: Pickup, log_id: String, body: Node3D)

const STORY_FILE: String = "story"
const LEVELS_FILE: String = "levels"
const BODIES_KEY: String = "dressing.bodies"
const DRESSING_GROUP: StringName = &"dressing"
const KIT_META: StringName = &"kit_piece"
const LEVEL_NODE: String = "Level"
const PICKUP_SCENE: String = "res://scenes/pickups/%s.tscn"
## The log a placed pickup carries (metadata on the pickup).
const LOG_META: StringName = &"body_log_id"

var force_active: bool = false
## The random draw for each body's roll (0..1). Tests swap it for a fixed value.
var roll_source: Callable = func() -> float: return randf()

## Logs put on a body this run, so two bodies never carry the same one.
var _placed: PackedStringArray = PackedStringArray()


func _ready() -> void:
	Events.floor_entered.connect(_on_floor_entered)
	Events.run_started.connect(_on_run_started)


func is_active() -> bool:
	return force_active or GameState.run_state == GameState.RunState.RUNNING


## The kit pieces that are crew bodies (every act's list in data/levels.json dressing.bodies).
static func body_pieces() -> PackedStringArray:
	var pieces := PackedStringArray()
	var bodies: Dictionary = Data.section(LEVELS_FILE, BODIES_KEY)
	for act: String in bodies:
		for piece: Variant in bodies[act]:
			if not pieces.has(str(piece)):
				pieces.append(str(piece))
	return pieces


## The crew bodies in `level`'s dressing, by name (so a floor rolls them in the same order).
static func bodies_in(level: Node) -> Array[Node3D]:
	var pieces: PackedStringArray = body_pieces()
	var found: Array[Node3D] = []
	for node: Node in level.get_tree().get_nodes_in_group(DRESSING_GROUP):
		if level.is_ancestor_of(node) and node.has_meta(KIT_META) and pieces.has(str(node.get_meta(KIT_META))):
			found.append(node as Node3D)
	found.sort_custom(func(a: Node3D, b: Node3D) -> bool: return String(a.name) < String(b.name))
	return found


## Rolls every crew body of `level`. Returns the log pickups placed (usually none).
func place_logs(level: Node) -> Array[Pickup]:
	var placed: Array[Pickup] = []
	for body: Node3D in bodies_in(level):
		var piece: String = str(body.get_meta(KIT_META))
		var id: String = HubRules.pick_body_log(GameState.meta, piece, float(roll_source.call()),
			GameState.run_body_logs, _placed)
		if id.is_empty():
			continue
		placed.append(_place_beside(body, id))
	return placed


func _place_beside(body: Node3D, id: String) -> Pickup:
	var scene := load(PICKUP_SCENE % Data.text(STORY_FILE, "body_logs.pickup")) as PackedScene
	var pickup := scene.instantiate() as Pickup
	pickup.set_meta(LOG_META, id)
	var offset: PackedFloat32Array = Data.floats(STORY_FILE, "body_logs.pickup_offset_m")
	body.add_child(pickup)
	pickup.position = Vector3(offset[0], offset[1], offset[2])
	pickup.tree_exiting.connect(_on_pickup_leaving.bind(pickup))
	GameState.run_body_logs += 1
	_placed.append(id)
	log_placed.emit(pickup, id, body)
	return pickup


func _on_pickup_leaving(pickup: Pickup) -> void:
	# A pickup also leaves the tree when its floor is unloaded; only a taken one finds the log.
	if pickup.collected:
		GameState.record_body_log(str(pickup.get_meta(LOG_META)))


func _on_run_started() -> void:
	_placed = PackedStringArray()


func _on_floor_entered(_floor_id: String) -> void:
	if not is_active():
		return
	# No current scene when a tool adds the run scene to the root itself (tools/godot/camera_shot.gd).
	var scene: Node = get_tree().current_scene
	var level: Node = scene.get_node_or_null(LEVEL_NODE) if scene != null else null
	if level != null:
		place_logs.call_deferred(level)
