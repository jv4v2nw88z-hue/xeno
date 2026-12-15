# shaders/

Point-cloud and sensor-view shaders (`.gdshader`).

- `post_fx.gdshader`: full-screen grade and hit effects (`PostFx`, `data/fx.json post`).
- `lit_reveal.gdshader`: lit copies of stand-ins inside a real light, cut off at its reach (`LitMoment`); the smooth look.
- `lit_reveal_toon.gdshader`: the same copies, cel-shaded (bands, rim, hatching, grunge; `fx.json toon`).
- `lit_reveal_common.gdshaderinc`: the body both lit shaders share.
- `lit_outline.gdshader`: ink outline (inverted hull) for lit copies, cut off at the light's reach.
- `toon_outline.gdshader`: ink outline for character rigs (`ToonStyle`).
- `wave_front.gdshader`: the glowing ring at a scan's wave front (`WaveFronts`).
