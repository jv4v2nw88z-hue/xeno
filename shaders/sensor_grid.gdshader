shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

// Faint world-space green grid for the floor of the sensor view (docs/08-art-audio.md).
// Gives a sense of motion in the dark without revealing any walls. lines_visible off (data/view.json
// floor_grid_visible, off since Dec 17, 2026 at Brian's ask): the plane stays as the black floor
// (it still hides what is below the floor) but draws no lines.

uniform vec4 line_color : source_color = vec4(0.02, 0.10, 0.04, 1.0);
uniform vec4 major_line_color : source_color = vec4(0.04, 0.20, 0.08, 1.0);
uniform float cell_size_m = 1.0;
uniform float major_every = 5.0;
uniform float line_width_px = 1.0;
uniform bool lines_visible = false;

// A hole in the grid (FloorLevel sets it over the floor's down stairwell, so the flight below the
// floor shows): world x/z min in .xy, max in .zw. Empty (min >= max) by default.
instance uniform vec4 hole_rect = vec4(0.0);

varying vec3 world_pos;

float grid_line(vec2 coord) {
	vec2 g = abs(fract(coord - 0.5) - 0.5) / fwidth(coord);
	return 1.0 - clamp(min(g.x, g.y) / line_width_px, 0.0, 1.0);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (hole_rect.x < hole_rect.z && world_pos.x > hole_rect.x && world_pos.x < hole_rect.z
			&& world_pos.z > hole_rect.y && world_pos.z < hole_rect.w) {
		discard;
	}
	vec3 lines = vec3(0.0);
	if (lines_visible) {
		vec2 coord = world_pos.xz / cell_size_m;
		float minor = grid_line(coord);
		float major = grid_line(coord / major_every);
		lines = max(line_color.rgb * minor, major_line_color.rgb * major);
	}
	ALBEDO = lines;
}
