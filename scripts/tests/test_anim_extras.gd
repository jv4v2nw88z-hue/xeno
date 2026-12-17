extends XenoTestScene
## Test: the extra clips (Brian, Dec 15: "Add the separate attack and character extras now";
## docs/meshy-prompts/). The models don't have them yet, so the test adds stand-in clips at runtime
## under the names the prompts ask for, and checks each plays where it should, and that a model
## without them plays what it played before.
##  - Enemies (EnemyAnimator, data/enemy_models.json animator): a hit plays flinch once per cooldown;
##    a boss's attack_started plays that attack's own clip (slam, erupt), or attack when the model
##    has none, and a wind-up with no signal still plays attack; woke plays wake. The Meshy
##    Drifter's corpse plays death_blast instead of death at corpse.death_variants' chance, and
##    it strikes with attack or attack_original by animator.clip_mix's weights.
##  - Characters (CharacterRig skinned mode, data/models.json skinned_extras): strafing left and
##    right, backing off and the stairs use their clips (the walk without them); a hit plays
##    Hit_Flinch once; an ability plays its clip with the arms left to it, and a hit doesn't cut it
##    short; the death clip plays instead of the topple.
## Play (F6): nothing to see; it runs its checks and prints the results.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const DRIFTER_SCENE: String = "res://scenes/enemies/drifter.tscn"
const BOSS_SCENE: String = "res://scenes/enemies/boss_act1.tscn"
const ID: String = "warden_7"
const MODELS: String = "models"
const LOCOMOTION: String = "locomotion"
const SETTLE_FRAMES: int = 6
const STEP_S: float = 1.0 / 60.0
const STEP_FRAMES: int = 60
## The stand-in one-shot clips' length (s), and the margin waited past a clip's end.
const ONESHOT_S: float = 0.5
const SPARE_S: float = 0.2
const WALK_MPS: float = 1.2
const HIT_AMOUNT: float = 1.0
const ENEMY_SPOT := Vector3(20.0, 0.0, -20.0)
## Random rolls for the death variant's share, and how far the share may land from its chance.
const DEATH_ROLLS: int = 4000
const DEATH_SHARE_SLACK: float = 0.04
const BOSS_SPOT := Vector3(-20.0, 0.0, -20.0)
## Stand-in character clips: name -> the clip it copies.
const CHARACTER_CLIPS: Dictionary = {
	"Strafe_Left": "Walking", "Strafe_Right": "Walking", "Walk_Back": "Walking", "Stairs_Down": "Walking",
	"Hit_Flinch": "Idle_02", "Beacon_Drop": "Idle_02", "Scream": "Idle_02", "Death_Fall": "Idle_02",
}
const ONESHOT_CLIPS: PackedStringArray = ["Hit_Flinch", "Beacon_Drop", "Scream", "Death_Fall"]

var _player: Player


func run_checks() -> void:
	await _check_enemy_flinch()
	_check_death_variant()
	await _check_attack_mix()
	await _check_boss_clips()
	await _check_character()


## A copy of `from` added to `player`'s default library as `name_` (length `length` when above 0).
static func _add_clip(player: AnimationPlayer, name_: StringName, from: StringName, length: float) -> void:
	var clip := player.get_animation(from).duplicate() as Animation
	if length > 0.0:
		clip.length = length
	clip.loop_mode = Animation.LOOP_NONE
	player.get_animation_library(&"").add_animation(name_, clip)


func _spawn_enemy(path: String, spot: Vector3) -> Enemy:
	var enemy := (load(path) as PackedScene).instantiate() as Enemy
	add_child(enemy)
	enemy.global_position = spot
	# The animator is under test, not the AI: hold the enemy still.
	enemy.set_physics_process(false)
	return enemy


