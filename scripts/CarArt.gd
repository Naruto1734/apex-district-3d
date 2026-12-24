extends RefCounted
## Car textures, drawn in code: paint shading, glass, tyres, alloy rims and the
## 1024 px car atlas (front, rear and side).
##
## The atlas has four 512 px quadrants: top-left = front, top-right = rear,
## bottom-left = side, bottom-right = rim. Car.gd uses the first three; the
## separate car_rim() texture is the wheel face.
##
## The artwork aims for a clean, real-car look: body-colour bumpers with carbon
## fibre splitters and skirts, mesh intakes, glass headlights and tail lights
## with gradients and soft glow, alloy rims with brake discs, and richer
## gradient wraps with pinstripes. Everything is original and made here.
## Decals use alpha where the garage paint must show through.
##
## Since Alpha 2.0 the atlases and rims are pre-baked to PNG in
## res://assets/cars (compressed with mipmaps) and loaded on the phone. Car 7
## (Lamborghini) has its own low-poly wedge body in Car.gd; rim_7.png gives
## its wheel face. The drawing code below is the fallback if those files are
## missing. Drawing the 1024 px atlas on the phone caused slow startup freezes
## and black screens.

static var _cache: Dictionary = {}

const ATLAS_SIZE := 1024
const Q := 512           # quadrant size in pixels
const S := 2.0           # logical 256 units -> 512 pixels
const BAKED_DIR := "res://assets/cars/"

const GLYPHS: Dictionary = {
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
	"D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
	"E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
	"G": ["01110", "10001", "10000", "10111", "10001", "10001", "01111"],
	"H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
	"I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
	"K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
	"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
	"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
	"Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
	"X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
	"V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
	"W": ["10001", "10001", "10001", "10101", "10101", "10101", "01010"],
	"F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
	"B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
	"J": ["00111", "00010", "00010", "00010", "00010", "10010", "01100"],
	"Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
	"Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
	"0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
	"1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
	"2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
	"3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
	"4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
	"5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
	"6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
	"7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
	"8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
	"9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
}


static func _finish(image: Image) -> ImageTexture:
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	return texture


# ----------------------------------------------------------- public textures -

## Car body shading: a light roof and hood with a glossy reflection band, a
## darker sill and a thin trim line. It is grey, so the paint colour of each car
## shows through when used as an albedo texture.
static func car_panels() -> ImageTexture:
	if _cache.has("panels"):
		return _cache["panels"]
	var width := 128
	var height := 256
	var image := Image.create(width, height, false, Image.FORMAT_RGB8)
	var stops: Array = [
		[0.00, 0.80],
		[0.05, 1.00],
		[0.24, 1.00],
		[0.44, 0.95],
		[0.52, 0.90],
		[0.55, 0.68],
		[0.58, 0.94],
		[0.78, 0.90],
		[0.82, 0.58],
		[1.00, 0.54],
	]
	for y in height:
		var v := float(y) / float(height - 1)
		var shade := float(stops[stops.size() - 1][1])
		for i in stops.size() - 1:
			var a: float = stops[i][0]
			var b: float = stops[i + 1][0]
			if v >= a and v <= b:
				var t: float = (v - a) / maxf(b - a, 0.0001)
				shade = lerpf(float(stops[i][1]), float(stops[i + 1][1]), t)
				break
		# Soft clear-coat reflection across the shoulder of the body.
		var gloss: float = 0.055 * exp(-pow((v - 0.17) / 0.07, 2.0))
		gloss += 0.03 * exp(-pow((v - 0.34) / 0.025, 2.0))
		var row_shade: float = clampf(shade + gloss, 0.0, 1.0)
		for x in width:
			# Fine metallic flake so large flat panels do not look like plastic.
			var flake: float = sin(float(x) * 12.9898 + float(y) * 78.233) * 0.012
			var value: float = clampf(row_shade + flake, 0.0, 1.0)
			image.set_pixel(x, y, Color(value, value, value))
	_cache["panels"] = _finish(image)
	return _cache["panels"]


## Car glass: dark tint with a sky gradient, two diagonal reflections and a
## dark rubber frame.
static func car_glass() -> ImageTexture:
	if _cache.has("glass"):
		return _cache["glass"]
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var v := float(y) / float(size - 1)
			var shade: float = 0.30 + 0.22 * v
			var t: float = (float(x) + float(y)) / float(size * 2)
			var band := absf(t - 0.36)
			if band < 0.085:
				shade += 0.34 * (1.0 - band / 0.085)
			var thin := absf(t - 0.52)
			if thin < 0.018:
				shade += 0.16 * (1.0 - thin / 0.018)
			# Soft horizon reflection low in the glass.
			var horizon := absf(v - 0.78)
			if horizon < 0.04:
				shade += 0.08 * (1.0 - horizon / 0.04)
			if x < 5 or y < 5 or x >= size - 5 or y >= size - 5:
				shade = 0.13
			image.set_pixel(x, y, Color(shade * 0.72, shade * 0.88, shade * 1.04))
	_cache["glass"] = _finish(image)
	return _cache["glass"]


## Tyre tread: dark rubber with chevron blocks, grooves and a little grain.
## Used as a grey multiplier on the dark tyre material.
static func tyre() -> ImageTexture:
	if _cache.has("tyre"):
		return _cache["tyre"]
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var value: float = 0.84 + 0.05 * sin(float(x) * 1.7 + float(y) * 0.9)
			# Four circumferential grooves.
			for gx in [18, 46, 82, 110]:
				if absi(x - gx) < 3:
					value = 0.32
			# Angled tread blocks.
			var block: int = posmod(x + int(float(y) * 0.55), 32)
			if block < 5:
				value = 0.40
			elif block < 9:
				value = 0.66
			# Shoulder lugs at the edges.
			if x < 8 or x >= size - 8:
				if (y / 10) % 2 == 0:
					value = 0.42
				else:
					value = 0.94
			# Fine rubber grain.
			value += 0.03 * sin(float(x) * 3.1 + float(y) * 5.3)
			value = clampf(value, 0.0, 1.0)
			image.set_pixel(x, y, Color(value, value, value))
	_cache["tyre"] = _finish(image)
	return _cache["tyre"]


## Plain alloy wheel face, used before a car-specific rim is set.
static func rim() -> ImageTexture:
	if _cache.has("fallback_rim"):
		return _cache["fallback_rim"]
	var image := Image.create(128, 128, false, Image.FORMAT_RGB8)
	_draw_rim(image, 0, 0, 128, {"spokes": 5, "twist": false})
	_cache["fallback_rim"] = _finish(image)
	return _cache["fallback_rim"]


## Quadrant rects inside the atlas (UV space).
static func car_quadrant(index: int, name: String) -> Rect2:
	match name:
		"rear":
			return Rect2(0.5, 0.0, 0.5, 0.5)
		"side":
			return Rect2(0.0, 0.5, 0.5, 0.5)
		"rim":
			return Rect2(0.5, 0.5, 0.5, 0.5)
		_:
			return Rect2(0.0, 0.0, 0.5, 0.5)


## Fast path: load the atlas baked at build time (res://assets/cars). This
## keeps the phone from drawing a 1024 px image on the main thread, which
## caused long freezes and black screens. If the file is missing, the atlas
## is drawn in code as before.
static func _baked(file_name: String) -> ImageTexture:
	var path := BAKED_DIR + file_name
	if not ResourceLoader.exists(path):
		return null
	var res = load(path)
	if res is Texture2D:
		var image: Image = (res as Texture2D).get_image()
		if image != null:
			if not image.has_mipmaps():
				image.generate_mipmaps()
			return ImageTexture.create_from_image(image)
	return null


static func car_atlas(index: int) -> ImageTexture:
	var key := "carart_atlas_%d" % index
	if _cache.has(key):
		return _cache[key]
	var baked := _baked("atlas_%d.png" % index)
	if baked != null:
		_cache[key] = baked
		return baked
	var spec := _car_spec(index)
	var image := Image.create(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8)
	_draw_front(image, 0, 0, spec, index)
	_draw_rear(image, Q, 0, spec, index)
	_draw_side(image, 0, Q, spec, index)
	_cache[key] = _finish(image)
	return _cache[key]


