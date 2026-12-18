extends RefCounted
## Small textures, built in code at startup. No image files in the project.
##
## Every texture is 64 or 128 pixels wide and made once, so the memory cost stays
## tiny in Godot Compatibility mode. The road, kerbs and ground use them with
## UVs that repeat, so a small image covers a large area.

static var _cache: Dictionary = {}


## Dark asphalt grain for the road and the lot floor.
static func asphalt() -> ImageTexture:
	if _cache.has("asphalt"):
		return _cache["asphalt"]
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9911
	for y in size:
		for x in size:
			var value := rng.randf_range(0.70, 0.98)
			# A few lighter stones stop the surface looking like flat noise.
			if rng.randf() < 0.012:
				value = 1.30
			image.set_pixel(x, y, Color(value, value, value))
	_cache["asphalt"] = _finish(image)
	return _cache["asphalt"]


## Pale concrete with faint stains, for kerbs, walls and the arena floor.
static func concrete() -> ImageTexture:
	if _cache.has("concrete"):
		return _cache["concrete"]
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	for y in size:
		for x in size:
			var value := rng.randf_range(0.86, 1.0)
			image.set_pixel(x, y, Color(value, value, value))
	# A few darker stains and panel seams.
	for i in 10:
		var sx := rng.randi_range(0, size - 1)
		var sy := rng.randi_range(0, size - 1)
		var radius := rng.randi_range(3, 9)
		for y in range(maxi(sy - radius, 0), mini(sy + radius, size)):
			for x in range(maxi(sx - radius, 0), mini(sx + radius, size)):
				var distance := Vector2(x - sx, y - sy).length()
				if distance < radius:
					var current := image.get_pixel(x, y)
					var shade := 1.0 - 0.10 * (1.0 - distance / radius)
					image.set_pixel(x, y, current * shade)
	_cache["concrete"] = _finish(image)
	return _cache["concrete"]


## Flat arena paint: concrete with a cold blue tint, so the stunt pad reads as a
## different surface from the lot.
static func arena() -> ImageTexture:
	if _cache.has("arena"):
		return _cache["arena"]
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	for y in size:
		for x in size:
			var value := rng.randf_range(0.78, 0.94)
			image.set_pixel(x, y, Color(value * 0.82, value * 0.90, value))
	_cache["arena"] = _finish(image)
	return _cache["arena"]


## Red and white kerb blocks. The stripe mesh repeats this along the road, so the
## kerb looks painted in short blocks without extra geometry.
static func kerb() -> ImageTexture:
	if _cache.has("kerb"):
		return _cache["kerb"]
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 314
	for y in size:
		for x in size:
			# u runs across the kerb, so the red band follows the road edge. That
			# stays visible from far away, where short blocks would blur out.
			var value := rng.randf_range(0.88, 1.0)
			# Red band in the middle of the kerb, white on both edges, so the colour
			# shows whichever side of the road the kerb is on.
			if x >= size * 0.24 and x < size * 0.76:
				image.set_pixel(x, y, Color(value * 0.55, value * 0.07, value * 0.06))
			else:
				image.set_pixel(x, y, Color(value * 0.90, value * 0.90, value * 0.88))
	_cache["kerb"] = _finish(image)
	return _cache["kerb"]


