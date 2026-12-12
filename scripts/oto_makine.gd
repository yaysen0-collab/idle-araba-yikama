class_name OtoMakine
extends Node2D
## Automatic wash machine (prototype): a blue gantry on two floor rails in one wash bay. It rolls over the car
## from the back of the bay to its nose spraying foam (side and roof brushes turning), then back rinsing.
## One machine per open wash bay: save id oto_makine_<bay> (see kimlik). For now only the machine test scene
## (scenes/makine_deneme.tscn) builds one; İlk Dükkân keeps washing by hand.
##
## Drawn in code with the same isometric projection as the scene (Iso.p), in three parts so the y-sorted world
## puts the car between them: rails on the ground, the far post and brush behind the car, and the near post,
## the beam, the roof brush and the spray in front of it.

const INK := Color("1f2440")
const BLUE := Color("3565ed")
const BLUE_D := Color("2348ba")
const BLUE_L := Color("6f95ff")
const YEL := Color("f6c533")
const BRUSH := Color("34c3b9")
const BRUSH_L := Color("8ff0e4")
const RAIL := Color("6b7489")
const RAIL_L := Color("9aa3b8")
const JET := Color("1fd6d2")
const LINE := 4.0

## Rail lines (world x) and the far / near end of the rails (world y).
var x_far := 2.75
var x_near := 5.25
var y_back := -4.05
var y_front := 0.05
## Where the gantry stands when it is not washing.
var y_park := -3.85
## Gantry position along the bay (world y) and what it is doing: bekle | kopuk | durulama.
var gy := -3.85
var faz := "bekle"
## Car under the gantry (for the brush height and which side of the car each part is drawn on).
var car: IsoCar = null
var car_height := 1.52
var t := 0.0

var ray: Node2D     # rails, on the ground under every car
var arka: Node2D    # far post and far side brush: behind the car
var on: Node2D      # near post, beam, roof brush, spray: in front of the car while the gantry is over it


## Save id of the machine of wash bay `bolme` (1 = the first wash bay).
static func kimlik(bolme: int) -> String:
	return "oto_makine_%d" % bolme


## Builds the three parts: rails under `ground` (drawn under cars), the posts in the y-sorted `world`.
func kur(ground: Node, world: Node2D, bay: Array) -> void:
	# bay = [x_far_rail, x_near_rail, y_back, y_front, y_park]
	x_far = float(bay[0])
	x_near = float(bay[1])
	y_back = float(bay[2])
	y_front = float(bay[3])
	y_park = float(bay[4])
	gy = y_park
	ray = Node2D.new()
	ray.name = "MakineRay"
	ray.z_index = -84
	ray.draw.connect(_ciz_ray)
	ground.add_child(ray)
	arka = Node2D.new()
	arka.name = "MakineArka"
	arka.draw.connect(_ciz_arka)
	world.add_child(arka)
	on = Node2D.new()
	on.name = "MakineOn"
	on.draw.connect(_ciz_on)
	world.add_child(on)
	set_shown(false)


func set_shown(v: bool) -> void:
	for n in [ray, arka, on]:
		n.visible = v


func shown() -> bool:
	return arka.visible


