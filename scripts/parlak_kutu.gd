class_name ParlakKutu
extends StyleBox
## A pressable button face: a dark lower edge (the button's thickness), the coloured top, a thin ink outline and a
## thin light line along the top (the "shine"). Used by every button so they read as one family.
## derinlik = height of the dark lower edge in px (0 = a flat face, e.g. pressed).

var renk := Color("3565ed")
var kenar := Color("2348ba")
var cizgi := Color("1f2440")
var cizgi_px := 4
var derinlik := 8
var yaricap := 22
var isik := 0.38


static func yap(r: Color, k: Color, d: int = 8, yc: int = 22, pad: float = 10.0) -> ParlakKutu:
	var s := ParlakKutu.new()
	s.renk = r
	s.kenar = k
	s.derinlik = d
	s.yaricap = yc
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6 + d
	return s


func _flat(c: Color, line: int, r: int) -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.bg_color = c
	f.border_color = cizgi
	f.set_border_width_all(line)
	f.set_corner_radius_all(r)
	f.anti_aliasing = true
	return f


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	# 1) the whole button in the dark edge colour, with the ink outline
	_flat(kenar, cizgi_px, yaricap).draw(to_canvas_item, rect)
	# 2) the coloured face, lifted by the depth
	var face := Rect2(rect.position, Vector2(rect.size.x, maxf(rect.size.y - derinlik, yaricap)))
	_flat(renk, cizgi_px, yaricap).draw(to_canvas_item, face)
	# 3) the thin top light: a soft white band just inside the top edge
	var ins := float(cizgi_px) + 4.0
	var band := Rect2(face.position + Vector2(ins + yaricap * 0.35, ins), Vector2(face.size.x - 2.0 * (ins + yaricap * 0.35), clampf(face.size.y * 0.16, 4.0, 10.0)))
	if band.size.x > 8.0:
		var hl := StyleBoxFlat.new()
		hl.bg_color = Color(1, 1, 1, isik)
		hl.set_corner_radius_all(int(band.size.y * 0.5))
		hl.anti_aliasing = true
		hl.draw(to_canvas_item, band)
