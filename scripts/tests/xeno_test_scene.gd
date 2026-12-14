class_name XenoTestScene
extends Node3D
## Base for every scene in scenes/tests/.
## Played normally (F6) it does nothing special: the scene is a sandbox for the system.
## Started headless (tools/run_tests.ps1) it awaits run_checks(), prints a PASS/FAIL line per check
## and quits with the number of failed checks as the exit code.
##
## Subclasses override run_checks() (it may await frames) and setup() instead of _ready().

const HEADLESS_DISPLAY: String = "headless"

var _checks: int = 0
var _failures: PackedStringArray = PackedStringArray()


func _ready() -> void:
	setup()
	if is_headless():
		_run_headless.call_deferred()


func is_headless() -> bool:
	return DisplayServer.get_name() == HEADLESS_DISPLAY


## Override for scene setup that must happen in both modes.
func setup() -> void:
	pass


## Override with the checks for this system. May await frames.
func run_checks() -> void:
	await get_tree().process_frame


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("  PASS  ", message)
	else:
		_failures.append(message)
		printerr("  FAIL  ", message)


func wait_physics_frames(count: int) -> void:
	for _i: int in count:
		await get_tree().physics_frame


func _run_headless() -> void:
	print("TEST ", scene_file_path)
	await run_checks()
	print("RESULT %s: %d checks, %d failed" % [scene_file_path, _checks, _failures.size()])
	get_tree().quit(_failures.size())
