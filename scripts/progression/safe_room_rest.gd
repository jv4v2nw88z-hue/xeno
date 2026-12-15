class_name SafeRoomRest
extends Node
## The safe room between floors (docs/02-core-loop.md: explore a floor, then a safe room where you
## pick 1 of 3 mods, then the next floor). Every floor ends in a safe room behind its locked exit,
## with the stairs down beyond it (Agent 4's layout; its SafeZone Area3D is in group "safe_room").
## The first time the player walks into it on a floor (not while descending):
##   - the lights come on: a silent, free pulse from the room's middle paints it with long-lasting
##     dots (light_range_m, light_dot_lifetime_s), so it reads as a lit room;
##   - rest: health up to heal_to_fraction of max, ammo_magazines more magazines of reserve, the
##     battery up to battery_refill_to_pct, heat vented by heat_vent;
##   - a banner says what you got (doesn't pause);
##   - with pick_here, a pick that would fall due on this floor opens here (paused) instead of after
##     the stairs (RunUpgrades.claim_pick_now()).
## RunUpgrades adds it and keeps it. Placeholder: the room is the generator's plain safe room, not
## lit or dressed; every number and line is in data/safe_room.json and is a placeholder.

signal rested(zone: Area3D)

const DATA_FILE: String = "safe_room"
const ZONE_GROUP: StringName = &"safe_room"

## Rests so far this run (tests and debug).
var rests: int = 0
## What the last rest gave: keys health, rounds, battery_pct, heat.
var last_rest: Dictionary = {}
var light: PulseEmitter

var _upgrades: RunUpgrades
## Instance ids of the zones already used on this floor.
var _used: Dictionary[int, bool] = {}


func setup(upgrades: RunUpgrades) -> void:
	_upgrades = upgrades


func _ready() -> void:
	light = PulseEmitter.new()
	light.name = "SafeRoomLight"
	light.silent = true
	light.uses_battery = false
	light.ignore_cooldown = true
	add_child(light)
	Events.floor_entered.connect(_on_floor_entered)
	_hook_zones.call_deferred()


func enabled() -> bool:
	return Data.flag(DATA_FILE, "enabled")


## The player walked into `zone`: rest there, once per zone and floor. Public so tests (and a
## future generator) can call it straight. Returns true if it rested.
func enter_zone(zone: Area3D) -> bool:
	if not enabled() or zone == null or _used.has(zone.get_instance_id()):
		return false
	var player: Player = _upgrades.player if _upgrades != null else null
	if player == null or not is_instance_valid(player) or player.dead or player.descending:
		return false
	if GameState.run_state != GameState.RunState.RUNNING:
		return false
	_used[zone.get_instance_id()] = true
	rests += 1
	_light_room(zone, player)
	last_rest = _rest(player)
	if _upgrades.show_screens:
		_upgrades.screen.show_banner(Data.text(DATA_FILE, "banner_title"), _rest_text(last_rest))
	if Data.flag(DATA_FILE, "pick_here"):
		_upgrades.claim_pick_now.call_deferred()
	rested.emit(zone)
	return true


func _rest(player: Player) -> Dictionary:
	var out: Dictionary = {"health": 0.0, "rounds": 0, "battery_pct": 0.0, "heat": 0.0}
	var heal_to: float = player.max_health * Data.num(DATA_FILE, "heal_to_fraction")
	if player.health < heal_to:
		out["health"] = player.heal(heal_to - player.health)
	if player.gun != null:
		out["rounds"] = player.gun.add_ammo(player.gun.magazine_size * Data.integer(DATA_FILE, "ammo_magazines"))
	var emitter: PulseEmitter = player.emitter
	var battery_to: float = Data.num(DATA_FILE, "battery_refill_to_pct")
	if emitter != null and emitter.battery_pct < battery_to:
		out["battery_pct"] = emitter.add_battery(battery_to - emitter.battery_pct)
	if player.heat != null:
		out["heat"] = player.heat.vent(Data.num(DATA_FILE, "heat_vent"))
	return out


func _rest_text(rest: Dictionary) -> String:
	var parts := PackedStringArray()
	if float(rest["health"]) > 0.0:
		parts.append(Data.text(DATA_FILE, "text_health") % roundi(float(rest["health"])))
	if int(rest["rounds"]) > 0:
		parts.append(Data.text(DATA_FILE, "text_rounds") % int(rest["rounds"]))
	if float(rest["battery_pct"]) > 0.0:
		parts.append(Data.text(DATA_FILE, "text_battery") % roundi(float(rest["battery_pct"])))
	if float(rest["heat"]) > 0.0:
		parts.append(Data.text(DATA_FILE, "text_heat"))
	var got: String = ", ".join(parts) if not parts.is_empty() else Data.text(DATA_FILE, "text_nothing")
	return Data.text(DATA_FILE, "banner_text") % got


func _light_room(zone: Area3D, player: Player) -> void:
	var at: Vector3 = zone.global_position
	at.y = player.global_position.y
	light.global_position = at
	light.range_m = Data.num(DATA_FILE, "light_range_m")
	light.dot_lifetime = Data.num(DATA_FILE, "light_dot_lifetime_s")
	light.try_pulse()


func _on_floor_entered(_floor_id: String) -> void:
	_used.clear()
	_hook_zones.call_deferred()


## Connects to every safe zone in this run (they come and go with the floors).
func _hook_zones() -> void:
	if not is_inside_tree():
		return
	var scope: Node = _scope()
	for node: Node in get_tree().get_nodes_in_group(ZONE_GROUP):
		if not node is Area3D or (scope != null and not scope.is_ancestor_of(node)):
			continue
		var zone := node as Area3D
		if not zone.body_entered.is_connected(_on_body_entered):
			zone.body_entered.connect(_on_body_entered.bind(zone))


func _on_body_entered(body: Node3D, zone: Area3D) -> void:
	if _upgrades != null and body == _upgrades.player:
		enter_zone(zone)


## The run scene: RunUpgrades' parent.
func _scope() -> Node:
	if _upgrades != null and _upgrades.get_parent() != null:
		return _upgrades.get_parent()
	return null
