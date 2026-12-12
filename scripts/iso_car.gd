class_name IsoCar
extends Node2D
## One car in the approved diagonal view. Layers (all from the same frame and reference point):
##   shadow, clean body, dirt (wiped by the water front, wheels included), foam stamps, turquoise water band.
## The node's position is the car's ground centre, so the y-sorted world draws it in the right order.
## When the car turns, face() swaps all four layer textures and their sweep settings in one go.

signal turned(car: IsoCar, yon: String)

const MODELS_PATH := "res://assets/izometrik/arac_modelleri.json"
const DIRT_SHADER: Shader = preload("res://shaders/dirt_wash.gdshader")
## Dirt reads clearly against the clean paint: darker, browner and a bit stronger than the drawing.
const DIRT_TINT := Color(0.72, 0.56, 0.38, 1.3)
const WATER_SHADER: Shader = preload("res://shaders/water_sheen.gdshader")
## The clean paint a little more vivid (the car layer only; not a screen filter).
const BOYA_SHADER: Shader = preload("res://shaders/canli_boya.gdshader")
static var _boya_mat: ShaderMaterial
const FOAM: Array[Texture2D] = [
	preload("res://assets/izometrik/sahne/kopuk/kopuk_1.png"),
	preload("res://assets/izometrik/sahne/kopuk/kopuk_2.png"),
	preload("res://assets/izometrik/sahne/kopuk/kopuk_3.png"),
	preload("res://assets/izometrik/sahne/kopuk/kopuk_4.png"),
	preload("res://assets/izometrik/sahne/kopuk/kopuk_5.png"),
	preload("res://assets/izometrik/sahne/kopuk/kopuk_6.png"),
]
const SPARKLE: Texture2D = preload("res://assets/izometrik/sahne/su/parilti.png")

static var _models: Dictionary = {}
static var _masks: Dictionary = {}

var cfg: WashConfig
var car_id := 0
var model := "hatchback"
var color := "mavi"
var yon := ""
var world_pos: Vector2 = Vector2.ZERO: set = set_world_pos   # metres on the ground
# routing state, owned by the business loop
var state := ""
var spot := ""
var moving := false
var paid := false
var finished_at := 0.0
var dried_wait := -1.0
var water_t := -1.0
## Off when the stage drives the facing itself (reversing keeps the nose where it was).
var auto_face := true
var length_m := 3.5
var width_m := 1.8
var height_m := 1.5

var shadow: Sprite2D
var clean: Sprite2D
var dirt: Sprite2D
var water: Sprite2D
var _foam_root: Node2D
var _dirt_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _sweep := {}
var _ref := Vector2.ZERO
var _rng := RandomNumberGenerator.new()
var _plan: Array = []
var _stamps: Array = []
var _spawned := 0
var _built := false
var _sparkles: Array[Sprite2D] = []
## The 1x dirt texture: masks and wheel checks read it even when a 1.5x drawing is shown (Olcek15).
var _dirt_1x: Texture2D


static func models() -> Dictionary:
	if _models.is_empty():
		_models = Iso.load_json(MODELS_PATH)["modeller"]
	return _models


static var _arrivals := PackedStringArray()
static var _arrivals_key := ""


