class_name RunScene
extends Node3D
## The root of a run scene: the player, the AI director, the camera and the point cloud around one
## floor at a time (the grey box still works). Puts the player (and any named Drifters, grey box
## only) on the level's spawn markers and starts the run (GameState.begin_run). Death ends it.
## Floor to floor (docs/02-core-loop.md, docs/contracts.md "Floor transition"): when a floor ends
## (Events.floor_completed, the player on the ExitZone at the head of its down stairs), the next floor
## of its act (FloorLevel.next_floor_id, data/levels.json) is loaded beside the old one as LevelNext,
## stacked so its arrival stairs (StairsHead) meet the old floor's down stairs (StairsFoot), one
## floor_height_m lower. The descent (data/run.json floor_transition): the player walks down both
## flights to the new PlayerSpawn over descent_s, without control and untouchable (Player.descending);
## both stairwells are painted with points at the start; once the player is off the old flight, the
## old floor's points fade over old_floor_fade_s (PointCloud.fade_out_before), then the old floor is
## freed and LevelNext becomes Level. When both are done the player gets control back and
## Events.floor_entered fires. The Player node stays, so it keeps its build, health, ammo and
## power-ups. Enemies the director spawned are removed at the start; the director sleeps through
## the descent and starts the new floor from an empty meter. A floor without stairwells is swapped
## at once, as before. The run goes on act to act (an act's last floor, its boss floor, names the
## next act's first in data/levels.json, and its stairs lead down into it); the act in play
## (ActRules.current_act, its difficulty step) follows the floor, set at the start of each descent.
## Between acts an ActClearedScreen (added here in _ready) shows ACT N CLEARED. Finishing the run's
## last floor (Act 4's boss floor) doesn't end the run at once: the player reaches the core and the
## EndingScreen (added here in code) offers the endings (data/endings.json); the run ends as cleared
## with the one picked (GameState.end_run(true, id)). During the choice the director sleeps, its
## enemies are removed, and the player has no control and can't be hurt (Player.descending, standing
## still). Acts 2 to 4, their bosses and the endings are placeholders. Not
## built yet: the safe room's mod pick between floors.
## Between acts, before the walk down (docs/contracts.md "Loadout and paused runs"): when an act's
## boss floor ends and the next floor is in another act, the LoadoutScreen (added here, paused game)
## shows the character, its kit, its permanent upgrades and the run's upgrade slots. CONTINUE walks
## down into the next act as before; SAVE AND RETURN TO HUB saves the run (RunSave.capture, at the
## next act's first floor) through GameState.pause_run. A resumed run (GameState.take_resume())
## starts on the saved floor, and RunSave.restore puts back the player, the upgrades and the stats.
## Turn it off with data/loadout.json enabled.
## start_floor: begin on a later floor (run_pump_halls_02/03/boss.tscn, for playtests).
## At the start, the hub's rooms and perks are applied to the player (HubRules.apply_to_player),
## then the shop's character buffs and the equipped outfit and weapon skin (ShopRules).

## A new floor is in place and the player stands on its PlayerSpawn.
signal floor_loaded(floor_id: String)
## The run's last floor is done and the ending choice is open.
signal ending_started

const LEVEL_NODE: String = "Level"
const PLAYER_NODE: String = "Player"
const DIRECTOR_NODE: String = "Director"
const PLAYER_SPAWN: String = "PlayerSpawn"
## Drifter node name -> spawn marker in the level (grey box only).
const ENEMY_SPAWNS: Dictionary[String, String] = {
	"DrifterCorridor": "DrifterSpawnCorridor",
	"DrifterFar": "DrifterSpawnFar",
}
const SPAWN_METHOD: StringName = &"get_spawn"
const RESET_METHOD: StringName = &"reset"
const ENEMY_GROUPS: Array[StringName] = [&"enemy", &"disguised"]
const POINT_CLOUD_GROUP: StringName = &"point_cloud"
const NEXT_LEVEL_NODE: String = "LevelNext"
const ACT_SCREEN_NODE: String = "ActClearedScreen"
const ENDING_NODE: String = "EndingScreen"
const LOADOUT_NODE: String = "LoadoutScreen"
const LOADOUT_FILE: String = "loadout"
const RUN_FILE: String = "run"
const TRANSITION_KEY: String = "floor_transition."
## Physics layer 1: the stairs painting rays hit level geometry only.
const WORLD_MASK: int = 1
## The stairs painting rays start this far above a stairwell's higher end and stop this far below its
## lower end (geometry margins, not tuning).
const PAINT_RAY_MARGIN_M: float = 1.0
## Path points closer than this are one point.
const PATH_EPSILON_M: float = 0.01

