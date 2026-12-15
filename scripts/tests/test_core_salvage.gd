extends XenoTestScene
## Test: where salvaged data comes from and what the hub's rooms and perks do in a run
## (docs/06-progression.md, data/run.json "salvage", data/hub.json). Kills pay by enemy type,
## objectives and floors pay, clearing the act pays and finds its story log; dying keeps
## death_keep_fraction. Owned rooms and perks become run modifiers: the run scene's player starts
## with more health, speed, dodge recharge and reserve ammo, and salvage_mult scales every gain.
## Uses its own save file (XenoTestScene) and doesn't change scene.
## Play (F6): nothing to see; it drives GameState directly.

const RUN_SCENE: PackedScene = preload("res://scenes/run/run_grey_box.tscn")
const SETTLE_FRAMES: int = 10
const LAST_FLOOR: String = "pump_halls_03"
## The act 1 boss floor: its next floor is in act 2, so finishing it clears act 1.
const ACT_END_FLOOR: String = "pump_halls_boss"
const FIRST_FLOOR: String = "pump_halls_01"
const CHARACTER: String = "warden_7"
const SALVAGE_PERK: String = "w_scavenger"
const EPSILON: float = 0.001

var _salvaged: Array[Dictionary] = []
var _logs: PackedStringArray = PackedStringArray()


func setup() -> void:
	GameState.scene_changes_enabled = false


