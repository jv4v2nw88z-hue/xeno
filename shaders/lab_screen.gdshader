shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;

// A lab CRT or wall panel running green code (LabRoom, docs/references/hub-reference.jpg): columns
// of blocky glyphs falling at `speed` rows a second, scanlines and a faint flicker, on a dark
// green back. Uniforms: data/lab.json screen.

uniform vec4 code_color : source_color = vec4(0.38, 1.0, 0.52, 1.0);
uniform vec4 back_color : source_color = vec4(0.02, 0.08, 0.04, 1.0);
uniform float columns = 18.0;
uniform float rows = 12.0;
uniform float speed = 0.35;
uniform float energy = 2.2;
uniform float scanlines = 140.0;
uniform float flicker = 0.08;
uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p + seed, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 grid = vec2(UV.x * columns, UV.y * rows);
	vec2 cell = floor(grid);
	float t = TIME * speed * rows;
	float head = fract(TIME * speed * (0.6 + hash(vec2(cell.x, 2.0))) + hash(vec2(cell.x, 5.0)));
	float behind = fract(head - cell.y / rows) * rows;
	float trail = exp(-behind / 4.0);
	vec2 sub = floor(fract(grid) * vec2(3.0, 5.0));
	float bit = step(0.42, hash(cell * 3.7 + sub + floor(t * 0.3 + hash(cell) * 5.0)));
	float inside = step(0.12, fract(grid.x)) * step(fract(grid.x), 0.88) * step(0.1, fract(grid.y)) * step(fract(grid.y), 0.9);
	// Lines of text that sit still (a terminal), mixed with the rain.
	float line = step(0.55, hash(vec2(cell.y, 11.0))) * step(cell.x, columns * hash(vec2(cell.y, 4.0)));
	float glyph = bit * inside * max(trail, line * 0.55);
	float scan = 0.75 + 0.25 * sin(UV.y * scanlines * 6.2832);
	float vignette = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x) * smoothstep(0.0, 0.18, UV.y) * smoothstep(1.0, 0.82, UV.y);
	float fl = 1.0 - flicker * step(0.93, hash(vec2(floor(TIME * 12.0), 1.0)));
	vec3 col = back_color.rgb + code_color.rgb * glyph;
	col *= scan * fl * (0.55 + 0.45 * vignette);
	ALBEDO = col;
	EMISSION = col * energy;
}
