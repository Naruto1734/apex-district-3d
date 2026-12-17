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


static func _finish(image: Image) -> ImageTexture:
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	return texture
