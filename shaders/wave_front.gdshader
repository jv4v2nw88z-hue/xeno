shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A scan's wave front as a glowing ring on the floor (WaveFronts, scripts/fx/wave_fronts.gd).
// The plane is 2 x range across, centred on the scan's origin; the ring sits at
// radius = age x speed, with a soft band in front and a faint trail behind it, and fades out as it
// reaches the end of its range.

uniform vec4 ring_color : source_color = vec4(0.18, 0.75, 0.4, 1.0);
uniform float age = 0.0;
uniform float speed = 30.0;
uniform float range_m = 60.0;
uniform float band_m = 0.9;
uniform float brightness = 1.8;
uniform float trail = 0.35;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0 * range_m;
	float r = length(p);
	float front = age * speed;
	float ahead = r - front;
	float band = 1.0 - smoothstep(0.0, band_m, abs(ahead));
	float behind = ahead < 0.0 ? trail * exp(ahead / max(band_m * 6.0, 0.01)) : 0.0;
	float travel = clamp(front / max(range_m, 0.01), 0.0, 1.0);
	float fade = (1.0 - travel) * (1.0 - travel);
	float inside = 1.0 - step(range_m, r);
	float k = max(band, behind) * fade * inside * brightness;
	if (k <= 0.001) {
		discard;
	}
	ALBEDO = ring_color.rgb * k;
}
