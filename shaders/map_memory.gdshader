shader_type spatial;
// Map memory (scripts/levels/map_memory.gd): the remembered outline of rooms scanned in earlier
// runs, drawn as flat strips on the floor along each wall piece. UV.x runs along a strip in metres,
// UV.y across it in metres from its centre line.
// dotted = true (the game view): round dots dot_spacing_m apart along the strip, shrinking to
// nothing between fade_start_m and fade_end_m from player_pos, so the memory stays near the player.
// dotted = false (the minimap): the whole strip, solid.
// Drawn opaque (discard, no blending), so overlapping strips at corners never stack brighter; how
// faint it is comes from strength. Every uniform is set from data/map_memory.json and the palette's
// memory_color (data/view.json) by MapMemory.make_material().
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 memory_color : source_color = vec4(0.12, 0.43, 0.24, 1.0);
uniform float strength = 0.5;
uniform bool dotted = true;
uniform float dot_spacing_m = 0.6;
uniform float dot_radius_m = 0.09;
uniform float fade_start_m = 6.0;
uniform float fade_end_m = 16.0;
uniform vec3 player_pos = vec3(0.0);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (dotted) {
		float fade = 1.0 - smoothstep(fade_start_m, fade_end_m, distance(world_pos.xz, player_pos.xz));
		float along = (fract(UV.x / dot_spacing_m) - 0.5) * dot_spacing_m;
		if (length(vec2(along, UV.y)) > dot_radius_m * fade) {
			discard;
		}
	}
	ALBEDO = memory_color.rgb * strength;
}
