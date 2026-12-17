extends XenoTestScene
## Test: the shared contracts in docs/contracts.md exist on main, so agents can rely on them.
## Checks the Events signals declared for the vertical slice, the input actions, and the audio
## bus layout. Play (F6): prints the same checks; nothing to look at.

const SLICE_SIGNALS: PackedStringArray = [
	"threat_changed", "surge_started", "surge_ended", "fake_blip", "heat_changed",
	"objective_completed", "camera_shake_requested", "floor_completed",
]
const CORE_SIGNALS: PackedStringArray = [
	"pulse_emitted", "noise_made", "scan_started", "enemy_tagged", "enemy_killed",
	"player_damaged", "player_died", "run_started", "run_ended",
]
const INPUT_ACTIONS: PackedStringArray = [
	"move_left", "move_right", "move_up", "move_down", "fire", "pulse", "focus_beam", "ability",
	"interact", "pause", "reload", "decoy", "debug_reveal", "toggle_sweep", "debug_overlay", "dodge",
	"emote_wheel",
]
const AUDIO_BUSES: PackedStringArray = ["Master", "Music", "SFX", "Enemies", "Ambience"]


func run_checks() -> void:
	await get_tree().process_frame
	for signal_name: String in CORE_SIGNALS + SLICE_SIGNALS:
		check(Events.has_signal(signal_name), "Events has signal %s" % signal_name)
	for action: String in INPUT_ACTIONS:
		check(InputMap.has_action(action), "input action %s exists" % action)
	for bus: String in AUDIO_BUSES:
		check(AudioServer.get_bus_index(bus) >= 0, "audio bus %s exists" % bus)
	_check_signal_args()
	check(Data.has_value("characters", GameState.selected_character),
		"GameState.selected_character names a character in data/characters.json")


## Emitting with the documented argument types must reach a listener unchanged.
func _check_signal_args() -> void:
	var got: Array = []
	var listener := func(value: Variant) -> void: got.append(value)
	Events.threat_changed.connect(listener)
	Events.heat_changed.connect(listener)
	Events.objective_completed.connect(listener)
	Events.fake_blip.connect(listener)
	Events.threat_changed.emit(0.5)
	Events.heat_changed.emit(0.25)
	Events.objective_completed.emit("restore_power")
	Events.fake_blip.emit(Vector3.ONE)
	Events.threat_changed.disconnect(listener)
	Events.heat_changed.disconnect(listener)
	Events.objective_completed.disconnect(listener)
	Events.fake_blip.disconnect(listener)
	check(got == [0.5, 0.25, "restore_power", Vector3.ONE], "slice signals carry their arguments")
