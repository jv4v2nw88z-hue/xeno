// Shared by point_cloud.gdshader (billboard quads) and point_cloud_points.gdshader (PointMesh).
//
// Per-instance custom data (INSTANCE_CUSTOM), written by scripts/lidar/point_cloud.gd:
//   x = spawn time (s, the owning node's clock), y = lifetime (s), z = type (0 wall, 1 enemy, 2 pickup,
//   3 last-seen ghost),
//   w = random 0..1 for size variation.
// Every uniform is set from data/view.json by PointCloud.make_material(); `now` and `player_pos`
// are updated every frame.

uniform float now = 0.0;
uniform vec3 player_pos = vec3(0.0);
uniform float min_size_factor = 0.35;
uniform float size_variation = 0.2;
uniform float fade_power = 1.6;
uniform float far_distance = 30.0;
uniform vec4 wall_color_near : source_color = vec4(0.85, 1.0, 0.9, 1.0);
uniform vec4 wall_color_far : source_color = vec4(0.18, 0.61, 0.33, 1.0);
uniform vec4 enemy_color : source_color = vec4(1.0, 0.16, 0.1, 1.0);
uniform vec4 pickup_color : source_color = vec4(1.0, 0.69, 0.13, 1.0);
uniform vec4 ghost_color : source_color = vec4(0.54, 0.16, 0.13, 1.0);

const float TYPE_ENEMY = 1.0;
const float TYPE_PICKUP = 2.0;
const float TYPE_GHOST = 3.0;

// True when the point's type (custom.z, stored as a float) is `type`.
bool is_type(vec4 custom, float type) {
	return abs(custom.z - type) < 0.5;
}

// 1 when just spawned, falling to 0 at the end of its lifetime. 0 for unwritten or expired points.
float point_life(vec4 custom) {
	float lifetime = custom.y;
	float age = now - custom.x;
	if (lifetime <= 0.0 || age < 0.0 || age > lifetime) {
		return 0.0;
	}
	return 1.0 - age / lifetime;
}

// Older points shrink (docs/08-art-audio.md: "older dots dim and shrink"). 0 hides the point.
float point_scale(float life, vec4 custom) {
	if (life <= 0.0) {
		return 0.0;
	}
	return mix(min_size_factor, 1.0, life) * (1.0 + size_variation * (custom.w * 2.0 - 1.0));
}

// Walls are coloured by distance from the player, enemies red, pickups amber, ghosts dim red. Fading dims towards
// black, which is the background, so no blending is needed and points stay opaque.
vec3 point_color(float life, vec4 custom, vec3 world_pos) {
	vec3 base;
	if (is_type(custom, TYPE_GHOST)) {
		base = ghost_color.rgb;
	} else if (is_type(custom, TYPE_PICKUP)) {
		base = pickup_color.rgb;
	} else if (is_type(custom, TYPE_ENEMY)) {
		base = enemy_color.rgb;
	} else {
		float t = clamp(distance(world_pos.xz, player_pos.xz) / max(far_distance, 0.001), 0.0, 1.0);
		base = mix(wall_color_near.rgb, wall_color_far.rgb, t);
	}
	return base * pow(life, fade_power);
}
