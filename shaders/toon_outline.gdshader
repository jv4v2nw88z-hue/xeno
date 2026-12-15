shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, fog_disabled;
// Ink outline for the always-lit character models (docs/08-art-audio.md, "Cel-shaded lit layer"):
// the inverted hull, grown along the normals, back faces only, flat ink. ToonStyle puts it as the
// next pass of every character, weapon and scanner material. Width and colour: data/fx.json toon.

uniform float outline_width_m = 0.02;
uniform vec4 ink_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);

void vertex() {
	VERTEX += normalize(NORMAL) * outline_width_m;
}

void fragment() {
	ALBEDO = ink_color.rgb;
}
