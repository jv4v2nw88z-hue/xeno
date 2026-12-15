class_name ObjectiveTracker
extends Node
## What the player should do now on this floor, and where (docs/contracts.md, "Floor transition
## and objective HUD"). The minimap's marker and the objective line above it read this.
##   OBJECTIVE  until Events.objective_completed fires for the floor's objective: the floor's
##              InteractPoint, or its Keycard (group "pickup" under Objectives), or else its
##              objective_spot marker.
##   STAIRS     after that: the floor's ExitZone (group "exit_zone"). EXIT on the act's last floor
##              (data/levels.json floors.<id>.next is ""), same target, other text.
##   BOSS       a live node in group "boss" overrides both (the nearest one).
##   NONE       on the act's last floor with no ExitZone (a BossFloor) once the objective is done.
##   NONE       no floor (grey box, system test scenes): no text, no marker.
## The floor is re-read on Events.floor_entered. Floors are freed during a descent, so no node is
## trusted across frames without is_instance_valid, and every ref is dropped on a new floor.
## Text: data/hud.json objective_text.<objective id> and state_text.*.

enum State { NONE, OBJECTIVE, STAIRS, EXIT, BOSS }

const HUD_FILE: String = "hud"
const LEVELS_FILE: String = "levels"
const OBJECTIVE_TEXT_KEY: String = "objective_text.%s"
const DEFAULT_OBJECTIVE_KEY: String = "objective_text.default"
const STATE_TEXT_KEYS: Dictionary[State, String] = {
	State.STAIRS: "state_text.stairs",
	State.EXIT: "state_text.exit",
	State.BOSS: "state_text.boss",
}
const FLOOR_OBJECTIVE_KEY: String = "floors.%s.objective"
const BOSS_GROUP: StringName = &"boss"
const EXIT_GROUP: StringName = &"exit_zone"
const INTERACT_GROUP: StringName = &"interact_point"
const PICKUP_GROUP: StringName = &"pickup"
const OBJECTIVE_SPOT_GROUP: StringName = &"objective_spot"
const PLAYER_GROUP: StringName = &"player"
## A duck-typed "dead" flag on a boss (like Player.dead) means it no longer counts.
const DEAD_PROPERTY: StringName = &"dead"

## The floor now tracked ("" for none).
var floor_id: String = ""
## data/levels.json objective of that floor ("" for none).
var objective_id: String = ""
var objective_done: bool = false
## The act ends after this floor: the target after the objective is the exit, not stairs.
var last_floor: bool = false

var _floor: FloorLevel
var _objective_node: Node3D
var _exit_node: Node3D


func _ready() -> void:
	Events.floor_entered.connect(_on_floor_entered)
	Events.objective_completed.connect(_on_objective_completed)
	# Scenes without a RunScene never emit floor_entered: pick up whatever floor is loaded.
	_read_initial_floor.call_deferred()


## Re-reads the floor `id` (the FloorLevel with that floor_id; "" = any FloorLevel in the tree).
func read_floor(id: String) -> void:
	_floor = null
	_objective_node = null
	_exit_node = null
	floor_id = ""
	objective_id = ""
	objective_done = false
	last_floor = false
	_floor = find_floor(get_tree().root, id)
	if _floor != null:
		floor_id = _floor.floor_id
		objective_id = _floor.objective_id
		objective_done = _floor.objective_done
	elif not id.is_empty() and Data.has_value(LEVELS_FILE, FLOOR_OBJECTIVE_KEY % id):
		# A floor id with no FloorLevel found: the text still follows data/levels.json, but there is
		# no marker (never one from another floor).
		floor_id = id
		objective_id = Data.text(LEVELS_FILE, FLOOR_OBJECTIVE_KEY % id)
	if floor_id.is_empty():
		return
	last_floor = FloorLevel.next_floor_id(floor_id).is_empty()
	if _floor == null:
		return
	_objective_node = _find_objective_node()
	_exit_node = _find_in_floor(EXIT_GROUP)


