class_name CarRig
extends Node2D
## One car on the street: shadow + clean car + dirt + foam (clipped to the wash mask)
## + water sheen + spray. The four car PNGs share the 1012x720 frame described in
## res://assets/yerlesim.json; they are children of this node, so they stay aligned
## and are scaled together onto the wide street.

const LAYOUT_PATH := "res://assets/yerlesim.json"
const TEX_CLEAN: Texture2D = preload("res://assets/araba_temiz.png")
const TEX_SHADOW: Texture2D = preload("res://assets/araba_golge.png")
const TEX_DIRT: Texture2D = preload("res://assets/araba_kir.png")
## Imported as an Image (see the .import file) so its pixels can be read in exports too.
const MASK_IMAGE: Image = preload("res://assets/araba_yikama_maskesi.png")
const FOAM_TEXTURES: Array[Texture2D] = [
	preload("res://assets/kopuk/kopuk_kucuk_01.png"),
	preload("res://assets/kopuk/kopuk_kucuk_02.png"),
	preload("res://assets/kopuk/kopuk_orta_01.png"),
	preload("res://assets/kopuk/kopuk_orta_02.png"),
	preload("res://assets/kopuk/kopuk_buyuk_01.png"),
	preload("res://assets/kopuk/kopuk_surme_01.png"),
	preload("res://assets/kopuk/kopuk_serpinti_01.png"),
]
const DIRT_SHADER: Shader = preload("res://shaders/dirt_wash.gdshader")
const WATER_SHADER: Shader = preload("res://shaders/water_sheen.gdshader")
const SHADOW_SHADER: Shader = preload("res://shaders/shadow_fade.gdshader")
const SWEEP_BUCKETS := 24

static var _geo: Dictionary = {}

var cfg: WashConfig
var car_id := 0
var world_pos: Vector2 = Vector2.ZERO: set = set_world_pos   # (x along the street, y across it) in metres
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
var _foam_clip: Sprite2D
var _spray: CPUParticles2D
var _rng := RandomNumberGenerator.new()
var _foam_plan: Array[Dictionary] = []
var _stamps: Array[Dictionary] = []
var _spawned := 0


