shader_type canvas_item;

// The derelict control room behind the hub and the title (UiDerelictRoom,
// scripts/ui/ui_derelict_room.gd), after docs/references/hub-reference.png: rusted wall panels with
// seams and grime, pipes along the ceiling, cables sagging from above, old CRT monitors glowing green
// with scrolling lines and flicker, a dark floor, and a heavy vignette. Drawn flat and dark, so the
// panels and the falling code (UiCodeRain, drawn over it) stay the brightest things on screen.
// Uniforms: data/ui.json "grunge.room" and the theme colours.

uniform vec2 rect_px = vec2(1920.0, 1080.0);
// Up to 8 monitors, [x, y, w, h] in screen fractions.
uniform vec4 monitors[8];
uniform int monitor_count = 0;
uniform float crt_flicker = 0.18;
uniform float cable_count = 9.0;
uniform float vignette = 0.85;
uniform vec4 steel : source_color = vec4(0.33, 0.34, 0.3, 1.0);
uniform vec4 steel_dark : source_color = vec4(0.11, 0.12, 0.1, 1.0);
uniform vec4 rust : source_color = vec4(0.55, 0.29, 0.12, 1.0);
uniform vec4 rust_dark : source_color = vec4(0.23, 0.11, 0.05, 1.0);
uniform vec4 crt : source_color = vec4(0.53, 1.0, 0.66, 1.0);
uniform vec4 crt_bezel : source_color = vec4(0.23, 0.24, 0.2, 1.0);
uniform vec4 slime : source_color = vec4(0.45, 1.0, 0.24, 1.0);
uniform float time_offset = 0.0;

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), u.x),
		mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.07;
		a *= 0.5;
	}
	return v;
}

// A round pipe across the screen: returns (coverage, shade) for a pipe centred on c, radius r, along
// x (horizontal) when horizontal, else along y.
vec2 pipe(float coord, float c, float r) {
	float d = abs(coord - c);
	float cover = 1.0 - smoothstep(r - 1.0, r, d);
	float shade = 1.0 - (coord - c) / r * 0.8;
	return vec2(cover, clamp(shade * (1.0 - pow(d / r, 2.0) * 0.6), 0.0, 1.6));
}

