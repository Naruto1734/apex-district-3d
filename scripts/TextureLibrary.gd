extends RefCounted
## Small world textures, built in code at startup. Car textures are delegated
## to CarArt.gd, which loads pre-baked PNG files from res://assets/cars.
##
## Every texture is 64 or 128 pixels wide and made once, so the memory cost stays
## tiny in Godot Compatibility mode. The road, kerbs and ground use them with
## UVs that repeat, so a small image covers a large area.

static var _cache: Dictionary = {}
const CAR_ART = preload("res://scripts/CarArt.gd")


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


## Patchy green grass for lawns and verges: two green tones with small blade
## flecks, so the open areas around the city read as planted ground.
static func grass() -> ImageTexture:
	if _cache.has("grass"):
		return _cache["grass"]
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7321
	for y in size:
		for x in size:
			var light := rng.randf_range(0.82, 1.04)
			# Broad soft patches break up the lawn when seen from the car.
			var patch := 0.5 + 0.5 * sin(float(x) * 0.11 + sin(float(y) * 0.07) * 1.7) * sin(float(y) * 0.13)
			var value := light * (0.86 + 0.20 * patch)
			if rng.randf() < 0.05:
				value *= 1.22
			image.set_pixel(x, y, Color(value * 0.60, value * 0.82, value * 0.42))
	_cache["grass"] = _finish(image)
	return _cache["grass"]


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


## Car paint shading, glass, tyres and rims are drawn in CarArt.gd.
static func car_panels() -> ImageTexture:
	return CAR_ART.car_panels()


static func car_glass() -> ImageTexture:
	return CAR_ART.car_glass()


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


static func tyre() -> ImageTexture:
	return CAR_ART.tyre()


static func rim() -> ImageTexture:
	return CAR_ART.rim()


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
## Car textures (paint, glass, tyres, rims, liveries) live in CarArt.gd.
## These wrappers keep the car and traffic call sites on TextureLibrary.

static func car_quadrant(index: int, name: String) -> Rect2:
	return CAR_ART.car_quadrant(index, name)


static func car_atlas(index: int) -> ImageTexture:
	return CAR_ART.car_atlas(index)


static func car_rim(index: int) -> ImageTexture:
	return CAR_ART.car_rim(index)



## Orange-peel paint normal map with subtle panel seams.
static func car_paint_normal() -> ImageTexture:
	if _cache.has("car_paint_normal"):
		return _cache["car_paint_normal"]
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20241
	for y in size:
		for x in size:
			var seam_x := 1.0 if (x % 32 < 2) else 0.0
			var seam_y := 1.0 if (y % 32 < 2) else 0.0
			var nx := 0.5 + rng.randf_range(-0.06, 0.06) + seam_x * 0.12
			var ny := 0.5 + rng.randf_range(-0.06, 0.06) + seam_y * 0.12
			var nz := 0.86
			image.set_pixel(x, y, Color(clampf(nx,0.0,1.0), clampf(ny,0.0,1.0), clampf(nz,0.0,1.0)))
	_cache["car_paint_normal"] = _finish(image)
	return _cache["car_paint_normal"]


## Roughness variation for car paint (0.14-0.28).
static func car_paint_roughness() -> ImageTexture:
	if _cache.has("car_paint_roughness"):
		return _cache["car_paint_roughness"]
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20242
	for y in size:
		for x in size:
			var v := 0.21 + 0.05 * sin(float(x) * 0.31) * sin(float(y) * 0.27)
			v += rng.randf_range(-0.02, 0.02)
			v = clampf(v, 0.14, 0.28)
			image.set_pixel(x, y, Color(v, v, v))
	_cache["car_paint_roughness"] = _finish(image)
	return _cache["car_paint_roughness"]


## Carbon fibre weave albedo (tiled).
static func carbon_fiber() -> ImageTexture:
	if _cache.has("carbon_fiber"):
		return _cache["carbon_fiber"]
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var weave := ((int(x / 2) + int(y / 2)) % 2) == 0
			var v := 0.11 if weave else 0.19
			if (x + y) % 8 == 0:
				v += 0.05
			image.set_pixel(x, y, Color(v, v, v * 1.05))
	_cache["carbon_fiber"] = _finish(image)
	return _cache["carbon_fiber"]


## Carbon fibre normal map.
static func carbon_fiber_normal() -> ImageTexture:
	if _cache.has("carbon_fiber_normal"):
		return _cache["carbon_fiber_normal"]
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var weave := ((int(x / 2) + int(y / 2)) % 2) == 0
			var nx := 0.5 + (0.12 if weave else -0.12)
			var ny := 0.5 + (-0.12 if weave else 0.12)
			image.set_pixel(x, y, Color(clampf(nx,0.0,1.0), clampf(ny,0.0,1.0), 0.85))
	_cache["carbon_fiber_normal"] = _finish(image)
	return _cache["carbon_fiber_normal"]


## Carbon fibre roughness.
static func carbon_fiber_roughness() -> ImageTexture:
	if _cache.has("carbon_fiber_roughness"):
		return _cache["carbon_fiber_roughness"]
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	image.fill(Color(0.45, 0.45, 0.45))
	_cache["carbon_fiber_roughness"] = _finish(image)
	return _cache["carbon_fiber_roughness"]


## Ventilated brake rotor texture.
static func brake_rotor() -> ImageTexture:
	if _cache.has("brake_rotor"):
		return _cache["brake_rotor"]
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var centre := Vector2(size * 0.5, size * 0.5)
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(centre) / (size * 0.5)
			var col := Color(0.18, 0.18, 0.20)
			if d > 0.25 and d < 0.92:
				col = Color(0.55, 0.56, 0.60)
				# drilled holes
				var ang := atan2(y - size * 0.5, x - size * 0.5)
				if (int((ang + PI) * 8.0) % 2 == 0) and d > 0.45 and d < 0.82:
					col = Color(0.12, 0.12, 0.14)
			image.set_pixel(x, y, col)
	_cache["brake_rotor"] = _finish(image)
	return _cache["brake_rotor"]


## Headlight emission mask.
static func light_mask_head() -> ImageTexture:
	if _cache.has("light_mask_head"):
		return _cache["light_mask_head"]
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	image.fill(Color(0,0,0))
	# two headlight rectangles
	for rx in [16, 76]:
		for yy in range(40, 88):
			for xx in range(rx, rx + 36):
				image.set_pixel(xx, yy, Color(1,1,1))
	_cache["light_mask_head"] = _finish(image)
	return _cache["light_mask_head"]


## Taillight emission mask.
static func light_mask_tail() -> ImageTexture:
	if _cache.has("light_mask_tail"):
		return _cache["light_mask_tail"]
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	image.fill(Color(0,0,0))
	for rx in [12, 72]:
		for yy in range(44, 84):
			for xx in range(rx, rx + 44):
				image.set_pixel(xx, yy, Color(1,1,1))
	_cache["light_mask_tail"] = _finish(image)
	return _cache["light_mask_tail"]


static func _finish(image: Image) -> ImageTexture:
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	return texture

