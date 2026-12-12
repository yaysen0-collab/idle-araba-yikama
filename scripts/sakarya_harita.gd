class_name SakaryaHarita
extends Control
## The Sakarya district map: a flat, front-on, full-screen map in the game's colours, opened from the HUD's map
## button. Top: "Sakarya" and the Dükkân n/3 counter, × at the top right. Tapping a district highlights it and
## opens a small card at the bottom: the district's name, the banknote with its opening price, and the customer
## icon with its demand stars out of 5 (expected customer density; the business's own reputation % is separate).
## Adapazarı always shows the home (Ev) marker; once İlk Dükkân is open it gets its own shop icon. The home is
## not a shop and does not count. Tapping a district costs nothing: buying a shop there comes in a later round.
## Geometry: assets/harita/sakarya_ilceler.json (shared corners, simplified borders). Prices and demand:
## WashConfig.harita_ilceleri (one setting).

signal kapandi
signal ilce_secildi(ad: String)
## The card's "Dükkânı Aç" (open the second shop in this district) and switching to an open shop.
signal dukkan_ac_istendi(ilce: String)
signal dukkan_gec_istendi(no: int)

const ART := "res://assets/arayuz/"
const GEO := "res://assets/harita/sakarya_ilceler.json"
const INK := Color("1f2440")
const CREAM := Color("fbf4e4")
const BG := Color("dcefe9")
const ON_DARK := Color("8ff0e4")
const DARK := Color(0.125, 0.169, 0.275, 0.94)
const YEL := Color("f6c533")
## Label points (district centres in the reference drawing), and the home / shop marker in Adapazarı.
const ETIKET := {
	"Kaynarca": Vector2(500, 170), "Karasu": Vector2(708, 222), "Kocaali": Vector2(845, 300), "Ferizli": Vector2(592, 245),
	"Söğütlü": Vector2(568, 338), "Adapazarı": Vector2(560, 418), "Hendek": Vector2(735, 455), "Serdivan": Vector2(422, 440),
	"Sapanca": Vector2(355, 528), "Arifiye": Vector2(462, 555), "Erenler": Vector2(535, 505), "Karapürçek": Vector2(557, 625),
	"Akyazı": Vector2(700, 640), "Pamukova": Vector2(258, 660), "Geyve": Vector2(395, 700), "Taraklı": Vector2(538, 780)}
const EV_YERI := Vector2(430, 340)
const DUKKAN_YERI := Vector2(492, 380)

var config: WashConfig
var insets := Vector2.ZERO
var secili := ""
var _geo: Dictionary
var _poly := {}          # name -> PackedVector2Array in reference px
var _ekran := {}         # name -> PackedVector2Array on screen (cached per layout)
var _olcek := 1.0
var _kaydir := Vector2.ZERO
var _font: SystemFont
var _yildiz: Texture2D
var _dukkan_ikon: Texture2D
var _basildi := Vector2(-1, -1)
var kapat_dugmesi: Button
var _sayac: Label
var _baslik: Label
var _ust: Panel
var kart: Panel
var _kart_ad: Label
var _kart_fiyat: Label
var _kart_yildizlar: Array = []
var kart_dugme: Button
var _dugme_yazi: Label
var _dugme_fiyat: HBoxContainer
var _dugme_fiyat_yazi: Label
## "ac" (open a shop here), "git" (go to the shop here), "burada" (this shop is in front) or "" (no button)
var dugme_modu := ""
## "Sakarya tamamlandı" ribbon under the top bar once every target shop is open (3/3).
var tamam_isareti: Panel
var _tamam_yazi: Label


func _ready() -> void:
	name = "Sakarya_Haritasi"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_geo = Iso.load_json(GEO)
	for ad in _geo["ilceler"]:
		var pts := PackedVector2Array()
		for k in _geo["ilceler"][ad]["sinir"]:
			var c: Array = _geo["kose"][k]
			pts.append(Vector2(c[0], c[1]))
		_poly[ad] = pts
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Segoe UI Black", "Arial Rounded MT Bold", "Trebuchet MS"])
	_font.font_weight = 900
	_yildiz = load(ART + "yildiz.png")
	_dukkan_ikon = load(ART + "ekipman_dukkan.png")
	_build_top()
	_build_card()
	get_viewport().size_changed.connect(_yerlesim)
	_yerlesim()
	visible = false


