extends CanvasLayer
## The game's interface (2nd delivery, after the draft in docs/iphone/hud):
##  - top: foam-coin balance with income per minute, the gem counter, the compact mission strip;
##  - sides: helper (status / what opens it), map (next delivery), reputation and recent orders;
##  - bottom: textless buttons, basket = Market, hammer = Ekipman, and settings above the hammer.
## Prices and rewards use the foam coin, never a real-money symbol. All texts are translation keys
## (locale/ceviri.csv). The top group follows the notch, the bottom group the home bar (safe area).

signal upgrade_pressed(id: String)
## The map button: back to the wash area (the stage moves the camera).
signal map_pressed

const DIR := "res://assets/izometrik/sahne/"
const ART := "res://assets/arayuz/"
const INK := Color("1f2440")
const CREAM := Color("fbf4e4")
const PANEL := Color("fafbff")
const TEAL := Color("34c3b9")
const TEAL_D := Color("1f9e95")
const YEL := Color("f6c533")
const MUTED := Color("dfe3ee")
## Active buttons: blue face, darker lower edge. Light cards and their text.
const BLUE := Color("3565ed")
const BLUE_D := Color("2348ba")
const TEXT := Color("20283d")
const LIGHT_CARD := Color("fafbff")
const PROGRESS := Color("2fb6ff")   # bright blue progress
const PROGRESS_D := Color("1b80d0")
const REWARD := Color("ffc93c")     # warm yellow reward / price
const REWARD_D := Color("d8921a")
const NAVY := Color("16224a")
## Dark ink surfaces of the main screen (money, gems, mission band) and light text on them.
const DARK := Color(0.255, 0.365, 0.6, 0.84)   # light navy #415d99
const ON_DARK := Color("8ff0e4")
const CARD := Color("fafbff")
## [id, name key, effect key, short name key, drawing, effect glyph]
const ROWS := [
	["pressure_hose", "EKIPMAN_HORTUM_AD", "EKIPMAN_HORTUM_ETKI", "EKIPMAN_HORTUM_KISA", "ekipman_hortum.png", "etki_sure.png"],
	["fast_dryer", "EKIPMAN_KURUTMA_AD", "EKIPMAN_KURUTMA_ETKI", "EKIPMAN_KURUTMA_KISA", "ekipman_kurutma.png", "etki_sure.png"],
	["kurulama_yardimcisi", "EKIPMAN_YARDIMCI_AD", "EKIPMAN_YARDIMCI_ETKI", "EKIPMAN_YARDIMCI_KISA", "ekipman_yardimci.png", "etki_calisan.png"],
	["ilk_dukkan", "EKIPMAN_DUKKAN_AD", "EKIPMAN_DUKKAN_ETKI", "EKIPMAN_DUKKAN_KISA", "ekipman_dukkan.png", "etki_bolme.png"],
	["oto_makine_1", "EKIPMAN_MAKINE_AD", "EKIPMAN_MAKINE_ETKI", "EKIPMAN_MAKINE_KISA", "ekipman_makine.png", "etki_sure.png"],
	# the third shop's own machine (bought separately; the second shop's is oto_makine_1)
	["oto_makine_d3", "EKIPMAN_MAKINE_AD", "EKIPMAN_MAKINE_ETKI", "EKIPMAN_MAKINE_KISA", "ekipman_makine.png", "etki_sure.png"],
]
const GREEN_OK := Color("3bb54a")
## Locales that group thousands with a dot (1.250); the others use a comma (1,250).
const DOT_LOCALES := ["tr", "de", "es", "it", "pt", "nl", "id", "da"]
## Where the sheets (Market / Ekipman and the side panels) end, above the bottom buttons.
const SHEET_BOTTOM := -330.0
const BAR_W := 380.0
## Opacity of the mission strip background only; its texts, icons and progress stay fully opaque.
const MISSION_BG_ALPHA := 0.6

## Which upgrade rows the Ekipman list shows, and whether the bay 2 plus exists (stage 1 shows only the hose).
var upgrade_ids: Array = ["pressure_hose", "fast_dryer"]
var show_bay2_plus := true
## Rows that are shown but cannot be bought yet: id -> what opens them.
var locked_rows := {}
## Rows not shown at all yet: id -> true.
var hidden_rows := {}
## Market and Ekipman share one sheet with two tabs.
var market_enabled := false
## Income per car where the game is now (set by the stage; 0 = payout_per_car).
var gelir_siparis := 0
## The drying helper's opening conditions (from the stage): hose, reputation target, orders done / needed.
var yardimci_kosul := {}
var config: WashConfig

# buttons (also used by the test drivers)
var market_button: TextureButton
var equipment_button: TextureButton
var settings_button: TextureButton
var helper_button: TextureButton
var map_button: TextureButton
var mission_claim_button: Button
## The hammer: kept under its old name for the test drivers.
var develop_button: TextureButton
var tab_equipment_button: Button
var tab_market_button: Button
var market_cards := {}            # product id -> card panel
var market_price_buttons := {}    # product id -> the price on the card, which buys it
var equip_cards := {}             # equipment id -> card panel
var equip_price_buttons := {}     # equipment id -> the price on the card, which buys it
var _equip_parts := {}            # id -> {tick, lock, effect, kosul}
var close_button: Button          # × in the Market / Ekipman sheet's top right corner
var buy_buttons := {}
var plus_button: TextureButton
var open_bay_button: Button
var sound_buttons := {}           # true/false -> Button
var language_buttons := {}        # code -> Button

# sheets
var _panel: PanelContainer        # Ekipman / Market
var helper_sheet: PanelContainer
var settings_sheet: PanelContainer
var store_sheet: PanelContainer
var gem_button: Button
var hava_ikonu: TextureRect       # rainy day: a small cloud left of the gem counter
var store_buy_button: Button
var _store_status: Label
var _popover: PanelContainer
var _equip_box: Control
var _market_box: Control

# texts and parts that refresh() updates
var _balance: Label
var _rate: Label
var _gems: Label
var _row_boxes := {}
var _row_titles := {}
var _row_effects := {}
var _row_prices := {}
var _card_parts := {}             # product id -> {badge, lock}
var _result_panel: PanelContainer
var _result_box: VBoxContainer
var reputation_label: Label
var _rep_band: Label
var _rep_scores: HBoxContainer
var _helper_status: Label
var _helper_conditions: VBoxContainer
var _helper_to_equipment: Button
var _helper_badges := {}          # lock / ok / new -> Control
var _equip_badge: TextureRect
var _mission: Panel
var _m_icon: TextureRect
var _m_title: Label
var _m_fill: Panel
var _m_count: Label
var _m_reward: Label
var _m_gem_icon: TextureRect
var _m_gems: Label
var _m_dots: Array = []
var _m_step: Label
var _money: Panel
var _gem_pill: Panel
var _rate_icon: TextureRect
var _m_pulse: Tween
var _m_id := ""
var _font: SystemFont
var _layout: Dictionary
var _rate_value := 0
## Top group (money, gems, mission strip, side icons, order result) and bottom group (buttons, sheets).
var _ust: Control
var _alt: Control
## The map: its button and the Sakarya shop counter. A group of its own, drawn after every other HUD group, so
## no button or card can cover it; it follows the top group (the notch) and steps aside while a sheet is open.
var _harita: Control
var harita_sayac: Panel
var _harita_sehir: Label
var _harita_dukkan: Label
var _harita_metin := ""
## The Sakarya district map (full screen, over everything), opened by the map button.
var harita_ekrani: SakaryaHarita
## The shop contract card (İlk Dükkân and the second shop), over the map.
var sozlesme: SozlesmeKarti