## Car body shading: a light roof and hood, a darker sill, and a thin trim line.
## It is grey, so the paint colour of each car still shows through when it is
## used as an albedo texture.
static func car_panels() -> ImageTexture:
	if _cache.has("panels"):
		return _cache["panels"]
	var width := 64
	var height := 128
	var image := Image.create(width, height, false, Image.FORMAT_RGB8)
	# stops: [height fraction, shade]
	var stops: Array = [
		[0.00, 0.84],
		[0.06, 1.00],
		[0.30, 1.00],
		[0.52, 0.94],
		[0.55, 0.72],
		[0.58, 0.96],
		[0.78, 0.93],
		[0.82, 0.62],
		[1.00, 0.58],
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
		for x in width:
			image.set_pixel(x, y, Color(shade, shade, shade))
	_cache["panels"] = _finish(image)
	return _cache["panels"]


## Car glass: dark tint with a soft diagonal sky reflection and a dark frame.
static func car_glass() -> ImageTexture:
	if _cache.has("glass"):
		return _cache["glass"]
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var t := float(x + y) / float(size * 2)
			var shade := 0.42 + 0.20 * t
			var band := absf(t - 0.38)
			if band < 0.10:
				shade += 0.36 * (1.0 - band / 0.10)
			if x < 3 or y < 3 or x >= size - 3 or y >= size - 3:
				shade = 0.16
			image.set_pixel(x, y, Color(shade * 0.78, shade * 0.90, shade))
	_cache["glass"] = _finish(image)
	return _cache["glass"]


## Curtain-wall facade: wide glass panes with thin mullions, for tall towers.
static func facade_glass() -> ImageTexture:
	if _cache.has("facade_glass"):
		return _cache["facade_glass"]
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	image.fill(Color(0.72, 0.76, 0.82))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4412
	var cell := size / 4
	for row in 4:
		for col in 4:
			var x := col * cell + 2
			var y := row * cell + 2
			var w := cell - 4
			var h := cell - 4
			var tint := Color(0.34, 0.46, 0.62).lerp(Color(0.52, 0.64, 0.78), rng.randf())
			image.fill_rect(Rect2i(x, y, w, h), tint)
			image.fill_rect(Rect2i(x, y, w, maxi(h / 5, 1)), tint.lightened(0.22))
	_cache["facade_glass"] = _finish(image)
	return _cache["facade_glass"]


## Grey gravel roof with tar seams, for building roof caps.
static func building_roof() -> ImageTexture:
	if _cache.has("roof"):
		return _cache["roof"]
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8821
	for y in size:
		for x in size:
			var value := rng.randf_range(0.66, 0.90)
			if x % 16 == 0 or y % 16 == 0:
				value *= 0.72
			image.set_pixel(x, y, Color(value, value, value * 1.04))
	_cache["roof"] = _finish(image)
	return _cache["roof"]


## Soft smoke puff: white with a round alpha falloff, so drift smoke is a soft
## cloud instead of a square card.
static func smoke() -> ImageTexture:
	if _cache.has("smoke"):
		return _cache["smoke"]
	var size := 64
	var centre := Vector2(size * 0.5, size * 0.5)
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var distance := Vector2(x + 0.5, y + 0.5).distance_to(centre) / (size * 0.5)
			var alpha := clampf(1.0 - distance, 0.0, 1.0)
			alpha = alpha * alpha * (3.0 - 2.0 * alpha)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha * 0.9))
	_cache["smoke"] = _finish(image)
	return _cache["smoke"]


## Tyre tread: dark rubber with grooves across the tread.
static func tyre() -> ImageTexture:
	if _cache.has("tyre"):
		return _cache["tyre"]
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var value := 0.85
			if (x / 8) % 2 == 0:
				value = 0.55
			image.set_pixel(x, y, Color(value, value, value))
	_cache["tyre"] = _finish(image)
	return _cache["tyre"]


## Light rim with five spokes. Cylinder caps use a round UV map, so the disc
## shows spokes on both sides of the wheel.
static func rim() -> ImageTexture:
	if _cache.has("rim"):
		return _cache["rim"]
	var size := 64
	var center := Vector2(size * 0.5, size * 0.5)
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var offset := Vector2(x + 0.5, y + 0.5) - center
			var radius := offset.length()
			var colour := Color(0.16, 0.17, 0.19)
			if radius < 30.0:
				var angle := offset.angle() + PI
				var spoke := fmod(angle, TAU / 5.0) < (TAU / 5.0) * 0.42
				if radius < 7.0:
					colour = Color(0.92, 0.93, 0.95)      # hub
				elif spoke or radius > 25.0:
					colour = Color(0.82, 0.84, 0.88)      # spokes and lip
			image.set_pixel(x, y, colour)
	_cache["rim"] = _finish(image)
	return _cache["rim"]


## ------------------------------------------------------------------ city --
## Facade textures come in pairs: the lit day texture and a matching emission
## texture (bright windows on black) for the night glow. Both are 64 x 64 and
## share one grid, so they line up when the night glow fades in.

## 4 x 4 rectangular windows on a plain wall, for concrete apartments.
static func facade_concrete() -> ImageTexture:
	if _cache.has("facade_concrete"):
		return _cache["facade_concrete"]
	var image := Image.create(64, 64, false, Image.FORMAT_RGB8)
	image.fill(Color(0.86, 0.87, 0.89))
	var rng := RandomNumberGenerator.new()
	rng.seed = 6101
	for row in 4:
		for col in 4:
			var x := col * 16 + 3
			var y := row * 16 + 4
			image.fill_rect(Rect2i(x, y, 10, 9), Color(0.26, 0.34, 0.46))
			image.fill_rect(Rect2i(x, y, 10, 2), Color(0.44, 0.55, 0.68))
			# Thin sill under each window.
			image.fill_rect(Rect2i(x - 1, y + 9, 12, 1), Color(0.66, 0.67, 0.70))
			if rng.randf() < 0.25:
				image.fill_rect(Rect2i(x + 2, y + 2, 2, 9), Color(0.60, 0.66, 0.74))
	_cache["facade_concrete"] = _finish(image)
	return _cache["facade_concrete"]


