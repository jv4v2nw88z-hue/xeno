extends XenoTestScene
## Test: readability without colour (docs/08-art-audio.md). Colour-blind palettes in
## data/view.json keep walls, enemies and pickups apart under simulated colour blindness; materials
## take their colours from the active palette; enemy markers blink in a rhythm per type.
## Play (F6): Space pulses; watch the tagged Drifter's diamonds blink. Set view.json "palette" to
## "red_green" or "blue_yellow" and play again to see a colour-blind palette.

const SETTLE_FRAMES: int = 10
const SAMPLE_STEP_S: float = 0.01
const SAMPLE_SPAN_S: float = 4.0
const DUTY_TOLERANCE: float = 0.05
## Duty is measured over this many whole periods of each rhythm.
const WHOLE_PERIODS: float = 3.0
const BLINK_FRAMES: int = 90
## Smallest colour difference (Euclidean, sRGB 0..1) that counts as "tell apart at a glance".
const MIN_DISTINCT: float = 0.2
## Machado, Oliveira and Fernandes (2009) full-severity simulation matrices, on linear RGB.
const PROTAN: Basis = Basis(Vector3(0.152286, 0.114503, -0.003882), Vector3(1.052583, 0.786281, -0.048116), Vector3(-0.204868, 0.099216, 1.051998))
const DEUTAN: Basis = Basis(Vector3(0.367322, 0.280085, -0.011820), Vector3(0.860646, 0.672501, 0.042940), Vector3(-0.227968, 0.047413, 0.968881))
const TRITAN: Basis = Basis(Vector3(1.255528, -0.078411, 0.004733), Vector3(-0.076749, 0.930809, 0.691367), Vector3(-0.178779, 0.147602, 0.303900))
const BLIP_OFFSET: Vector3 = Vector3(3.0, 0.0, 2.0)

@onready var _level: GreyBoxLevel = $GreyBox01
@onready var _player: Player = $Player
@onready var _camera: TopDownCamera = $Camera


func setup() -> void:
	_player.global_position = _level.get_spawn("PlayerSpawn")
	_player.sweep.enabled = false


func run_checks() -> void:
	await wait_physics_frames(SETTLE_FRAMES)
	var names: PackedStringArray = SensorPalette.names()
	check(names.has("default") and names.has("red_green") and names.has("blue_yellow"), "palettes: %s" % ", ".join(names))
	check(not names.has("_doc"), "notes in the palettes section are not palettes")
	check(names.has(SensorPalette.active()), "the active palette (%s) exists" % SensorPalette.active())

	# Each colour-blind palette keeps the point types apart for the eyes it is made for.
	_check_palette("red_green", DEUTAN, "deuteranopia")
	_check_palette("red_green", PROTAN, "protanopia")
	_check_palette("blue_yellow", TRITAN, "tritanopia")
	var default_gap: float = _gap("default", DEUTAN, "enemy_color", "wall_color_far")
	var fixed_gap: float = _gap("red_green", DEUTAN, "enemy_color", "wall_color_far")
	check(fixed_gap > default_gap, "for deuteranopia red_green separates enemies from far walls better than default (%.2f vs %.2f)" % [fixed_gap, default_gap])

	# Materials take the palette.
	var mat: ShaderMaterial = PointCloud.make_material(false, "red_green")
	check(Color(mat.get_shader_parameter(&"enemy_color")).is_equal_approx(SensorPalette.color_in("red_green", "enemy_color")),
		"a point material uses its palette's enemy colour")
	var active_mat: ShaderMaterial = PointCloud.make_material(false)
	check(Color(active_mat.get_shader_parameter(&"wall_color_far")).is_equal_approx(SensorPalette.color("wall_color_far")),
		"by default materials use the active palette")
	check(float(active_mat.get_shader_parameter(&"enemy_blink_period")) > 0.0, "enemy points get a blink period")
	check(SensorPalette.color_in("blue_yellow", "hud_text_color").is_equal_approx(SensorPalette.color_in("default", "hud_text_color")),
		"a key a palette leaves out falls back to the default")

	# Blink rhythms differ per type and match their duty.
	var drifter: PackedByteArray = _pattern(&"drifter")
	var stalker: PackedByteArray = _pattern(&"stalker")
	check(drifter != stalker, "a Drifter and a Stalker blink in different rhythms")
	for type: StringName in [&"drifter", &"stalker", &"mimic", &"listener", &"unknown"]:
		var key: String = "blink_rhythms.%s" % type
		if not Data.has_value("view", key):
			key = "blink_rhythms.default"
		var period: float = Data.num("view", key + ".period_s")
		var duty: float = Data.num("view", key + ".duty")
		var on: float = _on_fraction(_pattern(type, period * WHOLE_PERIODS))
		check(absf(on - duty) < DUTY_TOLERANCE, "%s markers are on %.0f%% of the time (duty %.2f)" % [type, on * 100.0, duty])

	# The HUD marker actually blinks.
	Events.fake_blip.emit(_player.global_position + BLIP_OFFSET)
	var seen_full: bool = false
	var seen_dim: bool = false
	for _i: int in BLINK_FRAMES:
		await get_tree().process_frame
		for marker: Dictionary in _camera.sensor_hud.markers:
			if marker.has("alpha"):
				var life: float = float(marker["life"])
				var alpha: float = float(marker["alpha"])
				seen_full = seen_full or is_equal_approx(alpha, life)
				seen_dim = seen_dim or alpha < life * (Data.num("view", "blink_min_alpha") + DUTY_TOLERANCE)
	check(seen_full and seen_dim, "a contact's HUD marker blinks between full and dim")


func _check_palette(palette: String, sim: Basis, label: String) -> void:
	for pair: Array in [["enemy_color", "wall_color_near"], ["enemy_color", "wall_color_far"], ["enemy_color", "pickup_color"], ["pickup_color", "wall_color_far"], ["door_color", "wall_color_near"], ["door_color", "wall_color_far"], ["door_color", "enemy_color"], ["door_color", "pickup_color"]]:
		var gap: float = _gap(palette, sim, pair[0], pair[1])
		check(gap >= MIN_DISTINCT, "%s under %s: %s vs %s differ by %.2f" % [palette, label, pair[0], pair[1], gap])


## Colour difference of two palette keys as seen through `sim`, in sRGB 0..1.
func _gap(palette: String, sim: Basis, a: String, b: String) -> float:
	return _seen(SensorPalette.color_in(palette, a), sim).distance_to(_seen(SensorPalette.color_in(palette, b), sim))


func _seen(c: Color, sim: Basis) -> Vector3:
	var lin: Color = c.srgb_to_linear()
	var v: Vector3 = (sim * Vector3(lin.r, lin.g, lin.b)).clamp(Vector3.ZERO, Vector3.ONE)
	var back: Color = Color(v.x, v.y, v.z).linear_to_srgb()
	return Vector3(back.r, back.g, back.b)


func _pattern(type: StringName, span_s: float = SAMPLE_SPAN_S) -> PackedByteArray:
	var out := PackedByteArray()
	var steps: int = roundi(span_s / SAMPLE_STEP_S)
	for i: int in steps:
		out.append(1 if SensorHud.blink_on(type, float(i) * SAMPLE_STEP_S) else 0)
	return out


func _on_fraction(pattern: PackedByteArray) -> float:
	var on: int = 0
	for b: int in pattern:
		on += b
	return float(on) / float(maxi(pattern.size(), 1))
