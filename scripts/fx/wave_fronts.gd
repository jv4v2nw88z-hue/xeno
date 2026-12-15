class_name WaveFronts
extends Node
## A glowing ring on the floor at each scan's wave front (Events.scan_started), so the pulse reads
## as a wave that sweeps the room. Loud pulses take the palette's sweep_color (they follow the
## player's palette); silent scans (light: flares, Floodlight) take data/fx.json
## wave_front.light_color. At most wave_front.max_rings at once; the oldest is reused.
## Added by VisualFx.

const DATA_FILE: String = "fx"
const SHADER: Shader = preload("res://shaders/wave_front.gdshader")
const LOUD_COLOR_KEY: String = "sweep_color"
const SEEN_LAYER_BIT: int = 1

## Rings started so far (tests).
var started: int = 0

var _rings: Array[MeshInstance3D] = []
var _ages: PackedFloat32Array = PackedFloat32Array()
var _lifetimes: PackedFloat32Array = PackedFloat32Array()
var _height: float
var _max_rings: int
var _light_color: Color


func _ready() -> void:
	_height = Data.num(DATA_FILE, "wave_front.height_m")
	_max_rings = Data.integer(DATA_FILE, "wave_front.max_rings")
	_light_color = Data.color(DATA_FILE, "wave_front.light_color")
	Events.scan_started.connect(_on_scan_started)


func live_rings() -> int:
	var n: int = 0
	for ring: MeshInstance3D in _rings:
		if ring.visible:
			n += 1
	return n


func _process(delta: float) -> void:
	for i: int in _rings.size():
		var ring: MeshInstance3D = _rings[i]
		if not ring.visible:
			continue
		_ages[i] += delta
		if _ages[i] >= _lifetimes[i]:
			ring.visible = false
			continue
		(ring.material_override as ShaderMaterial).set_shader_parameter(&"age", _ages[i])


func _on_scan_started(origin: Vector3, source: Node) -> void:
	var emitter := source as PulseEmitter
	if emitter == null:
		return
	var color: Color = _light_color if emitter.silent else SensorPalette.color(LOUD_COLOR_KEY)
	ring(Vector3(origin.x, _floor_height(emitter), origin.z), emitter.range_m, emitter.wave_speed, color)


## A ring on the floor at `pos` that grows to `range_m` at `speed` m/s, in `color`.
func ring(pos: Vector3, range_m: float, speed: float, color: Color) -> void:
	if range_m <= 0.0 or speed <= 0.0:
		return
	var i: int = _free_slot()
	var mesh_ring: MeshInstance3D = _rings[i]
	var mat := mesh_ring.material_override as ShaderMaterial
	(mesh_ring.mesh as PlaneMesh).size = Vector2.ONE * range_m * 2.0
	mat.set_shader_parameter(&"range_m", range_m)
	mat.set_shader_parameter(&"speed", speed)
	mat.set_shader_parameter(&"age", 0.0)
	mat.set_shader_parameter(&"ring_color", color)
	mesh_ring.global_position = pos + Vector3.UP * _height
	mesh_ring.visible = true
	_ages[i] = 0.0
	_lifetimes[i] = range_m / speed
	started += 1


## The floor under the emitter: its owner's feet when it has one (the player), else its own height.
func _floor_height(emitter: PulseEmitter) -> float:
	var body := emitter.get_parent() as Node3D
	if body is CharacterBody3D:
		return body.global_position.y
	return emitter.global_position.y - Flare.BURN_HEIGHT_M if emitter.get_parent() is Flare else emitter.global_position.y


func _free_slot() -> int:
	for i: int in _rings.size():
		if not _rings[i].visible:
			return i
	if _rings.size() < _max_rings:
		_rings.append(_make_ring())
		_ages.append(0.0)
		_lifetimes.append(0.0)
		return _rings.size() - 1
	# Reuse the oldest.
	var oldest: int = 0
	for i: int in _rings.size():
		if _ages[i] > _ages[oldest]:
			oldest = i
	return oldest


func _make_ring() -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"band_m", Data.num(DATA_FILE, "wave_front.band_m"))
	mat.set_shader_parameter(&"brightness", Data.num(DATA_FILE, "wave_front.brightness"))
	mat.set_shader_parameter(&"trail", Data.num(DATA_FILE, "wave_front.trail"))
	var plane := PlaneMesh.new()
	var ring := MeshInstance3D.new()
	ring.name = "WaveFront"
	ring.mesh = plane
	ring.material_override = mat
	ring.layers = SEEN_LAYER_BIT
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = false
	add_child(ring)
	return ring
