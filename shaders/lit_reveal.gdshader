shader_type spatial;
render_mode cull_back, depth_draw_opaque;
// The lit layer (docs/08-art-audio.md, "Lit layer"): a copy of an unseen stand-in mesh, lit by a
// real light, cut off at that light's reach so nothing outside it is ever drawn (an unlit, black
// surface would cover the floor grid and the points). Drawn by LitMoment (scripts/fx/lit_moment.gd).
// The look is low-poly industrial: diamond plate on floors, painted metal with grime and rust
// on walls, wet dark flesh on enemies. A stand-in with a real material (an imported prop) passes
// its albedo texture and colour instead.

#include "res://shaders/lit_reveal_common.gdshaderinc"
