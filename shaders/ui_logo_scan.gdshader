shader_type canvas_item;

// The title screen's XENO logo (TitleScreen, scripts/ui/title_screen.gd): the white wordmark
// (assets/ui/logo.svg) tinted in the theme's text colour, with a bright scan band that sweeps down it
// every period_s seconds and leaves an afterglow on the rows it crossed (like points the lidar just
// painted), and a faint flicker: now and then a frame dims and a few rows slip sideways.
// The grungy Matrix look on top (menu restyle): a soft glow round the letters, two ghost copies
// pulled apart sideways (a green chromatic split), dark scan rows cut through the letters, and a
// few slices that tear sideways now and then.
// Every uniform is set from data/title.json "logo" and the theme colours (data/ui.json).

uniform vec4 tint : source_color = vec4(0.62, 1.0, 0.71, 1.0);
uniform vec4 band_color : source_color = vec4(0.91, 1.0, 0.94, 1.0);
// Brightness of the logo between sweeps (0..1).
uniform float base_brightness = 0.8;
// Seconds from one sweep's start to the next, and how long a sweep takes to cross the logo.
uniform float period_s = 4.0;
uniform float sweep_s = 1.2;
// Half-height of the band, in logo heights (UV).
uniform float band_width = 0.08;
uniform float band_strength = 0.6;
// The afterglow on rows the band crossed: extra brightness, fading over afterglow_s seconds.
uniform float afterglow_strength = 0.3;
uniform float afterglow_s = 0.9;
// Flicker: flicker_hz chances per second; each dims the logo by flicker_depth with flicker_chance.
uniform float flicker_hz = 14.0;
uniform float flicker_chance = 0.05;
uniform float flicker_depth = 0.35;
// On a flicker frame, rows of glitch_rows bands slip sideways by up to glitch_shift (UV).
uniform float glitch_rows = 14.0;
uniform float glitch_shift = 0.008;
// Glow round the letters: glow_radius (UV) across, glow_strength bright, in glow_color.
uniform vec4 glow_color : source_color = vec4(0.45, 1.0, 0.24, 1.0);
uniform float glow_radius = 0.012;
uniform float glow_strength = 0.6;
// The two ghost copies: chroma_shift apart (UV), each at ghost_alpha, in ghost_color and band_color.
uniform vec4 ghost_color : source_color = vec4(0.11, 0.42, 0.06, 1.0);
uniform float chroma_shift = 0.006;
uniform float ghost_alpha = 0.55;
// Dark rows cut through the letters: scan_rows across the logo, each scan_depth dark.
uniform float scan_rows = 34.0;
uniform float scan_depth = 0.35;
// Tears: tear_hz chances a second; each tears tear_slices slices with tear_chance by up to tear_shift.
uniform float tear_hz = 3.0;
uniform float tear_chance = 0.35;
uniform float tear_slices = 6.0;
uniform float tear_shift = 0.03;
// Shifts the whole animation in time (tests and screenshots).
uniform float time_offset = 0.0;

float hash(float n) {
	return fract(sin(n * 127.1 + 0.37) * 43758.5453);
}

void fragment() {
	float t = TIME + time_offset;
	float tick = floor(t * flicker_hz);
	float flicker = step(hash(tick), flicker_chance);
	vec2 uv = UV;
	float row = floor(uv.y * glitch_rows);
	uv.x += flicker * (hash(row + tick * 3.1) - 0.5) * 2.0 * glitch_shift;
	// A tear: one slice of the logo jumps sideways for a moment.
	float tear_tick = floor(t * tear_hz);
	float slice = floor(uv.y * tear_slices);
	float torn = step(hash(tear_tick * 1.7 + 4.0), tear_chance) * step(hash(slice + tear_tick * 5.3), 1.0 / tear_slices * 1.5);
	uv.x += torn * (hash(slice * 2.3 + tear_tick) - 0.5) * 2.0 * tear_shift;
	vec4 tex = texture(TEXTURE, uv);
	float ghost_a = texture(TEXTURE, uv - vec2(chroma_shift * (1.0 + torn * 2.0), 0.0)).a;
	float ghost_b = texture(TEXTURE, uv + vec2(chroma_shift * (1.0 + torn * 2.0), 0.0)).a;
	// Eight taps round the pixel for the glow.
	float halo = 0.0;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.785398;
		halo += texture(TEXTURE, uv + vec2(cos(a), sin(a) * 3.0) * glow_radius).a;
		halo += texture(TEXTURE, uv + vec2(cos(a), sin(a) * 3.0) * glow_radius * 2.0).a * 0.5;
	}
	halo /= 12.0;

	// The band runs from just above the logo to just below it during the first sweep_s of a period.
	float phase = mod(t, period_s);
	float travel = 1.0 + band_width * 2.0;
	float head = phase / sweep_s * travel - band_width;
	float band = 1.0 - smoothstep(0.0, band_width, abs(uv.y - head));
	// When the head crossed this row, and how long ago.
	float crossed_at = (uv.y + band_width) / travel * sweep_s;
	float since = phase - crossed_at;
	float glow = since >= 0.0 ? exp(-since / max(afterglow_s, 0.001)) : 0.0;

	float lit = clamp(band + glow * 0.5, 0.0, 1.0);
	vec3 rgb = mix(tint.rgb, band_color.rgb, lit);
	float brightness = base_brightness + band * band_strength + glow * afterglow_strength;
	brightness *= 1.0 - flicker * flicker_depth;
	float scan = 1.0 - scan_depth * step(0.5, fract(uv.y * scan_rows));
	vec4 letters = vec4(rgb * brightness * scan, tex.a);
	// Under the letters: the two ghosts, then the glow.
	vec4 under = vec4(glow_color.rgb, clamp(halo * glow_strength, 0.0, 1.0));
	vec4 ghosts = vec4(ghost_color.rgb, ghost_a * ghost_alpha);
	under = mix(under, ghosts, ghosts.a);
	vec4 ghost_bright = vec4(band_color.rgb, ghost_b * ghost_alpha * 0.4);
	under = mix(under, ghost_bright, ghost_bright.a);
	under.a = max(under.a, max(ghosts.a, ghost_bright.a));
	vec3 out_rgb = mix(under.rgb, letters.rgb, letters.a);
	float out_a = max(letters.a, under.a);
	COLOR = vec4(out_rgb, out_a * tint.a);
}
