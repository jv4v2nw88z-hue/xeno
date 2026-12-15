class_name UiGrungeArt
extends RefCounted
## The generated nine-patch plates of the grungy menu look (UiTheme builds its button and HUD plate
## styles from them): worn steel edges with rust, rivets in the corners and a coloured inner lip
## round a dark glass face; the hazard plate (AccentButton, the hub's START RUN) has yellow and
## black stripes on its ends round a glowing face. Built once per theme build (startup and palette
## change), never per frame, as small images (data/ui.json grunge.buttons.plate_px), so no binary
## art lives in the repo. Colours: the theme's (UiTheme.color), so every palette gets its own.

const DATA_FILE: String = "ui"
const SECTION: String = "grunge.buttons."
## Fraction of the margin that is metal edge; the rest is the lip and the face.
const EDGE_FRACTION: float = 0.5
const LIP_PX: int = 1
const RIVET_RADIUS_PX: float = 1.6
## Noise scales of the rust patches (per pixel; art, not tuning).
const RUST_SCALE: float = 0.09
const RUST_FINE_SCALE: float = 0.6

static var _noise: FastNoiseLite


## A StyleBoxTexture of a plate: `face` fill, `lip` inner line, rust on the edge (rust_amount 0..1),
## rivets in the corners. `padding`: content margins [x, y]. `edge_alpha` scales the metal edge
## (the HUD's light touch uses less).
static func plate(face: Color, lip: Color, padding: Vector2, rust_amount: float = 0.55,
		edge_alpha: float = 1.0, rivet_alpha: float = 1.0) -> StyleBoxTexture:
	var size: Vector2i = _plate_size()
	var margin: int = Data.integer(DATA_FILE, SECTION + "margin_px")
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	_paint(image, margin, face, lip, rust_amount, edge_alpha, rivet_alpha, 0)
	return _style(image, Vector4i(margin, margin, margin, margin), padding)


## The hazard plate: stripes on both ends (grunge.buttons.hazard_px wide) round a glowing `face`.
static func hazard_plate(face: Color, lip: Color, padding: Vector2) -> StyleBoxTexture:
	var size: Vector2i = _plate_size()
	var margin: int = Data.integer(DATA_FILE, SECTION + "margin_px")
	var ends: int = Data.integer(DATA_FILE, SECTION + "hazard_px")
	size.x = maxi(size.x, ends * 2 + margin * 2)
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	_paint(image, margin, face, lip, 0.4, 1.0, 1.0, ends)
	return _style(image, Vector4i(ends, margin, ends, margin), padding + Vector2(ends - margin, 0.0))


static func _plate_size() -> Vector2i:
	var px: PackedFloat32Array = Data.floats(DATA_FILE, SECTION + "plate_px")
	return Vector2i(int(px[0]), int(px[1]))


static func _style(image: Image, margins: Vector4i, padding: Vector2) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(image)
	box.texture_margin_left = margins.x
	box.texture_margin_top = margins.y
	box.texture_margin_right = margins.z
	box.texture_margin_bottom = margins.w
	box.content_margin_left = padding.x
	box.content_margin_right = padding.x
	box.content_margin_top = padding.y
	box.content_margin_bottom = padding.y
	return box


static func _rust(x: float, y: float) -> float:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.fractal_octaves = 3
		_noise.frequency = 1.0
	return _noise.get_noise_2d(x * RUST_SCALE, y * RUST_SCALE) * 0.5 + 0.5 \
		+ _noise.get_noise_2d(x * RUST_FINE_SCALE + 50.0, y * RUST_FINE_SCALE) * 0.15


## Paints the plate into `image`: metal edge (margin * EDGE_FRACTION), lip, face; hazard stripes
## `hazard_px` wide on both ends when hazard_px > 0. Runs once per theme build.
static func _paint(image: Image, margin: int, face: Color, lip: Color, rust_amount: float,
		edge_alpha: float, rivet_alpha: float, hazard_px: int) -> void:
	var w: int = image.get_width()
	var h: int = image.get_height()
	var edge: float = maxf(float(margin) * EDGE_FRACTION, 2.0)
	var steel: Color = UiTheme.color("steel")
	var steel_dark: Color = UiTheme.color("steel_dark")
	var rust: Color = UiTheme.color("rust")
	var rust_dark: Color = UiTheme.color("rust_dark")
	var hazard: Color = UiTheme.color("hazard")
	var hazard_dark: Color = UiTheme.color("hazard_dark")
	var stripe: float = Data.num(DATA_FILE, SECTION + "stripe_px")
	var rivets: Array[Vector2] = [Vector2(edge * 0.5, edge * 0.5), Vector2(w - edge * 0.5, edge * 0.5),
		Vector2(edge * 0.5, h - edge * 0.5), Vector2(w - edge * 0.5, h - edge * 0.5)]
	for y: int in h:
		for x: int in w:
			var px := Color()
			var d: float = minf(minf(x, w - 1 - x), minf(y, h - 1 - y))
			if d < edge:
				var n: float = _rust(x, y)
				var r: float = smoothstep(1.0 - rust_amount, 1.0 - rust_amount + 0.25, n)
				var metal: Color = steel.lerp(steel_dark, 0.35).lerp(rust_dark.lerp(rust, n), r)
				# Bevel: the top edge lit, the bottom in shadow, the outer pixel dark.
				var light: float = 1.15 if y < edge else (0.7 if h - 1 - y < edge else 0.9)
				if d < 1.0:
					light *= 0.5
				metal = Color(metal.r * light, metal.g * light, metal.b * light, edge_alpha)
				px = metal
				for rv: Vector2 in rivets:
					var dist: float = Vector2(x + 0.5, y + 0.5).distance_to(rv)
					if dist < RIVET_RADIUS_PX:
						var lit: float = 1.4 if (x + y) < (rv.x + rv.y) else 0.8
						px = Color(steel.r * lit, steel.g * lit, steel.b * lit, rivet_alpha)
			elif d < edge + LIP_PX:
				px = lip
			else:
				px = face
				# A soft glow from the edge toward the middle of the face.
				var glow: float = clampf(1.0 - (d - edge) / (h * 0.5), 0.0, 1.0)
				px = Color(face.r + lip.r * glow * 0.12, face.g + lip.g * glow * 0.12, face.b + lip.b * glow * 0.12, face.a)
				if hazard_px > 0 and (x < hazard_px or x >= w - hazard_px):
					var band: bool = fposmod(float(x + y), stripe * 2.0) < stripe
					var hz: Color = hazard if band else hazard_dark
					# Worn paint: rust shows through the stripes here and there.
					if _rust(x * 2.0, y * 2.0) > 0.85:
						hz = hz.lerp(rust_dark, 0.6)
					px = hz
			image.set_pixel(x, y, px)
