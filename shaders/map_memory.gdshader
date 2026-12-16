shader_type spatial;
// Map memory (scripts/levels/map_memory.gd): the outline of every room scanned on this floor, in
// any run, as flat strips along each wall piece. Drawn only on the minimap (Minimap mirrors the
// mesh into its own world), never in the game view.
// Drawn opaque, so overlapping strips at corners never stack brighter; how faint it is comes from
// strength. Both uniforms are set from data/map_memory.json and the palette's memory_color
// (data/view.json) by MapMemory.make_material().
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 memory_color : source_color = vec4(0.12, 0.43, 0.24, 1.0);
uniform float strength = 0.5;

void fragment() {
	ALBEDO = memory_color.rgb * strength;
}
