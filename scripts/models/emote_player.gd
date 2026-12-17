class_name EmotePlayer
extends Node
## Plays an emote (data/emotes.json slots) on a skinned CharacterRig: the slot's EmoteClip is
## retargeted onto the rig's skeleton (EmoteRetarget) the first time it plays, kept per model in a
## shared cache, added to the model's AnimationPlayer as "emotes/<id>" and played as the rig's
## one-shot "emote" (CharacterRig.play_clip). A looping emote plays until cancelled, the backflip
## once. While it plays the weapon is hidden and SkinnedPose leaves the arms to the clip
## (data/models.json skinned_extras.arms_free).
##
## With a player set (PlayerAvatar does it in a run) it stops when the player moves faster than
## cancel.move_above_mps, presses one of cancel.actions, gets hit (then the hit flinch plays) or
## dies. Without one (tests, previews) only stop() ends a looping emote.
## Sits under the rig's owner; EmoteWheel finds it in the "emote_player" group.

const EMOTES_FILE: String = "emotes"
const GROUP: StringName = &"emote_player"
const LIBRARY: StringName = &"emotes"
## The rig's one-shot state while an emote plays (data/models.json skinned_extras.arms_free).
const STATE: String = "emote"

## Retargeted Animations by "<model scene path>|<emote id>", shared by every rig of the same model.
static var _cache: Dictionary = {}

var rig: CharacterRig
var player: Player
## The emote id playing now; empty when none.
var playing: String = ""


func _ready() -> void:
	add_to_group(GROUP)


func setup(rig_: CharacterRig, player_: Player) -> void:
	rig = rig_
	player = player_
	if not Events.player_damaged.is_connected(_on_player_damaged):
		Events.player_damaged.connect(_on_player_damaged)


## The data/emotes.json slot for `id`; empty when there is none.
static func slot(id: String) -> Dictionary:
	for entry: Variant in Data.list(EMOTES_FILE, "slots"):
		var d := entry as Dictionary
		if str(d.get("id", "")) == id:
			return d
	return {}


## The slot ids in wheel order.
static func ids() -> PackedStringArray:
	var out := PackedStringArray()
	for entry: Variant in Data.list(EMOTES_FILE, "slots"):
		out.append(str((entry as Dictionary).get("id", "")))
	return out


## Whether the rig can play emotes now (a skinned model that is alive).
func can_play() -> bool:
	return rig != null and is_instance_valid(rig) and rig.skinned and not rig.dead and rig.clip_mixer() != null \
		and (player == null or not player.dead)


## Plays emote `id`. False (and nothing plays) when the rig can't or the clip can't be built.
func play(id: String) -> bool:
	if not can_play():
		return false
	var data: Dictionary = slot(id)
	if data.is_empty():
		return false
	var clip_name := StringName("%s/%s" % [LIBRARY, id])
	var mixer: AnimationMixer = rig.clip_mixer()
	if not mixer.has_animation(clip_name):
		var animation: Animation = animation_for(id)
		if animation == null:
			return false
		if not mixer.has_animation_library(LIBRARY):
			mixer.add_animation_library(LIBRARY, AnimationLibrary.new())
		mixer.get_animation_library(LIBRARY).add_animation(StringName(id), animation)
	var loop: bool = bool(data.get("loop", false))
	var seconds: float = INF if loop else mixer.get_animation(clip_name).length
	if not rig.play_clip(STATE, clip_name, seconds, Data.num(EMOTES_FILE, "blend_s")):
		return false
	playing = id
	_set_weapon_shown(false)
	Events.emote_started.emit(id)
	return true


## Stops the emote playing now (the walk comes back); nothing when none plays.
func stop() -> void:
	if playing.is_empty():
		return
	var id: String = playing
	playing = ""
	_set_weapon_shown(true)
	if rig != null and is_instance_valid(rig) and rig.action_state == STATE:
		rig.stop_action()
	Events.emote_ended.emit(id)


## The retargeted Animation of emote `id` for this rig's model (built once per model and emote).
func animation_for(id: String) -> Animation:
	# Keyed by model and mixer too: the tree and the player can root their tracks at different nodes.
	var key: String = "%s|%s|%s" % [rig.model.scene_file_path if rig.model != null else "", rig.clip_mixer().get_class(), id]
	if _cache.has(key):
		return _cache[key]
	var data: Dictionary = slot(id)
	var clip := load(str(data.get("clip", ""))) as EmoteClip
	if clip == null:
		push_error("EmotePlayer: no EmoteClip for emote '%s'" % id)
		return null
	var mixer: AnimationMixer = rig.clip_mixer()
	var root: Node = mixer.get_node(mixer.root_node)
	var prefix: String = str(root.get_path_to(rig.skeleton))
	var animation: Animation = EmoteRetarget.build(clip, rig.skeleton, prefix, bool(data.get("loop", false)))
	if animation != null:
		_cache[key] = animation
	return animation


func _physics_process(_delta: float) -> void:
	if playing.is_empty():
		return
	# The rig finished a one-shot emote, or something else (a death, another one-shot) took over.
	if rig == null or not is_instance_valid(rig) or rig.dead or rig.action_state != STATE:
		stop()
		return
	if player == null:
		return
	if player.dead or _wants_to_act():
		stop()
		return
	var flat := Vector3(player.velocity.x, 0.0, player.velocity.z)
	if flat.length() > Data.num(EMOTES_FILE, "cancel.move_above_mps"):
		stop()


## True when the player pressed one of cancel.actions (fire only once the wheel lets go of it).
func _wants_to_act() -> bool:
	for action: String in Data.texts(EMOTES_FILE, "cancel.actions"):
		if not InputMap.has_action(action) or not Input.is_action_pressed(action):
			continue
		if action == "fire" and EmoteWheel.blocks_fire():
			continue
		return true
	return false


func _on_player_damaged(_amount: float, _health: float, _source_position: Vector3) -> void:
	if playing.is_empty() or player == null:
		return
	stop()
	# PlayerAvatar's flinch came first and was refused while the emote held the rig: play it now.
	rig.play_action(CharacterRig.ANIM_HIT)


func _set_weapon_shown(shown: bool) -> void:
	if rig != null and is_instance_valid(rig) and rig.mount != null:
		rig.mount.visible = shown


func _exit_tree() -> void:
	if Events.player_damaged.is_connected(_on_player_damaged):
		Events.player_damaged.disconnect(_on_player_damaged)
