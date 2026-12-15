class_name CharacterUnlockTracker
extends Node
## Records what unlocks characters while a run is under way (CharacterUnlocks): an act boss dying
## (Events.enemy_killed on a node in group "boss") and an unlock item being collected
## (Events.pickup_collected). When the run enters a floor that holds a character's unlock item not
## yet found (data/characters.json "<id>.unlock.floor_id"), it puts that pickup on the floor's
## pickup_spawn marker farthest from the player that is still empty (PLACEHOLDER placement); Okafor's
## body (OkaforBody) lies beside his dog tags. Outside a run (test scenes) it does nothing.
## The Player adds one to itself.

signal item_placed(pickup: Pickup)

const BOSS_GROUP: StringName = &"boss"
const PICKUP_SPAWN_GROUP: StringName = &"pickup_spawn"
const LEVEL_NODE: String = "Level"
const PICKUP_SCENE: String = "res://scenes/pickups/%s.tscn"

## Run state is checked when something happens, not when the tracker starts: the player is
## ready before RunScene starts the run.
var force_active: bool = false


func _ready() -> void:
	Events.enemy_killed.connect(_on_enemy_killed)
	Events.pickup_collected.connect(_on_pickup_collected)
	Events.floor_entered.connect(_on_floor_entered)


func is_active() -> bool:
	return force_active or GameState.run_state == GameState.RunState.RUNNING


func _on_enemy_killed(enemy: Node3D, _position: Vector3) -> void:
	if is_active() and enemy != null and enemy.is_in_group(BOSS_GROUP):
		CharacterUnlocks.record_boss_defeated()


func _on_pickup_collected(pickup_id: String, _amount: float, _position: Vector3) -> void:
	if is_active() and CharacterUnlocks.is_unlock_item(pickup_id):
		CharacterUnlocks.record_item_found(pickup_id)


func _on_floor_entered(floor_id: String) -> void:
	if not is_active():
		return
	# After the floor's own PickupDrops has filled its spawns this frame.
	for item: String in CharacterUnlocks.items_for_floor(floor_id):
		place_item.call_deferred(item)


## Puts pickup `item` on the current floor. Returns it, or null if the floor has no spawn for it.
func place_item(item: String) -> Pickup:
	var level := get_tree().current_scene.get_node_or_null(LEVEL_NODE) as FloorLevel
	if level == null or not ResourceLoader.exists(PICKUP_SCENE % item):
		return null
	var player := get_parent() as Node3D
	var best: Marker3D = null
	var best_d: float = -1.0
	for marker: Marker3D in level.get_markers(PICKUP_SPAWN_GROUP):
		if PickupDrops._holds_pickup(marker):
			continue
		var d: float = marker.global_position.distance_to(player.global_position) if player != null else 0.0
		if d > best_d:
			best_d = d
			best = marker
	if best == null:
		return null
	var pickup := (load(PICKUP_SCENE % item) as PackedScene).instantiate() as Pickup
	best.add_child(pickup)
	if item == Data.text(OkaforBody.DATA_FILE, OkaforBody.KEY + "unlock_item"):
		OkaforBody.place_beside(pickup)
	item_placed.emit(pickup)
	return pickup