## "model:colour" of the id-th customer (1-based). The first one is cfg.vehicle_order[0]. With cfg.vehicle_mix every
## later one comes from all models and colours in arac_modelleri.json: never the previous model; models not seen yet
## come first, then a model that has waited longer is likelier; the colour differs from that model's last colour and
## from the previous car's colour. Deterministic: the same seed gives the same street.
static func arrival(config: WashConfig, id: int) -> String:
	var order := config.vehicle_order
	var first: String = order[0] if order.size() > 0 else "hatchback:mavi"
	if not config.vehicle_mix or id < 1:
		return order[(maxi(id, 1) - 1) % order.size()] if order.size() > 0 else first
	var key := "%s|%d" % [first, config.vehicle_mix_seed]
	if key != _arrivals_key:
		_arrivals_key = key
		_arrivals = PackedStringArray([first])
	var names: Array = models().keys()
	names.sort()
	var rng := RandomNumberGenerator.new()
	while _arrivals.size() < id:
		var n := _arrivals.size()
		rng.seed = hash("%d:%d" % [config.vehicle_mix_seed, n])
		var prev := _arrivals[n - 1].split(":")
		var seen := {}
		var last_color := {}
		for i in n:
			var p := _arrivals[i].split(":")
			seen[p[0]] = i
			last_color[p[0]] = p[1] if p.size() > 1 else ""
		var cands: Array = names.filter(func(m): return m != prev[0])
		var fresh: Array = cands.filter(func(m): return not seen.has(m))
		var pick: String = cands[0]
		if not fresh.is_empty():
			pick = fresh[rng.randi() % fresh.size()]
		else:
			var total := 0.0
			for m in cands:
				total += float(n - int(seen[m]))
			var r := rng.randf() * total
			for m in cands:
				r -= float(n - int(seen[m]))
				if r <= 0.0:
					pick = m
					break
		var cols: Array = (models()[pick]["yonler"]["sag_asagi"]["temiz"] as Dictionary).keys()
		var prev_col: String = prev[1] if prev.size() > 1 else ""
		var ok: Array = cols.filter(func(c): return c != last_color.get(pick, "") and c != prev_col)
		if ok.is_empty():
			ok = cols.filter(func(c): return c != last_color.get(pick, ""))
		if ok.is_empty():
			ok = cols
		_arrivals.append("%s:%s" % [pick, ok[rng.randi() % ok.size()]])
	return _arrivals[id - 1]


func setup(config: WashConfig, id: int, model_name: String, color_name: String, facing: String) -> void:
	cfg = config
	car_id = id
	var m: Dictionary = models()[model_name]
	model = model_name
	color = color_name if (m["yonler"]["sag_asagi"]["temiz"] as Dictionary).has(color_name) else (m["yonler"]["sag_asagi"]["temiz"] as Dictionary).keys()[0]
	length_m = float(m["uzunluk_m"])
	width_m = float(m["genislik_m"])
	height_m = float(m["yukseklik_m"])
	_rng.seed = 104729 * id + 3
	shadow = _layer()
	clean = _layer()
	if _boya_mat == null:
		_boya_mat = ShaderMaterial.new()
		_boya_mat.shader = BOYA_SHADER
	clean.material = _boya_mat
	dirt = _layer()
	_dirt_mat = ShaderMaterial.new()
	_dirt_mat.shader = DIRT_SHADER
	dirt.material = _dirt_mat
	_dirt_mat.set_shader_parameter("tint", DIRT_TINT)
	water = _layer()
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = WATER_SHADER
	_water_mat.set_shader_parameter("water_color", Color("2ad6f5"))   # clear bright water
	_water_mat.set_shader_parameter("band", 0.1)
	_water_mat.set_shader_parameter("strength", 2.0)
	water.material = _water_mat
	_foam_root = Node2D.new()
	add_child(_foam_root)
	_built = true
	face(facing)
	water_progress(-1.0)
	position = Iso.pv(world_pos)


func _layer() -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	add_child(s)
	return s


## Swap every layer to direction `new_yon` together, all aligned on the same reference point.
## blend = true cross-fades from the old direction to the new one (about 0.3 s) so a turn reads as a turn.
func face(new_yon: String, blend: bool = false) -> void:
	if new_yon == yon:
		return
	if blend and yon != "":
		_ghost_out()
	yon = new_yon
	var m: Dictionary = models()[model]
	var y: Dictionary = m["yonler"][yon]
	var dir: String = m["klasor"]
	_ref = Vector2(m["referans"][0], m["referans"][1])
	shadow.texture = load(_path(dir, y["golge"]))
	clean.texture = load(_path(dir, y["temiz"][color]))
	dirt.texture = load(_path(dir, y["kir"]))
	dirt.visible = not washed and not rinsed
	if _gloss:
		_sync_gloss.call_deferred()
	water.texture = load(_path(dir, y["maske"]))
	if blend:
		for s in [shadow, clean, dirt]:
			(s as Sprite2D).modulate.a = 0.0
			(s as Sprite2D).create_tween().tween_property(s, "modulate:a", 1.0, TURN_BLEND)
	for s in [shadow, clean, dirt, water]:
		(s as Sprite2D).offset = -_ref
	_mud_sync()
	_dirt_1x = dirt.texture
	_olcek15(dir, y)
	_sweep = y["supurme"]
	var size := Vector2(m["cerceve"][0], m["cerceve"][1])
	for mat in [_dirt_mat, _water_mat]:
		(mat as ShaderMaterial).set_shader_parameter("tex_size", size)
		(mat as ShaderMaterial).set_shader_parameter("origin_px", Vector2(_sweep["origin"][0], _sweep["origin"][1]))
		(mat as ShaderMaterial).set_shader_parameter("axis_px", Vector2(_sweep["axis"][0], _sweep["axis"][1]))
		(mat as ShaderMaterial).set_shader_parameter("t_min", float(_sweep["t_min"]))
		(mat as ShaderMaterial).set_shader_parameter("t_max", float(_sweep["t_max"]))
	if not _drops.is_empty():
		_rescatter_drops()
	turned.emit(self, yon)


