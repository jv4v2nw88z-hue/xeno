class_name BossFloor
extends FloorLevel
## The act's boss floor (docs/02-core-loop.md: after floor 3 comes the act boss; winning clears the
## act). A FloorLevel whose objective is to kill the boss (kill_boss). When every Boss on the floor
## has emitted `defeated`, it sends Events.objective_completed(objective id) at once: the locked exit
## opens, and the player walks to the ExitZone and down the stairs into the next act, like any
## floor (ActClearedScreen shows ACT CLEARED meanwhile). On the run's last floor (floors.<id>.next is
## ""), or a boss floor with no ExitZone, it sends Events.floor_completed(floor_id) itself after
## boss_floor.clear_delay_s (data/levels.json), so the death burst plays out before RUN CLEARED.
## It adds a BossAmmoRestock (`restock`): ammo boxes near a low player while a boss fights
## (data/drops.json boss_restock).
## Boss floors: pump_halls_boss (Act 1, tools/gen_pump_halls_boss.py), crew_quarters_03,
## survey_labs_03 and cavern_03 (Acts 2 to 4, tools/gen_acts_2_4.py). All placeholders.

const CLEAR_DELAY_KEY: String = "boss_floor.clear_delay_s"

## Bosses on this floor still alive.
var bosses_left: int = 0
## Drops ammo near a low player during the fight.
var restock: BossAmmoRestock


func _ready() -> void:
	super._ready()
	for node: Node in find_children("*", "CharacterBody3D", true, false):
		if node is Boss:
			bosses_left += 1
			(node as Boss).defeated.connect(_on_boss_defeated)
	if bosses_left == 0:
		push_error("BossFloor %s: no Boss on the floor" % floor_id)
	restock = BossAmmoRestock.new()
	restock.name = "BossAmmoRestock"
	restock.bosses = get_bosses()
	add_child(restock)


## Every Boss on this floor (alive or not).
func get_bosses() -> Array[Boss]:
	var out: Array[Boss] = []
	for node: Node in find_children("*", "CharacterBody3D", true, false):
		if node is Boss:
			out.append(node as Boss)
	return out


## True if the boss's death ends the floor by itself: no stairs to walk (no ExitZone), or the run's
## last floor. Otherwise the floor ends at its ExitZone, as every floor does.
func ends_on_boss_death() -> bool:
	if next_floor_id(floor_id).is_empty():
		return true
	for node: Node in find_children("*", "Area3D", true, false):
		if node is ExitZone:
			return false
	return true


func _on_boss_defeated(_boss: Boss) -> void:
	bosses_left -= 1
	if bosses_left > 0 or completed:
		return
	Events.objective_completed.emit(objective_id)
	if not ends_on_boss_death():
		return
	await get_tree().create_timer(Data.num(DATA_FILE, CLEAR_DELAY_KEY), false, true).timeout
	if not completed and is_inside_tree():
		completed = true
		Events.floor_completed.emit(floor_id)
