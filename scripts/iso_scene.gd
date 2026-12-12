extends Node2D
## The approved diagonal scene, built from res://assets/izometrik/sahne/yerlesim.json ("sahne" draw list):
## ground layers in fixed order, then a y-sorted world (standing objects, workers, cars), plus the
## live bits: rinse jet + splash, foam running off bay 1, dryer air. Reads business state; no game logic.

const DIR := "res://assets/izometrik/sahne/"
const INK := Color("1f2440")
const WATER := Color("33c6bd")
const AIR: Texture2D = preload("res://assets/izometrik/sahne/su/hava_cizgisi.png")
const SPLASH: Texture2D = preload("res://assets/izometrik/sahne/su/su_sicramasi.png")

var biz
var world: Node2D            # y-sorted: everything that stands on the ground
var layout: Dictionary
var _bay2_locked: Sprite2D
var _bay2_open: Sprite2D
var _cone: Sprite2D
var _foam_run: Sprite2D
var _jet: Node2D
var _jet_lines: Array[Line2D] = []
var _splash: Sprite2D
var _air: Array[Sprite2D] = []
var _rinse_tip := Vector2.ZERO
var _rinse_sort := 0.0
var _kiris_sort := 0.0


func setup(b) -> void:
	biz = b
	layout = Iso.load_json(DIR + "yerlesim.json")
	var z := -100
	world = Node2D.new()
	world.y_sort_enabled = true
	for e in layout["sahne"]:
		var f: String = e["dosya"]
		var pos := Vector2(e["konum"][0], e["konum"][1])
		if e["sira_y"] == null:
			if f.begins_with("arayuz/"):
				continue
			var g := _sprite(f, pos)
			g.z_index = z
			z += 1
			add_child(g)
			if f.ends_with("alan2_kilitli_zemin.png"):
				_bay2_locked = g
			continue
		if not (f.begins_with("cevre/") or f.begins_with("istasyon/") or f.begins_with("calisanlar/")):
			if f == "kopuk/kopuk_zemin.png":
				_foam_run = _standing(f, pos, float(e["sira_y"]))
				_foam_run.visible = false
			continue
		var s := _standing(f, pos, float(e["sira_y"]))
		if f.ends_with("koni.png"):
			_cone = s
		if f.ends_with("kemer_kiris.png"):
			_kiris_sort = float(e["sira_y"])
		if f.ends_with("durulayan.png"):
			_rinse_sort = float(e["sira_y"])
	add_child(world)
	# bay 2 opened: same pad as bay 1, at its own place
	for k in layout["katmanlar"]:
		if k["dosya"] == "istasyon/alan2_acik_zemin.png":
			_bay2_open = _sprite(k["dosya"], Vector2(k["konum"][0], k["konum"][1]))
			_bay2_open.z_index = _bay2_locked.z_index
			add_child(_bay2_open)
	_rinse_tip = Vector2(layout["calisanlar"]["durulayan"]["lans_ucu"][0], layout["calisanlar"]["durulayan"]["lans_ucu"][1])
	# rinse jet (three strokes like the approved frame) and its splash, sorted just after the rinser
	_jet = Node2D.new()
	_jet.position = Vector2(0, _rinse_sort + 0.1)
	world.add_child(_jet)
	var jc: Dictionary = layout["su_jeti"]
	for spec in [[INK, 22.0], [WATER, 15.0], [Color.WHITE, 5.0]]:
		var l := Line2D.new()
		l.default_color = spec[0]
		l.width = spec[1]
		l.begin_cap_mode = Line2D.LINE_CAP_ROUND
		l.end_cap_mode = Line2D.LINE_CAP_ROUND
		_jet.add_child(l)
		_jet_lines.append(l)
	_jet.visible = false
	_splash = Sprite2D.new()
	_splash.texture = SPLASH
	_splash.visible = false
	world.add_child(_splash)
	# dryer air streaks, drawn over a car under the arch but behind the arch's beam
	for i in 3:
		var a := Sprite2D.new()
		a.texture = AIR
		a.visible = false
		world.add_child(a)
		_air.append(a)
	refresh()


func _sprite(f: String, pos: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = load(DIR + f)
	s.centered = false
	s.position = pos
	return s


## A standing sprite: its position is its sort point (ground contact), the texture is shifted back up.
func _standing(f: String, pos: Vector2, sort_y: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = load(DIR + f)
	s.centered = false
	s.position = Vector2(pos.x, sort_y)
	s.offset = Vector2(0, pos.y - sort_y)
	world.add_child(s)
	return s


func refresh() -> void:
	var t: float = biz.game_time
	var open2: bool = biz.bays[1].unlocked
	_bay2_locked.visible = not open2
	_bay2_open.visible = open2
	if _cone:
		_cone.visible = not open2
	# bay 1: foam runs off while washing, the rinser's jet follows the water front along the car's side
	var b1 = biz.bays[0]
	var washing: bool = b1.state == "washing" and b1.car != null
	_foam_run.visible = washing and b1.phase == "foam" or (washing and b1.car.water_t < 0.6)
	var rinsing: bool = washing and b1.phase == "rinse"
	_jet.visible = rinsing
	_splash.visible = rinsing
	if rinsing:
		var c: IsoCar = b1.car
		var wt := clampf(c.water_t, 0.0, 1.0)
		var hit := Iso.p(c.world_pos.x + c.width_m * 0.5, c.world_pos.y + c.length_m * 0.5 - wt * c.length_m, 0.7)
		var mid := (_rinse_tip + hit) * 0.5 + Vector2(0, -22.0 + sin(t * 30.0) * 2.0)
		var pts := PackedVector2Array()
		for k in 13:
			var u := k / 12.0
			var q := _rinse_tip.lerp(mid, u).lerp(mid.lerp(hit, u), u)
			pts.append(q - _jet.position)
		for l in _jet_lines:
			l.points = pts
		_splash.position = Vector2(hit.x, _rinse_sort + 0.2)
		_splash.offset = Vector2(0, hit.y - _splash.position.y)
	# dryer air
	var drying: bool = biz.dryer_state == "drying"
	for i in _air.size():
		var a := _air[i]
		a.visible = drying
		if drying:
			var f := fmod(t * 1.3 + i * 0.33, 1.0)
			var p := Iso.p(11.9 + f * 1.2, 10.9 + i * 0.7, 2.0 - f * 0.5)
			a.position = Vector2(p.x, _kiris_sort - 0.5)
			a.offset = Vector2(0, p.y - a.position.y)
			a.modulate.a = sin(f * PI)