func run_checks() -> void:
	await get_tree().process_frame
	Events.data_salvaged.connect(func(amount: int, source: String) -> void:
		_salvaged.append({"amount": amount, "source": source}))
	Events.story_log_found.connect(func(id: String) -> void: _logs.append(id))
	var meta: Dictionary = GameState.meta
	check(meta["data_banked"] == 0 and (meta["rooms"] as Array).is_empty(), "a fresh save has no data and no rooms")
	check(_has_start_log(meta), "the \"start\" story logs are known from the first boot")

	# Kills pay by enemy type; any other type pays the default.
	check(HubRules.salvage_for_kill("stalker") == Data.integer("run", "salvage.per_kill.stalker"), "a Stalker pays its own amount")
	check(HubRules.salvage_for_kill("not_an_enemy") == Data.integer("run", "salvage.per_kill.default"), "an unlisted type pays the default")

	# A cleared act: kills, objectives, floors and the act bonus.
	GameState.selected_character = CHARACTER
	GameState.begin_run()
	var fake := _FakeEnemy.new()
	fake.enemy_type = &"stalker"
	Events.enemy_killed.emit(fake, Vector3.ZERO)
	Events.objective_completed.emit("extract_log")
	Events.floor_completed.emit(LAST_FLOOR)
	var expected: int = Data.integer("run", "salvage.per_kill.stalker") + Data.integer("run", "salvage.per_objective") \
		+ Data.integer("run", "salvage.per_floor")
	check(GameState.run_data == expected, "kill + objective + floor = %d data (got %d)" % [expected, GameState.run_data])
	check(_salvaged.size() == 3 and _salvaged[0]["source"] == "kills" and _salvaged[1]["source"] == "objectives",
		"each gain is announced with its source (Events.data_salvaged)")
	check(_logs.has("survey_extract"), "the objective's story log is found during the run")
	check(GameState.run_act == 1, "finishing pump_halls_03 records act 1")
	check(int(GameState.run_data_sources["act"]) == 0 and not _logs.has("act_one_done"), "a floor inside the act doesn't clear it")
	Events.floor_completed.emit(ACT_END_FLOOR)
	expected += Data.integer("run", "salvage.per_floor") + Data.integer("run", "salvage.act_clear")
	check(_logs.has("act_one_done"), "finishing the act's last floor finds the act's log at once")
	GameState.end_run(true)
	var summary: Dictionary = GameState.last_summary
	check(summary["data"] == expected and summary["data_kept"] == expected and meta["data_banked"] == expected,
		"clearing the act adds the act bonus and keeps it all (%d)" % expected)
	check(int((summary["data_sources"] as Dictionary)["act"]) == Data.integer("run", "salvage.act_clear"), "the summary says where the data came from")
	check((summary["logs_found"] as Array).has("act_one_done") and (meta["logs_found"] as Array).has("act_one_done"),
		"clearing act 1 finds its log, and it is kept")
	check((meta["logs_found"] as Array).has("crew_roster"), "a \"runs:1\" log is found after the first run")
	check(RunSummary.summary_text(summary).contains("KILLS %d" % Data.integer("run", "salvage.per_kill.stalker")),
		"the run summary lists the data by source")
	fake.free()

	# Dying keeps death_keep_fraction of the run's data.
	var bank_before: int = int(meta["data_banked"])
	GameState.begin_run()
	Events.floor_completed.emit(FIRST_FLOOR)
	var earned: int = GameState.run_data
	GameState.end_run(false)
	var kept: int = floori(earned * Data.num("run", "salvage.death_keep_fraction"))
	check(int(meta["data_banked"]) == bank_before + kept and GameState.last_summary["data_kept"] == kept,
		"dying banks %d of %d" % [kept, earned])
	check(not (GameState.last_summary["logs_found"] as Array).has("act_one_done"), "a log is found once only")

	# Events outside a run pay nothing (test scenes, the hub).
	var outside: int = int(meta["data_banked"])
	Events.objective_completed.emit("restore_power")
	check(int(meta["data_banked"]) == outside and GameState.run_data == earned, "nothing is earned outside a run")

	# Rooms and perks become run modifiers.
	meta["data_banked"] = 1000
	var built: bool = GameState.buy_room("med_bay")
	built = GameState.buy_perk(CHARACTER, "w_plating_1") and built
	built = GameState.buy_perk(CHARACTER, "w_mag_rack") and built
	built = GameState.buy_perk(CHARACTER, SALVAGE_PERK) and built
	check(built, "the med bay and three perks can be bought with enough data")
	var mods: Dictionary = HubRules.modifiers(meta, CHARACTER)
	var health_add: float = float(HubRules.room("med_bay")["effect"]["max_health_add"]) \
		+ float(HubRules.perk(CHARACTER, "w_plating_1")["effect"]["max_health_add"])
	check(absf(float(mods["max_health_add"]) - health_add) < EPSILON, "health from rooms and perks adds up (+%d)" % roundi(health_add))
	check(absf(float(mods["salvage_mult"]) - float(HubRules.perk(CHARACTER, SALVAGE_PERK)["effect"]["salvage_mult"])) < EPSILON,
		"salvage_mult comes from the perk")
	var other: Dictionary = HubRules.modifiers(meta, "ines_varga")
	check(absf(float(other["max_health_add"]) - float(HubRules.room("med_bay")["effect"]["max_health_add"])) < EPSILON,
		"rooms help every character, perks only their own")

	# The run scene applies them to its player.
	var run := RUN_SCENE.instantiate() as RunScene
	var player := run.get_node("Player") as Player
	player.character_id = CHARACTER
	add_child(run)
	player.sweep.enabled = false
	await wait_physics_frames(SETTLE_FRAMES)
	var base_health: float = Data.num("characters", CHARACTER + ".max_health")
	check(is_equal_approx(player.max_health, base_health + health_add) and is_equal_approx(player.health, player.max_health),
		"the run's player starts with %d health (base %d)" % [roundi(player.max_health), roundi(base_health)])
	var reserve_add: int = roundi(float(HubRules.perk(CHARACTER, "w_mag_rack")["effect"]["ammo_reserve_add"]))
	var weapon: String = Data.text("characters", CHARACTER + ".starting_weapon")
	var base_reserve: int = mini(Data.integer("weapons", weapon + ".reserve_start"), Data.integer("weapons", weapon + ".reserve_max"))
	check(player.gun.reserve == base_reserve + reserve_add, "and %d more rounds in reserve (%d)" % [reserve_add, player.gun.reserve])
	var drifter_pay: int = HubRules.salvage_for_kill("drifter")
	var before: int = GameState.run_data
	var gain: int = GameState.add_data(drifter_pay, GameState.SOURCE_KILLS)
	check(gain == roundi(drifter_pay * float(mods["salvage_mult"])) and GameState.run_data == before + gain,
		"salvage_mult scales a gain (%d -> %d)" % [drifter_pay, gain])
	run.queue_free()
	await get_tree().process_frame
	GameState.run_state = GameState.RunState.NONE
	GameState.scene_changes_enabled = true


func _has_start_log(meta: Dictionary) -> bool:
	for entry: Dictionary in HubRules.logs():
		if entry["found"] == "start" and not (meta["logs_found"] as Array).has(entry["id"]):
			return false
	return true


## Stands in for a killed enemy: GameState only reads enemy_type.
class _FakeEnemy:
	extends Node3D
	var enemy_type: StringName = &""