func _ready() -> void:
	_layout = Iso.load_json(DIR + "yerlesim.json")
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Segoe UI Black", "Arial Rounded MT Bold", "Trebuchet MS"])
	_font.font_weight = 900
	_ust = _group("Ust")
	_alt = _group("Alt")
	_harita = _group("Harita")
	_build()
	harita_ekrani = SakaryaHarita.new()
	harita_ekrani.config = config
	add_child(harita_ekrani)
	sozlesme = SozlesmeKarti.new()
	sozlesme.config = config
	add_child(sozlesme)
	_yerlesim()
	get_viewport().size_changed.connect(_yerlesim)
	Save.changed.connect(refresh)
	refresh()


func _group(n: String) -> Control:
	var c := Control.new()
	c.name = n
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


## Safe-area insets (top, bottom) in viewport units; zero on desktop.
func guvenli_bosluk() -> Vector2:
	return Iso.guvenli_alan(get_viewport().get_visible_rect().size)


func _yerlesim() -> void:
	var vp := get_viewport().get_visible_rect().size
	var ins := guvenli_bosluk()
	var dx := (vp.x - 1080.0) * 0.5
	_ust.position = Vector2(dx, ins.x + 10.0)
	_alt.position = Vector2(dx, vp.y - maxf(ins.y + 16.0, 24.0))
	_harita.position = _ust.position
	print("[KM] hud_yerlesim viewport=%s guvenli=%s ust=%s alt=%s" % [vp, ins, _ust.position, _alt.position])


# ---------------------------------------------------------------- small builders
func _t(key: String) -> String:
	return str(TranslationServer.translate(key))


func _pos(file: String) -> Vector2:
	for k in _layout["katmanlar"]:
		if k["dosya"] == file:
			return Vector2(k["konum"][0], k["konum"][1])
	return Vector2.ZERO


func _art(file: String, pos: Vector2, size := Vector2.ZERO) -> TextureRect:
	var r := TextureRect.new()
	r.texture = load(ART + file)
	r.position = pos
	if size != Vector2.ZERO:
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.custom_minimum_size = size
		r.size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Screen readers and VoiceOver read this name for icon-only controls.
func _access(c: Control, text: String) -> void:
	if "accessibility_name" in c:
		c.set("accessibility_name", text)
	c.tooltip_text = text


func _icon_button(file: String, n: String, pos: Vector2, access_key: String) -> TextureButton:
	var b := TextureButton.new()
	b.name = n
	b.texture_normal = load(ART + file)
	b.position = pos
	b.focus_mode = Control.FOCUS_NONE
	b.pivot_offset = b.texture_normal.get_size() * 0.5
	b.button_down.connect(func(): b.scale = Vector2.ONE * 0.94)
	b.button_up.connect(func(): b.scale = Vector2.ONE)
	_access(b, _t(access_key))
	return b


## A cream card with the thick ink outline and a soft drop shadow (display only, taps pass through).
## A display card (taps pass through). dark = the main screen's ink pills; otherwise cream with the ink outline.
func _card(pos: Vector2, size: Vector2, radius: int, dark := false) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = size
	var sb := _box(DARK, Color(1, 1, 1, 0.16), 3, radius) if dark else _box(CREAM, INK, 5, radius)
	sb.shadow_color = Color(INK, 0.28)
	sb.shadow_size = 1
	sb.shadow_offset = Vector2(0, 6)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## A label whose text baseline sits at `baseline` (like the draft's SVG text).
func _label_at(text: String, size: int, color: Color, x: float, baseline: float) -> Label:
	var l := _label(text, size)
	l.add_theme_color_override("font_color", color)
	l.position = Vector2(x, baseline - _font.get_ascent(size))
	return l


## Game banknote + amount, for prices and rewards.
func _coin_amount(size: int, coin_px: int) -> Array:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c := _art("banknot_kucuk.png", Vector2.ZERO, Vector2(roundf(coin_px * 1.35), coin_px))
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(c)
	var l := _label("", size)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return [h, l, c]


# ---------------------------------------------------------------- build
func _build() -> void:
	_build_top()
	_build_mission()
	_build_side()
	_build_bottom()
	_build_result_panel()
	_build_bay2()


func _build_top() -> void:
	# money: a compact dark pill, big white number next to the foam coin, income per minute under it
	_money = _card(Vector2(24, 0), Vector2(300, 116), 34, true)
	_money.name = "Para"
	_ust.add_child(_money)
	_money.add_child(_art("banknot.png", Vector2(8, 16)))
	_balance = _label_at("0", 68, Color.WHITE, 124, 70)
	_balance.name = "Bakiye"
	_balance.add_theme_color_override("font_outline_color", Color("0b1330"))
	_balance.add_theme_constant_override("outline_size", 8)
	_money.add_child(_balance)
	_rate_icon = _art("gelir_ok_acik.png", Vector2(120, 72))
	_money.add_child(_rate_icon)
	_rate = _label_at("", 26, ON_DARK, 176, 104)
	_rate.name = "Gelir"
	_money.add_child(_rate)
	# gems: a saved counter, no buy button
	_gem_pill = _card(Vector2(860, 10), Vector2(196, 92), 46, true)
	_gem_pill.name = "Elmas"
	_ust.add_child(_gem_pill)
	_gem_pill.add_child(_art("elmas.png", Vector2(14, 14)))
	_gems = _label_at("0", 50, Color.WHITE, 90, 65)
	_gems.add_theme_color_override("font_outline_color", Color("0b1330"))
	_gems.add_theme_constant_override("outline_size", 7)
	_gem_pill.add_child(_gems)
	# tapping the gem counter opens the gem pack, only where the store is on (test environment or live sales)
	gem_button = Button.new()
	gem_button.name = "Elmas_Paketi"
	gem_button.flat = true
	gem_button.focus_mode = Control.FOCUS_NONE
	gem_button.set_anchors_preset(Control.PRESET_FULL_RECT)
	gem_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	gem_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	gem_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	gem_button.pressed.connect(func(): _toggle_sheet(store_sheet))
	_access(gem_button, _t("BTN_ELMAS_PAKETI"))
	_gem_pill.add_child(gem_button)
	_gem_pill.mouse_filter = Control.MOUSE_FILTER_PASS
	hava_ikonu = _art("hava_yagmur.png", Vector2(760, 18), Vector2(76, 76))
	hava_ikonu.name = "Hava"
	hava_ikonu.visible = false
	_ust.add_child(hava_ikonu)
	hava_ikonu.size = Vector2(76, 76)


