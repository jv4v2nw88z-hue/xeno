# Xeno

A top-down roguelike horror shooter. You see the world only as a lidar point cloud, and every scan
pulse that reveals enemies also tells them where you are. Dead Ops Arcade controls and pickups,
survival-horror pacing, a story told across runs.

Built with **Godot 4.6+** (standard build, GDScript). The design lives in [`docs/`](docs/00-overview.md);
the working rules for Claude Code live in [`CLAUDE.md`](CLAUDE.md).

**Status:** phase 1, pulse prototype. All five prototype systems are written but have **not been
run yet** (no Godot on the machine they were written on). Start with "First run" below.

## Open and run

1. Install Godot 4.6 or later, standard build: https://godotengine.org/download
   On Windows, keep the `_console.exe` next to the main exe; the scripts below use it.
2. Install Git LFS once per machine: `git lfs install`
3. In Godot's Project Manager, choose **Import** and pick this folder's `project.godot`.
4. Press **F5** to start at the hub: E / A / Enter starts a run (the grey box with two Drifters). Die and the run ends: a summary, then R / Back returns to the hub. Or open a scene in `scenes/tests/` and press **F6**.

## First run

```powershell
.\tools\run_tests.ps1 -Godot "C:\path\to\Godot_v4.6-stable_win64_console.exe"
.\tools\run_stress_test.ps1 -Godot "C:\path\to\Godot_v4.6-stable_win64_console.exe"
```

`run_tests.ps1` runs every test scene headless and exits with the number of failed scenes.
`run_stress_test.ps1` opens a 1920x1080 window for about 40 seconds and writes
`docs/stress-test-latest.md`. Or set `$env:GODOT` once and drop `-Godot`.

## Controls

| Action | Keyboard and mouse | Gamepad |
| --- | --- | --- |
| Move | WASD | Left stick |
| Aim | Mouse | Right stick |
| Pulse | Space | RB |
| Fire (hold) | Left mouse button | RT |
| Passive sweep on/off | Tab | D-pad up |
| Reload | R | X |
| Throw a decoy | G | Y |
| Restart after death | R | Back |
| Show the grey box (debug) | F1 | — |
| Focus beam, ability, interact, pause | RMB, Q, E, Esc | LT, LB, A, Start |

The ability (Overclock, or Ines's Survey beacon) is once per room: it is ready again when you walk
into a room you haven't been in on this floor (not a corridor or stairwell). The pause menu has the
volumes, screen shake and the sensor colours (default or a colour-blind palette).

## Test scenes

| Scene | What to look at |
| --- | --- |
| `scenes/tests/test_player.tscn` | Move and aim on a dark floor with a faint grid. The camera follows. |
| `scenes/tests/test_audio.tscn` | Use headphones. Pulse (Space): a ping, then echoes from each wall, nearest first, placed where the wall is. A Drifter in the corridor moans every few seconds off to your right, growls when it hears you and cries out when you shoot it dead. |
| `scenes/tests/test_grey_box.tscn` | Two rooms and a corridor you can't see: only the unbroken floor grid shows. Walk into walls; F1 shows them. |
| `scenes/tests/test_pulse.tscn` | Space sends a pulse: a ring that paints walls with dots that fade over 30 s. The battery pickup shows amber. HUD top left. |
| `scenes/tests/test_passive_sweep.tscn` | Stand still: a green radar line circles you and paints the walls within 6 m with faint dots that fade in 3 s. Each pass paints the whole body of the Drifter 3 m away (frozen for this test) in red; the battery pickup stays dark. Tab turns the sweep off and on. |
| `scenes/tests/test_gun.tscn` | A Drifter stands 4 m east in the dark; the sweep shows it as red blips. Hold the left mouse button on it: each hit flashes red and slows it, the noise draws it to you, six hits burst it into red dots. Shoot a wall to see impact dots. |
| `scenes/tests/test_point_cloud.tscn` | Rings of points every second: green walls, red enemies, amber pickups, dimming and shrinking with age. P swaps quads and hardware points. |
| `scenes/tests/test_run.tscn` | The run scene with checks: you start on the spawn, two Drifters on theirs. Die and the run ends: SIGNAL LOST, then the summary (time, kills, data salvaged and kept, build lost); R / Back returns to the hub. |
| `scenes/tests/test_power_ups.tscn` | Pulse (Space) to see four cases. Walk east (D) onto OVERCHARGE and pulse as fast as you like for 10 s. FLOODLIGHT keeps the room lit for 8 s without a sound. Take DECOY, aim and press G to throw it; it pings. EMP kills every enemy within 20 m. |
| `scenes/tests/test_upgrades_run.tscn` | F6 starts Pump halls floor 1 with the first story upgrade, the auto scanner: a small ring scans around you every 6 s and a banner names it. Then the upgrade pick opens: 3 cards, press 1, 2 or 3 or click one, or Skip. The held count (at most 5) is under the title. |
| `scenes/tests/test_ammo.tscn` | Hold fire and watch the count bottom-right (magazine / reserve). Empty the magazine and it reloads itself (about 2 s); R reloads early. Run both dry and the trigger just clicks. Walk east (D) over the ammo box to refill the reserve. |
| `scenes/tests/test_pickups.tscn` | Three medkits and a battery case lie around you, invisible. Pulse (Space) and they show as amber cases with their names. At full health walking over one does nothing; press K (this scene only) to lose 40 health, then walk over one: a chime, a green flash, and the hull bar climbs 30 hp over about 13 s. |
| `scenes/tests/test_drifter_attack.tscn` | A Drifter 3 m east senses you and shuffles over. Listen for the snarl: back off (A) to dodge, or shoot it to cancel the swing. Stand still and it hits you: its body flashes red, the screen flashes, the hull bar drops. Five hits and the signal is lost; press R to restart. |
| `scenes/tests/test_drifter.tscn` | Pulse once: the Drifter in the corridor flashes red with a distance label, then shuffles to where you pulsed. Move away after pulsing; it goes to the old spot. |
| `scenes/tests/test_stress.tscn` | 200,000 points, four measured phases, then it quits. Run it through `tools/run_stress_test.ps1`. |

## Layout

`data/` tuning JSON · `scenes/` · `scripts/` · `shaders/` · `assets/` · `docs/` design and working docs ·
`tools/` test and stress runners · `.claude/skills/` project skills (`/new-system`, `/tune`,
`/playtest-notes`, `/asset-import`).
