# Playtest plan: vertical slice (phase 2 gate)

The phase 2 gate is a playtest of the vertical slice by people other than the two developers. This plan
says what to run, who plays, what to watch for and what counts as a pass. Write each session up in
[playtest-log.md](playtest-log.md) with the `/playtest-notes` skill.

**Note:** the phase 1 gate (grey-box playtest) has no entry in the playtest log yet. Run it first, or
fold its questions into session 1 below.

## The build

- **How to start:** play the project (F5) or the Windows build. The hub opens; `<` / `>` picks the
  character (WARDEN-7 is the slice character; Ines Varga is a stub); start a run. The run is Pump halls
  floor 1 (`scenes/run/run_pump_halls_01.tscn`) with the AI director.
- **Goal of a run:** restore power at the generator (hold E), then reach the exit, which opens once
  power is on. Dying ends the run.
- **Controls** (keyboard and mouse / pad):

| Action | Keys | Pad |
| --- | --- | --- |
| Move | WASD | left stick |
| Aim | mouse | right stick |
| Fire | LMB | RT |
| Pulse | Space | RB |
| Focus beam (hold) | RMB | LT |
| Overclock (ability) | Q | LB |
| Dodge | C | B |
| Sprint (hold) | Shift | L3 |
| Interact (hold) | E | A |
| Reload | R | |
| Decoy | G | |
| Pause (volume, shake) | Esc | Start |
| Debug overlay (threat meter) | F3 | |

- **Before each session:** note the commit, delete `user://settings.json` so the player starts on
  default volume and shake, and turn the debug overlay off. Record the screen and the player's voice if
  they agree.

## Who plays

- **Sessions:** at least 5, each with a different player; 30 minutes each (10 minutes free play, the
  rest on the tasks below).
- **Mix:** at least 2 people who play twin-stick or top-down shooters and at least 2 who play horror.
  At most 1 who has seen the game before.
- **Rule for the observer:** don't explain the lidar, the heat or the director. Answer only "how do I
  start" and control questions. Write down every time the player asks something.

## What to find out

Each question names the system it tests and what we watch for. Pillars are from `docs/00-overview.md`.

| # | Question | System | Watch for |
| --- | --- | --- | --- |
| 1 | Does the player understand they see only what they scan? | Lidar, sensor HUD (Agent 1) | Time to the first deliberate pulse; walking into walls after the dots fade |
| 2 | Do they feel the cost of scanning? | Pulse noise, director (Agents 1, 2) | Do they hold back a pulse when enemies are near? Do they say why? |
| 3 | Is heat readable for WARDEN-7? | Scanner heat, HUD (Agent 3) | First overheat: surprised or expected? Do they use Overclock on purpose? |
| 4 | Can they tell the enemies apart? | Drifter, Stalker, Mimic, Swarm (Agent 2) | Ask after the run: "what kinds of enemies were there?" |
| 5 | Does the Mimic land as a scare, or as unfair? | Mimic, disguised group (Agent 2) | Their reaction when a pickup or prop turns out to be one |
| 6 | Is the floor's pace tension, peak, then relief? | Director surge and relief (Agent 2) | Mark the time of each surge (debug overlay recorded off screen, or the log); ask "when was it quietest?" |
| 7 | Can they find the objective and the exit? | Floor 1, objective, locked exit (Agent 4) | Time to the generator; time from power to exit; any backtracking lost |
| 8 | Does the audio carry information? | Pulse echoes, footsteps, music (Agent 3) | Do they react to a sound before they see the enemy? |
| 9 | Do hits and damage read? | Hit-stop, shake, damage wedges (Agent 3) | Do they know where they were hit from? Any nausea from the shake? |
| 10 | Is it fun to retry? | Run loop, summary (Agent 5) | Do they start a second run without being asked? |

## Tasks for the player

1. Free play: "This is a top-down horror shooter. Start a run and play." (10 minutes, no hints.)
2. "Restore power and get out." If they finished in free play, run it again.
3. After a death or a clear: "Tell me what killed you" or "Tell me what you found on the floor."
4. Open the pause menu and set the volume and shake the way they like (tests the pause menu).

## After each session: five questions

1. What were you doing with the Space key? (Understanding of the pulse.)
2. When did you feel the most danger? The least?
3. What was the bar above your health? (Heat.)
4. Was anything unfair?
5. Would you play another run now? Why or why not?

## What to measure

From the run summary and the debug overlay (F3, recorded off screen if possible):

- Run time, cause of the end (death or cleared), pulses fired, damage taken.
- Number of surges and the time of each.
- Number of overheats.
- Frames below 60 fps (the stress-test target, `docs/09-tech.md`); note the PC.

## Pass criteria for the gate

The slice passes when, across at least 5 sessions:

- at least 4 players pulse on purpose, unprompted, within 2 minutes (question 1);
- at least 3 players hold back a pulse because of the noise at least once (question 2);
- at least 3 players clear floor 1 within 3 runs (question 7);
- at least 3 players say they would play another run (question 10);
- no session hits a bug that stops the run (crash, stuck in a wall, exit never opens).

If a criterion fails, rank the changes to try in the playtest log entry, and add them as tasks in
`docs/tasks.md` for the agent who owns that system (see `docs/contracts.md`).
