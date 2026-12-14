extends XenoTestScene
## Test: the hub's character select. Left / right walks through every character in
## data/characters.json, wraps round, stores the choice in GameState.selected_character and shows
## its display name. Play (F6): the hub itself; press A / D to change character.

const HUB_SCENE: PackedScene = preload("res://scenes/hub/hub.tscn")
const CHARACTERS_FILE: String = "characters"

var _hub: HubScreen


func setup() -> void:
	_hub = HUB_SCENE.instantiate() as HubScreen
	add_child(_hub)


func run_checks() -> void:
	await get_tree().process_frame
	var before: String = GameState.selected_character
	var ids: PackedStringArray = Data.entries(CHARACTERS_FILE)
	check(not ids.is_empty(), "data/characters.json lists characters")
	check(ids.has(GameState.DEFAULT_CHARACTER), "the default character is in data/characters.json")
	var private_keys: int = 0
	for id: String in ids:
		if id.begins_with("_"):
			private_keys += 1
	check(private_keys == 0, "Data.entries skips _doc and other private keys")

	var seen: Dictionary = {}
	for i: int in ids.size():
		seen[_hub.select_character(1)] = true
	check(seen.size() == ids.size(), "stepping right visits every character once per lap")
	check(GameState.selected_character == before, "a full lap wraps back to the start")
	_hub.select_character(-1)
	_hub.select_character(1)
	check(GameState.selected_character == before, "left then right returns to the same character")

	var label := _hub.find_child("Character", true, false) as Label
	var name_path: String = GameState.selected_character + ".display_name"
	check(label != null and label.text.contains(Data.text(CHARACTERS_FILE, name_path)),
		"the hub shows the chosen character's display name")
	GameState.selected_character = before