func _check_enemy_flinch() -> void:
	# The Blender Drifter has no flinch clip; the Meshy one (the default) has. Spawn the old one.
	var drifter_models: Dictionary = Data.section("enemy_models", "models.drifter")
	var use_meshy: bool = drifter_models["use_meshy"]
	drifter_models["use_meshy"] = false
	var enemy: Enemy = _spawn_enemy(DRIFTER_SCENE, ENEMY_SPOT)
	drifter_models["use_meshy"] = use_meshy
	await wait_physics_frames(SETTLE_FRAMES)
	var animator := enemy.get_node("Animator") as EnemyAnimator
	var anim: AnimationPlayer = EnemyAnimator.find_player(enemy.get_node("Model") as Node3D)
	enemy.health -= HIT_AMOUNT
	await wait_physics_frames(2)
	check(animator.flinches_played == 0 and animator.current == EnemyAnimator.IDLE,
		"Drifter without a flinch clip: a hit changes nothing")
	_add_clip(anim, EnemyAnimator.FLINCH, EnemyAnimator.ATTACK, ONESHOT_S)
	enemy.health -= HIT_AMOUNT
	await wait_physics_frames(2)
	check(animator.flinches_played == 1 and animator.current == EnemyAnimator.FLINCH, "with one, a hit plays flinch")
	enemy.health -= HIT_AMOUNT
	await wait_physics_frames(2)
	check(animator.flinches_played == 1, "a second hit inside the cooldown doesn't restart it")
	await get_tree().create_timer(ONESHOT_S + SPARE_S).timeout
	check(animator.current == EnemyAnimator.IDLE, "the flinch plays once, then idle again")
	enemy.state = Enemy.State.WINDUP
	enemy.health -= HIT_AMOUNT
	await wait_physics_frames(2)
	check(animator.current == EnemyAnimator.ATTACK, "an attacking enemy doesn't flinch")
	enemy.queue_free()
	var meshy: Enemy = _spawn_enemy(DRIFTER_SCENE, ENEMY_SPOT)
	await wait_physics_frames(SETTLE_FRAMES)
	var meshy_animator := meshy.get_node("Animator") as EnemyAnimator
	meshy.health -= HIT_AMOUNT
	await wait_physics_frames(2)
	check(meshy_animator.flinches_played == 1 and meshy_animator.current == EnemyAnimator.FLINCH,
		"the Meshy Drifter flinches with its own clip")
	meshy.queue_free()


func _check_death_variant() -> void:
	var meshy_path: String = "res://assets/models/enemies/enemy_drifter_meshy.tscn"
	var variant: Dictionary = Data.section("enemy_models", "corpse.death_variants.enemy_drifter_meshy")
	var chance: float = variant["chance"]
	check(EnemyCorpse.pick_death_clip(meshy_path, chance * 0.5) == &"death_blast", "a low roll picks death_blast")
	check(EnemyCorpse.pick_death_clip(meshy_path, minf(chance + 0.01, 0.99)) == &"death", "a high roll picks death")
	check(EnemyCorpse.pick_death_clip("res://assets/models/enemies/enemy_drifter.tscn", 0.0) == &"death",
		"a model with no variant always picks death")
	var blasts: int = 0
	for i: int in DEATH_ROLLS:
		if EnemyCorpse.pick_death_clip(meshy_path, randf()) == &"death_blast":
			blasts += 1
	var share: float = float(blasts) / DEATH_ROLLS
	check(absf(share - chance) < DEATH_SHARE_SLACK, "death_blast plays about %d%% of the time (%.1f%%)" % [roundi(chance * 100.0), share * 100.0])
	# A real corpse with the chance forced each way plays the clip it picked.
	for forced: float in [1.0, 0.0]:
		variant["chance"] = forced
		var model := (load(meshy_path) as PackedScene).instantiate() as Node3D
		add_child(model)
		var corpse := EnemyCorpse.new()
		add_child(corpse)
		corpse.setup(model, null, 0, 0.0)
		var want: StringName = &"death_blast" if forced > 0.0 else &"death"
		var anim: AnimationPlayer = EnemyAnimator.find_player(corpse.model)
		check(corpse.clip == want and anim.current_animation == want, "corpse plays %s at chance %.0f" % [want, forced])
		corpse.queue_free()
		model.queue_free()
	variant["chance"] = chance


func _check_attack_mix() -> void:
	var enemy: Enemy = _spawn_enemy(DRIFTER_SCENE, ENEMY_SPOT)
	await wait_physics_frames(SETTLE_FRAMES)
	var animator := enemy.get_node("Animator") as EnemyAnimator
	var weights: Dictionary = Data.section("enemy_models", "animator.clip_mix.enemy_drifter_meshy.attack")
	var share: float = float(weights["attack"]) / (float(weights["attack"]) + float(weights["attack_original"]))
	check(animator.start_clip_for(EnemyAnimator.ATTACK, share * 0.5) == &"attack", "a low roll strikes with attack")
	check(animator.start_clip_for(EnemyAnimator.ATTACK, minf(share + 0.01, 0.99)) == &"attack_original",
		"a high roll strikes with attack_original")
	var firsts: int = 0
	for i: int in DEATH_ROLLS:
		if animator.start_clip_for(EnemyAnimator.ATTACK, randf()) == &"attack":
			firsts += 1
	var got: float = float(firsts) / DEATH_ROLLS
	check(absf(got - share) < DEATH_SHARE_SLACK, "attack plays about %d%% of strikes (%.1f%%)" % [roundi(share * 100.0), got * 100.0])
	check(animator.start_clip_for(EnemyAnimator.MOVE, 0.0) == &"move_original", "a state with no mix keeps its clip choice")
	enemy.state = Enemy.State.WINDUP
	await wait_physics_frames(2)
	var anim: AnimationPlayer = EnemyAnimator.find_player(enemy.get_node("Model") as Node3D)
	check(animator.last_clip in [&"attack", &"attack_original"] and anim.current_animation == animator.last_clip,
		"a wind-up plays one of the two strikes (%s)" % animator.last_clip)
	enemy.queue_free()