static func car_rim(index: int) -> ImageTexture:
	var key := "carart_rim_%d" % index
	if _cache.has(key):
		return _cache[key]
	var baked := _baked("rim_%d.png" % index)
	if baked != null:
		_cache[key] = baked
		return baked
	var image := Image.create(128, 128, false, Image.FORMAT_RGB8)
	_draw_rim(image, 0, 0, 128, _car_spec(index))
	_cache[key] = _finish(image)
	return _cache[key]


# ------------------------------------------------------------------- specs --

static func _car_spec(index: int) -> Dictionary:
	var specs: Array = [
		# 0 - 2023 Nissan Z Performance: silver with red slashes.
		{"head": "slim_oval", "tail": "dual_round", "grille": "wide", "vent": "hood", "spokes": 5, "twist": false, "bumper": "splitter",
			"livery": {"style": "slash", "primary": Color(0.80, 0.10, 0.12), "secondary": Color(0.96, 0.96, 0.98), "number": "23", "sponsor": "APEX"}},
		# 1 - 1997 Mazda RX-7 Type RS: orange with blue and yellow touge livery.
		{"head": "slim_oval", "tail": "dual_round", "grille": "narrow", "vent": "front_fender", "spokes": 5, "twist": false, "bumper": "curved",
			"livery": {"style": "touge", "primary": Color(0.10, 0.42, 0.82), "secondary": Color(0.98, 0.82, 0.20), "number": "07", "sponsor": "TOUGE"}},
		# 2 - 2024 Ford Mustang Dark Horse: blue with black and yellow bands.
		{"head": "tri_bar", "tail": "triple_vertical", "grille": "big", "vent": "hood", "spokes": 5, "twist": false, "bumper": "wide",
			"livery": {"style": "muscle", "primary": Color(0.07, 0.07, 0.09), "secondary": Color(0.95, 0.78, 0.12), "number": "24", "sponsor": "DARK HORSE"}},
		# 3 - 2022 Subaru WRX STI: white with blue and yellow rally livery.
		{"head": "rect_clear", "tail": "rect_red", "grille": "hex", "vent": "scoop", "spokes": 6, "twist": false, "bumper": "fog",
			"livery": {"style": "rally", "primary": Color(0.14, 0.34, 0.80), "secondary": Color(0.96, 0.80, 0.15), "number": "55", "sponsor": "RALLY"}},
		# 4 - 2020 Toyota GR Supra 3.0: red with black street slash.
		{"head": "quad_round", "tail": "round_quad", "grille": "mid", "vent": "side_vent", "spokes": 5, "twist": false, "bumper": "wide",
			"livery": {"style": "street", "primary": Color(0.07, 0.07, 0.09), "secondary": Color(0.88, 0.12, 0.10), "number": "90", "sponsor": "GR"}},
		# 5 - 2023 Porsche 911 Turbo S: silver with blue GT wedge.
		{"head": "oval", "tail": "light_bar", "grille": "none", "vent": "side_intake", "spokes": 5, "twist": true, "bumper": "intakes",
			"livery": {"style": "gt", "primary": Color(0.10, 0.24, 0.56), "secondary": Color(0.96, 0.96, 0.98), "number": "91", "sponsor": "GT"}},
		# 6 - 1986 Toyota Sprinter Trueno: panda two-tone with "86".
		{"head": "rect_popup", "tail": "rect_split", "grille": "slats", "vent": "door_trim", "spokes": 8, "twist": false, "bumper": "black",
			"livery": {"style": "panda", "primary": Color(0.07, 0.07, 0.09), "secondary": Color(0.96, 0.96, 0.95), "number": "86", "sponsor": "TRUENO"}},
		# 7 - 2023 Lamborghini Aventador SVJ. The real look comes from the baked
		# photo sheet atlas_7.png and rim_7.png; this spec is only a fallback.
		{"head": "slim_oval", "tail": "dual_round", "grille": "wide", "vent": "hood", "spokes": 5, "twist": true, "bumper": "splitter",
			"livery": {"style": "slash", "primary": Color(0.07, 0.07, 0.09), "secondary": Color(0.93, 0.73, 0.20), "number": "77", "sponsor": "SVJ"}},
	]
	return specs[clampi(index, 0, specs.size() - 1)]


# ----------------------------------------------------------- drawing basics -

static func _px(image: Image, px: int, py: int, colour: Color, alpha: float = 1.0) -> void:
	if px < 0 or py < 0 or px >= image.get_width() or py >= image.get_height():
		return
	var a: float = clampf(colour.a * alpha, 0.0, 1.0)
	if a <= 0.0:
		return
	if a >= 0.999:
		image.set_pixel(px, py, Color(colour.r, colour.g, colour.b, 1.0))
		return
	var d: Color = image.get_pixel(px, py)
	var out_a: float = a + d.a * (1.0 - a)
	if out_a <= 0.0001:
		return
	var inv: float = d.a * (1.0 - a)
	image.set_pixel(px, py, Color(
		(colour.r * a + d.r * inv) / out_a,
		(colour.g * a + d.g * inv) / out_a,
		(colour.b * a + d.b * inv) / out_a,
		out_a))


## Opaque logical rect in a quadrant (x, y, w, h in 0..256 units).
static func _rect(image: Image, ox: int, oy: int, x: float, y: float, w: float, h: float, colour: Color) -> void:
	var x0: int = clampi(int(round(x)), 0, 256)
	var y0: int = clampi(int(round(y)), 0, 256)
	var x1: int = clampi(int(round(x + w)), 0, 256)
	var y1: int = clampi(int(round(y + h)), 0, 256)
	if x1 <= x0 or y1 <= y0:
		return
	image.fill_rect(Rect2i(ox + int(x0 * S), oy + int(y0 * S), int((x1 - x0) * S), int((y1 - y0) * S)), colour)


static func _stop_colour(stops: Array, t: float) -> Color:
	var col: Color = stops[0][1]
	for i in stops.size() - 1:
		var a: float = float(stops[i][0])
		var b: float = float(stops[i + 1][0])
		if t >= a and t <= b:
			var f: float = (t - a) / maxf(b - a, 0.0001)
			var ca: Color = stops[i][1]
			var cb: Color = stops[i + 1][1]
			col = ca.lerp(cb, f)
			break
	return col


## Multi-stop gradient fill, vertical by default.
static func _stops(image: Image, ox: int, oy: int, x: float, y: float, w: float, h: float, stops: Array, horizontal: bool = false) -> void:
	var x0: int = clampi(int(round(x)), 0, 256)
	var y0: int = clampi(int(round(y)), 0, 256)
	var x1: int = clampi(int(round(x + w)), 0, 256)
	var y1: int = clampi(int(round(y + h)), 0, 256)
	if x1 <= x0 or y1 <= y0:
		return
	var px0: int = ox + int(x0 * S)
	var py0: int = oy + int(y0 * S)
	var pw: int = int((x1 - x0) * S)
	var ph: int = int((y1 - y0) * S)
	var span: int = pw if horizontal else ph
	for i in span:
		var t: float = float(i) / float(maxi(span - 1, 1))
		var col: Color = _stop_colour(stops, t)
		if horizontal:
			image.fill_rect(Rect2i(px0 + i, py0, 1, ph), col)
		else:
			image.fill_rect(Rect2i(px0, py0 + i, pw, 1), col)


static func _vgrad(image: Image, ox: int, oy: int, x: float, y: float, w: float, h: float, top: Color, bottom: Color) -> void:
	_stops(image, ox, oy, x, y, w, h, [[0.0, top], [1.0, bottom]], false)


static func _hgrad(image: Image, ox: int, oy: int, x: float, y: float, w: float, h: float, left: Color, right: Color) -> void:
	_stops(image, ox, oy, x, y, w, h, [[0.0, left], [1.0, right]], true)


## Glossy painted or plastic strip: highlight near the top, dark underside.
static func _gloss(image: Image, ox: int, oy: int, x: float, y: float, w: float, h: float, base: Color, strong: float = 1.0) -> void:
	_stops(image, ox, oy, x, y, w, h, [
		[0.0, base.lightened(0.28 * strong)],
		[0.22, base.lightened(0.52 * strong)],
		[0.48, base],
		[1.0, base.darkened(0.48)],
	], false)


