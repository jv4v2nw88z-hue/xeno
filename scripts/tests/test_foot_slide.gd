extends XenoTestScene
## WARDEN-7's Mixamo motion (docs/mixamo-motion.md) keeps his feet planted: the rig is driven at his
## walk and his sprint in each of the 8 directions and, for each, the planted foot's ground speed in
## the world is measured (a foot counts as planted within CONTACT_M of its lowest). The test fails
## when any direction slides more than its baseline (measured Dec 17, 2026, plus a margin), when a
## foot sinks into or floats over the floor, or when the gait is not the one asked for.
## Also checks that his walk and sprint speeds (data/characters.json) sit within RATE_TOLERANCE of
## the clips' own average foot speed (walk_mps, run_mps), so the clips play at about full rate.
## Visual run: the rig walks the 8 directions in turn (no keys).

const MODELS: String = "models"
const CHARACTERS: String = "characters"
const STEP_S: float = 1.0 / 60.0
## Frames to settle into the gait, then frames measured (two walk cycles).
const WARM_FRAMES: int = 45
const MEASURE_FRAMES: int = 120
const TOES: PackedStringArray = ["mixamorig_LeftToeBase", "mixamorig_RightToeBase"]
const CONTACT_M: float = 0.03
## Baselines (m/s of planted-foot slide, the worst direction): measured Dec 17, 2026 with the
## clips at full rate (walk 2.0 m/s, sprint 5.5 m/s, clip speeds calibrated in game) plus a margin.
## The sprint's worst is the run_fl clip's own slide (about 0.75 m/s at any speed set for it).
## Walk and sprint stay within this fraction of the clips' average speed (Dec 17, 2026).
## The lowest toe stays this close to the floor.
const FLOOR_TOLERANCE_M: float = 0.08
const DIRECTIONS: Dictionary = {
	"f": Vector2(0.0, 1.0), "fr": Vector2(0.70710678, 0.70710678), "r": Vector2(1.0, 0.0),
	"br": Vector2(0.70710678, -0.70710678), "b": Vector2(0.0, -1.0), "bl": Vector2(-0.70710678, -0.70710678),
	"l": Vector2(-1.0, 0.0), "fl": Vector2(-0.70710678, 0.70710678),
}

## Which character is measured and the slide limits (m/s); test_foot_slide_ines sets Ines's in _configure().
var ID: String = "warden_7"
var WEAPON: String = "assault_rifle"
var WALK_SLIDE_MAX_MPS: float = 0.45
var SPRINT_SLIDE_MAX_MPS: float = 0.95
var LOCOMOTION: String = ""
## true: a foot's slide is the median speed over its planted frames, not the mean. A short-legged rig's
## toe sits within CONTACT_M of the floor for a few frames at toe-off and landing too; those fast frames
## would swamp a mean though most of the stance holds still.
var USE_MEDIAN: bool = false
## Walk and sprint stay within this fraction of the clips' average speed (Dec 17, 2026).
var RATE_TOLERANCE: float = 0.1
var _rig: CharacterRig


## Override to measure another character: set ID, WEAPON and the slide limits.
func _configure() -> void:
	pass


func setup() -> void:
	_configure()
	LOCOMOTION = "characters.%s.skinned.locomotion" % ID
	_rig = CharacterRig.new()
	_rig.name = "Rig"
	add_child(_rig)
	_rig.build(ID, WEAPON, CharacterRig._vec(Data.floats(MODELS, "default_mount_m")))