## A key of data/levels.json "floors" to start on instead of the Level in the scene ("" = that one).
@export var start_floor: String = ""

var floors_cleared: int = 0
## True from a floor's end until the next floor is entered (the whole descent).
var changing_floor: bool = false
## True while the player walks down the stairs.
var descending: bool = false

var _path: PackedVector3Array = PackedVector3Array()
var _path_length: float = 0.0
## Distance along _path at which the player leaves the old floor's flight.
var _old_flight_end: float = 0.0
var _descent_t: float = 0.0
var _descent_s: float = 0.0
var _fade_cutoff: float = 0.0
var _fade_started: bool = false
var _fade_left: float = 0.0
var _next_id: String = ""
var _in_descent: bool = false
## The ending choice at the core (built in _ready).
var ending: EndingScreen
## The between-acts loadout (built in _ready).
var loadout: LoadoutScreen
## The run being picked up from the hub ({} for a new run).
var resumed: Dictionary = {}

## The floor ids around the open loadout screen.
var _loadout_from: String = ""
var _loadout_to: String = ""
var _loadout_save: Dictionary = {}


func _ready() -> void:
	var level := get_node(LEVEL_NODE)
	ActRules.reset()
	resumed = GameState.take_resume()
	if not resumed.is_empty():
		start_floor = str(resumed[RunSave.KEY_FLOOR])
	if not start_floor.is_empty() and not (level is FloorLevel and (level as FloorLevel).floor_id == start_floor):
		ActRules.enter_floor(start_floor)
		level = _swap_level(start_floor)
	ActRules.enter_floor(current_floor_id())
	# Any floor works if its root has get_spawn(marker_name) -> Vector3 (docs/contracts.md).
	if not level.has_method(SPAWN_METHOD):
		push_error("RunScene: the level '%s' has no %s(marker_name)" % [level.name, SPAWN_METHOD])
		return
	_place_player(level)
	for enemy_name: String in ENEMY_SPAWNS:
		var enemy := get_node_or_null(enemy_name) as Node3D
		if enemy != null:
			enemy.global_position = level.call(SPAWN_METHOD, ENEMY_SPAWNS[enemy_name])
	Events.floor_completed.connect(_on_floor_completed)
	# ACT N CLEARED between acts (scripts/ui/act_cleared_screen.gd), in every run scene.
	if get_node_or_null(ACT_SCREEN_NODE) == null:
		var act_screen := ActClearedScreen.new()
		act_screen.name = ACT_SCREEN_NODE
		add_child(act_screen)
	ending = EndingScreen.new()
	ending.name = ENDING_NODE
	add_child(ending)
	loadout = LoadoutScreen.new()
	loadout.name = LOADOUT_NODE
	add_child(loadout)
	loadout.continue_chosen.connect(_on_loadout_continue)
	loadout.pause_chosen.connect(_on_loadout_pause)
	var player := get_node_or_null(PLAYER_NODE)
	GameState.begin_run(String(player.get("character_id")) if player != null and "character_id" in player else "")
	# The hub's rooms and perks (docs/contracts.md "Meta progression"), once per run.
	if player != null:
		HubRules.apply_to_player(player, GameState.active_modifiers)
		# The shop (docs/contracts.md "Cosmetics and buffs"): character buffs, then the equipped
		# outfit and weapon skin.
		var who: String = String(player.get("character_id")) if "character_id" in player else GameState.selected_character
		ShopRules.apply_to_player(player, GameState.meta, who)
		ShopRules.apply_look(player, GameState.meta, who)
	if not resumed.is_empty():
		RunSave.restore(self, resumed)
		Events.run_resumed.emit(current_floor_id())
	Events.floor_entered.emit(current_floor_id())


