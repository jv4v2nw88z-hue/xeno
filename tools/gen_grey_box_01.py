# Generates scenes/levels/grey_box_01.tscn: two rooms joined by a corridor, plus props.
# Usage (from the project root): python tools/gen_grey_box_01.py scenes/levels/grey_box_01.tscn
# Edit the layout here and regenerate rather than hand-editing the .tscn. Every mesh except the
# floor grid goes on render layer 2 ("unseen"; see docs/decisions.md).
import sys
out = sys.argv[1]
T, H = 0.4, 3.0  # wall thickness, wall height
def wall(name, cx, cz, sx, sz, h=H):
    return (name, "box", (cx, h / 2, cz), (sx, h, sz))

blocks = [
    # Room A: x -12..0, z -6..6, doorway east at z -1.5..1.5
    wall("RoomA_North", -6, -6, 12 + T, T),
    wall("RoomA_South", -6, 6, 12 + T, T),
    wall("RoomA_West", -12, 0, T, 12),
    wall("RoomA_EastUpper", 0, -3.75, T, 4.5),
    wall("RoomA_EastLower", 0, 3.75, T, 4.5),
    # Corridor: x 0..10, z -1.5..1.5
    wall("Corridor_North", 5, -1.5, 10, T),
    wall("Corridor_South", 5, 1.5, 10, T),
    # Room B: x 10..26, z -8..8, doorway west at z -1.5..1.5
    wall("RoomB_North", 18, -8, 16 + T, T),
    wall("RoomB_South", 18, 8, 16 + T, T),
    wall("RoomB_East", 26, 0, T, 16),
    wall("RoomB_WestUpper", 10, -4.75, T, 6.5),
    wall("RoomB_WestLower", 10, 4.75, T, 6.5),
]
props = [
    ("CrateA1", "box", (-10, 0.5, -4), (1, 1, 1)),
    ("CrateA2", "box", (-9, 0.5, -4.2), (1, 1, 1)),
    ("CrateA3", "box", (-9.5, 1.5, -4.1), (1, 1, 1)),
    ("BarrelA1", "cyl", (-3, 0.5, -4), (0.4, 1.0)),
    ("BarrelA2", "cyl", (-2.2, 0.5, -4.4), (0.4, 1.0)),
    ("PillarA", "box", (-4, 1.5, 3), (0.8, 3, 0.8)),
    ("PillarB1", "box", (14, 1.5, -4), (1, 3, 1)),
    ("PillarB2", "box", (22, 1.5, -4), (1, 3, 1)),
    ("PillarB3", "box", (14, 1.5, 4), (1, 3, 1)),
    ("PillarB4", "box", (22, 1.5, 4), (1, 3, 1)),
    ("CrateStackB", "box", (18, 0.75, 0), (2, 1.5, 1)),
    ("LowWallB", "box", (20, 0.5, 6), (4, 1, 0.3)),
    ("BarrelB1", "cyl", (24, 0.5, -6.5), (0.4, 1.0)),
    ("BarrelB2", "cyl", (24.8, 0.5, -6.0), (0.4, 1.0)),
]
# Pickup scenes placed in the level: (node name, ext_resource id, position on the floor).
pickup_instances = [
    ("Battery", "6_battery", (-10.5, 0, 4.5)),
    ("MedkitA", "5_medkit", (-2.5, 0, 4.5)),
    ("MedkitB", "5_medkit", (24.5, 0, 6.5)),
    ("AmmoBox", "7_ammo", (12.0, 0, -6.5)),
    # Arcade power-ups: one of each in room B for now (rarer in real floors).
    ("Overcharge", "8_overcharge", (25.0, 0, -2.0)),
    ("Floodlight", "9_floodlight", (12.0, 0, 6.5)),
    ("Decoy", "10_decoy", (17.0, 0, -6.5)),
    ("Emp", "11_emp", (25.0, 0, 3.0)),
]
spawns = [("PlayerSpawn", (-8, 0, 0)), ("DrifterSpawnCorridor", (6, 0, 0)), ("DrifterSpawnFar", (23, 0, -6))]

def f(v):
    s = ("%.3f" % v).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s
def v3(t): return "Vector3(%s, %s, %s)" % tuple(f(x) for x in t)
def xform(p): return "Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %s, %s, %s)" % tuple(f(x) for x in p)

subs, shapes, meshes = [], {}, {}
def shape_id(kind, size):
    key = (kind, size)
    if key not in shapes:
        i = "Shape_%d" % (len(shapes) + 1)
        shapes[key] = i
        if kind == "box":
            subs.append('[sub_resource type="BoxShape3D" id="%s"]\nsize = %s\n' % (i, v3(size)))
        else:
            subs.append('[sub_resource type="CylinderShape3D" id="%s"]\nradius = %s\nheight = %s\n' % (i, f(size[0]), f(size[1])))
    return shapes[key]
