shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// Lidar points as camera-facing quads, cut to a shape per type (point_shape). Mesh: a 1 x 1
// QuadMesh, scaled here.
#include "res://shaders/point_common.gdshaderinc"

uniform float point_size = 0.08;

varying vec3 v_color;
varying float v_type;

void vertex() {
	float life = point_life(INSTANCE_CUSTOM);
	VERTEX *= point_size * point_scale(life, INSTANCE_CUSTOM);
	// The billboard's local z is the view axis, so this moves the quad towards the camera.
	VERTEX.z += depth_bias_m;
	// Billboard: keep the instance's world position, take rotation from the camera.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	v_color = point_color(life, INSTANCE_CUSTOM, MODEL_MATRIX[3].xyz);
	v_type = INSTANCE_CUSTOM.z;
}

void fragment() {
	if (!point_shape(UV, v_type)) {
		discard;
	}
	ALBEDO = v_color;
}