func _check_boss_clips() -> void:
	var boss := _spawn_enemy(BOSS_SCENE, BOSS_SPOT) as Boss
	await wait_physics_frames(SETTLE_FRAMES)
	var animator := boss.get_node("Animator") as EnemyAnimator
	var anim: AnimationPlayer = EnemyAnimator.find_player(boss.get_node("Model") as Node3D)
	boss.woke.emit()
	await wait_physics_frames(2)
	check(animator.current == EnemyAnimator.IDLE, "FOREMAN without a wake clip: waking plays nothing new")
	_add_clip(anim, EnemyAnimator.WAKE, EnemyAnimator.IDLE, ONESHOT_S)
	_add_clip(anim, &"slam", EnemyAnimator.ATTACK, 0.0)
	_add_clip(anim, &"erupt", EnemyAnimator.ATTACK, 0.0)
	boss.woke.emit()
	await wait_physics_frames(2)
	check(animator.current == EnemyAnimator.WAKE, "with one, waking plays wake")
	await get_tree().create_timer(ONESHOT_S + SPARE_S).timeout
	check(animator.current == EnemyAnimator.IDLE, "the wake plays once, then idle")
	# Boss._begin sets WINDUP, then emits attack_started.
	boss.state = Enemy.State.WINDUP
	boss.attack_started.emit(&"slam")
	await wait_physics_frames(2)
	check(animator.current == &"slam" and animator.attacks_played == 1, "a slam plays its own clip, once")
	boss.state = Enemy.State.RECOVERING
	await wait_physics_frames(2)
	boss.state = Enemy.State.WINDUP
	boss.attack_started.emit(&"charge")
	await wait_physics_frames(2)
	check(animator.current == EnemyAnimator.ATTACK and animator.attacks_played == 2,
		"a charge with no clip of its own plays attack")
	boss.state = Enemy.State.LUNGING
	boss.attack_started.emit(&"erupt")
	await wait_physics_frames(2)
	check(animator.current == &"erupt" and animator.attacks_played == 3, "an erupt mid-attack plays its clip too")
	boss.state = Enemy.State.RECOVERING
	await wait_physics_frames(2)
	boss.state = Enemy.State.WINDUP
	await wait_physics_frames(2)
	check(animator.current == EnemyAnimator.ATTACK and animator.attacks_played == 4,
		"a wind-up without the signal still plays attack")
	boss.queue_free()


func _drive(rig: CharacterRig, velocity: Vector3) -> void:
	rig.set_process(false)
	for _i: int in STEP_FRAMES:
		_player.global_position += velocity * STEP_S
		rig._update_pose(STEP_S)
	rig.set_process(true)


func _wait_rig(rig: CharacterRig, seconds: float) -> void:
	rig.set_process(false)
	for _i: int in ceili(seconds / STEP_S):
		rig._update_pose(STEP_S)
	rig.set_process(true)


## These are the extras of the model's own AnimationPlayer: WARDEN-7's Mixamo tree (a locomotion
## section, test_model_skinned and test_foot_slide) is set aside while they run.
func _check_character() -> void:
	var skinned: Dictionary = Data.section(MODELS, "characters.%s.skinned" % ID)
	var locomotion: Variant = skinned.get(LOCOMOTION)
	skinned.erase(LOCOMOTION)
	await _check_character_clips()
	if locomotion != null:
		skinned[LOCOMOTION] = locomotion