func run_checks() -> void:
	check(_rig.locomotion != null, "%s moves with the Mixamo tree" % ID)
	if _rig.locomotion == null:
		return
	await get_tree().process_frame
	var walk: float = Data.num(CHARACTERS, ID + ".move_speed_mps")
	var sprint: float = walk * Data.num(CHARACTERS, ID + ".sprint_speed_mult")
	var walk_clip: float = _mean_mps("walk_mps")
	var run_clip: float = _mean_mps("run_mps")
	check(absf(walk / walk_clip - 1.0) <= RATE_TOLERANCE,
		"walk %.2f m/s matches the walk clips (%.2f m/s, rate %.2f)" % [walk, walk_clip, walk / walk_clip])
	check(absf(sprint / run_clip - 1.0) <= RATE_TOLERANCE,
		"sprint %.2f m/s matches the run clips (%.2f m/s, rate %.2f)" % [sprint, run_clip, sprint / run_clip])
	check(walk < Data.num(MODELS, LOCOMOTION + ".run_above_mps") and sprint >= Data.num(MODELS, LOCOMOTION + ".run_above_mps"),
		"the walk plays the walk clips and the sprint the run clips")
	_measure("walk", walk, CharacterRig.ANIM_WALK, WALK_SLIDE_MAX_MPS)
	_measure("sprint", sprint, CharacterRig.ANIM_RUN, SPRINT_SLIDE_MAX_MPS)


## The clips' average speed over the 8 directions (walk_mps or run_mps).
func _mean_mps(key: String) -> float:
	var speeds: Dictionary = Data.section(MODELS, LOCOMOTION + "." + key)
	var total: float = 0.0
	for dir: String in speeds:
		total += float(speeds[dir])
	return total / maxf(float(speeds.size()), 1.0)


## Drives the rig at `speed` in each direction and checks the planted feet.
func _measure(label: String, speed: float, gait: String, limit: float) -> void:
	var worst: float = 0.0
	var worst_dir: String = ""
	var floor_off: float = 0.0
	var gaits_ok: bool = true
	_rig.set_process(false)
	for suffix: String in DIRECTIONS:
		var d: Vector2 = DIRECTIONS[suffix]
		# Rig space: x to the right, -z forward.
		var velocity: Vector3 = _rig.global_basis * Vector3(d.x, 0.0, -d.y) * speed
		var heights: Array[float] = []
		var spots: Array = []
		for i: int in WARM_FRAMES + MEASURE_FRAMES:
			_rig.global_position += velocity * STEP_S
			_rig._update_pose(STEP_S)
			if i < WARM_FRAMES:
				continue
			var toes: Array[Vector3] = []
			for bone: String in TOES:
				toes.append(_toe(bone))
			spots.append(toes)
		gaits_ok = gaits_ok and _rig.anim_state == gait
		var slide: float = _slide(spots)
		if slide > worst:
			worst = slide
			worst_dir = suffix
		var lowest: float = INF
		for toes: Array in spots:
			for p: Vector3 in toes:
				lowest = minf(lowest, p.y)
		floor_off = maxf(floor_off, absf(lowest - _rig.global_position.y))
		print("  %s %-2s: slide %.3f m/s, lowest toe %.3f m" % [label, suffix, slide, lowest - _rig.global_position.y])
		for _i: int in WARM_FRAMES:
			_rig._update_pose(STEP_S)
	_rig.set_process(true)
	check(gaits_ok, "at %s speed every direction plays the %s blend" % [label, gait])
	check(worst <= limit, "%s: the planted feet slide at most %.2f m/s (worst %.3f m/s, %s)" % [label, limit, worst, worst_dir])
	check(floor_off <= FLOOR_TOLERANCE_M, "%s: the feet meet the floor (%.3f m off at worst)" % [label, floor_off])


## Mean ground speed of the toes while planted (both frames within CONTACT_M of that toe's lowest).
func _slide(spots: Array) -> float:
	var speeds: Array[float] = []
	for foot: int in TOES.size():
		var lowest: float = INF
		for toes: Array in spots:
			lowest = minf(lowest, (toes[foot] as Vector3).y)
		for s: int in spots.size() - 1:
			var a: Vector3 = spots[s][foot]
			var b: Vector3 = spots[s + 1][foot]
			if a.y <= lowest + CONTACT_M and b.y <= lowest + CONTACT_M:
				speeds.append(Vector2(b.x - a.x, b.z - a.z).length() / STEP_S)
	if speeds.is_empty():
		return INF
	if USE_MEDIAN:
		speeds.sort()
		return speeds[speeds.size() / 2]
	var total: float = 0.0
	for v: float in speeds:
		total += v
	return total / speeds.size()


## The toe bone's world position as the tree posed it this frame.
func _toe(bone: String) -> Vector3:
	var sk: Skeleton3D = _rig.skeleton
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin
