class_name BossFloor
extends FloorLevel
## The act's boss floor (docs/02-core-loop.md: after floor 3 comes the act boss; winning clears the
## act). A FloorLevel whose objective is to kill the boss: there is no exit to walk to. When every
## Boss on the floor has emitted `defeated`, it sends Events.objective_completed(objective id) at
## once and Events.floor_completed(floor_id) after boss_floor.clear_delay_s (data/levels.json), so
## the death burst plays out before the run summary. The boss floor is the act's last floor
## (floors.<id>.next is ""), so RunScene ends the run as cleared: ACT CLEARED.
## The first one: pump_halls_boss (scenes/levels/pump_halls_boss.tscn, tools/gen_pump_halls_boss.py).

const CLEAR_DELAY_KEY: String = "boss_floor.clear_delay_s"

## Bosses on this floor still alive.
var bosses_left: int = 0


func _ready() -> void:
	super._ready()
	for node: Node in find_children("*", "CharacterBody3D", true, false):
		if node is Boss:
			bosses_left += 1
			(node as Boss).defeated.connect(_on_boss_defeated)
	if bosses_left == 0:
		push_error("BossFloor %s: no Boss on the floor" % floor_id)


## Every Boss on this floor (alive or not).
func get_bosses() -> Array[Boss]:
	var out: Array[Boss] = []
	for node: Node in find_children("*", "CharacterBody3D", true, false):
		if node is Boss:
			out.append(node as Boss)
	return out


func _on_boss_defeated(_boss: Boss) -> void:
	bosses_left -= 1
	if bosses_left > 0 or completed:
		return
	Events.objective_completed.emit(objective_id)
	await get_tree().create_timer(Data.num(DATA_FILE, CLEAR_DELAY_KEY), false, true).timeout
	if not completed and is_inside_tree():
		completed = true
		Events.floor_completed.emit(floor_id)
