class_name KaldirimWorker
extends Node2D
## A worker on the Kaldırım street, used for the drying helper of "Aşama 2 · Mahalle Noktası".
## Pose sprites are drawn facing left and mirrored around the feet; the worker walks along world points
## (metres) with a small bounce, like the first worker in asama1_kaldirim.gd.

var parts: Dictionary = {}
var dir := ""
var prefix := ""
var pos := Vector2.ZERO
var pose := ""
var left := true
var sprite: Sprite2D
var moving := false
## Previous cloth contact (frame pixels), so a fast pass leaves no gaps whatever the frame rate.
var last_px := Vector2(-1, -1)
var _path: Array = []
var _len := 0.0
var _s := 0.0
var _speed := 1.6


func setup(p_parts: Dictionary, p_dir: String, p_prefix: String) -> void:
	parts = p_parts
	dir = p_dir
	prefix = p_prefix
	sprite = Sprite2D.new()
	sprite.centered = false
	add_child(sprite)


func place(p: Vector2) -> void:
	pos = p
	position = Iso.pv(p)


func set_pose(name: String, face_left: bool) -> void:
	if name == pose and face_left == left:
		return
	pose = name
	left = face_left
	var file := prefix + name + ".png"
	var info: Dictionary = parts[file]
	sprite.texture = load(dir + file)
	var feet := Vector2(info["ayak_sprite"][0], info["ayak_sprite"][1])
	var w := float(info["boyut"][0])
	sprite.flip_h = not face_left
	sprite.offset = Vector2(-feet.x if face_left else -(w - feet.x), -feet.y)


## Length of a walk from where the worker stands through `points`.
func path_length(points: Array) -> float:
	var l := 0.0
	var prev := pos
	for p in points:
		l += prev.distance_to(p)
		prev = p
	return l


func walk(points: Array, speed: float) -> void:
	_path = [pos] + points
	_len = path_length(points)
	_s = 0.0
	_speed = speed
	moving = true


func step(delta: float, t: float) -> void:
	if not moving:
		sprite.position.y = 0.0
		return
	_s = minf(_s + _speed * delta, _len)
	var s := _s
	for i in range(1, _path.size()):
		var a: Vector2 = _path[i - 1]
		var b: Vector2 = _path[i]
		var seg := a.distance_to(b)
		if s <= seg or i == _path.size() - 1:
			place(a.lerp(b, clampf(s / maxf(seg, 0.001), 0.0, 1.0)))
			break
		s -= seg
	sprite.position.y = -absf(sin(t * 9.0)) * 4.0
	if _s >= _len:
		moving = false