## Anti-aliased filled circle in logical units.
static func _circle(image: Image, ox: int, oy: int, cx: float, cy: float, r: float, colour: Color) -> void:
	var cxp: float = float(ox) + cx * S
	var cyp: float = float(oy) + cy * S
	var rp: float = r * S
	for py in range(int(floor(cyp - rp - 1.0)), int(ceil(cyp + rp + 1.0)) + 1):
		var dy: float = float(py) + 0.5 - cyp
		for px in range(int(floor(cxp - rp - 1.0)), int(ceil(cxp + rp + 1.0)) + 1):
			var dx: float = float(px) + 0.5 - cxp
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = clampf(rp + 0.5 - d, 0.0, 1.0)
			if a > 0.0:
				_px(image, px, py, colour, a)


## Anti-aliased filled ellipse in logical units.
static func _ellipse(image: Image, ox: int, oy: int, cx: float, cy: float, rx: float, ry: float, colour: Color) -> void:
	var cxp: float = float(ox) + cx * S
	var cyp: float = float(oy) + cy * S
	var rxp: float = rx * S
	var ryp: float = ry * S
	for py in range(int(floor(cyp - ryp - 1.0)), int(ceil(cyp + ryp + 1.0)) + 1):
		var dy: float = float(py) + 0.5 - cyp
		for px in range(int(floor(cxp - rxp - 1.0)), int(ceil(cxp + rxp + 1.0)) + 1):
			var dx: float = float(px) + 0.5 - cxp
			var nx: float = dx / maxf(rxp, 0.001)
			var ny: float = dy / maxf(ryp, 0.001)
			var d: float = sqrt(nx * nx + ny * ny)
			var a: float = clampf((1.0 - d) * minf(rxp, ryp) + 0.5, 0.0, 1.0)
			if a > 0.0:
				_px(image, px, py, colour, a)


## Thin outline around a logical rect.
static func _frame(image: Image, ox: int, oy: int, x: float, y: float, w: float, h: float, colour: Color, t: float = 1.2) -> void:
	_rect(image, ox, oy, x - t, y - t, w + t * 2.0, t, colour)
	_rect(image, ox, oy, x - t, y + h, w + t * 2.0, t, colour)
	_rect(image, ox, oy, x - t, y, t, h, colour)
	_rect(image, ox, oy, x + w, y, t, h, colour)


## Dark honeycomb-style mesh with a fine diagonal pattern.
static func _mesh(image: Image, ox: int, oy: int, x: float, y: float, w: float, h: float, base: Color, line: Color) -> void:
	_rect(image, ox, oy, x, y, w, h, base)
	var x0: int = clampi(int(round(x)), 0, 256)
	var y0: int = clampi(int(round(y)), 0, 256)
	var x1: int = clampi(int(round(x + w)), 0, 256)
	var y1: int = clampi(int(round(y + h)), 0, 256)
	for ly in range(y0, y1):
		for lx in range(x0, x1):
			if (lx + ly) % 4 == 0 or (lx - ly + 400) % 4 == 0:
				_rect(image, ox, oy, float(lx), float(ly), 1.0, 1.0, line)


## 2x2 twill carbon fibre panel.
static func _carbon(image: Image, ox: int, oy: int, x: float, y: float, w: float, h: float) -> void:
	var x0: int = clampi(int(round(x)), 0, 256)
	var y0: int = clampi(int(round(y)), 0, 256)
	var x1: int = clampi(int(round(x + w)), 0, 256)
	var y1: int = clampi(int(round(y + h)), 0, 256)
	for ly in range(y0, y1):
		for lx in range(x0, x1):
			var weave: bool = (int(lx / 2.0) + int(ly / 2.0)) % 2 == 0
			var v: float = 0.105 if weave else 0.185
			if (lx + ly) % 8 == 0:
				v += 0.06
			_rect(image, ox, oy, float(lx), float(ly), 1.0, 1.0, Color(v, v, v * 1.05, 1.0))


## Grille or bumper intake: mesh, gloss top lip and frame. Optional slats.
static func _intake(image: Image, ox: int, oy: int, x: float, y: float, w: float, h: float, slats: int = 0) -> void:
	_mesh(image, ox, oy, x, y, w, h, Color(0.035, 0.035, 0.045, 1.0), Color(0.16, 0.17, 0.20, 1.0))
	_vgrad(image, ox, oy, x, y, w, 1.6, Color(0.40, 0.41, 0.45, 1.0), Color(0.17, 0.18, 0.20, 1.0))
	_frame(image, ox, oy, x, y, w, h, Color(0.15, 0.16, 0.18, 1.0), 1.0)
	if slats > 0:
		for i in slats:
			var sy: float = y + 4.0 + float(i) * (h - 8.0) / float(slats)
			_vgrad(image, ox, oy, x + 2.0, sy, w - 4.0, 1.8, Color(0.32, 0.33, 0.37, 1.0), Color(0.12, 0.13, 0.15, 1.0))


## Soft radial light glow around a lamp (blended, so it fades out).
static func _glow(image: Image, ox: int, oy: int, cx: float, cy: float, r: float, colour: Color, strength: float) -> void:
	var cxp: float = float(ox) + cx * S
	var cyp: float = float(oy) + cy * S
	var rp: float = r * S
	for py in range(int(floor(cyp - rp)), int(ceil(cyp + rp)) + 1, 2):
		var dy: float = float(py) + 0.5 - cyp
		for px in range(int(floor(cxp - rp)), int(ceil(cxp + rp)) + 1, 2):
			var dx: float = float(px) + 0.5 - cxp
			var d: float = sqrt(dx * dx + dy * dy) / maxf(rp, 1.0)
			if d < 1.0:
				var a: float = (1.0 - d) * (1.0 - d) * strength
				_px(image, px, py, colour, a)


## Round lamp lens with a radial core-to-edge gradient and a glass highlight.
static func _lamp_oval(image: Image, ox: int, oy: int, cx: float, cy: float, rx: float, ry: float, housing: Color, core: Color, edge: Color, glow_col: Color, glow_strength: float = 0.2) -> void:
	_glow(image, ox, oy, cx, cy, maxf(rx, ry) * 2.2, glow_col, glow_strength)
	_ellipse(image, ox, oy, cx, cy, rx + 2.0, ry + 2.0, housing)
	var cxp: float = float(ox) + cx * S
	var cyp: float = float(oy) + cy * S
	var rxp: float = rx * S
	var ryp: float = ry * S
	for py in range(int(floor(cyp - ryp - 1.0)), int(ceil(cyp + ryp + 1.0)) + 1):
		var dy: float = float(py) + 0.5 - cyp
		for px in range(int(floor(cxp - rxp - 1.0)), int(ceil(cxp + rxp + 1.0)) + 1):
			var dx: float = float(px) + 0.5 - cxp
			var nx: float = dx / maxf(rxp, 0.001)
			var ny: float = dy / maxf(ryp, 0.001)
			var d: float = sqrt(nx * nx + ny * ny)
			if d > 1.02:
				continue
			var col: Color = core.lerp(edge, clampf(d, 0.0, 1.0) * clampf(d, 0.0, 1.0))
			var ang: float = atan2(dy, dx)
			var hl: float = maxf(0.0, cos(ang + 2.35))
			if d > 0.52 and d < 0.84 and hl > 0.5:
				col = col.lerp(Color(1.0, 1.0, 1.0, 1.0), (hl - 0.5) * 1.3)
			var a: float = clampf((1.0 - d) * minf(rxp, ryp) + 0.5, 0.0, 1.0)
			_px(image, px, py, col, a)


static func _lamp_round(image: Image, ox: int, oy: int, cx: float, cy: float, r: float, housing: Color, core: Color, edge: Color, glow_col: Color, glow_strength: float = 0.2) -> void:
	_lamp_oval(image, ox, oy, cx, cy, r, r, housing, core, edge, glow_col, glow_strength)


## Diagonal glass streak clipped to a logical rect.
static func _streak(image: Image, ox: int, oy: int, x: float, y: float, w: float, h: float, alpha: float = 0.24) -> void:
	var x0: int = ox + int(round(x) * S)
	var y0: int = oy + int(round(y) * S)
	var x1: int = ox + int(round(x + w) * S)
	var y1: int = oy + int(round(y + h) * S)
	var span: float = maxf(float(x1 - x0), 1.0)
	for py in range(y0, y1):
		for px in range(x0, x1):
			if px < 0 or py < 0 or px >= image.get_width() or py >= image.get_height():
				continue
			var t: float = fmod(float(px - x0) * 0.9 + float(py - y0), span)
			if t < span * 0.16:
				_px(image, px, py, Color(1.0, 1.0, 1.0, 1.0), alpha)


