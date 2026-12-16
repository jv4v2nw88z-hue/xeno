shader_type canvas_item;

// The rusted, riveted metal frame over a menu panel (UiGrungeFrame, scripts/ui/ui_grunge_frame.gd),
// in the grungy horror look of docs/references/hub-reference.png: worn steel with rust patches and a
// bevel, rivets along the frame, a glowing inner lip, grime stains on the tinted glass inside, and
// slime that drips from the top edge over the glass and hangs below the bottom edge, and faint code
// falling behind the glass.
// The ColorRect this draws on covers the panel plus bottom_drip_px below it (the hanging drips), so
// pixel coordinates are UV * rect_px and the panel itself is rect_px.y - bottom_drip_px tall.
// Every uniform comes from data/ui.json "grunge" and the theme colours (UiGrungeFrame sets them).

uniform vec2 rect_px = vec2(400.0, 200.0);
uniform float frame_px = 10.0;
uniform float rivet_px = 2.6;
uniform float rivet_gap_px = 46.0;
uniform float lip_px = 2.0;
uniform float lip_alpha = 0.75;
uniform float rust_amount = 0.55;
uniform float grime = 0.55;
uniform float glass_alpha = 0.35;
uniform float drip_cell_px = 34.0;
uniform float drip_chance = 0.22;
uniform float top_drip_px = 34.0;
uniform float bottom_drip_px = 46.0;
uniform vec2 drip_width_px = vec2(3.0, 8.0);
uniform float drip_period_s = 7.0;
// 1: a drip always hangs near each corner (the reference's heavy corner slime).
uniform float corner_drips = 0.0;
// Faint falling code behind the glass: brightest glyph alpha, cell [w, h] px, cells a second.
uniform float code_alpha = 0.0;
uniform vec2 code_cell_px = vec2(9.0, 13.0);
uniform vec2 code_speed = vec2(2.0, 7.0);
uniform float code_trail = 12.0;
uniform vec4 code : source_color = vec4(0.24, 1.0, 0.43, 1.0);
// A different pattern per panel.
uniform float seed = 0.0;
uniform vec4 steel : source_color = vec4(0.33, 0.34, 0.3, 1.0);
uniform vec4 steel_dark : source_color = vec4(0.11, 0.12, 0.1, 1.0);
uniform vec4 rust : source_color = vec4(0.55, 0.29, 0.12, 1.0);
uniform vec4 rust_dark : source_color = vec4(0.23, 0.11, 0.05, 1.0);
uniform vec4 lip_color : source_color = vec4(0.49, 1.0, 0.63, 1.0);
uniform vec4 glass : source_color = vec4(0.04, 0.23, 0.1, 0.7);
uniform vec4 slime : source_color = vec4(0.45, 1.0, 0.24, 1.0);
uniform vec4 slime_dark : source_color = vec4(0.11, 0.42, 0.06, 1.0);
// Shifts the drip animation in time (tests and screenshots).
uniform float time_offset = 0.0;
// Extra weathering (0 leaves a style as it was): rust spreading into the glass from each corner
// (strength 0..1, reach px), rust flaking along the glass's edge (strength, depth px), a worn bright
// rim on the frame's outer edge (px), and a bolt in each corner of the glass (radius px, inset px).
uniform float corner_rust = 0.0;
uniform float corner_rust_px = 90.0;
uniform float edge_rust = 0.0;
uniform float edge_rust_px = 14.0;
uniform float outer_edge_px = 0.0;
uniform float inner_bolt_px = 0.0;
uniform float inner_bolt_inset_px = 14.0;
// Scales the metal's patterns (below 1: bigger, smoother rust patches; 1: as before).
uniform float metal_scale = 1.0;
// Pixel grain over the metal and the rust in the glass (0: none).
uniform float metal_grain = 0.0;
// Brightens the rust that eats into the glass (1: the frame's rust colours).
uniform float glass_rust_light = 1.0;