func _build_mission() -> void:
	_mission = _card(Vector2(24, 130), Vector2(1032, 104), 30, true)
	# translucent background: the scene shows through; no drop shadow (it would show through as a dark band)
	var msb := _mission.get_theme_stylebox("panel") as StyleBoxFlat
	msb.bg_color.a = MISSION_BG_ALPHA
	msb.shadow_size = 0
	msb.shadow_color = Color(0, 0, 0, 0)
	_mission.name = "Gorev"
	_ust.add_child(_mission)
	_m_icon = _art("gorev_araba.png", Vector2(14, 10), Vector2(84, 84))
	_mission.add_child(_m_icon)
	_m_title = _label_at("", 32, Color.WHITE, 118, 46)
	_m_title.add_theme_color_override("font_outline_color", Color("0b1330"))
	_m_title.add_theme_constant_override("outline_size", 6)
	_mission.add_child(_m_title)
	var bar := Panel.new()
	bar.position = Vector2(118, 60)
	bar.size = Vector2(BAR_W, 28)
	# a dark track: the count on it stays readable over light grass too
	bar.add_theme_stylebox_override("panel", _box(Color(0.03, 0.06, 0.16, 0.62), Color(1, 1, 1, 0.22), 2, 14))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mission.add_child(bar)
	_m_fill = Panel.new()
	_m_fill.position = Vector2(118, 60)
	_m_fill.size = Vector2(28, 28)
	var fill := ParlakKutu.yap(PROGRESS, PROGRESS_D, 5, 14, 0)
	fill.cizgi = Color(0, 0, 0, 0)
	fill.cizgi_px = 0
	fill.isik = 0.55
	_m_fill.add_theme_stylebox_override("panel", fill)
	_m_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mission.add_child(_m_fill)
	_m_count = _label("", 21)
	_m_count.add_theme_color_override("font_color", Color.WHITE)
	# a thin dark outline: the white count stays readable on the bright progress fill too
	_m_count.add_theme_color_override("font_outline_color", Color("20283d"))
	_m_count.add_theme_constant_override("outline_size", 6)
	_m_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_m_count.position = Vector2(118, 60 + 14 - _font.get_height(21) * 0.5)
	_m_count.size = Vector2(BAR_W, _font.get_height(21))
	_mission.add_child(_m_count)
	# which mission of how many: a readable 1/3 instead of dots
	_m_step = _label("", 26)
	_m_step.name = "Gorev_Sira"
	_m_step.add_theme_color_override("font_color", Color.WHITE)
	_m_step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_m_step.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_m_step.add_theme_stylebox_override("normal", _box(Color(0.07, 0.09, 0.16, 0.35), ON_DARK, 3, 20, 8))
	_m_step.custom_minimum_size = Vector2(86, 50)
	_m_step.size = Vector2(86, 50)
	_m_step.position = Vector2(512, 27)
	_mission.add_child(_m_step)
	# reward chip = the claim button: warm yellow once the mission is done
	mission_claim_button = Button.new()
	mission_claim_button.name = "Gorev_Odul"
	mission_claim_button.focus_mode = Control.FOCUS_NONE
	mission_claim_button.custom_minimum_size = Vector2(190, 72)
	mission_claim_button.position = Vector2(828, 16)
	mission_claim_button.pressed.connect(_claim)
	_mission.add_child(mission_claim_button)
	var chip := HBoxContainer.new()
	chip.alignment = BoxContainer.ALIGNMENT_CENTER
	chip.add_theme_constant_override("separation", 6)
	chip.set_anchors_preset(Control.PRESET_FULL_RECT)
	chip.offset_left = 12
	chip.offset_right = -12
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mission_claim_button.add_child(chip)
	var c := _art("banknot_orta.png", Vector2.ZERO, Vector2(60, 45))
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(c)
	_m_reward = _label("", 32)
	_m_reward.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(_m_reward)
	_m_gem_icon = _art("elmas_kucuk.png", Vector2.ZERO, Vector2(34, 32))
	_m_gem_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(_m_gem_icon)
	_m_gems = _label("", 28)
	_m_gems.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(_m_gems)
	# keep the chip's right edge in place when the gem part makes it wider; the 1/3 chip sits just left of it
	mission_claim_button.resized.connect(func():
		mission_claim_button.position.x = 1018.0 - mission_claim_button.size.x
		_m_step.position.x = mission_claim_button.position.x - 100.0)


func _build_side() -> void:
	helper_button = _icon_button("karo_yardimci_acik.png", "Yardimci", Vector2(26, 308), "BTN_YARDIMCI")
	helper_button.pressed.connect(func(): _toggle_sheet(helper_sheet))
	_ust.add_child(helper_button)
	_helper_badges["lock"] = _art("rozet_kilit.png", Vector2(78, 384))
	var n := _label_at("%d" % int(config.reputation_high_threshold), 26, Color.WHITE, 122, 418)
	n.add_theme_color_override("font_outline_color", INK)
	n.add_theme_constant_override("outline_size", 9)
	_helper_badges["lock_text"] = n
	_helper_badges["ok"] = _art("rozet_tamam.png", Vector2(96, 384))
	_helper_badges["new"] = _art("rozet_unlem.png", Vector2(92, 378))
	for k in ["lock", "lock_text", "ok", "new"]:
		_ust.add_child(_helper_badges[k])
	# the map: drag the scene with a finger; this button brings the camera back to the wash area
	map_button = _icon_button("karo_harita_acik.png", "Harita", Vector2(934, 308), "BTN_HARITA_AC")
	map_button.pressed.connect(_harita_ac)
	_harita.add_child(map_button)
	_build_harita_sayac()
	# reputation: shown in the scene, as a small star badge beside the wash area (asama1_kaldirim.gd)


## Under the map button: the city name and how many of its shops are open (Kaldırım and Mahalle Noktası are
## street stands, not shops; İlk Dükkân is the first). Display only, taps pass through to the map.
func _build_harita_sayac() -> void:
	harita_sayac = _card(Vector2(848, 446), Vector2(208, 96), 30, true)
	harita_sayac.name = "Harita_Sayac"
	_harita.add_child(harita_sayac)
	_harita_sehir = _label_at(_t("HARITA_SEHIR"), 30, Color.WHITE, 18, 40)
	harita_sayac.add_child(_harita_sehir)
	var ikon := _art("ekipman_dukkan.png", Vector2(14, 50), Vector2(36, 36))
	harita_sayac.add_child(ikon)
	ikon.size = Vector2(36, 36)   # a Panel does not size its children; set again once in the tree
	_harita_dukkan = _label_at("", 26, ON_DARK, 58, 80)
	harita_sayac.add_child(_harita_dukkan)


## Open shops in Sakarya: İlk Dükkân counts once bought; the street stands never count.
func dukkan_sayisi() -> int:
	return (1 if Save.has(Save.SHOP) else 0) + (1 if Save.has(Save.DUKKAN2) else 0) + (1 if Save.has(Save.DUKKAN3) else 0)