## Rectangular headlight or tail light: dark housing, gradient lens, LED strip,
## projector lens and a glass streak.
static func _lamp_rect(image: Image, ox: int, oy: int, x: float, y: float, w: float, h: float, core: Color, edge: Color, accent: Color, glow_col: Color, glow_strength: float = 0.12) -> void:
	_glow(image, ox, oy, x + w * 0.5, y + h * 0.5, maxf(w, h) * 0.9, glow_col, glow_strength)
	_rect(image, ox, oy, x - 1.6, y - 1.6, w + 3.2, h + 3.2, Color(0.17, 0.18, 0.21, 1.0))
	_stops(image, ox, oy, x, y, w, h, [
		[0.0, core],
		[0.42, core.lerp(edge, 0.35)],
		[1.0, edge],
	], false)
	# Bright LED running strip along the top of the lens.
	_vgrad(image, ox, oy, x + 1.0, y + maxf(1.0, h * 0.14), w - 2.0, maxf(1.6, h * 0.16), accent.lerp(Color(1, 1, 1, 1), 0.45), accent)
	# Projector lens near the inner end.
	var pr: float = minf(h * 0.30, w * 0.15)
	_circle(image, ox, oy, x + w * 0.27, y + h * 0.60, pr, Color(0.82, 0.90, 1.0, 1.0))
	_circle(image, ox, oy, x + w * 0.27, y + h * 0.60, pr * 0.62, Color(1.0, 1.0, 1.0, 1.0))
	_streak(image, ox, oy, x, y, w, h, 0.22)


## Bright vertical or horizontal tail-light bar with an LED core.
static func _tail_bar(image: Image, ox: int, oy: int, x: float, y: float, w: float, h: float) -> void:
	_rect(image, ox, oy, x - 1.4, y - 1.4, w + 2.8, h + 2.8, Color(0.16, 0.17, 0.20, 1.0))
	if h >= w:
		_stops(image, ox, oy, x, y, w, h, [
			[0.0, Color(1.0, 0.34, 0.20, 1.0)],
			[0.30, Color(0.92, 0.09, 0.06, 1.0)],
			[1.0, Color(0.42, 0.02, 0.02, 1.0)],
		], false)
		_vgrad(image, ox, oy, x + w * 0.34, y + 2.0, maxf(1.4, w * 0.24), h - 4.0, Color(1.0, 0.70, 0.55, 1.0), Color(1.0, 0.26, 0.16, 1.0))
	else:
		_stops(image, ox, oy, x, y, w, h, [
			[0.0, Color(1.0, 0.34, 0.20, 1.0)],
			[0.30, Color(0.92, 0.09, 0.06, 1.0)],
			[1.0, Color(0.42, 0.02, 0.02, 1.0)],
		], false)
		_rect(image, ox, oy, x + 2.0, y + h * 0.32, w - 4.0, maxf(1.4, h * 0.22), Color(1.0, 0.58, 0.42, 1.0))
	_streak(image, ox, oy, x, y, w, h, 0.16)


## Polished exhaust tip.
static func _exhaust(image: Image, ox: int, oy: int, cx: float, cy: float, r: float) -> void:
	_circle(image, ox, oy, cx, cy, r + 2.2, Color(0.10, 0.10, 0.12, 1.0))
	_circle(image, ox, oy, cx, cy, r, Color(0.58, 0.60, 0.64, 1.0))
	_circle(image, ox, oy, cx, cy, r * 0.72, Color(0.14, 0.14, 0.16, 1.0))
	_circle(image, ox, oy, cx, cy, r * 0.50, Color(0.04, 0.04, 0.05, 1.0))
	_circle(image, ox, oy, cx - r * 0.34, cy - r * 0.34, r * 0.24, Color(0.92, 0.94, 0.97, 0.85))


# --------------------------------------------------------------- text/art ----

static func _text_width(text: String, scale: int) -> int:
	return maxi(text.length() * (6 * scale) - scale, 0)


static func _text(image: Image, ox: int, oy: int, x: int, y: int, text: String, scale: int, colour: Color) -> void:
	var cursor: int = x
	for ch in text.to_upper():
		if ch != " " and GLYPHS.has(ch):
			var rows: Array = GLYPHS[ch]
			for ry in 7:
				var row: String = rows[ry]
				for rx in 5:
					if row[rx] == "1":
						_rect(image, ox, oy, float(cursor + rx * scale), float(y + ry * scale), float(scale), float(scale), colour)
		cursor += 6 * scale


static func _badge_text(image: Image, ox: int, oy: int, centre_x: int, y: int, text: String, scale: int, colour: Color, backing: Color) -> void:
	var w: int = _text_width(text, scale)
	var x: int = centre_x - w / 2
	_rect(image, ox, oy, float(x - 4), float(y - 3), float(w + 8), float(7 * scale + 6), Color(0.04, 0.04, 0.06, 1.0))
	_rect(image, ox, oy, float(x - 3), float(y - 2), float(w + 6), float(7 * scale + 4), backing)
	_text(image, ox, oy, x, y, text, scale, colour)


static func _slash(image: Image, ox: int, oy: int, x0: float, y0: float, x1: float, y1: float, thickness: float, colour: Color) -> void:
	var steps: int = maxi(int(maxf(absf(y1 - y0), absf(x1 - x0)) * S), 1)
	for step in steps + 1:
		var t: float = float(step) / float(steps)
		var cx: float = x0 + (x1 - x0) * t
		var cy: float = y0 + (y1 - y0) * t
		_rect(image, ox, oy, cx - thickness * 0.5, cy, thickness, 1.0 / S * 1.0 + 0.5, colour)


## Racing number roundel with dark outline, coloured ring and number.
static func _roundel(image: Image, ox: int, oy: int, cx: float, cy: float, r: float, disc: Color, ring: Color, number: String, num_colour: Color) -> void:
	_circle(image, ox, oy, cx, cy, r + 2.0, Color(0.05, 0.05, 0.07, 0.95))
	_circle(image, ox, oy, cx, cy, r, ring)
	_circle(image, ox, oy, cx, cy, maxf(r - 4.0, 1.0), disc)
	var scale: int = 2 if number.length() <= 2 else 1
	var w: int = _text_width(number, scale)
	_text(image, ox, oy, int(round(cx)) - w / 2, int(round(cy)) - (7 * scale) / 2, number, scale, num_colour)


# --------------------------------------------------------------- livery ------

static func _livery_front(image: Image, ox: int, oy: int, spec: Dictionary, index: int) -> void:
	var liv: Dictionary = spec.livery
	var prim: Color = liv.primary
	var sec: Color = liv.secondary
	var style: String = String(liv.style)
	var white := Color(0.96, 0.96, 0.97, 1.0)
	match style:
		"muscle":
			# Twin bonnet stripes with thin pinstripes.
			for bx in [84.0, 148.0]:
				_vgrad(image, ox, oy, bx, 0, 22, 178, prim.lightened(0.10), prim)
				_rect(image, ox, oy, bx - 2.0, 0, 2.0, 178, white)
				_rect(image, ox, oy, bx + 22.0, 0, 2.0, 178, white)
		"gt":
			# Wide centre stripe with pinstripe borders.
			_vgrad(image, ox, oy, 108, 0, 40, 178, prim.lightened(0.10), prim.darkened(0.15))
			_rect(image, ox, oy, 104, 0, 3.0, 178, sec)
			_rect(image, ox, oy, 149, 0, 3.0, 178, sec)
		"rally":
			_vgrad(image, ox, oy, 0, 0, 44, 96, prim, prim.darkened(0.20))
			_rect(image, ox, oy, 44, 0, 6, 96, sec)
			_rect(image, ox, oy, 0, 96, 44, 4, white)
		"slash":
			_slash(image, ox, oy, 196, 10, 246, 56, 14, prim)
			_slash(image, ox, oy, 210, 4, 252, 40, 4, sec)
		"touge":
			_vgrad(image, ox, oy, 0, 46, 66, 20, prim.darkened(0.15), prim)
			_rect(image, ox, oy, 0, 66, 66, 4, sec)
		"street":
			_slash(image, ox, oy, 6, 70, 72, 12, 20, prim)
			_slash(image, ox, oy, 4, 78, 60, 30, 4, sec)
		_:
			_vgrad(image, ox, oy, 0, 150, 40, 26, prim, prim.lightened(0.12))
			_rect(image, ox, oy, 0, 176, 40, 4, sec)
	# Splitter accent lip in the wrap colours.
	_vgrad(image, ox, oy, 0, 243, 256, 8, prim.lightened(0.18), prim.darkened(0.20))
	_rect(image, ox, oy, 0, 251, 256, 3, sec)
	# Nose badge and a small racing number on the bumper corner.
	_badge_text(image, ox, oy, 128, 152, "APEX DISTRICT", 1, white, Color(0.05, 0.05, 0.07, 0.82))
	_roundel(image, ox, oy, 226, 176, 15.0, sec, prim, String(liv.number), Color(0.07, 0.07, 0.09, 1.0))


