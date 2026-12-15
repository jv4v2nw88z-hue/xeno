class_name LitLayer
extends Node
## The light mask (docs/09-tech.md, "How the lidar look works" step 6): when there is real light,
## the real room shows inside its reach. Light comes from:
##   - silent scans whose emitter is a light (data/fx.json lit.emitter_kinds, by node name: Okafor's
##     flare, the Floodlight power-up, the safe room). Events.scan_started starts or refreshes one
##     LitMoment per emitter, which follows it.
##   - gunfire: muzzle(gun, pos) from CombatFx, one moment per gun, refreshed by every shot.
## It keeps an index of the unseen stand-in meshes (render layer 2) by grid cell, rebuilt when a
## floor is entered. Enemies (group enemy, and a disguised Mimic, drawn as a prop) and pickups are
## looked up live because they move. Added by VisualFx.

const DATA_FILE: String = "fx"
const GROUP: StringName = &"lit_layer"
const UNSEEN_LAYER_BIT: int = 1 << 1
const ENEMY_GROUP: StringName = &"enemy"
const DISGUISED_GROUP: StringName = &"disguised"
const PICKUP_GROUP: StringName = &"pickup"
const MUZZLE_KIND: String = "muzzle"
## A mesh is filed under at most this many cells per axis (huge floor planes).
const MAX_CELLS_PER_AXIS: int = 12

var index_cell_m: float
var reveal_margin_m: float
var rebuild_move_m: float
var max_reveal_meshes: int
## Lit moments made so far (tests).
var moments_started: int = 0

var _emitter_kinds: Dictionary
var _moments: Dictionary = {}
var _index: Dictionary = {}
var _index_built: bool = false
var _stand_in: Material = preload("res://assets/materials/sensor_black.tres")


func _ready() -> void:
	add_to_group(GROUP)
	index_cell_m = Data.num(DATA_FILE, "lit.index_cell_m")
	reveal_margin_m = Data.num(DATA_FILE, "lit.reveal_margin_m")
	rebuild_move_m = Data.num(DATA_FILE, "lit.rebuild_move_m")
	max_reveal_meshes = Data.integer(DATA_FILE, "lit.max_reveal_meshes")
	_emitter_kinds = Data.section(DATA_FILE, "lit.emitter_kinds")
	Events.scan_started.connect(_on_scan_started)
	Events.floor_entered.connect(_on_floor_changed)
	Events.floor_transition_started.connect(_on_floor_transition)


## True for the shared black stand-in material (and any unshaded pure black one).
static func is_stand_in_material(mat: Material) -> bool:
	var std := mat as StandardMaterial3D
	if std == null:
		return false
	return std.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and std.albedo_color.v <= 0.0 and std.albedo_texture == null


## The live moment for `key`, if any.
func moment_for(key: Object) -> LitMoment:
	var id: int = key.get_instance_id()
	if _moments.has(id):
		var m: Variant = _moments[id]
		if is_instance_valid(m) and not (m as LitMoment).is_queued_for_deletion():
			return m as LitMoment
		_moments.erase(id)
	return null


func live_moments() -> Array[LitMoment]:
	var out: Array[LitMoment] = []
	for id: int in _moments.keys():
		var m: Variant = _moments[id]
		if is_instance_valid(m) and not (m as LitMoment).is_queued_for_deletion():
			out.append(m as LitMoment)
	return out


## Starts or refreshes the moment keyed by `key`.
func light(key: Object, kind: String, pos: Vector3, radius: float, follow: Node3D = null) -> LitMoment:
	var m: LitMoment = moment_for(key)
	if m == null:
		m = LitMoment.new()
		m.name = "Lit_" + kind
		m.setup(self, kind, radius, follow)
		add_child(m)
		m.global_position = pos
		_moments[key.get_instance_id()] = m
		moments_started += 1
	m.refresh(pos)
	return m


## A muzzle flash's light at `pos` for `gun`.
func muzzle(gun: Object, pos: Vector3) -> LitMoment:
	return light(gun, MUZZLE_KIND, pos, Data.num(DATA_FILE, "lit.muzzle.radius_m"))


