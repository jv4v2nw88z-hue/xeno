# Shared code for the floor generators (tools/gen_pump_halls_0N.py): each floor script is only a
# floor spec (a dict, keys below) passed to build_floor(). Run tools/gen_kit.py and
# tools/gen_rooms.py first.
#
# The layout is checked before anything is written, the way a room-stitching generator would
# check its own output: rooms on the 2 m grid and not overlapping, every socket either meeting
# another room's socket face to face (a doorway) or sealed, every room reachable from the start,
# the locked exit on a doorway, and the number of rooms and of independent loops in range.
#
# Floor spec keys:
#   out, floor_id, root            output path, data/levels.json floor id, root node name
#   layout                         [(node name, room kind, centre (x, z) in m, yaw in degrees)]
#   start_room, player_spawn       start room; (room, room-local (x, z)) of the player spawn
#   objective                      dict, kind "interact", "keycard" or "boss", objective_id, room, and:
#                                    interact: spot (x, z, yaw) in the room, piece (kit machine),
#                                              interact (machine-local position of the point)
#                                    keycard:  marker (a pickup spawn of the room it stands on)
#                                    boss:     scene (the boss's .tscn), node (its node name), local
#                                              (room-local (x, z) where it sleeps). The floor gets the
#                                              BossFloor script; the boss's death opens the locked exit.
#   locked_exit                    (room, socket): the doorway the locked exit fills
#   exit_zone_room                 the safe room behind it
#
# Stairs (docs/contracts.md, "Floor transition"): the layout holds one "stairs_down" room joined to
# the safe room (the ExitZone stands on its landing, at the head of the flight) and, on every floor
# but an act's first, one "stairs_up" room joined to the start room (the player arrives down it).
# Both stand at yaw 0, so every descent heads towards screen up and RunScene can stack the floors.
#   pickups                        [(room, pickup spawn marker, pickup id from data/pickups.json)]
#   enemies                        [(room, enemy kind, room-local (x, z))]: placed by hand
#                                  (Mimics and Listeners; the director spawns the rest)
#   rooms, loops                   allowed ranges (min, max) of rooms and of independent loops
import math

from gen_common import GRID_MATERIAL, Scene, compose, v2, xform, yaw_xform
from gen_dressing import add_dressing
from gen_kit import CELL_M, objective_path, piece_path
from gen_rooms import NAV_MESH_PROPS, NAV_REGION, ROOMS, SIDE_YAW, STAIRS_KINDS, room_path, side_point

LEVEL_SCRIPT = "res://scripts/levels/floor_level.gd"
BOSS_LEVEL_SCRIPT = "res://scripts/levels/boss_floor.gd"
ENVIRONMENT = "res://assets/environments/sensor_dark.tres"
PICKUP_SCENE = "res://scenes/pickups/%s.tscn"
ENEMY_SCENE = "res://scenes/enemies/%s.tscn"
PLACED_ENEMIES = ("mimic", "listener")
ROOMS_PATH = NAV_REGION + "/Rooms"
GRID_MARGIN_M = 10.0
# The grid sits a hair above the floor tiles so the F1 reveal (grey tiles) never z-fights with it.
GRID_LIFT_M = 0.01
EPS = 1e-3


def pascal(name):
    return "".join(w.capitalize() for w in name.split("_"))


def room_rect(kind, center, yaw):
    w, d = (c * CELL_M for c in ROOMS[kind]["size"])
    if yaw % 180:
        w, d = d, w
    return (center[0] - w / 2, center[1] - d / 2, center[0] + w / 2, center[1] + d / 2)


def world_sockets(name, kind, center, yaw):
    size_m = tuple(c * CELL_M for c in ROOMS[kind]["size"])
    out = {}
    for sname, (side, offset) in ROOMS[kind]["sockets"].items():
        pos = compose((center[0], 0, center[1]), yaw, side_point(size_m, side, offset))
        out[(name, sname)] = (pos, (SIDE_YAW[side] + yaw) % 360)
    return out


