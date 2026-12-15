shader_type canvas_item;
// The player's BRIGHTNESS setting (Settings autoload): a gamma curve over the whole frame, HUD
// included. 1 = unchanged, above 1 brighter, below 1 darker. Only drawn when brightness is not 1.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float brightness = 1.0;

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	COLOR = vec4(pow(max(c, vec3(0.0)), vec3(1.0 / max(brightness, 0.01))), 1.0);
}