# ---------------------------------------------------------------- data
## [opening price, demand stars 1..5] of a district; Adapazarı's price is İlk Dükkân's own (unchanged).
func ilce_bilgi(ad: String) -> Array:
	var d: Dictionary = config.harita_ilceleri if config != null else {}
	var v: Array = d.get(ad, [0, 1])
	var fiyat := int(v[0])
	if fiyat < 0 and config != null:
		fiyat = config.shop_price
	return [fiyat, clampi(int(v[1]), 1, 5)]


## Open shops: district -> shop number. The home in Adapazarı is not a shop.
func dukkanlar() -> Dictionary:
	var d := {}
	if Save.has(Save.SHOP):
		d["Adapazarı"] = 1
	for no in [2, 3]:
		if Save.dukkan_var(no):
			d[Save.dukkan_ilce(no)] = no
	return d


func dukkan_sayisi() -> int:
	return dukkanlar().size()


## Where a district's shop icon is drawn (screen): Adapazarı beside the home, elsewhere above the name.
func dukkan_ikon_noktasi(ad: String) -> Vector2:
	var lift := Vector2(0, -10) if ad == secili else Vector2.ZERO
	if ad == "Adapazarı":
		return _to_screen(DUKKAN_YERI) + lift
	return _to_screen(ETIKET.get(ad, Vector2.ZERO)) + Vector2(0, -62) + lift


func ilceler() -> Array:
	return _poly.keys()


## Where a district's label sits on screen (for taps in tests too).
func ilce_ekran_noktasi(ad: String) -> Vector2:
	return _to_screen(ETIKET.get(ad, Vector2.ZERO))


# ---------------------------------------------------------------- open / close
func ac() -> void:
	secili = ""
	kart.visible = false
	_yenile()
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)
	tamam_goster()
	print("[KM] ilce_haritasi acildi %s dukkan=%d/%d ilce=%d" % [_t("HARITA_SEHIR"), dukkan_sayisi(), _hedef(), _poly.size()])


func kapat() -> void:
	if not visible:
		return
	visible = false
	secili = ""
	print("[KM] ilce_haritasi kapandi")
	kapandi.emit()


func sec(ad: String) -> void:
	secili = ad
	if ad == "":
		kart.visible = false
	else:
		var b := ilce_bilgi(ad)
		_kart_ad.text = ad
		var sz: Dictionary = config.sozlesme(ad) if config != null else {"kira": 0, "toplam": int(b[0])}
		# with rent contracts the card shows the monthly rent; otherwise the opening price
		_kart_fiyat.text = (_simge() + _para(int(sz["kira"])) + _t("SOZLESME_AY")) if int(sz["kira"]) > 0 else _simge() + _para(int(sz["toplam"]))
		for i in _kart_yildizlar.size():
			(_kart_yildizlar[i] as TextureRect).modulate = Color.WHITE if i < int(b[1]) else Color(0.55, 0.58, 0.66, 0.45)
		kart.visible = true
		_dugme_guncelle()
		print("[KM] ilce_secildi %s fiyat=%d talep=%d/5 bakiye=%d dugme=%s" % [ad, b[0], b[1], Save.balance, dugme_modu])
		ilce_secildi.emit(ad)
	queue_redraw()


# ---------------------------------------------------------------- build
func _t(key: String) -> String:
	return str(TranslationServer.translate(key))


func _hedef() -> int:
	return int(config.harita_dukkan_hedef) if config != null else 3


