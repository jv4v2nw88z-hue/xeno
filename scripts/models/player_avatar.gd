class_name PlayerAvatar
extends Node3D
## The player's visible body: puts a CharacterRig for the player's character under its aim Pivot,
## hides the old stand-in capsule and gun box, and plays the rig's animations from what the player
## does (Gun signals, pulses, floors, death; and, where the model has the clips, hits, abilities and
## the stairs). The tracer starts at the model's muzzle; the shot itself
## still starts at the Gun node, so aiming and hits are unchanged. A small lamp lights the model,
## since the world has no ambient light. The model's meshes are also on render layer 3 ("avatar")
## and the lamp lights that layer only, so it never lights the lit copies of monsters and props:
## near the player that is the close light's job (PlayerLight, data/fx.json lit.player).
## Sits at Player/Pivot/Avatar. Tuning: data/models.json.

const DATA_FILE: String = "models"
const SEEN_LAYER: int = 1
const AVATAR_LAYER: int = 1 << 2
const SKIN_KEY: String = "skin"
const STAND_IN_NODES: PackedStringArray = ["Body", "Gun"]

var rig: CharacterRig
var lamp: OmniLight3D
## Plays the emote wheel's emotes on the rig (data/emotes.json).
var emotes: EmotePlayer
var _player: Player
var _gun: Gun
var _was_dodging: bool = false


func _ready() -> void:
	_player = owner as Player
	if _player == null:
		_player = get_parent().get_parent() as Player
	if _player == null:
		push_error("PlayerAvatar: needs to sit under a Player's Pivot")
		return
	# The player sets up its gun in its own _ready, which runs after this one.
	_player.ready.connect(_build, CONNECT_ONE_SHOT)


func _build() -> void:
	_gun = _player.gun
	var pivot := get_parent() as Node3D
	for stand_in: String in STAND_IN_NODES:
		var node := pivot.get_node_or_null(stand_in) as Node3D
		if node != null:
			node.visible = false
	rig = CharacterRig.new()
	rig.name = "Rig"
	add_child(rig)
	var mount: Vector3 = _gun.position if _gun != null else CharacterRig._vec(Data.floats(DATA_FILE, "default_mount_m"))
	rig.build(_rig_id(_player.character_id), _gun.weapon_id, mount)
	_build_lamp()
	_wear_look()
	_tag_avatar_layer()
	if _gun != null:
		_gun.tracer_origin = rig.muzzle
		_gun.shot_fired.connect(func(_from: Vector3, _to: Vector3, _hit: bool) -> void: rig.play_fire())
		_gun.reload_started.connect(rig.play_reload)
		_gun.weapon_changed.connect(_on_weapon_changed)
	Events.pulse_emitted.connect(_on_pulse)
	Events.floor_entered.connect(_on_floor_entered)
	Events.player_died.connect(_on_player_died)
	Events.player_damaged.connect(_on_player_damaged)
	if _player.abilities != null:
		_player.abilities.ability_used.connect(_on_ability_used)
	emotes = EmotePlayer.new()
	emotes.name = "Emotes"
	emotes.setup(rig, _player)
	add_child(emotes)


## Dresses the rig in the character's equipped outfit and weapon skin (ShopRules.look). The skin
## belongs to the character's own weapon, so a picked-up weapon shows its own finish.
func _wear_look() -> void:
	var look: Dictionary = ShopRules.look(GameState.meta, _player.character_id)
	if rig.weapon_id != ShopRules.weapon_of(_player.character_id):
		look.erase(SKIN_KEY)
	rig.wear_look(look)


## The rig for a character id; a character the models file doesn't know yet gets WARDEN-7's.
static func _rig_id(id: String) -> String:
	return id if Data.has_value(DATA_FILE, "characters." + id) else Data.text(DATA_FILE, "fallback_character")


func _build_lamp() -> void:
	lamp = OmniLight3D.new()
	lamp.name = "Lamp"
	lamp.light_energy = Data.num(DATA_FILE, "light_energy")
	lamp.omni_range = Data.num(DATA_FILE, "light_range_m")
	lamp.light_color = Data.color(DATA_FILE, "light_color")
	lamp.light_cull_mask = AVATAR_LAYER
	lamp.shadow_enabled = false
	lamp.position = CharacterRig._vec(Data.floats(DATA_FILE, "light_offset_m"))
	add_child(lamp)


func _on_weapon_changed(id: String) -> void:
	rig.set_weapon(id)
	_wear_look()
	_tag_avatar_layer()
	_gun.tracer_origin = rig.muzzle


func _on_pulse(_origin: Vector3, _noise_radius: float, source: Node) -> void:
	if source != null and (source == _player or _player.is_ancestor_of(source)):
		rig.play_pulse()


func _on_floor_entered(_floor_id: String) -> void:
	rig.play_equip()


func _on_player_died(_position: Vector3) -> void:
	rig.play_death()


## Extra clips (data/models.json skinned_extras): a hit flinch, the ability clips, the stairs. Each
## plays only where the character's model has the clip.
func _on_player_damaged(_amount: float, _health: float, _source_position: Vector3) -> void:
	rig.play_action(CharacterRig.ANIM_HIT)


func _on_ability_used(kind: String) -> void:
	rig.play_action(CharacterRig.ANIM_ABILITY_PREFIX + kind)


func _process(_delta: float) -> void:
	if rig != null and _player != null:
		rig.descending = _player.descending
		var dodging: bool = _player.is_dodging()
		if dodging and not _was_dodging:
			rig.play_dodge(_player.dodge_s)
		_was_dodging = dodging


## Puts the model's seen meshes on the avatar layer too (stand-ins on the unseen layer stay as they are).
func _tag_avatar_layer() -> void:
	for mi: MeshInstance3D in rig.meshes():
		if mi.layers & SEEN_LAYER:
			mi.layers = SEEN_LAYER | AVATAR_LAYER