static func _livery_side(image: Image, ox: int, oy: int, spec: Dictionary, index: int) -> void:
	var liv: Dictionary = spec.livery
	var prim: Color = liv.primary
	var sec: Color = liv.secondary
	var number: String = String(liv.number)
	var sponsor: String = String(liv.sponsor)
	var dark := Color(0.07, 0.07, 0.09, 1.0)
	var white := Color(0.96, 0.96, 0.97, 1.0)
	var prim_d: Color = prim.darkened(0.28)
	var prim_l: Color = prim.lightened(0.16)
	match String(liv.style):
		"slash":
			_slash(image, ox, oy, 34, 208, 100, 34, 42, prim)
			_slash(image, ox, oy, 34, 208, 100, 34, 12, prim_l)
			_slash(image, ox, oy, 90, 216, 154, 44, 12, sec)
			_slash(image, ox, oy, 104, 216, 166, 48, 3, prim_d)
			_vgrad(image, ox, oy, 0, 188, 256, 8, prim_l, prim)
			_roundel(image, ox, oy, 206, 100, 27.0, sec, prim, number, dark)
			_badge_text(image, ox, oy, 150, 158, sponsor, 2, white, Color(0.05, 0.05, 0.07, 0.78))
		"touge":
			_vgrad(image, ox, oy, 44, 150, 212, 40, prim_l, prim_d)
			_rect(image, ox, oy, 44, 143, 212, 7, sec)
			_rect(image, ox, oy, 44, 190, 212, 3, white)
			_slash(image, ox, oy, 44, 150, 18, 190, 30, prim)
			_slash(image, ox, oy, 50, 150, 26, 186, 4, sec)
			_roundel(image, ox, oy, 208, 96, 27.0, sec, prim, number, dark)
			_badge_text(image, ox, oy, 140, 160, sponsor, 2, white, Color(0.05, 0.05, 0.07, 0.55))
		"muscle":
			_vgrad(image, ox, oy, 0, 58, 256, 78, prim_l, dark)
			_vgrad(image, ox, oy, 0, 68, 256, 15, sec.lightened(0.15), sec.darkened(0.12))
			_vgrad(image, ox, oy, 0, 94, 256, 15, sec.lightened(0.15), sec.darkened(0.12))
			_rect(image, ox, oy, 0, 64, 256, 2, white)
			_rect(image, ox, oy, 0, 112, 256, 2, white)
			_roundel(image, ox, oy, 204, 170, 25.0, white, prim, number, dark)
			_badge_text(image, ox, oy, 100, 160, sponsor, 2, sec, Color(0.05, 0.05, 0.07, 0.88))
		"rally":
			_vgrad(image, ox, oy, 0, 148, 256, 44, prim_l, prim_d)
			_stops(image, ox, oy, 0, 140, 256, 8, [[0.0, sec.lightened(0.2)], [0.5, sec], [1.0, sec.darkened(0.15)]], true)
			_vgrad(image, ox, oy, 0, 28, 48, 114, prim_l, prim_d)
			_vgrad(image, ox, oy, 48, 40, 10, 90, sec, sec.darkened(0.2))
			_rect(image, ox, oy, 60, 40, 3, 90, white)
			_roundel(image, ox, oy, 210, 96, 26.0, sec, prim, number, dark)
			_badge_text(image, ox, oy, 142, 160, sponsor, 2, white, Color(0.05, 0.05, 0.07, 0.55))
		"street":
			_slash(image, ox, oy, 16, 202, 150, 84, 48, prim)
			_slash(image, ox, oy, 20, 204, 154, 86, 16, Color(0.20, 0.20, 0.23, 1.0))
			_slash(image, ox, oy, 88, 216, 190, 108, 9, sec)
			_slash(image, ox, oy, 100, 216, 200, 110, 2.5, white)
			_vgrad(image, ox, oy, 168, 152, 88, 30, prim.lightened(0.12), prim.darkened(0.15))
			_roundel(image, ox, oy, 212, 92, 26.0, sec, prim, number, white)
			_badge_text(image, ox, oy, 212, 160, sponsor, 2, white, Color(0.05, 0.05, 0.07, 0.55))
		"gt":
			_slash(image, ox, oy, 132, 208, 262, 118, 66, prim)
			_slash(image, ox, oy, 140, 208, 266, 128, 18, prim_l)
			_slash(image, ox, oy, 86, 208, 216, 118, 8, sec)
			_roundel(image, ox, oy, 46, 98, 24.0, white, prim, number, prim)
			_badge_text(image, ox, oy, 170, 162, sponsor, 2, white, Color(0.05, 0.05, 0.07, 0.55))
		_:
			# panda: black rocker panel and a white pinstripe.
			_vgrad(image, ox, oy, 0, 150, 256, 42, prim.lightened(0.10), prim)
			_rect(image, ox, oy, 0, 143, 256, 7, sec)
			_rect(image, ox, oy, 0, 192, 256, 2.5, prim.darkened(0.25))
			_roundel(image, ox, oy, 204, 92, 25.0, white, prim, number, dark)
			_text(image, ox, oy, 96, 159, sponsor, 2, white)


static func _livery_rear(image: Image, ox: int, oy: int, spec: Dictionary, index: int) -> void:
	var liv: Dictionary = spec.livery
	var prim: Color = liv.primary
	var sec: Color = liv.secondary
	_vgrad(image, ox, oy, 28, 150, 200, 12, prim.lightened(0.16), prim.darkened(0.20))
	_rect(image, ox, oy, 28, 163, 200, 3.5, sec)
	var white := Color(0.96, 0.96, 0.97, 1.0)
	_badge_text(image, ox, oy, 128, 44, String(liv.sponsor), 2, sec, Color(0.05, 0.05, 0.07, 0.82))
	_roundel(image, ox, oy, 42, 56, 20.0, white, prim, String(liv.number), Color(0.07, 0.07, 0.09, 1.0))


# ------------------------------------------------------------- car faces -----

