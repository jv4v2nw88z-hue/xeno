shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

// The hexagonal glass of the lab pod (LabRoom): green tinted, glowing where it turns away from
// the camera (fresnel) and up its edges, with faint code falling down each pane. Mostly clear, so
// the character inside shows. Uniforms: data/lab.json pod.glass; colours from the theme.

uniform vec4 glass_color : source_color = vec4(0.38, 1.0, 0.52, 1.0);
uniform vec4 code_color : source_color = vec4(0.38, 1.0, 0.52, 1.0);
uniform float alpha = 0.24;
uniform float fresnel = 2.4;
uniform float edge_glow = 0.95;
uniform float code_alpha = 0.32;
uniform float code_columns = 26.0;
uniform float code_speed = 0.35;
uniform float energy = 1.4;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0 - facing, fresnel);
	// UV.x goes round the hexagon: six panes, each with bright edges.
	float pane = fract(UV.x * 6.0);
	float edge = pow(1.0 - min(pane, 1.0 - pane) * 2.0, 10.0) * edge_glow;
	vec2 grid = vec2(UV.x * code_columns, UV.y * code_columns * 1.6);
	vec2 cell = floor(grid);
	float head = fract(TIME * code_speed * (0.5 + hash(vec2(cell.x, 3.0))) + hash(vec2(cell.x, 9.0)));
	float behind = fract(head - cell.y / (code_columns * 1.6)) * code_columns * 1.6;
	float trail = exp(-behind / 5.0);
	vec2 sub = floor(fract(grid) * vec2(3.0, 4.0));
	float bit = step(0.5, hash(cell * 7.3 + sub + floor(TIME * 2.0 + hash(cell))));
	float on = step(0.45, hash(vec2(cell.x, 1.0)));
	float code = trail * bit * on * code_alpha;
	float bottom = smoothstep(0.75, 1.0, UV.y) * 0.4;
	float a = clamp(alpha * (0.4 + rim) + edge * 0.6 + code + bottom, 0.0, 1.0);
	vec3 col = mix(glass_color.rgb * 0.5, code_color.rgb, clamp(code * 2.0 + edge, 0.0, 1.0));
	ALBEDO = col * energy;
	ALPHA = a;
}