func _para(v: int) -> String:
	var s := str(v)
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _box(bg: Color, border: Color, w: int, r: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(w)
	sb.set_corner_radius_all(r)
	sb.shadow_color = Color(INK, 0.25)
	sb.shadow_size = 1
	sb.shadow_offset = Vector2(0, 6)
	return sb


func _icon(file: String, size: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(ART + file)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _build_top() -> void:
	_ust = Panel.new()
	_ust.add_theme_stylebox_override("panel", _box(DARK, Color(1, 1, 1, 0.16), 3, 34))
	_ust.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ust)
	_baslik = _label(_t("HARITA_SEHIR"), 64, Color.WHITE)
	_ust.add_child(_baslik)
	var h := HBoxContainer.new()
	h.name = "Sayac"
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_icon("ekipman_dukkan.png", Vector2(52, 52)))
	_sayac = _label("", 40, ON_DARK)
	_sayac.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_sayac)
	_ust.add_child(h)
	kapat_dugmesi = Button.new()
	kapat_dugmesi.name = "Kapat"
	kapat_dugmesi.text = "×"
	kapat_dugmesi.focus_mode = Control.FOCUS_NONE
	kapat_dugmesi.add_theme_font_override("font", _font)
	kapat_dugmesi.add_theme_font_size_override("font_size", 72)
	for st in ["font_color", "font_hover_color", "font_pressed_color"]:
		kapat_dugmesi.add_theme_color_override(st, INK)
	kapat_dugmesi.add_theme_stylebox_override("normal", _box(CREAM, INK, 6, 60))
	kapat_dugmesi.add_theme_stylebox_override("hover", _box(CREAM.lightened(0.3), INK, 6, 60))
	kapat_dugmesi.add_theme_stylebox_override("pressed", _box(CREAM.darkened(0.06), INK, 6, 60))
	kapat_dugmesi.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	kapat_dugmesi.tooltip_text = _t("BTN_KAPAT")
	kapat_dugmesi.pressed.connect(kapat)
	add_child(kapat_dugmesi)
	tamam_isareti = Panel.new()
	tamam_isareti.name = "Tamam"
	tamam_isareti.add_theme_stylebox_override("panel", _box(Color("3bb54a"), INK, 5, 40))
	tamam_isareti.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tamam_isareti.visible = false
	add_child(tamam_isareti)
	_tamam_yazi = _label("", 40, Color.WHITE)
	_tamam_yazi.add_theme_constant_override("outline_size", 8)
	_tamam_yazi.add_theme_color_override("font_outline_color", INK)
	_tamam_yazi.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tamam_yazi.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tamam_isareti.add_child(_tamam_yazi)


func _build_card() -> void:
	kart = Panel.new()
	kart.name = "Ilce_Karti"
	kart.add_theme_stylebox_override("panel", _box(CREAM, INK, 6, 34))
	kart.mouse_filter = Control.MOUSE_FILTER_STOP   # taps on the card do not reach the map
	kart.visible = false
	add_child(kart)
	_kart_ad = _label("", 56, INK)
	_kart_ad.position = Vector2(36, 18)
	kart.add_child(_kart_ad)
	var fiyat := HBoxContainer.new()
	fiyat.add_theme_constant_override("separation", 12)
	fiyat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fiyat.position = Vector2(36, 100)
	fiyat.add_child(_icon("banknot_orta.png", Vector2(72, 54)))
	_kart_fiyat = _label("", 48, INK)
	fiyat.add_child(_kart_fiyat)
	kart.add_child(fiyat)
	var talep := HBoxContainer.new()
	talep.name = "Talep"
	talep.add_theme_constant_override("separation", 6)
	talep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	talep.position = Vector2(30, 176)
	talep.add_child(_icon("yuz_mutlu_kucuk.png", Vector2(56, 56)))
	var bos := Control.new()
	bos.custom_minimum_size = Vector2(8, 1)
	talep.add_child(bos)
	for i in 5:
		var y := _icon("yildiz.png", Vector2(54, 52))
		talep.add_child(y)
		_kart_yildizlar.append(y)
	kart.add_child(talep)
	# the action: open a shop here (with its price), go to the shop here, or "you are here"
	kart_dugme = Button.new()
	kart_dugme.name = "Dukkan_Dugmesi"
	kart_dugme.focus_mode = Control.FOCUS_NONE
	kart_dugme.position = Vector2(560, 56)
	kart_dugme.size = Vector2(440, 196)
	kart_dugme.add_theme_stylebox_override("normal", _btn_box(YEL, 12))
	kart_dugme.add_theme_stylebox_override("hover", _btn_box(YEL.lightened(0.12), 12))
	kart_dugme.add_theme_stylebox_override("pressed", _btn_box(YEL.darkened(0.08), 5))
	kart_dugme.add_theme_stylebox_override("disabled", _btn_box(Color("dfe3ee"), 6))
	kart_dugme.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	kart_dugme.pressed.connect(_dugmeye_basildi)
	kart.add_child(kart_dugme)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kart_dugme.add_child(v)
	_dugme_yazi = _label("", 46, INK)
	_dugme_yazi.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_dugme_yazi)
	_dugme_fiyat = HBoxContainer.new()
	_dugme_fiyat.alignment = BoxContainer.ALIGNMENT_CENTER
	_dugme_fiyat.add_theme_constant_override("separation", 10)
	_dugme_fiyat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dugme_fiyat.add_child(_icon("banknot_orta.png", Vector2(64, 48)))
	_dugme_fiyat_yazi = _label("", 44, INK)
	_dugme_fiyat.add_child(_dugme_fiyat_yazi)
	v.add_child(_dugme_fiyat)