## The floor id of the Level now in place ("" for a level that isn't a FloorLevel).
func current_floor_id() -> String:
	var level := get_node_or_null(LEVEL_NODE)
	return (level as FloorLevel).floor_id if level is FloorLevel else ""


func _on_floor_completed(floor_id: String) -> void:
	if changing_floor or GameState.run_state != GameState.RunState.RUNNING:
		return
	floors_cleared += 1
	GameState.run_floors = floors_cleared
	var next_id: String = FloorLevel.next_floor_id(floor_id)
	if next_id.is_empty():
		changing_floor = true
		_start_ending.call_deferred()
		return
	# Deferred: the exit fires from a physics callback, where adding and freeing bodies isn't safe.
	changing_floor = true
	if Data.flag(LOADOUT_FILE, "enabled") and ActRules.act_of(next_id) != ActRules.act_of(floor_id):
		_open_loadout.call_deferred(floor_id, next_id)
		return
	_start_descent.call_deferred(floor_id, next_id)


## Between acts: the loadout screen, before the stairs down. Its snapshot is taken now, so what it
## shows is what a save would keep.
func _open_loadout(from_id: String, to_id: String) -> void:
	_loadout_from = from_id
	_loadout_to = to_id
	_loadout_save = RunSave.capture(self, to_id)
	Events.loadout_opened.emit(int(_loadout_save[RunSave.KEY_CLEARED_ACT]), to_id)
	loadout.open(_loadout_save)


func _on_loadout_continue() -> void:
	_start_descent(_loadout_from, _loadout_to)


## SAVE AND RETURN TO HUB: the run waits at the next act's first floor. If it can't be saved, the
## run goes on down the stairs instead (nothing is lost).
func _on_loadout_pause() -> void:
	var save: Dictionary = RunSave.capture(self, _loadout_to)
	if not GameState.pause_run(save):
		push_warning("RunScene: the run couldn't be saved; going on to the next act")
		_start_descent(_loadout_from, _loadout_to)


func _start_descent(from_id: String, to_id: String) -> void:
	Events.floor_transition_started.emit(from_id, to_id)
	# Before the next floor is made, so its placed enemies spawn with its act's numbers.
	ActRules.enter_floor(to_id)
	_remove_spawned_enemies()
	var old := get_node(LEVEL_NODE) as Node3D
	var down_head := _marker(old, FloorLevel.STAIRS_DOWN_KIND, FloorLevel.STAIRS_HEAD)
	var down_foot := _marker(old, FloorLevel.STAIRS_DOWN_KIND, FloorLevel.STAIRS_FOOT)
	var level := (load(FloorLevel.scene_path(to_id)) as PackedScene).instantiate() as Node3D
	var up_head := _marker(level, FloorLevel.STAIRS_UP_KIND, FloorLevel.STAIRS_HEAD)
	var up_foot := _marker(level, FloorLevel.STAIRS_UP_KIND, FloorLevel.STAIRS_FOOT)
	if down_head == null or down_foot == null or up_head == null or up_foot == null:
		# No stairs to walk: swap at once (floors built before the stairwells).
		level.free()
		_go_to_floor(to_id)
		return
	# Stack the new floor so its arrival head meets the old floor's foot. Set before it enters the
	# tree, so its navigation bake (GreyBoxLevel._ready) already sees it in place.
	level.position = down_foot.global_position - _local_to(level, up_head).origin
	level.name = NEXT_LEVEL_NODE
	add_child(level)
	move_child(level, old.get_index() + 1)
	var director := get_node_or_null(DIRECTOR_NODE)
	if director != null:
		director.process_mode = Node.PROCESS_MODE_DISABLED
	var player := get_node(PLAYER_NODE) as Player
	player.velocity = Vector3.ZERO
	player.descending = true
	# Walk: where the exit caught the player, down the old flight, down the new one, to PlayerSpawn.
	var points: Array[Vector3] = [player.global_position, down_head.global_position,
		down_foot.global_position]
	_path = PackedVector3Array()
	_path_length = 0.0
	for p: Vector3 in points:
		_add_path_point(p)
	_old_flight_end = _path_length
	_add_path_point(up_foot.global_position)
	_add_path_point((level as FloorLevel).get_spawn(PLAYER_SPAWN) if level.has_method(SPAWN_METHOD) else up_foot.global_position)
	_descent_t = 0.0
	_descent_s = Data.num(RUN_FILE, TRANSITION_KEY + "descent_s")
	_fade_left = Data.num(RUN_FILE, TRANSITION_KEY + "old_floor_fade_s")
	_fade_started = false
	_next_id = to_id
	var cloud := get_tree().get_first_node_in_group(POINT_CLOUD_GROUP) as PointCloud
	# Everything scanned before now is the old floor's; the stairs painted next frame are not.
	_fade_cutoff = cloud.now() if cloud != null else 0.0
	descending = true
	_in_descent = true
	# The new floor's colliders are in the physics space from the next physics frame.
	await get_tree().physics_frame
	if cloud != null and is_instance_valid(cloud):
		var room_down := (old as FloorLevel).get_stairwell(FloorLevel.STAIRS_DOWN_KIND)
		var room_up := (level as FloorLevel).get_stairwell(FloorLevel.STAIRS_UP_KIND)
		_paint_stairwell(cloud, room_down, down_head, down_foot)
		_paint_stairwell(cloud, room_up, up_head, up_foot)


