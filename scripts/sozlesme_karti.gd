class_name SozlesmeKarti
extends Control
## The shop contract: one compact card for İlk Dükkân (Adapazarı) and the second shop chosen on the map.
## The shop drawing, the district, the monthly rent, the deposit, what is paid today and "İmzala". When the balance
## is short the missing amount is shown and signing is off. Without rent contracts (the game's own economy) the
## card shows the one-time opening price instead of rent and deposit.
## İmzala: the money is taken and the lease stored at once, in one save (the onay callable, Save.kira_imzala);
## then a pen draws the character's signature. The button works once; closing the card during the animation
## changes nothing about the payment. imzalandi is sent once, when the pen finishes or the card closes.

signal imzalandi(no: int, ilce: String)
signal kapandi

const ART := "res://assets/arayuz/"
const INK := Color("1f2440")
const CREAM := Color("fbf4e4")
const PAPER := Color("fffdf6")
const YEL := Color("f6c533")
const RED := Color("d9483b")
const TEAL := Color("1f9e95")
const IMZA_SURE := 1.15

var config: WashConfig
var no := 0
var ilce := ""
var bilgi := {}
## Called on İmzala; returns true when the contract was signed (money taken, lease stored).
var onay: Callable
var imzali := false
var _imza_gonderildi := false
var _font: SystemFont
var _card: Panel
var _ad: Label
var _baslik: Label
var _satirlar: VBoxContainer
var _eksik: Label
var imzala_dugmesi: Button
var kapat_dugmesi: Button
var _imza_alani: Control
var _imza_cizgi: Line2D
var _kalem: Node2D
var _imza_yol: PackedVector2Array
var _imza_t := -1.0
var _imza_ok: Label


func _ready() -> void:
	name = "Sozlesme_Karti"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Segoe UI Black", "Arial Rounded MT Bold", "Trebuchet MS"])
	_font.font_weight = 900
	_build()
	_imza_yol = _imza_egrisi()
	get_viewport().size_changed.connect(_yerlesim)
	_yerlesim()
	visible = false
	set_process(false)


# ---------------------------------------------------------------- open / close
func ac(n: int, ad: String, b: Dictionary) -> void:
	no = n
	ilce = ad
	bilgi = b
	imzali = false
	_imza_gonderildi = false
	_imza_t = -1.0
	_imza_cizgi.clear_points()
	_kalem.visible = false
	_imza_ok.visible = false
	_ad.text = ad
	_baslik.text = _t("SOZLESME_BASLIK") if int(b["kira"]) > 0 else _t("SOZLESME_ACILIS")
	for c in _satirlar.get_children():
		_satirlar.remove_child(c)
		c.queue_free()
	if int(b["kira"]) > 0:
		_satir(_t("SOZLESME_KIRA"), para(int(b["kira"])) + _t("SOZLESME_AY"), false)
		_satir(_t("SOZLESME_DEPOZITO"), para(int(b["depozito"])), false)
	else:
		_satir(_t("SOZLESME_ACILIS_BEDELI"), para(int(b["toplam"])), false)
	var cizgi := ColorRect.new()
	cizgi.color = Color(INK, 0.25)
	cizgi.custom_minimum_size = Vector2(1, 4)
	_satirlar.add_child(cizgi)
	_satir(_t("SOZLESME_BUGUN"), para(int(b["toplam"])), true)
	guncelle()
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)
	print("[KM] sozlesme_karti acildi no=%d ilce=%s kira=%d depozito=%d toplam=%d bakiye=%d eksik=%d" % [no, ilce, b["kira"], b["depozito"], b["toplam"], Save.balance, eksik()])


func kapat() -> void:
	if not visible:
		return
	visible = false
	set_process(false)
	print("[KM] sozlesme_karti kapandi imzali=%s imza_bitti=%s" % [imzali, _imza_gonderildi])
	_imza_bitir()
	kapandi.emit()


func eksik() -> int:
	return maxi(0, int(bilgi.get("toplam", 0)) - Save.balance)


## The balance changed (income while the card is open): missing amount and the button follow.
func guncelle() -> void:
	if not visible and bilgi.is_empty():
		return
	var e := eksik()
	_eksik.visible = e > 0 and not imzali
	_eksik.text = "%s %s" % [_t("SOZLESME_EKSIK"), para(e)]
	imzala_dugmesi.disabled = e > 0 or imzali


