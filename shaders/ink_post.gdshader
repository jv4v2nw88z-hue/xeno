shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// The comic ink look for the menu backdrop (InkPost, docs/art-direction.md "Ink and paint"): a
// full-screen pass drawn over the finished frame. It inks edges found in depth and normals,
// darkens blotches of grime and the corners. It only darkens (blends toward ink), so see-through
// glass drawn before it stays. Forward+ only (it reads the normal-roughness buffer). Uniforms:
// data/lab.json ink.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;

uniform float depth_threshold = 0.045;
uniform float normal_threshold = 0.45;
uniform float width_px = 1.6;
uniform vec4 ink_color : source_color = vec4(0.02, 0.03, 0.02, 1.0);
uniform float ink_alpha = 0.92;
uniform float far_fade_m = 22.0;
uniform float grime = 0.22;
uniform float grime_scale_px = 260.0;
uniform float vignette = 0.75;
uniform float vignette_radius = 0.62;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float linear_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 view = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -view.z / view.w;
}

vec3 normal_at(vec2 uv) {
	return texture(normal_tex, uv).xyz * 2.0 - 1.0;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = width_px / VIEWPORT_SIZE;
	float z = linear_depth(uv, INV_PROJECTION_MATRIX);
	vec3 n = normal_at(uv);
	float edge_d = 0.0;
	float edge_n = 0.0;
	vec2 offs[4] = vec2[](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
	for (int i = 0; i < 4; i++) {
		float zo = linear_depth(uv + offs[i], INV_PROJECTION_MATRIX);
		edge_d = max(edge_d, abs(zo - z) / max(min(z, zo), 0.001));
		edge_n = max(edge_n, 1.0 - dot(n, normal_at(uv + offs[i])));
	}
	float ink = max(step(depth_threshold, edge_d), step(normal_threshold, edge_n));
	ink *= (1.0 - smoothstep(far_fade_m * 0.6, far_fade_m, z)) * ink_alpha;
	vec2 g = FRAGCOORD.xy / grime_scale_px;
	float gn = noise(g * 4.0) * 0.6 + noise(g * 13.0) * 0.4;
	float dirt = grime * smoothstep(0.35, 0.9, gn);
	float r = length((uv - 0.5) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0));
	float vig = vignette * smoothstep(vignette_radius * 0.5, vignette_radius * 1.4, r);
	float a = 1.0 - (1.0 - ink) * (1.0 - dirt) * (1.0 - vig);
	ALBEDO = ink_color.rgb;
	ALPHA = clamp(a, 0.0, 1.0);
}
