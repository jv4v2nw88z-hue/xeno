// Shared body of the lit layer shaders (lit_reveal.gdshader, lit_reveal_toon.gdshader): uniforms,
// the reveal cut-off and the industrial surface look. Define XENO_TOON before including it for the
// cel-shaded variant's extra uniforms and grunge (docs/08-art-audio.md, "Cel-shaded lit layer").

uniform vec3 light_pos = vec3(0.0);
uniform float radius = 8.0;
// 0..1: how far the light has come on; the cut-off edge grows and shrinks with it.
uniform float strength = 1.0;
uniform float edge_dither_m = 1.0;
uniform vec4 wall_color : source_color = vec4(0.23, 0.25, 0.23, 1.0);
uniform vec4 floor_color : source_color = vec4(0.17, 0.18, 0.16, 1.0);
uniform vec4 rust_color : source_color = vec4(0.35, 0.23, 0.13, 1.0);
uniform float plate_scale = 2.2;
uniform float grime_scale = 0.35;
// 1 for an enemy body: dark, glossy, no plate.
uniform float flesh = 0.0;
uniform vec4 flesh_color : source_color = vec4(0.16, 0.05, 0.04, 1.0);
uniform float flesh_specular = 0.9;
#ifdef XENO_TOON
uniform float grunge_amount = 0.12;
uniform float grunge_scale = 7.0;
#endif
// An imported prop's own look.
uniform bool use_source = false;
uniform vec4 src_color : source_color = vec4(1.0);
uniform sampler2D source_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_source_tex = false;
// 0..1: how much of an enemy model's own paint shows through the flesh colour (toon only).
uniform float flesh_source_mix = 0.0;

varying vec3 v_world;
varying vec3 v_world_normal;

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x),
			mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x),
			mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Raised diamond-plate bumps on a plane given in 2D: 1 on a bump, 0 between.
float diamond_plate(vec2 p) {
	vec2 cell = fract(p * plate_scale) - 0.5;
	vec2 flip = mod(floor(p * plate_scale), 2.0);
	vec2 q = (flip.x == flip.y) ? cell : vec2(cell.y, -cell.x);
	q = vec2(q.x + q.y, q.x - q.y) * 0.7071;
	float bump = 1.0 - smoothstep(0.04, 0.09, abs(q.x)) ;
	bump *= 1.0 - smoothstep(0.18, 0.26, abs(q.y));
	return bump;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// The light's reach, with a dithered edge (it reads as light falling off into grain).
	float d = distance(v_world, light_pos);
	float reach = radius * strength;
	float edge = clamp((reach - d) / max(edge_dither_m, 0.01), 0.0, 1.0);
	if (edge < hash13(floor(v_world * 18.0))) {
		discard;
	}
	// A wall, floor or prop face turned away from the light gets none of it and would draw black
	// over the grid (playtest 2026-12-15: the top of a doorway lintel just above the player's
	// close light covered the stairwell). Only enemy flesh keeps its dark side.
	if (flesh < 0.5 && dot(v_world_normal, light_pos - v_world) <= 0.0) {
		discard;
	}
	vec3 n = abs(v_world_normal);
	float grime = noise3(v_world * grime_scale * 4.0) * 0.6 + noise3(v_world * grime_scale * 15.0) * 0.4;
	vec3 albedo;
	float rough;
	float metal;
	if (flesh > 0.5) {
		float vein = noise3(v_world * 6.0);
		vec3 flesh_base = flesh_color.rgb;
		if (use_source) {
			flesh_base = mix(flesh_color.rgb, src_color.rgb, flesh_source_mix);
		}
		albedo = flesh_base * (0.7 + 0.6 * vein);
		rough = 1.0 - flesh_specular;
		metal = 0.0;
	} else if (use_source) {
		albedo = src_color.rgb;
		if (has_source_tex) {
			albedo *= texture(source_tex, UV).rgb;
		}
		rough = 0.7;
		metal = 0.2;
	} else if (n.y > 0.6) {
		// Floors: diamond plate, scuffed.
		float plate = diamond_plate(v_world.xz);
		albedo = floor_color.rgb * (0.75 + 0.5 * plate) * (0.7 + 0.5 * grime);
		rough = mix(0.55, 0.3, plate);
		metal = 0.7;
	} else {
		// Walls and props: painted panels with seams, grime and rust streaks running down.
		vec2 wp = n.x > n.z ? v_world.zy : v_world.xy;
		float seam = smoothstep(0.02, 0.0, abs(fract(wp.x * 0.5) - 0.5) - 0.48);
		seam = max(seam, smoothstep(0.02, 0.0, abs(fract(wp.y * 0.333) - 0.5) - 0.48));
		float streak = noise3(vec3(wp.x * 3.0, wp.y * 0.4, 0.0));
		float rust = smoothstep(0.55, 0.85, streak * grime + 0.25 * (1.0 - clamp(v_world.y / 3.0, 0.0, 1.0)));
		albedo = mix(wall_color.rgb, rust_color.rgb, rust) * (0.65 + 0.5 * grime) * (1.0 - 0.5 * seam);
		rough = mix(0.65, 0.85, rust);
		metal = mix(0.5, 0.1, rust);
	}
#ifdef XENO_TOON
	// Grungy hand-drawn look: ink speckles and scratches baked into the paint.
	float speck = step(1.0 - grunge_amount, noise3(v_world * grunge_scale));
	float scratch = step(0.985, noise3(vec3(v_world.x * 40.0, v_world.y * 2.0, v_world.z * 40.0)));
	albedo *= 1.0 - 0.55 * max(speck, scratch * grunge_amount * 2.0);
#endif
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
}
