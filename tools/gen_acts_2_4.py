# Generates the PLACEHOLDER floors of Acts 2, 3 and 4 (docs/07-story-world.md):
#   scenes/levels/crew_quarters_0{1,2,3}.tscn   Act 2, Crew quarters
#   scenes/levels/survey_labs_0{1,2,3}.tscn     Act 3, Survey labs
#   scenes/levels/cavern_0{1,2,3}.tscn          Act 4, the Cavern
# Grey-box only, hand-arranged from the same kit rooms as the Pump halls (tools/gen_rooms.py), on
# the shared checks and scene writing of tools/gen_floor_common.py. Room names, objectives and
# layouts are placeholders for Brian to replace; nothing here is design. Every floor (Pump halls
# pattern): an objective, a safe room behind a locked exit, pickups on markers, stairs down at the
# end, and arrival stairs at the start (so the descent runs act to act). Each act's third floor
# is its boss floor (BossFloor): the act's PLACEHOLDER boss (scenes/enemies/boss_actN.tscn) sleeps
# in the BossArena, and its death (objective kill_boss) opens the locked exit to the stairs down.
# Run tools/gen_kit.py and tools/gen_rooms.py first.
# Usage (from the project root): python -B tools/gen_acts_2_4.py [floor_id ...]   (no ids = all nine)
import sys

from gen_floor_common import build_floor
from gen_kit import CELL_M
from gen_rooms import CAVE_FROM, CAVE_KEEP, ROOMS

BOSS_SCENE = "res://scenes/enemies/boss_act%d.tscn"
BOSS_OBJECTIVE = "kill_boss"
# Where each act's boss sleeps: the arena's north end, room-local (x, z), as on Act 1's boss floor.
BOSS_SPOT = (0, -4)


def size_m(kind, yaw=0):
    w, d = (c * CELL_M for c in ROOMS[kind]["size"])
    return (d, w) if yaw % 180 else (w, d)


class Plan:
    """A floor built north (screen up, -Z) along a spine of rooms joined N to S, plus side rooms.

    spine(): the next room's south doorway meets the last room's north doorway at x (rooms with a
    single N/S door at offset 0 keep x; after a large room pass x = +-4, one of its two north doors).
    east()/west(): a side room joined to a room's E or W doorway (offset 0).
    """

    def __init__(self):
        self.layout = []
        self.where = {}
        self.edge = None  # z of the last spine room's north edge

    def add(self, name, kind, center, yaw=0):
        self.layout.append((name, kind, center, yaw))
        self.where[name] = (kind, center, yaw)

    def spine(self, name, kind, x=0, yaw=0):
        d = size_m(kind, yaw)[1]
        z = d / 2 if self.edge is None else self.edge - d / 2
        self.add(name, kind, (x, z), yaw)
        self.edge = z - d / 2
        return self

    def side(self, of, name, kind, east, yaw=0):
        okind, (ox, oz), oyaw = self.where[of]
        ow = size_m(okind, oyaw)[0]
        w = size_m(kind, yaw)[0]
        x = ox + (ow / 2 + w / 2) * (1 if east else -1)
        self.add(name, kind, (x, oz), yaw)
        return self

    def east(self, of, name, kind):
        # A small room has only N and E doors: turned 180 its E door faces west.
        return self.side(of, name, kind, True, 180 if kind == "small" else 0)

    def west(self, of, name, kind):
        return self.side(of, name, kind, False, 0)

    def ring(self, a, b, prefix, east=True):
        """A loop beside spine rooms a and b (one corridor apart): a medium beside each (east or
        west), joined by a corridor. prefix + A, Link, B."""
        self.side(a, prefix + "A", "medium", east)
        _, (ex, ez), _ = self.where[prefix + "A"]
        _, (_, bz), _ = self.where[b]
        link_d = size_m("corridor")[1]
        assert abs((ez - bz) - (size_m("medium")[1] + link_d)) < 1e-6, "%s and %s are not one corridor apart" % (a, b)
        self.add(prefix + "Link", "corridor", (ex, ez - size_m("medium")[1] / 2 - link_d / 2))
        self.side(b, prefix + "B", "medium", east)
        return self

    def ring_east(self, a, b, prefix):
        return self.ring(a, b, prefix, True)


