shader_type canvas_item;

// The title screen's backdrop (TitleScreen, scripts/ui/title_screen.gd): a dark field of faint,
// slowly drifting lidar points. Every pulse_period_s a pulse ring spreads from pulse_center and the
// points it crosses light up and fade, as in the game; now and then one lights in the danger colour.
// Drawn entirely here, one full-screen rect: no per-point work on the CPU.
// Every uniform is set from data/title.json "field" and the theme colours (data/ui.json).

// The rect's size in pixels (the script sets it on resize), so cells stay square.
uniform vec2 rect_size = vec2(1920.0, 1080.0);
uniform vec4 dot_color : source_color = vec4(0.62, 1.0, 0.71, 1.0);
uniform vec4 danger_color : source_color = vec4(1.0, 0.23, 0.19, 1.0);
// One point per cell (or none: density is the chance a cell has one), jittered inside it.
uniform float cell_px = 26.0;
uniform float density = 0.55;
uniform float jitter = 0.8;
uniform float dot_px = 2.0;
uniform vec2 drift_px_s = vec2(4.0, 2.0);
// Alpha of an unlit point, and the extra alpha a pulse gives it.
uniform float base_alpha = 0.05;
uniform float lit_alpha = 0.55;
uniform float fade_s = 1.6;
// The pulse: where it starts (UV of the rect), how often, how fast, and its faint ring.
uniform vec2 pulse_center = vec2(0.5, 0.36);
uniform float pulse_period_s = 5.0;
uniform float pulse_speed_px_s = 600.0;
uniform float ring_alpha = 0.06;
uniform float ring_px = 2.0;
// The chance a point lights in danger_color instead.
uniform float danger_chance = 0.01;
// Darkens toward the corners (0: none).
uniform float vignette = 0.6;
uniform float time_offset = 0.0;

vec3 hash3(vec2 p) {
	vec3 q = vec3(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)), dot(p, vec2(419.2, 371.9)));
	return fract(sin(q) * 43758.5453);
}

void fragment() {
	float t = TIME + time_offset;
	vec2 screen_px = UV * rect_size;
	vec2 p = screen_px + drift_px_s * t;
	vec2 cell = floor(p / cell_px);
	vec3 h = hash3(cell);
	vec2 centre = (cell + 0.5 + (h.xy - 0.5) * jitter) * cell_px;
	float has_dot = step(h.z, density);
	float disc = 1.0 - smoothstep(dot_px * 0.5, dot_px * 0.5 + 1.0, length(p - centre));

	// Time since the newest pulse ring crossed this point (the point's on-screen place).
	vec2 origin = pulse_center * rect_size;
	float dist = length(centre - drift_px_s * t - origin);
	float phase = mod(t, pulse_period_s);
	float since = phase - dist / pulse_speed_px_s;
	since = since < 0.0 ? since + pulse_period_s : since;
	float lit = exp(-since / max(fade_s, 0.001));

	float danger = step(hash3(cell + vec2(17.0, 53.0)).x, danger_chance);
	vec3 rgb = mix(dot_color.rgb, danger_color.rgb, danger);
	float alpha = has_dot * disc * (base_alpha + lit_alpha * lit);

	// The ring itself, fading as it spreads.
	float radius = phase * pulse_speed_px_s;
	float ring = 1.0 - smoothstep(0.0, ring_px, abs(length(screen_px - origin) - radius));
	float ring_fade = 1.0 - clamp(radius / max(rect_size.x, 1.0), 0.0, 1.0);
	alpha += ring * ring_alpha * ring_fade;
	rgb = mix(rgb, dot_color.rgb, ring * (1.0 - has_dot * disc));

	vec2 from_mid = UV - 0.5;
	float shade = 1.0 - vignette * dot(from_mid, from_mid) * 2.0;
	COLOR = vec4(rgb, clamp(alpha * shade, 0.0, 1.0));
}
