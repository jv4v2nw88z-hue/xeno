# Generates scenes/levels/pump_halls_boss.tscn: Act 1 (Pump halls), the boss floor after floor 3
# (docs/02-core-loop.md: three floors, then the act boss). PLACEHOLDER layout: a small antechamber
# with supplies (the player arrives down the stairs south of it), a corridor, and the arena (the large room) with the Act 1 boss (Boss,
# scenes/enemies/boss_act1.tscn) asleep at its north end. Beyond the arena's north-east door a
# corridor leads to a locked exit and the stairs down to Act 2. Killing the boss clears the act
# (BossFloor: objective kill_boss) and opens the locked exit; the player walks down the stairs as on
# any floor. No safe room. The boss sleeps until the player is inside the arena, which then locks
# (BossArena) until the boss dies.
# Run tools/gen_kit.py and tools/gen_rooms.py first.
# Usage (from the project root): python -B tools/gen_pump_halls_boss.py
import math
import sys

from gen_common import GRID_MATERIAL, Scene, v2, xform, yaw_xform
from gen_dressing import add_dressing
from gen_floor_common import ENVIRONMENT, EPS, GRID_LIFT_M, GRID_MARGIN_M, PICKUP_SCENE, pascal, room_point, room_rect, world_sockets
from gen_kit import CELL_M, objective_path
from gen_rooms import NAV_MESH_PROPS, NAV_REGION, ROOMS, room_path

OUT = "scenes/levels/pump_halls_boss.tscn"
FLOOR_ID = "pump_halls_boss"
ROOT = "PumpHallsBoss"
LEVEL_SCRIPT = "res://scripts/levels/boss_floor.gd"
BOSS_SCENE = "res://scenes/enemies/boss_act1.tscn"
ARENA_SCRIPT = "res://scripts/levels/boss_arena.gd"
ROOMS_PATH = NAV_REGION + "/Rooms"

# (node name, room kind, centre (x, z) in m, yaw in degrees). Screen up is -Z.
LAYOUT = [
    ("Antechamber", "medium", (0, 0), 0),
    ("CorridorArena", "corridor", (0, -12), 0),
    ("Arena", "large", (0, -26), 0),
    ("StairsUp", "stairs_up", (0, 10), 0),
    # Through the arena's north-east door (SocketN2, x = +4): the way down once the boss is dead.
    ("CorridorExit", "corridor", (4, -40), 0),
    ("StairsDown", "stairs_down", (4, -50), 0),
]
# The doorway the locked exit fills (it opens on Events.objective_completed(kill_boss)).
LOCKED_EXIT = ("CorridorExit", "SocketN")
OBJECTIVE_ID = "kill_boss"
START_ROOM = "Antechamber"
# On the landing at the foot of the arrival stairs (docs/contracts.md), clear of the first step.
PLAYER_SPAWN = ("StairsUp", (0, -1))
# The boss sleeps at the far (north) end of the arena, room-local (x, z).
BOSS = ("Arena", "BossAct1", (0, -4))
# (room, pickup spawn marker, pickup id from data/pickups.json): stock up before the fight.
PICKUPS = [
    ("Antechamber", "Pickup1", "ammo"),
    ("Antechamber", "Pickup2", "medkit"),
    ("Antechamber", "Pickup3", "battery"),
    ("Arena", "Pickup1", "ammo"),
    ("Arena", "Pickup2", "ammo"),
    ("Arena", "Pickup3", "medkit"),
]


def check_layout():
    rects = {name: room_rect(kind, center, yaw) for name, kind, center, yaw in LAYOUT}
    names = list(rects)
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            ra, rb = rects[a], rects[b]
            overlap = min(ra[2], rb[2]) - max(ra[0], rb[0]) > EPS and min(ra[3], rb[3]) - max(ra[1], rb[1]) > EPS
            assert not overlap, "rooms %s and %s overlap" % (a, b)
    for name, kind, center, yaw in LAYOUT:
        assert all(abs(c / CELL_M - round(c / CELL_M)) < EPS for c in center), "%s is off the grid" % name
        assert not ROOMS[kind].get("safe"), "the boss floor has no safe room"
    sockets = {}
    for name, kind, center, yaw in LAYOUT:
        sockets.update(world_sockets(name, kind, center, yaw))
    assert LOCKED_EXIT in sockets, "no socket %s" % (LOCKED_EXIT,)
    links, sealed = [], {name: [] for name in names}
    for key, (pos, facing) in sockets.items():
        partner = [k for k, (p, fa) in sockets.items()
                   if k[0] != key[0] and math.dist(p, pos) < EPS and (fa - facing) % 360 == 180]
        if partner:
            if key < partner[0]:
                links.append((key, partner[0]))
        else:
            sealed[key[0]].append(key[1])
    # A straight line: antechamber -> corridor -> arena.
    linked = {room for link in links for room, _ in link}
    assert linked == set(names), "unlinked rooms: %s" % sorted(set(names) - linked)
    assert len(links) == len(names) - 1, "the boss floor is one straight route, %d doorways" % len(links)
    assert any(LOCKED_EXIT in link for link in links), "the locked exit is not on a doorway"
    return rects, links, sealed, sockets


