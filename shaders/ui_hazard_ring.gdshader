shader_type spatial;
render_mode cull_back;

// A worn hazard-striped band (yellow and black) round the capsule's base and top (HubLookPreview).
// UV.x goes round the cylinder. Colours from the theme (hazard, hazard_dark).

uniform vec4 stripe_color : source_color = vec4(0.94, 0.7, 0.04, 1.0);
uniform vec4 dark_color : source_color = vec4(0.08, 0.07, 0.04, 1.0);
// Stripes round the ring, and how far they lean.
uniform float stripes = 28.0;
uniform float lean = 0.6;
uniform float wear = 0.35;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float s = fract(UV.x * stripes + UV.y * lean);
	float stripe = step(0.5, s);
	float grime = hash(floor(UV * vec2(stripes * 6.0, 12.0)));
	vec3 col = mix(dark_color.rgb, stripe_color.rgb * (1.0 - grime * wear), stripe);
	ALBEDO = col;
	ROUGHNESS = 0.8;
	METALLIC = 0.3;
}
