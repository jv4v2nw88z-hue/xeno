# agent/menu-art: grungy horror + code rain menus

Brian's ask (Dec 15, 2026): a full art polish of the menus, "a grungy horror style mixed with the
matrix", from his hub reference image ([../references/hub-reference.jpg](../references/hub-reference.jpg)).
Design: [08-art-audio.md](../08-art-audio.md), "Menu style".

## What changed

- `UiGrungeFrame` (rusted frame or plate, `UiTheme.panel()` / `plate()` add it), `UiCodeRain` (in every
  `UiTheme.backdrop()`), `UiDerelictRoom` (title and hub), `UiGrungeArt` (rusty and hazard plates for
  buttons and panels), `UiLogo` (glitch logo). Tuning: `data/ui.json grunge`, `data/title.json logo`.
- Hub: new layout (`data/hub.json ui`), the character in a glass capsule (`HubLookPreview`,
  `data/shop.json preview.capsule`).
- Loadout, upgrade cards and Skip, pause, act cleared, endings, death and summary pick the style up.

## See it

Run the game (title, then START for the hub). In a run: Esc pauses; the gallery shows the rest. Shots:

```
xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
  -s res://tools/godot/ui_shot.gd -- res://scenes/hub/hub.tscn /tmp/hub.png
xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
  -s res://tools/godot/ui_shot.gd -- res://tools/godot/ui_gallery.tscn /tmp/pick.png call=show_upgrade_pick
```

Gallery calls: `show_hud`, `show_pause`, `show_upgrade_pick`, `show_loadout`, `show_act_cleared`,
`show_act_card`, `show_ending`, `show_death`. Test: `test_ui_grunge` (keys 1 / 2 / 3: palettes).
