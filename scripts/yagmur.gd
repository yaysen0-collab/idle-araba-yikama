class_name Yagmur
extends Node2D
## Rainy day (Aşama 1 prototype): light rain over the scene and a few rings in puddles on the ground.
## Kept light on purpose so the wash stays easy to follow: few thin, pale streaks, under the HUD.
## This node lives in a CanvasLayer (screen space); the rings are drawn by a second node in the world, under the cars.

const STREAK := Color(0.86, 0.93, 1.0, 0.42)
const RING := Color(0.9, 0.96, 1.0, 0.75)
const PUDDLE := Color(0.24, 0.3, 0.44, 0.16)
const INK := Color("1f2440")
const DROP_BLUE := Color("4e8aff")

var halkalar: Node2D
var _spots: Array = []          # puddle centres, canvas pixels
var _streaks: Array = []        # [position, speed, length]
var _rng := RandomNumberGenerator.new()
var _size := Vector2(1080, 2400)
var _t := 0.0
const DIR := Vector2(-0.2, 1.0)


func kur(ground: Node, spots: Array, view: Vector2) -> void:
	_rng.seed = 21
	_size = view
	_spots = spots
	for i in 70:
		_streaks.append(_new_streak(true))
	halkalar = Node2D.new()
	halkalar.name = "YagmurHalkalari"
	halkalar.z_index = -84
	halkalar.draw.connect(_draw_rings)
	ground.add_child(halkalar)


## Rain stops (test: the next customer arrives in dry weather).
func dur() -> void:
	visible = false
	halkalar.visible = false
	set_process(false)


func _new_streak(anywhere: bool) -> Array:
	var p := Vector2(_rng.randf_range(-40, _size.x + 160), _rng.randf_range(-_size.y, _size.y) if anywhere else _rng.randf_range(-120, -20))
	return [p, _rng.randf_range(900.0, 1250.0), _rng.randf_range(18.0, 30.0)]


func _process(delta: float) -> void:
	_t += delta
	var d := DIR.normalized()
	for s in _streaks:
		s[0] += d * float(s[1]) * delta
		if (s[0] as Vector2).y > _size.y + 40:
			var n := _new_streak(false)
			s[0] = n[0]
			s[1] = n[1]
			s[2] = n[2]
	queue_redraw()
	halkalar.queue_redraw()


func _draw() -> void:
	var d := DIR.normalized()
	for s in _streaks:
		var p: Vector2 = s[0]
		draw_line(p, p - d * float(s[2]), STREAK, 2.5, true)


## Each puddle: a faint darker patch and two rings growing and fading one after the other.
func _draw_rings() -> void:
	for i in _spots.size():
		var c: Vector2 = _spots[i]
		_ellipse_fill(halkalar, c, 46.0, 20.0, PUDDLE)
		for k in 2:
			var u := fmod(_t / 1.5 + i * 0.37 + k * 0.5, 1.0)
			var r := lerpf(5.0, 34.0, u)
			_ellipse_line(halkalar, c + Vector2((i % 3 - 1) * 10.0, 0), r, r * 0.45, Color(RING, RING.a * (1.0 - u)), 2.5)


static func _ellipse_fill(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for j in 24:
		var a := TAU * j / 24.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, col)


static func _ellipse_line(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for j in 25:
		var a := TAU * j / 24.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_polyline(pts, col, w, true)


## The weather icon (a cloud with three drops), drawn at centre c, s pixels wide; saved as assets/arayuz/hava_yagmur.png.
static func ikon_ciz(ci: CanvasItem, c: Vector2, s: float) -> void:
	var line := s * 0.045
	var blobs := [[Vector2(-0.26, -0.02), 0.2], [Vector2(-0.02, -0.14), 0.27], [Vector2(0.26, -0.02), 0.21]]
	var base := Rect2(c + Vector2(-0.44, -0.02) * s, Vector2(0.88, 0.2) * s)
	# ink outline first (everything a little bigger), then the white cloud on top
	for pass_i in 2:
		var col := INK if pass_i == 0 else Color.WHITE
		var grow := line if pass_i == 0 else 0.0
		for b in blobs:
			ci.draw_circle(c + (b[0] as Vector2) * s, float(b[1]) * s + grow, col)
		var r := base.grow(grow)
		var rr := r.size.y * 0.5
		ci.draw_rect(Rect2(r.position + Vector2(rr, 0), Vector2(r.size.x - 2.0 * rr, r.size.y)), col)
		ci.draw_circle(r.position + Vector2(rr, rr), rr, col)
		ci.draw_circle(r.end - Vector2(rr, rr), rr, col)
	# a soft grey-blue shade under the cloud
	ci.draw_rect(Rect2(base.position + Vector2(base.size.y * 0.5, base.size.y * 0.55), Vector2(base.size.x - base.size.y, base.size.y * 0.3)), Color("dfe6f5"))
	for k in 3:
		var dc := c + Vector2(-0.24 + k * 0.24, 0.38 + (k % 2) * 0.08) * s
		var r := s * 0.075
		var tip := dc + Vector2(0, -r * 2.3)
		var pts := PackedVector2Array([tip])
		for j in 15:
			var a := -PI * 0.15 + (PI * 1.3) * j / 14.0
			pts.append(dc + Vector2(cos(a), sin(a)) * r)
		ci.draw_colored_polygon(pts, DROP_BLUE)
		pts.append(tip)
		ci.draw_polyline(pts, INK, line * 0.8, true)
		ci.draw_circle(dc + Vector2(-r * 0.3, -r * 0.2), r * 0.25, Color(1, 1, 1, 0.7))