def check_layout(spec):
    layout = spec["layout"]
    rects = {}
    for name, kind, center, yaw in layout:
        assert name not in rects, "two rooms named %s" % name
        assert yaw % 90 == 0, name
        assert all(abs(c / CELL_M - round(c / CELL_M)) < EPS for c in center), "%s is off the grid" % name
        rects[name] = room_rect(kind, center, yaw)
    names = list(rects)
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            ra, rb = rects[a], rects[b]
            overlap = min(ra[2], rb[2]) - max(ra[0], rb[0]) > EPS and min(ra[3], rb[3]) - max(ra[1], rb[1]) > EPS
            assert not overlap, "rooms %s and %s overlap" % (a, b)
    sockets = {}
    for name, kind, center, yaw in layout:
        sockets.update(world_sockets(name, kind, center, yaw))
    links, sealed = [], {name: [] for name in names}
    for key, (pos, facing) in sockets.items():
        partner = [k for k, (p, fa) in sockets.items()
                   if k[0] != key[0] and math.dist(p, pos) < EPS and (fa - facing) % 360 == 180]
        if partner:
            if key < partner[0]:
                links.append((key, partner[0]))
        else:
            sealed[key[0]].append(key[1])
    # Every room reachable from the start through linked doorways.
    start = spec["start_room"]
    reached, frontier = {start}, [start]
    while frontier:
        room = frontier.pop()
        for a, b in links:
            for x, y in ((a, b), (b, a)):
                if x[0] == room and y[0] not in reached:
                    reached.add(y[0])
                    frontier.append(y[0])
    assert reached == set(names), "unreachable rooms: %s" % sorted(set(names) - reached)
    assert any(spec["locked_exit"] in link for link in links), "the locked exit is not on a doorway"
    lo, hi = spec["rooms"]
    assert lo <= len(layout) <= hi, "%s has %d rooms, not %d to %d" % (spec["floor_id"], len(layout), lo, hi)
    # Independent loops (cycle rank) of the room graph: doorways - rooms + 1 for a connected floor.
    loops = len(links) - len(names) + 1
    lo, hi = spec["loops"]
    assert lo <= loops <= hi, "%s has %d loops, not %d to %d" % (spec["floor_id"], loops, lo, hi)
    safe = [n for n, k, _, _ in layout if ROOMS[k].get("safe")]
    assert safe == [spec["exit_zone_room"]], "one safe room, the exit zone room: %s" % safe
    # Stairs: one way down, from the safe room; at most one way in, into the start room.
    linked = {frozenset((a[0], b[0])) for a, b in links}
    for kind, joined_to, count in (("stairs_down", spec["exit_zone_room"], (1,)), ("stairs_up", start, (0, 1))):
        rooms = [(n, yaw) for n, k, _, yaw in layout if k == kind]
        assert len(rooms) in count, "%s: %d %s rooms" % (spec["floor_id"], len(rooms), kind)
        for name, yaw in rooms:
            assert yaw == 0, "%s must stand at yaw 0 (descents head towards screen up)" % name
            assert frozenset((name, joined_to)) in linked, "%s is not joined to %s" % (name, joined_to)
    return rects, sockets, links, sealed, loops


def room_point(centers, room, local):
    center, yaw = centers[room]
    return compose((center[0], 0, center[1]), yaw, (local[0], 0, local[1]))


