shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

// The glass of the hub's character capsule (HubLookPreview): a green rim that glows where the glass
// turns away from the camera (fresnel), faint code streaming down it, a scan band rising through it
// and a soft glow near the floor. Mostly clear (alpha from the glow), so the room behind shows through. Uniforms: data/shop.json
// preview.capsule; colours from the theme (slime, code).

uniform vec4 glass_color : source_color = vec4(0.45, 1.0, 0.24, 1.0);
uniform vec4 code_color : source_color = vec4(0.24, 1.0, 0.43, 1.0);
// Brightness of the glass face-on, and of its rim.
uniform float face_alpha = 0.05;
uniform float rim_alpha = 0.7;
uniform float rim_power = 2.5;
// Code: columns round the glass, rows down it, falling at code_speed rows a second, at code_alpha.
uniform float code_columns = 48.0;
uniform float code_rows = 40.0;
uniform float code_speed = 6.0;
uniform float code_alpha = 0.18;
// The scan band: rising every scan_period_s, scan_width (UV) tall, scan_alpha bright.
uniform float scan_period_s = 3.5;
uniform float scan_width = 0.05;
uniform float scan_alpha = 0.35;
// Glow near the floor of the capsule.
uniform float floor_glow = 0.35;
uniform float time_offset = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float t = TIME + time_offset;
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0 - facing, rim_power);
	// UV.x goes round the cylinder, UV.y down it (0 at the top).
	vec2 grid = UV * vec2(code_columns, code_rows);
	vec2 cell = floor(grid);
	float speed = 0.5 + hash(vec2(cell.x, 3.0));
	float head = fract(t * code_speed * speed / code_rows + hash(vec2(cell.x, 9.0)));
	// How many rows behind the falling head this cell is (whole cells, so glyphs light one by one).
	float behind = fract(head - cell.y / code_rows) * code_rows;
	float trail = exp(-behind / 6.0) * step(behind, 14.0);
	// A blocky glyph: a 3 x 4 grid of bits inside the cell, changing now and then.
	vec2 sub = floor(fract(grid) * vec2(3.0, 4.0));
	float bit = step(0.45, hash(cell * 7.3 + sub + floor(t * 2.0 + hash(cell)) * 1.3));
	float inside = step(0.15, fract(grid.x)) * step(fract(grid.x), 0.85) * step(0.1, fract(grid.y)) * step(fract(grid.y), 0.9);
	float column_on = step(0.6, hash(vec2(cell.x, 1.0)));
	float code = trail * bit * inside * column_on * code_alpha;
	float scan_y = 1.0 - fract(t / scan_period_s);
	float scan = (1.0 - smoothstep(0.0, scan_width, abs(UV.y - scan_y))) * scan_alpha;
	float base = smoothstep(0.6, 1.0, UV.y) * floor_glow;
	float glow = face_alpha + rim * rim_alpha + scan + base;
	float a = clamp(glow + code, 0.0, 1.0);
	ALBEDO = mix(glass_color.rgb, code_color.rgb, code / max(a, 0.001));
	ALPHA = a;
}