const TURN_BLEND := 0.3


## Test only (Olcek15): show the 1.5x drawing of a layer at 1/1.5 scale, same reference point.
func _olcek15(dir: String, y: Dictionary) -> void:
	for pair in [[shadow, y["golge"]], [clean, y["temiz"][color]], [dirt, y["kir"]]]:
		var sp: Sprite2D = pair[0]
		var b := Olcek15.bilgi(_path(dir, pair[1]))
		if b.is_empty():
			sp.scale = Vector2.ONE
			continue
		sp.texture = load(b["dosya"])
		sp.scale = Vector2.ONE / Olcek15.OLCEK
		sp.offset = -Vector2(b["referans"][0], b["referans"][1])


static func _path(dir: String, f) -> String:
	var p := str(f)
	return p if p.begins_with("res://") else dir + p


## A snapshot of the old direction that fades out while the new one fades in.
func _ghost_out() -> void:
	var g := Node2D.new()
	for s in [shadow, clean, dirt]:
		var src := s as Sprite2D
		var c := Sprite2D.new()
		c.texture = src.texture
		c.centered = false
		c.offset = src.offset
		c.scale = src.scale
		if src.material:
			c.material = src.material.duplicate()
		g.add_child(c)
	add_child(g)
	move_child(g, 0)
	var tw := g.create_tween()
	tw.tween_property(g, "modulate:a", 0.0, TURN_BLEND)
	tw.tween_callback(g.queue_free)


## True when the four layers show the same direction and share one offset (for the run checks).
func layers_aligned() -> bool:
	for s in [shadow, clean, dirt, water]:
		var sp := s as Sprite2D
		if (sp.offset * sp.scale.x).distance_to(-_ref) > 0.6 or not sp.texture.resource_path.ends_with(yon + ".png"):
			return false
	# rainy-day mud: same frame and reference point as the dirt layer, made for this model and direction
	if _mud != null and _mud.visible:
		if _mud.offset.distance_to(-_ref) > 0.6 or _mud.texture != _mud_cache.get(model + "/" + yon + "#tex") or _mud.texture.get_size() != (_dirt_1x as Texture2D).get_size():
			return false
	return true


func set_world_pos(p: Vector2) -> void:
	var d := p - world_pos
	world_pos = p
	if not _built:
		return
	if auto_face and moving and d.length() > 0.0005:
		face("sag_asagi" if absf(d.x) >= absf(d.y) else "sol_asagi")
	position = Iso.pv(p)


## Sweep coordinate (0 = nose, 1 = rear) of a point in frame pixels, same formula as the shaders.
func _t_of(px: Vector2) -> float:
	var o := Vector2(_sweep["origin"][0], _sweep["origin"][1])
	var a := Vector2(_sweep["axis"][0], _sweep["axis"][1])
	var t := (px - o).dot(a) / a.dot(a)
	return (t - float(_sweep["t_min"])) / (float(_sweep["t_max"]) - float(_sweep["t_min"]))


func _mask_image() -> Image:
	var key := model + "/" + yon
	if not _masks.has(key):
		_masks[key] = water.texture.get_image()
	return _masks[key]