def mesh_id(kind, size):
    key = (kind, size)
    if key not in meshes:
        i = "Mesh_%d" % (len(meshes) + 1)
        meshes[key] = i
        if kind == "box":
            subs.append('[sub_resource type="BoxMesh" id="%s"]\nmaterial = ExtResource("2_black")\nsize = %s\n' % (i, v3(size)))
        else:
            subs.append('[sub_resource type="CylinderMesh" id="%s"]\nmaterial = ExtResource("2_black")\ntop_radius = %s\nbottom_radius = %s\nheight = %s\nradial_segments = 16\n' % (i, f(size[0]), f(size[0]), f(size[1])))
    return meshes[key]

nodes = []
def body(parent, name, kind, pos, size, extra=""):
    s, m = shape_id(kind, size), mesh_id(kind, size)
    nodes.append('[node name="%s" type="StaticBody3D" parent="%s"%s]\ntransform = %s\n' % (name, parent, extra, xform(pos)))
    nodes.append('[node name="CollisionShape3D" type="CollisionShape3D" parent="%s/%s"]\nshape = SubResource("%s")\n' % (parent, name, s))
    nodes.append('[node name="MeshInstance3D" type="MeshInstance3D" parent="%s/%s"]\nlayers = 2\ncast_shadow = 0\nmesh = SubResource("%s")\n' % (parent, name, m))

nodes.append('[node name="Walls" type="Node3D" parent="NavigationRegion3D"]\n')
for n, k, p, s in blocks: body("NavigationRegion3D/Walls", n, k, p, s)
nodes.append('[node name="Props" type="Node3D" parent="NavigationRegion3D"]\n')
for n, k, p, s in props: body("NavigationRegion3D/Props", n, k, p, s)

header = '''[gd_scene format=3]

[ext_resource type="Script" path="res://scripts/levels/grey_box_level.gd" id="1_level"]
[ext_resource type="StandardMaterial3D" path="res://assets/materials/sensor_black.tres" id="2_black"]
[ext_resource type="ShaderMaterial" path="res://assets/materials/sensor_grid.tres" id="3_grid"]
[ext_resource type="Environment" path="res://assets/environments/sensor_dark.tres" id="4_env"]
[ext_resource type="PackedScene" path="res://scenes/pickups/medkit.tscn" id="5_medkit"]
[ext_resource type="PackedScene" path="res://scenes/pickups/battery.tscn" id="6_battery"]
[ext_resource type="PackedScene" path="res://scenes/pickups/ammo.tscn" id="7_ammo"]
[ext_resource type="PackedScene" path="res://scenes/pickups/overcharge.tscn" id="8_overcharge"]
[ext_resource type="PackedScene" path="res://scenes/pickups/floodlight.tscn" id="9_floodlight"]
[ext_resource type="PackedScene" path="res://scenes/pickups/decoy.tscn" id="10_decoy"]
[ext_resource type="PackedScene" path="res://scenes/pickups/emp.tscn" id="11_emp"]

[sub_resource type="NavigationMesh" id="NavigationMesh_level"]
geometry_parsed_geometry_type = 1
geometry_collision_mask = 1
agent_radius = 0.5
agent_height = 2.0
agent_max_climb = 0.25

[sub_resource type="BoxShape3D" id="Shape_floor"]
size = Vector3(60, 1, 40)

[sub_resource type="PlaneMesh" id="Mesh_floor"]
material = ExtResource("3_grid")
size = Vector2(60, 40)

'''
top = '''[node name="GreyBox01" type="Node3D"]
script = ExtResource("1_level")

[node name="WorldEnvironment" type="WorldEnvironment" parent="."]
environment = ExtResource("4_env")

[node name="NavigationRegion3D" type="NavigationRegion3D" parent="."]
navigation_mesh = SubResource("NavigationMesh_level")

[node name="Floor" type="StaticBody3D" parent="NavigationRegion3D"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 7, 0, 0)

[node name="CollisionShape3D" type="CollisionShape3D" parent="NavigationRegion3D/Floor"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.5, 0)
shape = SubResource("Shape_floor")

[node name="Grid" type="MeshInstance3D" parent="NavigationRegion3D/Floor"]
cast_shadow = 0
mesh = SubResource("Mesh_floor")

'''
tail = ['[node name="Pickups" type="Node3D" parent="."]\n',
        ]
for n, res, p in pickup_instances:
    tail.append('[node name="%s" parent="Pickups" instance=ExtResource("%s")]\ntransform = %s\n' % (n, res, xform(p)))
tail.append('[node name="Spawns" type="Node3D" parent="."]\n')
for n, p in spawns:
    tail.append('[node name="%s" type="Marker3D" parent="Spawns"]\ntransform = %s\n' % (n, xform(p)))

text = header + "\n".join(subs) + "\n" + top + "\n".join(nodes) + "\n" + "\n".join(tail)
open(out, "w", newline="\n").write(text)
print("blocks", len(blocks) + len(props), "shapes", len(shapes), "meshes", len(meshes))