func _on_scan_started(origin: Vector3, source: Node) -> void:
	var emitter := source as PulseEmitter
	if emitter == null or not emitter.silent or not _emitter_kinds.has(String(emitter.name)):
		return
	var kind: String = _emitter_kinds[String(emitter.name)]
	var radius: float = emitter.range_m * Data.num(DATA_FILE, "lit." + kind + ".radius_mult")
	light(emitter, kind, origin, radius, emitter)


func _on_floor_changed(_floor_id: String) -> void:
	_index_built = false


func _on_floor_transition(_from_id: String, _to_id: String) -> void:
	_index_built = false


## Unseen static meshes whose bounds come within `reach` of `pos`.
func static_meshes_near(pos: Vector3, reach: float) -> Array[MeshInstance3D]:
	if not _index_built:
		_build_index()
	var out: Array[MeshInstance3D] = []
	var seen: Dictionary = {}
	var lo: Vector2i = _cell(pos - Vector3(reach, 0.0, reach))
	var hi: Vector2i = _cell(pos + Vector3(reach, 0.0, reach))
	for cx: int in range(lo.x, hi.x + 1):
		for cz: int in range(lo.y, hi.y + 1):
			var key := Vector2i(cx, cz)
			if not _index.has(key):
				continue
			for mi_v: Variant in _index[key]:
				if not is_instance_valid(mi_v):
					continue
				var mi: MeshInstance3D = mi_v
				if seen.has(mi.get_instance_id()):
					continue
				seen[mi.get_instance_id()] = true
				if mi.is_visible_in_tree() and _aabb_distance(mi, pos) <= reach:
					out.append(mi)
	return out


## [mesh, flesh] pairs for the moving stand-ins in reach: enemies (flesh), a disguised Mimic and
## pickups (not flesh).
func dynamic_meshes_near(pos: Vector3, reach: float) -> Array[Array]:
	var out: Array[Array] = []
	for group: StringName in [ENEMY_GROUP, DISGUISED_GROUP, PICKUP_GROUP]:
		for node: Node in get_tree().get_nodes_in_group(group):
			var n3 := node as Node3D
			if n3 == null or n3.global_position.distance_to(pos) > reach + index_cell_m:
				continue
			for mi: MeshInstance3D in _unseen_meshes_under(n3):
				out.append([mi, group == ENEMY_GROUP])
	return out


func _unseen_meshes_under(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var mi := root as MeshInstance3D
	if mi != null and mi.layers == UNSEEN_LAYER_BIT and mi.name != &"LitCopy":
		out.append(mi)
	for child: Node in root.get_children():
		out.append_array(_unseen_meshes_under(child))
	return out


func _build_index() -> void:
	_index.clear()
	_index_built = true
	var root: Node = get_tree().current_scene
	if root == null:
		return
	_index_node(root)


func _index_node(node: Node) -> void:
	if node.is_in_group(ENEMY_GROUP) or node.is_in_group(DISGUISED_GROUP) or node.is_in_group(PICKUP_GROUP) or node is LitMoment:
		return
	var mi := node as MeshInstance3D
	if mi != null and mi.layers == UNSEEN_LAYER_BIT and mi.mesh != null:
		var box: AABB = mi.global_transform * mi.get_aabb()
		var lo: Vector2i = _cell(box.position)
		var hi: Vector2i = _cell(box.end)
		hi.x = mini(hi.x, lo.x + MAX_CELLS_PER_AXIS)
		hi.y = mini(hi.y, lo.y + MAX_CELLS_PER_AXIS)
		for cx: int in range(lo.x, hi.x + 1):
			for cz: int in range(lo.y, hi.y + 1):
				var key := Vector2i(cx, cz)
				if not _index.has(key):
					_index[key] = []
				(_index[key] as Array).append(mi)
	for child: Node in node.get_children():
		_index_node(child)


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / index_cell_m), floori(p.z / index_cell_m))


func _aabb_distance(mi: MeshInstance3D, pos: Vector3) -> float:
	var box: AABB = mi.global_transform * mi.get_aabb()
	var closest := Vector3(clampf(pos.x, box.position.x, box.end.x), clampf(pos.y, box.position.y, box.end.y), clampf(pos.z, box.position.z, box.end.z))
	return closest.distance_to(pos)