static func _draw_front(image: Image, ox: int, oy: int, spec: Dictionary, index: int) -> void:
	var dark := Color(0.055, 0.055, 0.065, 1.0)
	var trim := Color(0.20, 0.21, 0.24, 1.0)
	var chrome := Color(0.74, 0.76, 0.80, 1.0)

	# Carbon front splitter with a glossy lip.
	_carbon(image, ox, oy, 0, 242, 256, 10)
	_vgrad(image, ox, oy, 0, 242, 256, 1.6, Color(0.46, 0.47, 0.50, 1.0), Color(0.24, 0.25, 0.28, 1.0))
	_rect(image, ox, oy, 0, 252, 256, 4, Color(0.045, 0.045, 0.05, 1.0))

	# Wrap: hood stripes, splitter lip, nose badge and bumper number.
	_livery_front(image, ox, oy, spec, index)

	# Lower bumper intakes (the bumper itself stays body colour).
	match String(spec.bumper):
		"splitter":
			_intake(image, ox, oy, 10, 196, 76, 32)
			_intake(image, ox, oy, 170, 196, 76, 32)
			_intake(image, ox, oy, 100, 198, 56, 30)
		"curved":
			_intake(image, ox, oy, 30, 200, 92, 28)
			_intake(image, ox, oy, 134, 200, 92, 28)
		"wide":
			_intake(image, ox, oy, 14, 194, 82, 38)
			_intake(image, ox, oy, 160, 194, 82, 38)
			_intake(image, ox, oy, 102, 202, 52, 28)
		"fog":
			_intake(image, ox, oy, 28, 198, 200, 26)
			_lamp_round(image, ox, oy, 48, 211, 10, trim, Color(1.0, 0.96, 0.82), Color(0.82, 0.76, 0.56), Color(1.0, 0.92, 0.62), 0.30)
			_lamp_round(image, ox, oy, 208, 211, 10, trim, Color(1.0, 0.96, 0.82), Color(0.82, 0.76, 0.56), Color(1.0, 0.92, 0.62), 0.30)
		"intakes":
			_intake(image, ox, oy, 14, 196, 70, 40, 4)
			_intake(image, ox, oy, 172, 196, 70, 40, 4)
			_intake(image, ox, oy, 96, 200, 64, 30)
		"black":
			# Classic chrome bumper strip with a mesh slot.
			_stops(image, ox, oy, 0, 206, 256, 20, [
				[0.0, Color(0.30, 0.31, 0.34, 1.0)],
				[0.22, Color(0.50, 0.51, 0.55, 1.0)],
				[0.52, Color(0.20, 0.21, 0.23, 1.0)],
				[1.0, Color(0.08, 0.08, 0.09, 1.0)],
			], false)
			_rect(image, ox, oy, 0, 204, 256, 2, Color(0.62, 0.63, 0.67, 1.0))
			_intake(image, ox, oy, 84, 210, 88, 14)

	# Upper grille.
	match String(spec.grille):
		"wide":
			_intake(image, ox, oy, 72, 84, 112, 28)
			_vgrad(image, ox, oy, 74, 96, 108, 2.2, chrome, trim)
		"big":
			_intake(image, ox, oy, 52, 74, 152, 44)
			_circle(image, ox, oy, 128, 96, 9, chrome)
			_circle(image, ox, oy, 128, 96, 6, Color(0.12, 0.13, 0.16, 1.0))
		"narrow":
			_intake(image, ox, oy, 98, 90, 60, 18)
			_intake(image, ox, oy, 88, 204, 80, 30)
		"hex":
			_intake(image, ox, oy, 78, 82, 100, 30)
			_rect(image, ox, oy, 84, 90, 88, 1.6, Color(0.30, 0.31, 0.35, 1.0))
			_rect(image, ox, oy, 84, 104, 88, 1.6, Color(0.30, 0.31, 0.35, 1.0))
		"mid":
			_intake(image, ox, oy, 86, 86, 84, 24)
		"slats":
			_intake(image, ox, oy, 72, 88, 112, 24, 3)
		"none":
			# Bonnet crest on the Porsche-style nose.
			_circle(image, ox, oy, 128, 110, 11, Color(0.86, 0.72, 0.30, 1.0))
			_circle(image, ox, oy, 128, 110, 8, Color(0.14, 0.10, 0.07, 1.0))
			_circle(image, ox, oy, 128, 110, 5, Color(0.92, 0.80, 0.38, 1.0))

	# Headlights with glass lenses and a soft glow.
	match String(spec.head):
		"twin_round":
			for side in [0, 1]:
				var bx: float = 36.0 if side == 0 else 220.0
				var ox2: float = -30.0 if side == 0 else 30.0
				_lamp_round(image, ox, oy, bx, 108, 15, trim, Color(1.0, 0.98, 0.90), Color(0.76, 0.80, 0.86), Color(1.0, 0.96, 0.82), 0.20)
				_lamp_round(image, ox, oy, bx + ox2, 106, 10, trim, Color(1.0, 0.95, 0.80), Color(0.72, 0.76, 0.82), Color(1.0, 0.92, 0.72), 0.14)
		"slim_oval":
			_lamp_rect(image, ox, oy, 18, 99, 62, 14, Color(1.0, 0.99, 0.94), Color(0.66, 0.74, 0.84), Color(0.88, 0.94, 1.0), Color(1.0, 0.97, 0.86), 0.10)
			_lamp_rect(image, ox, oy, 176, 99, 62, 14, Color(1.0, 0.99, 0.94), Color(0.66, 0.74, 0.84), Color(0.88, 0.94, 1.0), Color(1.0, 0.97, 0.86), 0.10)
			_circle(image, ox, oy, 86, 110, 4, Color(1.0, 0.62, 0.18, 1.0))
			_circle(image, ox, oy, 170, 110, 4, Color(1.0, 0.62, 0.18, 1.0))
		"tri_bar":
			for side in [0, 1]:
				var base: float = 14.0 if side == 0 else 170.0
				_rect(image, ox, oy, base - 1.6, 92, 76, 30, Color(0.17, 0.18, 0.21, 1.0))
				for i in 3:
					var bx: float = base + float(i) * 20.0
					_glow(image, ox, oy, bx + 7, 107, 24, Color(0.90, 0.95, 1.0), 0.10)
					_stops(image, ox, oy, bx, 96, 14, 22, [
						[0.0, Color(1.0, 1.0, 1.0, 1.0)],
						[0.45, Color(0.86, 0.92, 1.0, 1.0)],
						[1.0, Color(0.46, 0.56, 0.72, 1.0)],
					], false)
					_rect(image, ox, oy, bx + 5, 96, 4, 22, Color(1.0, 1.0, 1.0, 1.0))
					_rect(image, ox, oy, bx, 112, 14, 6, Color(0.70, 0.78, 0.90, 0.85))
		"rect_clear":
			_lamp_rect(image, ox, oy, 20, 94, 52, 26, Color(1.0, 0.99, 0.95), Color(0.68, 0.76, 0.86), Color(0.90, 0.95, 1.0), Color(1.0, 0.97, 0.88), 0.10)
			_lamp_rect(image, ox, oy, 184, 94, 52, 26, Color(1.0, 0.99, 0.95), Color(0.68, 0.76, 0.86), Color(0.90, 0.95, 1.0), Color(1.0, 0.97, 0.88), 0.10)
			_vgrad(image, ox, oy, 20, 116, 8, 4, Color(1.0, 0.72, 0.25, 1.0), Color(0.86, 0.44, 0.10, 1.0))
			_vgrad(image, ox, oy, 228, 116, 8, 4, Color(1.0, 0.72, 0.25, 1.0), Color(0.86, 0.44, 0.10, 1.0))
		"quad_round":
			for side in [0, 1]:
				var bx: float = 34.0 if side == 0 else 222.0
				var ox2: float = -32.0 if side == 0 else 32.0
				_lamp_round(image, ox, oy, bx, 108, 13, trim, Color(1.0, 0.99, 0.94), Color(0.70, 0.78, 0.88), Color(0.96, 0.98, 1.0), 0.16)
				_lamp_round(image, ox, oy, bx + ox2, 108, 9, trim, Color(1.0, 0.97, 0.90), Color(0.68, 0.74, 0.84), Color(1.0, 0.95, 0.82), 0.10)
		"oval":
			for side in [0, 1]:
				var bx: float = 44.0 if side == 0 else 212.0
				_lamp_oval(image, ox, oy, bx, 103, 25, 16, trim, Color(1.0, 0.99, 0.94), Color(0.66, 0.74, 0.84), Color(1.0, 0.96, 0.84), 0.18)
				_circle(image, ox, oy, bx + (-8.0 if side == 0 else 8.0), 103, 6, Color(0.84, 0.90, 1.0, 1.0))
				_circle(image, ox, oy, bx + (17.0 if side == 0 else -17.0), 110, 3.5, Color(1.0, 0.62, 0.18, 1.0))
		"rect_popup":
			_lamp_rect(image, ox, oy, 16, 97, 62, 21, Color(1.0, 0.98, 0.88), Color(0.72, 0.76, 0.82), Color(1.0, 0.92, 0.72), Color(1.0, 0.95, 0.80), 0.10)
			_lamp_rect(image, ox, oy, 178, 97, 62, 21, Color(1.0, 0.98, 0.88), Color(0.72, 0.76, 0.82), Color(1.0, 0.92, 0.72), Color(1.0, 0.95, 0.80), 0.10)
			_vgrad(image, ox, oy, 78, 100, 5, 16, Color(1.0, 0.66, 0.20, 1.0), Color(0.84, 0.42, 0.08, 1.0))
			_vgrad(image, ox, oy, 173, 100, 5, 16, Color(1.0, 0.66, 0.20, 1.0), Color(0.84, 0.42, 0.08, 1.0))

	# Hood vents and scoops, with a gloss lip and mesh.
	match String(spec.vent):
		"hood":
			_intake(image, ox, oy, 84, 26, 14, 34)
			_intake(image, ox, oy, 158, 26, 14, 34)
		"scoop":
			_rect(image, ox, oy, 96, 16, 64, 34, trim)
			_gloss(image, ox, oy, 96, 16, 64, 8, trim, 0.8)
			_intake(image, ox, oy, 102, 26, 52, 18)
		"side_vent":
			_intake(image, ox, oy, 58, 140, 18, 28)
			_intake(image, ox, oy, 180, 140, 18, 28)
		"front_fender":
			_intake(image, ox, oy, 14, 144, 16, 12, 1)
			_intake(image, ox, oy, 226, 144, 16, 12, 1)


