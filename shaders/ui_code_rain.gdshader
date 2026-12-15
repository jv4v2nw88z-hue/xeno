shader_type canvas_item;

// Falling code (UiCodeRain, scripts/ui/ui_code_rain.gd): columns of made-up glyphs that rain down
// behind the menus, the Matrix half of the menu look (docs/references/hub-reference.png). Each glyph
// is a few strokes of a segment grid picked by a hash, mirrored like the film's, and changes now and
// then. Each column falls at its own speed with a bright head and a fading trail. Pure maths, no
// texture. Uniforms: data/ui.json "grunge.code_rain" and the theme's "code" colour.

uniform vec2 rect_px = vec2(1920.0, 1080.0);
uniform vec2 cell_px = vec2(16.0, 22.0);
uniform vec2 speed_cells_s = vec2(3.0, 11.0);
uniform float trail_cells = 16.0;
uniform float change_hz = 6.0;
// Fraction of the columns that fall at all.
uniform float active = 0.55;
uniform float alpha = 0.55;
uniform vec4 code_color : source_color = vec4(0.24, 1.0, 0.43, 1.0);
uniform vec4 head_color : source_color = vec4(0.85, 1.0, 0.9, 1.0);
// 0..1: how much the rain fades toward the top and bottom edges.
uniform float edge_fade = 0.3;
uniform float time_offset = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Distance from q to the segment a-b.
float seg(vec2 q, vec2 a, vec2 b) {
	vec2 pa = q - a;
	vec2 ba = b - a;
	float t = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * t);
}

// The strokes glyphs are made of, on a unit box (x right, y down): bars, stems, hooks and slants
// like katakana's.
const vec4 STROKES[12] = vec4[12](
	vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.45, 1.0, 0.45), vec4(0.0, 1.0, 1.0, 1.0),
	vec4(0.0, 0.0, 0.0, 0.5), vec4(1.0, 0.0, 1.0, 1.0), vec4(0.5, 0.0, 0.5, 1.0),
	vec4(1.0, 0.3, 0.1, 1.0), vec4(0.2, 0.2, 1.0, 1.0), vec4(0.3, 0.0, 0.5, 0.3),
	vec4(1.0, 0.45, 0.6, 1.0), vec4(0.0, 0.5, 0.0, 1.0), vec4(0.0, 0.25, 0.5, 0.25));

// Ink of glyph `id` at q (0..1 in the glyph box): two to five of the strokes, picked by a hash.
float glyph(vec2 q, float id) {
	float ink = 1e3;
	// Mirrored, so the strokes read like the film's mirrored katakana.
	q.x = 1.0 - q.x;
	for (int s = 0; s < 12; s++) {
		if (hash(vec2(id, float(s) * 1.37)) < 0.72) {
			continue;
		}
		ink = min(ink, seg(q, STROKES[s].xy, STROKES[s].zw));
	}
	// Two strokes every glyph has, so none is empty.
	int a = int(mod(id, 12.0));
	int b = int(mod(id * 7.0 + 3.0, 12.0));
	ink = min(ink, seg(q, STROKES[a].xy, STROKES[a].zw));
	ink = min(ink, seg(q, STROKES[b].xy, STROKES[b].zw));
	return 1.0 - smoothstep(0.06, 0.13, ink);
}

void fragment() {
	vec2 p = UV * rect_px;
	vec2 cell = floor(p / cell_px);
	vec2 local = fract(p / cell_px);
	float column = cell.x;
	float on = step(hash(vec2(column, 1.0)), active);
	float t = TIME + time_offset;
	float speed = mix(speed_cells_s.x, speed_cells_s.y, hash(vec2(column, 2.0)));
	float rows = rect_px.y / cell_px.y;
	float cycle = rows + trail_cells * 2.0;
	float head = mod(t * speed + hash(vec2(column, 3.0)) * cycle, cycle) - trail_cells;
	float behind = head - cell.y;
	float lit = (behind >= 0.0 && behind < trail_cells) ? 1.0 - behind / trail_cells : 0.0;
	// A few glyphs glow faintly between drops, like a screen that never quite clears.
	float idle = step(0.97, hash(cell + floor(t * 0.5))) * 0.25;
	float glow = max(lit * lit, idle) * on;
	if (glow <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		float id = floor(hash(cell) * 50.0) + floor(t * change_hz * (0.3 + hash(cell + 5.0)));
		// A margin round each glyph inside its cell.
		vec2 q = (local - vec2(0.18, 0.12)) / vec2(0.64, 0.76);
		float ink = (q.x < 0.0 || q.x > 1.0 || q.y < 0.0 || q.y > 1.0) ? 0.0 : glyph(q, id);
		float is_head = step(behind, 1.0) * step(0.0, behind);
		vec3 rgb = mix(code_color.rgb, head_color.rgb, is_head);
		float fade = 1.0 - edge_fade * (1.0 - smoothstep(0.0, 0.25, UV.y)) - edge_fade * smoothstep(0.75, 1.0, UV.y);
		COLOR = vec4(rgb, ink * glow * alpha * fade);
	}
}
