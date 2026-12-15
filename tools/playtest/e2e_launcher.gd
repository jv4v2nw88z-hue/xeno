extends Node
## Starts the end-to-end playtest bot (tools/playtest/e2e_bot.gd): puts it under the root, where it
## outlives every scene change, and leaves. See e2e_bot.gd for the options.

const BOT_SCRIPT: String = "res://tools/playtest/e2e_bot.gd"


func _ready() -> void:
	var bot: Node = (load(BOT_SCRIPT) as GDScript).new()
	bot.name = "E2EBot"
	get_tree().root.add_child.call_deferred(bot)