func _btn_box(c: Color, depth: int) -> StyleBox:
	var k := ParlakKutu.yap(c, c.darkened(0.3), depth, 30, 0)
	k.cizgi_px = 6
	k.cizgi = INK
	return k


## The card's button for the selected district. Before İlk Dükkân there is none; a district with an open shop
## goes there; with İlk Dükkân open and no second shop yet, any other district can be opened (its price shown).
## Up to the Sakarya target (3 shops): after that other districts show no button.
func _dugme_guncelle() -> void:
	var d := dukkanlar()
	dugme_modu = ""
	if secili == "":
		pass
	elif d.has(secili):
		dugme_modu = "burada" if int(d[secili]) == Dukkanlar.aktif else "git"
	elif Save.has(Save.SHOP) and dukkan_sayisi() < _hedef() and not Save.has(Save.DUKKAN3):
		dugme_modu = "ac"
	elif secili == "Adapazarı" and not Save.has(Save.SHOP) and Save.has(Save.HELPER):
		dugme_modu = "ac"   # İlk Dükkân, from the map too (same contract card as Ekipman)
	kart_dugme.visible = dugme_modu != ""
	_dugme_fiyat.visible = dugme_modu == "ac"
	match dugme_modu:
		"ac":
			var fiyat := int(config.sozlesme(secili)["toplam"]) if config != null else int(ilce_bilgi(secili)[0])
			_dugme_yazi.text = _t("BTN_DUKKAN_AC")
			_dugme_fiyat_yazi.text = _simge() + _para(fiyat)
			kart_dugme.disabled = false   # the contract card shows the missing amount
		"git":
			_dugme_yazi.text = _t("BTN_DUKKANA_GIT")
			kart_dugme.disabled = false
		"burada":
			_dugme_yazi.text = _t("HARITA_BURADASIN")
			kart_dugme.disabled = true
	var c := Color(INK, 0.45) if kart_dugme.disabled else INK
	_dugme_yazi.add_theme_color_override("font_color", c)
	_dugme_fiyat_yazi.add_theme_color_override("font_color", c)


func _simge() -> String:
	return config.para_simgesi if config != null else ""


func _dugmeye_basildi() -> void:
	match dugme_modu:
		"ac":
			print("[KM] harita_dukkani_ac_basildi ilce=%s fiyat=%d bakiye=%d" % [secili, ilce_bilgi(secili)[0], Save.balance])
			dukkan_ac_istendi.emit(secili)
		"git":
			dukkan_gec_istendi.emit(int(dukkanlar()[secili]))


## Called when the save changes (purchase, income): counter, icons and the card's button follow.
func yenile() -> void:
	_yenile()
	if kart.visible:
		_dugme_guncelle()


