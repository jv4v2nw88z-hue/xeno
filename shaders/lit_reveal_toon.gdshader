shader_type spatial;
render_mode cull_back, depth_draw_opaque;
// Cel-shaded lit layer (docs/08-art-audio.md, "Cel-shaded lit layer"): the same lit copies, cut-off
// and surfaces as lit_reveal.gdshader, but lit in flat bands instead of smooth shading, with a hard
// rim on the edge facing away from you, a hard wet highlight on flesh, and ink hatching in the middle tones.
// Ink outlines are a second pass (lit_outline.gdshader). Picked by LitMoment when data/fx.json
// toon.enabled is on; every number is set from toon.* there.

#define XENO_TOON
#include "res://shaders/lit_reveal_common.gdshaderinc"

uniform float toon_bands = 3.0;
// 0..1: how soft the step between two bands is (0 = a hard line).
uniform float toon_softness = 0.08;
// Lit amount (n.l times falloff) is scaled by this before banding, so the top band reaches out.
uniform float toon_gain = 1.6;
uniform float rim_amount = 0.6;
uniform float rim_width = 0.3;
uniform vec4 rim_color : source_color = vec4(1.0);
uniform float spec_size = 0.12;
uniform float spec_strength = 0.8;
uniform float hatch_amount = 0.45;
uniform float hatch_scale = 9.0;

float toon_band(float x) {
	float b = clamp(x, 0.0, 0.999) * toon_bands;
	return (floor(b) + smoothstep(1.0 - toon_softness, 1.0, fract(b))) / toon_bands;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float lit = ndl * ATTENUATION * toon_gain;
	float band = toon_band(lit);
	// Diagonal ink lines through the middle tones, in world space so they stick to the surface.
	float lines = step(0.6, fract((v_world.x + v_world.z + v_world.y * 0.5) * hatch_scale));
	float mid = step(0.001, band) * (1.0 - step(1.0 - 0.5 / toon_bands, band));
	band *= 1.0 - hatch_amount * lines * mid;
	DIFFUSE_LIGHT += LIGHT_COLOR * band / PI;
	float facing = step(0.001, lit);
	float rim = smoothstep(1.0 - rim_width - 0.03, 1.0 - rim_width, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
	vec3 h = normalize(LIGHT + VIEW);
	// Only flesh is wet: walls, floors and props get no highlight.
	float spec = flesh * step(1.0 - spec_size * (1.0 - ROUGHNESS), clamp(dot(NORMAL, h), 0.0, 1.0));
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * facing * (rim * rim_amount * rim_color.rgb + spec * spec_strength) / PI;
}