def main():
    rects, links, sealed, sockets = check_layout()
    kinds = {n: k for n, k, _, _ in LAYOUT}
    centers = {n: (c, y) for n, _, c, y in LAYOUT}
    s = Scene()
    s.node(ROOT, "Node3D", props=[
        ("script", s.ext("Script", LEVEL_SCRIPT)),
        ("floor_id", '"%s"' % FLOOR_ID),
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
    for name, kind, center, yaw in LAYOUT:
        props = [("transform", yaw_xform((center[0], 0, center[1]), yaw))]
        if sealed[name]:
            props.append(("sealed_sockets", "PackedStringArray(%s)" % ", ".join('"%s"' % n for n in sorted(sealed[name]))))
        s.node(name, parent=ROOMS_PATH, instance=s.ext("PackedScene", room_path(kind)), props=props)

    used = set()
    for room, marker, pickup_id in PICKUPS:
        assert (room, marker) not in used, "two pickups on %s/%s" % (room, marker)
        used.add((room, marker))
        assert int(marker.replace("Pickup", "")) <= len(ROOMS[kinds[room]]["pickup"]), "%s has no %s" % (room, marker)
        s.node(pascal(pickup_id), parent="%s/%s/PickupSpawns/%s" % (ROOMS_PATH, room, marker),
               instance=s.ext("PackedScene", PICKUP_SCENE % pickup_id))

    # The locked exit and the exit zone (the landing at the head of the down stairs), as on every
    # floor (tools/gen_floor_common.py); neither is baked into the navigation mesh.
    s.node("Objectives", "Node3D", ".")
    exit_pos, exit_yaw = sockets[LOCKED_EXIT]
    s.node("LockedExit", parent="Objectives", instance=s.ext("PackedScene", objective_path("locked_exit")),
           props=[("transform", yaw_xform(exit_pos, exit_yaw)), ("required_objective", '"%s"' % OBJECTIVE_ID)])
    zone = room_point(centers, "StairsDown", ROOMS["stairs_down"]["exit_zone"])
    s.node("ExitZone", parent="Objectives", instance=s.ext("PackedScene", objective_path("exit_zone")),
           props=[("transform", xform(zone))])

    # Outside the navigation region: a moving body is never baked into the floor.
    s.node("Enemies", "Node3D", ".")
    room, node_name, local = BOSS
    s.node(node_name, parent="Enemies", instance=s.ext("PackedScene", BOSS_SCENE),
           props=[("transform", xform(room_point(centers, room, local)))])

    # The arena locks: the boss sleeps until the player is inside its room, then the doorways shut
    # until it dies (BossArena; Brian, 2026-12-17). Under Objectives, outside the navigation region.
    s.node("BossArena", "Node3D", "Objectives", [
        ("script", s.ext("Script", ARENA_SCRIPT)),
        ("room", 'NodePath("../../%s/%s")' % (ROOMS_PATH, room)),
        ("boss", 'NodePath("../../Enemies/%s")' % node_name),
    ])

    # The act's props (tools/gen_dressing.py); the arena stays bare for the fight.
    add_dressing(s, FLOOR_ID, LAYOUT, centers, {PLAYER_SPAWN[0]: [PLAYER_SPAWN[1]]}, (BOSS[0],))

    s.node("Spawns", "Node3D", ".")
    spawn = room_point(centers, PLAYER_SPAWN[0], PLAYER_SPAWN[1])
    s.node("PlayerSpawn", "Marker3D", "Spawns", [("transform", xform(spawn))])
    s.write(OUT)
    print(FLOOR_ID, "rooms", len(LAYOUT), "doorways", len(links), "sealed", sum(len(v) for v in sealed.values()),
          "pickups", len(PICKUPS))


if __name__ == "__main__":
    sys.exit(main())
