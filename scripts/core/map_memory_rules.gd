class_name MapMemoryRules
extends RefCounted
## Map memory in the meta save (docs/06-progression.md, "Between runs"): which rooms of which floors
## were scanned in some run. Plain functions on the meta Dictionary, like HubRules and ShopRules, so
## GameState only merges and reads it. Tuning: data/map_memory.json.
##
## meta["map_memory"] = {floor_id: [room_name, ...]}. A room is named by its node name in the floor
## (floors are hand-built, so the name is the same on every visit). MapMemory records and shows.

const KEY: String = "map_memory"
const DATA_FILE: String = "map_memory"


## The empty memory for a fresh meta save.
static func empty_meta() -> Dictionary:
	return {KEY: {}}


## Copies the memory from a parsed save into `meta`, keeping only text room names.
static func read_meta(meta: Dictionary, parsed: Dictionary) -> void:
	var out: Dictionary = {}
	var saved: Variant = parsed.get(KEY)
	if saved is Dictionary:
		for floor_id: Variant in saved:
			var rooms: Variant = saved[floor_id]
			if not (floor_id is String and rooms is Array):
				continue
			var names: Array = []
			for room: Variant in rooms:
				if room is String and not names.has(room):
					names.append(room)
			out[floor_id] = names
	meta[KEY] = out


## Whether the memory is on (data/map_memory.json enabled).
static func enabled() -> bool:
	return Data.flag(DATA_FILE, "enabled")


## The rooms of `floor_id` remembered in `meta`.
static func rooms(meta: Dictionary, floor_id: String) -> PackedStringArray:
	var memory: Dictionary = meta.get(KEY, {})
	return PackedStringArray(memory.get(floor_id, []))


static func remembers(meta: Dictionary, floor_id: String, room_name: String) -> bool:
	return rooms(meta, floor_id).has(room_name)


## Rooms remembered over every floor.
static func count(meta: Dictionary) -> int:
	var total: int = 0
	var memory: Dictionary = meta.get(KEY, {})
	for floor_id: Variant in memory:
		total += (memory[floor_id] as Array).size()
	return total


## Adds room `room_name` of `floor_id` to `meta`. False if it was already there or the save is at
## data/map_memory.json max_rooms.
static func remember(meta: Dictionary, floor_id: String, room_name: String) -> bool:
	if floor_id.is_empty() or room_name.is_empty() or remembers(meta, floor_id, room_name):
		return false
	if count(meta) >= Data.integer(DATA_FILE, "max_rooms"):
		return false
	if not meta.get(KEY) is Dictionary:
		meta[KEY] = {}
	var memory: Dictionary = meta[KEY]
	if not memory.get(floor_id) is Array:
		memory[floor_id] = []
	(memory[floor_id] as Array).append(room_name)
	return true
