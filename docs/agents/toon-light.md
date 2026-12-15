# agent/toon-light: cel-shaded lit layer and the player's close light

Brian's ask (Dec 15, 2026): a cel-shaded art style that keeps the lidar look intact, and a very small
light on the player so a monster up close shows how scary it looks. Design: [08-art-audio.md](../08-art-audio.md).

## What changed

- `ToonStyle` (`scripts/fx/toon_style.gd`) picks the lit shader, configures it from `fx.json toon` and
  toonifies character materials. `LitMoment` uses it for every lit copy; `CharacterRig` calls it after it
  builds, changes weapon or changes outfit.
- `PlayerLight` (`scripts/fx/player_light.gd`, made by `VisualFx`) keeps a `player` lit moment on the
  player with a floor pool, and lets it fade when the player dies.
- `PlayerAvatar`'s lamp lights only render layer 3 (`avatar`).

## Before and after

Before: the drifter next to the player was a black shape with dots and a red tag; with a flare it was
smooth-lit flesh, washed cream by the avatar lamp. After: a warm 2.4 m pool at the player's feet
(diamond plate, hatching), the drifter in it drawn in dark wet browns with an ink outline and a green
rim, the player in flat toon colours with an outline; the far drifter stays dots.

Retake the shots (Linux, xvfb; Windows: drop `xvfb-run ...`):

```
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
  -s res://tools/godot/camera_shot.gd -- res://scenes/tests/test_fx_toon.tscn /tmp/after.png pulse=0
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
  -s res://tools/godot/camera_shot.gd -- res://scenes/tests/test_fx_toon.tscn /tmp/before.png pulse=1 toon=0 player_light=0
```

## Try it

Open `scenes/tests/test_fx_toon.tscn`, F6. Walk up to the near drifter; U frees both drifters, Space
pulses. Turn the look off with `fx.json toon.enabled` false; tune the light in `fx.json lit.player`.

## Not done

Noise or battery rules for the close light, a settings toggle, hand-painted textures, slime drips,
outline gaps at hard corners (open-questions.md).