def build_floor(spec):
    rects, sockets, links, sealed, loops = check_layout(spec)
    layout = spec["layout"]
    kinds = {n: k for n, k, _, _ in layout}
    s = Scene()
    o = spec["objective"]
    s.node(spec["root"], "Node3D", props=[
        ("script", s.ext("Script", BOSS_LEVEL_SCRIPT if o["kind"] == "boss" else LEVEL_SCRIPT)),
        ("floor_id", '"%s"' % spec["floor_id"]),
    ])
    s.node("WorldEnvironment", "WorldEnvironment", ".", [("environment", s.ext("Environment", ENVIRONMENT))])

    xs = [r[0] for r in rects.values()] + [r[2] for r in rects.values()]
    zs = [r[1] for r in rects.values()] + [r[3] for r in rects.values()]
    grid_center = ((min(xs) + max(xs)) / 2, GRID_LIFT_M, (min(zs) + max(zs)) / 2)
    grid_size = (max(xs) - min(xs) + 2 * GRID_MARGIN_M, max(zs) - min(zs) + 2 * GRID_MARGIN_M)
    grid_mesh = s.sub("PlaneMesh", [("material", s.ext("ShaderMaterial", GRID_MATERIAL)), ("size", v2(grid_size))])
    s.node("Grid", "MeshInstance3D", ".", [("transform", xform(grid_center)), ("cast_shadow", "0"), ("mesh", grid_mesh)])

    s.node(NAV_REGION, "NavigationRegion3D", ".", [("navigation_mesh", s.sub("NavigationMesh", NAV_MESH_PROPS))])
    s.node("Rooms", "Node3D", NAV_REGION)
    centers = {}
    for name, kind, center, yaw in layout:
        centers[name] = (center, yaw)
        props = [("transform", yaw_xform((center[0], 0, center[1]), yaw))]
        if sealed[name]:
            props.append(("sealed_sockets", "PackedStringArray(%s)" % ", ".join('"%s"' % n for n in sorted(sealed[name]))))
        s.node(name, parent=ROOMS_PATH, instance=s.ext("PackedScene", room_path(kind)), props=props)

    objective_node = pascal(o["objective_id"])
    if o["kind"] == "boss":
        # The boss is placed with the enemies below; only the locked exit and the exit zone here.
        s.node("Objectives", "Node3D", ".")
    elif o["kind"] == "interact":
        # The objective machine is level geometry (navigation goes round it); the interact point
        # and the locked exit are not baked (see FloorLevel and LockedExit).
        assert o["spot"] in ROOMS[kinds[o["room"]]].get("objective", []), "%s has no such objective spot" % o["room"]
        room_center, room_yaw = centers[o["room"]]
        spot = room_point(centers, o["room"], o["spot"])
        spot_yaw = room_yaw + o["spot"][2]
        s.node("Machines", "Node3D", NAV_REGION)
        s.node(pascal(o["piece"]), parent=NAV_REGION + "/Machines", instance=s.ext("PackedScene", piece_path(o["piece"])),
               props=[("transform", yaw_xform(spot, spot_yaw))])
        s.node("Objectives", "Node3D", ".")
        s.node(objective_node, parent="Objectives", instance=s.ext("PackedScene", objective_path("interact_point")),
               props=[("transform", yaw_xform(compose(spot, spot_yaw, o["interact"]), spot_yaw)),
                      ("objective_id", '"%s"' % o["objective_id"])])
    else:
        assert o["kind"] == "keycard", o["kind"]
        # The card reader stands on one of the room's pickup spawns (clear floor, on the navmesh),
        # which is then not used for a pickup.
        assert (o["room"], o["marker"]) not in [(r, m) for r, m, _ in spec["pickups"]], "keycard marker has a pickup"
        index = int(o["marker"].replace("Pickup", "")) - 1
        spot = room_point(centers, o["room"], ROOMS[kinds[o["room"]]]["pickup"][index])
        s.node("Objectives", "Node3D", ".")
        s.node(objective_node, parent="Objectives", instance=s.ext("PackedScene", objective_path("keycard")),
               props=[("transform", xform(spot)), ("objective_id", '"%s"' % o["objective_id"])])
    exit_pos, exit_yaw = sockets[spec["locked_exit"]]
    s.node("LockedExit", parent="Objectives", instance=s.ext("PackedScene", objective_path("locked_exit")),
           props=[("transform", yaw_xform(exit_pos, exit_yaw)), ("required_objective", '"%s"' % o["objective_id"])])
    # The exit zone is the landing at the head of the down stairs, beyond the safe room.
    down = [n for n, k, _, _ in layout if k == "stairs_down"][0]
    zone = room_point(centers, down, ROOMS["stairs_down"]["exit_zone"])
    s.node("ExitZone", parent="Objectives", instance=s.ext("PackedScene", objective_path("exit_zone")),
           props=[("transform", xform(zone))])

    # Pickups go straight under their room's pickup spawn markers.
    used = set()
    for room, marker, pickup_id in spec["pickups"]:
        assert (room, marker) not in used, "two pickups on %s/%s" % (room, marker)
        used.add((room, marker))
        assert int(marker.replace("Pickup", "")) <= len(ROOMS[kinds[room]]["pickup"]), "%s has no %s" % (room, marker)
        s.node(pascal(pickup_id), parent="%s/%s/PickupSpawns/%s" % (ROOMS_PATH, room, marker),
               instance=s.ext("PackedScene", PICKUP_SCENE % pickup_id))

    # Hand-placed enemies (Agent 2's convention: Mimics where a crate would look natural,
    # Listeners in quiet side rooms). Never in the safe room.
    enemies = spec.get("enemies", [])
    if enemies or o["kind"] == "boss":
        s.node("Enemies", "Node3D", ".")
    if o["kind"] == "boss":
        assert not ROOMS[kinds[o["room"]]].get("safe"), "no boss in the safe room"
        s.node(o["node"], parent="Enemies", instance=s.ext("PackedScene", o["scene"]),
               props=[("transform", xform(room_point(centers, o["room"], o["local"])))])
    for room, kind, local in enemies:
        assert kind in PLACED_ENEMIES, kind
        assert not ROOMS[kinds[room]].get("safe"), "no enemies in the safe room"
        s.node(pascal(kind) + room, parent="Enemies", instance=s.ext("PackedScene", ENEMY_SCENE % kind),
               props=[("transform", xform(room_point(centers, room, local)))])

    # The act's props in every room (tools/gen_dressing.py), clear of the player spawn and the
    # enemies placed above; the boss's room stays bare.
    keep = {}
    for room, local in [spec["player_spawn"]] + [(r, l) for r, _, l in enemies]:
        keep.setdefault(room, []).append(tuple(local))
    dressed = add_dressing(s, spec["floor_id"], layout, centers, keep, (o["room"],) if o["kind"] == "boss" else ())

    s.node("Spawns", "Node3D", ".")
    spawn = room_point(centers, spec["player_spawn"][0], spec["player_spawn"][1])
    s.node("PlayerSpawn", "Marker3D", "Spawns", [("transform", xform(spawn))])

    s.write(spec["out"])
    stairs = sum(1 for _, k, _, _ in layout if k in STAIRS_KINDS)
    print(spec["floor_id"], "rooms", len(layout), "(stairwells %d)" % stairs, "doorways", len(links), "loops", loops,
          "sealed", sum(len(v) for v in sealed.values()), "pickups", len(spec["pickups"]), "placed enemies", len(enemies), "props", dressed)