def standard_end(plan, x=0):
    plan.spine("CorridorExit", "corridor", x)
    plan.spine("SafeRoom", "safe", x)
    plan.spine("StairsDown", "stairs_down", x)


def start(plan, start_kind="medium"):
    plan.spine("StairsUp", "stairs_up")
    plan.spine("Start", start_kind)


# Placeholder pickup mixes: each act a little leaner than the last (docs/02-core-loop.md: ammo and
# battery run short). Values are pickup ids of data/pickups.json.
def pickups(*rows):
    return [tuple(r) for r in rows]


# --- Act 2: Crew quarters (placeholder) -----------------------------------------------------------

def crew_quarters_01():
    p = Plan()
    start(p)
    p.west("Start", "Locker", "small").east("Start", "Showers", "small")
    p.spine("CorridorBunks", "corridor").spine("Bunks", "large")
    p.west("Bunks", "BunkWest", "medium").east("Bunks", "Laundry", "junction")
    p.spine("CorridorNW", "corridor", -4)
    p.add("CorridorNE", "corridor", (4, p.where["CorridorNW"][1][1]))
    p.spine("Lounge", "large", 0, 180)
    p.east("Lounge", "Cabin", "small")
    standard_end(p)
    return dict(
        floor_id="crew_quarters_01", root="CrewQuarters01", layout=p.layout,
        objective=dict(kind="keycard", room="BunkWest", marker="Pickup2", objective_id="find_bunk_keycard"),
        pickups=pickups(("Locker", "Pickup1", "ammo"), ("Showers", "Pickup1", "medkit"),
                        ("Bunks", "Pickup1", "ammo"), ("Bunks", "Pickup3", "battery"),
                        ("BunkWest", "Pickup1", "ammo"), ("Laundry", "Pickup1", "decoy"),
                        ("Lounge", "Pickup2", "ammo"), ("Lounge", "Pickup4", "medkit"),
                        ("Cabin", "Pickup1", "battery"), ("SafeRoom", "Pickup1", "ammo")),
        enemies=[("Bunks", "mimic", (7.4, -5.3)), ("Lounge", "mimic", (7.4, -5.3)),
                 ("BunkWest", "listener", (-4.0, -2.0)), ("Cabin", "listener", (1.5, 1.5))],
        rooms=(14, 18), loops=(1, 2))


def crew_quarters_02():
    p = Plan()
    start(p)
    p.west("Start", "Cabins", "small")
    p.spine("Corridor1", "corridor").spine("Hall", "medium")
    p.ring_east("Start", "Hall", "Wing")
    p.west("Hall", "Bath", "medium")
    p.spine("Corridor2", "corridor").spine("Commons", "large")
    p.west("Commons", "Pantry", "small").east("Commons", "Chapel", "medium")
    p.spine("CorridorGalley", "corridor", 4).spine("Galley", "medium", 4)
    p.west("Galley", "Cold", "small")
    standard_end(p, 4)
    return dict(
        floor_id="crew_quarters_02", root="CrewQuarters02", layout=p.layout,
        objective=dict(kind="interact", room="Commons", spot=(0, -3, 0), piece="terminal", interact=(0, 0, -1.2),
                       objective_id="read_crew_log"),
        pickups=pickups(("Cabins", "Pickup1", "ammo"), ("WingA", "Pickup1", "medkit"),
                        ("WingB", "Pickup2", "ammo"), ("Bath", "Pickup1", "battery"),
                        ("Commons", "Pickup1", "ammo"), ("Commons", "Pickup2", "overcharge"),
                        ("Pantry", "Pickup1", "ammo"), ("Chapel", "Pickup1", "medkit"),
                        ("Galley", "Pickup2", "ammo"), ("Cold", "Pickup1", "battery")),
        enemies=[("Hall", "mimic", (3.4, -4.5)), ("Commons", "mimic", (7.4, -5.3)),
                 ("Chapel", "mimic", (3.4, -4.5)), ("Bath", "listener", (-4.0, -2.0)),
                 ("Cold", "listener", (1.5, 1.5))],
        rooms=(17, 22), loops=(1, 2))