func _refresh_harita() -> void:
	var hedef := int(config.harita_dukkan_hedef) if config != null else 3
	var metin := _t("HARITA_DUKKAN") % [dukkan_sayisi(), hedef]
	_harita_dukkan.text = metin
	var w := maxf(_font.get_string_size(_harita_sehir.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x + 36.0, _font.get_string_size(metin, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 76.0)
	harita_sayac.size.x = maxf(176.0, ceilf(w))
	harita_sayac.position.x = 1056.0 - harita_sayac.size.x
	_access(harita_sayac, _t("HARITA_ERISIM") % [_harita_sehir.text, dukkan_sayisi(), hedef])
	if harita_ekrani != null and harita_ekrani.visible:
		harita_ekrani.yenile()
	if sozlesme != null and sozlesme.visible:
		sozlesme.guncelle()
	if metin != _harita_metin:
		_harita_metin = metin
		print("[KM] harita_sayac %s %s (dukkan_sahibi=%s stage=%d)" % [_harita_sehir.text, metin, Save.has(Save.SHOP), Save.stage])


## Opens the contract card for shop no in ilce; onay signs it (returns true when the money was taken).
func sozlesme_ac(no: int, ilce: String, onay: Callable) -> void:
	_close_all()
	sozlesme.onay = onay
	sozlesme.ac(no, ilce, config.sozlesme(ilce))


func _harita_ac() -> void:
	_close_all()
	harita_ekrani.ac()
	map_pressed.emit()


func _build_bottom() -> void:
	market_button = _icon_button("karo_sepet_mavi.png", "Market", Vector2(26, -196), "BTN_MARKET")
	market_button.pressed.connect(open_market)
	_alt.add_child(market_button)
	equipment_button = _icon_button("karo_cekic_secilen.png", "Ekipman", Vector2(876, -196), "BTN_EKIPMAN")
	equipment_button.pressed.connect(open_equipment)
	_alt.add_child(equipment_button)
	develop_button = equipment_button
	# a small dot when an upgrade can be bought now
	_equip_badge = _art("rozet_nokta.png", Vector2(1022, -208))
	_alt.add_child(_equip_badge)
	settings_button = _icon_button("ayar_yuvarlak.png", "Ayarlar", Vector2(950, -318), "BTN_AYARLAR")
	settings_button.pressed.connect(func(): _toggle_sheet(settings_sheet))
	_alt.add_child(settings_button)
	_build_equipment_sheet()
	_build_helper_sheet()
	_build_settings_sheet()
	_build_store_sheet()


## A sheet above the bottom buttons; it grows upwards, so its bottom edge stays put.
func _sheet(n: String) -> PanelContainer:
	var s := PanelContainer.new()
	s.name = n
	s.position = Vector2(20, SHEET_BOTTOM)
	s.custom_minimum_size = Vector2(1040, 0)
	var sb := _box(PANEL, INK, 5, 26, 18)
	sb.shadow_color = Color(INK, 0.22)
	sb.shadow_size = 1
	sb.shadow_offset = Vector2(0, 6)
	s.add_theme_stylebox_override("panel", sb)
	s.visible = false
	_alt.add_child(s)
	return s


## Sheets keep their bottom edge above the buttons and are exactly as tall as their content.
func _place_sheets() -> void:
	_harita.visible = not _sheets().any(func(s): return s != null and (s as Control).visible)
	for s in _sheets():
		var sh := s as PanelContainer
		if sh == null or not sh.visible:
			continue
		var h := sh.get_combined_minimum_size().y
		if not is_equal_approx(sh.size.y, h) or not is_equal_approx(sh.position.y, SHEET_BOTTOM - h):
			sh.size = Vector2(sh.size.x, h)
			sh.position.y = SHEET_BOTTOM - h


func _process(_delta: float) -> void:
	_place_sheets()


func _sheets() -> Array:
	return [_panel, helper_sheet, settings_sheet, store_sheet]


# ---------------------------------------------------------------- Ekipman / Market sheet
func _build_equipment_sheet() -> void:
	_panel = _sheet("Ekipman_Market")
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	_panel.add_child(root)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	root.add_child(tabs)
	tab_equipment_button = _button(_t("SEKME_EKIPMAN"), 30)
	tab_equipment_button.name = "Sekme_Ekipman"
	tab_market_button = _button(_t("SEKME_MARKET"), 30)
	tab_market_button.name = "Sekme_Market"
	for b in [tab_equipment_button, tab_market_button]:
		(b as Button).custom_minimum_size = Vector2(240, 72)
		tabs.add_child(b)
	tab_equipment_button.pressed.connect(_show_tab.bind("ekipman"))
	tab_market_button.pressed.connect(_show_tab.bind("market"))
	tab_market_button.visible = market_enabled
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs.add_child(gap)
	close_button = _close_button()
	tabs.add_child(close_button)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_equip_box = col
	root.add_child(col)
	var egrid := GridContainer.new()
	egrid.columns = 2
	egrid.add_theme_constant_override("h_separation", 12)
	egrid.add_theme_constant_override("v_separation", 12)
	col.add_child(egrid)
	for r in _rows():
		var id: String = r[0]
		var card := _shop_card("Ekipman_" + id)
		card.custom_minimum_size = Vector2(496, 224)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(h)
		var pic := _art(r[4], Vector2.ZERO, Vector2(196, 196))
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(pic)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 4)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(v)
		var ad := _label(_t(r[3]), 36)
		ad.add_theme_color_override("font_color", INK)
		ad.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ad.custom_minimum_size = Vector2(240, 0)
		ad.max_lines_visible = 2
		v.add_child(ad)
		# what buying it does, in one glyph and a short value
		var eff := HBoxContainer.new()
		eff.add_theme_constant_override("separation", 6)
		eff.mouse_filter = Control.MOUSE_FILTER_IGNORE
		eff.add_child(_art(r[5], Vector2.ZERO, Vector2(44, 44)))
		var el := _label(_effect_text(id), 28)
		el.add_theme_color_override("font_color", BLUE_D)
		el.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		eff.add_child(el)
		v.add_child(eff)
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(spacer)
		# bottom right: the price (buys it), or a tick once bought, or a lock
		var bottom := HBoxContainer.new()
		bottom.alignment = BoxContainer.ALIGNMENT_END
		bottom.add_theme_constant_override("separation", 8)
		bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(bottom)
		# the helper's conditions, short: hose, star 85, or the order count (only while locked)
		var kosul := HBoxContainer.new()
		kosul.add_theme_constant_override("separation", 4)
		kosul.mouse_filter = Control.MOUSE_FILTER_IGNORE
		kosul.visible = false
		bottom.add_child(kosul)
		var buy := _price_button("Fiyat_" + id)
		buy.pressed.connect(_emit.bind(id))
		bottom.add_child(buy)
		var tick := _art("tik_yesil.png", Vector2.ZERO, Vector2(78, 78))
		bottom.add_child(tick)
		var lock := _art("rozet_kilit.png", Vector2.ZERO, Vector2(56, 56))
		lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bottom.add_child(lock)
		egrid.add_child(card)
		equip_cards[id] = card
		equip_price_buttons[id] = buy
		buy_buttons[id] = buy
		_row_boxes[id] = card
		_equip_parts[id] = {"tick": tick, "lock": lock, "effect": el, "kosul": kosul}
	var market := VBoxContainer.new()
	market.add_theme_constant_override("separation", 10)
	_market_box = market
	root.add_child(market)
	if market_enabled:
		_build_market(market)
	_show_tab("ekipman")


func _build_market(market: VBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "Market_Kaydirma"
	scroll.custom_minimum_size = Vector2(1004, 700)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 14
	market.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	for p in Market.PRODUCTS:
		var id: String = p[0]
		var card := _shop_card("Kart_" + id)
		card.custom_minimum_size = Vector2(326, 348)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(v)
		var icon := TextureRect.new()
		icon.texture = load(Market.icon(id))
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(0, 236)
		icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
		# shown smaller than drawn: these icons keep mipmaps so they shrink cleanly
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(icon)
		# under the picture: the short name, and on the right the price (buys it), a tick or a lock
		var bottom := HBoxContainer.new()
		bottom.add_theme_constant_override("separation", 6)
		bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(bottom)
		var ad := _label(Market.text(id, "KISA"), 30)
		ad.add_theme_color_override("font_color", INK)
		ad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ad.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ad.custom_minimum_size = Vector2(60, 66)
		ad.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ad.max_lines_visible = 2
		bottom.add_child(ad)
		var buy := _price_button("Fiyat_" + id)
		buy.pressed.connect(_emit.bind(id))
		bottom.add_child(buy)
		var tick := _art("tik_yesil.png", Vector2.ZERO, Vector2(76, 76))
		tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bottom.add_child(tick)
		var lock := _art("rozet_kilit.png", Vector2.ZERO, Vector2(54, 54))
		lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bottom.add_child(lock)
		grid.add_child(card)
		market_cards[id] = card
		market_price_buttons[id] = buy
		_card_parts[id] = {"lock": lock, "badge": tick}


## A shop card: a plain panel, tapping it does nothing; the price on it is the buy button.
func _shop_card(n: String) -> PanelContainer:
	var c := PanelContainer.new()
	c.name = n
	c.mouse_filter = Control.MOUSE_FILTER_PASS   # a drag on a card still scrolls the list
	c.add_theme_stylebox_override("panel", _kart_kutu(false))
	return c


## Shop card face: light with a navy outline and a dark lower edge; green with a green rim once bought.
func _kart_kutu(alindi: bool) -> StyleBox:
	var k := ParlakKutu.yap(Color("eefaf0") if alindi else Color("f3f7ff"), Color("8fd39a") if alindi else Color("c3cfe8"), 6, 24, 12)
	k.cizgi = GREEN_OK if alindi else Color("2a3a6e")
	k.cizgi_px = 4 if alindi else 3
	k.isik = 0.0
	return k


## The price on a card, as a button: banknote and amount; grey (still readable) while the balance is short.
func _price_button(n: String) -> Button:
	var b := _button("", 34)
	b.name = n
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.custom_minimum_size = Vector2(150, 76)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_stylebox_override("normal", ParlakKutu.yap(REWARD, REWARD_D, 8, 24, 14))
	b.add_theme_stylebox_override("hover", ParlakKutu.yap(REWARD.lightened(0.1), REWARD_D, 8, 24, 14))
	b.add_theme_stylebox_override("pressed", ParlakKutu.yap(REWARD.darkened(0.06), REWARD_D, 2, 24, 14))
	var kapali := ParlakKutu.yap(Color("dde3ef"), Color("b4bdd0"), 6, 24, 14)
	kapali.cizgi = Color(INK, 0.45)
	kapali.isik = 0.2
	b.add_theme_stylebox_override("disabled", kapali)
	for st in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(st, INK)
	b.add_theme_color_override("font_disabled_color", Color(INK, 0.72))
	return b


## A TL price as the shop writes it: ₺1.500.
func _tl(v: int) -> String:
	return (config.para_simgesi if config != null else "") + _fmt(v)


## × in the sheet's top right corner: a dark round button, big enough for a thumb (88 px).
func _close_button() -> Button:
	var b := Button.new()
	b.name = "Kapat"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(88, 88)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_stylebox_override("normal", ParlakKutu.yap(Color("2b3760"), Color("10162c"), 6, 44, 0))
	b.add_theme_stylebox_override("hover", ParlakKutu.yap(Color("35426f"), Color("10162c"), 6, 44, 0))
	b.add_theme_stylebox_override("pressed", ParlakKutu.yap(Color("222c4f"), Color("10162c"), 1, 44, 0))
	# the cross: two white bars, drawn rather than a glyph so it sits exactly in the middle
	for deg in [45.0, -45.0]:
		var bar := ColorRect.new()
		bar.color = Color.WHITE
		bar.size = Vector2(44, 8)
		bar.position = Vector2(44 - 22, 41 - 4)   # the face's centre (above the 6 px lower edge)
		bar.pivot_offset = Vector2(22, 4)
		bar.rotation_degrees = deg
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(bar)
	b.pressed.connect(_close_all)
	_access(b, _t("BTN_KAPAT"))
	return b


# ---------------------------------------------------------------- side sheets
func _sheet_title(parent: Container, key: String) -> void:
	var t := _label(_t(key), 34)
	parent.add_child(t)


func _build_helper_sheet() -> void:
	helper_sheet = _sheet("Yardimci_Panel")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	helper_sheet.add_child(v)
	_sheet_title(v, "YARDIMCI_BASLIK")
	_helper_status = _label("", 26)
	_helper_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_helper_status)
	_helper_conditions = VBoxContainer.new()
	_helper_conditions.add_theme_constant_override("separation", 6)
	v.add_child(_helper_conditions)
	_helper_to_equipment = _button(_t("YARDIMCI_EKIPMANA"), 28)
	_helper_to_equipment.name = "Yardimci_Ekipmana"
	_helper_to_equipment.custom_minimum_size = Vector2(320, 72)
	_helper_to_equipment.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_helper_to_equipment.pressed.connect(func(): _close_all(); open_equipment())
	v.add_child(_helper_to_equipment)




func _build_settings_sheet() -> void:
	settings_sheet = _sheet("Ayarlar_Panel")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	settings_sheet.add_child(v)
	_sheet_title(v, "AYAR_BASLIK")
	var sound := HBoxContainer.new()
	sound.add_theme_constant_override("separation", 12)
	v.add_child(sound)
	var sl := _label(_t("AYAR_SES"), 30)
	sl.custom_minimum_size = Vector2(200, 0)
	sound.add_child(sl)
	for on in [true, false]:
		var b := _button(_t("AYAR_ACIK" if on else "AYAR_KAPALI"), 28)
		b.name = "Ses_" + ("Acik" if on else "Kapali")
		b.custom_minimum_size = Vector2(200, 72)
		b.pressed.connect(func(): Save.set_sound(on))
		sound.add_child(b)
		sound_buttons[on] = b
	var lang := HBoxContainer.new()
	lang.add_theme_constant_override("separation", 12)
	v.add_child(lang)
	var ll := _label(_t("AYAR_DIL"), 30)
	ll.custom_minimum_size = Vector2(200, 0)
	lang.add_child(ll)
	for code in ["tr", "en"]:
		var b := _button(_t("DIL_TR") if code == "tr" else "%s · %s" % [_t("DIL_EN"), _t("AYAR_YAKINDA")], 28)
		b.name = "Dil_" + code
		b.custom_minimum_size = Vector2(200, 72)
		b.disabled = not code in Save.LANGUAGES
		b.pressed.connect(func(): Save.set_language(code))
		lang.add_child(b)
		language_buttons[code] = b


func _build_store_sheet() -> void:
	store_sheet = _sheet("Elmas_Paketi_Panel")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	store_sheet.add_child(v)
	_sheet_title(v, "MAGAZA_BASLIK")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	row.add_child(_art("elmas.png", Vector2.ZERO, Vector2(90, 82)))
	var amount := _label(_t("MAGAZA_ICERIK") % Magaza.ELMAS, 40)
	amount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	amount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(amount)
	store_buy_button = _button("", 32)
	store_buy_button.name = "Elmas_Satin_Al"
	store_buy_button.custom_minimum_size = Vector2(260, 84)
	store_buy_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	store_buy_button.pressed.connect(func(): Magaza.satin_al())
	row.add_child(store_buy_button)
	_store_status = _label("", 24)
	_store_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_store_status)
	Magaza.durum_degisti.connect(_refresh_store)


