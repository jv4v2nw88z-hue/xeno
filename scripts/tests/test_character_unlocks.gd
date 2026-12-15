extends XenoTestScene
## Test: character unlocks (docs/04-characters.md "Unlocks"; PLACEHOLDER rules in
## data/characters.json "<id>.unlock"). While "_unlock_all_for_playtest" is on every character is
## open. With the rules alone: WARDEN-7 from the start, Ines Varga after one act boss, Subject 9
## after two, Sgt. Okafor once his dog tags are found. The hub's select skips locked characters.
## The player's CharacterUnlockTracker records boss kills and the dog tags only during a run, and
## puts the dog tags on their floor (pump halls 2) at the farthest empty pickup spawn. Progress is
## saved and read back.
## Play (F6): nothing to see; it runs its checks headless.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const CHARACTERS: String = "characters"
const WARDEN: String = "warden_7"
const INES: String = "ines_varga"
const OKAFOR: String = "okafor"
const SUBJECT_9: String = "subject_9"
const SETTLE_FRAMES: int = 5
const SPARE_FRAMES: int = 3

var _player: Player


func run_checks() -> void:
	CharacterUnlocks.reset()
	CharacterUnlocks.ignore_playtest_flag = false
	var all_open: bool = Data.flag(CHARACTERS, CharacterUnlocks.UNLOCK_ALL_KEY)
	if all_open:
		check(CharacterUnlocks.is_unlocked(OKAFOR) and CharacterUnlocks.is_unlocked(SUBJECT_9),
			"for the playtest every character is unlocked (_unlock_all_for_playtest)")
	CharacterUnlocks.ignore_playtest_flag = true

	# The rules, from a fresh save.
	check(CharacterUnlocks.is_unlocked(WARDEN), "WARDEN-7 is open from the start")
	check(not CharacterUnlocks.is_unlocked(INES) and not CharacterUnlocks.is_unlocked(OKAFOR)
		and not CharacterUnlocks.is_unlocked(SUBJECT_9), "the other three start locked")
	check(not CharacterUnlocks.requirement_text(INES).is_empty() and not CharacterUnlocks.requirement_text(OKAFOR).is_empty(),
		"a locked character says what unlocks it (%s / %s)" % [CharacterUnlocks.requirement_text(INES), CharacterUnlocks.requirement_text(OKAFOR)])

	# The hub skips locked characters.
	var chosen: String = GameState.selected_character
	GameState.selected_character = WARDEN
	var hub := HubScreen.new()
	var seen: Dictionary = {}
	for i: int in Data.entries(CHARACTERS).size() * 2:
		seen[hub.select_character(1)] = true
	check(seen.keys() == [WARDEN], "the hub's select offers only WARDEN-7 (%s)" % ", ".join(seen.keys()))

	# Outside a run the tracker records nothing.
	_player = PLAYER_SCENE.instantiate() as Player
	_player.character_id = WARDEN
	add_child(_player)
	await wait_physics_frames(SETTLE_FRAMES)
	var tracker := _player.get_node_or_null("CharacterUnlocks") as CharacterUnlockTracker
	check(tracker != null, "the player carries a CharacterUnlockTracker")
	var boss := Node3D.new()
	boss.add_to_group(&"boss")
	add_child(boss)
	var grunt := Node3D.new()
	add_child(grunt)
	Events.enemy_killed.emit(boss, Vector3.ZERO)
	check(not CharacterUnlocks.is_unlocked(INES), "a boss dying outside a run (a test scene) counts for nothing")

	# In a run.
	tracker.force_active = true
	Events.enemy_killed.emit(grunt, Vector3.ZERO)
	check(not CharacterUnlocks.is_unlocked(INES), "an ordinary kill unlocks nothing")
	Events.enemy_killed.emit(boss, Vector3.ZERO)
	check(CharacterUnlocks.is_unlocked(INES) and not CharacterUnlocks.is_unlocked(SUBJECT_9), "the first act boss unlocks Ines")
	seen.clear()
	for i: int in Data.entries(CHARACTERS).size() * 2:
		seen[hub.select_character(1)] = true
	check(seen.has(INES) and not seen.has(OKAFOR), "and the hub now offers her too")
	Events.enemy_killed.emit(boss, Vector3.ZERO)
	check(CharacterUnlocks.is_unlocked(SUBJECT_9), "the second unlocks Subject 9 (the story's midpoint, for now)")
	boss.queue_free()
	grunt.queue_free()

	# The dog tags lie on their floor until found.
	var rule: Dictionary = Data.section(CHARACTERS, OKAFOR + ".unlock")
	var floor_id: String = String(rule["floor_id"])
	var item: String = String(rule["item"])
	check(CharacterUnlocks.items_for_floor(floor_id) == PackedStringArray([item]) and CharacterUnlocks.items_for_floor("pump_halls_01").is_empty(),
		"his dog tags belong on %s and nowhere else" % floor_id)
	var level := (load(FloorLevel.scene_path(floor_id)) as PackedScene).instantiate() as FloorLevel
	level.name = CharacterUnlockTracker.LEVEL_NODE
	add_child(level)
	for enemy: Node in get_tree().get_nodes_in_group(&"enemy"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	_player.global_position = level.get_spawn("PlayerSpawn")
	await wait_physics_frames(SPARE_FRAMES)
	var placed: Array[Pickup] = []
	tracker.item_placed.connect(func(p: Pickup) -> void: placed.append(p))
	Events.floor_entered.emit(floor_id)
	await wait_physics_frames(SPARE_FRAMES)
	check(placed.size() == 1 and placed[0].pickup_id == item and placed[0].get_parent().is_in_group(&"pickup_spawn"),
		"entering %s puts the dog tags on a pickup spawn" % floor_id)
	if placed.size() == 1:
		var tags: Pickup = placed[0]
		var farthest: float = 0.0
		for marker: Marker3D in level.get_markers(&"pickup_spawn"):
			if marker == tags.get_parent() or not PickupDrops._holds_pickup(marker):
				farthest = maxf(farthest, marker.global_position.distance_to(_player.global_position))
		check(is_equal_approx(tags.get_parent().global_position.distance_to(_player.global_position), farthest),
			"the empty one farthest from the stairs in")
		check(tags.try_collect(_player) and CharacterUnlocks.is_unlocked(OKAFOR), "picking them up unlocks Okafor")
	placed.clear()
	Events.floor_entered.emit(floor_id)
	await wait_physics_frames(SPARE_FRAMES)
	check(placed.is_empty(), "found once, they don't come back")

	# Saved for good.
	CharacterUnlocks.load_progress()
	check(CharacterUnlocks.is_unlocked(INES) and CharacterUnlocks.is_unlocked(OKAFOR) and CharacterUnlocks.is_unlocked(SUBJECT_9)
		and int(CharacterUnlocks.progress()[CharacterUnlocks.KEY_BOSSES]) == 2, "progress is saved and read back")
	check(not FileAccess.file_exists(CharacterUnlocks.DEFAULT_SAVE_PATH) or CharacterUnlocks.save_path != CharacterUnlocks.DEFAULT_SAVE_PATH,
		"tests keep to their own save file")

	hub.free()
	GameState.selected_character = chosen
	CharacterUnlocks.reset()
	CharacterUnlocks.ignore_playtest_flag = false
	_player.footsteps.set_physics_process(false)
	_player.music.set_process(false)
	level.queue_free()
	await wait_physics_frames(SPARE_FRAMES)
