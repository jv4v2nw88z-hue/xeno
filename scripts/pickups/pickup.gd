class_name Pickup
extends StaticBody3D
## A pickup lying in a level (docs/06-progression.md arcade pickups; docs/02-core-loop.md: health
## comes from searching). It is dark like everything else: the pulse paints it in the pickup colour
## (group "pickup", physics layer 4) and the passive sweep never does. The player collects it by
## walking over it. What it does comes from data/pickups.json, keyed by pickup_id:
##   kind "health": heals the player `amount` over time at `heal_rate_per_s` (Player.start_regen).
##   kind "battery": adds `amount` % pulse battery (PulseEmitter.add_battery); on a heat scanner
##     (WARDEN-7) it vents `heat_vent` heat instead (ScannerHeat.vent).
##   kind "ammo": adds `amount` rounds to the held weapon's reserve (Gun.add_ammo).
##   kinds "overcharge", "floodlight": timed power-ups (PowerUps.start_timed); always taken.
##   kind "decoy": `amount` decoys to carry and throw, up to a cap (PowerUps.add_decoys).
##   kind "flare": `amount` hand flares to carry and throw, up to a cap (HandFlares.add).
##   kind "emp": goes off at once, killing every enemy in range (PowerUps.fire_emp); always taken.
##   kind "keepsake": a story find that does nothing in the run (Sgt. Okafor's dog tags, a crew
##     log on a body); always taken. CharacterUnlocks hears it through Events.pickup_collected;
##     BodyLogTracker sees its log pickup taken (collected) as it leaves the tree.
## A pickup that would do nothing (health already full) stays where it is, for later.
## Like enemies, a pulse that touches a pickup draws its whole shape (every face of its case, once
## per pulse), not just the side the rays hit, so it reads as an object in the dark, and shows its
## name for a few seconds (data/view.json pickup_label_*), since every case looks alike.

const GROUP: StringName = &"pickup"
const DATA_FILE: String = "pickups"
const AUDIO_FILE: String = "audio"
const KIND_HEALTH: String = "health"
const KIND_BATTERY: String = "battery"
const SFX_BUS: StringName = &"SFX"
const KIND_AMMO: String = "ammo"
const KIND_OVERCHARGE: String = "overcharge"
const KIND_FLOODLIGHT: String = "floodlight"
const KIND_DECOY: String = "decoy"
const KIND_FLARE: String = "flare"
const KIND_EMP: String = "emp"
const KIND_KEEPSAKE: String = "keepsake"
const VIEW_FILE: String = "view"
const SOUND_PATH: String = "res://assets/audio/sfx/%s.wav"
## The collector area only looks for the player (physics layer 2).
const PLAYER_LAYER_BIT: int = 1 << 1

@export var pickup_id: String = "medkit"

var kind: String
var amount: float
var display_name: String
var collected: bool = false
## Whole-shape outlines drawn by pulses (tests and debug).
var shells_painted: int = 0

var _sound: AudioStream
## The player standing in the collector, if any. Checked every physics frame, so a pickup you are
## standing on is taken the moment you can use it (after a hit, for example).
var _inside: Player
var _shell_points: int
var _shell_lifetime: float
## Set when a pulse has drawn the case; cleared when the next pulse starts.
var _shelled: bool = false
var _label: Label3D
var _label_lifetime: float
var _label_left: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)
	var key: String = pickup_id + "."
	kind = Data.text(DATA_FILE, key + "kind")
	amount = Data.num(DATA_FILE, key + "amount") if Data.has_value(DATA_FILE, key + "amount") else 0.0
	display_name = Data.text(DATA_FILE, key + "display_name")
	_sound = load(SOUND_PATH % Data.text(DATA_FILE, key + "sound")) as AudioStream
	_shell_points = Data.integer(DATA_FILE, key + "shell_points")
	_shell_lifetime = Data.num("pulse", "wall_dot_lifetime_s")
	_build_collector(Data.num(DATA_FILE, key + "collect_radius_m"))
	_build_label()
	Events.scan_started.connect(_on_scan_started)


## Called by PulseEmitter for every ray that hits this pickup. The first hit of a pulse draws the
## whole case into the shared point cloud.
func on_pulse_hit(_world_pos: Vector3, _origin: Vector3) -> void:
	if not _shelled:
		_shelled = true
		_paint_shell()
		_label_left = _label_lifetime


func is_label_shown() -> bool:
	return _label.visible


func _process(delta: float) -> void:
	if _label_left <= 0.0:
		_label.visible = false
		return
	_label_left = maxf(_label_left - delta, 0.0)
	_label.visible = true
	_label.modulate.a = _label_left / _label_lifetime