## Layout + wash-mask analysis, computed once and shared by every car.
static func geometry() -> Dictionary:
	if not _geo.is_empty():
		return _geo
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
	var cam: Dictionary = data["camera"]
	var yaw := deg_to_rad(float(cam["yaw_deg"]))
	var pitch := deg_to_rad(float(cam["pitch_deg"]))
	var concept_scale := float(cam["scale_px_per_m"])
	var wo: Array = cam["world_origin_px"]
	var frames := {}
	for l in data["layers"]:
		frames[l["file"]] = l
	var car: Dictionary = frames["araba_temiz.png"]
	var top_left := Vector2(float(car["top_left"][0]), float(car["top_left"][1]))
	var size := Vector2(float(car["size"][0]), float(car["size"][1]))
	for f in ["araba_golge.png", "araba_kir.png", "araba_yikama_maskesi.png"]:
		var other: Dictionary = frames[f]
		var otl := Vector2(float(other["top_left"][0]), float(other["top_left"][1]))
		var osz := Vector2(float(other["size"][0]), float(other["size"][1]))
		if otl != top_left or osz != size:
			push_error("yerlesim.json: %s araba_temiz.png ile aynı karede değil" % f)
	# screen directions of world X (along the street), Y (toward the building), Z (up)
	var unit_x := Vector2(cos(yaw), -sin(yaw) * sin(pitch))
	var unit_y := Vector2(-sin(yaw), -cos(yaw) * sin(pitch))
	var unit_z := Vector2(0.0, -cos(pitch))
	var origin := Vector2(float(wo[0]), float(wo[1])) - top_left
	# wash sweep runs left -> right across the car frame (nose -> tail on screen)
	var sweep_origin := Vector2.ZERO
	var sweep_axis := Vector2(1.0, 0.0)

	var img: Image = MASK_IMAGE.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var pts := PackedVector2Array()
	var ts := PackedFloat32Array()
	var tmin := INF
	var tmax := -INF
	for y in range(0, img.get_height(), 3):
		for x in range(0, img.get_width(), 3):
			if img.get_pixel(x, y).a > 0.9:
				var p := Vector2(x, y)
				var t := (p - sweep_origin).dot(sweep_axis)
				pts.append(p)
				ts.append(t)
				tmin = minf(tmin, t)
				tmax = maxf(tmax, t)
	var sums: Array[Vector2] = []
	var counts: Array[int] = []
	for i in SWEEP_BUCKETS:
		sums.append(Vector2.ZERO)
		counts.append(0)
	for i in pts.size():
		ts[i] = (ts[i] - tmin) / (tmax - tmin)
		var b := clampi(int(ts[i] * SWEEP_BUCKETS), 0, SWEEP_BUCKETS - 1)
		sums[b] += pts[i]
		counts[b] += 1
	var centroids: Array[Vector2] = []
	for i in SWEEP_BUCKETS:
		centroids.append(sums[i] / maxi(counts[i], 1))

	var mask_mip := img.duplicate()
	mask_mip.generate_mipmaps()
	var drop := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	for y in 24:
		for x in 24:
			var d := Vector2(x - 11.5, y - 11.5).length() / 11.5
			drop.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d * d, 0.0, 1.0)))

	_geo = {
		"concept_scale": concept_scale, "unit_x": unit_x, "unit_y": unit_y, "unit_z": unit_z,
		"frame_top_left": top_left, "frame_size": size, "origin": origin, "sweep_origin": sweep_origin, "sweep_axis": sweep_axis,
		"t_min": tmin, "t_max": tmax, "points": pts, "sweep": ts, "centroids": centroids,
		"mask_tex": ImageTexture.create_from_image(mask_mip), "drop_tex": ImageTexture.create_from_image(drop),
	}
	print("[KM] layout frame=%s size=%s mask_samples=%d sweep_px=[%.0f..%.0f]" % [top_left, size, pts.size(), tmin, tmax])
	return _geo


## World metres -> pixel on the wide street background.
static func project_bg(config: WashConfig, v: Vector3) -> Vector2:
	var g := geometry()
	var u: Vector2 = g["unit_x"] * v.x + g["unit_y"] * v.y + g["unit_z"] * v.z
	return config.bg_world_origin_px + u * config.bg_scale_px_per_m


func setup(config: WashConfig, id: int) -> void:
	cfg = config
	car_id = id
	_rng.seed = 7919 * id + 17
	var g := geometry()
	scale = Vector2.ONE * (cfg.bg_scale_px_per_m / float(g["concept_scale"]))
	var shadow_mat := ShaderMaterial.new()
	shadow_mat.shader = SHADOW_SHADER
	_layer(TEX_SHADOW, shadow_mat)
	_layer(TEX_CLEAN)
	_dirt_mat = _sweep_material(DIRT_SHADER)
	_layer(TEX_DIRT, _dirt_mat)
	_foam_clip = _layer(g["mask_tex"])
	_foam_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_water_mat = _sweep_material(WATER_SHADER)
	_layer(g["mask_tex"], _water_mat)
	_spray = CPUParticles2D.new()
	_spray.emitting = false
	_spray.amount = 70
	_spray.lifetime = 0.55
	_spray.texture = g["drop_tex"]
	_spray.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_spray.emission_sphere_radius = 55.0
	_spray.direction = Vector2(-0.35, 1.0)
	_spray.spread = 30.0
	_spray.initial_velocity_min = 140.0
	_spray.initial_velocity_max = 320.0
	_spray.gravity = Vector2(0, 1500)
	_spray.scale_amount_min = 0.35
	_spray.scale_amount_max = 0.9
	_spray.color = Color(0.86, 0.95, 1.0, 0.85)
	add_child(_spray)
	_plan_foam()
	set_world_pos(world_pos)