func foam_progress(f: float) -> void:
	if _plan.is_empty():
		var img := _mask_image()
		var tries := 0
		while _plan.size() < cfg.iso_foam_count and tries < 4000:
			tries += 1
			var px := Vector2(_rng.randi_range(0, img.get_width() - 1), _rng.randi_range(0, img.get_height() - 1))
			if img.get_pixelv(px).a < 0.6:
				continue
			var t := _t_of(px)
			if t < 0.18:
				continue   # the nose stays mostly clear, like the approved frame
			_plan.append({"px": px, "t": t, "order": 1.0 - t + _rng.randf_range(0.0, 0.3)})
		_plan.sort_custom(func(a, b): return a["order"] < b["order"])
	var target := int(round(clampf(f, 0.0, 1.0) * _plan.size()))
	while _spawned < target:
		var e: Dictionary = _plan[_spawned]
		var s := Sprite2D.new()
		s.texture = FOAM[_rng.randi_range(2, FOAM.size() - 1)]
		s.position = (e["px"] as Vector2) - _ref
		var k := _rng.randf_range(cfg.iso_foam_scale.x, cfg.iso_foam_scale.y) * Olcek15.merkezli(s)
		s.scale = Vector2.ONE * k * 0.2
		_foam_root.add_child(s)
		s.create_tween().tween_property(s, "scale", Vector2.ONE * k, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_stamps.append({"node": s, "t": e["t"], "gone": false})
		_spawned += 1


## w: water front in sweep units, nose (0) -> rear (1).
func water_progress(w: float) -> void:
	water_t = w
	_dirt_mat.set_shader_parameter("water_t", w)
	_water_mat.set_shader_parameter("water_t", w)
	for st in _stamps:
		if not st["gone"] and float(st["t"]) < w - 0.02:
			st["gone"] = true
			var n: Sprite2D = st["node"]
			var tw := n.create_tween()
			tw.tween_property(n, "modulate:a", 0.0, 0.2)
			tw.tween_callback(n.queue_free)


func finish_rinse() -> void:
	water_progress(1.25)
	# the wet sheen dries off so the clean paint shows its true colour
	var tw := water.create_tween()
	tw.tween_property(water, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func(): water.visible = false)


## CPU copy of the dirt shader: the strongest dirt alpha still visible (wheels included). 0 = fully clean.
## Optional t_lo/t_hi keep only pixels whose sweep coordinate lies in that range.
func visible_dirt_alpha(region: Rect2 = Rect2(), t_lo: float = -INF, t_hi: float = INF) -> float:
	var img: Image = _dirt_1x.get_image()
	var mx := 0.0
	var r := region if region.size != Vector2.ZERO else Rect2(Vector2.ZERO, img.get_size())
	for y in range(int(r.position.y), int(r.end.y), 2):
		for x in range(int(r.position.x), int(r.end.x), 2):
			var a := img.get_pixel(x, y).a
			if a <= 0.0:
				continue
			var t := _t_of(Vector2(x, y))
			if t < t_lo or t > t_hi:
				continue
			a *= smoothstep(water_t - 0.035, water_t + 0.004, t)
			mx = maxf(mx, a)
	return mx


## Frame-pixel rectangle around the near-side wheels (lower band of the frame) for the mud check.
func wheel_band() -> Rect2:
	var m: Dictionary = models()[model]
	var size := Vector2(m["cerceve"][0], m["cerceve"][1])
	return Rect2(Vector2(0, _ref.y - 40.0), Vector2(size.x, size.y - _ref.y + 40.0))


func sparkle(on: bool) -> void:
	if on and _sparkles.is_empty():
		for p in [Vector2(10, -150), Vector2(110, -70)]:
			var s := Sprite2D.new()
			s.texture = SPARKLE
			s.position = p
			add_child(s)
			_sparkles.append(s)
			var tw := s.create_tween().set_loops()
			tw.tween_property(s, "scale", Vector2.ONE * 0.6, 0.5)
			tw.tween_property(s, "scale", Vector2.ONE, 0.5)
	elif not on:
		for s in _sparkles:
			s.queue_free()
		_sparkles.clear()


## Ground footprint half extents in metres for the current direction.
func half_extents() -> Vector2:
	return Vector2(length_m, width_m) * 0.5 if yon == "sag_asagi" else Vector2(width_m, length_m) * 0.5


# ---------------------------------------------------------------- washing by hand (stage 1)
# Foam appears where the sponge touches, the water takes foam and dirt (wheel mud included) away where it
# touches, the cloth takes the drops away where it passes. All positions are pixels in the car's own frame.
const PAINT_SHADER: Shader = preload("res://shaders/dirt_paint.gdshader")
const BUBBLE: Texture2D = preload("res://assets/asama1/kabarcik.png")
const DROP: Texture2D = preload("res://assets/izometrik/sahne/su/su_damlasi.png")

## True once the car is clean: no dirt layer in any direction from then on.
var washed := false
## True from the end of the rinse: the dirt layer stays hidden in every direction (drying may happen elsewhere).
var rinsed := false
var _clean_img: Image
var _clean_tex: ImageTexture
var _clean_dirty := false
var _paint_mat: ShaderMaterial
var _hand_foam: Array = []      # {node, px}
var _drops: Array = []          # {node, px}
var _drop_root: Node2D
var foam_count := 0
## Market: tint of the sponge foam (shampoo) and the gloss layer added after a polish-shampoo wash.
var foam_tint := Color.WHITE
var _gloss: Sprite2D
## Near-side wheel positions along the car (metres from the centre), per model.
const WHEEL_L := {"hatchback": [-1.08, 1.08], "sehir_otomobili": [-0.86, 0.86], "servis_araci": [-1.2, 1.22]}
var drops_wiped := 0


func begin_hand_wash() -> void:
	var size := _dirt_1x.get_size()
	_clean_img = Image.create(int(size.x), int(size.y), false, Image.FORMAT_L8)
	_clean_tex = ImageTexture.create_from_image(_clean_img)
	_paint_mat = ShaderMaterial.new()
	_paint_mat.shader = PAINT_SHADER
	_paint_mat.set_shader_parameter("tint", DIRT_TINT)
	_paint_mat.set_shader_parameter("clean_mask", _clean_tex)
	_paint_mat.set_shader_parameter("fade", 1.0)
	dirt.material = _paint_mat
	if _mud != null:
		_mud_mat = ShaderMaterial.new()
		_mud_mat.shader = PAINT_SHADER
		_mud_mat.set_shader_parameter("tint", Color.WHITE)
		_mud_mat.set_shader_parameter("clean_mask", _clean_tex)
		_mud_mat.set_shader_parameter("fade", 1.0)
		_mud.material = _mud_mat
	water.visible = false
	_drop_root = Node2D.new()
	add_child(_drop_root)


## Screen point (world-node coordinates) -> pixel in the car's current frame.
func frame_px(screen: Vector2) -> Vector2:
	return screen - position + _ref


func on_car(px: Vector2) -> bool:
	var img := _mask_image()
	if px.x < 0 or px.y < 0 or px.x >= img.get_width() or px.y >= img.get_height():
		return false
	return img.get_pixelv(px).a > 0.5


## Sponge contact: a small or medium foam cluster (sometimes a few loose bubbles at its edge).
func sponge_at(px: Vector2) -> void:
	var p := px + Vector2(_rng.randf_range(-14, 14), _rng.randf_range(-10, 10))
	if not on_car(p):
		return
	var s := Sprite2D.new()
	s.texture = FOAM[_rng.randi_range(0, 2)]
	s.position = p - _ref
	s.rotation = _rng.randf_range(-0.5, 0.5)
	var k := _rng.randf_range(0.35, 0.72) * Olcek15.merkezli(s)
	s.scale = Vector2.ONE * k * 0.3
	s.modulate = foam_tint
	_foam_root.add_child(s)
	s.create_tween().tween_property(s, "scale", Vector2.ONE * k, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_hand_foam.append({"node": s, "px": p})
	foam_count += 1
	if _rng.randf() < 0.3:
		for i in _rng.randi_range(1, 2):
			var a := _rng.randf_range(0.0, TAU)
			var bp := p + Vector2(cos(a), sin(a) * 0.7) * _rng.randf_range(24, 42)
			if not on_car(bp):
				continue
			var b := Sprite2D.new()
			b.texture = BUBBLE
			b.position = bp - _ref
			b.scale = Vector2.ONE * _rng.randf_range(0.5, 1.0) * Olcek15.merkezli(b)
			_foam_root.add_child(b)
			_hand_foam.append({"node": b, "px": bp})


## Water contact: washes the dirt away under the brush, rinses the foam there, leaves a few drops.
func rinse_at(px: Vector2, r: float, leave_drop: bool = true) -> void:
	_paint(px, r)
	for f in _hand_foam:
		if (f["px"] as Vector2).distance_to(px) < r * 1.1 and is_instance_valid(f["node"]):
			_fade_free(f["node"], 0.15)
			f["node"] = null
	_hand_foam = _hand_foam.filter(func(f): return f["node"] != null)
	if leave_drop and _rng.randf() < 0.45:
		var p := px + Vector2(_rng.randf_range(-r, r), _rng.randf_range(-r * 0.6, r * 0.6))
		if on_car(p):
			var d := Sprite2D.new()
			d.texture = DROP
			d.position = p - _ref
			d.scale = Vector2.ONE * _rng.randf_range(0.45, 0.8) * Olcek15.merkezli(d)
			_drop_root.add_child(d)
			_drops.append({"node": d, "px": p})


## Cloth contact: drops under the cloth disappear.
func dry_at(px: Vector2, r: float) -> void:
	for d in _drops:
		if (d["px"] as Vector2).distance_to(px) < r and is_instance_valid(d["node"]):
			_fade_free(d["node"], 0.12)
			d["node"] = null
			drops_wiped += 1
	_drops = _drops.filter(func(d): return d["node"] != null)


## Share of the washable surface the water has actually touched (0..1).
func rinse_coverage() -> float:
	var img := _mask_image()
	var n := 0
	var hit := 0
	for y in range(0, img.get_height(), 3):
		for x in range(0, img.get_width(), 3):
			if img.get_pixel(x, y).a > 0.5:
				n += 1
				if _clean_img.get_pixel(x, y).r > 0.5:
					hit += 1
	return float(hit) / maxf(n, 1)


## End of the rinse: whatever foam or dirt the hose missed goes away quickly.
func end_rinse() -> void:
	rinsed = true
	for f in _hand_foam:
		if is_instance_valid(f["node"]):
			_fade_free(f["node"], 0.4)
	_hand_foam.clear()
	create_tween().tween_method(func(v): _paint_mat.set_shader_parameter("fade", v), 1.0, 0.0, 0.6)
	if _mud_mat != null:
		create_tween().tween_method(func(v): _mud_mat.set_shader_parameter("fade", v), 1.0, 0.0, 0.6)


## End of the drying: the last drops go, the car is clean for good.
func end_dry() -> void:
	for d in _drops:
		if is_instance_valid(d["node"]):
			_fade_free(d["node"], 0.3)
	_drops.clear()
	washed = true
	dirt.visible = false
	if _mud != null:
		_mud.visible = false


## Pixels (current frame) of the two wheels on the side the camera sees, front wheel first.
func near_wheel_px() -> Array:
	var out: Array = []
	var ls: Array = WHEEL_L.get(model, [-1.0, 1.0])
	for l in [ls[1], ls[0]]:
		var w := Vector3.ZERO
		match yon:
			"sag_yukari":
				w = Vector3(world_pos.x + width_m * 0.5, world_pos.y - float(l), 0.33)
			"sag_asagi":
				w = Vector3(world_pos.x + float(l), world_pos.y + width_m * 0.5, 0.33)
			_:
				w = Vector3(world_pos.x + width_m * 0.5, world_pos.y + float(l), 0.33)
		out.append(frame_px(Iso.p(w.x, w.y, w.z)))
	return out


## Wheel cleaner sprayed on one wheel: an orange foam patch. True when that wheel really had mud on it.
func wheel_cleaner_at(px: Vector2) -> bool:
	var img: Image = _dirt_1x.get_image()
	var muddy := false
	for dy in range(-10, 11, 4):
		for dx in range(-10, 11, 4):
			var q := Vector2i(px) + Vector2i(dx, dy)
			if q.x >= 0 and q.y >= 0 and q.x < img.get_width() and q.y < img.get_height() and img.get_pixelv(q).a > 0.15:
				muddy = true
			if _mud != null and q.x >= 0 and q.y >= 0 and q.x < img.get_width() and q.y < img.get_height() and _mud_image().get_pixelv(q).a > 0.3:
				muddy = true
	for i in 4:
		var s := Sprite2D.new()
		s.texture = FOAM[_rng.randi_range(0, 1)]
		s.position = px + Vector2(_rng.randf_range(-12, 12), _rng.randf_range(-10, 8)) - _ref
		s.scale = Vector2.ONE * _rng.randf_range(0.3, 0.45) * Olcek15.merkezli(s)
		s.modulate = Color(1.0, 0.78, 0.55)
		_foam_root.add_child(s)
		_hand_foam.append({"node": s, "px": px})
	return muddy


## Polish shampoo: a soft extra shine on the clean paint, kept through turns.
func add_gloss() -> void:
	if _gloss:
		return
	_gloss = Sprite2D.new()
	_gloss.centered = false
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_gloss.material = m
	_gloss.modulate = Color(0.0, 0.0, 0.0)
	add_child(_gloss)
	move_child(_gloss, clean.get_index() + 1)
	_sync_gloss()
	var tw := _gloss.create_tween()
	tw.tween_property(_gloss, "modulate", Color(0.34, 0.34, 0.34), 0.35)
	tw.tween_property(_gloss, "modulate", Color(0.16, 0.16, 0.16), 0.6)
	for p in [Vector2(-40, -120), Vector2(60, -60), Vector2(-90, -30)]:
		var st := Sprite2D.new()
		st.texture = SPARKLE
		st.position = p
		st.scale = Vector2.ONE * 0.8
		add_child(st)
		var t2 := st.create_tween().set_loops(3)
		t2.tween_property(st, "scale", Vector2.ONE * 0.4, 0.3)
		t2.tween_property(st, "scale", Vector2.ONE * 0.9, 0.3)
		st.create_tween().tween_callback(st.queue_free).set_delay(2.0)


func has_gloss() -> bool:
	return _gloss != null


func _sync_gloss() -> void:
	if _gloss:
		_gloss.texture = clean.texture
		_gloss.offset = clean.offset
		_gloss.scale = clean.scale


## After a turn the drops still on the body are spread over the new view of the car.
func _rescatter_drops() -> void:
	var img := _mask_image()
	for d in _drops:
		if not is_instance_valid(d["node"]):
			continue
		for k in 30:
			var p := Vector2(_rng.randf_range(0, img.get_width()), _rng.randf_range(0, img.get_height()))
			if on_car(p):
				d["px"] = p
				(d["node"] as Node2D).position = p - _ref
				break


func drops_left() -> int:
	return _drops.size()


func _fade_free(n: Node2D, t: float) -> void:
	var tw := n.create_tween()
	tw.tween_property(n, "modulate:a", 0.0, t)
	tw.tween_callback(n.queue_free)


func _paint(px: Vector2, r: float) -> void:
	var w := _clean_img.get_width()
	var h := _clean_img.get_height()
	for y in range(maxi(0, int(px.y - r)), mini(h, int(px.y + r) + 1)):
		for x in range(maxi(0, int(px.x - r)), mini(w, int(px.x + r) + 1)):
			var d := Vector2(x, y).distance_to(px)
			if d >= r:
				continue
			var v := 1.0 - smoothstep(r * 0.55, r, d)
			if v > _clean_img.get_pixel(x, y).r:
				_clean_img.set_pixel(x, y, Color(v, v, v))
	_clean_dirty = true


func _process(_delta: float) -> void:
	if _clean_dirty:
		_clean_tex.update(_clean_img)
		_clean_dirty = false


# ---------------------------------------------------------------- rainy day mud (Aşama 1 prototype)
# Cars that arrive in the rain carry heavier mud on the lower body, the wheel arches and the wheels. It shares the
# hand-wash clean mask with the dirt, so the water takes it away exactly where it touches.
var camurlu := false
var _mud: Sprite2D
var _mud_mat: ShaderMaterial
static var _mud_cache := {}
const MUD := Color(0.33, 0.22, 0.12)
const MUD_L := Color(0.47, 0.33, 0.19)


func camur_ekle() -> void:
	camurlu = true
	_mud = Sprite2D.new()
	_mud.name = "Camur"
	_mud.centered = false
	add_child(_mud)
	move_child(_mud, dirt.get_index() + 1)
	_mud_sync()


func _mud_sync() -> void:
	if _mud == null:
		return
	_mud.visible = not washed and not rinsed
	if not _mud.visible:
		return
	var key := model + "/" + yon
	if not _mud_cache.has(key + "#tex"):
		_mud_cache[key + "#tex"] = ImageTexture.create_from_image(_mud_image())
	_mud.texture = _mud_cache[key + "#tex"]
	_mud.offset = -_ref


## Mud for this model and direction: the lowest ~40 % of the silhouette in every column (lower body, arches,
## wheels), with a ragged upper edge and a few splashes above it. Same frame as the dirt layer.
func _mud_image() -> Image:
	var key := model + "/" + yon
	if _mud_cache.has(key):
		return _mud_cache[key]
	var mask := _mask_image()
	var w := mask.get_width()
	var h := mask.get_height()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var nz := FastNoiseLite.new()
	nz.seed = 5
	nz.frequency = 0.07
	var sp := FastNoiseLite.new()
	sp.seed = 9
	sp.frequency = 0.3
	for x in w:
		var top := -1
		var bot := -1
		for y in h:
			if mask.get_pixel(x, y).a > 0.5:
				if top < 0:
					top = y
				bot = y
		if top < 0:
			continue
		var band := maxf(14.0, (bot - top) * 0.42)
		for y in range(maxi(top, int(bot - band * 1.6)), bot + 1):
			if mask.get_pixel(x, y).a <= 0.5:
				continue
			var g := (y - (bot - band)) / band
			var n := nz.get_noise_2d(x, y) * 0.5 + 0.5
			var a := smoothstep(0.1, 0.7, g + (n - 0.5) * 0.8)
			if g < 0.15 and sp.get_noise_2d(x, y) > 0.55:
				a = maxf(a, 0.75)
			if a <= 0.02:
				continue
			img.set_pixel(x, y, Color(MUD.lerp(MUD_L, n), minf(a, 1.0) * 0.9))
	_mud_cache[key] = img
	return img


## Share of the mud the water has touched (0..1); 1 when the car has no mud.
func camur_temizlenen() -> float:
	if _mud == null or _clean_img == null:
		return 1.0
	var img := _mud_image()
	var n := 0
	var hit := 0
	for y in range(0, img.get_height(), 3):
		for x in range(0, img.get_width(), 3):
			if img.get_pixel(x, y).a > 0.25:
				n += 1
				if _clean_img.get_pixel(x, y).r > 0.5:
					hit += 1
	return float(hit) / maxf(n, 1)


## Average strength of dirt + mud over the lower body (the lowest 42 % of each column of the silhouette), 0..1,
## before any washing: how dirty the lower body looks. Used to compare dry and rainy cars of the same model.
func alt_kir_orani() -> float:
	var mask := _mask_image()
	var d: Image = _dirt_1x.get_image()
	var m: Image = _mud_image() if _mud != null else null
	var sum := 0.0
	var n := 0
	for x in range(0, mask.get_width(), 2):
		var top := -1
		var bot := -1
		for y in mask.get_height():
			if mask.get_pixel(x, y).a > 0.5:
				if top < 0:
					top = y
				bot = y
		if top < 0:
			continue
		var band := maxf(14.0, (bot - top) * 0.42)
		for y in range(int(bot - band), bot + 1, 2):
			if mask.get_pixel(x, y).a <= 0.5:
				continue
			var ad := minf(1.0, d.get_pixel(x, y).a * DIRT_TINT.a)
			var am := m.get_pixel(x, y).a if m != null else 0.0
			sum += 1.0 - (1.0 - ad) * (1.0 - am)
			n += 1
	return sum / maxf(n, 1)
