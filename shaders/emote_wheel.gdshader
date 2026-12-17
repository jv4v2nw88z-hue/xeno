shader_type canvas_item;

// The metal face of the emote wheel (EmoteWheel, scripts/ui/emote_wheel.gd), after Brian's
// reference (docs/references/emote-wheel-reference.png): a round rusty steel wheel cut into slots,
// hazard-striped bracket plates bolted on its rim, a bolted rim ring, a hazard band along the outer
// edge of each slot, dark spokes between the slots, a striped hub ring and an amber gear in the
// middle. The slot under the pointer glows amber. The icons, labels and the gear's sign are drawn
// on top by EmoteWheel. The ColorRect this draws on is the wheel's square; UV 0..1 spans its
// diameter. Every uniform comes from data/emotes.json "wheel" and the theme colours (EmoteWheel
// sets them).

uniform float slots = 6.0;
// Degrees from straight up (clockwise) of slot 0's centre.
uniform float first_deg = -30.0;
// The slot under the pointer, or -1.
uniform int hovered = -1;
uniform float hover_glow = 0.55;
uniform float plate_inner = 0.9;
uniform float plate_outer = 1.0;
uniform float plate_half_deg = 8.0;
uniform float rim_inner = 0.84;
uniform float rim_outer = 0.92;
uniform float stripe_inner = 0.77;
uniform float stripe_outer = 0.84;
uniform float face_inner = 0.38;
uniform float hub_ring_inner = 0.3;
uniform float hub_ring_outer = 0.38;
uniform float gear_outer = 0.29;
uniform float gear_inner = 0.25;
uniform float gear_teeth = 12.0;
uniform float disc = 0.22;
uniform float spoke_width = 0.012;
uniform float bolt_radius = 0.016;
uniform float bolts_per_slot = 3.0;
uniform float rust_scale = 7.0;
uniform float rust_amount = 0.55;
uniform float stripe_count = 48.0;
uniform vec4 steel : source_color = vec4(0.33, 0.34, 0.3, 1.0);
uniform vec4 steel_dark : source_color = vec4(0.11, 0.12, 0.1, 1.0);
uniform vec4 rust : source_color = vec4(0.48, 0.29, 0.16, 1.0);
uniform vec4 rust_dark : source_color = vec4(0.23, 0.11, 0.05, 1.0);
uniform vec4 hazard : source_color = vec4(0.94, 0.7, 0.04, 1.0);
uniform vec4 hazard_dark : source_color = vec4(0.08, 0.07, 0.04, 1.0);
uniform vec4 accent : source_color = vec4(1.0, 0.69, 0.13, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

// 1 inside [a, b], with soft edges `w` wide.
float band(float x, float a, float b, float w) {
	return smoothstep(a - w, a + w, x) * (1.0 - smoothstep(b - w, b + w, x));
}

// Worn steel at `p` with rust patches; `dark` darkens it (0..1).
vec3 metal(vec2 p, float dark) {
	float spots = fbm(p * rust_scale);
	float grain = fbm(p * rust_scale * 2.7 + 13.0);
	vec3 c = mix(steel.rgb, steel_dark.rgb, clamp(dark + grain * 0.5, 0.0, 1.0));
	float rusty = smoothstep(1.0 - rust_amount, 1.0 - rust_amount + 0.25, spots);
	c = mix(c, mix(rust_dark.rgb, rust.rgb, grain), rusty * 0.85);
	return c;
}

// Yellow and black stripes at 45 degrees.
vec3 stripes(vec2 p) {
	float s = step(0.5, fract((p.x + p.y) * stripe_count * 0.25));
	float wear = smoothstep(0.55, 0.8, fbm(p * rust_scale * 1.7 + 5.0));
	vec3 c = mix(hazard_dark.rgb, hazard.rgb * 0.85, s);
	return mix(c, rust_dark.rgb, wear * 0.6);
}

// A domed bolt head centred `d` away (0 at its centre, 1 on its edge): colour and coverage.
vec4 bolt(float d) {
	float cover = 1.0 - smoothstep(0.8, 1.0, d);
	vec3 c = mix(steel.rgb * 1.35, steel_dark.rgb, smoothstep(0.0, 1.0, d));
	return vec4(c, cover);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float w = max(fwidth(r), 0.002);
	// Degrees clockwise from straight up.
	float ang = degrees(atan(p.x, -p.y));
	float span = 360.0 / slots;
	float rel = mod(ang - first_deg + span * 0.5, 360.0);
	float slot = floor(rel / span);
	float off_deg = rel - slot * span - span * 0.5;
	// Distance (in radius units) from the nearest spoke, and how far round to the nearest boundary.
	float edge_deg = span * 0.5 - abs(off_deg);
	float spoke_d = radians(edge_deg) * r;
	bool lit = int(slot) == hovered;
	// Top-down light for a simple bevel.
	float light = 0.9 - p.y * 0.12;

	vec3 col = vec3(0.0);
	float alpha = 0.0;

	// The slot faces and their hazard band.
	float face = band(r, face_inner, stripe_outer, w);
	if (face > 0.0) {
		vec3 c = metal(p, 0.35) * light;
		// Darker towards the spokes and the hub: the plates look set into the frame.
		c *= 0.7 + 0.3 * smoothstep(0.0, 0.08, spoke_d) * smoothstep(face_inner, face_inner + 0.1, r);
		float s_band = band(r, stripe_inner, stripe_outer, w);
		c = mix(c, stripes(p) * light, s_band * smoothstep(0.02, 0.045, spoke_d));
		if (lit) {
			float glow = hover_glow * (0.75 + 0.25 * sin(TIME * 4.0));
			c = mix(c, accent.rgb * (0.55 + 0.45 * fbm(p * rust_scale)), glow);
			c += accent.rgb * 0.25 * (1.0 - smoothstep(0.0, 0.05, abs(r - stripe_inner)));
		}
		col = mix(col, c, face);
		alpha = max(alpha, face);
	}

	// The rim ring, with bolts.
	float rim = band(r, rim_inner, rim_outer, w);
	if (rim > 0.0) {
		float mid = (rim_inner + rim_outer) * 0.5;
		float bevel = 1.0 - abs(r - mid) / ((rim_outer - rim_inner) * 0.5);
		vec3 c = metal(p * 1.3, 0.15) * (0.6 + 0.5 * bevel) * light;
		float step_deg = span / bolts_per_slot;
		float b_off = mod(ang - first_deg, step_deg) - step_deg * 0.5;
		vec2 bp = vec2(radians(b_off) * mid, r - mid);
		vec4 b = bolt(length(bp) / bolt_radius);
		c = mix(c, b.rgb * light, b.a);
		if (lit) {
			c = mix(c, accent.rgb, hover_glow * 0.35);
		}
		col = mix(col, c, rim);
		alpha = max(alpha, rim);
	}

	// The spokes between the slots, from the hub ring to the rim.
	float spoke = (1.0 - smoothstep(spoke_width - w, spoke_width + w, spoke_d)) * band(r, hub_ring_outer - 0.01, rim_inner, w);
	if (spoke > 0.0) {
		vec3 c = mix(steel_dark.rgb * 0.5, steel.rgb * 1.1, smoothstep(spoke_width, 0.0, spoke_d) * 0.6) * light;
		col = mix(col, c, spoke);
		alpha = max(alpha, spoke);
	}

	// The bracket plates on the rim, at every spoke.
	float plate = band(r, plate_inner, plate_outer, w) * (1.0 - smoothstep(plate_half_deg - 0.5, plate_half_deg + 0.5, edge_deg));
	if (plate > 0.0) {
		vec3 c = stripes(p * 1.2) * light;
		float inset = min(min(r - plate_inner, plate_outer - r), radians(plate_half_deg - edge_deg) * r);
		c = mix(metal(p * 1.5, 0.1) * light, c, smoothstep(0.012, 0.02, inset));
		float pmid = (plate_inner + plate_outer) * 0.5;
		vec2 bp = vec2(radians(edge_deg - plate_half_deg * 0.55) * pmid, r - pmid);
		vec2 bp2 = vec2(radians(edge_deg + plate_half_deg * 0.55) * pmid, r - pmid);
		vec4 b = bolt(min(length(bp), length(bp2)) / bolt_radius);
		c = mix(c, b.rgb * light, b.a);
		col = mix(col, c, plate);
		alpha = max(alpha, plate);
	}

	// The hub ring: steel with a hazard band.
	float ring = band(r, hub_ring_inner, hub_ring_outer, w);
	if (ring > 0.0) {
		float mid = (hub_ring_inner + hub_ring_outer) * 0.5;
		float half_w = (hub_ring_outer - hub_ring_inner) * 0.5;
		vec3 c = metal(p * 1.4, 0.2) * light;
		c = mix(c, stripes(p * 1.4) * light, band(r, mid - half_w * 0.45, mid + half_w * 0.45, w));
		col = mix(col, c, ring);
		alpha = max(alpha, ring);
	}

	// The gear and its dark disc.
	float tooth = step(0.5, fract((ang / 360.0) * gear_teeth + 0.25));
	float gear_r = mix(gear_inner, gear_outer, tooth);
	float gear = 1.0 - smoothstep(gear_r - w, gear_r + w, r);
	if (gear > 0.0) {
		vec3 c = mix(hazard.rgb * 0.55, rust.rgb, fbm(p * rust_scale * 1.5) * 0.6) * light;
		float d = 1.0 - smoothstep(disc - w, disc + w, r);
		c = mix(c, metal(p * 2.0, 0.75) * 0.6, d);
		c *= 0.8 + 0.2 * smoothstep(disc, disc + 0.02, r);
		col = mix(col, c, gear);
		alpha = max(alpha, gear);
	}

	// Dark seams between the bands.
	float seams = 0.0;
	seams = max(seams, 1.0 - smoothstep(0.0, w * 2.0, abs(r - rim_inner)));
	seams = max(seams, 1.0 - smoothstep(0.0, w * 2.0, abs(r - rim_outer)));
	seams = max(seams, 1.0 - smoothstep(0.0, w * 2.0, abs(r - face_inner)));
	seams = max(seams, 1.0 - smoothstep(0.0, w * 2.0, abs(r - hub_ring_inner)));
	col = mix(col, steel_dark.rgb * 0.3, seams * alpha * 0.8);

	COLOR = vec4(col, alpha * COLOR.a);
}