func para(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return (config.para_simgesi if config != null else "") + s + out


# ---------------------------------------------------------------- signing
func _imzala() -> void:
	if imzali or eksik() > 0 or not onay.is_valid():
		return
	imzala_dugmesi.disabled = true
	if not bool(onay.call()):
		guncelle()
		return
	imzali = true
	_eksik.visible = false
	_imza_t = 0.0
	_kalem.visible = true
	set_process(true)


func _process(delta: float) -> void:
	if _imza_t < 0.0:
		return
	_imza_t += delta
	var k := clampf(_imza_t / IMZA_SURE, 0.0, 1.0)
	var n := int(roundf(k * (_imza_yol.size() - 1)))
	while _imza_cizgi.get_point_count() <= n:
		_imza_cizgi.add_point(_imza_yol[_imza_cizgi.get_point_count()])
	var tip := _imza_yol[n]
	_kalem.position = tip
	_kalem.rotation = -0.5 + sin(_imza_t * 30.0) * 0.06
	if k >= 1.0:
		_imza_t = -1.0
		_kalem.visible = false
		_imza_ok.visible = true
		set_process(false)
		_imza_bitir()
		get_tree().create_timer(0.7).timeout.connect(kapat)


func _imza_bitir() -> void:
	if imzali and not _imza_gonderildi:
		_imza_gonderildi = true
		imzalandi.emit(no, ilce)


## The character's signature: a quick looping cursive, then an underline flourish (signature-box coordinates).
func _imza_egrisi() -> PackedVector2Array:
	var pts := PackedVector2Array()
	var c := Curve2D.new()
	var ana := [Vector2(20, 70), Vector2(48, 22), Vector2(62, 74), Vector2(84, 40), Vector2(96, 72), Vector2(120, 30), Vector2(132, 18),
		Vector2(126, 74), Vector2(150, 50), Vector2(172, 70), Vector2(196, 36), Vector2(204, 70), Vector2(232, 44), Vector2(252, 66),
		Vector2(280, 30), Vector2(290, 70), Vector2(318, 52), Vector2(346, 64)]
	for i in ana.size():
		var p: Vector2 = ana[i]
		var t := Vector2(10, 0)
		c.add_point(p, -t, t)
	for i in 160:
		pts.append(c.sample_baked(c.get_baked_length() * i / 159.0))
	# the flourish under the name
	for i in 40:
		var u := i / 39.0
		pts.append(Vector2(lerpf(346, 40, u), 84 + sin(u * PI) * 8.0))
	return pts


# ---------------------------------------------------------------- build
func _t(key: String) -> String:
	return str(TranslationServer.translate(key))


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _box(bg: Color, border: Color, w: int, r: int, depth := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(w)
	sb.border_width_bottom = w + depth
	sb.set_corner_radius_all(r)
	return sb


func _satir(sol: String, sag: String, kalin: bool) -> void:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var a := _label(sol, 38 if kalin else 34, INK if kalin else Color(INK, 0.75))
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if kalin:
		var ic := TextureRect.new()
		ic.texture = load(ART + "banknot_orta.png")
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(58, 44)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
	row.add_child(_label(sag, 44 if kalin else 36, INK))
	h.add_child(row)
	_satirlar.add_child(h)


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(INK, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_card = Panel.new()
	var sb := _box(PAPER, INK, 7, 36)
	sb.shadow_color = Color(INK, 0.35)
	sb.shadow_size = 2
	sb.shadow_offset = Vector2(0, 10)
	_card.add_theme_stylebox_override("panel", sb)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)
	# header strip: the shop drawing on the left, title and district on the right
	var bant := Panel.new()
	bant.position = Vector2(7, 7)
	bant.size = Vector2(886, 240)
	var bs := _box(Color("dcefe9"), Color(0, 0, 0, 0), 0, 30)
	bs.corner_radius_bottom_left = 0
	bs.corner_radius_bottom_right = 0
	bant.add_theme_stylebox_override("panel", bs)
	bant.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(bant)
	var resim := TextureRect.new()
	resim.texture = load(ART + "sozlesme_dukkan.png")
	resim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	resim.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	resim.position = Vector2(24, 18)
	resim.size = Vector2(250, 220)
	resim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(resim)
	_baslik = _label("", 30, TEAL)
	_baslik.position = Vector2(300, 50)
	_card.add_child(_baslik)
	_ad = _label("", 72, INK)
	_ad.position = Vector2(296, 86)
	_card.add_child(_ad)
	kapat_dugmesi = Button.new()
	kapat_dugmesi.name = "Sozlesme_Kapat"
	kapat_dugmesi.text = "×"
	kapat_dugmesi.focus_mode = Control.FOCUS_NONE
	kapat_dugmesi.add_theme_font_override("font", _font)
	kapat_dugmesi.add_theme_font_size_override("font_size", 60)
	for st in ["font_color", "font_hover_color", "font_pressed_color"]:
		kapat_dugmesi.add_theme_color_override(st, INK)
	kapat_dugmesi.add_theme_stylebox_override("normal", _box(CREAM, INK, 5, 48))
	kapat_dugmesi.add_theme_stylebox_override("hover", _box(CREAM.lightened(0.3), INK, 5, 48))
	kapat_dugmesi.add_theme_stylebox_override("pressed", _box(CREAM.darkened(0.06), INK, 5, 48))
	kapat_dugmesi.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	kapat_dugmesi.position = Vector2(800, 22)
	kapat_dugmesi.size = Vector2(80, 80)
	kapat_dugmesi.tooltip_text = _t("BTN_KAPAT")
	kapat_dugmesi.pressed.connect(kapat)
	_card.add_child(kapat_dugmesi)
	# amounts
	_satirlar = VBoxContainer.new()
	_satirlar.position = Vector2(48, 272)
	_satirlar.size = Vector2(804, 0)
	_satirlar.custom_minimum_size = Vector2(804, 0)
	_satirlar.add_theme_constant_override("separation", 12)
	_satirlar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_satirlar)
	_eksik = _label("", 36, RED)
	_eksik.position = Vector2(48, 530)
	_eksik.size = Vector2(804, 50)
	_eksik.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_card.add_child(_eksik)
	# signature box (left) and the sign button (right)
	_imza_alani = Panel.new()
	_imza_alani.add_theme_stylebox_override("panel", _box(Color.WHITE, Color(INK, 0.35), 3, 18))
	_imza_alani.position = Vector2(40, 592)
	_imza_alani.size = Vector2(390, 120)
	_imza_alani.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_imza_alani.clip_contents = true
	_card.add_child(_imza_alani)
	var il := _label(_t("SOZLESME_IMZA"), 22, Color(INK, 0.45))
	il.position = Vector2(14, 6)
	_imza_alani.add_child(il)
	_imza_cizgi = Line2D.new()
	_imza_cizgi.width = 5.0
	_imza_cizgi.default_color = Color("23347a")
	_imza_cizgi.joint_mode = Line2D.LINE_JOINT_ROUND
	_imza_cizgi.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_imza_cizgi.end_cap_mode = Line2D.LINE_CAP_ROUND
	_imza_cizgi.antialiased = true
	_imza_alani.add_child(_imza_cizgi)
	_kalem = _kalem_ciz()
	_kalem.visible = false
	_imza_alani.add_child(_kalem)
	_imza_ok = _label("✓ " + _t("SOZLESME_IMZALANDI"), 30, Color("2f9e4c"))
	_imza_ok.position = Vector2(470, 640)
	_imza_ok.visible = false
	_card.add_child(_imza_ok)
	imzala_dugmesi = Button.new()
	imzala_dugmesi.name = "Imzala"
	imzala_dugmesi.text = _t("BTN_IMZALA")
	imzala_dugmesi.focus_mode = Control.FOCUS_NONE
	imzala_dugmesi.add_theme_font_override("font", _font)
	imzala_dugmesi.add_theme_font_size_override("font_size", 54)
	for st in ["font_color", "font_hover_color", "font_pressed_color"]:
		imzala_dugmesi.add_theme_color_override(st, INK)
	imzala_dugmesi.add_theme_color_override("font_disabled_color", Color(INK, 0.4))
	for st in ["normal", "hover", "pressed", "disabled"]:
		var c: Color = {"normal": YEL, "hover": YEL.lightened(0.12), "pressed": YEL.darkened(0.08), "disabled": Color("dfe3ee")}[st]
		var k := ParlakKutu.yap(c, Color("b9c1d3") if st == "disabled" else Color("d8921a"), 3 if st == "pressed" else 10, 30, 0)
		k.cizgi_px = 6
		k.cizgi = Color(INK, 0.5) if st == "disabled" else INK
		imzala_dugmesi.add_theme_stylebox_override(st, k)
	imzala_dugmesi.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	imzala_dugmesi.position = Vector2(460, 600)
	imzala_dugmesi.size = Vector2(400, 116)
	imzala_dugmesi.pressed.connect(_imzala)
	_card.add_child(imzala_dugmesi)


## A small fountain pen: ink body, gold band, nib at the origin (the tip draws the line).
func _kalem_ciz() -> Node2D:
	var n := Node2D.new()
	var govde := Polygon2D.new()
	govde.polygon = PackedVector2Array([Vector2(6, -14), Vector2(70, -78), Vector2(82, -66), Vector2(18, -2)])
	govde.color = Color("2a3b8f")
	n.add_child(govde)
	var bant := Polygon2D.new()
	bant.polygon = PackedVector2Array([Vector2(14, -22), Vector2(22, -30), Vector2(34, -18), Vector2(26, -10)])
	bant.color = YEL
	n.add_child(bant)
	var uc := Polygon2D.new()
	uc.polygon = PackedVector2Array([Vector2(0, 0), Vector2(6, -14), Vector2(18, -2)])
	uc.color = Color("c9ced8")
	n.add_child(uc)
	var hat := Line2D.new()
	hat.points = PackedVector2Array([Vector2(0, 0), Vector2(6, -14), Vector2(70, -78), Vector2(82, -66), Vector2(18, -2), Vector2(0, 0)])
	hat.width = 3.0
	hat.default_color = INK
	n.add_child(hat)
	return n


func _yerlesim() -> void:
	var vp := get_viewport().get_visible_rect().size
	position = Vector2.ZERO
	size = vp
	var cs := Vector2(900, 740)
	_card.size = cs
	_card.position = Vector2((vp.x - cs.x) * 0.5, (vp.y - cs.y) * 0.5)


func _gui_input(event: InputEvent) -> void:
	# a tap on the dimmed area outside the card does nothing (the card closes only with ×)
	if event is InputEventMouseButton:
		accept_event()