func _check_character_clips() -> void:
	_player = PLAYER_SCENE.instantiate() as Player
	_player.character_id = ID
	_player.name = "Player"
	add_child(_player)
	await wait_physics_frames(SETTLE_FRAMES)
	var avatar := _player.get_node("Pivot/Avatar") as PlayerAvatar
	var rig: CharacterRig = avatar.rig
	check(rig != null and rig.skinned, "WARDEN-7 wears the skinned model")
	if rig == null or not rig.skinned:
		return
	var forward: Vector3 = -rig.global_basis.z.normalized()
	var right: Vector3 = rig.global_basis.x.normalized()
	# WARDEN-7's model has three clips: everything falls back as before.
	check(not rig.play_action(CharacterRig.ANIM_HIT), "without Hit_Flinch a hit plays nothing")
	_drive(rig, right * WALK_MPS)
	check(rig.anim_state == CharacterRig.ANIM_WALK, "without Strafe_Right a sidestep walks (%s)" % rig.anim_state)
	_drive(rig, Vector3.ZERO)

	for clip_name: String in CHARACTER_CLIPS:
		_add_clip(rig.anim, StringName(clip_name), StringName(CHARACTER_CLIPS[clip_name]), ONESHOT_S if clip_name in ONESHOT_CLIPS else 0.0)
	rig.build(ID, rig.weapon_id, _player.gun.position)
	await get_tree().process_frame
	var all_there: bool = true
	for clip_name: String in CHARACTER_CLIPS:
		all_there = all_there and rig.anim.has_animation(clip_name)
	check(all_there, "the stand-in clips are on the rebuilt model")
	if not all_there:
		return
	check(rig.anim.get_animation("Strafe_Left").loop_mode == Animation.LOOP_LINEAR
		and rig.anim.get_animation("Stairs_Down").loop_mode == Animation.LOOP_LINEAR
		and rig.anim.get_animation("Hit_Flinch").loop_mode == Animation.LOOP_NONE,
		"strafe and stairs clips loop, the hit plays once")

	_drive(rig, right * WALK_MPS)
	check(rig.anim_state == CharacterRig.ANIM_STRAFE_RIGHT and rig.anim.current_animation == "Strafe_Right",
		"a sidestep right strafes right (%s)" % rig.anim_state)
	_drive(rig, -right * WALK_MPS)
	check(rig.anim_state == CharacterRig.ANIM_STRAFE_LEFT, "a sidestep left strafes left (%s)" % rig.anim_state)
	_drive(rig, -forward * WALK_MPS)
	check(rig.anim_state == CharacterRig.ANIM_WALK_BACK and rig.anim.speed_scale > 0.0,
		"backing off plays Walk_Back forwards (%s, rate %.2f)" % [rig.anim_state, rig.anim.speed_scale])
	_drive(rig, forward * WALK_MPS)
	check(rig.anim_state == CharacterRig.ANIM_WALK, "walking ahead still walks (%s)" % rig.anim_state)
	_drive(rig, Vector3.ZERO)
	check(rig.anim_state == CharacterRig.ANIM_IDLE, "standing still idles (%s)" % rig.anim_state)

	_player.descending = true
	await get_tree().process_frame
	check(rig.descending, "the avatar passes the stairs walk to the rig")
	_drive(rig, forward * WALK_MPS)
	check(rig.anim_state == CharacterRig.ANIM_STAIRS_DOWN, "on the stairs it plays Stairs_Down (%s)" % rig.anim_state)
	_player.descending = false
	await get_tree().process_frame
	_drive(rig, Vector3.ZERO)

	Events.player_damaged.emit(HIT_AMOUNT, _player.health, _player.global_position)
	check(rig.action_state == CharacterRig.ANIM_HIT and rig.anim.current_animation == "Hit_Flinch", "a hit plays Hit_Flinch")
	check(not rig.arms_free(), "the arms stay on the weapon through a flinch")
	_wait_rig(rig, ONESHOT_S + SPARE_S)
	check(rig.action_state.is_empty() and rig.anim_state == CharacterRig.ANIM_IDLE, "then it idles again (%s)" % rig.anim_state)

	if _player.abilities != null:
		_player.abilities.ability_used.emit("survey_beacon")
		check(rig.action_state == "ability_survey_beacon" and rig.anim.current_animation == "Beacon_Drop",
			"dropping a survey beacon plays Beacon_Drop")
		check(rig.arms_free(), "the arms are left to the beacon clip")
		Events.player_damaged.emit(HIT_AMOUNT, _player.health, _player.global_position)
		check(rig.action_state == "ability_survey_beacon", "a hit doesn't cut the beacon clip short")
		_wait_rig(rig, ONESHOT_S + SPARE_S)
		check(rig.action_state.is_empty(), "the beacon clip plays once")
		_player.abilities.ability_used.emit("overclock")
		check(rig.action_state.is_empty(), "an ability without a clip plays nothing")

	rig.play_death()
	check(rig.death_clip, "with Death_Fall, death plays the clip")
	_wait_rig(rig, SPARE_S)
	check(rig.anim.current_animation == "Death_Fall" and is_zero_approx(rig.model.rotation.x),
		"the clip falls, the code topple doesn't (%.2f)" % rig.model.rotation.x)
	check(not rig.play_action(CharacterRig.ANIM_HIT), "a dead rig plays no hit")