## Appears with a short drop (after buying).
func pop_in() -> void:
	set_shown(true)
	for n in [arka, on]:
		n.modulate.a = 0.0
		n.create_tween().tween_property(n, "modulate:a", 1.0, 0.35)
	create_tween().tween_method(func(v: float): _lift = v, 0.9, 0.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


var _lift := 0.0   # metres above its rails while dropping in


func _process(delta: float) -> void:
	if not arka.visible:
		return
	t += delta * (1.0 if faz == "bekle" else 3.2)
	# y-sort: back part always behind; the near part in front of the car whenever the gantry is over (or ahead of) it
	arka.position = Iso.p(x_far - 0.4, y_back - 0.4)
	var over := false
	if car != null and is_instance_valid(car):
		var rear: float = car.world_pos.y - car.half_extents().y
		over = gy + 0.22 > rear and absf(car.world_pos.x - (x_far + x_near) * 0.5) < 1.2
		car_height = car.height_m
	if over:
		on.position = Vector2(0, car.position.y + 1.0)
	else:
		on.position = Iso.p(x_near, y_back - 0.4)
	for n in [ray, arka, on]:
		n.queue_redraw()


# ---------------------------------------------------------------- drawing (screen coordinates)
func _p(x: float, y: float, z: float) -> Vector2:
	return Iso.p(x, y, z + _lift)


## An upright box with its three visible faces (top, +x side, +y side), ink outlined.
func _box(ci: CanvasItem, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, top: Color, side_x: Color, side_y: Color) -> void:
	var faces := [
		[[x1, y0, z0], [x1, y1, z0], [x1, y1, z1], [x1, y0, z1], side_x],
		[[x0, y1, z0], [x1, y1, z0], [x1, y1, z1], [x0, y1, z1], side_y],
		[[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1], top],
	]
	for f in faces:
		var pts := PackedVector2Array()
		for i in 4:
			var q: Array = f[i]
			pts.append(_p(q[0], q[1], q[2]))
		ci.draw_colored_polygon(pts, f[4])
		pts.append(pts[0])
		ci.draw_polyline(pts, INK, LINE, true)


## An upright brush (cylinder) turning round its axis: stripes slide across it.
func _brush_v(ci: CanvasItem, ax: float, ay: float, z0: float, z1: float, r: float) -> void:
	var b := _p(ax, ay, z0)
	var top := _p(ax, ay, z1)
	var w := r * Iso.K * 1.05
	var e := w * 0.5
	var body := PackedVector2Array([Vector2(b.x - w, top.y), Vector2(b.x + w, top.y), Vector2(b.x + w, b.y), Vector2(b.x - w, b.y)])
	ci.draw_colored_polygon(body, BRUSH)
	_ellipse(ci, b, w, e, BRUSH)
	# bristle stripes, moving with the turn
	var step := 14.0
	var off := fmod(t * 30.0, step)
	var y := top.y + off
	while y < b.y:
		ci.draw_line(Vector2(b.x - w + 3, y), Vector2(b.x + w - 3, y + 5), BRUSH_L, 4.0, true)
		y += step
	ci.draw_line(Vector2(b.x - w, top.y), Vector2(b.x - w, b.y), INK, LINE, true)
	ci.draw_line(Vector2(b.x + w, top.y), Vector2(b.x + w, b.y), INK, LINE, true)
	_ellipse_line(ci, b, w, e, true)
	_ellipse(ci, top, w, e, BRUSH_L)
	_ellipse_line(ci, top, w, e, false)


## A brush lying along x (the roof brush), turning: stripes slide along it.
func _brush_x(ci: CanvasItem, x0: float, x1: float, ay: float, az: float, r: float) -> void:
	var a := _p(x0, ay, az)
	var b := _p(x1, ay, az)
	var w := r * Iso.KZ
	var n := Vector2(0, -w)
	var body := PackedVector2Array([a + n, b + n, b - n, a - n])
	ci.draw_colored_polygon(body, BRUSH)
	var d := b - a
	var step := 0.09
	var off := fmod(t * 0.35, step)
	var u := off
	while u < 1.0:
		var c := a + d * u
		ci.draw_line(c + n * 0.85 + Vector2(-4, 0), c - n * 0.85 + Vector2(4, 0), BRUSH_L, 4.0, true)
		u += step
	ci.draw_line(a + n, b + n, INK, LINE, true)
	ci.draw_line(a - n, b - n, INK, LINE, true)
	_ellipse(ci, b, w * 0.55, w, BRUSH_L)
	_ellipse_line(ci, b, w * 0.55, w, false)


func _ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, col)


