class_name Acilis
extends Control
## Opening screen (the game's main scene). Full screen, plain: the Idle Araba Yıkama logo, the blue hatchback
## on a wash pad with foam, and ONE button: "Başla" on a first launch, "Devam Et" when there is a valid save
## (the existing on-device autosave, Save). Continue goes straight to the stage the save is in.
## Art: tools/cizim/acilis_cizim.js -> assets/acilis/. The logo is also the boot splash / iOS launch image.
## Any test or tool flag other than the ones below skips this screen, so the stage tests run as before.

const KALDIRIM_SCENE := "res://scenes/asama1_kaldirim.tscn"
const SHOP_SCENE := "res://scenes/asama3_ilk_dukkan.tscn"
const ART := "res://assets/acilis/"
const BG := Color("a9d07c")          # the stage grass; also boot_splash/bg_color and the iOS launch colour
const INK := Color("1f2440")
const YELLOW := Color("f6c533")
## Flags that keep the opening screen (save choice, desktop safe-area imitation, screenshots, its own test).
const OWN_FLAGS := ["--save=", "--reset", "--guvenli-dene=", "--shots=", "--quit-after-seconds=", "--test-acilis"]

var button: Button
var _logo: TextureRect
var _scene: TextureRect
var _font: SystemFont
var _going := false
var _test := false
var _shots_dir := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not OWN_FLAGS.any(func(f): return a.begins_with(f)):
			# a stage test or tool run: straight to the street scene, as when it was the main scene
			get_tree().change_scene_to_file.call_deferred(KALDIRIM_SCENE)
			return
		if a == "--test-acilis":
			_test = true
		elif a.begins_with("--shots="):
			_shots_dir = a.substr(8)
			DirAccess.make_dir_recursive_absolute(_shots_dir)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Segoe UI Black", "Arial Rounded MT Bold", "Trebuchet MS"])
	_font.font_weight = 900
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_scene = _picture("acilis_sahne.png")
	_logo = _picture("acilis_logo.png")
	button = _make_button(tr("BTN_DEVAM") if Save.kayit_gecerli else tr("BTN_BASLA"))
	add_child(button)
	button.pressed.connect(_go)
	_place()
	get_viewport().size_changed.connect(_place)
	print("[KM] acilis kayit_gecerli=%s dugme=%s hedef=%s stage=%d balance=%d" % [Save.kayit_gecerli, button.text, _target(), Save.stage, Save.balance])
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)
	if _test:
		_test_run()


func _picture(file: String) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(ART + file)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)
	return t


func _make_button(text: String) -> Button:
	var b := Button.new()
	b.name = "Baslat"
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 76)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, INK)
	b.add_theme_stylebox_override("normal", _box(YELLOW, 14))
	b.add_theme_stylebox_override("hover", _box(YELLOW.lightened(0.12), 14))
	b.add_theme_stylebox_override("pressed", _box(YELLOW.darkened(0.08), 6))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


## Rounded yellow button with a thick ink rim, a thin top light and a dark lower edge (smaller when pressed).
func _box(c: Color, depth: int) -> StyleBox:
	var k := ParlakKutu.yap(c, Color("d8921a"), depth, 64, 0)
	k.cizgi_px = 8
	k.content_margin_top = 10
	k.content_margin_bottom = 10 + depth
	return k


## Layout in viewport units: 1080 wide, any height (stretch aspect = expand); logo under the notch,
## the button above the home bar, the car scene in the space between.
func _place() -> void:
	var vp := get_viewport().get_visible_rect().size
	var ins := _safe_insets(vp)
	var cx := vp.x * 0.5
	var top := ins.x + 70.0
	var logo_size := Vector2(900, 504)
	_logo.position = Vector2(cx - logo_size.x * 0.5, top)
	_logo.size = logo_size
	var bsize := Vector2(600, 172)
	var by := vp.y - maxf(ins.y, 24.0) - 150.0 - bsize.y
	button.position = Vector2(cx - bsize.x * 0.5, by)
	button.size = bsize
	var free_top := top + logo_size.y
	var free_h := by - free_top
	var sc := minf(1.0, free_h / 900.0)
	var ssize := Vector2(1080, 900) * sc
	_scene.position = Vector2(cx - ssize.x * 0.5, free_top + (free_h - ssize.y) * 0.5)
	_scene.size = ssize


## Notch and home-bar insets in viewport units (same rule as the HUD, incl. the desktop --guvenli-dene test).
func _safe_insets(vp: Vector2) -> Vector2:
	return Iso.guvenli_alan(vp)


## Where the button leads: a new game starts on the street (Kaldırım); a save continues in its own stage.
func _target() -> String:
	return SHOP_SCENE if Save.kayit_gecerli and Save.stage >= 3 else KALDIRIM_SCENE


func _go() -> void:
	if _going:
		return
	_going = true
	var to := _target()
	print("[KM] acilis_basildi dugme=%s hedef=%s" % [button.text, to])
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.2)
	tw.tween_callback(func(): get_tree().change_scene_to_file(to))


## --test-acilis: count the visible buttons, take the screenshot, then press the one button like a player would.
func _test_run() -> void:
	await get_tree().create_timer(0.8).timeout
	var buttons := find_children("*", "Button", true, false).filter(func(b): return (b as Control).is_visible_in_tree())
	print("[KM] CHECK acilis dugme_sayisi=%d dugme=%s kayit_gecerli=%s" % [buttons.size(), button.text, Save.kayit_gecerli])
	if _shots_dir != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shots_dir.path_join("acilis_%s.png" % ("devam" if Save.kayit_gecerli else "basla")))
	var at := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		get_viewport().push_input(ev, true)