void fragment() {
	vec2 p = UV * rect_px;
	float t = TIME + time_offset;
	float aspect = rect_px.x / rect_px.y;
	vec2 uv = UV;

	// The wall: steel panels with seams, rust and grime, darker toward the ceiling.
	vec2 panel_px = vec2(rect_px.y * 0.22, rect_px.y * 0.3);
	vec2 cell = floor(p / panel_px);
	vec2 in_cell = fract(p / panel_px);
	float seam = max(1.0 - smoothstep(0.0, 0.012, in_cell.x), 1.0 - smoothstep(0.0, 0.01, in_cell.y));
	float n = fbm(p * 0.006 + cell * 3.1);
	float rusty = smoothstep(0.5, 0.8, n + noise(p * 0.05) * 0.2);
	vec3 wall = mix(steel_dark.rgb * 1.25, steel.rgb * 0.55, hash2(cell) * 0.5);
	wall = mix(wall, mix(rust_dark.rgb, rust.rgb * 0.7, noise(p * 0.03)), rusty * 0.8);
	// Streaks running down from the seams.
	float streak = smoothstep(0.65, 0.95, noise(vec2(p.x * 0.05, p.y * 0.004)));
	wall = mix(wall, rust_dark.rgb * 0.6, streak * 0.6);
	wall *= 1.0 - seam * 0.6;
	// Rivets along the seams.
	vec2 rv = vec2(fract(p.x / (panel_px.x / 4.0)) - 0.5, in_cell.y - 0.03);
	float rivet = 1.0 - smoothstep(0.08, 0.12, length(rv * vec2(1.0, panel_px.y / (panel_px.x / 4.0))));
	wall += rivet * 0.05;
	vec3 col = wall * mix(0.35, 0.8, smoothstep(0.0, 0.6, uv.y));

	// The floor: darker, with plate lines that run toward the middle.
	float floor_y = 0.8;
	if (uv.y > floor_y) {
		float depth = (uv.y - floor_y) / (1.0 - floor_y);
		float x = (uv.x - 0.5) / (0.3 + depth);
		float lines = 1.0 - smoothstep(0.0, 0.03, abs(fract(x * 4.0) - 0.5) * 2.0 - 0.94);
		float rows = 1.0 - smoothstep(0.0, 0.08, abs(fract(1.0 / (depth + 0.15) * 1.5) - 0.5) * 2.0 - 0.9);
		vec3 ground = mix(steel_dark.rgb * 0.8, rust_dark.rgb * 0.8, fbm(p * 0.01));
		ground *= 0.55 + depth * 0.5;
		ground *= 1.0 - max(lines, rows) * 0.35;
		col = mix(col, ground, smoothstep(floor_y, floor_y + 0.01, uv.y));
	}

	// Pipes along the ceiling and down the walls.
	float r = rect_px.y * 0.016;
	for (int i = 0; i < 3; i++) {
		vec2 hp = pipe(p.y, rect_px.y * (0.03 + float(i) * 0.045), r * (1.0 - float(i) * 0.25));
		vec3 pc = mix(steel.rgb, rust.rgb, smoothstep(0.4, 0.8, noise(vec2(p.x * 0.01, float(i)))));
		col = mix(col, pc * 0.6 * hp.y, hp.x);
	}
	for (int i = 0; i < 3; i++) {
		float x0 = rect_px.x * (0.16 + float(i) * 0.33 + hash2(vec2(float(i), 2.0)) * 0.08);
		vec2 vp = pipe(p.x, x0, r * 0.8);
		vec3 pc = mix(steel.rgb, rust.rgb, smoothstep(0.4, 0.8, noise(vec2(float(i), p.y * 0.01))));
		col = mix(col, pc * 0.5 * vp.y, vp.x * step(uv.y, 0.8));
	}

	// Monitors: a bezel, a curved green screen with lines of text that scroll, a flicker, a glow.
	for (int i = 0; i < 8; i++) {
		if (i >= monitor_count) {
			break;
		}
		vec4 m = monitors[i];
		vec2 lo = m.xy * rect_px;
		vec2 size = m.zw * rect_px;
		vec2 q = (p - lo) / size;
		float fi = float(i);
		float flick = 1.0 - crt_flicker * step(0.9, hash2(vec2(fi, floor(t * 9.0))));
		float glow_d = length(max(abs(q - 0.5) - vec2(0.38), vec2(0.0)) * size) / rect_px.y;
		col += crt.rgb * 0.18 * exp(-glow_d * 40.0) * flick;
		if (q.x >= 0.0 && q.x <= 1.0 && q.y >= 0.0 && q.y <= 1.0) {
			vec2 s = (q - vec2(0.12, 0.12)) / vec2(0.76, 0.66);
			vec3 bezel = crt_bezel.rgb * (0.7 + 0.3 * (1.0 - q.y)) * (0.8 + noise(p * 0.08) * 0.3);
			bezel = mix(bezel, rust_dark.rgb, smoothstep(0.6, 0.9, noise(p * 0.04 + fi)) * 0.6);
			vec3 mc = bezel;
			if (s.x >= 0.0 && s.x <= 1.0 && s.y >= 0.0 && s.y <= 1.0) {
				vec2 c = s - 0.5;
				float curve = 1.0 - dot(c, c) * 1.6;
				float row_h = 1.0 / 9.0;
				float scroll = s.y + t * (0.05 + hash2(vec2(fi, 4.0)) * 0.08);
				float row = floor(scroll / row_h);
				float in_row = fract(scroll / row_h);
				float len = hash2(vec2(fi, row)) * 0.85;
				float text = step(0.2, in_row) * step(in_row, 0.65) * step(s.x, len) * step(0.06, s.x)
					* step(0.35, noise(vec2(s.x * 30.0, row)));
				float scan = 0.85 + 0.15 * sin(s.y * size.y * 1.6);
				vec3 screen = crt.rgb * (0.12 + text * 0.75) * scan * curve * flick;
				mc = screen;
			}
			col = mc;
		}
	}

	// Cables sagging from the ceiling, and a few hanging straight down.
	for (int i = 0; i < 12; i++) {
		if (float(i) >= cable_count) {
			break;
		}
		float fi = float(i);
		float x0 = hash2(vec2(fi, 11.0)) * aspect;
		float x1 = x0 + mix(0.15, 0.6, hash2(vec2(fi, 12.0))) * (hash2(vec2(fi, 13.0)) > 0.5 ? 1.0 : -1.0);
		float a = min(x0, x1);
		float b = max(x0, x1);
		float x = uv.x * aspect;
		float thick = mix(0.003, 0.007, hash2(vec2(fi, 14.0)));
		if (x > a && x < b) {
			float k = (x - a) / (b - a);
			float sag = mix(0.06, 0.28, hash2(vec2(fi, 15.0)));
			float y = 0.02 + sag * 4.0 * k * (1.0 - k) + sin(t * 0.4 + fi) * 0.002;
			float d = abs(uv.y - y);
			float cover = 1.0 - smoothstep(thick * 0.6, thick, d);
			vec3 cc = vec3(0.03) + vec3(0.08) * smoothstep(thick, -thick, uv.y - y);
			col = mix(col, cc, cover);
		}
		float hx = hash2(vec2(fi, 16.0)) * aspect;
		float hl = mix(0.1, 0.45, hash2(vec2(fi, 17.0)));
		float sway = sin(t * 0.5 + fi * 1.7) * 0.004 * uv.y;
		float dh = abs(x - hx - sway);
		float hang = (1.0 - smoothstep(thick * 0.5, thick * 0.8, dh)) * step(uv.y, hl);
		col = mix(col, vec3(0.025), hang * step(0.55, hash2(vec2(fi, 18.0))));
	}

	// Slime pooling in the floor's corners and growing up the walls' feet.
	float grow = fbm(vec2(uv.x * 9.0, uv.y * 3.0)) * smoothstep(0.7, 1.0, uv.y) * (smoothstep(0.35, 0.0, uv.x) + smoothstep(0.8, 1.0, uv.x));
	col = mix(col, slime.rgb * 0.25, smoothstep(0.45, 0.6, grow) * 0.7);

	// Vignette.
	vec2 v = uv - 0.5;
	col *= 1.0 - vignette * smoothstep(0.25, 0.85, length(v * vec2(1.0, 1.1)));
	COLOR = vec4(col, 1.0);
}