float hash1(float n) {
	return fract(sin(n * 127.1 + seed * 13.7 + 0.37) * 43758.5453);
}

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 7.13) * 43758.5453);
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
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

// The worn metal of the frame at p: steel, rust patches, scratches, bevel by which edge it is on.
vec3 metal(vec2 p_px, float d, float edge_light) {
	vec2 p = p_px * metal_scale;
	float n = fbm(p * 0.045);
	float fine = noise(p * 0.6);
	float r = smoothstep(1.0 - rust_amount, 1.0 - rust_amount + 0.25, n + fine * 0.15);
	vec3 base = mix(steel.rgb, steel_dark.rgb, fine * 0.5);
	vec3 rusty = mix(rust_dark.rgb, rust.rgb, smoothstep(0.3, 0.9, noise(p * 0.18)));
	vec3 col = mix(base, rusty, r);
	// Bevel: the outer and inner edges darken, the frame's face takes the edge's light.
	float t = d / max(frame_px, 0.001);
	float bevel = smoothstep(0.0, 0.25, t) * smoothstep(1.0, 0.7, t);
	col *= mix(0.45, 1.0 + edge_light * 0.35, bevel);
	// Scratches along the frame.
	float scratch = step(0.985, noise(vec2(p.x * 0.08, p.y * 2.2)));
	col += scratch * 0.12;
	col *= 1.0 + (hash2(floor(p_px)) - 0.5) * metal_grain;
	return col;
}

// Slime colour with a highlight on the drip's left side: x across the drip (-1..1).
vec3 slime_shade(float across) {
	float lit = smoothstep(0.2, -0.7, across);
	vec3 col = mix(slime_dark.rgb, slime.rgb, 0.55 + 0.45 * (1.0 - abs(across)));
	return col + lit * 0.25;
}

// Drip coverage at p from the drips of the column cells, hanging from y0 down by up to max_len.
// Returns (coverage, across) for the nearest drip.
vec2 drip(vec2 p, float y0, float max_len, float salt) {
	if (drip_chance <= 0.0 || max_len <= 0.0) {
		return vec2(0.0);
	}
	float cell = floor(p.x / drip_cell_px);
	float last = floor((rect_px.x - 1.0) / drip_cell_px);
	float best = 0.0;
	float across = 0.0;
	for (int k = -1; k <= 1; k++) {
		float c = cell + float(k);
		float h = hash1(c * 3.17 + salt);
		bool corner = corner_drips > 0.5 && (c == 0.0 || c == last);
		if (h > drip_chance && !corner) {
			continue;
		}
		if (c < 0.0 || c > last) {
			continue;
		}
		float h2 = hash1(c * 7.31 + salt + 1.7);
		float h3 = hash1(c * 1.93 + salt + 4.1);
		float cx = (c + 0.2 + 0.6 * h2) * drip_cell_px;
		if (corner) {
			// Hang just inside the frame's corner bolt.
			cx = c == 0.0 ? frame_px * 1.9 + h2 * 6.0 : rect_px.x - frame_px * 1.9 - h2 * 6.0;
		}
		float w = mix(drip_width_px.x, drip_width_px.y, h3) * 0.5;
		float swell = 0.8 + 0.2 * sin((TIME + time_offset) * 6.2831 / max(drip_period_s, 0.001) + h2 * 6.2831);
		float len = max_len * mix(corner ? 0.75 : 0.35, 1.0, h3) * swell;
		float y = p.y - y0;
		if (y < -2.0 || y > len + w * 2.0) {
			continue;
		}
		// The drip narrows from the top, then a round bead at its end.
		float taper = mix(1.0, 0.55, clamp(y / max(len, 0.001), 0.0, 1.0));
		float body = step(abs(p.x - cx), w * taper) * step(y, len);
		float bead = 1.0 - smoothstep(w * 1.05 - 1.0, w * 1.05, length(vec2(p.x - cx, y - len)));
		// A wide smear where the drip leaves the edge.
		float smear = (1.0 - smoothstep(0.0, 4.0, y)) * step(abs(p.x - cx), w * 2.2);
		float cover = max(max(body, bead), smear);
		if (cover > best) {
			best = cover;
			across = (p.x - cx) / max(w, 0.001);
		}
	}
	return vec2(best, across);
}