func state() -> State:
	if live_boss() != null:
		return State.BOSS
	if floor_id.is_empty():
		return State.NONE
	if not objective_done:
		return State.OBJECTIVE
	# A boss floor has no exit: once the boss is dead there is nothing left to reach.
	if last_floor and _floor != null and _exit_node == null:
		return State.NONE
	return State.EXIT if last_floor else State.STAIRS


## The objective line for the current state ("" for NONE).
func text() -> String:
	return text_for(state(), objective_id)


## The objective line for `s` (objective_text.<id> for OBJECTIVE; the default for an unknown id).
static func text_for(s: State, objective: String) -> String:
	if s == State.NONE:
		return ""
	if s == State.OBJECTIVE:
		var key: String = OBJECTIVE_TEXT_KEY % objective
		return Data.text(HUD_FILE, key if Data.has_value(HUD_FILE, key) else DEFAULT_OBJECTIVE_KEY)
	return Data.text(HUD_FILE, STATE_TEXT_KEYS[s])


## The node the marker points at now, or null (none, or freed with its floor).
func target() -> Node3D:
	match state():
		State.BOSS:
			return live_boss()
		State.OBJECTIVE:
			return _objective_node if is_live(_objective_node) else null
		State.STAIRS, State.EXIT:
			return _exit_node if is_live(_exit_node) else null
	return null


## Still a usable target: not freed, in the tree, not about to be freed (a floor on its way out).
## Untyped on purpose: a typed argument rejects a freed object before the check can run.
static func is_live(node: Variant) -> bool:
	if not is_instance_valid(node) or not node is Node:
		return false
	var n := node as Node
	return n.is_inside_tree() and not n.is_queued_for_deletion()


## The nearest live node in group "boss" (to the player, if there is one), or null.
func live_boss() -> Node3D:
	var player := get_tree().get_first_node_in_group(PLAYER_GROUP) as Node3D
	var best: Node3D = null
	var best_d: float = INF
	for node: Node in get_tree().get_nodes_in_group(BOSS_GROUP):
		var boss := node as Node3D
		if boss == null or not is_live(boss):
			continue
		if boss.get(DEAD_PROPERTY) == true:
			continue
		var d: float = player.global_position.distance_squared_to(boss.global_position) if player != null else 0.0
		if d < best_d:
			best_d = d
			best = boss
	return best


## The FloorLevel under `from` whose floor_id is `id` (any one when `id` is ""), or null.
## Does not look inside floors, so it stays cheap; called once per floor.
static func find_floor(from: Node, id: String) -> FloorLevel:
	for child: Node in from.get_children():
		if child is FloorLevel:
			var level := child as FloorLevel
			if level.is_inside_tree() and not level.is_queued_for_deletion() and (id.is_empty() or level.floor_id == id):
				return level
			continue
		var found: FloorLevel = find_floor(child, id)
		if found != null:
			return found
	return null


func _read_initial_floor() -> void:
	if floor_id.is_empty():
		read_floor("")


func _on_floor_entered(id: String) -> void:
	read_floor(id)


func _on_objective_completed(id: String) -> void:
	if not objective_id.is_empty() and id == objective_id:
		objective_done = true


## The floor's objective: an InteractPoint or Keycard for objective_id, else an objective_spot.
func _find_objective_node() -> Node3D:
	for node: Node in get_tree().get_nodes_in_group(INTERACT_GROUP):
		if node is InteractPoint and (node as InteractPoint).objective_id == objective_id and _on_floor(node):
			return node as Node3D
	for node: Node in get_tree().get_nodes_in_group(PICKUP_GROUP):
		if node is Keycard and (node as Keycard).objective_id == objective_id and _on_floor(node):
			return node as Node3D
	return _find_in_floor(OBJECTIVE_SPOT_GROUP)


## The first Node3D of `group` on the tracked floor.
func _find_in_floor(group: StringName) -> Node3D:
	for node: Node in get_tree().get_nodes_in_group(group):
		if node is Node3D and _on_floor(node):
			return node as Node3D
	return null


func _on_floor(node: Node) -> bool:
	return is_instance_valid(_floor) and _floor.is_ancestor_of(node)