func set_world_pos(p: Vector2) -> void:
	world_pos = p
	if cfg == null:
		return
	var g := geometry()
	var on_street: Vector2 = (g["unit_x"] * p.x + g["unit_y"] * p.y) * cfg.bg_scale_px_per_m
	position = cfg.bg_world_origin_px + on_street - (g["origin"] as Vector2) * scale.x
	z_index = depth_z(p + Vector2(2.0, 0.87))


## Draw order for anything on the street: farther from the camera = lower z.
static func depth_z(p: Vector2) -> int:
	return -int(round((p.x * 0.5878 + p.y * 0.809) * 10.0))


## f in 0..1 — foam spreads front to back, a few stamps at a time.
func foam_progress(f: float) -> void:
	var target := int(round(clampf(f, 0.0, 1.0) * _foam_plan.size()))
	while _spawned < target:
		_spawn_stamp(_foam_plan[_spawned])
		_spawned += 1


## w in 0..1 — position of the water front along the car (nose -> tail).
func water_progress(w: float) -> void:
	water_t = w
	_dirt_mat.set_shader_parameter("water_t", w)
	_water_mat.set_shader_parameter("water_t", w)
	for st in _stamps:
		if not st["gone"] and float(st["t"]) < w - 0.01:
			st["gone"] = true
			var n: Sprite2D = st["node"]
			var tw := n.create_tween()
			tw.tween_property(n, "modulate:a", 0.0, 0.25)
			tw.tween_callback(n.queue_free)
	_spray.position = _front_local()
	_spray.emitting = w >= -0.02 and w <= 1.0


func finish_rinse() -> void:
	water_progress(1.25)
	_spray.emitting = false


func is_clean() -> bool:
	return water_t >= 1.0


## Where the water currently hits the car, in canvas coordinates (for the hose jet).
func front_point_global() -> Vector2:
	return to_global(_front_local())


func _front_local() -> Vector2:
	var c: Array = geometry()["centroids"]
	var i := clampi(int(clampf(water_t, 0.0, 0.999) * SWEEP_BUCKETS), 0, SWEEP_BUCKETS - 1)
	return c[i]


func _layer(tex: Texture2D, mat: Material = null) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	if mat:
		s.material = mat
	add_child(s)
	return s


func _sweep_material(shader: Shader) -> ShaderMaterial:
	var g := geometry()
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("tex_size", g["frame_size"])
	m.set_shader_parameter("origin_px", g["sweep_origin"])
	m.set_shader_parameter("axis_px", g["sweep_axis"])
	m.set_shader_parameter("t_min", g["t_min"])
	m.set_shader_parameter("t_max", g["t_max"])
	m.set_shader_parameter("water_t", -1.0)
	return m


func _plan_foam() -> void:
	var g := geometry()
	var pts: PackedVector2Array = g["points"]
	var ts: PackedFloat32Array = g["sweep"]
	for i in cfg.foam_stamp_count:
		var k := _rng.randi_range(0, pts.size() - 1)
		_foam_plan.append({"pos": pts[k], "t": ts[k], "order": ts[k] + _rng.randf_range(0.0, 0.22)})
	_foam_plan.sort_custom(func(a, b): return a["order"] < b["order"])


func _spawn_stamp(entry: Dictionary) -> void:
	var s := Sprite2D.new()
	s.texture = FOAM_TEXTURES[_rng.randi_range(0, FOAM_TEXTURES.size() - 1)]
	s.position = entry["pos"] + Vector2(_rng.randf_range(-8, 8), _rng.randf_range(-8, 8))
	s.rotation = _rng.randf_range(-0.5, 0.5)
	var k := _rng.randf_range(cfg.foam_stamp_scale.x, cfg.foam_stamp_scale.y)
	s.scale = Vector2.ONE * k * 0.2
	_foam_clip.add_child(s)
	var tw := s.create_tween()
	tw.tween_property(s, "scale", Vector2.ONE * k, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_stamps.append({"node": s, "t": entry["t"], "gone": false})
