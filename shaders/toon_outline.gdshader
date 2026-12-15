shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, fog_disabled;
// Ink outline for the always-lit character models (docs/08-art-audio.md, "Cel-shaded lit layer"):
// the inverted hull, grown along the normals, back faces only, flat ink. ToonStyle puts it as the
// next pass of every character, weapon and scanner material. Width and colour: data/fx.json toon.
// The width is in world metres whatever the model's own scale (the skinned WARDEN-7 is drawn in
// its skeleton's centimetres, scaled 0.01), so it is divided by the model matrix's scale.

uniform float outline_width_m = 0.02;
uniform vec4 ink_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);

void vertex() {
	float model_scale = max(length(MODEL_MATRIX[0].xyz), 1e-6);
	VERTEX += normalize(NORMAL) * outline_width_m / model_scale;
}

void fragment() {
	ALBEDO = ink_color.rgb;
}
