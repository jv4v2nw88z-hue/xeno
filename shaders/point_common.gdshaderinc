// Shared by point_cloud.gdshader (billboard quads) and point_cloud_points.gdshader (PointMesh).
//
// Per-instance custom data (INSTANCE_CUSTOM), written by scripts/lidar/point_cloud.gd:
//   x = spawn time (s, the owning node's clock), y = lifetime (s), z = type (0 wall, 1 enemy, 2 pickup,
//   3 last-seen ghost, 4 door, 5 + heat x HEAT_SPAN: a wall dot warmed by a nearby enemy, the heatmap upgrade),
//   w = random 0..1 for size variation.
// Every uniform is set from data/view.json by PointCloud.make_material(); `now` and `player_pos`
// are updated every frame.
//
// Readability without colour (docs/08-art-audio.md): each type has its own shape (walls round,
// enemies diamonds, pickups squares, ghosts hollow rings, doors flat dashes; see point_shape) and enemy points blink
// on a fixed rhythm (enemy_blink_*), so a colour-blind player can still tell them apart.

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
uniform vec4 door_color : source_color = vec4(0.82, 0.54, 0.06, 1.0);
uniform vec4 heat_color : source_color = vec4(1.0, 0.45, 0.1, 1.0);
uniform float door_dash_frac = 0.4;
uniform float enemy_blink_period = 0.8;
uniform float enemy_blink_duty = 0.65;
uniform float enemy_blink_min = 0.35;
uniform float enemy_size_mult = 1.4;
uniform float ghost_ring_inner = 0.6;
// A floor change (PointCloud.fade_out_before): every point spawned before fade_cutoff fades out over
// fade_s, starting at fade_start (both on the owning node's clock). The default cutoff hides nothing.
uniform float fade_cutoff = -1.0;
uniform float fade_start = 0.0;
uniform float fade_s = 1.0;
// Final look (agent/visuals): a freshly scanned dot flashes hot white for fresh_flash_s, then settles
// to its colour. glow_gain lifts every dot above 1.0 so the environment's glow blooms it
// (data/fx.json environment); enemy dots get enemy_glow_gain on top. 1.0 / 0.0 = the old look.
uniform float fresh_flash_s = 0.0;
uniform float fresh_flash_boost = 1.0;
uniform vec4 fresh_flash_color : source_color = vec4(1.0);
uniform float glow_gain = 1.0;
uniform float enemy_glow_gain = 1.0;
// Points are pulled this far towards the camera, so they stay on top of lit surfaces they sit on.
uniform float depth_bias_m = 0.0;

const float TYPE_ENEMY = 1.0;
const float TYPE_PICKUP = 2.0;
const float TYPE_GHOST = 3.0;
const float TYPE_DOOR = 4.0;
const float TYPE_HEAT = 5.0;
// Must match PointCloud.HEAT_SPAN.
const float HEAT_SPAN = 0.45;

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
	float life = 1.0 - age / lifetime;
	if (custom.x < fade_cutoff) {
		life *= 1.0 - clamp((now - fade_start) / max(fade_s, 0.001), 0.0, 1.0);
	}
	return life;
}

// Older points shrink (docs/08-art-audio.md: "older dots dim and shrink"). 0 hides the point.
// Enemy diamonds are drawn larger, so their area matches a round dot's.
float point_scale(float life, vec4 custom) {
	if (life <= 0.0) {
		return 0.0;
	}
	float type_mult = is_type(custom, TYPE_ENEMY) ? enemy_size_mult : 1.0;
	return type_mult * mix(min_size_factor, 1.0, life) * (1.0 + size_variation * (custom.w * 2.0 - 1.0));
}

// 1 while an enemy point's blink is on, enemy_blink_min while it is off. Every enemy point blinks
// in step, so a contact pulses as one shape.
float enemy_blink() {
	float phase = fract(now / max(enemy_blink_period, 0.001));
	return phase < enemy_blink_duty ? 1.0 : enemy_blink_min;
}

// Whether a fragment at `uv` (0..1 across the point) is inside the point's shape for `type`.
bool point_shape(vec2 uv, float type) {
	vec2 d = uv - vec2(0.5);
	if (abs(type - TYPE_ENEMY) < 0.5) {
		return abs(d.x) + abs(d.y) <= 0.5;
	}
	if (abs(type - TYPE_PICKUP) < 0.5) {
		return true;
	}
	if (abs(type - TYPE_DOOR) < 0.5) {
		return abs(d.y) <= 0.5 * door_dash_frac;
	}
	float r2 = dot(d, d);
	if (abs(type - TYPE_GHOST) < 0.5) {
		float inner = 0.5 * ghost_ring_inner;
		return r2 <= 0.25 && r2 >= inner * inner;
	}
	return r2 <= 0.25;
}

// Walls are coloured by distance from the player, enemies red, pickups amber, doors deep amber, ghosts dim red. Fading dims towards
// black, which is the background, so no blending is needed and points stay opaque.
vec3 point_color(float life, vec4 custom, vec3 world_pos) {
	vec3 base;
	if (is_type(custom, TYPE_GHOST)) {
		base = ghost_color.rgb;
	} else if (is_type(custom, TYPE_DOOR)) {
		base = door_color.rgb;
	} else if (is_type(custom, TYPE_PICKUP)) {
		base = pickup_color.rgb;
	} else if (is_type(custom, TYPE_ENEMY)) {
		base = enemy_color.rgb * enemy_blink();
	} else {
		float t = clamp(distance(world_pos.xz, player_pos.xz) / max(far_distance, 0.001), 0.0, 1.0);
		base = mix(wall_color_near.rgb, wall_color_far.rgb, t);
		if (is_type(custom, TYPE_HEAT)) {
			base = mix(base, heat_color.rgb, clamp((custom.z - TYPE_HEAT) / HEAT_SPAN, 0.0, 1.0));
		}
	}
	float gain = glow_gain * (is_type(custom, TYPE_ENEMY) ? enemy_glow_gain : 1.0);
	vec3 col = base * gain;
	float age = now - custom.x;
	if (fresh_flash_s > 0.0 && age >= 0.0 && age < fresh_flash_s) {
		float k = 1.0 - age / fresh_flash_s;
		// Enemies flash in their own colour, so red still means enemy from the first frame.
		vec3 flash = is_type(custom, TYPE_ENEMY) ? base : fresh_flash_color.rgb;
		col = mix(col, flash * fresh_flash_boost, k * k);
	}
	return col * pow(life, fade_power);
}