## The run's last floor is done: freeze the fight and open the ending choice.
func _start_ending() -> void:
	_remove_spawned_enemies()
	var director := get_node_or_null(DIRECTOR_NODE)
	if director != null:
		director.process_mode = Node.PROCESS_MODE_DISABLED
	var player := get_node_or_null(PLAYER_NODE) as Player
	if player != null:
		player.velocity = Vector3.ZERO
		player.descending = true
	ending.open()
	ending_started.emit()


func _physics_process(delta: float) -> void:
	if not _in_descent:
		return
	var player := get_node(PLAYER_NODE) as Player
	if descending:
		_descent_t = minf(_descent_t + delta, _descent_s)
		var along: float = _path_length * (_descent_t / _descent_s if _descent_s > 0.0 else 1.0)
		player.global_position = _path_point(along)
		player.velocity = Vector3.ZERO
		if not _fade_started and along >= _old_flight_end:
			_start_old_floor_fade()
		if _descent_t >= _descent_s:
			descending = false
	if _fade_started and _fade_left > 0.0:
		_fade_left -= delta
		if _fade_left <= 0.0:
			_free_old_floor()
	if not descending and _fade_started and _fade_left <= 0.0:
		_in_descent = false
		_finish_descent()


func _start_old_floor_fade() -> void:
	_fade_started = true
	var cloud := get_tree().get_first_node_in_group(POINT_CLOUD_GROUP) as PointCloud
	if cloud != null:
		cloud.fade_out_before(_fade_cutoff, _fade_left)


func _free_old_floor() -> void:
	var old := get_node_or_null(LEVEL_NODE)
	if old != null:
		remove_child(old)
		old.queue_free()
	var level := get_node_or_null(NEXT_LEVEL_NODE)
	if level != null:
		level.name = LEVEL_NODE


func _finish_descent() -> void:
	var player := get_node(PLAYER_NODE) as Player
	var level := get_node(LEVEL_NODE)
	_place_player(level)
	player.descending = false
	var director := get_node_or_null(DIRECTOR_NODE)
	if director != null:
		director.process_mode = Node.PROCESS_MODE_INHERIT
		if director.has_method(RESET_METHOD):
			director.call(RESET_METHOD)
	changing_floor = false
	floor_loaded.emit(_next_id)
	Events.floor_entered.emit(_next_id)


