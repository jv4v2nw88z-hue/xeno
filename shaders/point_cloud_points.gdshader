shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

// Lidar points as hardware points (PointMesh). Cheaper than quads, but square and a fixed pixel
// size. The stress test compares both; pick with data/view.json "point_mesh".
#include "res://shaders/point_common.gdshaderinc"

uniform float point_size_px = 3.0;

varying vec3 v_color;

void vertex() {
	float life = point_life(INSTANCE_CUSTOM);
	POINT_SIZE = point_size_px * point_scale(life, INSTANCE_CUSTOM);
	v_color = point_color(life, INSTANCE_CUSTOM, MODEL_MATRIX[3].xyz);
}

void fragment() {
	ALBEDO = v_color;
}