## Brick courses with mortar lines, plus 4 x 4 sash windows.
static func facade_brick() -> ImageTexture:
	if _cache.has("facade_brick"):
		return _cache["facade_brick"]
	var image := Image.create(64, 64, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6202
	for y in 64:
		for x in 64:
			var shade := rng.randf_range(0.88, 1.0)
			if y % 4 == 0:
				shade = 0.70
			elif (x + (y / 4) * 4) % 8 == 0:
				shade = 0.76
			image.set_pixel(x, y, Color(shade, shade * 0.95, shade * 0.92))
	for row in 4:
		for col in 4:
			var x := col * 16 + 4
			var y := row * 16 + 3
			image.fill_rect(Rect2i(x - 1, y - 1, 10, 12), Color(0.62, 0.58, 0.54))
			image.fill_rect(Rect2i(x, y, 8, 10), Color(0.24, 0.32, 0.44))
			image.fill_rect(Rect2i(x, y, 8, 3), Color(0.42, 0.52, 0.66))
			image.fill_rect(Rect2i(x + 3, y, 2, 10), Color(0.55, 0.54, 0.52))
	_cache["facade_brick"] = _finish(image)
	return _cache["facade_brick"]


## Shop front glass with an awning band and a sign strip, for ground floors.
static func facade_storefront() -> ImageTexture:
	if _cache.has("facade_storefront"):
		return _cache["facade_storefront"]
	var image := Image.create(64, 64, false, Image.FORMAT_RGB8)
	image.fill(Color(0.82, 0.83, 0.86))
	# Sign band.
	image.fill_rect(Rect2i(0, 0, 64, 9), Color(0.92, 0.92, 0.94))
	image.fill_rect(Rect2i(6, 2, 26, 5), Color(0.75, 0.30, 0.25))
	image.fill_rect(Rect2i(38, 2, 20, 5), Color(0.25, 0.45, 0.70))
	# Awning stripes.
	for x in 64:
		var awning := Color(0.92, 0.90, 0.86) if (x / 6) % 2 == 0 else Color(0.42, 0.46, 0.52)
		image.fill_rect(Rect2i(x, 10, 1, 7), awning)
	# Two big shop windows and a door.
	image.fill_rect(Rect2i(3, 20, 26, 32), Color(0.28, 0.40, 0.52))
	image.fill_rect(Rect2i(3, 20, 26, 8), Color(0.50, 0.64, 0.78))
	image.fill_rect(Rect2i(38, 20, 23, 32), Color(0.30, 0.42, 0.54))
	image.fill_rect(Rect2i(38, 20, 23, 8), Color(0.52, 0.66, 0.80))
	image.fill_rect(Rect2i(31, 20, 5, 38), Color(0.18, 0.20, 0.24))
	image.fill_rect(Rect2i(0, 54, 64, 10), Color(0.55, 0.56, 0.58))
	_cache["facade_storefront"] = _finish(image)
	return _cache["facade_storefront"]


## Emission mask for a facade kind: warm lit windows on black.
static func window_emission(kind: String) -> ImageTexture:
	var key := "emit_" + kind
	if _cache.has(key):
		return _cache[key]
	var image := Image.create(64, 64, false, Image.FORMAT_RGB8)
	image.fill(Color(0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7000 + kind.length() * 37
	if kind == "storefront":
		# Warm shop windows on the ground floor only.
		var warm := Color(1.0, 0.86, 0.60)
		image.fill_rect(Rect2i(4, 21, 24, 30), warm)
		image.fill_rect(Rect2i(39, 21, 21, 30), warm.darkened(0.15))
		image.fill_rect(Rect2i(11, 30, 8, 14), Color(0.35, 0.25, 0.15))
		_cache[key] = _finish(image)
		return _cache[key]
	var rects: Array = []
	if kind == "glass":
		for row in 4:
			for col in 4:
				rects.append(Rect2i(col * 16 + 2, row * 16 + 2, 12, 12))
	elif kind == "brick":
		for row in 4:
			for col in 4:
				rects.append(Rect2i(col * 16 + 4, row * 16 + 3, 8, 10))
	else:
		for row in 4:
			for col in 4:
				rects.append(Rect2i(col * 16 + 3, row * 16 + 4, 10, 9))
	for rect in rects:
		var lit := rng.randf() < 0.72
		if lit:
			var warm := Color(1.0, 0.80, 0.50).lerp(Color(1.0, 0.92, 0.70), rng.randf())
			image.fill_rect(rect, warm)
			if rng.randf() < 0.4:
				image.fill_rect(Rect2i(rect.position.x, rect.position.y, rect.size.x, 3), warm.lightened(0.2))
		else:
			image.fill_rect(rect, Color(0.06, 0.05, 0.04))
	_cache[key] = _finish(image)
	return _cache[key]


## Ramp deck: dark grip surface with bright painted chevrons pointing uphill
## and pale edge borders. Tinted per ramp so each ramp keeps its own colour.
static func ramp_deck(colour: Color) -> ImageTexture:
	var key := "ramp_%s" % colour.to_html(false)
	if _cache.has(key):
		return _cache[key]
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9317
	var accent := colour.lightened(0.55).lerp(Color(1.0, 1.0, 0.94), 0.55)
	for y in size:
		for x in size:
			var grain := rng.randf_range(0.84, 1.0)
			var base := Color(0.28, 0.29, 0.32) * grain
			var chevron := false
			for band in 2:
				var cy := 8.0 + band * 32.0
				var line := cy + absf(float(x) - 32.0) * 0.55
				if absf(float(y) - line) < 4.6:
					chevron = true
			if chevron:
				base = accent * grain
			if x < 3 or x >= size - 3:
				base = Color(0.90, 0.90, 0.88) * grain
			image.set_pixel(x, y, base)
	_cache[key] = _finish(image)
	return _cache[key]


## Soft round glow for street light halos.
static func street_glow() -> ImageTexture:
	if _cache.has("street_glow"):
		return _cache["street_glow"]
	var size := 64
	var centre := Vector2(size * 0.5, size * 0.5)
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(centre) / (size * 0.5)
			var alpha := clampf(1.0 - d, 0.0, 1.0)
			alpha = alpha * alpha * alpha
			image.set_pixel(x, y, Color(1.0, 0.86, 0.58, alpha))
	_cache["street_glow"] = _finish(image)
	return _cache["street_glow"]


## Helipad disc: dark pad, yellow ring and a white H on a transparent square.
static func helipad() -> ImageTexture:
	if _cache.has("helipad"):
		return _cache["helipad"]
	var size := 128
	var centre := Vector2(size * 0.5, size * 0.5)
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var offset := Vector2(x + 0.5, y + 0.5) - centre
			var d := offset.length()
			var col := Color(0, 0, 0, 0)
			if d < 60.0:
				col = Color(0.16, 0.17, 0.19, 1.0)
				if d > 54.0 and d <= 59.0:
					col = Color(0.95, 0.80, 0.18, 1.0)
				# H bars and crossbar.
				var hx := absf(offset.x)
				var hy := absf(offset.y)
				if hx > 11.0 and hx < 18.0 and hy < 24.0:
					col = Color(0.92, 0.93, 0.95, 1.0)
				if hy < 4.0 and hx < 18.0:
					col = Color(0.92, 0.93, 0.95, 1.0)
			image.set_pixel(x, y, col)
	_cache["helipad"] = _finish(image)
	return _cache["helipad"]


## ----------------------------------------------------------- car themes --
## One 512 x 512 RGBA atlas per garage car, in four 256 x 256 quadrants:
##   top-left = front, top-right = rear, bottom-left = side, bottom-right = rim.
## The decals use alpha where the garage paint must show through, so paint
## only changes body colour. Lamps, grilles, glass and rims stay as drawn.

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


static func car_atlas(index: int) -> ImageTexture:
	var key := "car_atlas_%d" % index
	if _cache.has(key):
		return _cache[key]
	var image := Image.create(512, 512, false, Image.FORMAT_RGBA8)
	_draw_car_front(image, index)
	_draw_car_rear(image, index)
	_draw_car_side(image, index)
	_draw_car_rim_quadrant(image, index)
	_cache[key] = _finish(image)
	return _cache[key]


static func car_rim(index: int) -> ImageTexture:
	var key := "car_rim_%d" % index
	if _cache.has(key):
		return _cache[key]
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var centre := Vector2(size * 0.5, size * 0.5)
	var spec := _car_spec(index)
	var spokes: int = int(spec.spokes)
	var twist: bool = bool(spec.twist)
	for y in size:
		for x in size:
			var offset := Vector2(x + 0.5, y + 0.5) - centre
			var radius := offset.length()
			var col := Color(0.08, 0.08, 0.09)
			if radius < 30.0:
				var angle := offset.angle() + PI
				if twist:
					angle += radius * 0.055
				var sector := TAU / float(spokes)
				var within := fmod(angle, sector)
				var spoke := within < sector * 0.40
				if radius < 7.5:
					col = Color(0.92, 0.93, 0.95)
				elif radius > 25.0:
					col = Color(0.86, 0.87, 0.90)
				elif not spoke:
					col = Color(0.30, 0.31, 0.34) if radius < 12.0 else Color(0.10, 0.10, 0.12)
				else:
					col = Color(0.86, 0.87, 0.90)
			image.set_pixel(x, y, col)
	_cache[key] = _finish(image)
	return _cache[key]


static func _car_spec(index: int) -> Dictionary:
	var specs: Array = [
		{"head": "twin_round", "tail": "quad_round", "grille": "wide", "vent": "none", "spokes": 6, "twist": false, "bumper": "splitter"},
		{"head": "slim_oval", "tail": "dual_round", "grille": "narrow", "vent": "front_fender", "spokes": 5, "twist": false, "bumper": "curved"},
		{"head": "tri_bar", "tail": "triple_vertical", "grille": "big", "vent": "hood", "spokes": 5, "twist": false, "bumper": "wide"},
		{"head": "rect_clear", "tail": "rect_red", "grille": "hex", "vent": "scoop", "spokes": 6, "twist": false, "bumper": "fog"},
		{"head": "quad_round", "tail": "round_quad", "grille": "mid", "vent": "side_vent", "spokes": 5, "twist": false, "bumper": "wide"},
		{"head": "oval", "tail": "light_bar", "grille": "none", "vent": "side_intake", "spokes": 5, "twist": true, "bumper": "intakes"},
		{"head": "rect_popup", "tail": "rect_split", "grille": "slats", "vent": "door_trim", "spokes": 8, "twist": false, "bumper": "black"},
	]
	return specs[clampi(index, 0, specs.size() - 1)]


static func _draw_car_front(image: Image, index: int) -> void:
	var ox := 0
	var oy := 0
	var spec := _car_spec(index)
	var dark := Color(0.07, 0.07, 0.09, 1.0)
	var mid := Color(0.14, 0.15, 0.17, 1.0)
	var lamp := Color(0.96, 0.97, 0.99, 1.0)
	var lamp_dim := Color(0.74, 0.78, 0.84, 1.0)
	var trim := Color(0.20, 0.21, 0.24, 1.0)

	# Lower bumper and splitter.
	_se_rect(image, ox, oy, 0, 178, 256, 78, dark)
	_se_rect(image, ox, oy, 0, 236, 256, 20, Color(0.05, 0.05, 0.06, 1.0))
	match String(spec.bumper):
		"splitter":
			_se_rect(image, ox, oy, 10, 190, 76, 34, mid)
			_se_rect(image, ox, oy, 170, 190, 76, 34, mid)
			_se_rect(image, ox, oy, 100, 192, 56, 30, mid)
		"curved":
			_se_rect(image, ox, oy, 30, 196, 92, 28, mid)
			_se_rect(image, ox, oy, 134, 196, 92, 28, mid)
		"wide":
			_se_rect(image, ox, oy, 18, 190, 92, 42, mid)
			_se_rect(image, ox, oy, 146, 190, 92, 42, mid)
			_se_rect(image, ox, oy, 100, 196, 56, 36, mid)
		"fog":
			_se_rect(image, ox, oy, 28, 196, 200, 30, mid)
			_se_circle(image, ox, oy, 48, 214, 15, lamp_dim)
			_se_circle(image, ox, oy, 208, 214, 15, lamp_dim)
			_se_circle(image, ox, oy, 48, 214, 9, lamp)
			_se_circle(image, ox, oy, 208, 214, 9, lamp)
		"intakes":
			_se_rect(image, ox, oy, 14, 190, 70, 46, mid)
			_se_rect(image, ox, oy, 172, 190, 70, 46, mid)
			_se_rect(image, ox, oy, 96, 198, 64, 30, mid)
			for i in 3:
				_se_rect(image, ox, oy, 18, 198 + i * 13, 62, 4, dark)
				_se_rect(image, ox, oy, 176, 198 + i * 13, 62, 4, dark)
		"black":
			_se_rect(image, ox, oy, 0, 184, 256, 22, trim)
			_se_rect(image, ox, oy, 84, 206, 88, 22, mid)

	# Grille.
	match String(spec.grille):
		"wide":
			_se_rect(image, ox, oy, 72, 84, 112, 28, dark)
			for i in 4:
				_se_rect(image, ox, oy, 76, 88 + i * 6, 104, 2, Color(0.28, 0.30, 0.34, 1.0))
		"big":
			_se_rect(image, ox, oy, 52, 74, 152, 44, dark)
			_se_rect(image, ox, oy, 56, 78, 144, 4, trim)
			_se_circle(image, ox, oy, 128, 96, 8, Color(0.72, 0.74, 0.78, 1.0))
		"narrow":
			_se_rect(image, ox, oy, 98, 90, 60, 18, dark)
			_se_rect(image, ox, oy, 88, 198, 80, 34, dark)
		"hex":
			_se_rect(image, ox, oy, 78, 82, 100, 30, dark)
			_se_rect(image, ox, oy, 86, 88, 84, 3, trim)
			_se_rect(image, ox, oy, 86, 104, 84, 3, trim)
		"mid":
			_se_rect(image, ox, oy, 86, 86, 84, 24, dark)
		"slats":
			_se_rect(image, ox, oy, 74, 90, 108, 22, dark)
			for i in 3:
				_se_rect(image, ox, oy, 78, 94 + i * 6, 100, 2, Color(0.30, 0.31, 0.34, 1.0))
		"none":
			_se_circle(image, ox, oy, 128, 112, 10, Color(0.70, 0.62, 0.40, 1.0))
			_se_circle(image, ox, oy, 128, 112, 6, Color(0.85, 0.78, 0.52, 1.0))

	# Headlights.
	match String(spec.head):
		"twin_round":
			for side in [0, 1]:
				var base: float = 0.0 if side == 0 else 256.0
				var dir := 1.0 if side == 0 else -1.0
				_se_circle(image, ox, oy, int(base + dir * 36.0), 110, 17, trim)
				_se_circle(image, ox, oy, int(base + dir * 36.0), 110, 13, lamp)
				_se_circle(image, ox, oy, int(base + dir * 68.0), 108, 13, trim)
				_se_circle(image, ox, oy, int(base + dir * 68.0), 108, 9, lamp_dim)
		"slim_oval":
			_se_ellipse(image, ox, oy, 46, 104, 32, 9, trim)
			_se_ellipse(image, ox, oy, 210, 104, 32, 9, trim)
			_se_ellipse(image, ox, oy, 46, 104, 28, 6, lamp)
			_se_ellipse(image, ox, oy, 210, 104, 28, 6, lamp)
		"tri_bar":
			for side in [0, 1]:
				var base: float = 16.0 if side == 0 else 172.0
				for i in 3:
					_se_rect(image, ox, oy, int(base + i * 20.0), 98, 15, 18, lamp)
					_se_rect(image, ox, oy, int(base + i * 20.0), 104, 15, 6, lamp_dim)
		"rect_clear":
			_se_rect(image, ox, oy, 20, 94, 50, 24, trim)
			_se_rect(image, ox, oy, 186, 94, 50, 24, trim)
			_se_rect(image, ox, oy, 23, 97, 44, 18, lamp)
			_se_rect(image, ox, oy, 189, 97, 44, 18, lamp)
			_se_rect(image, ox, oy, 23, 97, 8, 18, Color(1.0, 0.62, 0.15, 1.0))
			_se_rect(image, ox, oy, 225, 97, 8, 18, Color(1.0, 0.62, 0.15, 1.0))
		"quad_round":
			for side in [0, 1]:
				var base: float = 0.0 if side == 0 else 256.0
				var dir := 1.0 if side == 0 else -1.0
				_se_circle(image, ox, oy, int(base + dir * 34.0), 108, 15, trim)
				_se_circle(image, ox, oy, int(base + dir * 34.0), 108, 11, lamp)
				_se_circle(image, ox, oy, int(base + dir * 66.0), 108, 12, trim)
				_se_circle(image, ox, oy, int(base + dir * 66.0), 108, 8, lamp)
		"oval":
			_se_ellipse(image, ox, oy, 44, 102, 25, 17, trim)
			_se_ellipse(image, ox, oy, 212, 102, 25, 17, trim)
			_se_ellipse(image, ox, oy, 44, 102, 21, 13, lamp)
			_se_ellipse(image, ox, oy, 212, 102, 21, 13, lamp)
			_se_circle(image, ox, oy, 36, 102, 6, lamp_dim)
			_se_circle(image, ox, oy, 220, 102, 6, lamp_dim)
		"rect_popup":
			_se_rect(image, ox, oy, 16, 98, 62, 20, trim)
			_se_rect(image, ox, oy, 178, 98, 62, 20, trim)
			_se_rect(image, ox, oy, 19, 101, 56, 14, lamp)
			_se_rect(image, ox, oy, 181, 101, 56, 14, lamp)

	# Hood vents and scoop details.
	match String(spec.vent):
		"hood":
			_se_rect(image, ox, oy, 84, 26, 14, 34, mid)
			_se_rect(image, ox, oy, 158, 26, 14, 34, mid)
			for i in 4:
				_se_rect(image, ox, oy, 86, 30 + i * 7, 10, 2, dark)
				_se_rect(image, ox, oy, 160, 30 + i * 7, 10, 2, dark)
		"scoop":
			_se_rect(image, ox, oy, 98, 18, 60, 30, trim)
			_se_rect(image, ox, oy, 104, 24, 48, 18, dark)
		"side_vent":
			_se_rect(image, ox, oy, 58, 140, 18, 28, mid)
			_se_rect(image, ox, oy, 180, 140, 18, 28, mid)
		"front_fender":
			_se_circle(image, ox, oy, 22, 150, 12, mid)
			_se_circle(image, ox, oy, 234, 150, 12, mid)


static func _draw_car_rear(image: Image, index: int) -> void:
	var ox := 256
	var oy := 0
	var spec := _car_spec(index)
	var dark := Color(0.07, 0.07, 0.09, 1.0)
	var mid := Color(0.14, 0.15, 0.17, 1.0)
	var red := Color(0.86, 0.08, 0.06, 1.0)
	var red_bright := Color(1.0, 0.18, 0.10, 1.0)
	var amber := Color(1.0, 0.55, 0.12, 1.0)
	var trim := Color(0.20, 0.21, 0.24, 1.0)

	# Rear bumper and diffuser.
	_se_rect(image, ox, oy, 0, 188, 256, 68, dark)
	_se_rect(image, ox, oy, 0, 244, 256, 12, Color(0.05, 0.05, 0.06, 1.0))
	_se_rect(image, ox, oy, 26, 206, 204, 18, mid)
	_se_rect(image, ox, oy, 100, 172, 56, 20, Color(0.86, 0.87, 0.84, 1.0))
	# Exhaust tips.
	_se_circle(image, ox, oy, 74, 236, 8, trim)
	_se_circle(image, ox, oy, 182, 236, 8, trim)
	_se_circle(image, ox, oy, 74, 236, 5, dark)
	_se_circle(image, ox, oy, 182, 236, 5, dark)

	match String(spec.tail):
		"quad_round":
			for side in [0, 1]:
				var base: float = 0.0 if side == 0 else 256.0
				var dir := 1.0 if side == 0 else -1.0
				for offset in [42.0, 78.0]:
					_se_circle(image, ox, oy, int(base + dir * offset), 118, 17, trim)
					_se_circle(image, ox, oy, int(base + dir * offset), 118, 13, red)
					_se_circle(image, ox, oy, int(base + dir * offset), 118, 7, red_bright)
		"dual_round":
			_se_circle(image, ox, oy, 54, 112, 22, trim)
			_se_circle(image, ox, oy, 202, 112, 22, trim)
			_se_circle(image, ox, oy, 54, 112, 18, red)
			_se_circle(image, ox, oy, 202, 112, 18, red)
			_se_circle(image, ox, oy, 48, 112, 7, red_bright)
			_se_circle(image, ox, oy, 208, 112, 7, red_bright)
			_se_circle(image, ox, oy, 62, 106, 5, amber)
			_se_circle(image, ox, oy, 194, 106, 5, amber)
		"triple_vertical":
			for side in [0, 1]:
				var base: float = 18.0 if side == 0 else 182.0
				for i in 3:
					_se_rect(image, ox, oy, int(base + i * 20.0), 92, 12, 48, red)
					_se_rect(image, ox, oy, int(base + i * 20.0), 92, 12, 10, red_bright)
		"rect_red":
			_se_rect(image, ox, oy, 18, 96, 62, 28, trim)
			_se_rect(image, ox, oy, 176, 96, 62, 28, trim)
			_se_rect(image, ox, oy, 21, 99, 40, 22, red)
			_se_rect(image, ox, oy, 195, 99, 40, 22, red)
			_se_rect(image, ox, oy, 61, 99, 16, 22, Color(0.90, 0.90, 0.88, 1.0))
			_se_rect(image, ox, oy, 179, 99, 16, 22, Color(0.90, 0.90, 0.88, 1.0))
		"round_quad":
			for side in [0, 1]:
				var base: float = 0.0 if side == 0 else 256.0
				var dir := 1.0 if side == 0 else -1.0
				for offset in [38.0, 72.0]:
					_se_circle(image, ox, oy, int(base + dir * offset), 114, 14, trim)
					_se_circle(image, ox, oy, int(base + dir * offset), 114, 10, red)
					_se_circle(image, ox, oy, int(base + dir * offset), 114, 5, red_bright)
		"light_bar":
			_se_rect(image, ox, oy, 14, 100, 228, 24, trim)
			_se_rect(image, ox, oy, 18, 103, 220, 18, red)
			_se_rect(image, ox, oy, 102, 103, 52, 18, Color(0.16, 0.05, 0.04, 1.0))
			_se_rect(image, ox, oy, 18, 103, 34, 18, red_bright)
			_se_rect(image, ox, oy, 204, 103, 34, 18, red_bright)
			_se_rect(image, ox, oy, 60, 108, 14, 8, amber)
			_se_rect(image, ox, oy, 182, 108, 14, 8, amber)
		"rect_split":
			_se_rect(image, ox, oy, 16, 104, 74, 28, trim)
			_se_rect(image, ox, oy, 166, 104, 74, 28, trim)
			_se_rect(image, ox, oy, 19, 107, 40, 22, red)
			_se_rect(image, ox, oy, 61, 107, 26, 22, amber)
			_se_rect(image, ox, oy, 197, 107, 40, 22, red)
			_se_rect(image, ox, oy, 169, 107, 26, 22, amber)


static func _draw_car_side(image: Image, index: int) -> void:
	var ox := 0
	var oy := 256
	var spec := _car_spec(index)
	var dark := Color(0.07, 0.07, 0.09, 1.0)
	var mid := Color(0.14, 0.15, 0.17, 1.0)
	var trim := Color(0.22, 0.23, 0.26, 1.0)

	# Lower skirt and sill.
	_se_rect(image, ox, oy, 0, 196, 256, 42, dark)
	_se_rect(image, ox, oy, 0, 184, 256, 12, trim)
	# Door seams and handles.
	_se_rect(image, ox, oy, 92, 56, 3, 142, Color(0.10, 0.10, 0.12, 0.85))
	_se_rect(image, ox, oy, 164, 56, 3, 142, Color(0.10, 0.10, 0.12, 0.85))
	_se_rect(image, ox, oy, 104, 120, 20, 6, Color(0.72, 0.74, 0.78, 1.0))
	_se_rect(image, ox, oy, 140, 120, 20, 6, Color(0.72, 0.74, 0.78, 1.0))
	match String(spec.vent):
		"side_intake":
			# Porsche-style intake in front of the rear wheel, with slats.
			_se_rect(image, ox, oy, 186, 110, 46, 62, mid)
			for i in 4:
				_se_rect(image, ox, oy, 192, 118 + i * 12, 34, 5, dark)
		"front_fender":
			_se_rect(image, ox, oy, 26, 132, 34, 16, mid)
			for i in 2:
				_se_rect(image, ox, oy, 30, 135 + i * 7, 26, 3, dark)
		"side_vent":
			_se_rect(image, ox, oy, 180, 104, 20, 74, mid)
			for i in 4:
				_se_rect(image, ox, oy, 184, 112 + i * 16, 12, 6, dark)
		"door_trim":
			_se_rect(image, ox, oy, 8, 132, 240, 12, dark)
			_se_rect(image, ox, oy, 120, 132, 22, 12, trim)
		"hood":
			_se_rect(image, ox, oy, 18, 150, 34, 22, mid)
			_se_rect(image, ox, oy, 210, 150, 34, 22, mid)
		"scoop":
			_se_rect(image, ox, oy, 12, 144, 40, 26, mid)
		# Mirror cap hint near the A-pillar.
	_se_rect(image, ox, oy, 66, 70, 18, 10, trim)


static func _draw_car_rim_quadrant(image: Image, index: int) -> void:
	var ox := 256
	var oy := 256
	var spec := _car_spec(index)
	var spokes: int = int(spec.spokes)
	var twist: bool = bool(spec.twist)
	var centre := 128.0
	for y in 256:
		for x in 256:
			var offset := Vector2(float(x) + 0.5 - centre, float(y) + 0.5 - centre)
			var radius := offset.length()
			var col := Color(0.08, 0.08, 0.09, 1.0)
			if radius < 118.0:
				var angle := offset.angle() + PI
				if twist:
					angle += radius * 0.014
				var sector := TAU / float(spokes)
				var within := fmod(angle, sector)
				var spoke := within < sector * 0.40
				if radius < 30.0:
					col = Color(0.92, 0.93, 0.95, 1.0)
				elif radius > 100.0:
					col = Color(0.86, 0.87, 0.90, 1.0)
				elif not spoke:
					col = Color(0.30, 0.31, 0.34, 1.0) if radius < 48.0 else Color(0.10, 0.10, 0.12, 1.0)
				else:
					col = Color(0.86, 0.87, 0.90, 1.0)
			image.set_pixel(ox + x, oy + y, col)


static func _se_rect(image: Image, ox: int, oy: int, x: int, y: int, w: int, h: int, colour: Color) -> void:
	var x0: int = clampi(x, 0, 256)
	var y0: int = clampi(y, 0, 256)
	var x1: int = clampi(x + w, 0, 256)
	var y1: int = clampi(y + h, 0, 256)
	if x1 <= x0 or y1 <= y0:
		return
	image.fill_rect(Rect2i(ox + x0, oy + y0, x1 - x0, y1 - y0), colour)


static func _se_circle(image: Image, ox: int, oy: int, cx: int, cy: int, r: int, colour: Color) -> void:
	var r2 := r * r
	for y in range(maxi(cy - r, 0), mini(cy + r + 1, 256)):
		for x in range(maxi(cx - r, 0), mini(cx + r + 1, 256)):
			if (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r2:
				image.set_pixel(ox + x, oy + y, colour)


static func _se_ellipse(image: Image, ox: int, oy: int, cx: int, cy: int, rx: int, ry: int, colour: Color) -> void:
	for y in range(maxi(cy - ry, 0), mini(cy + ry + 1, 256)):
		for x in range(maxi(cx - rx, 0), mini(cx + rx + 1, 256)):
			var dx := float(x - cx) / float(maxi(rx, 1))
			var dy := float(y - cy) / float(maxi(ry, 1))
			if dx * dx + dy * dy <= 1.0:
				image.set_pixel(ox + x, oy + y, colour)


static func _finish(image: Image) -> ImageTexture:
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	return texture
