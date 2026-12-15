class_name LabSlime
extends Node3D
## The slime in the hub's lab (data/lab.json slime): glossy puddles on the floor and runs down the
## walls, so the slime lives in the 3D room instead of on the UI panels (hub redesign plan). Only
## the hub adds it (HubLookPreview room mode); the title's lab and the pod stay as they are. The
## colour follows the theme's slime (sensor palettes) through apply_color.

const DATA_FILE: String = "lab"
const KEY: String = "slime."
const WALL_RIGHT: String = "right"
const WALL_BACK: String = "back"

var _material: StandardMaterial3D
## How many puddle discs and drips were built (tests).
var puddle_count: int = 0
var drip_count: int = 0


func _init() -> void:
	name = "Slime"


func _ready() -> void:
	build()


func build() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	puddle_count = 0
	drip_count = 0
	_material = StandardMaterial3D.new()
	_material.roughness = _num("roughness")
	_material.metallic_specular = _num("specular")
	_material.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	_material.specular_mode = BaseMaterial3D.SPECULAR_TOON
	_material.emission_enabled = true
	_material.emission_energy_multiplier = _num("glow")
	apply_color(UiTheme.color(Data.text(DATA_FILE, KEY + "color_key")))
	var height: float = _num("puddle_height_m")
	for row: Variant in Data.list(DATA_FILE, KEY + "puddles"):
		var disc: Array = row as Array
		var mesh := CylinderMesh.new()
		mesh.top_radius = float(disc[2])
		mesh.bottom_radius = float(disc[2])
		mesh.height = height
		mesh.radial_segments = Data.integer(DATA_FILE, KEY + "puddle_sides")
		_add(mesh, "Puddle%d" % puddle_count, Vector3(float(disc[0]), height * 0.5, float(disc[1])))
		puddle_count += 1
	var thick: float = _num("drip_thick_m")
	var bulb: float = _num("drip_bulb")
	for row: Variant in Data.list(DATA_FILE, KEY + "drips"):
		var drip: Dictionary = row as Dictionary
		var top: Vector3 = LabRoom._vec(drip["top"])
		var length: float = float(drip["length_m"])
		var width: float = float(drip["width_m"])
		var back: bool = String(drip["wall"]) == WALL_BACK
		var run := BoxMesh.new()
		run.size = Vector3(width, length, thick) if back else Vector3(thick, length, width)
		_add(run, "Drip%d" % drip_count, top - Vector3(0.0, length * 0.5, 0.0))
		var drop := SphereMesh.new()
		drop.radius = width * bulb
		drop.height = drop.radius * 2.0
		_add(drop, "Drop%d" % drip_count, top - Vector3(0.0, length, 0.0))
		drip_count += 1


## Recolours the slime (the theme's slime colour, so the sensor palettes reach it).
func apply_color(color: Color) -> void:
	if _material == null:
		return
	_material.albedo_color = color.darkened(_num("albedo_darken"))
	_material.emission = color


func _add(mesh: Mesh, node_name: String, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = _material
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _num(key: String) -> float:
	return Data.num(DATA_FILE, KEY + key)