func _yerlesim() -> void:
	var vp := get_viewport().get_visible_rect().size
	insets = Iso.guvenli_alan(vp)
	# under a CanvasLayer the full-rect anchors are not applied here: cover the viewport explicitly
	position = Vector2.ZERO
	size = vp
	var dx := (vp.x - 1080.0) * 0.5
	var top := insets.x + 16.0
	_ust.position = Vector2(dx + 24, top)
	_ust.size = Vector2(860, 128)
	_baslik.position = Vector2(30, 18)
	var sayac := _ust.get_node("Sayac") as Control
	sayac.position = Vector2(470, 34)
	kapat_dugmesi.position = Vector2(dx + 920, top + 4)
	kapat_dugmesi.size = Vector2(120, 120)
	tamam_isareti.size = Vector2(560, 84)
	tamam_isareti.position = Vector2(dx + 540 - 280, top + 146)
	tamam_isareti.pivot_offset = tamam_isareti.size * 0.5
	_tamam_yazi.position = Vector2.ZERO
	_tamam_yazi.size = tamam_isareti.size
	var kh := 280.0
	kart.size = Vector2(1032, kh)
	kart.position = Vector2(dx + 24, vp.y - maxf(insets.y, 24.0) - 24.0 - kh)
	# the map fills the space between the top bar and the card, uniformly scaled
	var bb := Rect2(Vector2(140, 88), Vector2(792, 822))
	var ust_bosluk := top + 160 + (96.0 if tamamlandi() else 0.0)
	var area := Rect2(Vector2(dx + 20, ust_bosluk), Vector2(1040, kart.position.y - 24.0 - ust_bosluk))
	_olcek = minf(area.size.x / bb.size.x, area.size.y / bb.size.y)
	_kaydir = area.get_center() - bb.get_center() * _olcek
	_ekran.clear()
	for ad in _poly:
		var e := PackedVector2Array()
		for p in _poly[ad]:
			e.append(_to_screen(p))
		_ekran[ad] = e
	queue_redraw()


func _to_screen(p: Vector2) -> Vector2:
	return _kaydir + p * _olcek


func _yenile() -> void:
	_baslik.text = _t("HARITA_SEHIR")
	_sayac.text = _t("HARITA_DUKKAN") % [dukkan_sayisi(), _hedef()]
	var t := tamamlandi()
	_sayac.add_theme_color_override("font_color", Color("9cf28a") if t else ON_DARK)
	_tamam_yazi.text = "✓ " + _t("HARITA_TAMAM")
	if t != tamam_isareti.visible:
		tamam_isareti.visible = t
		_yerlesim()   # the map moves down under the ribbon
	queue_redraw()


## Every target shop in Sakarya is open (3/3).
func tamamlandi() -> bool:
	return dukkan_sayisi() >= _hedef()