func _on_scan_started(_origin: Vector3, _source: Node) -> void:
	_shelled = false


func _physics_process(_delta: float) -> void:
	if _inside != null and not collected:
		try_collect(_inside)


## Applies the pickup to `player`. Returns true (and removes the pickup) if it did something.
func try_collect(player: Player) -> bool:
	if collected or player == null or player.dead:
		return false
	var used: float = 0.0
	match kind:
		KIND_HEALTH:
			used = player.start_regen(amount, Data.num(DATA_FILE, pickup_id + ".heal_rate_per_s"))
		KIND_BATTERY:
			# A heat scanner (WARDEN-7) has no battery to fill: the cell vents heat instead.
			if player.heat != null:
				used = player.heat.vent(Data.num(DATA_FILE, pickup_id + ".heat_vent"))
			else:
				used = player.emitter.add_battery(amount)
		KIND_AMMO:
			used = float(player.gun.add_ammo(roundi(amount)))
		KIND_OVERCHARGE, KIND_FLOODLIGHT:
			used = player.power_ups.start_timed(kind)
		KIND_DECOY:
			used = float(player.power_ups.add_decoys(roundi(amount)))
		KIND_FLARE:
			used = float(player.hand_flares.add(roundi(amount)))
		KIND_EMP:
			# Reported as 1 + kills, so it always counts as used.
			used = 1.0 + float(player.power_ups.fire_emp())
		KIND_KEEPSAKE:
			used = 1.0
		_:
			push_error("Pickup %s: unknown kind '%s'" % [pickup_id, kind])
			return false
	if used <= 0.0:
		return false
	collected = true
	_play_sound()
	Events.pickup_collected.emit(pickup_id, used, global_position)
	queue_free()
	return true


## Points spread over every face of the case (the first box collision shape), by area. Once per pulse.
func _paint_shell() -> void:
	var cloud := get_tree().get_first_node_in_group(PointCloud.GROUP) as PointCloud
	var shape_node: CollisionShape3D = null
	for child: Node in get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape is BoxShape3D:
			shape_node = child
			break
	if cloud == null or shape_node == null:
		return
	shells_painted += 1
	var half: Vector3 = (shape_node.shape as BoxShape3D).size * 0.5
	var xform: Transform3D = shape_node.global_transform
	# Face areas: two faces each across X, Y and Z.
	var areas := Vector3(half.y * half.z, half.x * half.z, half.x * half.y)
	var total: float = (areas.x + areas.y + areas.z) * 2.0
	for i: int in _shell_points:
		var pick: float = randf() * total * 0.5
		var local := Vector3(randf_range(-half.x, half.x), randf_range(-half.y, half.y), randf_range(-half.z, half.z))
		var side: float = 1.0 if randf() < 0.5 else -1.0
		if pick < areas.x:
			local.x = half.x * side
		elif pick < areas.x + areas.y:
			local.y = half.y * side
		else:
			local.z = half.z * side
		cloud.add_point(xform * local, PointCloud.PointType.PICKUP, _shell_lifetime)


func _build_label() -> void:
	_label_lifetime = Data.num(VIEW_FILE, "pickup_label_lifetime_s")
	_label = Label3D.new()
	_label.name = "Label"
	_label.text = display_name
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.fixed_size = true
	_label.no_depth_test = true
	_label.shaded = false
	_label.font_size = Data.integer(VIEW_FILE, "tag_label_font_size")
	_label.pixel_size = Data.num(VIEW_FILE, "tag_label_pixel_size")
	_label.modulate = Data.color(VIEW_FILE, "pickup_color")
	_label.outline_modulate = Color.BLACK
	_label.position = Vector3(0.0, Data.num(VIEW_FILE, "pickup_label_height_m"), 0.0)
	_label.visible = false
	add_child(_label)


func _build_collector(radius: float) -> void:
	var area := Area3D.new()
	area.name = "Collector"
	area.collision_layer = 0
	area.collision_mask = PLAYER_LAYER_BIT
	area.monitorable = false
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	shape.shape = sphere
	area.add_child(shape)
	add_child(area)
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		_inside = body


func _on_body_exited(body: Node3D) -> void:
	if body == _inside:
		_inside = null


## The player's own kit chimes, so it isn't positional. The pickup is freed this frame, so the
## sound gets its own player in the level that frees itself when done.
func _play_sound() -> void:
	if _sound == null:
		return
	var player := AudioStreamPlayer.new()
	player.name = "PickupSound"
	player.stream = _sound
	player.volume_db = Data.num(AUDIO_FILE, "pickup_volume_db")
	player.bus = SFX_BUS
	get_parent().add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