func _refresh_store() -> void:
	if gem_button == null:
		return
	gem_button.visible = Magaza.etkin()
	if not Magaza.etkin():
		store_sheet.visible = false
		return
	var ready := Magaza.fiyat_metni != ""
	# the price is the store's own localized text
	store_buy_button.text = Magaza.fiyat_metni if ready else _t("MAGAZA_YUKLENIYOR")
	store_buy_button.disabled = not ready or Magaza.durum in ["satin_aliniyor", "hazirlaniyor"]
	_access(store_buy_button, "%s · %s" % [_t("MAGAZA_ICERIK") % Magaza.ELMAS, store_buy_button.text])
	var notes: Array = []
	if Magaza.son_mesaj_anahtari != "":
		notes.append(_t(Magaza.son_mesaj_anahtari))
	if not Magaza.canli():
		notes.append(_t("MAGAZA_TEST"))
	_store_status.text = "\n".join(notes)


# ---------------------------------------------------------------- order result, bay 2
func _build_result_panel() -> void:
	_result_panel = PanelContainer.new()
	_result_panel.name = "Siparis_Sonucu"
	_result_panel.position = Vector2(190, 300)
	_result_panel.custom_minimum_size = Vector2(420, 0)
	_result_panel.add_theme_stylebox_override("panel", _box(PANEL, INK, 5, 26, 16))
	_result_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_panel.visible = false
	_ust.add_child(_result_panel)
	_result_box = VBoxContainer.new()
	_result_box.add_theme_constant_override("separation", 4)
	_result_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_panel.add_child(_result_box)