static func _draw_rear(image: Image, ox: int, oy: int, spec: Dictionary, index: int) -> void:
	var trim := Color(0.20, 0.21, 0.24, 1.0)
	var dark := Color(0.06, 0.06, 0.07, 1.0)
	var red := Color(0.86, 0.08, 0.06, 1.0)
	var red_core := Color(1.0, 0.36, 0.22, 1.0)
	var red_edge := Color(0.50, 0.02, 0.02, 1.0)
	var amber := Color(1.0, 0.58, 0.14, 1.0)
	var white := Color(0.95, 0.96, 0.97, 1.0)

	# Carbon rear diffuser with fins and a gloss lip.
	_carbon(image, ox, oy, 0, 226, 256, 26)
	_vgrad(image, ox, oy, 0, 226, 256, 1.6, Color(0.46, 0.47, 0.50, 1.0), Color(0.22, 0.23, 0.26, 1.0))
	for fx in [34.0, 62.0, 94.0, 128.0, 162.0, 194.0, 222.0]:
		_stops(image, ox, oy, fx, 228, 5, 20, [
			[0.0, Color(0.30, 0.31, 0.34, 1.0)],
			[0.3, Color(0.22, 0.23, 0.26, 1.0)],
			[1.0, Color(0.07, 0.07, 0.08, 1.0)],
		], false)
	_rect(image, ox, oy, 0, 250, 256, 6, Color(0.045, 0.045, 0.05, 1.0))

	# Lower bumper vents, exhaust tips and number plate.
	_intake(image, ox, oy, 26, 206, 54, 16)
	_intake(image, ox, oy, 176, 206, 54, 16)
	_exhaust(image, ox, oy, 74, 238, 8)
	_exhaust(image, ox, oy, 182, 238, 8)
	_rect(image, ox, oy, 97, 170, 62, 25, Color(0.10, 0.10, 0.12, 1.0))
	_stops(image, ox, oy, 99, 172, 58, 21, [[0.0, Color(0.97, 0.97, 0.95, 1.0)], [1.0, Color(0.80, 0.81, 0.83, 1.0)]], false)
	var plate_num: String = String(spec.livery.number)
	_text(image, ox, oy, 128 - _text_width(plate_num, 2) / 2, 176, plate_num, 2, Color(0.10, 0.10, 0.12, 1.0))
	_streak(image, ox, oy, 99, 172, 58, 21, 0.16)

	# Tail lights with red lenses and a soft glow.
	match String(spec.tail):
		"quad_round":
			for side in [0, 1]:
				var bx: float = 34.0 if side == 0 else 222.0
				var ox2: float = -32.0 if side == 0 else 32.0
				_lamp_round(image, ox, oy, bx, 114, 12.5, trim, red_core, red_edge, Color(1.0, 0.16, 0.08), 0.26)
				_lamp_round(image, ox, oy, bx + ox2, 114, 9.0, trim, red_core, red_edge, Color(1.0, 0.16, 0.08), 0.16)
				_circle(image, ox, oy, bx, 114, 4.0, Color(1.0, 0.62, 0.45, 1.0))
				_circle(image, ox, oy, bx + ox2, 114, 3.0, Color(1.0, 0.62, 0.45, 1.0))
		"dual_round":
			_lamp_round(image, ox, oy, 54, 114, 20.0, trim, red_core, red_edge, Color(1.0, 0.16, 0.08), 0.28)
			_lamp_round(image, ox, oy, 202, 114, 20.0, trim, red_core, red_edge, Color(1.0, 0.16, 0.08), 0.28)
			_circle(image, ox, oy, 54, 114, 7.0, Color(1.0, 0.66, 0.50, 1.0))
			_circle(image, ox, oy, 202, 114, 7.0, Color(1.0, 0.66, 0.50, 1.0))
			_lamp_round(image, ox, oy, 88, 112, 5.0, trim, amber, amber.darkened(0.35), Color(1.0, 0.55, 0.15), 0.10)
			_lamp_round(image, ox, oy, 168, 112, 5.0, trim, amber, amber.darkened(0.35), Color(1.0, 0.55, 0.15), 0.10)
		"triple_vertical":
			for side in [0, 1]:
				var base: float = 14.0 if side == 0 else 166.0
				_rect(image, ox, oy, base - 2.0, 86, 78, 62, Color(0.14, 0.15, 0.17, 1.0))
				for i in 3:
					var bx: float = base + float(i) * 20.0
					_glow(image, ox, oy, bx + 7, 114, 26, Color(1.0, 0.18, 0.08), 0.12)
					_tail_bar(image, ox, oy, bx, 90, 15, 54)
		"rect_red":
			_tail_bar(image, ox, oy, 18, 96, 46, 26)
			_tail_bar(image, ox, oy, 192, 96, 46, 26)
			# Clear reverse-light strips at the inner ends.
			_gloss(image, ox, oy, 64, 98, 16, 22, Color(0.88, 0.90, 0.92, 1.0), 0.7)
			_gloss(image, ox, oy, 176, 98, 16, 22, Color(0.88, 0.90, 0.92, 1.0), 0.7)
			_streak(image, ox, oy, 64, 98, 16, 22, 0.20)
			_streak(image, ox, oy, 176, 98, 16, 22, 0.20)
		"round_quad":
			for side in [0, 1]:
				var bx: float = 36.0 if side == 0 else 220.0
				var ox2: float = -32.0 if side == 0 else 32.0
				_lamp_round(image, ox, oy, bx, 114, 11.0, trim, red_core, red_edge, Color(1.0, 0.16, 0.08), 0.22)
				_lamp_round(image, ox, oy, bx + ox2, 114, 8.0, trim, red_core, red_edge, Color(1.0, 0.16, 0.08), 0.14)
		"light_bar":
			_glow(image, ox, oy, 56, 111, 46, Color(1.0, 0.16, 0.08), 0.16)
			_glow(image, ox, oy, 200, 111, 46, Color(1.0, 0.16, 0.08), 0.16)
			_rect(image, ox, oy, 11, 96, 234, 30, Color(0.15, 0.16, 0.19, 1.0))
			_stops(image, ox, oy, 14, 100, 228, 22, [
				[0.00, Color(1.0, 0.40, 0.24, 1.0)],
				[0.14, Color(0.95, 0.10, 0.07, 1.0)],
				[0.30, Color(0.62, 0.04, 0.03, 1.0)],
				[0.42, Color(0.26, 0.03, 0.03, 1.0)],
				[0.50, Color(0.36, 0.04, 0.04, 1.0)],
				[0.58, Color(0.26, 0.03, 0.03, 1.0)],
				[0.70, Color(0.62, 0.04, 0.03, 1.0)],
				[0.86, Color(0.95, 0.10, 0.07, 1.0)],
				[1.00, Color(1.0, 0.40, 0.24, 1.0)],
			], true)
			_rect(image, ox, oy, 18, 104, 34, 3.0, Color(1.0, 0.68, 0.54, 0.9))
			_rect(image, ox, oy, 204, 104, 34, 3.0, Color(1.0, 0.68, 0.54, 0.9))
			_stops(image, ox, oy, 58, 108, 16, 8, [[0.0, amber.lightened(0.2)], [1.0, amber.darkened(0.25)]], false)
			_stops(image, ox, oy, 182, 108, 16, 8, [[0.0, amber.lightened(0.2)], [1.0, amber.darkened(0.25)]], false)
			_streak(image, ox, oy, 14, 100, 228, 22, 0.12)
		"rect_split":
			_glow(image, ox, oy, 40, 118, 34, Color(1.0, 0.16, 0.08), 0.14)
			_glow(image, ox, oy, 216, 118, 34, Color(1.0, 0.16, 0.08), 0.14)
			_tail_bar(image, ox, oy, 18, 104, 42, 26)
			_tail_bar(image, ox, oy, 196, 104, 42, 26)
			_stops(image, ox, oy, 61, 107, 24, 20, [[0.0, amber.lightened(0.25)], [1.0, amber.darkened(0.30)]], false)
			_stops(image, ox, oy, 171, 107, 24, 20, [[0.0, amber.lightened(0.25)], [1.0, amber.darkened(0.30)]], false)
			_streak(image, ox, oy, 61, 107, 24, 20, 0.16)
			_streak(image, ox, oy, 171, 107, 24, 20, 0.16)

	# Trunk wrap: accent strip, sponsor badge and number roundel.
	_livery_rear(image, ox, oy, spec, index)


