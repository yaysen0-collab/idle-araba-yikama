class_name TopCar
extends Node2D
## One car seen from straight above (nose pointing down the road).
## Layers: shadow, clean paint, dirt (wiped by the water front), foam stamps
## (clipped to the car), turquoise water band. All sprites share one 240x360 frame.

const TEX_CLEAN: Texture2D = preload("res://assets/ustten/araba_temiz.png")
const TEX_DIRTY: Texture2D = preload("res://assets/ustten/araba_kirli.png")
const TEX_SHADOW: Texture2D = preload("res://assets/ustten/araba_golge.png")
const FOAM: Array[Texture2D] = [
	preload("res://assets/ustten/kopuk_1.png"),
	preload("res://assets/ustten/kopuk_2.png"),
	preload("res://assets/ustten/kopuk_3.png"),
	preload("res://assets/ustten/kopuk_4.png"),
]
const DIRT_SHADER: Shader = preload("res://shaders/dirt_wash.gdshader")
const WATER_SHADER: Shader = preload("res://shaders/water_sheen.gdshader")
const FRAME := Vector2(240, 360)
## Body runs from y=22 (rear) to y=338 (nose) inside the frame; the wash sweeps nose -> rear.
const BODY_TOP := 22.0
const BODY_BOTTOM := 338.0

var cfg: WashConfig
var car_id := 0
var world_pos: Vector2 = Vector2.ZERO: set = set_world_pos   # canvas pixels (1080x1920)
# routing state, owned by business.gd
var state := ""
var spot := ""
var moving := false
var paid := false
var finished_at := 0.0
var dried_wait := -1.0
var water_t := -1.0

var _dirt_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _clip: Sprite2D
var _rng := RandomNumberGenerator.new()
var _plan: Array[Dictionary] = []
var _stamps: Array[Dictionary] = []
var _spawned := 0
var _last := Vector2.ZERO


func setup(config: WashConfig, id: int) -> void:
	cfg = config
	car_id = id
	_rng.seed = 104729 * id + 3
	var shadow := _sprite(TEX_SHADOW)
	shadow.z_index = -1
	_sprite(TEX_CLEAN)
	_dirt_mat = _sweep(DIRT_SHADER)
	_sprite(TEX_DIRTY, _dirt_mat)
	_clip = _sprite(TEX_CLEAN)
	_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_water_mat = _sweep(WATER_SHADER)
	_sprite(TEX_CLEAN, _water_mat)
	for i in cfg.foam_stamp_count:
		var p := Vector2(_rng.randf_range(-78, 78), _rng.randf_range(-132, 132))
		var t := (BODY_BOTTOM - (p.y + FRAME.y * 0.5)) / (BODY_BOTTOM - BODY_TOP)
		_plan.append({"pos": p, "t": t, "order": t + _rng.randf_range(0.0, 0.25)})
	_plan.sort_custom(func(a, b): return a["order"] < b["order"])
	set_world_pos(world_pos)
	_last = world_pos


func set_world_pos(p: Vector2) -> void:
	world_pos = p
	position = p
	z_index = int(p.y / 10.0)


func _process(_delta: float) -> void:
	# lean gently into turns while driving, straighten when parked
	var v := world_pos - _last
	_last = world_pos
	var target := 0.0
	if v.length() > 0.5:
		target = clampf(atan2(-v.x, v.y), -0.6, 0.6)
	rotation = lerp_angle(rotation, target, 0.18)


func foam_progress(f: float) -> void:
	var target := int(round(clampf(f, 0.0, 1.0) * _plan.size()))
	while _spawned < target:
		var e: Dictionary = _plan[_spawned]
		var s := Sprite2D.new()
		s.texture = FOAM[_rng.randi_range(0, FOAM.size() - 1)]
		s.position = e["pos"]
		s.rotation = _rng.randf_range(-0.4, 0.4)
		var k := _rng.randf_range(cfg.foam_stamp_scale.x, cfg.foam_stamp_scale.y) * 0.55
		s.scale = Vector2.ONE * k * 0.2
		_clip.add_child(s)
		s.create_tween().tween_property(s, "scale", Vector2.ONE * k, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_stamps.append({"node": s, "t": e["t"], "gone": false})
		_spawned += 1


## w in 0..1: water front position, nose (0) -> rear (1).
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


func is_clean() -> bool:
	return water_t >= 1.0


## Where the water front currently crosses the car's side (canvas coords); side = -1 left, 1 right.
func front_point_global(side: int = -1) -> Vector2:
	var y := BODY_BOTTOM - clampf(water_t, 0.0, 1.0) * (BODY_BOTTOM - BODY_TOP) - FRAME.y * 0.5
	return to_global(Vector2(side * 92.0, y))


func _sprite(tex: Texture2D, mat: Material = null) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	if mat:
		s.material = mat
	add_child(s)
	return s


func _sweep(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("tex_size", FRAME)
	m.set_shader_parameter("origin_px", Vector2(0, FRAME.y))
	m.set_shader_parameter("axis_px", Vector2(0, -1))
	m.set_shader_parameter("t_min", FRAME.y - BODY_BOTTOM)
	m.set_shader_parameter("t_max", FRAME.y - BODY_TOP)
	m.set_shader_parameter("water_t", -1.0)
	if shader == WATER_SHADER:
		m.set_shader_parameter("water_color", Color("33c6bd"))
		m.set_shader_parameter("band", 0.1)
		m.set_shader_parameter("strength", 1.9)
	return m