func _build_bay2() -> void:
	# bay 2 plus on its pad + price balloon above it (older scenes; stage 1 hides it)
	plus_button = TextureButton.new()
	plus_button.name = "Arti_Alan2"
	plus_button.texture_normal = load(DIR + "arayuz/alan2_arti.png")
	plus_button.position = _pos("arayuz/alan2_arti.png")
	plus_button.focus_mode = Control.FOCUS_NONE
	plus_button.pressed.connect(_toggle_popover)
	_access(plus_button, _t("ALAN2_AD"))
	_ust.add_child(plus_button)
	_popover = PanelContainer.new()
	_popover.position = Vector2(574, 846)
	_popover.custom_minimum_size = Vector2(290, 0)
	_popover.add_theme_stylebox_override("panel", _box(PANEL, INK, 5, 26, 16))
	_popover.visible = false
	_ust.add_child(_popover)
	var pc := VBoxContainer.new()
	pc.add_theme_constant_override("separation", 6)
	_popover.add_child(pc)
	var t1 := _label(_t("ALAN2_AD"), 28)
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pc.add_child(t1)
	var price := _coin_amount(44, 44)
	(price[0] as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	(price[1] as Label).text = _fmt(config.bay2_price)
	pc.add_child(price[0])
	open_bay_button = _button(_t("BTN_AC"), 32)
	open_bay_button.name = "Ac_Alan2"
	open_bay_button.custom_minimum_size = Vector2(200, 72)
	open_bay_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	open_bay_button.pressed.connect(_emit.bind(Save.BAY2))
	pc.add_child(open_bay_button)


# ---------------------------------------------------------------- state
func panel_open() -> bool:
	for s in _sheets():
		if s != null and s.visible:
			return true
	return _popover.visible


func market_open() -> bool:
	return _panel.visible and _market_box.visible


func equipment_open() -> bool:
	return _panel.visible and _equip_box.visible


func set_stats(cars_per_minute: float) -> void:
	_rate_value = int(round(cars_per_minute * (gelir_siparis if gelir_siparis > 0 else config.payout_per_car)))
	_rate.text = _t("HUD_GELIR") % _fmt(_rate_value)
	if _money != null:
		_fit_pills()
	_access(_rate, _t("HUD_GELIR_ERISIM") % _fmt(_rate_value))


## The dark pills are as wide as their numbers (right edge of the gem pill stays put).
func _fit_pills() -> void:
	var bw := _font.get_string_size(_balance.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 68).x + 8.0   # + the dark rim
	var rw := _font.get_string_size(_rate.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	_money.size.x = maxf(260.0, maxf(124.0 + bw, 176.0 + rw) + 30.0)
	var gw := _font.get_string_size(_gems.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 50).x + 7.0
	_gem_pill.size.x = maxf(160.0, 90.0 + gw + 30.0)
	_gem_pill.position.x = 1056.0 - _gem_pill.size.x
	if hava_ikonu != null:
		hava_ikonu.position.x = _gem_pill.position.x - 92.0
		hava_ikonu.size = Vector2(76, 76)


func refresh() -> void:
	_balance.text = _fmt(Save.balance)
	_access(_balance, _t("HUD_BAKIYE_ERISIM") % _fmt(Save.balance))
	if _rate.text == "":
		set_stats(0.0)
	_gems.text = _fmt(Save.gems)
	_fit_pills()
	_access(_gems, _t("HUD_ELMAS_ERISIM") % _fmt(Save.gems))
	var buyable := false
	for r in _rows():
		var id: String = r[0]
		if can_buy(id):
			buyable = true
	_equip_badge.visible = buyable
	_refresh_equipment()
	var bay2_owned := Save.has(Save.BAY2)
	plus_button.visible = show_bay2_plus and not bay2_owned
	if bay2_owned:
		_popover.visible = false
	open_bay_button.disabled = Save.balance < config.bay2_price
	open_bay_button.text = _t("DURUM_YETMIYOR") if open_bay_button.disabled else _t("BTN_AC")
	_refresh_market()
	_refresh_mission()
	_refresh_helper()
	_refresh_settings()
	_refresh_store()
	_refresh_harita()


func _price(id: String) -> int:
	if id.begins_with("oto_makine_"):
		id = "oto_makine_1"   # one price for every shop's machine
	match id:
		"pressure_hose": return config.pressure_hose_price
		"bay2": return config.bay2_price
		"fast_dryer": return config.fast_dryer_price
		"kurulama_yardimcisi": return config.drying_helper_price
		"ilk_dukkan": return int(config.sozlesme("Adapazarı")["toplam"])
		"oto_makine_1": return config.oto_makine_fiyat
	return 0


## The equipment can be bought right now (shown, not owned, not locked, affordable).
func can_buy(id: String) -> bool:
	return not hidden_rows.has(id) and not Save.has(id) and str(locked_rows.get(id, "")) == "" and Save.balance >= _price(id)


## One decimal in the language's own way (Turkish: 4,8).
func _dec(v: float) -> String:
	var t := "%.1f" % v
	return t.replace(".", ",") if TranslationServer.get_locale().substr(0, 2) in DOT_LOCALES else t


## The short effect of an equipment, read from the game settings.
func _effect_text(id: String) -> String:
	if id.begins_with("oto_makine_"):
		id = "oto_makine_1"
	match id:
		"pressure_hose": return _t("ETKI_SANIYE") % _dec(config.kaldirim_rinse_seconds * (1.0 - config.pressure_hose_rinse_multiplier))
		"fast_dryer": return _t("ETKI_SANIYE") % _dec(config.kaldirim_dry_seconds * (1.0 - config.fast_dryer_multiplier))
		"kurulama_yardimcisi": return _t("ETKI_CALISAN")
		"ilk_dukkan": return _t("ETKI_BOLME")
		"oto_makine_1":
			# time the machine saves against foaming and rinsing by hand (with the pressure hose)
			var el := config.kaldirim_foam_seconds + config.kaldirim_rinse_seconds * config.pressure_hose_rinse_multiplier
			return _t("ETKI_SANIYE") % _dec(maxf(0.0, el - config.makine_kopuk_saniye - config.makine_durulama_saniye))
	return ""


func _row(id: String) -> Array:
	for r in ROWS:
		if r[0] == id:
			return r
	return []


## Hose ✓/lock, star with 85 ✓/lock, and — in the trial — "or" the order count (e.g. 4/6).
func _kosul_doldur(k: HBoxContainer) -> void:
	for c in k.get_children():
		k.remove_child(c)
		c.queue_free()
	var mini := func(file: String, w: float, h: float) -> TextureRect:
		return _art(file, Vector2.ZERO, Vector2(w, h))
	k.add_child(mini.call("gorev_hortum.png", 38, 38))
	k.add_child(mini.call("tik_yesil.png" if bool(yardimci_kosul.get("hortum", false)) else "rozet_kilit.png", 26, 26))
	var sep := _label("·", 26)
	k.add_child(sep)
	k.add_child(mini.call("yildiz.png", 34, 32))
	var rl := _label(str(int(yardimci_kosul.get("itibar", 85))), 24)
	rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	k.add_child(rl)
	if bool(yardimci_kosul.get("itibar_tamam", false)):
		k.add_child(mini.call("tik_yesil.png", 26, 26))
	var esik := int(yardimci_kosul.get("siparis_esigi", 0))
	if esik > 0:
		var veya := _label("/", 26)
		veya.add_theme_color_override("font_color", Color(TEXT, 0.6))
		k.add_child(veya)
		k.add_child(mini.call("gorev_siparis.png", 36, 36))
		var sl := _label("%d/%d" % [mini(int(yardimci_kosul.get("siparis", 0)), esik), esik], 24)
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		k.add_child(sl)


func _refresh_equipment() -> void:
	if equip_price_buttons.is_empty():
		return
	for r in _rows():
		var id: String = r[0]
		var parts: Dictionary = _equip_parts[id]
		var owned := Save.has(id)
		var locked := not owned and str(locked_rows.get(id, "")) != ""
		var card: Control = equip_cards[id]
		card.visible = not hidden_rows.has(id)
		var buy: Button = equip_price_buttons[id]
		buy.text = _tl(_price(id))
		buy.visible = not owned and not locked
		card.add_theme_stylebox_override("panel", _kart_kutu(owned))
		buy.disabled = not can_buy(id)
		(parts["tick"] as Control).visible = owned
		(parts["lock"] as Control).visible = locked
		var kosul_kutu: HBoxContainer = parts["kosul"]
		kosul_kutu.visible = locked and id == "kurulama_yardimcisi" and not yardimci_kosul.is_empty()
		if kosul_kutu.visible:
			_kosul_doldur(kosul_kutu)
			(parts["lock"] as Control).visible = false
		var state := _t("DURUM_ALINDI") if owned else (_t("DURUM_KILITLI") if locked else _fmt(_price(id)))
		_access(card, "%s · %s · %s" % [_t(r[3]), _effect_text(id), state])
		_access(buy, "%s · %s · %s" % [_t(r[3]), _fmt(_price(id)), _t("BTN_AL")])


func _rows() -> Array:
	return ROWS.filter(func(r): return r[0] in upgrade_ids)


func _refresh_mission() -> void:
	var m := Gorevler.current()
	_mission.visible = not m.is_empty()
	if m.is_empty():
		_m_id = ""
		return
	var id: String = m[0]
	var goal := int(m[3])
	var p := mini(Gorevler.progress(id), goal)
	var done := p >= goal
	_m_id = id
	_m_icon.texture = load(ART + str(m[2]))
	_m_title.text = _t(m[1])
	_m_fill.visible = p > 0
	_m_fill.size.x = maxf(32.0, BAR_W * float(p) / float(goal))
	_m_count.text = "%d/%d" % [p, goal]
	_m_reward.text = "+%s" % _fmt(Gorevler.coins(m))
	_m_gem_icon.visible = int(m[5]) > 0
	_m_gems.visible = int(m[5]) > 0
	_m_gems.text = "+%d" % int(m[5])
	mission_claim_button.disabled = not done
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBox
		if done:
			# warm yellow, raised: a thin top light and a dark lower edge
			sb = ParlakKutu.yap(REWARD.darkened(0.06) if st == "pressed" else (REWARD.lightened(0.08) if st == "hover" else REWARD), REWARD_D, 2 if st == "pressed" else 7, 36, 12)
		else:
			sb = _box(Color(0.03, 0.06, 0.16, 0.42), Color(1, 1, 1, 0.35), 3, 36)
		mission_claim_button.add_theme_stylebox_override(st, sb)
	for l in [_m_reward, _m_gems]:
		(l as Label).add_theme_color_override("font_color", INK if done else Color.WHITE)
	_m_step.text = "%d/%d" % [Gorevler.LIST.find(m) + 1, Gorevler.LIST.size()]
	mission_claim_button.reset_size()
	_access(mission_claim_button, (_t("GOREV_ODUL_AL_ERISIM") if done else _t("GOREV_ODUL_ERISIM")) % [_fmt(Gorevler.coins(m)), int(m[5])])
	# a gentle pulse while the reward waits
	if done and _m_pulse == null:
		mission_claim_button.pivot_offset = mission_claim_button.size * 0.5
		_m_pulse = mission_claim_button.create_tween().set_loops()
		_m_pulse.tween_property(mission_claim_button, "scale", Vector2.ONE * 1.06, 0.5).set_trans(Tween.TRANS_SINE)
		_m_pulse.tween_property(mission_claim_button, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_SINE)
	elif not done and _m_pulse != null:
		_m_pulse.kill()
		_m_pulse = null
		mission_claim_button.scale = Vector2.ONE
	for i in _m_dots.size():
		var mid: String = Gorevler.LIST[i][0]
		var col := TEAL if Save.mission_claimed(mid) else (YEL if mid == id else MUTED)
		(_m_dots[i] as Panel).add_theme_stylebox_override("panel", _box(col, INK, 3, 9))


func _claim() -> void:
	if _m_id == "":
		return
	var id := _m_id
	if Gorevler.claim(id):
		print("[KM] mission_reward_taken id=%s (button)" % id)
		if _m_pulse != null:
			_m_pulse.kill()
			_m_pulse = null
		mission_claim_button.scale = Vector2.ONE
		_balance.pivot_offset = _balance.size * 0.5
		var tw := _balance.create_tween()
		tw.tween_property(_balance, "scale", Vector2.ONE * 1.18, 0.12)
		tw.tween_property(_balance, "scale", Vector2.ONE, 0.18)
	refresh()


func _refresh_helper() -> void:
	var owned := Save.has(Save.HELPER)
	var locked := not owned and locked_rows.has(Save.HELPER)
	(_helper_badges["lock"] as Control).visible = locked
	(_helper_badges["lock_text"] as Control).visible = locked
	(_helper_badges["ok"] as Control).visible = owned
	(_helper_badges["new"] as Control).visible = not owned and not locked and Save.balance >= config.drying_helper_price
	_helper_status.text = _t("YARDIMCI_CALISIYOR") if owned else (_t("YARDIMCI_KILITLI") if locked else _t("YARDIMCI_ACIK"))
	for c in _helper_conditions.get_children():
		_helper_conditions.remove_child(c)
		c.queue_free()
	if not owned:
		var conds := [[Save.has(Save.PRESSURE_HOSE), _t("YARDIMCI_KOSUL_HORTUM")],
			[Save.reputation_85_reached, _t("YARDIMCI_KOSUL_ITIBAR") % int(config.reputation_high_threshold)]]
		if config.yardimci_siparis_esigi > 0:
			conds.append([Save.orders_done >= config.yardimci_siparis_esigi, _t("YARDIMCI_KOSUL_SIPARIS") % [config.yardimci_siparis_esigi, mini(Save.orders_done, config.yardimci_siparis_esigi), config.yardimci_siparis_esigi]])
		for c in conds:
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 10)
			h.add_child(_art("rozet_tamam.png" if c[0] else "rozet_kilit.png", Vector2.ZERO, Vector2(40, 40)))
			var l := _label(c[1], 26)
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(l)
			_helper_conditions.add_child(h)
	_helper_to_equipment.visible = not owned
	var state := _t("YARDIMCI_CALISIYOR") if owned else (_t("DURUM_KILITLI") if locked else _t("YARDIMCI_ACIK"))
	_access(helper_button, "%s · %s" % [_t("BTN_YARDIMCI"), state])




func _refresh_settings() -> void:
	for on in sound_buttons:
		_style_choice(sound_buttons[on], on == Save.sound_on)
	for code in language_buttons:
		_style_choice(language_buttons[code], code == Save.language)


## The face for a satisfaction score: the same thresholds as the reputation bands.
func _mood(score: int) -> String:
	if score >= int(config.reputation_high_threshold):
		return "mutlu"
	if score < int(config.reputation_low_threshold):
		return "uzgun"
	return "orta"


func reputation_text() -> String:
	var r := Reputation.average(Save.recent_scores, config.reputation_window)
	if r < 0.0:
		return _t("ITIBAR_YOK")
	return _t("ITIBAR_SATIR") % [Reputation.text(r), mini(config.reputation_window, Save.recent_scores.size())]


func _refresh_market() -> void:
	if not market_enabled or market_price_buttons.is_empty():
		return
	for p in Market.PRODUCTS:
		var id: String = p[0]
		var parts: Dictionary = _card_parts[id]
		var on_sale := Market.on_sale(id)
		var owned := Save.has(id)
		var buy: Button = market_price_buttons[id]
		buy.text = _tl(Market.price(id, config))
		buy.visible = on_sale and not owned
		(market_cards[id] as Control).add_theme_stylebox_override("panel", _kart_kutu(owned))
		buy.disabled = Save.balance < Market.price(id, config)
		(parts["badge"] as Control).visible = owned
		(parts["lock"] as Control).visible = not on_sale and not owned
		var state := _t("DURUM_ALINDI") if owned else (_t("MARKET_KILIT_ROZET") % Market.service(id) if not on_sale else _fmt(Market.price(id, config)))
		_access(market_cards[id], "%s · %s · %s" % [Market.text(id, "AD"), Market.text(id, "ETKI"), state])
		_access(buy, "%s · %s · %s" % [Market.text(id, "KISA"), buy.text, _t("BTN_AL")])


# ---------------------------------------------------------------- opening and closing
func open_market() -> void:
	if not market_enabled:
		return
	if market_open():
		_close_all()
		return
	_close_all()
	_panel.visible = true
	_show_tab("market")


func open_equipment() -> void:
	if equipment_open():
		_close_all()
		return
	_close_all()
	_refresh_equipment()
	_panel.visible = true
	_show_tab("ekipman")


func _toggle_sheet(s: PanelContainer) -> void:
	var was := s.visible
	_close_all()
	s.visible = not was
	if s.visible:
		refresh()
		s.reset_size()
		_place_sheets()


func _close_all() -> void:
	for s in _sheets():
		if s != null:
			s.visible = false
	_popover.visible = false


func _show_tab(which: String) -> void:
	_equip_box.visible = which == "ekipman"
	_market_box.visible = which == "market"
	_style_choice(tab_equipment_button, which == "ekipman")
	_style_choice(tab_market_button, which == "market")
	_panel.reset_size()
	_place_sheets()


## Shown at the end of an order: the reward in foam coins, satisfaction and why it went up.
func show_order_result(title: String, score_line: String, reasons: Array, coins := 0) -> void:
	for c in _result_box.get_children():
		_result_box.remove_child(c)
		c.queue_free()
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_box.add_child(head)
	head.add_child(_label(title, 30))
	if coins > 0:
		var amount := _coin_amount(30, 38)
		(amount[1] as Label).text = "+" + _fmt(coins)
		head.add_child(amount[0])
	if score_line != "":
		var sc := _label(score_line, 26)
		sc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_result_box.add_child(sc)
	for r in reasons:
		var l := _label(str(r), 24)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", TEAL_D)
		_result_box.add_child(l)
	_result_panel.reset_size()
	_result_panel.position.x = 540.0 - _result_panel.size.x * 0.5
	_result_panel.modulate.a = 1.0
	_result_panel.visible = true
	var tw := _result_panel.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(_result_panel, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func(): _result_panel.visible = false)


## A short card when an order is done: face, satisfaction %, money earned and the products that helped.
## extras: [[icon path, points], ...]
## Weather shown in the top bar: "yagmur" shows the cloud, anything else hides it.
func hava_ayarla(h: String) -> void:
	hava_ikonu.visible = h == "yagmur"
	_access(hava_ikonu, _t("HAVA_YAGMUR"))


## happier = one step happier face (rainy day: the muddy car left clean).
func show_order_card(score: int, coins: int, extras: Array, happier := false) -> void:
	for c in _result_box.get_children():
		_result_box.remove_child(c)
		c.queue_free()
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_box.add_child(h)
	var mood := _mood(score)
	if happier:
		mood = {"uzgun": "orta", "orta": "mutlu"}.get(mood, mood)
	h.add_child(_art("yuz_%s.png" % mood, Vector2.ZERO, Vector2(96, 96)))
	var pct := _label("%%%d" % mini(score, 100), 52)
	pct.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(pct)
	var money := _coin_amount(40, 46)
	(money[1] as Label).text = "+" + _fmt(coins)
	(money[0] as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(money[0])
	var said: Array = []
	if not extras.is_empty():
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_result_box.add_child(row)
		for e in extras:
			var it := HBoxContainer.new()
			it.add_theme_constant_override("separation", 4)
			it.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ic := TextureRect.new()
			ic.texture = load(str(e[0]))
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = Vector2(52, 58)
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			it.add_child(ic)
			var pl := _label("+%d" % int(e[1]), 30)
			pl.add_theme_color_override("font_color", BLUE_D)
			pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			it.add_child(pl)
			row.add_child(it)
			said.append("+%d" % int(e[1]))
	_access(_result_panel, _t("SIPARIS_ERISIM") % [mini(score, 100), _t("YUZ_" + mood.to_upper()), _fmt(coins)])
	_result_panel.reset_size()
	_result_panel.position.x = 540.0 - _result_panel.size.x * 0.5
	_result_panel.modulate.a = 1.0
	_result_panel.visible = true
	var tw := _result_panel.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(_result_panel, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func(): _result_panel.visible = false)
	print("[KM] siparis_karti mood=%s yuzde=%d para=%d katkilar=%s" % [mood, mini(score, 100), coins, said])


## Running costs were paid: banknote and the total, then the helper's salary and the shop's rent with their icons.
func show_expense_card(maas: int, kira: int, eksik: int) -> void:
	if _gider_panel == null:
		_gider_panel = PanelContainer.new()
		_gider_panel.name = "Gider_Karti"
		_gider_panel.add_theme_stylebox_override("panel", _box(PANEL, INK, 5, 26, 14))
		_gider_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ust.add_child(_gider_panel)
	for c in _gider_panel.get_children():
		_gider_panel.remove_child(c)
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gider_panel.add_child(v)
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 10)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var total := _coin_amount(40, 46)
	(total[1] as Label).text = "−" + _fmt(maas + kira)
	(total[1] as Label).add_theme_color_override("font_color", Color("d63c2f"))
	top.add_child(total[0])
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row)
	for part in [["etki_calisan.png", maas], ["gider_kira.png", kira]]:
		if int(part[1]) <= 0:
			continue
		var it := HBoxContainer.new()
		it.add_theme_constant_override("separation", 4)
		it.mouse_filter = Control.MOUSE_FILTER_IGNORE
		it.add_child(_art(part[0], Vector2.ZERO, Vector2(40, 40)))
		var l := _label(_fmt(int(part[1])), 28)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		it.add_child(l)
		row.add_child(it)
	if eksik > 0:
		var e := _label(_t("GIDER_EKSIK") % _fmt(eksik), 26)
		e.add_theme_color_override("font_color", Color("d63c2f"))
		e.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(e)
	_access(_gider_panel, _t("GIDER_ERISIM") % [_fmt(maas), _fmt(kira), _fmt(eksik)])
	_gider_panel.reset_size()
	_gider_panel.position = Vector2(540.0 - _gider_panel.size.x * 0.5, 470)
	_gider_panel.modulate.a = 1.0
	_gider_panel.visible = true
	var tw := _gider_panel.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(_gider_panel, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func(): _gider_panel.visible = false)


