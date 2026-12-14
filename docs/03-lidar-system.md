# The lidar pulse system

The pulse is the game's central trade: it shows you every enemy the wave touches, and it tells every
enemy that hears it where you are standing. All other systems hang off that rule.

## Three ways to scan

1. **Passive sweep (free).** A slow rotating line around the player, like the radar in screenshot 1.
   It paints walls within about 6 m at low density. An enemy it crosses is painted whole, once per
   pass: a red shell over its body that stays where it was painted, so a moving enemy leaves a trail
   of fading snapshots. It never tags them (no label, no outline that follows them: that takes a
   pulse). It is silent, but an enemy it paints notices it and comes to where you stood; enemies
   beyond its reach never do. The player can turn it off to sneak. *(Changed 2026-12-14 at the team's request: it used to never
   reveal enemies, then showed only the few points its rays hit. See decisions.md.)*
   Any scan that touches an enemy shows its whole body, back included, not just the side facing you.
2. **Pulse (main scan button).** A ring wave expands from the player out to full range. Walls it
   touches get painted with lasting dots. Enemies it touches are tagged: a red outline and a blip with
   a distance readout, then a fading "last seen" ghost.
3. **Focus beam (hold).** A narrow cone that paints dense points fast. It shows an enemy's type and
   weak spot. It drains battery quickly.

## The rules that make it horror

- **Noise.** Each pulse makes a sound with its own radius. Enemies inside it move to where the pulse
  started, not to where you are now. Pulse, then move.
- **Decay.** Wall dots fade over about 30 s. Enemy tags fade in about 4 s. You keep having to choose
  when to look again.
- **Battery.** Pulses and the focus beam cost battery. Batteries are found, crafted, or bought at safe
  rooms. Running out leaves only the passive sweep.
- **Light is rare.** Muzzle flash, flares and burning barrels briefly show the real lit scene (the
  screenshot 2 look) in a small radius. Light also draws enemies.
- **Enemies bend the rules.** Some soak up pulses and stay hidden. Some mimic wall dots. Some only show
  when moving.

## Starting values to tune in the prototype

These live in [`data/pulse.json`](../data/pulse.json). Change them there, not in code.

| Setting | Starting value | `data/pulse.json` key |
| --- | --- | --- |
| Pulse range | 30 m | `range_m` |
| Pulse wave speed | 25 m/s | `wave_speed_mps` |
| Pulse cooldown | 3 s | `cooldown_s` |
| Pulse noise radius | 20 m | `noise_radius_m` |
| Battery per pulse | 8% | `battery_per_pulse_pct` |
| Wall dot lifetime | 30 s | `wall_dot_lifetime_s` |
| Enemy tag lifetime | 4 s | `enemy_tag_lifetime_s` |
| Passive sweep radius | 6 m | `passive_sweep_radius_m` |
| Point buffer size | 200,000 points | `point_buffer_size` |

`data/pulse.json` also holds prototype-only implementation values (ray counts, heights, jitter). Those
are engineering knobs, not design; see [decisions.md](decisions.md).

## Readability

Enemies are marked by shape and pulse rhythm as well as colour, so the view works for colour-blind
players.

## Open questions

- Focus beam battery drain rate, cone angle and range: not set in the design yet.
- How WARDEN-7's heat replaces battery (see [04-characters.md](04-characters.md)): heat per pulse,
  cooling rate.