## A short pop of the ribbon (on opening the map, and when the third contract is signed).
func tamam_goster() -> void:
	if not tamamlandi():
		return
	tamam_isareti.visible = true
	tamam_isareti.scale = Vector2(0.4, 0.4)
	var tw := create_tween()
	tw.tween_property(tamam_isareti, "scale", Vector2(1.12, 1.12), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(tamam_isareti, "scale", Vector2.ONE, 0.12)
	print("[KM] harita_tamamlandi %d/%d" % [dukkan_sayisi(), _hedef()])


# ---------------------------------------------------------------- drawing
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	# soft paper texture: a few faint diagonal bands in the game's grass tone
	for i in 14:
		var x := -400.0 + i * 160.0
		draw_line(Vector2(x, 0), Vector2(x + size.y * 0.5, size.y), Color(1, 1, 1, 0.18), 36.0)
	# the whole province's drop shadow first
	for ad in _ekran:
		var pts: PackedVector2Array = _ekran[ad]
		var sh := PackedVector2Array()
		for p in pts:
			sh.append(p + Vector2(0, 12))
		draw_colored_polygon(sh, Color(INK, 0.22))
	for ad in _ekran:
		if ad != secili:
			_ilce_ciz(ad, false)
	if secili != "":
		_ilce_ciz(secili, true)
	for ad in _ekran:
		_etiket_ciz(ad)
	_ev_ciz()


func _ilce_ciz(ad: String, vurgu: bool) -> void:
	var pts: PackedVector2Array = _ekran[ad]
	var renk := Color(str(_geo["ilceler"][ad]["renk"]))
	if vurgu:
		var lift := PackedVector2Array()
		for p in pts:
			lift.append(p + Vector2(0, -10))
		var sh := PackedVector2Array()
		for p in pts:
			sh.append(p + Vector2(0, 8))
		draw_colored_polygon(sh, Color(INK, 0.45))
		draw_colored_polygon(lift, renk.lightened(0.22))
		var ring := lift.duplicate()
		ring.append(lift[0])
		draw_polyline(ring, INK, 11.0, true)
		draw_polyline(ring, Color.WHITE, 4.0, true)
		return
	var c := renk if secili == "" else renk.lerp(Color("c9d3d6"), 0.35)
	draw_colored_polygon(pts, c)
	var ring2 := pts.duplicate()
	ring2.append(pts[0])
	draw_polyline(ring2, INK, 5.0, true)


func _etiket_ciz(ad: String) -> void:
	var lift := Vector2(0, -10) if ad == secili else Vector2.ZERO
	var c := _to_screen(ETIKET[ad]) + lift
	var fs := 30 if ad != secili else 34
	var w := _font.get_string_size(ad, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var base := c + Vector2(-w * 0.5, 0)
	draw_string_outline(_font, base, ad, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, INK)
	draw_string(_font, base, ad, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	# expected customers: star + number under the name
	var n := int(ilce_bilgi(ad)[1])
	var ys := 34.0
	var txt := str(n)
	var tw := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	var row := c + Vector2(-(ys + 4 + tw) * 0.5, 10)
	draw_texture_rect(_yildiz, Rect2(row, Vector2(ys, ys * 200.0 / 210.0)), false)
	draw_string_outline(_font, row + Vector2(ys + 4, 28), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, 8, INK)
	draw_string(_font, row + Vector2(ys + 4, 28), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, YEL)


## Home (Ev) in Adapazarı, always; İlk Dükkân's own shop icon beside it once it is open.
func _ev_ciz() -> void:
	var lift := Vector2(0, -10) if secili == "Adapazarı" else Vector2.ZERO
	var c := _to_screen(EV_YERI) + lift
	var r := 30.0
	# pin: cream disc with the ink rim, a small house in it
	draw_circle(c + Vector2(0, 4), r + 8, Color(INK, 0.3))
	draw_circle(c, r + 6, INK)
	draw_circle(c, r, CREAM)
	var body := PackedVector2Array([c + Vector2(-15, -2), c + Vector2(15, -2), c + Vector2(15, 18), c + Vector2(-15, 18)])
	draw_colored_polygon(body, Color("f6c533"))
	draw_polyline(body + PackedVector2Array([body[0]]), INK, 3.0, true)
	var roof := PackedVector2Array([c + Vector2(-21, 0), c + Vector2(0, -20), c + Vector2(21, 0)])
	draw_colored_polygon(roof, Color("ef6a4c"))
	draw_polyline(roof + PackedVector2Array([roof[0]]), INK, 3.0, true)
	draw_rect(Rect2(c + Vector2(-4, 6), Vector2(8, 12)), INK)
	var ev := _t("HARITA_EV")
	var w := _font.get_string_size(ev, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	var b := c + Vector2(r + 10, 9)
	draw_string_outline(_font, b, ev, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 8, INK)
	draw_string(_font, b, ev, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
	var d := dukkanlar()
	for ilce in d:
		var s := dukkan_ikon_noktasi(ilce)
		var on := int(d[ilce]) == Dukkanlar.aktif
		draw_circle(s + Vector2(0, 4), r + 8, Color(INK, 0.3))
		draw_circle(s, r + 6, YEL if on else INK)
		if on:
			draw_arc(s, r + 9, 0.0, TAU, 40, INK, 3.0, true)
		draw_circle(s, r, Color("34c3b9"))
		draw_texture_rect(_dukkan_ikon, Rect2(s - Vector2(22, 22), Vector2(44, 44)), false)


# ---------------------------------------------------------------- input
func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		_basildi = mb.position
		return
	if _basildi.x < 0.0 or mb.position.distance_to(_basildi) > 40.0:
		_basildi = Vector2(-1, -1)
		return
	_basildi = Vector2(-1, -1)
	accept_event()
	var d := dukkanlar()
	for ilce in d:
		if mb.position.distance_to(dukkan_ikon_noktasi(ilce)) <= 44.0:
			print("[KM] harita_dukkan_ikonu ilce=%s dukkan=%d aktif=%d" % [ilce, d[ilce], Dukkanlar.aktif])
			if int(d[ilce]) != Dukkanlar.aktif:
				dukkan_gec_istendi.emit(int(d[ilce]))
				return
	sec(ilce_at(mb.position))


## The district under a screen point ("" = outside the province). The raised (selected) one is checked first.
func ilce_at(p: Vector2) -> String:
	if secili != "":
		var lifted := PackedVector2Array()
		for q in _ekran[secili]:
			lifted.append(q + Vector2(0, -10))
		if Geometry2D.is_point_in_polygon(p, lifted):
			return secili
	for ad in _ekran:
		if Geometry2D.is_point_in_polygon(p, _ekran[ad]):
			return ad
	return ""
