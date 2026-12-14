shader_type spatial;
// Drawn over everything and never occluded, like the sweep wedge: the black walls are in the depth
// buffer, and letting them cut the cone would show their outlines before the beam paints them.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

// The focus beam's cone on the floor (scripts/lidar/focus_beam.gd). Mesh: a fan built by the script.
// UV.x = 0..1 across the cone, UV.y = 0 at the player, 1 at full range. Additive, so black stays
// black. Every uniform is set from data/view.json (focus_beam_*).

uniform vec4 beam_color : source_color = vec4(0.18, 0.75, 0.41, 1.0);
uniform float brightness = 0.05;
uniform float edge_brightness = 0.35;

void fragment() {
	float fade = 1.0 - UV.y;
	float from_edge = min(UV.x, 1.0 - UV.x);
	// Crisp lines about 1.5 px wide along both sides of the cone, whatever the zoom.
	float edge = 1.0 - smoothstep(0.0, fwidth(UV.x) * 1.5, from_edge);
	ALBEDO = beam_color.rgb * max(brightness, edge * edge_brightness) * fade;
}