def boss_floor(floor_id, root, act, side_kind, pickup_rows, enemies):
    """An act's third floor: a short run of rooms to a large Boss arena where the act's boss sleeps
    at the north end, then the locked exit, the safe room and the stairs down."""
    p = Plan()
    start(p)
    p.west("Start", "Armoury", "small")
    p.spine("Corridor1", "corridor").spine("Hall", "medium")
    p.ring_east("Start", "Hall", "Wing")
    p.west("Hall", "Side", side_kind)
    p.spine("Corridor2", "corridor").spine("Antechamber", "junction")
    p.spine("Corridor3", "corridor").spine("BossArena", "large")
    p.spine("CorridorExit", "corridor", 4)
    p.spine("SafeRoom", "safe", 4)
    p.spine("StairsDown", "stairs_down", 4)
    return dict(
        floor_id=floor_id, root=root, layout=p.layout,
        objective=dict(kind="boss", room="BossArena", local=BOSS_SPOT, objective_id=BOSS_OBJECTIVE,
                       scene=BOSS_SCENE % act, node="BossAct%d" % act),
        pickups=pickups(*pickup_rows), enemies=enemies, rooms=(15, 20), loops=(1, 2))


def crew_quarters_03():
    return boss_floor("crew_quarters_03", "CrewQuarters03", 2, "medium",
                      [("Armoury", "Pickup1", "ammo"), ("Armoury", "Pickup2", "medkit"),
                       ("WingA", "Pickup1", "ammo"), ("WingB", "Pickup1", "battery"),
                       ("Side", "Pickup1", "ammo"), ("Antechamber", "Pickup1", "emp"),
                       ("BossArena", "Pickup1", "ammo"), ("BossArena", "Pickup2", "medkit"),
                       ("SafeRoom", "Pickup1", "ammo")],
                      [("Hall", "mimic", (3.4, -4.5)), ("WingB", "mimic", (3.4, -4.5)),
                       ("Side", "listener", (-4.0, -2.0))])


# --- Act 3: Survey labs (placeholder) -------------------------------------------------------------

def survey_labs_01():
    p = Plan()
    start(p, "junction")
    p.west("Start", "Decon", "small").east("Start", "Lockers", "medium")
    p.spine("Corridor1", "corridor").spine("LabA", "medium")
    p.spine("Corridor2", "corridor").spine("LabB", "medium")
    p.ring_east("LabA", "LabB", "Obs")
    p.west("LabA", "Cold", "small").west("LabB", "Samples", "medium")
    p.spine("Corridor3", "corridor").spine("ScannerHall", "large")
    p.east("ScannerHall", "Control", "medium")
    standard_end(p, -4)
    return dict(
        floor_id="survey_labs_01", root="SurveyLabs01", layout=p.layout,
        objective=dict(kind="interact", room="ScannerHall", spot=(0, -3, 0), piece="generator", interact=(-0.4, 0, -1.6),
                       objective_id="restart_scanner_array"),
        pickups=pickups(("Decon", "Pickup1", "ammo"), ("Lockers", "Pickup1", "medkit"),
                        ("LabA", "Pickup1", "ammo"), ("ObsA", "Pickup1", "battery"),
                        ("Samples", "Pickup2", "ammo"), ("ScannerHall", "Pickup1", "ammo"),
                        ("Control", "Pickup1", "medkit"), ("Cold", "Pickup1", "decoy")),
        enemies=[("LabA", "mimic", (3.4, -4.5)), ("LabB", "mimic", (3.4, -4.5)),
                 ("ScannerHall", "mimic", (7.4, -5.3)), ("Samples", "listener", (-4.0, -2.0)),
                 ("Cold", "listener", (1.5, 1.5)), ("Control", "listener", (-4.0, -2.0))],
        rooms=(17, 22), loops=(1, 2))


