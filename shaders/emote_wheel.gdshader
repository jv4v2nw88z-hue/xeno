// The emote wheel's metal (scripts/ui/emote_wheel.gd): a flat picture, Brian's reference art with
// the figures and names taken out (assets/ui/emote_wheel/plate.webp, tools/gen_emote_wheel_art.py).
// The hovered slot turns amber like the reference's lit FLAIR slot: its band (inner hazard ring to
// outer hazard ring) takes the plate's brightness times lit_tint, with a bright edge line round it.
// Drawn on a square rect over the frame; UV (0.5, 0.5) is the wheel's centre, y down, and the
// radii are fractions of the frame's half size. Every number comes from data/emotes.json wheel.
shader_type canvas_item;

uniform sampler2D plate : source_color, filter_linear_mipmap;
uniform float slots = 6.0;
// Degrees clockwise from straight up to the middle of slot 0.
uniform float first_deg = -30.0;
// The slot under the pointer or stick, -1 for none.
uniform int hovered = -1;
uniform float band_inner = 0.268;
uniform float band_outer = 0.826;
uniform vec3 lit_tint = vec3(1.6, 1.22, 0.67);
uniform float lit_contrast = 1.0;
uniform vec4 lit_edge : source_color = vec4(0.94, 0.7, 0.04, 1.0);
// The edge line's width and how far in its glow reaches, in frame half sizes; the glow adds
// lit_edge times lit_edge_glow_alpha at the edge, fading to nothing.
uniform float lit_edge_width = 0.006;
uniform float lit_edge_glow = 0.03;
uniform float lit_edge_glow_alpha = 0.35;
// The frame's half size in pixels (for a one-pixel soft edge).
uniform float frame_px = 512.0;

const float LUMA_R = 0.299;
const float LUMA_G = 0.587;
const float LUMA_B = 0.114;

void fragment() {
	vec4 base = texture(plate, UV);
	COLOR = base;
	if (hovered >= 0) {
		vec2 p = (UV - vec2(0.5)) * 2.0;
		float r = length(p);
		float span = 360.0 / slots;
		float deg = degrees(atan(p.x, -p.y));
		float rel = mod(deg - first_deg + span * 0.5, 360.0);
		float slot = floor(rel / span);
		float within = rel - slot * span;
		if (int(slot) == hovered) {
			float px = 1.0 / frame_px;
			float in_band = smoothstep(band_inner - px, band_inner + px, r)
				* (1.0 - smoothstep(band_outer - px, band_outer + px, r));
			float lum = dot(base.rgb, vec3(LUMA_R, LUMA_G, LUMA_B));
			vec3 lit = clamp(pow(vec3(lum), vec3(lit_contrast)) * lit_tint, 0.0, 1.0);
			// Distance (in half sizes) to the slot's nearest edge: its two spokes and the band's rims.
			float to_spoke = r * sin(radians(min(within, span - within)));
			float to_rim = min(abs(r - band_inner), abs(r - band_outer));
			float edge_d = min(to_spoke, to_rim);
			float line = 1.0 - smoothstep(lit_edge_width - px, lit_edge_width + px, edge_d);
			float glow = (1.0 - smoothstep(0.0, lit_edge_glow, edge_d)) * lit_edge_glow_alpha;
			// The glow brightens the face towards its edges; the line sits on top in the edge colour.
			lit = mix(clamp(lit + lit_edge.rgb * glow, 0.0, 1.0), lit_edge.rgb, line);
			COLOR.rgb = mix(base.rgb, lit, in_band);
		}
	}
}
