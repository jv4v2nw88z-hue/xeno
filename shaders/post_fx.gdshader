shader_type canvas_item;
// Full-screen look pass (docs/08-art-audio.md, "Small CRT touches"), drawn by PostFx
// (scripts/fx/post_fx.gd) on a CanvasLayer under the HUD, so it touches the 3D view only.
// Every value is set from data/fx.json "post"; hit, emp and low_health are driven per frame.
//   colour grade (lift / gamma / gain, saturation, contrast), vignette, film grain, rolling
//   scanlines with a slight flicker, a radial chromatic split that spikes on a hit, a red edge on
//   a hit and at low health, and a band glitch on a hit or an EMP.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float time = 0.0;

uniform float vignette_strength = 0.5;
uniform float vignette_radius = 0.8;
uniform float vignette_softness = 0.45;
uniform float grain_amount = 0.04;
uniform float grain_size_px = 1.5;
uniform float scanline_amount = 0.06;
uniform float scanline_period_px = 3.0;
uniform float scanline_roll_speed = 18.0;
uniform float flicker_amount = 0.02;
uniform float flicker_hz = 9.0;
uniform float chroma_base_px = 0.5;
uniform float chroma_hit_px = 5.0;
uniform vec3 lift = vec3(0.0);
uniform vec3 gain = vec3(1.0);
uniform float gamma = 1.0;
uniform float saturation = 1.0;
uniform float contrast = 1.0;
uniform vec4 hit_color : source_color = vec4(1.0, 0.1, 0.06, 1.0);
uniform float hit_edge_alpha = 0.45;
uniform float glitch_bands = 22.0;
uniform float glitch_px = 14.0;
uniform float low_health_pulse_hz = 1.1;
uniform float low_health_edge_alpha = 0.3;
uniform float low_health_desaturate = 0.45;

// Driven by PostFx: 1 just after the event, falling to 0.
uniform float hit = 0.0;
uniform float glitch = 0.0;
// 0 above data low_health_fraction, rising to 1 at zero health.
uniform float low_health = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 res = 1.0 / px;

	// Band glitch: some horizontal bands slide sideways for a moment.
	if (glitch > 0.001) {
		float band = floor(uv.y * glitch_bands);
		float t = floor(time * 30.0);
		float r = hash12(vec2(band, t));
		if (r < glitch * 0.6) {
			uv.x += (hash12(vec2(band, t + 7.0)) - 0.5) * glitch_px * glitch * px.x * 2.0;
		}
	}

	// Radial chromatic split, stronger towards the edges.
	vec2 from_centre = uv - vec2(0.5);
	float split = (chroma_base_px + chroma_hit_px * hit) * length(from_centre) * 2.0;
	vec2 dir = normalize(from_centre + vec2(1e-5)) * split * px;
	vec3 col;
	col.r = texture(screen_tex, uv + dir).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - dir).b;

	// Colour grade.
	col = max(col * gain + lift * (1.0 - col), vec3(0.0));
	col = pow(col, vec3(1.0 / max(gamma, 0.01)));
	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	float sat = saturation * (1.0 - low_health_desaturate * low_health);
	col = mix(vec3(luma), col, sat);
	col = (col - 0.5) * contrast + 0.5;
	col = max(col, vec3(0.0));

	// Scanlines that roll slowly, and a faint whole-screen flicker.
	float line = sin((FRAGCOORD.y + time * scanline_roll_speed) * TAU / max(scanline_period_px, 1.0));
	col *= 1.0 - scanline_amount * (0.5 + 0.5 * line);
	col *= 1.0 - flicker_amount * (0.5 + 0.5 * sin(time * TAU * flicker_hz));

	// Vignette.
	vec2 aspect = vec2(res.x / res.y, 1.0);
	float d = length(from_centre * aspect) / max(length(vec2(0.5) * aspect), 0.001);
	float vig = smoothstep(vignette_radius - vignette_softness, vignette_radius + vignette_softness * 0.5, d);
	col *= 1.0 - vignette_strength * vig;

	// Red edge: a hit, and a slow pulse at low health.
	float pulse = 0.5 + 0.5 * sin(time * TAU * low_health_pulse_hz);
	float edge_alpha = hit_edge_alpha * hit + low_health_edge_alpha * low_health * pulse;
	col = mix(col, hit_color.rgb, clamp(edge_alpha * smoothstep(0.35, 1.05, d), 0.0, 1.0));

	// Film grain, in screen pixels, new every frame.
	vec2 grain_cell = floor(FRAGCOORD.xy / max(grain_size_px, 1.0));
	float g = hash12(grain_cell + fract(time * 13.7) * 311.0) - 0.5;
	col += g * grain_amount;

	COLOR = vec4(col, 1.0);
}
