extends Node
## Opens one in-run menu over a live run, for screenshots with tools/godot/ui_shot.gd (compare with
## docs/references/hub-reference.png). Load tools/godot/ui_gallery.tscn and call one of the show_*
## methods, for example:
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##     -s res://tools/godot/ui_shot.gd -- res://tools/godot/ui_gallery.tscn out.png call=show_pause
## Screens: show_pause (with the settings in it), show_upgrade_pick, show_loadout, show_act_cleared,
## show_act_card, show_ending, show_death (the death flash, then the run summary), show_hud.
## Not a test and not part of the game; nothing here is tuning.

const RUN_SCENE: String = "res://scenes/run/run_grey_box.tscn"
## A plausible save between acts for the loadout screen (shape of RunSave; numbers are only for
## the picture).
const SHOT_SAVE_FLOOR: String = "pump_halls_01"

var run: RunScene


func _ready() -> void:
	run = (load(RUN_SCENE) as PackedScene).instantiate() as RunScene
	add_child(run)


func show_hud() -> void:
	pass


func show_pause() -> void:
	_pause_menu().open()


func show_upgrade_pick() -> void:
	var upgrades := find_children("*", "RunUpgrades", true, false)[0] as RunUpgrades
	# One upgrade of each rarity, so the three card colours show.
	var offers: Array[Dictionary] = []
	for rarity_id: String in UpgradeRules.rarity_ids():
		for id: String in UpgradeRules.ids():
			if UpgradeRules.rarity(id) == rarity_id and UpgradeRules.is_built(id) and not UpgradeRules.is_story_only(id):
				offers.append({UpgradeRules.OFFER_ID: id, UpgradeRules.OFFER_LEVEL: 1, UpgradeRules.OFFER_NEW: true})
				break
		if offers.size() == 3:
			break
	upgrades.current_offers = offers
	upgrades.screen.show_pick(offers, 1, Data.integer(UpgradeRules.DATA_FILE, "picks.max_held"), true)


func show_loadout() -> void:
	run.loadout.open({
		RunSave.KEY_VERSION: RunSave.VERSION,
		RunSave.KEY_FLOOR: SHOT_SAVE_FLOOR,
		RunSave.KEY_ACT: ActRules.act_of(SHOT_SAVE_FLOOR),
		RunSave.KEY_CLEARED_ACT: 1,
		RunSave.KEY_CHARACTER: GameState.selected_character,
		RunSave.KEY_HEAT_LEVEL: 0,
		RunSave.KEY_PLAYER: {
			"health": 64.0, "max_health": 100.0, "weapon": "assault_rifle", "magazine": 18, "reserve": 60,
			"battery_pct": 71.0, "battery_max": 100.0, "heat": 10.0, "heat_max": 100.0, "decoys": 1,
		},
		RunSave.KEY_UPGRADES: {"levels": {}, "story": [], "pick_pending": false},
		RunSave.KEY_STATS: {"data": 37},
	})


func show_act_cleared() -> void:
	_act_screen().show_banner(1, "THE FOREMAN", false)


func show_act_card() -> void:
	_act_screen().show_card(1, 2)


func show_ending() -> void:
	run.ending.open()


func show_death() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Player
	player.take_damage(player.max_health * 10.0, player.global_position + Vector3.FORWARD)


func _pause_menu() -> PauseMenu:
	return find_children("*", "PauseMenu", true, false)[0] as PauseMenu


func _act_screen() -> ActClearedScreen:
	return run.get_node(RunScene.ACT_SCREEN_NODE) as ActClearedScreen
