extends Node
## Autoload "GameState". State that outlives a single scene.
## Prototype: only the F1 debug reveal. Run state (character, mods, scrap) arrives with the core loop.

var debug_reveal: bool = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_reveal"):
		set_debug_reveal(not debug_reveal)


func set_debug_reveal(enabled: bool) -> void:
	debug_reveal = enabled
	Events.debug_reveal_changed.emit(enabled)
