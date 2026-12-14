shader_type spatial;
// Drawn over everything and never occluded: the walls are black but still in the depth buffer, and
// letting them cut the wedge would show their outlines before the sweep paints them.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

// The passive sweep's radar wedge (docs/03-lidar-system.md, "slow rotating line").
// Mesh: built by scripts/lidar/passive_sweep.gd. UV.x = 0 at the leading line, 1 at the end of the
// trail; UV.y = 0 at the centre, 1 at the sweep radius. Additive, so black stays black.
// Every uniform is set from data/view.json.

uniform vec4 sweep_color : source_color = vec4(0.18, 0.75, 0.41, 1.0);
uniform float trail_power = 2.0;
uniform float trail_brightness = 0.08;

void fragment() {
	float trail = pow(1.0 - UV.x, trail_power) * trail_brightness;
	// A crisp line about 1.5 px wide along the leading edge, whatever the zoom.
	float line = 1.0 - smoothstep(0.0, fwidth(UV.x) * 1.5, UV.x);
	ALBEDO = sweep_color.rgb * max(trail, line);
}
