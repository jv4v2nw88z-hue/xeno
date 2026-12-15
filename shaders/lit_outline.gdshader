shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, fog_disabled;
// Ink outline for a lit copy (docs/08-art-audio.md, "Cel-shaded lit layer"): the inverted hull, the
// mesh grown along its normals and drawn back faces only, in flat ink. It is the next pass of a
// lit_reveal_toon material and uses the same cut-off and dither, so the outline ends exactly where
// the light does and never covers the grid. Set by LitMoment from data/fx.json toon.outline_*.

uniform vec3 light_pos = vec3(0.0);
uniform float radius = 8.0;
uniform float strength = 1.0;
uniform float edge_dither_m = 1.0;
uniform float outline_width_m = 0.03;
uniform vec4 ink_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);

varying vec3 v_world;

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	VERTEX += normalize(NORMAL) * outline_width_m;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = distance(v_world, light_pos);
	float edge = clamp((radius * strength - d) / max(edge_dither_m, 0.01), 0.0, 1.0);
	if (edge < hash13(floor(v_world * 18.0))) {
		discard;
	}
	ALBEDO = ink_color.rgb;
}
