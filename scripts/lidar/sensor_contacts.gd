class_name SensorContacts
extends Node3D
## What the sensor currently knows about enemies: every tagged contact (Events.enemy_tagged) until
## its tag fades, and the director's fake blips (Events.fake_blip), which look exactly like real
## ones. The sensor HUD reads contacts() for brackets and edge arrows.
##
## PointCloud adds one of these as a child, so any scene with a point cloud has it. Find it by group.
## Tuning: data/pulse.json (enemy_tag_lifetime_s, fake_blip_shell_points, contact_shell_*).

## A contact's tag ran out (it was not killed). `contact` is its last record.
signal contact_faded(contact: Dictionary)

const GROUP: StringName = &"sensor_contacts"
const DATA_FILE: String = "pulse"
const ENEMY_TYPE_PROPERTY: StringName = &"enemy_type"
const DISPLAY_NAME_PROPERTY: StringName = &"display_name"
const TAG_NODE: NodePath = ^"PulseTag"
const ENEMY_GROUP: StringName = &"enemy"
## Shown when an enemy offers neither a display_name nor a PulseTag.
const UNKNOWN_NAME: String = "CONTACT"
const UNKNOWN_TYPE: StringName = &"unknown"

## Contact records by id (an enemy's instance id; fake blips count down from -1).
## Each: {id, node (Node3D or null), position, tagged_at, until, type, name, fake}
var _contacts: Dictionary[int, Dictionary] = {}
var _clock: float = 0.0
var _next_fake_id: int = -1
var _tag_lifetime: float
var _fake_shell_points: int
var _fake_radius: float
var _fake_height: float


func _ready() -> void:
	add_to_group(GROUP)
	_tag_lifetime = Data.num(DATA_FILE, "enemy_tag_lifetime_s")
	_fake_shell_points = Data.integer(DATA_FILE, "fake_blip_shell_points")
	_fake_radius = Data.num(DATA_FILE, "contact_shell_radius_m")
	_fake_height = Data.num(DATA_FILE, "contact_shell_height_m")
	Events.enemy_tagged.connect(_on_enemy_tagged)
	Events.enemy_killed.connect(_on_enemy_killed)
	Events.fake_blip.connect(_on_fake_blip)


func _process(delta: float) -> void:
	_clock += delta
	# A handful of contacts at most; this is not a loop over points.
	for id: int in _contacts.keys():
		var contact: Dictionary = _contacts[id]
		if not contact["fake"]:
			# Untyped: a freed enemy cannot be assigned to a typed variable.
			var node: Variant = contact["node"]
			if not is_instance_valid(node) or not (node as Node3D).is_inside_tree():
				_contacts.erase(id)
				continue
			contact["position"] = (node as Node3D).global_position
		if _clock >= float(contact["until"]):
			_contacts.erase(id)
			contact_faded.emit(contact)


## Seconds on this tracker's clock.
func now() -> float:
	return _clock


## Every live contact (real and fake). Each: {id, node, position, tagged_at, until, type, name, fake}.
func contacts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for contact: Dictionary in _contacts.values():
		out.append(contact)
	return out


func contact_count() -> int:
	return _contacts.size()


func is_tagged(enemy: Node) -> bool:
	return enemy != null and _contacts.has(enemy.get_instance_id())


## 1 when just tagged, falling to 0 as the tag fades.
func life_fraction(contact: Dictionary) -> float:
	var span: float = float(contact["until"]) - float(contact["tagged_at"])
	return clampf((float(contact["until"]) - _clock) / span, 0.0, 1.0) if span > 0.0 else 0.0


## The enemy's type, from its enemy_type property (docs/contracts.md), else its tag's name.
static func type_of(enemy: Node) -> StringName:
	if enemy == null:
		return UNKNOWN_TYPE
	if ENEMY_TYPE_PROPERTY in enemy:
		return StringName(str(enemy.get(ENEMY_TYPE_PROPERTY)))
	var tag: Node = enemy.get_node_or_null(TAG_NODE)
	if tag != null and DISPLAY_NAME_PROPERTY in tag:
		return StringName(str(tag.get(DISPLAY_NAME_PROPERTY)).to_lower())
	return UNKNOWN_TYPE


## The enemy's name for labels, from its display_name property, else its tag's name.
static func name_of(enemy: Node) -> String:
	if enemy == null:
		return UNKNOWN_NAME
	if DISPLAY_NAME_PROPERTY in enemy:
		return str(enemy.get(DISPLAY_NAME_PROPERTY))
	var tag: Node = enemy.get_node_or_null(TAG_NODE)
	if tag != null and DISPLAY_NAME_PROPERTY in tag:
		return str(tag.get(DISPLAY_NAME_PROPERTY))
	return UNKNOWN_NAME


func _on_enemy_tagged(enemy: Node3D, _distance: float) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var id: int = enemy.get_instance_id()
	var contact: Dictionary = _contacts.get(id, {})
	if contact.is_empty():
		contact = {"id": id, "node": enemy, "fake": false, "type": type_of(enemy), "name": name_of(enemy)}
		_contacts[id] = contact
	contact["position"] = enemy.global_position
	contact["tagged_at"] = _clock
	contact["until"] = _clock + _tag_lifetime


func _on_enemy_killed(enemy: Node3D, _position: Vector3) -> void:
	if enemy != null:
		_contacts.erase(enemy.get_instance_id())


## A blip that isn't there (the director's horror tool). It must look like a real tag: a red
## body shell in the cloud and the same HUD marker, with the name and type (so the blink rhythm)
## of an enemy that really is on the floor somewhere.
func _on_fake_blip(position: Vector3) -> void:
	var id: int = _next_fake_id
	_next_fake_id -= 1
	var enemies: Array[Node] = get_tree().get_nodes_in_group(ENEMY_GROUP)
	var like: Node = enemies.pick_random() if not enemies.is_empty() else null
	_contacts[id] = {"id": id, "node": null, "fake": true, "position": position, "tagged_at": _clock,
		"until": _clock + _tag_lifetime, "type": type_of(like), "name": name_of(like)}
	var cloud := get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	if cloud == null:
		return
	# One-off shell for one event, not per frame: the body of the enemy it copies (its model in
	# its current pose, turned as that enemy stands), else a capsule.
	var tag: PulseTag = _tag_of(like)
	var shell: PackedVector3Array
	var turn := Basis.IDENTITY
	if tag != null:
		shell = tag.body_points(_fake_shell_points)
		turn = tag.global_transform.basis
	else:
		shell = PulseTag.shell_points(_fake_radius, _fake_height, _fake_shell_points)
	for local_pos: Vector3 in shell:
		cloud.add_point(position + turn * local_pos, PointCloud.PointType.ENEMY, _tag_lifetime)


static func _tag_of(enemy: Node) -> PulseTag:
	if enemy == null or not is_instance_valid(enemy):
		return null
	for child: Node in enemy.get_children():
		if child is PulseTag:
			return child as PulseTag
	return null