var _gider_panel: PanelContainer


func result_visible() -> bool:
	return _result_panel.visible


## The always-on parts of the HUD (no sheets, no order result), for the "does it cover the car" check.
func fixed_rects() -> Dictionary:
	var out := {}
	for g in [_ust, _alt, _harita]:
		for c in (g as Control).get_children():
			var ctrl := c as Control
			if ctrl == null or not ctrl.visible or ctrl in _sheets() or ctrl == _result_panel or ctrl == _popover:
				continue
			out[ctrl.name] = ctrl.get_global_rect()
	return out


func _toggle_popover() -> void:
	var was := _popover.visible
	_close_all()
	_popover.visible = not was


func _emit(id: String) -> void:
	upgrade_pressed.emit(id)


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", TEXT)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", size)
	_style_choice(b, true)
	b.add_theme_color_override("font_disabled_color", Color(INK, 0.45))
	var kapali := ParlakKutu.yap(MUTED, MUTED.darkened(0.18), 4, 22)
	kapali.cizgi = Color(INK, 0.3)
	kapali.isik = 0.2
	b.add_theme_stylebox_override("disabled", kapali)
	return b


## on = an active / chosen button (solid teal, white text); off = a quiet choice (white, ink text).
func _style_choice(b: Button, on: bool) -> void:
	var bg := BLUE if on else CARD
	var line := BLUE_D if on else Color(INK, 0.35)
	var fc := Color.WHITE if on else TEXT
	b.add_theme_stylebox_override("normal", _key(bg, line, on))
	b.add_theme_stylebox_override("hover", _key(bg.lightened(0.08), line, on))
	b.add_theme_stylebox_override("pressed", _key(BLUE_D if on else Color("e8efff"), line, false))
	for st in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(st, fc)


## A pressable key: a thin light along the top and a dark lower edge (deeper on the active one).
func _key(bg: Color, line: Color, raised: bool) -> StyleBox:
	var edge := line if line.a > 0.9 else bg.darkened(0.2)
	var k := ParlakKutu.yap(bg, edge, 8 if raised else 4, 22)
	k.cizgi = Color(INK, 0.85) if raised else Color(INK, 0.4)
	k.cizgi_px = 4 if raised else 3
	return k


func _box(bg: Color, border: Color, w: int, radius: int, pad: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.6
	sb.content_margin_bottom = pad * 0.6
	return sb


## Thousands grouped the way the chosen language writes them (Turkish: 1.250).
func _fmt(n: int) -> String:
	var sep := "." if TranslationServer.get_locale().substr(0, 2) in DOT_LOCALES else ","
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = sep + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
