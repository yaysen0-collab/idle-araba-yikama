extends Node2D
## Station dressing for the top-down road: bay 2 pad (locked / open), dryer arch,
## the small washers and their water jets, dryer air, and one small progress pill
## per station. Reads state from business.gd every frame; owns no game logic.

const TEX_BAY2_LOCKED: Texture2D = preload("res://assets/ustten/alan2_kilitli.png")
const TEX_BAY2_OPEN: Texture2D = preload("res://assets/ustten/alan2_acik.png")
const TEX_ARCH: Texture2D = preload("res://assets/ustten/kurutma_kemeri.png")
const TEX_WASHER: Texture2D = preload("res://assets/ustten/yikamaci.png")
const ICONS := {
	"foam": preload("res://assets/ustten/ikon_kopuk.png"),
	"water": preload("res://assets/ustten/ikon_su.png"),
	"dry": preload("res://assets/ustten/ikon_kurutma.png"),
	"wait": preload("res://assets/ustten/ikon_bekle.png"),
}
const INK := Color("1f2440")
const CREAM := Color("fbf4e4")
const TEAL := Color("33c6bd")
const AMBER := Color("e8a13a")
const WASHER_NOZZLE := Vector2(104, 32)   # nozzle tip inside yikamaci.png

var biz
var cfg: WashConfig
var _bay2_locked: Sprite2D
var _bay2_open: Sprite2D
var _washers: Array[Sprite2D] = []
var _jets: Array = []          # per bay: [outer Line2D, inner Line2D]
var _air: Array[Line2D] = []
var _pills := {}
var _layer: Node2D


func setup(b) -> void:
	biz = b
	cfg = b.cfg
	_bay2_locked = _full(TEX_BAY2_LOCKED, -1500)
	_bay2_open = _full(TEX_BAY2_OPEN, -1500)
	_full(TEX_ARCH, 1000)
	for i in 2:
		var w := Sprite2D.new()
		w.texture = TEX_WASHER
		w.centered = false
		w.flip_h = i == 1
		w.position = Vector2(150, cfg.bay_y - 48) if i == 0 else Vector2(880, cfg.bay_y - 48)
		w.z_index = 900
		add_child(w)
		_washers.append(w)
		var pair := []
		for k in 2:
			var l := Line2D.new()
			l.width = 16.0 if k == 0 else 7.0
			l.default_color = TEAL.darkened(0.15) if k == 0 else Color("b4f4ec")
			l.begin_cap_mode = Line2D.LINE_CAP_ROUND
			l.end_cap_mode = Line2D.LINE_CAP_ROUND
			l.z_index = 950
			l.visible = false
			add_child(l)
			pair.append(l)
		_jets.append(pair)
	for k in 3:
		var a := Line2D.new()
		a.width = 8.0
		a.default_color = Color(1, 1, 1, 0.9)
		a.begin_cap_mode = Line2D.LINE_CAP_ROUND
		a.end_cap_mode = Line2D.LINE_CAP_ROUND
		a.z_index = 1001
		a.visible = false
		add_child(a)
		_air.append(a)
	_layer = Node2D.new()
	_layer.z_index = 1200
	add_child(_layer)
	# one small pill per station, sitting just above its pad
	_pills["bay1"] = _make_pill(Vector2(cfg.lane_a_x, cfg.bay_y - 286))
	_pills["bay2"] = _make_pill(Vector2(cfg.lane_b_x, cfg.bay_y - 286))
	_pills["dryer"] = _make_pill(Vector2(cfg.lane_a_x, cfg.dryer_y - 286))
	_pills["queue"] = _make_pill(Vector2(cfg.lane_b_x, cfg.dryer_y - 286), true)
	_pills["entry"] = _make_pill(Vector2(cfg.lane_a_x + 170, 110), true)
	refresh()


func refresh() -> void:
	var t: float = biz.game_time
	var open2: bool = biz.bays[1].unlocked
	_bay2_locked.visible = not open2
	_bay2_open.visible = open2
	_washers[1].visible = open2
	for i in 2:
		var b = biz.bays[i]
		var key := "bay%d" % b.idx
		match b.state:
			"washing":
				_show_pill(key, "foam" if b.phase == "foam" else "water", b.progress(cfg.phase_pause_seconds), TEAL, "")
			"done":
				_show_pill(key, "wait", 1.0, AMBER, "")
			_:
				_pills[key]["panel"].visible = false
		# the washer sprays the water front while rinsing
		var jet: Array = _jets[i]
		var on: bool = b.state == "washing" and b.phase == "rinse" and b.car != null
		for l in jet:
			(l as Line2D).visible = on
		if on:
			var nozzle := _washers[i].position + (WASHER_NOZZLE if i == 0 else Vector2(TEX_WASHER.get_width() - WASHER_NOZZLE.x, WASHER_NOZZLE.y))
			var hit: Vector2 = b.car.front_point_global(-1 if i == 0 else 1)
			var pts := PackedVector2Array()
			for k in 8:
				var u := k / 7.0
				pts.append(nozzle.lerp(hit, u) + Vector2(0, -sin(u * PI) * 26.0 + sin(u * 9.0 + t * 30.0) * 2.0))
			for l in jet:
				(l as Line2D).points = pts
	var drying: bool = biz.dryer_state == "drying"
	if drying:
		_show_pill("dryer", "dry", biz.dry_progress(), AMBER, "")
	else:
		_pills["dryer"]["panel"].visible = false
	for k in _air.size():
		var a := _air[k]
		a.visible = drying
		if drying:
			var f := fmod(t * 1.4 + k * 0.33, 1.0)
			var y := cfg.dryer_y - 120 + f * 260
			var x0 := cfg.lane_a_x - 70 + k * 50
			a.points = PackedVector2Array([Vector2(x0, y), Vector2(x0 + 14, y + 22), Vector2(x0, y + 44)])
			a.modulate.a = sin(f * PI)
	var q: int = biz.dry_waiting()
	if q > 0:
		_show_pill("queue", "wait", 1.0, AMBER, "%d" % q)
	else:
		_pills["queue"]["panel"].visible = false
	var extra: int = biz.entry.size() - 2
	if extra > 0:
		_show_pill("entry", "wait", 1.0, CREAM, "+%d" % extra)
	else:
		_pills["entry"]["panel"].visible = false


func _full(tex: Texture2D, z: int) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.z_index = z
	add_child(s)
	return s


func _make_pill(center: Vector2, with_text: bool = false) -> Dictionary:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = CREAM
	sb.border_color = INK
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 8
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(row)
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(36, 36)
	row.add_child(icon)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(104, 18)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_color", INK)
	row.add_child(label)
	bar.visible = not with_text
	label.visible = with_text
	_layer.add_child(p)
	p.visible = false
	return {"panel": p, "icon": icon, "bar": bar, "label": label, "center": center}


func _show_pill(key: String, icon: String, value: float, color: Color, text: String) -> void:
	var d: Dictionary = _pills[key]
	var p: PanelContainer = d["panel"]
	p.visible = true
	(d["icon"] as TextureRect).texture = ICONS[icon]
	var bar: ProgressBar = d["bar"]
	bar.value = value * 100.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("e3d4b5")
	bg.set_corner_radius_all(9)
	var fg := StyleBoxFlat.new()
	fg.bg_color = color
	fg.set_corner_radius_all(9)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	var l: Label = d["label"]
	if l.text != text:
		l.text = text
	p.reset_size()
	p.position = (d["center"] as Vector2) - p.size * 0.5