// Faint code rain at p: blocky glyphs falling down columns, brightest at each column's head.
float code_rain(vec2 p) {
	if (code_alpha <= 0.0) {
		return 0.0;
	}
	vec2 cell = floor(p / code_cell_px);
	float speed = mix(code_speed.x, code_speed.y, hash1(cell.x * 5.3 + 2.0));
	float span = 40.0;
	float head = fract((TIME + time_offset) * speed / span + hash1(cell.x * 9.1)) * span;
	float behind = mod(head - cell.y, span);
	float trail = 1.0 - clamp(behind / max(code_trail, 1.0), 0.0, 1.0);
	if (trail <= 0.0) {
		return 0.0;
	}
	vec2 in_cell = fract(p / code_cell_px);
	vec2 bit = floor(in_cell * vec2(3.0, 5.0));
	float edge = step(0.12, in_cell.x) * step(in_cell.x, 0.88) * step(0.1, in_cell.y) * step(in_cell.y, 0.9);
	float tick = floor((TIME + time_offset) * 5.0 + hash1(cell.y + cell.x * 3.0) * 4.0);
	float on = step(0.45, hash2(cell * 1.7 + bit * vec2(3.1, 5.7) + tick * 0.13));
	return on * edge * trail * trail * code_alpha;
}

void fragment() {
	vec2 p = UV * rect_px;
	float h = rect_px.y - bottom_drip_px;
	float w = rect_px.x;
	vec4 out_color = vec4(0.0);
	if (p.y <= h) {
		float d = min(min(p.x, w - p.x), min(p.y, h - p.y));
		if (d < frame_px) {
			// Which edge: the top and left catch the light, the bottom and right fall in shadow.
			float edge_light = (p.y < frame_px && p.y <= min(p.x, w - p.x)) ? 1.0
				: (p.x < frame_px && p.x <= h - p.y) ? 0.4
				: (h - p.y < frame_px && h - p.y <= min(p.x, w - p.x)) ? -0.6 : -0.3;
			vec3 col = metal(p, d, edge_light);
			// Rivets on the frame's centre line, and a bolt in each corner.
			float mid = frame_px * 0.5;
			vec2 along = (p.y < frame_px || h - p.y < frame_px) ? vec2(p.x, 0.0) : vec2(p.y, 0.0);
			float spot = mod(along.x - frame_px * 2.0, max(rivet_gap_px, 1.0));
			vec2 rivet_at = vec2(spot - rivet_gap_px * 0.5, d - mid);
			float near_corner = step(min(min(p.x, w - p.x), 1e9), frame_px * 2.0) * step(min(p.y, h - p.y), frame_px * 2.0);
			vec2 corner_at = vec2(min(p.x, w - p.x), min(p.y, h - p.y)) - vec2(mid);
			float r = rivet_px;
			float rivet = rivet_px > 0.0 ? 1.0 - smoothstep(r - 0.8, r, length(rivet_at)) : 0.0;
			float bolt = rivet_px > 0.0 ? (1.0 - smoothstep(r * 1.4 - 0.8, r * 1.4, length(corner_at))) * near_corner : 0.0;
			float head = max(rivet, bolt);
			vec2 rel = length(corner_at) < length(rivet_at) ? corner_at : rivet_at;
			vec3 rivet_col = mix(steel_dark.rgb, steel.rgb * 1.5, smoothstep(r, -r, rel.x + rel.y));
			col = mix(col, rivet_col, head);
			// A worn bright rim on the outer edge, rubbed through in places.
			if (d < outer_edge_px) {
				float wear = smoothstep(0.35, 0.7, noise(p * 0.12));
				col = mix(col, steel.rgb * 1.7, (1.0 - wear) * (1.0 - d / max(outer_edge_px, 0.001)) * 0.8);
			}
			out_color = vec4(col, 1.0);
		} else if (d < frame_px + lip_px) {
			out_color = vec4(lip_color.rgb, lip_alpha);
		} else {
			// The glass: a tint, darker toward the frame (grime), streaks of rust running down from
			// the top, and stains.
			float inner = d - frame_px - lip_px;
			float shade = 1.0 - smoothstep(0.0, 36.0, inner);
			float streak = smoothstep(0.62, 0.95, noise(vec2(p.x * 0.09, p.y * 0.006))) * (1.0 - smoothstep(0.0, h * 0.6, p.y));
			float stain = smoothstep(0.62, 0.85, fbm(p * 0.02 + 3.1));
			vec3 col = glass.rgb;
			float a = glass.a * glass_alpha;
			col = mix(col, rust_dark.rgb, streak * 0.8);
			a = max(a, streak * grime * 0.45);
			a = max(a, shade * grime * 0.55);
			col = mix(col, vec3(0.0), shade * 0.7);
			a = max(a, stain * grime * 0.25);
			float glyph = code_rain(p) * (1.0 - shade);
			col = mix(col, code.rgb, glyph);
			a = max(a, glyph);
			// Rust eating in from the corners and flaking along the edge, with dark pits.
			vec2 q = vec2(min(p.x, w - p.x), min(p.y, h - p.y)) - vec2(frame_px + lip_px);
			float ragged = 0.55 + 0.9 * fbm(p * 0.035 + 7.7);
			float corner_m = corner_rust * (1.0 - smoothstep(0.3, 1.0, length(q) * ragged / max(corner_rust_px, 1.0)));
			float edge_m = edge_rust * (1.0 - smoothstep(0.2, 1.0, inner * ragged / max(edge_rust_px, 1.0)));
			float rust_m = clamp(max(corner_m, edge_m), 0.0, 1.0);
			rust_m *= smoothstep(0.3, 0.5, fbm(p * 0.05 + 1.3) + rust_m * 0.35);
			if (rust_m > 0.0) {
				vec3 rusty = mix(rust_dark.rgb, rust.rgb, smoothstep(0.3, 0.8, fbm(p * 0.08 + 5.0)));
				rusty *= 1.0 - step(0.8, noise(p * 0.35)) * 0.45;
				rusty *= glass_rust_light * (1.0 + (hash2(floor(p)) - 0.5) * metal_grain);
				col = mix(col, rusty, rust_m);
				a = max(a, rust_m * 0.92);
			}
			// A bolt in each corner of the glass.
			if (inner_bolt_px > 0.0) {
				vec2 b = q - vec2(inner_bolt_inset_px);
				float r = inner_bolt_px;
				float bolt = 1.0 - smoothstep(r - 0.8, r, length(b));
				float rim = 1.0 - smoothstep(r + 1.2, r + 2.4, length(b));
				vec3 bolt_col = mix(steel_dark.rgb, steel.rgb * 1.6, smoothstep(r, -r, b.x + b.y));
				// A slot across the head.
				bolt_col *= 1.0 - step(abs(b.x - b.y), r * 0.22) * step(length(b), r * 0.75) * 0.6;
				col = mix(col, steel_dark.rgb * 0.6, (rim - bolt) * 0.8);
				col = mix(col, bolt_col, bolt);
				a = max(a, rim);
			}
			out_color = vec4(col, a);
		}
		// Slime on the top edge and drips running down over the glass.
		vec2 top = drip(p, frame_px * 0.4, top_drip_px, 0.0);
		if (top.x > 0.0) {
			out_color = mix(out_color, vec4(slime_shade(top.y), 0.92), top.x);
		}
	}
	// Drips hanging below the bottom edge, past the panel.
	vec2 low = drip(p, h - frame_px * 0.6, bottom_drip_px - 4.0, 11.0);
	if (low.x > 0.0) {
		out_color = mix(out_color, vec4(slime_shade(low.y), 0.92), low.x);
	}
	COLOR = out_color;
}
