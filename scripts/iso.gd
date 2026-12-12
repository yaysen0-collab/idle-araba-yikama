class_name Iso
## The approved diagonal 2D camera: world metres -> 1080x1920 canvas pixels.
## +x runs down-right on screen, +y runs down-left, z is height.

const K := 70.0
const KZ := 82.6
## Screen position of the world origin. The facility uses (700, 600); stage 1 moves it so the curb spot is centred.
static var origin := Vector2(700.0, 600.0)


static func p(x: float, y: float, z: float = 0.0) -> Vector2:
	return Vector2(origin.x + (x - y) * K, origin.y + (x + y) * K * 0.5 - z * KZ)


static func pv(w: Vector2, z: float = 0.0) -> Vector2:
	return p(w.x, w.y, z)


static func load_json(path: String) -> Dictionary:
	var txt := FileAccess.get_file_as_string(path)
	var d = JSON.parse_string(txt)
	assert(d is Dictionary, "cannot read " + path)
	return d


## Notch and home-bar insets (top, bottom) in viewport units, from the device's safe area.
## iOS can report the safe area in points while the screen size is in pixels (or the other way round): read
## raw, an iPhone's bottom inset then becomes most of the screen and the bottom buttons climb over the map
## button. So the unit is matched to the screen first, and the result is clamped to what a phone can have
## (top ≤ 9 %, bottom ≤ 6 % of the height). scr / safe / scale come from DisplayServer; pure so it can be tested.
static func guvenli_alan_hesapla(vp: Vector2, scr: Vector2, safe: Rect2, scale: float) -> Vector2:
	if scr.y <= 0.0 or safe.size.y <= 0.0:
		return Vector2.ZERO
	# safe area in points against a screen in pixels: the safe rect ends far above the screen's bottom
	if scale > 1.01 and safe.end.y * scale <= scr.y * 1.02 and safe.end.y < scr.y * 0.75:
		safe = Rect2(safe.position * scale, safe.size * scale)
	# safe area in pixels against a screen in points: it ends below the screen
	elif scale > 1.01 and safe.end.y > scr.y * 1.02:
		safe = Rect2(safe.position / scale, safe.size / scale)
	var k := vp.y / scr.y
	var top := clampf(safe.position.y * k, 0.0, vp.y * 0.09)
	var bottom := clampf((scr.y - safe.end.y) * k, 0.0, vp.y * 0.06)
	return Vector2(top, bottom)


## The same, on the running device; zero on desktop. --guvenli-dene=top,bottom imitates a phone (viewport units).
static func guvenli_alan(vp: Vector2) -> Vector2:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--guvenli-dene="):
			var p: PackedStringArray = a.substr(15).split(",")
			return Vector2(float(p[0]), float(p[1]))
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	return guvenli_alan_hesapla(vp, Vector2(DisplayServer.screen_get_size()), Rect2(DisplayServer.get_display_safe_area()), DisplayServer.screen_get_scale())