def survey_labs_02():
    p = Plan()
    start(p)
    p.west("Start", "Office", "small")
    p.spine("Corridor1", "corridor").spine("Atrium", "large")
    p.west("Atrium", "Archive", "medium").east("Atrium", "Server", "junction")
    p.spine("CorridorNW", "corridor", -4)
    p.add("CorridorNE", "corridor", (4, p.where["CorridorNW"][1][1]))
    p.spine("Cells", "large", 0, 180)
    p.west("Cells", "Cell9", "medium").east("Cells", "Watch", "small")
    p.spine("Corridor2", "corridor").spine("Checkpoint", "medium")
    standard_end(p)
    return dict(
        floor_id="survey_labs_02", root="SurveyLabs02", layout=p.layout,
        objective=dict(kind="keycard", room="Cell9", marker="Pickup3", objective_id="find_lab_keycard"),
        pickups=pickups(("Office", "Pickup1", "ammo"), ("Atrium", "Pickup1", "ammo"),
                        ("Atrium", "Pickup2", "battery"), ("Archive", "Pickup1", "medkit"),
                        ("Server", "Pickup1", "ammo"), ("Cells", "Pickup1", "ammo"),
                        ("Watch", "Pickup1", "overcharge"), ("Checkpoint", "Pickup1", "medkit")),
        enemies=[("Atrium", "mimic", (7.4, -5.3)), ("Cells", "mimic", (7.4, -5.3)),
                 ("Checkpoint", "mimic", (3.4, -4.5)), ("Archive", "listener", (-4.0, -2.0)),
                 ("Watch", "listener", (1.5, 1.5)), ("Cell9", "listener", (-4.0, -2.0))],
        rooms=(15, 20), loops=(1, 2))


def survey_labs_03():
    return boss_floor("survey_labs_03", "SurveyLabs03", 3, "medium",
                      [("Armoury", "Pickup1", "ammo"), ("WingA", "Pickup1", "medkit"),
                       ("WingB", "Pickup1", "ammo"), ("Side", "Pickup1", "battery"),
                       ("Antechamber", "Pickup1", "ammo"), ("BossArena", "Pickup1", "ammo"),
                       ("BossArena", "Pickup2", "emp"), ("SafeRoom", "Pickup1", "medkit")],
                      [("Hall", "mimic", (3.4, -4.5)), ("WingA", "mimic", (3.4, -4.5)),
                       ("WingB", "mimic", (3.4, -4.5)), ("Side", "listener", (-4.0, -2.0)),
                       ("Armoury", "listener", (1.5, 1.5))])


# --- Act 4: the Cavern (placeholder) --------------------------------------------------------------
# docs/07-story-world.md wants organic point clouds and no walls you can trust. The layouts are
# planned with the station kinds, then caved(): every small, medium, large, corridor and junction
# becomes its rock-lined cave_ twin (tools/gen_rooms.py, same size, sockets and spawns); the safe
# room and the stairwells stay station rooms.

def caved(spec):
    spec["layout"] = [(name, "cave_" + kind if "cave_" + kind in CAVE_FROM else kind, center, yaw)
                      for name, kind, center, yaw in spec["layout"]]
    kinds = {name: kind for name, kind, _, _ in spec["layout"]}
    for room, _, local in spec.get("enemies", []):
        kind = kinds[room]
        if kind in CAVE_FROM:
            assert tuple(local) in CAVE_KEEP[kind] + [tuple(p) for p in ROOMS[kind]["enemy"]], \
                "%s: add %s to gen_rooms.py CAVE_KEEP[%s] so the rocks keep clear of it" % (room, local, kind)
    return spec


