extends CanvasLayer
## Top strip: balance (left) and cars per minute (right), kept over the sidewalks so the
## road stays clear. Bottom-right: one compact "Geliştir" button opening a small panel
## with the upgrades. The plus on the empty bay 2 pad shows its opening price.

signal upgrade_pressed(id: String)

const INK := Color("1f3554")
const CREAM := Color("f6ecd6")
const PAPER := Color("fbf4e4")
const TEAL := Color("2aa69d")
const MUTED := Color("e7dfcc")
## [id, name, short effect]
const ROWS := [
	["pressure_hose", "Basınçlı hortum", "Daha hızlı durulama"],
	["fast_dryer", "Hızlı kurutma", "Kurutma sırası kısalır"],
]

var config: WashConfig
var develop_button: Button
var plus_button: Button
var open_bay_button: Button
var buy_buttons := {}
var _balance: Label
var _rate: Label
var _panel: PanelContainer
var _popover: PanelContainer
var _row_titles := {}


func _ready() -> void:
	_build()
	Save.changed.connect(refresh)
	refresh()


func panel_open() -> bool:
	return _panel.visible or _popover.visible


func set_stats(cars_per_minute: float) -> void:
	_rate.text = ("%.1f araç/dk" % cars_per_minute).replace(".", ",")


func refresh() -> void:
	_balance.text = "₺" + _fmt(Save.balance)
	for r in ROWS:
		var id: String = r[0]
		var owned := Save.has(id)
		var price := _price(id)
		(_row_titles[id] as Label).text = "%s · ₺%s" % [r[1], _fmt(price)]
		var b: Button = buy_buttons[id]
		b.text = "Alındı" if owned else "Al"
		b.disabled = owned or Save.balance < price
	var bay2_owned := Save.has(Save.BAY2)
	plus_button.visible = not bay2_owned
	if bay2_owned:
		_popover.visible = false
	open_bay_button.disabled = Save.balance < config.bay2_price
	open_bay_button.text = "Yetmiyor" if open_bay_button.disabled else "Aç"


func _price(id: String) -> int:
	match id:
		"pressure_hose": return config.pressure_hose_price
		"bay2": return config.bay2_price
		"fast_dryer": return config.fast_dryer_price
	return 0


func _build() -> void:
	# top strip: two small pills over the sidewalks
	var bal := _pill(Rect2(24, 44, 236, 84))
	_balance = _label("₺0", 44)
	bal.add_child(_balance)
	var rate := _pill(Rect2(800, 44, 256, 84))
	_rate = _label("0 araç/dk", 34)
	rate.add_child(_rate)

	# bottom-right: compact "Geliştir"
	develop_button = _button("Geliştir", 42, Rect2(836, 1790, 220, 96))
	develop_button.name = "Gelistir"
	develop_button.add_theme_stylebox_override("normal", _box(PAPER, TEAL, 6, 28))
	develop_button.pressed.connect(_toggle_panel)
	add_child(develop_button)

	# upgrade panel: above the button, right of the main lane, below the dryer queue spot
	_panel = PanelContainer.new()
	_panel.position = Vector2(584, 1548)
	_panel.custom_minimum_size = Vector2(472, 0)
	_panel.add_theme_stylebox_override("panel", _box(CREAM, INK, 5, 26, 16))
	_panel.visible = false
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_panel.add_child(col)
	for r in ROWS:
		var id: String = r[0]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		col.add_child(row)
		var texts := VBoxContainer.new()
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texts.add_theme_constant_override("separation", 0)
		row.add_child(texts)
		var title := _label("", 30)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_row_titles[id] = title
		texts.add_child(title)
		var eff := _label(r[2], 24)
		eff.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		eff.modulate = Color(1, 1, 1, 0.72)
		texts.add_child(eff)
		var buy := _button("Al", 30, Rect2(0, 0, 124, 80))
		buy.name = "Al_" + id
		buy.custom_minimum_size = Vector2(124, 80)
		buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		buy.pressed.connect(_emit_upgrade.bind(id))
		row.add_child(buy)
		buy_buttons[id] = buy

	# bay 2: tap the plus to see the opening price
	plus_button = Button.new()
	plus_button.name = "Arti_Alan2"
	plus_button.flat = true
	plus_button.position = Vector2(config.lane_b_x - 110, config.bay_y - 110)
	plus_button.size = Vector2(220, 220)
	plus_button.focus_mode = Control.FOCUS_NONE
	plus_button.pressed.connect(_toggle_popover)
	add_child(plus_button)
	_popover = PanelContainer.new()
	_popover.position = Vector2(config.lane_b_x - 150, config.bay_y - 120)
	_popover.custom_minimum_size = Vector2(300, 0)
	_popover.add_theme_stylebox_override("panel", _box(CREAM, INK, 5, 26, 16))
	_popover.visible = false
	add_child(_popover)
	var pc := VBoxContainer.new()
	pc.alignment = BoxContainer.ALIGNMENT_CENTER
	pc.add_theme_constant_override("separation", 6)
	_popover.add_child(pc)
	pc.add_child(_label("2. yıkama alanı", 30))
	pc.add_child(_label("₺" + _fmt(config.bay2_price), 46))
	open_bay_button = _button("Aç", 32, Rect2(0, 0, 200, 76))
	open_bay_button.name = "Ac_Alan2"
	open_bay_button.custom_minimum_size = Vector2(200, 76)
	open_bay_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	open_bay_button.pressed.connect(_emit_upgrade.bind(Save.BAY2))
	pc.add_child(open_bay_button)


func _toggle_panel() -> void:
	_panel.visible = not _panel.visible
	_popover.visible = false


func _toggle_popover() -> void:
	_popover.visible = not _popover.visible
	_panel.visible = false


func _emit_upgrade(id: String) -> void:
	upgrade_pressed.emit(id)


func _pill(r: Rect2) -> PanelContainer:
	var p := PanelContainer.new()
	p.position = r.position
	p.custom_minimum_size = r.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _box(CREAM, INK, 5, 40, 14))
	add_child(p)
	return p


func _button(text: String, font: int, r: Rect2) -> Button:
	var b := Button.new()
	b.text = text
	b.position = r.position
	b.size = r.size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font)
	for st in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(st, INK)
	b.add_theme_color_override("font_disabled_color", Color(INK, 0.5))
	b.add_theme_stylebox_override("normal", _box(Color("dff3ef"), TEAL, 5, 22))
	b.add_theme_stylebox_override("hover", _box(Color("e9f8f5"), TEAL, 5, 22))
	b.add_theme_stylebox_override("pressed", _box(Color("c8ebe6"), TEAL, 5, 22))
	b.add_theme_stylebox_override("disabled", _box(MUTED, Color(INK, 0.35), 5, 22))
	return b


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


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