static func _draw_side(image: Image, ox: int, oy: int, spec: Dictionary, index: int) -> void:
	var dark := Color(0.06, 0.06, 0.07, 1.0)
	var trim := Color(0.22, 0.23, 0.26, 1.0)

	# Carbon side skirt with a glossy lip, sitting on body-colour doors.
	_carbon(image, ox, oy, 0, 212, 256, 16)
	_vgrad(image, ox, oy, 0, 212, 256, 1.6, Color(0.46, 0.47, 0.50, 1.0), Color(0.24, 0.25, 0.28, 1.0))
	_rect(image, ox, oy, 0, 228, 256, 5, Color(0.05, 0.05, 0.06, 1.0))

	# Door shut lines: dark gap with a thin highlight beside it.
	for sx in [92.0, 164.0]:
		_vgrad(image, ox, oy, sx, 56, 2.0, 148, Color(0.07, 0.07, 0.09, 0.90), Color(0.07, 0.07, 0.09, 0.75))
		_vgrad(image, ox, oy, sx + 2.0, 56, 1.2, 148, Color(1.0, 1.0, 1.0, 0.16), Color(1.0, 1.0, 1.0, 0.06))

	# Door handles: small polished metal bars.
	for hx in [104.0, 140.0]:
		_stops(image, ox, oy, hx, 118, 22, 9, [
			[0.0, Color(0.34, 0.35, 0.38, 1.0)],
			[0.30, Color(0.78, 0.80, 0.84, 1.0)],
			[0.60, Color(0.52, 0.54, 0.58, 1.0)],
			[1.0, Color(0.20, 0.21, 0.24, 1.0)],
		], false)
		_rect(image, ox, oy, hx + 1.0, 121, 20, 1.4, Color(0.10, 0.10, 0.12, 1.0))

	# Side vents and intakes.
	match String(spec.vent):
		"side_intake":
			# Large intake in front of the rear wheel, with slats and a gloss lip.
			_intake(image, ox, oy, 184, 108, 50, 66, 4)
			_vgrad(image, ox, oy, 182, 106, 3.0, 70, Color(0.46, 0.47, 0.50, 1.0), Color(0.22, 0.23, 0.26, 1.0))
		"front_fender":
			_intake(image, ox, oy, 26, 132, 36, 18, 2)
		"side_vent":
			_intake(image, ox, oy, 180, 102, 22, 78, 4)
			_rect(image, ox, oy, 176, 100, 2.0, 82, Color(0.26, 0.27, 0.30, 1.0))
		"door_trim":
			_gloss(image, ox, oy, 8, 132, 240, 12, Color(0.10, 0.10, 0.11, 1.0), 0.6)
			_gloss(image, ox, oy, 120, 132, 24, 12, trim, 0.7)
			_rect(image, ox, oy, 10, 136, 236, 1.4, Color(0.36, 0.37, 0.40, 1.0))
		"hood":
			_intake(image, ox, oy, 18, 150, 34, 22)
			_intake(image, ox, oy, 210, 150, 34, 22)
		"scoop":
			_intake(image, ox, oy, 10, 144, 42, 28, 2)
			_rect(image, ox, oy, 8, 142, 3.0, 32, Color(0.30, 0.31, 0.34, 1.0))

	# Wrap on top of the body colour.
	_livery_side(image, ox, oy, spec, index)

	# Mirror cap near the A-pillar, drawn last so it sits over the wrap.
	_gloss(image, ox, oy, 66, 68, 20, 12, trim, 0.9)
	_rect(image, ox, oy, 68, 74, 16, 1.6, Color(0.06, 0.06, 0.08, 1.0))


# ------------------------------------------------------------- alloy rim -----

## Alloy wheel face in greyscale so the garage rim colour still tints it.
## Includes multi-spoke alloy, polished lip, brake disc with drilled holes and
## a bright brake caliper seen behind the spokes.
static func _draw_rim(image: Image, ox: int, oy: int, size_px: int, spec: Dictionary) -> void:
	var centre: float = float(size_px) * 0.5
	var radius: float = float(size_px) * 0.47
	var spokes: float = float(int(spec.get("spokes", 5)))
	var twist: bool = bool(spec.get("twist", false))
	var sector: float = TAU / spokes
	var feather: float = maxf(sector * 0.022, 0.0001)
	for py in size_px:
		var dy: float = float(py) + 0.5 - centre
		for px in size_px:
			var dx: float = float(px) + 0.5 - centre
			var r: float = sqrt(dx * dx + dy * dy)
			if r > radius + 1.5:
				continue
			var rn: float = r / radius
			var dxn: float = dx / radius
			var dyn: float = dy / radius
			var ang: float = atan2(dy, dx) + PI
			var sheen: float = 0.5 + 0.5 * cos(ang - 2.2)
			var col := Color(0.035, 0.035, 0.04, 1.0)

			if rn > 0.94:
				# Tyre sidewall just outside the rim.
				var tv: float = 0.045 + 0.045 * sheen
				col = Color(tv, tv, tv * 1.06)
			elif rn > 0.86:
				# Polished rim lip.
				var lv: float = 0.58 + 0.38 * sheen
				col = Color(lv, lv, minf(lv * 1.03, 1.0))
			else:
				if rn > 0.24:
					# Brake disc with brushed rings and drilled holes.
					var dv: float = 0.40 + 0.07 * sin(rn * 130.0) + 0.08 * sheen
					var hole := false
					var seg: float = TAU / 16.0
					var a1: float = fmod(ang, seg) - seg * 0.5
					if absf(a1) * 0.42 < 0.020 and absf(rn - 0.42) < 0.018:
						hole = true
					var a2: float = fmod(ang + seg * 0.5, seg) - seg * 0.5
					if absf(a2) * 0.54 < 0.020 and absf(rn - 0.54) < 0.018:
						hole = true
					if hole:
						dv *= 0.22
					col = Color(dv, dv, minf(dv * 1.02, 1.0))
					# Bright brake caliper over the disc edge.
					var ca: float = fmod(ang + 2.35, TAU)
					if ca > 2.55 and ca < 3.65 and rn > 0.44 and rn < 0.66:
						var cv: float = 0.80 + 0.20 * sheen
						col = Color(cv, cv, cv)
				elif rn <= 0.235:
					# Hub and centre cap.
					var hv: float = 0.44 + 0.26 * sheen
					col = Color(hv, hv, minf(hv * 1.03, 1.0))
					if rn < 0.145:
						var capv: float = 0.16 + 0.10 * sheen
						col = Color(capv, capv, capv * 1.06)
					# Five lug nuts around the cap.
					for lug in 5:
						var la: float = TAU * float(lug) / 5.0 + 0.3
						var lx: float = cos(la) * 0.19
						var ly: float = sin(la) * 0.19
						var ld: float = sqrt((dxn - lx) * (dxn - lx) + (dyn - ly) * (dyn - ly))
						if ld < 0.034:
							col = Color(0.10, 0.10, 0.11)

				# Alloy spokes sit on top of the brake disc and barrel.
				var ang2: float = ang + (rn * 1.9 if twist else 0.0)
				var within: float = fmod(ang2, sector)
				var halfw: float = sector * (0.26 - 0.09 * rn)
				var offset: float = absf(within - sector * 0.5)
				if rn > 0.18 and rn < 0.865 and offset < halfw + feather:
					var edge: float = clampf((halfw - offset) / feather, 0.0, 1.0)
					var sv: float = 0.52 + 0.44 * sheen
					if offset > halfw * 0.78:
						sv *= 0.56
					elif offset < halfw * 0.15:
						sv = minf(sv * 1.15, 1.0)
					sv = clampf(sv, 0.0, 1.0)
					col = col.lerp(Color(sv, sv, minf(sv * 1.03, 1.0)), edge)

			if r > radius - 1.0:
				var ea: float = clampf(radius + 0.5 - r, 0.0, 1.0)
				_px(image, ox + px, oy + py, col, ea)
			else:
				image.set_pixel(ox + px, oy + py, col)