def cavern_01():
    p = Plan()
    start(p)
    p.west("Start", "Ledge", "small")
    p.spine("Tunnel1", "corridor").spine("Grotto", "medium")
    p.ring_east("Start", "Grotto", "Drift")
    p.west("Grotto", "Pool", "medium")
    p.spine("Tunnel2", "corridor").spine("Chamber", "large")
    p.west("Chamber", "Hollow", "junction")
    p.spine("TunnelNW", "corridor", -4)
    p.add("TunnelNE", "corridor", (4, p.where["TunnelNW"][1][1]))
    p.spine("Vault", "large", 0, 180)
    standard_end(p)
    return caved(dict(
        floor_id="cavern_01", root="Cavern01", layout=p.layout,
        objective=dict(kind="interact", room="Chamber", spot=(0, -3, 0), piece="terminal", interact=(0, 0, -1.2),
                       objective_id="plant_survey_beacon"),
        pickups=pickups(("Ledge", "Pickup1", "ammo"), ("DriftB", "Pickup1", "battery"),
                        ("DriftA", "Pickup1", "ammo"), ("Pool", "Pickup1", "medkit"),
                        ("Chamber", "Pickup1", "ammo"), ("Hollow", "Pickup1", "decoy"),
                        ("Vault", "Pickup2", "ammo"), ("Vault", "Pickup4", "medkit")),
        enemies=[("Grotto", "mimic", (3.4, -4.5)), ("Chamber", "mimic", (7.4, -5.3)),
                 ("Vault", "mimic", (7.4, -5.3)), ("DriftB", "mimic", (3.4, -4.5)),
                 ("Pool", "listener", (-4.0, -2.0)), ("Ledge", "listener", (1.5, 1.5)),
                 ("DriftA", "listener", (-4.0, -2.0))],
        rooms=(18, 24), loops=(2, 3)))


def cavern_02():
    p = Plan()
    start(p)
    p.west("Start", "Ledge", "small")
    p.spine("Tunnel1", "corridor").spine("Gallery", "medium")
    p.ring_east("Start", "Gallery", "Seam")
    p.spine("Tunnel2", "corridor").spine("Rift", "medium")
    p.ring("Gallery", "Rift", "Vein", east=False)
    p.east("Rift", "Hollow", "small")
    p.spine("Tunnel3", "corridor").spine("Nest", "large")
    standard_end(p, 4)
    return caved(dict(
        floor_id="cavern_02", root="Cavern02", layout=p.layout,
        objective=dict(kind="keycard", room="VeinB", marker="Pickup3", objective_id="find_core_key"),
        pickups=pickups(("Ledge", "Pickup1", "ammo"), ("SeamA", "Pickup1", "medkit"),
                        ("SeamB", "Pickup2", "ammo"), ("VeinB", "Pickup1", "battery"),
                        ("Rift", "Pickup1", "ammo"), ("Hollow", "Pickup1", "ammo"),
                        ("Nest", "Pickup1", "medkit"), ("Nest", "Pickup3", "overcharge")),
        enemies=[("Gallery", "mimic", (3.4, -4.5)), ("Rift", "mimic", (3.4, -4.5)),
                 ("Nest", "mimic", (7.4, -5.3)), ("SeamA", "mimic", (3.4, -4.5)),
                 ("VeinA", "listener", (-4.0, -2.0)), ("SeamB", "listener", (-4.0, -2.0)),
                 ("Hollow", "listener", (1.5, 1.5))],
        rooms=(18, 24), loops=(2, 3)))


def cavern_03():
    return caved(boss_floor("cavern_03", "Cavern03", 4, "junction",
                      [("Armoury", "Pickup1", "ammo"), ("WingA", "Pickup1", "medkit"),
                       ("WingB", "Pickup1", "ammo"), ("Antechamber", "Pickup1", "battery"),
                       ("BossArena", "Pickup1", "ammo"), ("BossArena", "Pickup2", "medkit"),
                       ("BossArena", "Pickup3", "emp")],
                      [("Hall", "mimic", (3.4, -4.5)), ("WingA", "mimic", (3.4, -4.5)),
                       ("WingB", "mimic", (3.4, -4.5)), ("BossArena", "mimic", (7.4, -5.3)),
                       ("Side", "mimic", (1.9, 3.0)), ("Armoury", "listener", (1.5, 1.5))]))


FLOORS = [crew_quarters_01, crew_quarters_02, crew_quarters_03, survey_labs_01, survey_labs_02,
          survey_labs_03, cavern_01, cavern_02, cavern_03]


def main(ids):
    for make in FLOORS:
        if ids and make.__name__ not in ids:
            continue
        spec = make()
        spec.update(out="scenes/levels/%s.tscn" % spec["floor_id"], start_room="Start",
                    player_spawn=("StairsUp", (0, -1)), locked_exit=("CorridorExit", "SocketN"),
                    exit_zone_room="SafeRoom")
        build_floor(spec)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