func _ellipse_line(ci: CanvasItem, c: Vector2, rx: float, ry: float, lower_half: bool) -> void:
	var pts := PackedVector2Array()
	var n := 12 if lower_half else 24
	for i in n + 1:
		var a := (PI * i / n) if lower_half else (TAU * i / n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_polyline(pts, INK, LINE, true)


func _ciz_ray(_unused = null) -> void:
	ray.draw_set_transform(-ray.position)
	for x in [x_far, x_near]:
		var pts := PackedVector2Array([Iso.p(x - 0.09, y_back), Iso.p(x + 0.09, y_back), Iso.p(x + 0.09, y_front), Iso.p(x - 0.09, y_front)])
		ray.draw_colored_polygon(pts, RAIL)
		ray.draw_line(Iso.p(x, y_back), Iso.p(x, y_front), RAIL_L, 3.0, true)
		pts.append(pts[0])
		ray.draw_polyline(pts, INK, 3.0, true)


const POST := 0.13
const DEPTH := 0.22
const H := 2.15


func _ciz_arka(_unused = null) -> void:
	arka.draw_set_transform(-arka.position)
	_box(arka, x_far - POST, x_far + POST, gy - DEPTH, gy + DEPTH, 0.0, H, BLUE_L, BLUE, BLUE_D)
	_brush_v(arka, x_far + POST + 0.12, gy, 0.12, minf(car_height, 1.45), 0.12)


func _ciz_on(_unused = null) -> void:
	on.draw_set_transform(-on.position)
	var bz := car_height + 0.17
	# roof brush on two hangers from the beam
	for hx in [x_far + 0.45, x_near - 0.45]:
		on.draw_line(_p(hx, gy, H), _p(hx, gy, bz), INK, 7.0, true)
		on.draw_line(_p(hx, gy, H), _p(hx, gy, bz), Color("c9cfdc"), 3.0, true)
	_brush_x(on, x_far + 0.3, x_near - 0.3, gy, bz, 0.13)
	_brush_v(on, x_near - POST - 0.12, gy, 0.12, minf(car_height, 1.45), 0.12)
	_box(on, x_near - POST, x_near + POST, gy - DEPTH, gy + DEPTH, 0.0, H, BLUE_L, BLUE, BLUE_D)
	# the beam, with a yellow band on its near face
	_box(on, x_far - POST, x_near + POST, gy - DEPTH, gy + DEPTH, H, H + 0.34, BLUE_L, BLUE, BLUE_D)
	var band := PackedVector2Array([_p(x_far, gy + DEPTH, H + 0.12), _p(x_near, gy + DEPTH, H + 0.12), _p(x_near, gy + DEPTH, H + 0.22), _p(x_far, gy + DEPTH, H + 0.22)])
	on.draw_colored_polygon(band, YEL)
	band.append(band[0])
	on.draw_polyline(band, INK, 3.0, true)
	# lamp on the beam: green while it works
	var lamp := _p(x_near - 0.1, gy, H + 0.42)
	on.draw_circle(lamp, 9.0, Color("3bb54a") if faz != "bekle" else Color("9aa3b8"))
	on.draw_arc(lamp, 9.0, 0, TAU, 20, INK, 3.0, true)
	match faz:
		"kopuk": _spray_foam()
		"durulama": _spray_water()


## Foam falls from the nozzles under the beam onto the car.
func _spray_foam() -> void:
	for k in 7:
		var x := lerpf(x_far + 0.4, x_near - 0.4, k / 6.0)
		for j in 3:
			var u := fmod(t * 0.55 + k * 0.37 + j * 0.33, 1.0)
			var z := lerpf(H - 0.05, car_height + 0.05, u)
			var c := _p(x, gy + 0.05, z)
			var r := 7.0 + 4.0 * sin(k * 1.7 + j)
			on.draw_circle(c, r, Color.WHITE)
			on.draw_arc(c, r, 0, TAU, 14, INK, 2.5, true)


## Water: short bright jets from the nozzles down to the roof and the sides.
func _spray_water() -> void:
	for k in 7:
		var x := lerpf(x_far + 0.4, x_near - 0.4, k / 6.0)
		var a := _p(x, gy + 0.05, H - 0.02)
		var b := _p(x + sin(t * 2.0 + k) * 0.06, gy + 0.12, car_height + 0.02)
		for spec in [[INK, 10.0], [JET, 6.0], [Color.WHITE, 2.0]]:
			on.draw_line(a, b, spec[0], spec[1], true)
	for side in [[x_far + POST + 0.25, -1.0], [x_near - POST - 0.25, 1.0]]:
		var s := _p(side[0], gy + 0.1, 1.0)
		var e := s + Vector2(-18.0 * side[1], 14.0)
		for spec in [[INK, 10.0], [JET, 6.0], [Color.WHITE, 2.0]]:
			on.draw_line(s, e, spec[0], spec[1], true)
