class_name Olcek15
## Test only: with the environment variable YUKSEK15 set, some pieces (the pocket car's rear view, the
## worker, foam, bubbles, drops) are drawn from 1.5x drawings at 1/1.5 scale: the same size on screen,
## 1.5 times as many pixels. Game logic (masks, wheels, painting) keeps using the 1x textures.
## The drawings and the map live in res://assets/deneme_15x/ (not in the normal package).

const OLCEK := 1.5
const HARITA := "res://assets/deneme_15x/olcek.json"
static var _durum := -1
static var _dokular: Dictionary = {}


static func aktif() -> bool:
	if _durum < 0:
		_durum = 0
		if OS.get_environment("YUKSEK15") != "" and FileAccess.file_exists(HARITA):
			_dokular = Iso.load_json(HARITA)["dokular"]
			_durum = 1
			print("[KM] olcek15: %d yüksek çözünürlüklü doku etkin" % _dokular.size())
	return _durum == 1


## The 1.5x entry for a 1x texture path ({} when there is none or the test is off).
static func bilgi(yol: String) -> Dictionary:
	if not aktif():
		return {}
	return _dokular.get(yol, {})


## For a centred sprite: swaps in the 1.5x texture if there is one; returns the factor its scale must take.
static func merkezli(s: Sprite2D) -> float:
	if s.texture == null:
		return 1.0
	var b := bilgi(s.texture.resource_path)
	if b.is_empty():
		return 1.0
	s.texture = load(b["dosya"])
	return 1.0 / OLCEK