## The instant floor change, for floors without stairwells.
func _go_to_floor(floor_id: String) -> void:
	ActRules.enter_floor(floor_id)
	var level := _swap_level(floor_id)
	_place_player(level)
	var director := get_node_or_null(DIRECTOR_NODE)
	if director != null and director.has_method(RESET_METHOD):
		director.call(RESET_METHOD)
	# The old floor's points would float over the new one: fade them out at once.
	var cloud := get_tree().get_first_node_in_group(POINT_CLOUD_GROUP) as PointCloud
	if cloud != null:
		cloud.fade_out_before(cloud.now(), 0.0)
	changing_floor = false
	floor_loaded.emit(floor_id)
	Events.floor_entered.emit(floor_id)


## Paints a stairwell's treads with points: a grid of downward rays over the room, spacing and
## lifetime from data/run.json. Once per descent, not per frame.
func _paint_stairwell(cloud: PointCloud, room: RoomModule, head: Marker3D, foot: Marker3D) -> void:
	if room == null:
		return
	var spacing: float = Data.num(RUN_FILE, TRANSITION_KEY + "stair_paint_spacing_m")
	var lifetime: float = Data.num(RUN_FILE, TRANSITION_KEY + "stair_paint_lifetime_s")
	if spacing <= 0.0:
		return
	var space := get_world_3d().direct_space_state
	var half: Vector2 = room.size_m() / 2.0
	var top: float = maxf(head.global_position.y, foot.global_position.y) + PAINT_RAY_MARGIN_M
	var bottom: float = minf(head.global_position.y, foot.global_position.y) - PAINT_RAY_MARGIN_M
	var nx: int = floori(half.x * 2.0 / spacing)
	var nz: int = floori(half.y * 2.0 / spacing)
	for ix: int in range(nx + 1):
		for iz: int in range(nz + 1):
			var local := Vector3(-half.x + ix * spacing, 0.0, -half.y + iz * spacing)
			var at: Vector3 = room.to_global(local)
			var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, top, at.z), Vector3(at.x, bottom, at.z), WORLD_MASK)
			var hit: Dictionary = space.intersect_ray(query)
			if not hit.is_empty():
				cloud.add_point(hit.position, PointCloud.surface_type(hit.collider), lifetime)


func _add_path_point(p: Vector3) -> void:
	if not _path.is_empty():
		var step: float = _path[_path.size() - 1].distance_to(p)
		if step < PATH_EPSILON_M:
			return
		_path_length += step
	_path.append(p)


## The point `along` metres down the descent path.
func _path_point(along: float) -> Vector3:
	var left: float = along
	for i: int in range(1, _path.size()):
		var step: float = _path[i - 1].distance_to(_path[i])
		if left <= step:
			return _path[i - 1].lerp(_path[i], left / step if step > 0.0 else 1.0)
		left -= step
	return _path[_path.size() - 1]


## A stairwell marker of a floor (FloorLevel.get_stairs_marker), or null for any other level.
## Works before the level is in the tree (node paths only).
static func _marker(level: Node, kind: String, marker_name: String) -> Marker3D:
	return (level as FloorLevel).get_stairs_marker(kind, marker_name) if level is FloorLevel else null


## `node`'s transform relative to `root` (an ancestor), from the local transforms, so it works
## before `root` is in the tree.
static func _local_to(root: Node, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Frees the Level and puts floor `floor_id` in its place (same name, same child index).
func _swap_level(floor_id: String) -> Node:
	var old := get_node(LEVEL_NODE)
	var index: int = old.get_index()
	remove_child(old)
	old.queue_free()
	var level := (load(FloorLevel.scene_path(floor_id)) as PackedScene).instantiate()
	level.name = LEVEL_NODE
	add_child(level)
	move_child(level, index)
	return level


func _place_player(level: Node) -> void:
	var player := get_node(PLAYER_NODE) as CharacterBody3D
	player.global_position = level.call(SPAWN_METHOD, PLAYER_SPAWN)
	player.velocity = Vector3.ZERO


## Enemies outside the Level (the director spawns them beside it). Placed enemies go with their floor.
func _remove_spawned_enemies() -> void:
	var level := get_node(LEVEL_NODE)
	for group: StringName in ENEMY_GROUPS:
		for node: Node in get_tree().get_nodes_in_group(group):
			if is_ancestor_of(node) and not level.is_ancestor_of(node):
				node.queue_free()
