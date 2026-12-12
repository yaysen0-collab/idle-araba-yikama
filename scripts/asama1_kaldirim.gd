extends Node2D
## AŞAMA 1 · KALDIRIM — the opening of the game (layout from the user's hand sketch).
## The washer lives in an ordinary apartment; to its right a plain concrete pocket opens onto the street.
## Kit: a garden hose on the outdoor tap of the building's wall, a bucket, a sponge and a cloth.
## With no player input the worker, walking round the car:
##   1. scrubs with the sponge — foam builds up only where the sponge touches,
##   2. rinses with the hose — foam and dirt (wheel mud too) go only where the water touches,
##   3. dries with the cloth — drops go only where the cloth passes,
##   4. steps out of the way; the car reverses out, turns, leaves to the right and pays ONCE.
## The waiting spot starts empty; after an order leaves, the next customer comes 5–10 s later
## (config: customer_gap_seconds), at most one waits. "Basınçlı hortum" keeps working as before.
## AŞAMA 2 · MAHALLE NOKTASI on the same street: at reputation 85 the next customer may come while a car is
## still being washed (config: early_arrival_after_rinse_seconds after its rinse starts) and wait on the left.
## With the pressure hose and reputation 85 reached once, "Kurulama yardımcısı" opens in Geliştir → Ekipman:
## a drying corner across the road and a second worker appear; rinsed cars go there to be dried while the
## first worker foams the next car. If the corner is busy the rinsed car waits in the pocket.
## AŞAMA 3 · İLK DÜKKÂN (scenes/asama3_ilk_dukkan.tscn, same script with scene_mode = "dukkan"): a small shop with
## two one-car bays side by side; the car is washed in the left bay, moves the short way along the near lane into
## the right bay to be dried, then drives out. Opened with "İlk dükkânı aç" after the helper is owned.
## The yellow-arch facility (scenes/asama3_tesis.tscn) is kept for a later growth stage.
## MAKİNE DENEMESİ (scenes/makine_deneme.tscn, scene_mode = "makine"): İlk Dükkân with "Oto Yıkama Makinesi" in
## Ekipman. Once bought, the machine stands in the wash bay; it foams and rinses each car, which then goes to the
## dry bay where the helper dries it as before. Prototype for the second shop; İlk Dükkân still washes by hand.
##
## YAĞMURLU GÜN (prototype, Aşama 1–2 street only): --hava=yagmur turns on light rain, puddle rings and the weather
## icon; cars that arrive in the rain are muddier on the lower body and the wheels. The water removes that mud as it
## goes; a muddy car rinsed clean adds satisfaction_camur (+5, total at most 100) and a happier face. Pay is unchanged.
## Without the flag (as on iOS) the weather is always dry.
##
## Test flags (after `--`): --test-asama1 --shots=C:/dir --save=user://x.cfg --reset --quit-after-seconds=N

const CONFIG: WashConfig = preload("res://config/wash_config.tres")
const HUD := preload("res://scripts/iso_hud.gd")
const DIR := "res://assets/asama1/"
const DIR2 := "res://assets/asama2/"
const DIR3 := "res://assets/asama3/"
const SHOP_SCENE := "res://scenes/asama3_ilk_dukkan.tscn"

## "kaldirim" (Aşama 1–2 on the street), "dukkan" (Aşama 3 · İlk Dükkân) or "makine" (machine test scene). Set by the scene file.
@export var scene_mode := "kaldirim"
const INK := Color("1f2440")
const GREEN := Color("6aa84f")
const TURQ := Color("33c6bd")
## The water jet: short, bright turquoise with a white core.
const JET := Color("27d3ff")   # the hose water: a clear vivid blue-cyan
const C_YELLOW := Color("f6c533")
const SPLASH: Texture2D = preload("res://assets/izometrik/sahne/su/su_sicramasi.png")
const IN_POCKET := "sag_yukari"
const ON_STREET := "sag_asagi"
const MANOEUVRE_SPEED := 2.4
const STREET_SPEED := 5.0
const SPONGE_R := 16.0
const RINSE_R := 30.0
const PRESSURE_R := 46.0
const CLOTH_R := 36.0

var cfg: WashConfig = CONFIG
var game_time := 0.0
var world: Node2D
var hud: HUD
var layout: Dictionary
var lay: Dictionary
var pocket_car: IsoCar = null
var waiting_car: IsoCar = null
var leaving: Array[IsoCar] = []
var all_cars: Array[IsoCar] = []
var payments := {}
var job := "idle"                 # idle | to_car | foam | rinse | dry | away
var job_t := 0.0
var job_dur := 1.0
var rinse_with_pressure := false
var next_arrival := -1.0          # game time of the next customer (-1 = none planned)
var report: Array = []

# worker
var w_node: Node2D
var w_sprite: Sprite2D
var w_hand_hose: Array[Line2D] = []
var w_jet: Node2D
var w_jet_lines: Array[Line2D] = []
var w_pos := Vector2.ZERO
var w_pose := ""
var w_left := true
var w_path: Array = []            # world points the worker walks along
var w_path_len := 0.0
var w_walk_s := 0.0
var w_walk_speed := 1.6
var w_moving := false
var _scrub := 0.0
var _touch_t := 0.0
var _last_drop := 0.0                # drops are left at a steady rate, whatever the frame rate
var _last_px := Vector2(-1, -1)     # previous contact, so a fast-moving brush leaves no gaps at any frame rate
var _splash: Sprite2D
var _ground_hose: Array[Line2D] = []
var _nozzle: Array[Line2D] = []       # the hose end lying on the ground while nobody holds it
## Hose on the ground: a fixed part from the tap (or the yellow unit) along the curb to the hose end,
## then the trail the worker walks while rinsing — laid points never move, only the end in his hand follows.
var _trail: Array[Vector2] = []
var _retract := -1.0                  # > 0 while the hose is being pulled back after a rinse
var _hose_prev := PackedVector2Array()
var _hose_moved_max := 0.0            # check: how far any laid ground point moved between frames (px)
var _hose_checks := 0
var _unit: Sprite2D
var _feeder: Sprite2D
var _idle_pos := Vector2.ZERO
var _pocket_pos := Vector2.ZERO
var _waiting_pos := Vector2.ZERO
var _mouth := Rect2()
var _mouth_max := 0
var _overlaps := 0
var _overlap_pairs := {}
var _turns := 0
var _misaligned := 0
var _next_id := 1
var _rng := RandomNumberGenerator.new()
var _empty_since := -1.0
var _gaps: Array = []
# test driver
var _test := false
var _test_market := false
var _test_gorev := ""           # "ilk" | "tekrar"
var _test_menuler := false
var _test_kart := false
var _test_ekonomi := false      # new save: claim missions, buy shampoo → wheel cleaner → hose → helper → shop
var _test_magaza := ""          # outcome of the desktop test store (see Magaza)
var _steps: Array = []          # [game time, Callable] for the menu / mission tests
var _gorev_step := 0
var _gorev_balance := 0
## Test only: KARE_MENU=market (or ekipman) opens that menu with its button just before the KARE_AN freeze.
var _kare_menu := ""
var _kare_menu_clicked := false
## Market products in force for the order in the pocket (snapshot taken when the order starts).
var kit := {}
var _shots_dir := ""
var _shots := {}
var _quit_after := 0.0
var _finished := false
var _clicks: Array = []
var _bought_at := -1.0
var _test_itibar := ""          # "standart" | "kaliteli"
var _check_rep := false
var _plans: Array = []          # every planned customer: {after, rep, band, range, gap}
var _itibar_step := 0
var _want_shot := ""
# Aşama 2 · Mahalle Noktası
var layout2: Dictionary
var lay2: Dictionary
var corner_car: IsoCar = null
var helper: KaldirimWorker
var helper_job := "idle"          # idle | to_car | dry | away
var helper_t := 0.0
var helper_dur := 1.0
var _handoff := false
var _corner_nodes: Array[Node2D] = []
var _hidden_by_corner: Array[Node2D] = []
var _orders := {}                 # car id -> {kit, jant_used, wheels_done, rep}: each order keeps its own data
var _pending_early := {}
var _early: Array = []            # early customers: {after_rinse_of, rinse_start, gap, car, arrived_after_rinse_start}
var _waited_during_wash: Array = []
var _both_busy := 0.0
var _safe_waits := 0
var _corner_orders := 0
var _waiting_max := 0
var _test_asama2 := false
var _a2_step := 0
var _kare_iki_is := false
# Aşama 3 · İlk Dükkân
var shop := false
var layout3: Dictionary
var _helper_idle := Vector2.ZERO
var _helper_margin := 0.45
var _apron := -1                  # car id manoeuvring in front of the shop (entering, moving to the dry bay, leaving)
var _apron_waits := 0
var _moving_to_shop := false
var _shop_switching := false
var _test_dukkan := false
# Machine test scene
var makine_sahnesi := false
var makine: OtoMakine
var _makine_bekliyor := false      # bought during a hand wash: it appears when the worker steps back
var _makine_y1 := 0.0              # how far the gantry goes this order (just past the car's nose)
var _test_makine := false
var _makine_araci := -1             # test: the first car the machine washed
var _makine_bakiye := 0
var _makine_resmi := ""            # tool: render the machine's Ekipman picture to this PNG and quit
## Machine bay: rails (world x), rail ends (world y) and where the gantry stands (clear of the worker's spot).
const MAKINE_BOLME := [2.75, 5.25, -4.05, 0.05, -3.45]
# Rainy day (prototype)
var hava := "kuru"                 # kuru | yagmur (only from --hava=, street only)
var _yagmur: Yagmur
var _yagmur_ton: CanvasModulate
var _test_yagmur := ""
var _y_kayit := {}
var _test_arac := false
var _arac_vitrini := false
var _vitrin: Array = []
var _arac_turns := {}
var _hava_ikonu_yol := ""          # tool: render the weather icon to this PNG and quit
const HAVA_IKONU := "res://assets/arayuz/hava_yagmur.png"
## Frames the business; limits = the wide background. (Dragging comes with the map in a later delivery.)
var kamera: Camera2D
## Where the camera looks at the business (the map button brings it back here).
var _cam_home := Vector2.ZERO
var _test_harita := false
## Which of the player's shops this scene is: 1 = İlk Dükkân (Adapazarı) or the street before it, 2 = the second
## shop (a copy of this scene opened by Dukkanlar, in the district chosen on the map). Both shops run; only the
## one in front (aktif) is drawn, heard and touched.
var dukkan_no := 1
var aktif := true
var _test_dukkan2 := ""
var _test_dukkan2_yeniden := false
var _test_sozlesme := ""
var _test_sozlesme_yeniden := false
var _olc_ay := false
var _test_dukkan3 := ""
var _test_dukkan3_yeniden := false
var _test_makine3 := false
## This shop's own takings and how its time is spent (the month comparison of the second shop).
var olcum := {"gelir": 0, "odeme": 0, "musteri_yok_sn": 0.0, "kuyruk_sn": 0.0, "gelen": 0}
## Camera position when the district map was opened (closing it must come back to exactly here).
var _harita_kamera := Vector2.ZERO
## Reputation badge in the scene, beside the wash area: a star and the percentage; it moves with the map.
var itibar_rozeti: PanelContainer
var _rozet_yazi: Label
var _rozet_kutu: StyleBoxFlat
## Offset of the badge centre from the wash spot (canvas pixels): clear of the car, the worker and the arriving cars.
const ROZET_KAYMA := Vector2(180, -250)
const ROZET_KAYMA_DUKKAN := Vector2(-70, -268)
var _cam_tween: Tween
## Test only: KARE_SURUKLE=1 drags the map with real touch events, then taps the map button (for the recording).
var _surukle_t := -1.0
var _surukle_adim := 0
var _surukle_max_disari := 0.0


func _ready() -> void:
	_parse_args()
	if _check_rep:
		set_process(false)
		set_physics_process(false)
		_reputation_table()
		get_tree().quit()
		return
	if _makine_resmi != "":
		set_process(false)
		_makine_resmi_ciz()
		return
	if _hava_ikonu_yol != "":
		set_process(false)
		_hava_ikonu_ciz()
		return
	makine_sahnesi = scene_mode == "makine" or dukkan_no >= 2   # the second and third shops offer the wash machine
	shop = scene_mode == "dukkan" or makine_sahnesi
	if _test_makine:
		# test save only: İlk Dükkân state (hose, helper, shop) and money for the machine
		for id in [Save.PRESSURE_HOSE, Save.HELPER, Save.SHOP]:
			Save.upgrades[id] = true
		Save.stage = 3
		Save.balance = 1500
		Save.save_game()
	if not shop and Save.stage >= 3:
		# the shop is already open: a reopened game goes straight there
		set_process(false)
		print("[KM] stage=3 saved -> opening İlk Dükkân")
		get_tree().change_scene_to_file.call_deferred(SHOP_SCENE)
		return
	_log("ekran screen=%s window=%s safe=%s screen_scale=%s viewport=%s stretch=%s/%s" % [DisplayServer.screen_get_size(), DisplayServer.window_get_size(), DisplayServer.get_display_safe_area(), DisplayServer.screen_get_scale(), get_viewport().get_visible_rect().size, ProjectSettings.get_setting("display/window/stretch/mode"), ProjectSettings.get_setting("display/window/stretch/aspect")])
	_rng.seed = [7, 7, 7919, 104729][clampi(dukkan_no, 0, 3)]
	layout = Iso.load_json(DIR + "asama1.json")
	lay = layout["yerlesim"]
	layout2 = Iso.load_json(DIR2 + "asama2.json")
	lay2 = layout2["yerlesim"]
	Iso.origin = _v(layout["kamera"]["orijin"])
	_helper_idle = _v(lay2["helper"])
	_helper_margin = float(lay2["loop_margin"])
	if shop:
		layout3 = Iso.load_json(DIR3 + "asama3.json")
		lay = layout3["yerlesim"]
		Iso.origin = _v(layout3["kamera"]["orijin"])
		_helper_idle = _v(lay["helper"])
		_helper_margin = float(lay["helper_loop_margin"])
	_pocket_pos = _v(lay["pocket_car"])
	_waiting_pos = _v(lay["waiting"])
	_idle_pos = _v(lay["worker"])
	var m: Array = lay["mouth"]
	_mouth = Rect2(Vector2(m[0], m[1]), Vector2(m[2] - m[0], m[3] - m[1]))
	_build_scene()
	if shop:
		hava = "kuru"   # the rainy day is an Aşama 1 prototype
	if hava == "yagmur":
		_yagmur_kur()
	hud = HUD.new()
	hud.config = cfg
	hud.gelir_siparis = cfg.payout(shop, Save.has(Save.HELPER))
	Gorevler.odul_ayari = cfg.gorev_odulleri
	hud.upgrade_ids = [Save.PRESSURE_HOSE, Save.HELPER, makine_kimlik()] if makine_sahnesi else [Save.PRESSURE_HOSE, Save.HELPER, Save.SHOP]
	hud.locked_rows = _helper_lock_map()
	hud.hidden_rows = _shop_hidden_map()
	hud.yardimci_kosul = {"hortum": Save.has(Save.PRESSURE_HOSE), "itibar": int(cfg.reputation_high_threshold), "itibar_tamam": Save.reputation_85_reached, "siparis": Save.orders_done, "siparis_esigi": cfg.yardimci_siparis_esigi}
	hud.show_bay2_plus = false
	hud.market_enabled = true
	add_child(hud)
	hud.upgrade_pressed.connect(_on_upgrade_pressed)
	hud.hava_ayarla(hava)
	hud.map_pressed.connect(_harita_acildi)
	hud.harita_ekrani.kapandi.connect(_harita_kapandi)
	hud.harita_ekrani.dukkan_ac_istendi.connect(_dukkan2_satin_al)
	hud.harita_ekrani.dukkan_gec_istendi.connect(_dukkana_gec)
	hud.sozlesme.imzalandi.connect(_sozlesme_imzalandi)
	if _test_harita:
		_test_harita_surucu()
	Dukkanlar.kaydet(self)
	if shop and dukkan_no == 1:
		Dukkanlar.aktif = Save.aktif_dukkan if Save.dukkan_var(Save.aktif_dukkan) else 1
		if Dukkanlar.aktif != 1:
			set_aktif(false)
		for no in [2, 3]:
			if Save.dukkan_var(no):
				Dukkanlar.ac(no, self)
	elif dukkan_no >= 2:
		var y := cfg.ilce_talep(Dukkanlar.ilce(dukkan_no))
		_log("%s acildi ilce=%s talep=%d/5 gelis_araligi=%s ekipman=%s makine_var=%s" % ["ikinci_dukkan" if dukkan_no == 2 else "ucuncu_dukkan", Dukkanlar.ilce(dukkan_no), y, cfg.talep_araligi(y), hud.upgrade_ids, Save.has(makine_kimlik())])
		Dukkanlar.gec(Dukkanlar.aktif)   # keeps the shop in front in front (and its camera current)
	if _test_dukkan2 != "":
		_test_dukkan2_surucu(_test_dukkan2)
	elif _test_dukkan2_yeniden:
		_test_dukkan2_yeniden_surucu()
	elif _test_sozlesme != "" and dukkan_no == 1:
		_test_sozlesme_surucu(_test_sozlesme)
	elif _test_sozlesme_yeniden and dukkan_no == 1:
		_test_sozlesme_yeniden_surucu()
	elif _olc_ay and dukkan_no == 1:
		_olc_ay_surucu()
	elif _test_dukkan3 != "" and dukkan_no == 1:
		_test_dukkan3_surucu(_test_dukkan3)
	elif _test_dukkan3_yeniden and dukkan_no == 1:
		_test_dukkan3_yeniden_surucu()
	elif _test_makine3 and dukkan_no == 1:
		_test_makine3_surucu()
	_itibar_rozeti_kur()
	if OS.get_environment("HUD_GIZLE") != "":
		hud.visible = false   # test only: a clean frame for HUD previews
	_apply_equipment(false)
	if cfg.gider_donemi_saniye > 0.0:
		_log("gider_baslangic sayac=%.1fs donem=%d eksik=%d donem_suresi=%.0fs maas=%d kira=%d" % [Save.gider_sn, Save.gider_donem, Save.gider_eksik, cfg.gider_donemi_saniye, cfg.maas_yardimci, cfg.kira_dukkan])
	_log("start stage=1 balance=%d hose=%s order=%s gap=%s" % [Save.balance, Save.has(Save.PRESSURE_HOSE), cfg.vehicle_order, cfg.customer_gap_seconds])
	var r0 := Reputation.average(Save.recent_scores, cfg.reputation_window)
	_log("reputation at start scores=%s value=%.2f band=%s next_gap_range=%s menu=\"%s\"" % [Save.recent_scores, r0, Reputation.band(r0, cfg), Reputation.gap_range(r0, cfg), hud.reputation_text()])
	_check_reputation_milestone()
	_apply_stage2(false)
	_log("progress stage=%d helper=%s reputation_85_reached=%s helper_unlocked=%s corner_visible=%s second_worker_visible=%s" % [Save.stage, Save.has(Save.HELPER), Save.reputation_85_reached, _helper_unlocked(), not _corner_nodes.is_empty() and _corner_nodes[0].visible, helper.visible])
	if shop:
		_log("dukkan_open stage=%d shop_owned=%s balance=%d hose=%s helper=%s products=%s scores=%s" % [Save.stage, Save.has(Save.SHOP), Save.balance, Save.has(Save.PRESSURE_HOSE), Save.has(Save.HELPER), [Market.SAMPUAN, Market.JANT, Market.SUNGER, Market.BEZ].map(func(i): return Save.has(i)), Save.recent_scores])
	# opening: the first car is already in the pocket, the waiting spot is empty, the worker starts at once
	pocket_car = _spawn(_pocket_pos, _bay_facing())
	_start_order()


static func _v(a) -> Vector2:
	return Vector2(a[0], a[1])


# ---------------------------------------------------------------- scene
func _sprite(file: String, z := 0) -> Sprite2D:
	var info: Dictionary = layout["parcalar"][file]
	var s := Sprite2D.new()
	s.texture = load(DIR + file)
	s.centered = false
	var pos := _v(info["konum"])
	if info.has("sira_y"):
		var sy := float(info["sira_y"])
		s.position = Vector2(pos.x, sy)
		s.offset = Vector2(0, pos.y - sy)
	else:
		s.position = pos
		s.z_index = z
	return s


func _build_scene() -> void:
	var src: Dictionary = layout3 if shop else layout
	var bg := "arka_plan_genis.png" if src["parcalar"].has("arka_plan_genis.png") else "arka_plan.png"
	var arka: Sprite2D = _sprite_from(layout3, DIR3, bg, -100) if shop else _sprite(bg, -100)
	add_child(arka)
	arka.material = _sakin_malzeme()   # the street a little calmer than the car and the water (background only)
	if shop:
		_feeder = Sprite2D.new()
	else:
		_feeder = _sprite("hortum_unite_besleme.png", -90)
	add_child(_feeder)
	_build_camera(src["kamera"])
	# the hose lying on the ground (tap -> worker), under every car and the worker
	for spec in [[INK, 12.0], [GREEN, 6.0]]:
		var l := Line2D.new()
		l.default_color = spec[0]
		l.width = spec[1]
		l.joint_mode = Line2D.LINE_JOINT_ROUND
		l.begin_cap_mode = Line2D.LINE_CAP_ROUND
		l.end_cap_mode = Line2D.LINE_CAP_ROUND
		l.z_index = -80
		add_child(l)
		_ground_hose.append(l)
	for spec in [[INK, 14.0], [Color("9aa3ad"), 7.0]]:
		var n := Line2D.new()
		n.default_color = spec[0]
		n.width = spec[1]
		n.begin_cap_mode = Line2D.LINE_CAP_ROUND
		n.end_cap_mode = Line2D.LINE_CAP_ROUND
		n.z_index = -79
		add_child(n)
		_nozzle.append(n)
	world = Node2D.new()
	world.y_sort_enabled = true
	add_child(world)
	if shop:
		# the shop's unit, hanger, shelf and sign are part of its background; only the bucket stands in the world
		world.add_child(_sprite_from(layout3, DIR3, "kova.png"))
		_unit = Sprite2D.new()
	else:
		for f in ["kova.png", "agac_on_1.png", "agac_on_2.png", "agac_on_3.png", "saksi_on.png"]:
			var sp := _sprite(f)
			world.add_child(sp)
			if f in lay2["hide"]:
				_hidden_by_corner.append(sp)
		# Aşama 2: drying corner (ground), towel rack and the second worker — shown once the helper is bought
		var cg := _sprite2("kurulama_kosesi_zemin.png", -85)
		add_child(cg)
		_corner_nodes.append(cg)
		var rk := _sprite2("kurulama_askisi.png")
		world.add_child(rk)
		_corner_nodes.append(rk)
		_unit = _sprite("basinc_unitesi.png")
	world.add_child(_unit)
	helper = KaldirimWorker.new()
	world.add_child(helper)
	helper.setup(layout2["parcalar"], DIR2, "calisan2_")
	helper.place(_helper_idle)
	helper.set_pose(_helper_pose(null, "idle"), false)
	# the worker: hand hose (behind the body), body sprite, water jet (in front)
	w_node = Node2D.new()
	world.add_child(w_node)
	for spec in [[INK, 12.0], [GREEN, 6.0]]:
		var l := Line2D.new()
		l.default_color = spec[0]
		l.width = spec[1]
		l.begin_cap_mode = Line2D.LINE_CAP_ROUND
		l.end_cap_mode = Line2D.LINE_CAP_ROUND
		w_node.add_child(l)
		w_hand_hose.append(l)
	w_sprite = Sprite2D.new()
	w_sprite.centered = false
	w_node.add_child(w_sprite)
	w_jet = Node2D.new()
	w_node.add_child(w_jet)
	for i in 3:
		var l := Line2D.new()
		l.begin_cap_mode = Line2D.LINE_CAP_ROUND
		l.end_cap_mode = Line2D.LINE_CAP_ROUND
		w_jet.add_child(l)
		w_jet_lines.append(l)
	_splash = Sprite2D.new()
	_splash.texture = SPLASH
	_splash.visible = false
	w_node.add_child(_splash)
	_place_worker(_idle_pos)
	_set_pose("bos", true)
	if makine_sahnesi:
		makine = OtoMakine.new()
		makine.name = "OtoMakine"
		add_child(makine)
		makine.kur(self, world, MAKINE_BOLME)
		makine.set_shown(Save.has(makine_kimlik()))


func _apply_equipment(animate: bool) -> void:
	var pressure := Save.has(Save.PRESSURE_HOSE)
	_unit.visible = pressure
	_feeder.visible = false   # no green hose at all once the pressure kit is bought
	_nozzle[1].default_color = C_YELLOW if pressure else Color("9aa3ad")
	_hose_prev = PackedVector2Array()
	var col := TURQ if pressure else GREEN
	_ground_hose[1].default_color = col
	_ground_hose[0].width = 15.0 if pressure else 12.0
	_ground_hose[1].width = 9.0 if pressure else 6.0
	w_hand_hose[1].default_color = col
	w_hand_hose[0].width = _ground_hose[0].width
	w_hand_hose[1].width = _ground_hose[1].width
	for i in 3:
		w_jet_lines[i].default_color = ([INK, JET, Color.WHITE] if pressure else [INK, JET, Color.WHITE])[i]
		w_jet_lines[i].width = ([20.0, 13.0, 4.0] if pressure else [10.0, 6.0, 2.0])[i]
	if animate and pressure:
		_unit.scale = Vector2(1, 0.2)
		_unit.create_tween().tween_property(_unit, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- worker
func _place_worker(p: Vector2) -> void:
	w_pos = p
	w_node.position = Iso.pv(p)


## Pose sprites are drawn facing left; facing right mirrors them around the feet.
func _set_pose(pose: String, left: bool) -> void:
	if pose == w_pose and left == w_left:
		return
	w_pose = pose
	w_left = left
	var info: Dictionary = layout["parcalar"]["calisan_%s.png" % pose]
	w_sprite.texture = load(DIR + "calisan_%s.png" % pose)
	var feet := _v(info["ayak_sprite"])
	var w := float(info["boyut"][0])
	w_sprite.scale = Vector2.ONE
	var hi := Olcek15.bilgi(DIR + "calisan_%s.png" % pose)
	if not hi.is_empty():
		# test only: the same pose drawn at 1.5x, shown at 1/1.5 (same size, same feet)
		w_sprite.texture = load(hi["dosya"])
		feet = _v(hi["ayak_sprite"])
		w = float(hi["boyut"][0])
		w_sprite.scale = Vector2.ONE / Olcek15.OLCEK
	w_sprite.flip_h = not left
	w_sprite.offset = Vector2(-feet.x if left else -(w - feet.x), -feet.y)


## A point of the pose sprite (sprite pixels) in worker-node coordinates, mirror included.
func _pose_point(key: String) -> Vector2:
	var info: Dictionary = layout["parcalar"]["calisan_%s.png" % w_pose]
	var feet := _v(info["ayak_sprite"])
	var p := _v(info[key])
	var w := float(info["boyut"][0])
	var d := p - feet
	return Vector2(d.x if w_left else -d.x, d.y) + w_sprite.position


func _walk(points: Array, speed: float) -> void:
	w_path = [w_pos] + points
	w_path_len = 0.0
	for i in range(1, w_path.size()):
		w_path_len += (w_path[i] as Vector2).distance_to(w_path[i - 1])
	w_walk_s = 0.0
	w_walk_speed = speed
	w_moving = true


func _walk_step(delta: float) -> void:
	if not w_moving:
		w_sprite.position.y = 0.0
		return
	w_walk_s = minf(w_walk_s + w_walk_speed * delta, w_path_len)
	var s := w_walk_s
	for i in range(1, w_path.size()):
		var a: Vector2 = w_path[i - 1]
		var b: Vector2 = w_path[i]
		var seg := a.distance_to(b)
		if s <= seg or i == w_path.size() - 1:
			_place_worker(a.lerp(b, clampf(s / maxf(seg, 0.001), 0.0, 1.0)))
			break
		s -= seg
	# a small bounce while walking
	w_sprite.position.y = -absf(sin(game_time * 9.0)) * 4.0
	if w_walk_s >= w_path_len:
		w_moving = false


## The worker's loop round the car in the pocket, starting at the front-right corner.
func _loop() -> Array:
	var pts: Array = []
	for p in lay["loop"]:
		pts.append(_v(p))
	pts.append(_v(lay["loop"][0]))
	return pts


## Where the tool touches the car: the nearest point of the car's footprint, moving up the flank and onto
## the roof with a scrubbing rhythm. Sides the camera cannot see are reached over the roof edge.
func _contact(c: IsoCar, reach: float) -> Vector3:
	return _contact_from(c, reach, w_pos)


## Same, for a worker standing at `from` round a car facing any direction (the footprint follows the car).
func _contact_from(c: IsoCar, reach: float, from: Vector2) -> Vector3:
	var he := c.half_extents()
	var hx := he.x
	var hy := he.y
	var cx := c.world_pos.x
	var cy := c.world_pos.y
	var q := Vector2(clampf(from.x, cx - hx, cx + hx), clampf(from.y, cy - hy, cy + hy))
	var near_x := from.x > cx + hx - 0.01
	var near_y := from.y > cy + hy - 0.01
	var s := 0.5 + 0.5 * sin(game_time * 2.6 * TAU / 2.0)
	var along := 0.45 * sin(game_time * 1.7 + 1.0)
	var z := 1.5
	var inward := 0.0
	if near_x or near_y:
		if s < 0.6:
			z = lerpf(0.3, 1.05, s / 0.6)
		else:
			inward = (s - 0.6) / 0.4 * reach
	else:
		inward = 0.05 + s * reach
	var to_c := Vector2(cx, cy) - q
	var n := to_c.normalized() if to_c.length() > 0.01 else Vector2.ZERO
	var tangent := Vector2(-n.y, n.x)
	q += n * inward + tangent * along
	q.x = clampf(q.x, cx - hx, cx + hx)
	q.y = clampf(q.y, cy - hy, cy + hy)
	return Vector3(q.x, q.y, z)


# ---------------------------------------------------------------- the order
func _start_order() -> void:
	var c := pocket_car
	c.state = "washing"
	c.begin_hand_wash()
	# products bought before this order are used from now on
	kit = {"sampuan": Save.has(Market.SAMPUAN), "jant": Save.has(Market.JANT), "sunger": Save.has(Market.SUNGER), "bez": Save.has(Market.BEZ)}
	c.foam_tint = Color(0.86, 0.97, 1.0) if kit["sampuan"] else Color.WHITE
	var rep := {"car": c.car_id, "model": c.model, "kit": kit.duplicate(), "camurlu": c.camurlu}
	report.append(rep)
	_orders[c.car_id] = {"kit": kit.duplicate(), "jant_used": false, "wheels_done": {}, "rep": rep}
	_event("order_start car=%d %s %s in the pocket kit=%s" % [c.car_id, c.model, c.color, kit])
	if _makine_calisir():
		rep["makine"] = true
		makine.car = c
		makine.faz = "kopuk"
		_makine_y1 = minf(c.world_pos.y + c.half_extents().y + 0.2, makine.y_front - 0.05)
		job = "m_kopuk"
		job_t = 0.0
		_touch_t = 0.0
		job_dur = cfg.makine_kopuk_saniye
		_set_pose(_tool_pose("idle"), true)
		_event("makine_kopuk_start car=%d planned=%.1fs gantry %.2f -> %.2f" % [c.car_id, job_dur, makine.gy, _makine_y1])
		return
	job = "to_car"
	_set_pose(_tool_pose("foam"), true)
	_walk(_vias("to_car_via") + [_v(lay["loop"][0])], cfg.kaldirim_walk_speed)


## Test only: KARE_AN (environment, e.g. from the simulator) = game second at which the game pauses itself,
## so two builds can be photographed at the same moment.
var _kare_an := -1.0


func _process(delta: float) -> void:
	if _finished:
		return
	if _kare_an < 0.0 and OS.get_environment("KARE_AN") != "":
		_kare_an = float(OS.get_environment("KARE_AN"))
	if OS.get_environment("KARE_SURUKLE") != "" and kamera != null:
		_surukle_surucu()
	if _kare_an > 0.0 and game_time >= _kare_an and not _kare_menu_clicked and OS.get_environment("KARE_MENU") != "":
		_kare_menu = OS.get_environment("KARE_MENU")
		_kare_menu_clicked = true
		match _kare_menu:
			"market": _click(hud.market_button)
			_: _click(hud.equipment_button)
		return
	if _kare_an > 0.0 and game_time >= _kare_an:
		if _kare_menu != "":
			_log("kare_menu %s market_open=%s equipment_open=%s" % [_kare_menu, hud.market_open(), hud.equipment_open()])
		_hud_cover_check()
		_log("kare_an: oyun %.2f. saniyede durduruldu" % game_time)
		_kare_an = 0.0
		get_tree().paused = true
		if _shots_dir != "":
			await _shot("kare_an")
			await get_tree().create_timer(0.5, true, false, true).timeout
			get_tree().quit()
		return
	if _kare_an > 0.0:
		# fixed step, whatever the device speed: two builds compute the very same frames
		# (sponge path, foam stamps), so the frozen moment matches down to the foam
		delta = 1.0 / 30.0
	game_time += delta
	if dukkan_no >= 2:
		if pocket_car == null and waiting_car == null and _apron == -1:
			olcum["musteri_yok_sn"] += delta   # the wash bay has nobody to wash: arrivals limit
		elif waiting_car != null and waiting_car.state == "waiting":
			olcum["kuyruk_sn"] += delta   # a customer waits on the street (and no other is planned): capacity limits
	_gider_adim(delta)
	_kira_adim(delta)
	_walk_step(delta)
	_update_job(delta)
	helper.step(delta, game_time)
	_update_helper(delta)
	if shop:
		_shop_try_exit()
	if makine_sahnesi:
		_makine_bekleyeni_goster()
	_update_corner()
	if _moving_to_shop and all_cars.is_empty() and not _shop_switching:
		_open_shop_scene()
	if helper_job == "dry" and job in ["foam", "rinse"]:
		if _both_busy == 0.0:
			_event("both_workers_busy helper drying car %d at the corner while worker %s car %d in the pocket" % [corner_car.car_id, job, pocket_car.car_id])
		_both_busy += delta
	_update_hoses()
	_arrivals()
	_dispatch_waiting()
	_checks()
	hud.set_stats(float(payments.size()) * 60.0 / maxf(game_time, 20.0))
	if _test:
		_test_driver()
	if _quit_after > 0.0 and game_time >= _quit_after:
		_finish()


func _update_job(delta: float) -> void:
	var c := pocket_car
	match job:
		"idle":
			# preparing the cloth by the bucket
			w_sprite.rotation = sin(game_time * 3.0) * 0.04
		"to_car":
			w_sprite.rotation = 0.0
			if not w_moving:
				job = "foam"
				job_t = 0.0
				_last_px = Vector2(-1, -1)
				job_dur = cfg.kaldirim_foam_seconds * (cfg.sponge_foam_multiplier if kit["sunger"] else 1.0)
				_walk(_loop(), _loop_len() / job_dur)
				_event("foam_start car=%d pose=%s planned=%.1fs" % [c.car_id, _tool_pose("foam"), job_dur])
		"foam":
			job_t += delta
			_face_car(c)
			_touch_t += delta
			if _touch_t >= 0.07:
				_touch_t = 0.0
				c.sponge_at(c.frame_px(_contact_screen(c, 0.75)))
			_apply_wheel_cleaner(c)
			if not w_moving:
				_ord(c)["rep"]["foam_s"] = job_t
				job = "rinse"
				job_t = 0.0
				_last_px = Vector2(-1, -1)
				rinse_with_pressure = Save.has(Save.PRESSURE_HOSE)
				job_dur = cfg.kaldirim_rinse_seconds * (cfg.pressure_hose_rinse_multiplier if rinse_with_pressure else 1.0)
				if rinse_with_pressure:
					# the lance reaches across the whole car: one pass down the near flank and back
					_walk([_v(lay["loop"][1]), _v(lay["loop"][0])], 2.0 * absf(_v(lay["loop"][1]).y - _v(lay["loop"][0]).y) / job_dur)
				else:
					_walk(_loop(), _loop_len() / job_dur)
				_trail.clear()
				_retract = -1.0
				_event("rinse_start car=%d foam_clusters=%d pressure=%s planned=%.1fs" % [c.car_id, c.foam_count, rinse_with_pressure, job_dur])
				_maybe_early_arrival(c)
		"rinse":
			job_t += delta
			_face_car(c)
			var hit: Vector3
			if rinse_with_pressure:
				hit = _pressure_contact(c)
			else:
				hit = _contact(c, 0.85)
			var sp := Iso.p(hit.x, hit.y, hit.z)
			_brush(c, c.frame_px(sp), PRESSURE_R if rinse_with_pressure else RINSE_R, "rinse")
			if c.camurlu:
				# rainy day: the worker also aims low, at the sills, the arches and the wheels, where the mud is
				var lz := lerpf(0.08, 0.5, 0.5 + 0.5 * sin(game_time * 6.0))
				var low := _contact_from(c, 0.0, w_pos)
				c.rinse_at(c.frame_px(Iso.p(low.x, low.y, lz)), PRESSURE_R if rinse_with_pressure else RINSE_R, false)
			_draw_jet(sp)
			if not w_moving:
				_jet_off()
				var cov := c.rinse_coverage()
				c.end_rinse()
				_ord(c)["rep"]["rinse_s"] = job_t
				_ord(c)["rep"]["coverage"] = cov
				_ord(c)["rep"]["pressure"] = rinse_with_pressure
				_retract = float(_trail.size())
				_event("rinse_done car=%d in %.1fs water_reached=%.0f%% drops=%d" % [c.car_id, job_t, cov * 100.0, c.drops_left()])
				if Save.has(Save.HELPER):
					# Aşama 2: the helper dries at the corner; this worker steps aside, free for the next car
					_handoff = true
					job = "away"
					_set_pose(_tool_pose("idle"), false)
					_walk(_away_path(), cfg.kaldirim_walk_speed)
					_event("rinse_handoff car=%d -> kurulama köşesi" % c.car_id)
				else:
					job = "dry"
					job_t = 0.0
					_last_px = Vector2(-1, -1)
					job_dur = cfg.kaldirim_dry_seconds * (cfg.cloth_dry_multiplier if kit["bez"] else 1.0)
					_walk(_loop(), _loop_len() / job_dur)
					_event("dry_start car=%d pose=%s planned=%.1fs" % [c.car_id, _tool_pose("dry"), job_dur])
		"dry":
			job_t += delta
			_face_car(c)
			_brush(c, c.frame_px(_contact_screen(c, 0.85)), CLOTH_R, "dry")
			if not w_moving:
				_ord(c)["rep"]["drops_wiped"] = c.drops_wiped
				_ord(c)["rep"]["drops_left_before_end"] = c.drops_left()
				c.end_dry()
				_ord(c)["rep"]["dry_s"] = job_t
				if kit["sampuan"]:
					c.add_gloss()
				_event("dry_done car=%d drops_wiped=%d left=%d" % [c.car_id, c.drops_wiped, _ord(c)["rep"]["drops_left_before_end"]])
				job = "away"
				_set_pose(_tool_pose("idle"), false)
				_walk(_away_path(), cfg.kaldirim_walk_speed)
		"m_kopuk":
			job_t += delta
			makine.gy = lerpf(makine.y_park, _makine_y1, clampf(job_t / job_dur, 0.0, 1.0))
			_makine_kopuk(c, delta)
			if job_t >= job_dur:
				_ord(c)["rep"]["foam_s"] = job_t
				job = "m_durulama"
				job_t = 0.0
				job_dur = cfg.makine_durulama_saniye
				makine.faz = "durulama"
				_event("makine_durulama_start car=%d foam_clusters=%d planned=%.1fs" % [c.car_id, c.foam_count, job_dur])
				_maybe_early_arrival(c)
		"m_durulama":
			job_t += delta
			makine.gy = lerpf(_makine_y1, makine.y_park, clampf(job_t / job_dur, 0.0, 1.0))
			_makine_durula(c)
			if job_t >= job_dur:
				var cov := c.rinse_coverage()
				c.end_rinse()
				var rp: Dictionary = _ord(c)["rep"]
				rp["rinse_s"] = job_t
				rp["coverage"] = cov
				rp["pressure"] = false
				makine.faz = "bekle"
				makine.gy = makine.y_park
				# the car goes to the dry bay; the helper dries it there, as after a hand rinse
				c.state = "rinsed"
				job = "idle"
				_event("makine_durulama_done car=%d in %.1fs water_reached=%.0f%% drops=%d -> kurulama bölmesi" % [c.car_id, job_t, cov * 100.0, c.drops_left()])
		"away":
			if not w_moving:
				job = "idle"
				_set_pose(_tool_pose("idle"), true)
				_event("worker_clear_of_route")
				if _handoff:
					_handoff = false
					c.state = "rinsed"
					_event("rinsed_ready car=%d (stays in the pocket until the corner is free)" % c.car_id)
				else:
					_send_off(c)


## Rinse / dry along the path from the previous contact to this one (steps of half a brush).
func _brush(c: IsoCar, px: Vector2, r: float, kind: String) -> void:
	var from := px if _last_px.x < 0.0 or _last_px.distance_to(px) > r * 8.0 else _last_px
	var n := maxi(1, int(ceil(from.distance_to(px) / (r * 0.5))))
	for i in range(1, n + 1):
		var p := from.lerp(px, float(i) / n)
		if kind == "rinse":
			var drop := i == n and game_time - _last_drop >= 0.035
			if drop:
				_last_drop = game_time
			c.rinse_at(p, r, drop)
		else:
			c.dry_at(p, r)
	_last_px = px


func _loop_len() -> float:
	var pts := _loop()
	var l := w_pos.distance_to(pts[0])
	for i in range(1, pts.size()):
		l += (pts[i] as Vector2).distance_to(pts[i - 1])
	return l


func _contact_screen(c: IsoCar, reach: float) -> Vector2:
	var h := _contact(c, reach)
	return Iso.p(h.x, h.y, h.z)


## Pressure lance: the spray sweeps from the near flank across the roof to the far edge.
func _pressure_contact(c: IsoCar) -> Vector3:
	var hx := c.width_m * 0.5
	var hy := c.length_m * 0.5
	var across := 0.5 + 0.5 * sin(game_time * 7.0)
	var y := clampf(w_pos.y + 0.6 * sin(game_time * 3.1), c.world_pos.y - hy, c.world_pos.y + hy)
	if across < 0.25:
		return Vector3(c.world_pos.x + hx, y, lerpf(0.3, 1.05, across / 0.25))
	return Vector3(c.world_pos.x + hx - (across - 0.25) / 0.75 * 2.0 * hx, y, 1.5)


## The sponge / cloth in the worker's hand: the Market versions once bought.
func _tool_pose(kind: String) -> String:
	match kind:
		"foam":
			return "sunger_pro" if kit.get("sunger", false) else "sunger"
		"dry":
			return "bez_mikro" if kit.get("bez", false) else "bez"
	return "bos_mikro" if Save.has(Market.BEZ) else "bos"


## Wheel cleaner: sprayed on each muddy near wheel as the worker walks past it on the near side.
func _apply_wheel_cleaner(c: IsoCar) -> void:
	if not kit.get("jant", false):
		return
	var ls: Array = IsoCar.WHEEL_L.get(c.model, [-1.0, 1.0])
	var pxs := c.near_wheel_px()
	for i in 2:
		if _ord(c)["wheels_done"].has(i):
			continue
		var wheel_y := c.world_pos.y + (-1.0 if c.yon == "sag_yukari" else 1.0) * float([ls[1], ls[0]][i])
		if w_pos.x > c.world_pos.x + c.width_m * 0.5 and absf(w_pos.y - wheel_y) < 0.35:
			_ord(c)["wheels_done"][i] = true
			var muddy := c.wheel_cleaner_at(pxs[i])
			_ord(c)["jant_used"] = bool(_ord(c)["jant_used"]) or muddy
			_event("wheel_cleaner car=%d wheel=%d muddy=%s" % [c.car_id, i, muddy])


func _face_car(c: IsoCar) -> void:
	var left := Iso.pv(c.world_pos).x < w_node.position.x
	var pose := w_pose
	if job == "foam":
		pose = _tool_pose("foam")
	elif job == "rinse":
		pose = "basincli_lans" if rinse_with_pressure else "bahce_hortumu"
	elif job == "dry":
		pose = _tool_pose("dry")
	_set_pose(pose, left)


func _draw_jet(target: Vector2) -> void:
	var tip := _pose_point("uc_sprite")
	var hit := target - w_node.position
	var strong := rinse_with_pressure
	var mid := (tip + hit) * 0.5 + Vector2(0, (-18.0 if strong else 14.0) + sin(game_time * 30.0) * 2.0)
	var pts := PackedVector2Array()
	for k in 11:
		var u := k / 10.0
		pts.append(tip.lerp(mid, u).lerp(mid.lerp(hit, u), u))
	for l in w_jet_lines:
		l.points = pts
	w_jet.visible = true
	_splash.visible = true
	_splash.position = hit
	_splash.scale = Vector2.ONE * (0.9 if strong else 0.55)


func _jet_off() -> void:
	w_jet.visible = false
	_splash.visible = false


## Fixed hose path (world metres) from the source to the hose end lying at the front-right corner of the pocket.
func _hose_rest() -> Array:
	if lay.has("hose_rest"):
		return _vias("hose_rest")
	if Save.has(Save.PRESSURE_HOSE):
		return [Vector2(6.3, -1.35), Vector2(6.0, -0.55), Vector2(5.55, -0.28)]
	return [Vector2(2.75, -1.85), Vector2(2.72, -0.1), Vector2(5.25, -0.08), Vector2(5.55, -0.28)]


func _hose_source() -> Vector2:
	if lay.has("hose_source"):
		var hs: Array = lay["hose_source"]
		return Iso.p(hs[0], hs[1], hs[2])
	var tap: Array = lay["tap"]
	return Iso.p(6.27, -1.68, 0.45) if Save.has(Save.PRESSURE_HOSE) else Iso.p(tap[0] + 0.22, tap[1], tap[2] - 0.05)


## The hose: source -> fixed part along the curb -> the trail the worker walked -> (while rinsing) his feet and hand.
## Laid points stay where they are; only the end near the hand follows the worker, so nothing jumps.
func _update_hoses() -> void:
	var holding := job == "rinse"
	# the hose lies a little outside the worker's path, away from the car body
	var out := (w_pos - _pocket_pos).normalized() if w_pos.distance_to(_pocket_pos) > 0.01 else Vector2.RIGHT
	var feet := w_pos + out * 0.18
	var rest := _hose_rest()
	if holding:
		var last: Vector2 = _trail[-1] if not _trail.is_empty() else rest[-1]
		if last.distance_to(feet) > 0.12:
			_trail.append(feet)
	elif _retract > 0.0:
		_retract -= get_process_delta_time() * maxf(float(_trail.size()) / 1.2, 8.0)
		if _retract <= 0.0:
			_retract = -1.0
			_trail.clear()
	var n := _trail.size() if _retract < 0.0 else clampi(int(_retract), 0, _trail.size())
	var pts := PackedVector2Array([_hose_source()])
	for p in rest:
		pts.append(Iso.pv(p))
	for i in n:
		pts.append(Iso.pv(_trail[i]))
	if holding:
		pts.append(Iso.pv(feet))
	# check: every laid point (all but the moving end) is where it was last frame
	if holding and _hose_prev.size() > 2 and pts.size() >= _hose_prev.size():
		for i in _hose_prev.size() - 1:
			_hose_moved_max = maxf(_hose_moved_max, pts[i].distance_to(_hose_prev[i]))
		_hose_checks += 1
	_hose_prev = pts.slice(0, pts.size() - 1) if holding else PackedVector2Array()
	for l in _ground_hose:
		l.points = pts
	# the hose end lies on the ground when nobody holds it
	for l in _nozzle:
		l.visible = not holding
	if not holding:
		var a := pts[pts.size() - 1]
		var b := pts[pts.size() - 2]
		var d := (a - b).normalized()
		var np := PackedVector2Array([a, a + d * 26.0])
		for l in _nozzle:
			l.points = np
	for l in w_hand_hose:
		l.visible = holding
	if holding:
		var f := Iso.pv(feet) - w_node.position
		var hand := _pose_point("el_sprite")
		var hp := PackedVector2Array([f, f.lerp(hand, 0.45) + Vector2(10 if w_left else -10, 6), hand])
		for l in w_hand_hose:
			l.points = hp


# ---------------------------------------------------------------- leaving, arriving
## Payment and review of one order, exactly once, with that order's own products.
func _pay(c: IsoCar) -> void:
	if c.paid:
		return
	c.paid = true
	var o: Dictionary = _ord(c)
	var rp: Dictionary = o["rep"]
	var gelir := cfg.payout(shop, Save.has(Save.HELPER))
	Dukkanlar.gelir_kaydet(gelir)
	olcum["gelir"] += gelir
	olcum["odeme"] += 1
	Save.add_money(gelir)
	var score := cfg.satisfaction_base
	var reasons: Array = []
	if o["kit"].get("sampuan", false):
		score += cfg.satisfaction_sampuan
		reasons.append(tr("SEBEP_SAMPUAN") % cfg.satisfaction_sampuan)
	if o["jant_used"]:
		score += cfg.satisfaction_jant
		reasons.append(tr("SEBEP_JANT") % cfg.satisfaction_jant)
	# rainy day: the mud this car came with is gone (the water reached it) -> a small bonus, once per order
	var camur_bonus := false
	if c.camurlu and not o.get("camur_bonus", false):
		var temiz := c.camur_temizlenen()
		rp["camur_temizlenen"] = snappedf(temiz, 0.01)
		if temiz >= cfg.camur_temiz_esigi:
			o["camur_bonus"] = true
			camur_bonus = true
			score += cfg.satisfaction_camur
			reasons.append(tr("SEBEP_CAMUR") % cfg.satisfaction_camur)
		_event("camur car=%d temizlenen=%.0f%% bonus=%s" % [c.car_id, temiz * 100.0, camur_bonus])
	score = mini(score, 100)
	rp["camur_bonus"] = camur_bonus
	rp["satisfaction"] = score
	Save.add_score(score)
	Save.count_order()
	var r := Reputation.average(Save.recent_scores, cfg.reputation_window)
	_event("reputation %.2f (%s) from last %s" % [r, Reputation.band(r, cfg), Save.recent_scores.slice(-cfg.reputation_window)])
	rp["reasons"] = reasons
	rp["gloss"] = c.has_gloss()
	var extras: Array = []
	if o["kit"].get("sampuan", false):
		extras.append([Market.icon(Market.SAMPUAN), cfg.satisfaction_sampuan])
	if o["jant_used"]:
		extras.append([Market.icon(Market.JANT), cfg.satisfaction_jant])
	if camur_bonus:
		extras.append([HAVA_IKONU, cfg.satisfaction_camur])
	hud.show_order_card(score, gelir, extras, camur_bonus)
	_event("order_result car=%d satisfaction=%d reasons=%s" % [c.car_id, score, reasons])
	payments[c.car_id] = int(payments.get(c.car_id, 0)) + 1
	_log("paid car=%d amount=%d balance=%d" % [c.car_id, gelir, Save.balance])
	if cfg.yardimci_siparis_esigi > 0 and not Save.has(Save.HELPER):
		_update_helper_lock()
	_check_reputation_milestone()


func _send_off(c: IsoCar) -> void:
	_pay(c)
	c.sparkle(true)
	pocket_car = null
	leaving.append(c)
	c.state = "reversing"
	_event("reverse_start car=%d" % c.car_id)
	_drive(c, [
		{"to": _v(lay["route_out"][0]), "face": IN_POCKET, "speed": MANOEUVRE_SPEED},
		{"to": _v(lay["route_out"][1]), "face": ON_STREET, "blend": true, "speed": MANOEUVRE_SPEED, "event": "turn_in_street"},
		{"to": Vector2(float(lay["exit_x"]), float(lay["lane_y"])), "face": ON_STREET, "speed": STREET_SPEED, "event": "drive_right", "state": "leaving"},
	], func():
		_event("left_screen car=%d" % c.car_id)
		leaving.erase(c)
		all_cars.erase(c)
		c.queue_free()
		_plan_next_customer())


func _plan_next_customer() -> void:
	if _moving_to_shop:
		return
	if next_arrival >= 0.0 or waiting_car != null:
		return
	# the range is chosen from the reputation right now; the drawn time is never changed afterwards
	var r := Reputation.average(Save.recent_scores, cfg.reputation_window)
	var rng_range := Reputation.gap_range(r, cfg)
	if dukkan_no >= 2:
		# the second and third shops: their district's demand stars set how often customers come (talep_gelis_araligi)
		rng_range = cfg.talep_araligi(cfg.ilce_talep(Dukkanlar.ilce(dukkan_no)))
	var gap := _rng.randf_range(rng_range.x, rng_range.y)
	next_arrival = game_time + gap
	_empty_since = game_time
	_plans.append({"after": payments.size(), "rep": snappedf(r, 0.01), "band": Reputation.band(r, cfg), "range": rng_range, "gap": snappedf(gap, 0.01)})
	_event("street_empty, next customer in %.1fs (itibar %.2f %s, range %s)" % [gap, r, Reputation.band(r, cfg), rng_range])


func _arrivals() -> void:
	if _moving_to_shop:
		return
	if next_arrival < 0.0 or game_time < next_arrival or waiting_car != null:
		return
	next_arrival = -1.0
	_gaps.append(game_time - _empty_since)
	olcum["gelen"] += 1
	var n := _spawn(Vector2(float(lay["spawn_x"]), float(lay["lane_y"])), ON_STREET)
	waiting_car = n
	n.state = "arriving"
	_event("customer_arrives car=%d %s (street was empty %.1fs)" % [n.car_id, n.model, _gaps[-1]])
	if not _pending_early.is_empty():
		_pending_early["car"] = n.car_id
		_pending_early["arrived_after_rinse_start"] = snappedf(game_time - float(_pending_early["rinse_start"]), 0.01)
		_early.append(_pending_early)
		_event("early_customer_arrived car=%d %.2fs after the rinse of car %d started" % [n.car_id, _pending_early["arrived_after_rinse_start"], _pending_early["after_rinse_of"]])
		_pending_early = {}
	_drive(n, [{"to": _waiting_pos, "face": ON_STREET, "speed": STREET_SPEED}], func():
		n.state = "waiting"
		if pocket_car != null:
			_waited_during_wash.append(n.car_id)
			_event("waiting_during_wash car=%d waits on the left while car %d is %s (worker: %s)" % [n.car_id, pocket_car.car_id, pocket_car.state, job]))


func _dispatch_waiting() -> void:
	if shop:
		_shop_dispatch()
		return
	if pocket_car != null or waiting_car == null or waiting_car.moving or job != "idle":
		return
	# no car may still be reversing out or have any part of its footprint in (or right next to) the mouth
	for c in leaving:
		if c.state == "reversing":
			return
		var h := c.half_extents()
		if Rect2(c.world_pos - h, h * 2.0).grow(0.3).intersects(_mouth):
			return
	var c := waiting_car
	waiting_car = null
	pocket_car = c
	c.state = "entering"
	_event("enter_start car=%d %s" % [c.car_id, c.model])
	_drive(c, [
		{"to": _v(lay["route_in"][0]), "face": ON_STREET, "speed": 4.0},
		{"to": _v(lay["route_in"][1]), "face": IN_POCKET, "blend": true, "speed": MANOEUVRE_SPEED, "event": "turn_into_pocket"},
		{"to": _pocket_pos, "face": IN_POCKET, "speed": MANOEUVRE_SPEED},
	], _start_order)


# ---------------------------------------------------------------- Aşama 2 · Mahalle Noktası
func _ord(c: IsoCar) -> Dictionary:
	return _orders[c.car_id]


## At reputation 85 (high threshold) the next customer comes during this car's wash, if nobody is waiting
## and no arrival is planned yet. A planned arrival is never moved.
func _maybe_early_arrival(c: IsoCar) -> void:
	if _moving_to_shop:
		return
	var r := Reputation.average(Save.recent_scores, cfg.reputation_window)
	if r < cfg.reputation_high_threshold and dukkan_no < 2:
		return
	if waiting_car != null or next_arrival >= 0.0:
		_event("early_skip car=%d (itibar %.2f): %s" % [c.car_id, r, "someone is waiting" if waiting_car != null else "an arrival is already planned in %.1fs" % (next_arrival - game_time)])
		return
	var span := cfg.early_arrival_after_rinse_seconds
	if dukkan_no >= 2:
		# the second and third shops: the next customer follows the district's demand, not the reputation
		span = cfg.talep_araligi(cfg.ilce_talep(Dukkanlar.ilce(dukkan_no)))
	var gap := _rng.randf_range(span.x, span.y)
	next_arrival = game_time + gap
	_empty_since = game_time
	_pending_early = {"after_rinse_of": c.car_id, "rinse_start": snappedf(game_time, 0.01), "gap": snappedf(gap, 0.01)}
	_plans.append({"after": payments.size(), "rep": snappedf(r, 0.01), "band": "erken", "range": span, "gap": snappedf(gap, 0.01)})
	_event("early_customer planned %.1fs after the rinse start of car %d (itibar %.2f, range %s)" % [gap, c.car_id, r, span])


## A rinsed car leaves the pocket for the drying corner when the corner is free; until then it waits in the pocket.
func _update_corner() -> void:
	if shop:
		_shop_transfer()
		return
	var c := pocket_car
	if c == null or c.state != "rinsed" or c.moving:
		return
	if corner_car != null:
		if not c.has_meta("safe_wait"):
			c.set_meta("safe_wait", game_time)
			_safe_waits += 1
			_event("safe_wait car=%d stays in the pocket: the corner is busy with car %d" % [c.car_id, corner_car.car_id])
		return
	if c.has_meta("safe_wait"):
		_event("safe_wait_end car=%d after %.1fs" % [c.car_id, game_time - float(c.get_meta("safe_wait"))])
	pocket_car = null
	corner_car = c
	leaving.append(c)
	c.state = "reversing"
	_event("to_corner_start car=%d" % c.car_id)
	_drive(c, [
		{"to": _v(lay["route_out"][0]), "face": IN_POCKET, "speed": MANOEUVRE_SPEED},
		{"to": _v(lay["route_out"][1]), "face": ON_STREET, "blend": true, "speed": MANOEUVRE_SPEED, "event": "turn_in_street", "state": "to_corner"},
		{"to": _v(lay2["corner_in"][0]), "face": ON_STREET, "speed": 3.0, "event": "cross_to_corner"},
		{"to": _v(lay2["corner_car"]), "face": ON_STREET, "speed": MANOEUVRE_SPEED},
	], func():
		leaving.erase(c)
		c.state = "at_corner"
		_event("at_corner car=%d" % c.car_id))


## The helper: walks to the car in the corner, dries it with his cloth round the car, steps back, the car pays and leaves.
func _update_helper(delta: float) -> void:
	if not helper.visible:
		return
	var c := corner_car
	match helper_job:
		"idle":
			helper.sprite.rotation = sin(game_time * 3.0 + 1.3) * 0.04
			if c != null and c.state == "at_corner":
				c.state = "drying"
				helper_job = "to_car"
				helper.sprite.rotation = 0.0
				helper.set_pose(_helper_pose(c, "dry"), false)
				helper.walk([_helper_loop(c)[0]], cfg.kaldirim_walk_speed)
				_event("helper_to_car car=%d" % c.car_id)
		"to_car":
			if not helper.moving:
				helper_job = "dry"
				helper_t = 0.0
				helper.last_px = Vector2(-1, -1)
				helper_dur = cfg.kaldirim_dry_seconds * (cfg.cloth_dry_multiplier if _ord(c)["kit"]["bez"] else 1.0)
				var lp := _helper_loop(c)
				var pts: Array = lp.slice(1) + [lp[0]]
				helper.walk(pts, helper.path_length(pts) / helper_dur)
				_event("dry_start car=%d by=helper pose=%s planned=%.1fs drops=%d" % [c.car_id, _helper_pose(c, "dry"), helper_dur, c.drops_left()])
		"dry":
			helper_t += delta
			helper.set_pose(_helper_pose(c, "dry"), Iso.pv(c.world_pos).x < helper.position.x)
			var h := _contact_from(c, 0.85, helper.pos)
			_helper_brush(c, c.frame_px(Iso.p(h.x, h.y, h.z)))
			if not helper.moving:
				var rp: Dictionary = _ord(c)["rep"]
				rp["drops_wiped"] = c.drops_wiped
				rp["drops_left_before_end"] = c.drops_left()
				c.end_dry()
				rp["dry_s"] = helper_t
				rp["dried_by"] = "yardimci"
				if _ord(c)["kit"]["sampuan"]:
					c.add_gloss()
				_event("dry_done car=%d by=helper drops_wiped=%d left=%d" % [c.car_id, c.drops_wiped, rp["drops_left_before_end"]])
				helper_job = "away"
				helper.set_pose(_helper_pose(c, "idle"), true)
				helper.walk([_helper_idle], cfg.kaldirim_walk_speed)
		"away":
			if not helper.moving:
				helper_job = "idle"
				helper.set_pose(_helper_pose(null, "idle"), false)
				_event("helper_clear_of_route")
				_send_off_corner(c)


## Round the car being dried (near-left, near-right, far-right, far-left), starting at the corner nearest
## the helper's waiting spot so his walk there never crosses the car.
func _helper_loop(c: IsoCar) -> Array:
	var h := c.half_extents()
	var m := _helper_margin
	var cx := c.world_pos.x
	var cy := c.world_pos.y
	var pts: Array = [Vector2(cx - h.x - m, cy + h.y + m), Vector2(cx + h.x + m, cy + h.y + m), Vector2(cx + h.x + m, cy - h.y - m), Vector2(cx - h.x - m, cy - h.y - m)]
	var best := 0
	for i in pts.size():
		if (pts[i] as Vector2).distance_to(_helper_idle) < (pts[best] as Vector2).distance_to(_helper_idle):
			best = i
	return pts.slice(best) + pts.slice(0, best)


func _helper_pose(c: IsoCar, kind: String) -> String:
	if kind == "dry" and c != null:
		return "bez_mikro" if _ord(c)["kit"]["bez"] else "bez"
	return "bos_mikro" if Save.has(Market.BEZ) else "bos"


func _helper_brush(c: IsoCar, px: Vector2) -> void:
	var from := px if helper.last_px.x < 0.0 or helper.last_px.distance_to(px) > CLOTH_R * 8.0 else helper.last_px
	var n := maxi(1, int(ceil(from.distance_to(px) / (CLOTH_R * 0.5))))
	for i in range(1, n + 1):
		c.dry_at(from.lerp(px, float(i) / n), CLOTH_R)
	helper.last_px = px


## Dried at the corner: pay once, then drive along the near lane off to the right.
func _send_off_corner(c: IsoCar) -> void:
	if shop:
		_shop_done_drying(c)
		return
	_pay(c)
	_corner_orders += 1
	c.sparkle(true)
	c.state = "leaving_corner"
	_event("leave_corner_start car=%d" % c.car_id)
	_drive(c, [{"to": _v(lay2["corner_out"][0]), "face": ON_STREET, "speed": 3.0}], func():
		if corner_car == c:
			corner_car = null
		_event("corner_free (car %d out of the corner)" % c.car_id)
		_drive(c, [{"to": Vector2(float(lay2["corner_exit_x"]), float(lay2["corner_lane_y"])), "face": ON_STREET, "speed": STREET_SPEED, "state": "leaving"}], func():
			_event("left_screen car=%d" % c.car_id)
			all_cars.erase(c)
			c.queue_free()
			_plan_next_customer()))


# ---------------------------------------------------------------- automatic wash machine (test scene)
func _makine_calisir() -> bool:
	return makine_sahnesi and makine != null and makine.shown() and Save.has(makine_kimlik())


## Save id of this shop's own wash machine: the second shop keeps oto_makine_1 (older saves), the third has its own.
func makine_kimlik() -> String:
	return "oto_makine_d3" if dukkan_no == 3 else OtoMakine.kimlik(1)


## Foam from the gantry: roof and near flank under it, the nose once it gets there; wheel cleaner as it passes a wheel.
func _makine_kopuk(c: IsoCar, delta: float) -> void:
	var he := c.half_extents()
	var cx := c.world_pos.x
	var cy := c.world_pos.y
	if kit.get("jant", false):
		var ls: Array = IsoCar.WHEEL_L.get(c.model, [-1.0, 1.0])
		var pxs := c.near_wheel_px()
		for i in 2:
			var wheel_y := cy + (-1.0 if c.yon == "sag_yukari" else 1.0) * float([ls[1], ls[0]][i])
			if not _ord(c)["wheels_done"].has(i) and absf(makine.gy - wheel_y) < 0.3:
				_ord(c)["wheels_done"][i] = true
				var muddy := c.wheel_cleaner_at(pxs[i])
				_ord(c)["jant_used"] = bool(_ord(c)["jant_used"]) or muddy
				_event("wheel_cleaner car=%d wheel=%d muddy=%s by=makine" % [c.car_id, i, muddy])
	_touch_t += delta
	if _touch_t < 0.04:
		return
	_touch_t = 0.0
	var y := clampf(makine.gy, cy - he.y, cy + he.y)
	if absf(makine.gy - y) > 0.3:
		return
	c.sponge_at(c.frame_px(Iso.p(_rng.randf_range(cx - he.x, cx + he.x), y, c.height_m - 0.05)))
	c.sponge_at(c.frame_px(Iso.p(cx + he.x, y, _rng.randf_range(0.35, c.height_m - 0.3))))
	if makine.gy > cy + he.y - 0.35:
		c.sponge_at(c.frame_px(Iso.p(_rng.randf_range(cx - he.x, cx + he.x), cy + he.y, _rng.randf_range(0.3, c.height_m - 0.2))))


## Water from the gantry: a row across the roof, down the near flank and, at the nose, over its face.
func _makine_durula(c: IsoCar) -> void:
	var he := c.half_extents()
	var cx := c.world_pos.x
	var cy := c.world_pos.y
	var y := clampf(makine.gy, cy - he.y, cy + he.y)
	if absf(makine.gy - y) > 0.3:
		return
	var drop := game_time - _last_drop >= 0.035
	if drop:
		_last_drop = game_time
	var hz := c.height_m
	for i in 5:
		c.rinse_at(c.frame_px(Iso.p(lerpf(cx - he.x, cx + he.x, i / 4.0), y, hz - 0.05)), PRESSURE_R, drop and i == 2)
	for z in [0.25, 0.5, 0.75]:
		c.rinse_at(c.frame_px(Iso.p(cx + he.x, y, hz * z + 0.1)), PRESSURE_R, false)
	if makine.gy > cy + he.y - 0.45:
		for i in 4:
			for z in [0.3, 0.6, 0.9]:
				c.rinse_at(c.frame_px(Iso.p(lerpf(cx - he.x, cx + he.x, i / 3.0), cy + he.y, hz * z)), PRESSURE_R, false)


## The machine shows up once the hand wash in progress is done (the worker would walk through it otherwise).
func _makine_bekleyeni_goster() -> void:
	if _makine_bekliyor and job in ["idle", "away"] and not w_moving:
		_makine_bekliyor = false
		makine.pop_in()
		_event("makine_gorundu (el yıkaması bitti) gantry=%.2f" % makine.gy)


# ---------------------------------------------------------------- rainy day (prototype)
func _yagmur_kur() -> void:
	# a slightly cooler, greyer light; the HUD (its own layer) keeps its colours
	_yagmur_ton = CanvasModulate.new()
	_yagmur_ton.color = Color(0.88, 0.91, 0.97)
	add_child(_yagmur_ton)
	var layer := CanvasLayer.new()
	layer.name = "Yagmur"
	layer.layer = 1
	add_child(layer)
	_yagmur = Yagmur.new()
	layer.add_child(_yagmur)
	var spots: Array = []
	for p in [[-2.6, 2.6], [1.0, 2.9], [4.2, 3.1], [7.6, 2.4], [-4.6, 1.7], [2.2, 4.4], [6.2, 4.6]]:
		spots.append(Iso.p(p[0], p[1]))
	_yagmur.kur(self, spots, get_viewport().get_visible_rect().size)
	_log("hava yagmur: hafif yağmur, %d su birikintisi" % spots.size())


func _yagmur_dur() -> void:
	hava = "kuru"
	if _yagmur != null:
		_yagmur.dur()
	if _yagmur_ton != null:
		_yagmur_ton.visible = false
	hud.hava_ayarla(hava)
	_log("hava dindi: sonraki araçlar kuru gelir")


## Tool: the weather icon (cloud and drops) on a transparent canvas, saved 128 × 128.
func _hava_ikonu_ciz() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var n := Node2D.new()
	n.draw.connect(func(): Yagmur.ikon_ciz(n, Vector2(256, 230), 420.0))
	vp.add_child(n)
	for i in 4:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var r := img.get_used_rect()
	var side := maxi(r.size.x, r.size.y) + 16
	var sq := Image.create(side, side, false, Image.FORMAT_RGBA8)
	sq.blit_rect(img, r, Vector2i((side - r.size.x) / 2, (side - r.size.y) / 2))
	sq.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	sq.save_png(_hava_ikonu_yol)
	print("[KM] hava_ikonu %s used=%s" % [_hava_ikonu_yol, r])
	get_tree().quit()


## Tool: draws the machine alone on a transparent canvas and saves it as the Ekipman picture (160 × 160).
func _makine_resmi_ciz() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(720, 720)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	Iso.origin = Vector2(60, 430)
	var root := Node2D.new()
	vp.add_child(root)
	var m := OtoMakine.new()
	vp.add_child(m)
	m.kur(root, root, [2.75, 5.25, -0.75, 0.75, 0.0])
	m.set_shown(true)
	m.car_height = 1.25
	for i in 4:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var r := img.get_used_rect()
	var side := maxi(r.size.x, r.size.y) + 24
	var sq := Image.create(side, side, false, Image.FORMAT_RGBA8)
	sq.blit_rect(img, r, Vector2i((side - r.size.x) / 2, (side - r.size.y) / 2))
	sq.resize(160, 160, Image.INTERPOLATE_LANCZOS)
	sq.save_png(_makine_resmi)
	print("[KM] makine_resmi %s used=%s" % [_makine_resmi, r])
	get_tree().quit()


# ---------------------------------------------------------------- Aşama 3 · İlk Dükkân
func _bay_facing() -> String:
	return str(lay.get("pocket_facing", IN_POCKET))


## World points listed under `key` in the layout (empty when the layout has none).
func _vias(key: String) -> Array:
	var out: Array = []
	for p in lay.get(key, []):
		out.append(_v(p))
	return out


## From the car back to the waiting spot: the layout's path, or (street) a step aside and straight back.
func _away_path() -> Array:
	var via := _vias("away_via")
	if via.is_empty():
		via = [_v(lay["loop"][0]) + Vector2(0.4, 0.0)]
	return via + [_idle_pos]


## A route from the layout as _drive segments.
func _route(key: String) -> Array:
	var out: Array = []
	for s in lay[key]:
		var d := {"to": _v(s["to"]), "face": str(s["face"]), "speed": float(s["speed"])}
		for k in ["blend", "event", "state", "release"]:
			if s.has(k):
				d[k] = s[k]
		out.append(d)
	return out


## The next customer drives into the wash bay (left) when it is empty and nobody is manoeuvring in front of the shop.
func _shop_dispatch() -> void:
	if pocket_car != null or waiting_car == null or waiting_car.moving or job != "idle":
		return
	if _apron != -1:
		return
	var c := waiting_car
	waiting_car = null
	pocket_car = c
	_apron = c.car_id
	c.state = "entering"
	_event("enter_start car=%d %s -> wash bay" % [c.car_id, c.model])
	_drive(c, _route("route_in"), func():
		_apron = -1
		_start_order())


## Washed car: the short way to the dry bay (right). If that bay is busy it waits in the wash bay.
func _shop_transfer() -> void:
	var c := pocket_car
	if c == null or c.state != "rinsed" or c.moving:
		return
	if corner_car != null:
		if not c.has_meta("safe_wait"):
			c.set_meta("safe_wait", game_time)
			_safe_waits += 1
			_event("safe_wait car=%d stays in the wash bay: the dry bay is busy with car %d" % [c.car_id, corner_car.car_id])
		return
	if _apron != -1:
		if not c.has_meta("apron_wait"):
			c.set_meta("apron_wait", game_time)
			_apron_waits += 1
		return
	if c.has_meta("safe_wait"):
		_event("safe_wait_end car=%d after %.1fs" % [c.car_id, game_time - float(c.get_meta("safe_wait"))])
	pocket_car = null
	corner_car = c
	_apron = c.car_id
	c.state = "to_corner"
	_event("to_dry_bay_start car=%d" % c.car_id)
	_drive(c, _route("to_dry"), func():
		_apron = -1
		c.state = "at_corner"
		_event("at_dry_bay car=%d" % c.car_id))


## Dried in the right bay: the order is paid once; the car leaves as soon as the front of the shop is clear.
func _shop_done_drying(c: IsoCar) -> void:
	_pay(c)
	_corner_orders += 1
	c.sparkle(true)
	c.state = "dried_ready"


func _shop_try_exit() -> void:
	var c := corner_car
	if c == null or c.state != "dried_ready" or c.moving or _apron != -1:
		return
	_apron = c.car_id
	c.state = "leaving_bay"
	_event("leave_dry_bay_start car=%d" % c.car_id)
	var segs := _route("dry_exit")
	var cut := segs.size() - 1
	for i in segs.size():
		if segs[i].get("release", false):
			cut = i
			break
	_drive(c, segs.slice(0, cut + 1), func():
		_apron = -1
		if corner_car == c:
			corner_car = null
		_event("dry_bay_free (car %d is out)" % c.car_id)
		_drive(c, segs.slice(cut + 1), func():
			_event("left_screen car=%d" % c.car_id)
			all_cars.erase(c)
			c.queue_free()
			_plan_next_customer()))


## Street (stage 2): "İlk dükkânı aç" shows up once the helper is owned.
func _shop_hidden_map() -> Dictionary:
	if shop or Save.has(Save.HELPER):
		return {}
	return {Save.SHOP: true}


## Street: every car on site is done — move to the shop.
func _open_shop_scene() -> void:
	_shop_switching = true
	_event("street_done: all orders finished, opening İlk Dükkân (balance=%d)" % Save.balance)
	hud.show_order_result(tr("ASAMA3_BASLIK"), tr("ASAMA3_ACILIYOR"), [])
	var tw := create_tween()
	tw.tween_interval(2.0)
	tw.tween_callback(func(): get_tree().change_scene_to_file(SHOP_SCENE))


## Camera at the business, 1:1 (no zoom: the art stays sharp); it never shows past the wide background.
func _build_camera(kd: Dictionary) -> void:
	kamera = Camera2D.new()
	kamera.name = "Kamera"
	kamera.position = _v(kd["merkez"]) if kd.has("merkez") else Vector2(540, 960)
	_cam_home = kamera.position
	if kd.has("sinir"):
		var sn: Array = kd["sinir"]
		kamera.limit_left = int(sn[0])
		kamera.limit_top = int(sn[1])
		kamera.limit_right = int(sn[2])
		kamera.limit_bottom = int(sn[3])
	add_child(kamera)
	kamera.make_current()


## Running costs (only when the config sets a period): the counter runs during active play once the helper works.
var _gider_kayit_t := 0.0


func _gider_adim(delta: float) -> void:
	if cfg.gider_donemi_saniye <= 0.0 or not Save.has(Save.HELPER) or dukkan_no != 1:
		return
	Save.gider_sn += delta
	_gider_kayit_t += delta
	if Save.gider_sn >= cfg.gider_donemi_saniye:
		var maas := cfg.maas_yardimci
		var kira := cfg.kira_dukkan if Save.has(Save.SHOP) else 0
		var r := Save.gider_ode(maas + kira, cfg.gider_donemi_saniye)
		_gider_kayit_t = 0.0
		_log("gider: donem=%d maas=%d kira=%d odenen=%d eksik=%d bakiye=%d" % [Save.gider_donem, maas, kira, r["odenen"], r["eksik"], Save.balance])
		hud.show_expense_card(maas, kira, int(r["eksik"]))
	elif _gider_kayit_t >= 10.0:
		# keep the counter's progress (a crash loses at most 10 active seconds, never charges twice)
		_gider_kayit_t = 0.0
		Save.save_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if cfg != null and cfg.gider_donemi_saniye > 0.0:
			Save.save_game()


func _itibar_rozeti_kur() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI Black", "Arial Rounded MT Bold", "Trebuchet MS"])
	font.font_weight = 900
	itibar_rozeti = PanelContainer.new()
	itibar_rozeti.name = "ItibarRozeti"
	itibar_rozeti.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rozet_kutu = StyleBoxFlat.new()
	_rozet_kutu.set_border_width_all(4)
	_rozet_kutu.border_color = INK
	_rozet_kutu.set_corner_radius_all(30)
	_rozet_kutu.content_margin_left = 12
	_rozet_kutu.content_margin_right = 18
	_rozet_kutu.content_margin_top = 6
	_rozet_kutu.content_margin_bottom = 6
	_rozet_kutu.shadow_color = Color(INK, 0.25)
	_rozet_kutu.shadow_size = 1
	_rozet_kutu.shadow_offset = Vector2(0, 5)
	itibar_rozeti.add_theme_stylebox_override("panel", _rozet_kutu)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	itibar_rozeti.add_child(h)
	var star := TextureRect.new()
	star.texture = load("res://assets/arayuz/yildiz.png")
	star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	star.custom_minimum_size = Vector2(46, 44)
	star.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(star)
	_rozet_yazi = Label.new()
	_rozet_yazi.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_rozet_yazi.add_theme_font_override("font", font)
	_rozet_yazi.add_theme_font_size_override("font_size", 34)
	_rozet_yazi.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_rozet_yazi)
	# a world node: drawn in the scene above the sprites, so dragging the map carries it with the business
	var holder := Node2D.new()
	holder.name = "ItibarRozetiYeri"
	holder.z_index = 3000
	holder.position = Iso.pv(_pocket_pos) + (ROZET_KAYMA_DUKKAN if shop else ROZET_KAYMA)
	add_child(holder)
	holder.add_child(itibar_rozeti)
	itibar_rozeti.resized.connect(func(): itibar_rozeti.position = -itibar_rozeti.size * 0.5)
	Save.changed.connect(_itibar_rozeti_guncelle)
	_itibar_rozeti_guncelle()


## Green at 85 and above, yellow from 70 up to 85, red below 70 (the reputation thresholds); grey before any rating.
func _itibar_rozeti_guncelle() -> void:
	if itibar_rozeti == null:
		return
	var r := Reputation.average(Save.recent_scores, cfg.reputation_window)
	var bg := Color("c9cfd8")
	var fg := INK
	var txt := "–"
	if r >= 0.0:
		txt = "%%%d" % int(roundf(r))
		if r >= cfg.reputation_high_threshold:
			bg = Color("2e9e45")
			fg = Color.WHITE
		elif r >= cfg.reputation_low_threshold:
			bg = Color("ffcd49")
			fg = INK
		else:
			bg = Color("d63c2f")
			fg = Color.WHITE
	_rozet_kutu.bg_color = bg
	_rozet_yazi.add_theme_color_override("font_color", fg)
	_rozet_yazi.text = txt
	itibar_rozeti.reset_size()
	if "accessibility_name" in itibar_rozeti:
		itibar_rozeti.set("accessibility_name", tr("ROZET_ERISIM") % txt)


## Camera centre kept so the screen never leaves the drawn map (no empty area at the edges).
func _kamera_sinirla(p: Vector2) -> Vector2:
	var half := get_viewport().get_visible_rect().size * 0.5
	var lo := Vector2(kamera.limit_left, kamera.limit_top) + half
	var hi := Vector2(kamera.limit_right, kamera.limit_bottom) - half
	return Vector2(clampf(p.x, lo.x, maxf(lo.x, hi.x)), clampf(p.y, lo.y, maxf(lo.y, hi.y)))


## Dragging the scene with a finger. Touches that start on the HUD (buttons, sheets, the Market list) are
## taken by the interface first and never reach here, so they do not move the map.
func _unhandled_input(event: InputEvent) -> void:
	if kamera == null or _finished:
		return
	if hud != null and hud.harita_ekrani.visible:
		return   # the district map is open: the scene behind it does not move
	if not aktif:
		return   # the other shop, running behind
	var rel := Vector2.ZERO
	if event is InputEventScreenDrag:
		rel = (event as InputEventScreenDrag).relative
	# a real mouse (desktop); the mouse moves Godot makes from touches are skipped, the touch itself counts
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and not DisplayServer.is_touchscreen_available():
		rel = (event as InputEventMouseMotion).relative
	if rel == Vector2.ZERO:
		return
	if _cam_tween != null and _cam_tween.is_running():
		_cam_tween.kill()
	kamera.position = _kamera_sinirla(kamera.position - rel / kamera.zoom)
	get_viewport().set_input_as_handled()


## In front (drawn, heard, touched) or behind (still washing and earning, unseen).
func set_aktif(v: bool) -> void:
	aktif = v
	visible = v
	if hud != null:
		if not v and hud.harita_ekrani.visible:
			hud.harita_ekrani.kapat()
		hud.visible = v
		hud.refresh()
	if v and kamera != null:
		kamera.make_current()
	_log("dukkan %d (%s) %s kamera=%s siparis=%s is=%s odenen=%d" % [dukkan_no, Dukkanlar.ilce(dukkan_no), "onde" if v else "arkada calisiyor", kamera.position if kamera else Vector2.ZERO, pocket_car.car_id if pocket_car != null else -1, job, payments.size()])


## "Dükkânı Aç" on the district card: the contract card for that district (the second shop, or İlk Dükkân in
## Adapazarı while still on the street). Nothing is paid until İmzala.
func _dukkan2_satin_al(ilce: String) -> void:
	if ilce == "Adapazarı" and not Save.has(Save.SHOP):
		_on_upgrade_pressed(Save.SHOP)
		return
	var no := 2 if not Save.has(Save.DUKKAN2) else 3
	var dolu := ilce == "Adapazarı" or ilce == Save.dukkan2_ilce or ilce == Save.dukkan3_ilce
	if not Save.has(Save.SHOP) or Save.has(Save.DUKKAN3) or ilce == "" or dolu:
		_log("dukkan_reddedildi ilce=%s ilk_dukkan=%s dukkan2=%s dukkan3=%s ilce_dolu=%s" % [ilce, Save.has(Save.SHOP), Save.dukkan2_ilce, Save.dukkan3_ilce, dolu])
		return
	hud.sozlesme_ac(no, ilce, func(): return _imza_dukkan(no, ilce))


## İmzala for İlk Dükkân: deposit and first rent (or the opening price) once, lease and Aşama 3 in one save.
func _imza_ilk() -> bool:
	if shop or not Save.has(Save.HELPER):
		return false
	var b := cfg.sozlesme("Adapazarı")
	return Save.kira_imzala(1, "Adapazarı", int(b["kira"]), int(b["depozito"]), int(b["toplam"]), cfg.kira_donemi_sn())


func _imza_dukkan(no: int, ilce: String) -> bool:
	var b := cfg.sozlesme(ilce)
	var once := Save.balance
	var ok := Save.kira_imzala(no, ilce, int(b["kira"]), int(b["depozito"]), int(b["toplam"]), cfg.kira_donemi_sn())
	if ok:
		_log("dukkan%d_satin_alindi ilce=%s fiyat=%d bakiye %d -> %d sayac=%d/%d kira=%d depozito=%d" % [no, ilce, b["toplam"], once, Save.balance, hud.dukkan_sayisi(), cfg.harita_dukkan_hedef, b["kira"], b["depozito"]])
	return ok


## After the pen (or when the card was closed during it): the signed shop opens. Sent once per contract.
func _sozlesme_imzalandi(no: int, ilce: String) -> void:
	_log("sozlesme_tamam no=%d ilce=%s" % [no, ilce])
	if no == 1 and not shop:
		_on_upgrade_pressed("_ilk_dukkan_imzalandi")
	elif no >= 2:
		Dukkanlar.ac(no, self)
		hud.refresh()
		if hud.harita_ekrani.visible:
			hud.harita_ekrani.yenile()
			hud.harita_ekrani.tamam_goster()   # 3/3: the short "Sakarya tamamlandı" pop


## Rent: counted in active play time by the first shop's scene only (once per game, whichever shop is in front).
var _kira_kayit_t := 0.0


func _kira_adim(delta: float) -> void:
	if dukkan_no != 1 or Save.kiralar.is_empty():
		return
	for no in Save.kira_zamani(delta):
		var r := Save.kira_tahsil(no, cfg.kira_donemi_sn())
		var l: Dictionary = Save.kiralar[no]
		_log("kira: dukkan=%d ilce=%s kira=%d odenen=%d eksik=%d borc=%d bakiye=%d sonraki_sn=%.0f" % [no, l["ilce"], r["kira"], r["odenen"], r["eksik"], Save.kira_borc, Save.balance, l["kalan_sn"]])
		var on: Node = Dukkanlar.liste.get(Dukkanlar.aktif, self)
		var h: HUD = on.hud if on != null and on.get("hud") != null else hud
		var sk: SozlesmeKarti = h.sozlesme
		if int(r["eksik"]) > 0:
			h.show_order_result(tr("KIRA_ODENEMEDI"), "%s %s · %s" % [tr("SOZLESME_EKSIK"), sk.para(int(r["eksik"])), l["ilce"]], [tr("KIRA_DEVAM")])
		else:
			h.show_order_result(tr("KIRA_ODENDI"), "%s %s" % [l["ilce"], sk.para(int(r["odenen"]))], [])
	_kira_kayit_t += delta
	if _kira_kayit_t >= 10.0:
		_kira_kayit_t = 0.0
		Save.save_game()   # keeps the countdown (a crash loses at most 10 active seconds, never charges twice)


func _dukkana_gec(no: int) -> void:
	Dukkanlar.gec(no)


## The district map opened over the scene: the camera stays where the player left it.
func _harita_acildi() -> void:
	if _cam_tween != null and _cam_tween.is_running():
		_cam_tween.kill()
	_harita_kamera = kamera.position
	_log("ilce_haritasi: acildi kamera=%s sahne=%s" % [kamera.position, "ilk_dukkan" if shop else "kaldirim"])


func _harita_kapandi() -> void:
	_log("ilce_haritasi: kapandi kamera=%s acilistaki=%s ayni=%s" % [kamera.position, _harita_kamera, kamera.position.distance_to(_harita_kamera) < 0.5])


func _kamerayi_eve_dondur() -> void:
	if _cam_tween != null and _cam_tween.is_running():
		_cam_tween.kill()
	var hedef := _kamera_sinirla(_cam_home)
	_log("harita: işletmeye dönülüyor %s -> %s" % [kamera.position, hedef])
	_cam_tween = create_tween()
	_cam_tween.tween_property(kamera, "position", hedef, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## A tap like a finger's (press and release at one point) through the normal input path.
func _dokun(p: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = p
		ev.global_position = p
		get_viewport().push_input(ev, true)


## Order state of a shop, to compare before and after switching.
func dukkan_durumu() -> Dictionary:
	var odenen_cift := 0
	for id in payments:
		if int(payments[id]) != 1:
			odenen_cift += 1
	var gaps: Array = []
	for g in _gaps:
		gaps.append(snappedf(float(g), 0.1))
	return {"siparis": pocket_car.car_id if pocket_car != null else -1, "is": job, "is_t": snappedf(job_t, 0.1), "odenen": payments.size(), "cift_odeme": odenen_cift, "bekleyen": waiting_car.car_id if waiting_car != null else -1, "gelis_araliklari": gaps, "oyun_t": snappedf(game_time, 0.1)}


## --test-dukkan2=<district> (an İlk Dükkân save): Serdivan taps, then open the second shop in <district> from the
## map card, check it is paid once, switch to it with its map icon, let both run, switch back, check the income.
func _test_dukkan2_surucu(ilce: String) -> void:
	await get_tree().create_timer(1.2).timeout
	var hm := hud.harita_ekrani
	var g0 := Dukkanlar.gelir_toplam
	var b0 := Save.balance
	_log("CHECK d2_baslangic bakiye=%d sayac=%d/3 ilk_dukkan=%s dukkan2=%s ekipman_ilk=%s" % [b0, hud.dukkan_sayisi(), Save.has(Save.SHOP), Save.has(Save.DUKKAN2), hud.upgrade_ids])
	_click(hud.map_button)
	await get_tree().create_timer(0.5).timeout
	# 1) Serdivan, again and again (alternating with Geyve so every tap must land), at slightly different points
	var hit := 0
	var n := 0
	var offs := [Vector2(0, 0), Vector2(-14, 8), Vector2(12, -6), Vector2(-6, 18), Vector2(16, 12), Vector2(0, -12)]
	for o in offs:
		_dokun(hm.ilce_ekran_noktasi("Serdivan") + (o as Vector2))
		await get_tree().create_timer(0.25).timeout
		n += 1
		if hm.secili == "Serdivan":
			hit += 1
		_dokun(hm.ilce_ekran_noktasi("Geyve"))
		await get_tree().create_timer(0.25).timeout
	_log("CHECK serdivan_dokunus isabet=%d/%d" % [hit, n])
	# 2) choose the district: only a selection, no money moves
	_dokun(hm.ilce_ekran_noktasi(ilce))
	await get_tree().create_timer(0.4).timeout
	var fiyat := int(cfg.sozlesme(ilce)["toplam"])   # what the contract takes today (deposit + first rent, or the price)
	_log("CHECK d2_secim secili=%s dugme=%s yazi=\"%s %s\" etkin=%s bakiye=%d beklenen=%d" % [hm.secili, hm.dugme_modu, hm._dugme_yazi.text, hm._dugme_fiyat_yazi.text, not hm.kart_dugme.disabled, Save.balance, b0 + (Dukkanlar.gelir_toplam - g0)])
	# 3) open it, then try a second time (a double tap): paid once
	_click(hm.kart_dugme)
	await get_tree().create_timer(0.4).timeout
	_click(hud.sozlesme.imzala_dugmesi)
	await get_tree().process_frame
	_click(hud.sozlesme.imzala_dugmesi)   # a double tap
	hm.dukkan_ac_istendi.emit(ilce)
	await get_tree().create_timer(0.6).timeout
	var beklenen := b0 - fiyat + (Dukkanlar.gelir_toplam - g0)
	_log("CHECK d2_satin_alma ilce=%s fiyat=%d bakiye %d -> %d beklenen=%d bir_kez=%s sayac=%s/3 kayitli_ilce=%s ikon=%s ev=Adapazarı dugme=%s" % [ilce, fiyat, b0, Save.balance, beklenen, Save.balance == beklenen, hm.dukkan_sayisi(), Save.dukkan2_ilce, hm.dukkanlar(), hm.dugme_modu])
	await get_tree().create_timer(0.3).timeout
	_shot("dukkan2_harita")
	await get_tree().create_timer(0.3).timeout
	while not Dukkanlar.liste.has(2) or hud.sozlesme.visible:   # the card closes itself after the pen
		await get_tree().process_frame
	var d2: Node = Dukkanlar.liste[2]
	await get_tree().create_timer(0.5).timeout
	# 4) the second shop's icon on the map: switch to it
	var once1 := dukkan_durumu()
	_dokun(hm.dukkan_ikon_noktasi(ilce))
	await get_tree().create_timer(0.5).timeout
	_log("CHECK d2_gecis aktif=%d d2_onde=%s ilk_arkada=%s ilk_durum_once=%s ilk_durum_simdi=%s" % [Dukkanlar.aktif, d2.visible and d2.kamera.is_current(), not visible, once1, dukkan_durumu()])
	_shot("dukkan2_sahne")
	# 5) both run for a while (the first one behind)
	await get_tree().create_timer(70.0).timeout
	var ara1 := dukkan_durumu()
	var ara2: Dictionary = d2.dukkan_durumu()
	_log("CHECK d2_arka_plan ilk=%s ikinci=%s" % [ara1, ara2])
	# 6) back to İlk Dükkân from the second shop's own map, with the Adapazarı icon
	d2._click(d2.hud.map_button)
	await get_tree().create_timer(0.5).timeout
	d2._dokun(d2.hud.harita_ekrani.dukkan_ikon_noktasi("Adapazarı"))
	await get_tree().create_timer(0.5).timeout
	_log("CHECK d2_geri aktif=%d ilk_onde=%s ikinci_arkada=%s ilk_durum=%s ikinci_durum=%s" % [Dukkanlar.aktif, visible and kamera.is_current(), not d2.visible, dukkan_durumu(), d2.dukkan_durumu()])
	await get_tree().create_timer(30.0).timeout
	var s1 := dukkan_durumu()
	var s2: Dictionary = d2.dukkan_durumu()
	beklenen = b0 - fiyat + (Dukkanlar.gelir_toplam - g0)
	_log("CHECK d2_gelir odeme_sayisi=%d ilk_odenen=%d ikinci_odenen=%d toplam_gelir=%d bakiye=%d beklenen=%d dogru=%s cift_odeme=%d" % [Dukkanlar.odeme_sayisi, s1["odenen"], s2["odenen"], Dukkanlar.gelir_toplam - g0, Save.balance, beklenen, Save.balance == beklenen, int(s1["cift_odeme"]) + int(s2["cift_odeme"])])
	_log("CHECK d2_gelis ilce=%s talep=%d/5 aralik=%s olculen=%s ilk_dukkan_olculen=%s" % [ilce, cfg.ilce_talep(ilce), cfg.talep_araligi(cfg.ilce_talep(ilce)), s2["gelis_araliklari"], s1["gelis_araliklari"]])
	_finish()


## --test-dukkan2-yeniden: the same save opened again: the chosen district, 2/3, the icon and the second shop.
func _test_dukkan2_yeniden_surucu() -> void:
	await get_tree().create_timer(1.5).timeout
	var hm := hud.harita_ekrani
	_log("CHECK d2_yeniden kayitli_ilce=%s aktif=%d ikinci_calisiyor=%s sayac=%d/3 ikonlar=%s hud_sayac=\"%s\"" % [Save.dukkan2_ilce, Dukkanlar.aktif, Dukkanlar.liste.has(2), hm.dukkan_sayisi(), hm.dukkanlar(), hud._harita_dukkan.text])
	_click(hud.map_button)
	await get_tree().create_timer(0.5).timeout
	_dokun(hm.ilce_ekran_noktasi(Save.dukkan2_ilce))
	await get_tree().create_timer(0.5).timeout
	_log("CHECK d2_yeniden_kart secili=%s dugme=%s bakiye=%d" % [hm.secili, hm.dugme_modu, Save.balance])
	_shot("dukkan2_yeniden")
	await get_tree().create_timer(0.3).timeout
	# the wash machine: offered in the second shop only, optional; İlk Dükkân keeps washing by hand
	var d2: Node = Dukkanlar.liste[2]
	var mid := OtoMakine.kimlik(1)
	var b0 := Save.balance
	var g0 := Dukkanlar.gelir_toplam
	_log("CHECK d2_makine_teklif ilk_dukkanda=%s ikincide=%s alinabilir=%s fiyat=%d" % [hud.upgrade_ids.has(mid), d2.hud.upgrade_ids.has(mid), d2.hud.can_buy(mid), cfg.oto_makine_fiyat])
	d2._on_upgrade_pressed(mid)
	await get_tree().create_timer(40.0).timeout
	_log("CHECK d2_makine alindi=%s bakiye %d -> %d beklenen=%d makine_gorunur=%s ikinci_makine_ile=%s ilk_dukkan_makine=%s" % [Save.has(mid), b0, Save.balance, b0 - cfg.oto_makine_fiyat + (Dukkanlar.gelir_toplam - g0), d2.makine.shown(), d2._makine_calisir(), makine != null])
	_finish()


## Ledger difference since d0 (each kind separately, so a stray mission reward shows where it came from).
func _defter_fark(d0: Dictionary) -> Dictionary:
	var f := {}
	for k in Save.defter:
		f[k] = int(Save.defter[k]) - int(d0.get(k, 0))
	return f


## Balance the ledger says we should have: income in, purchases, contracts, rent and expenses out.
func _defter_beklenen(b0: int, f: Dictionary, ayar: int = 0) -> int:
	return b0 + int(f["siparis"]) + int(f["gorev"]) - int(f["satin_alma"]) - int(f["sozlesme"]) - int(f["kira"]) - int(f["gider"]) + ayar


## --test-sozlesme=<district> (an İlk Dükkân save without a lease, TL trial): map -> district -> Dükkânı Aç ->
## contract card (screenshot) -> İmzala, a double tap and × during the pen: deposit + first rent once, lease saved.
## Then the next rent (countdown shortened), an unpaid rent (balance lowered by the test) with the shop still
## running. The old İlk Dükkân has no lease and is never charged.
func _test_sozlesme_surucu(ilce: String) -> void:
	await get_tree().create_timer(1.2).timeout
	var hm := hud.harita_ekrani
	var sk := hud.sozlesme
	var b0 := Save.balance
	var d0: Dictionary = Save.defter.duplicate()
	var ayar := 0
	_log("CHECK soz_baslangic bakiye=%d kiralar=%s borc=%d ilk_dukkan=%s dukkan2=%s sayac=%d/3 kira_sozlesmesi=%s" % [b0, Save.kiralar, Save.kira_borc, Save.has(Save.SHOP), Save.has(Save.DUKKAN2), hud.dukkan_sayisi(), cfg.kira_sozlesmesi])
	_click(hud.map_button)
	await get_tree().create_timer(0.5).timeout
	_dokun(hm.ilce_ekran_noktasi(ilce))
	await get_tree().create_timer(0.4).timeout
	_log("CHECK soz_secim secili=%s kart_fiyat=\"%s\" dugme=\"%s %s\" bakiye=%d (dokunmak para kesmez: %s)" % [hm.secili, hm.ilce_bilgi(ilce), hm._dugme_yazi.text, hm._dugme_fiyat_yazi.text, Save.balance, Save.balance == _defter_beklenen(b0, _defter_fark(d0))])
	_click(hm.kart_dugme)
	await get_tree().create_timer(0.6).timeout
	var b := cfg.sozlesme(ilce)
	_log("CHECK soz_kart acik=%s ilce=%s kira=%s depozito=%s toplam=%s eksik=%s imzala_etkin=%s" % [sk.visible, ilce, sk.para(int(b["kira"])), sk.para(int(b["depozito"])), sk.para(int(b["toplam"])), sk.para(sk.eksik()), not sk.imzala_dugmesi.disabled])
	_shot("sozlesme_%s" % ilce.to_lower())
	await get_tree().create_timer(0.2).timeout
	if sk.eksik() > 0:
		_click(sk.imzala_dugmesi)
		await get_tree().create_timer(0.5).timeout
		_log("CHECK soz_eksik eksik=%s bakiye %d -> %d kesilmedi=%s kira_yok=%s" % [sk.para(sk.eksik()), b0, Save.balance, int(_defter_fark(d0)["sozlesme"]) == 0, not Save.kiralar.has(2)])
		_finish()
		return
	# İmzala, a double tap on the next frame, then × while the pen is still drawing
	var bi := Save.balance
	_click(sk.imzala_dugmesi)
	await get_tree().process_frame
	_click(sk.imzala_dugmesi)
	await get_tree().create_timer(0.35).timeout
	var cizerken := sk.visible and sk.imzali
	_click(sk.kapat_dugmesi)
	await get_tree().create_timer(0.2).timeout
	hm.dukkan_ac_istendi.emit(ilce)   # Dükkânı Aç again after signing: refused
	await get_tree().create_timer(1.5).timeout
	var f := _defter_fark(d0)
	_log("CHECK soz_imza bakiye %d -> %d sozlesme_kesinti=%d beklenen_toplam=%d bir_kez=%s cizerken_kapatildi=%s kira=%s sayac=%d/3 ikinci_calisiyor=%s defter_fark=%s bakiye_defterle_uyumlu=%s" % [bi, Save.balance, f["sozlesme"], b["toplam"], int(f["sozlesme"]) == int(b["toplam"]), cizerken, Save.kiralar.get(2, {}), hud.dukkan_sayisi(), Dukkanlar.liste.has(2), f, Save.balance == _defter_beklenen(b0, f)])
	# the save on disk holds the lease written by the same save as the charge
	var c := ConfigFile.new()
	c.load(Save.path)
	_log("CHECK soz_kayit dosya_bakiye=%s dosya_dukkan2=%s dosya_kira=%s eski_ilk_dukkan_kirasi_yok=%s" % [c.get_value("economy", "balance", "?"), c.get_value("shops", "second_district", "?"), c.get_value("leases", "contracts", {}), not Save.kiralar.has(1)])
	# the countdown runs in active play time
	var k0 := float(Save.kiralar[2]["kalan_sn"])
	await get_tree().create_timer(10.0).timeout
	_log("CHECK kira_sayac once=%.1f sonra=%.1f azalan=%.1f (10 sn aktif oyun) donem_sn=%.0f" % [k0, float(Save.kiralar[2]["kalan_sn"]), k0 - float(Save.kiralar[2]["kalan_sn"]), cfg.kira_donemi_sn()])
	# 1) the next rent: the countdown is shortened to 3 s, then the first shop's scene collects it
	var kb := Save.balance
	var kf0 := int(Save.defter["kira"])
	Save.kiralar[2]["kalan_sn"] = 3.0
	await get_tree().create_timer(5.0).timeout
	f = _defter_fark(d0)
	_log("CHECK kira_tahsil kesilen=%d beklenen=%d bakiye %d -> %d borc=%d sonraki_sn=%.0f eski_dukkan_kesilmedi=%s defter_fark=%s bakiye_defterle_uyumlu=%s" % [int(Save.defter["kira"]) - kf0, b["kira"], kb, Save.balance, Save.kira_borc, float(Save.kiralar[2]["kalan_sn"]), int(Save.defter["kira"]) - kf0 == int(b["kira"]), f, Save.balance == _defter_beklenen(b0, f)])
	# 2) not enough money: the test lowers the balance, the rent becomes a debt, the shop keeps working
	ayar = 1000 - Save.balance
	Save.balance = 1000
	_log("test_ayari bakiye -> 1000 (ayar=%d)" % ayar)
	var d2: Node = Dukkanlar.liste[2]
	var od0: int = d2.payments.size()
	kf0 = int(Save.defter["kira"])
	Save.kiralar[2]["kalan_sn"] = 3.0
	await get_tree().create_timer(5.0).timeout
	f = _defter_fark(d0)
	_log("CHECK kira_eksik kesilen=%d borc=%d eksik_gosterildi=%s bakiye=%d defter_fark=%s bakiye_defterle_uyumlu=%s" % [int(Save.defter["kira"]) - kf0, Save.kira_borc, Save.kira_borc == int(b["kira"]), Save.balance, f, Save.balance == _defter_beklenen(b0, f, ayar)])
	_shot("kira_eksik")
	await get_tree().create_timer(60.0).timeout
	f = _defter_fark(d0)
	_log("CHECK kira_eksik_sonra ikinci_calisiyor=%s ikinci_odenen %d -> %d borc=%d bakiye=%d bakiye_defterle_uyumlu=%s defter_fark=%s" % [Dukkanlar.liste.has(2), od0, d2.payments.size(), Save.kira_borc, Save.balance, Save.balance == _defter_beklenen(b0, f, ayar), f])
	Save.save_game()
	_finish()


## --test-sozlesme-yeniden: the same save opened again: lease, debt and district kept, nothing charged on load.
func _test_sozlesme_yeniden_surucu() -> void:
	var b0 := Save.balance
	var d0: Dictionary = Save.defter.duplicate()
	await get_tree().create_timer(3.0).timeout
	var f := _defter_fark(d0)
	_log("CHECK soz_yeniden ilce=%s kiralar=%s borc=%d sayac=%d/3 ikinci_calisiyor=%s aktif=%d acilista_kesinti_yok=%s bakiye %d -> %d defter_fark=%s bakiye_defterle_uyumlu=%s" % [Save.dukkan2_ilce, Save.kiralar, Save.kira_borc, hud.dukkan_sayisi(), Dukkanlar.liste.has(2), Dukkanlar.aktif, int(f["sozlesme"]) == 0 and int(f["kira"]) == 0, b0, Save.balance, f, Save.balance == _defter_beklenen(b0, f)])
	_click(hud.map_button)
	await get_tree().create_timer(0.5).timeout
	var hm := hud.harita_ekrani
	_dokun(hm.ilce_ekran_noktasi(Save.dukkan2_ilce))
	await get_tree().create_timer(0.5).timeout
	_log("CHECK soz_yeniden_kart secili=%s dugme=%s ikonlar=%s" % [hm.secili, hm.dugme_modu, hm.dukkanlar()])
	_finish()


## --olc-ay (a save with the second shop open): one full rent month (kira_donemi) of the second shop's own
## active play time: cars, takings, and whether arrivals or the wash bay held it back. İlk Dükkân not counted.
func _olc_ay_surucu() -> void:
	while not Dukkanlar.liste.has(2):
		await get_tree().process_frame
	var d2: Node = Dukkanlar.liste[2]
	await get_tree().create_timer(0.5).timeout
	var ilce := Save.dukkan2_ilce
	var ay := cfg.kira_donemi_sn()
	for k in d2.olcum:
		d2.olcum[k] = 0.0 if d2.olcum[k] is float else 0
	var t0: float = d2.game_time
	var gap0: int = d2._gaps.size()
	_log("olc_ay basladi ilce=%s talep=%d/5 aralik=%s ay_sn=%.0f oyun_hizi=%.1f ekipman=%s urunler=%s itibar=%.1f" % [ilce, cfg.ilce_talep(ilce), cfg.talep_araligi(cfg.ilce_talep(ilce)), ay, Engine.time_scale, d2.hud.upgrade_ids.filter(func(u): return Save.has(u)), [Save.has("urun_cilali_sampuan"), Save.has("urun_jant_temizleyici"), Save.has("urun_uygulama_sungeri"), Save.has("urun_mikrofiber_bez")], Reputation.average(Save.recent_scores, cfg.reputation_window)])
	var son := 0.0
	while float(d2.game_time) - t0 < ay:
		await get_tree().process_frame
		if float(d2.game_time) - t0 - son >= 600.0:
			son += 600.0
			_log("olc_ay ara dakika=%.0f %s" % [son / 60.0, d2.olcum])
	var o: Dictionary = d2.olcum
	var sure: float = float(d2.game_time) - t0
	var gaps: Array = d2._gaps.slice(gap0)
	var ort := 0.0
	for g in gaps:
		ort += float(g)
	ort = ort / maxf(1.0, gaps.size())
	var kira := int(cfg.sozlesme(ilce)["kira"])
	_log("CHECK olc_ay ilce=%s sure_sn=%.0f arac=%d gelen=%d brut=%d arac_basi=%d kira=%d net=%d depozito=%d musteri_yok_sn=%.0f (%.0f%%) kuyruk_sn=%.0f (%.0f%%) ort_bos_sokak_sn=%.1f arac_basi_sn=%.1f" % [ilce, sure, o["odeme"], o["gelen"], o["gelir"], int(o["gelir"]) / maxi(1, int(o["odeme"])), kira, int(o["gelir"]) - kira, int(cfg.sozlesme(ilce)["depozito"]), o["musteri_yok_sn"], 100.0 * float(o["musteri_yok_sn"]) / sure, o["kuyruk_sn"], 100.0 * float(o["kuyruk_sn"]) / sure, ort, sure / maxf(1.0, float(o["odeme"]))])
	_finish()


## Each shop's own takings, orders and double payments, and the leases (test log).
func _uc_dukkan_ozet() -> String:
	var parts: Array = []
	for no in [1, 2, 3]:
		var n: Node = Dukkanlar.liste.get(no)
		if n == null:
			parts.append("%d=yok" % no)
			continue
		var d: Dictionary = n.dukkan_durumu()
		parts.append("%d(%s)={gelir=%d odenen=%d cift=%d siparis=%d is=%s}" % [no, Dukkanlar.ilce(no), n.olcum["gelir"], d["odenen"], d["cift_odeme"], d["siparis"], d["is"]])
	return " ".join(parts)


func _cift_odeme_toplam() -> int:
	var t := 0
	for no in Dukkanlar.liste:
		t += int(Dukkanlar.liste[no].dukkan_durumu()["cift_odeme"])
	return t


func _gelir_toplam_dukkanlar() -> int:
	var t := 0
	for no in Dukkanlar.liste:
		t += int(Dukkanlar.liste[no].olcum["gelir"])
	return t


## --test-dukkan3=<district> (a save with İlk Dükkân and a second shop, TL trial): the map's free district, the
## contract (İmzala, a double tap, × during the pen), paid once, 3/3 and the "tamamlandı" ribbon; switching
## 1 -> 3 -> 2 -> 1 from the maps with no order reset or paid twice; each shop's own takings; each lease's rent.
func _test_dukkan3_surucu(ilce: String) -> void:
	await get_tree().create_timer(1.2).timeout
	while not Dukkanlar.liste.has(2):
		await get_tree().process_frame
	var hm := hud.harita_ekrani
	var sk := hud.sozlesme
	var b0 := Save.balance
	var d0: Dictionary = Save.defter.duplicate()
	var g0 := Dukkanlar.gelir_toplam
	_log("CHECK d3_baslangic bakiye=%d sayac=%d/3 dukkanlar=%s kiralar=%s calisan=%s" % [b0, hud.dukkan_sayisi(), hm.dukkanlar(), Save.kiralar, Dukkanlar.liste.keys()])
	_click(hud.map_button)
	await get_tree().create_timer(0.5).timeout
	_dokun(hm.ilce_ekran_noktasi(ilce))
	await get_tree().create_timer(0.4).timeout
	var b := cfg.sozlesme(ilce)
	_log("CHECK d3_secim secili=%s dugme=%s yazi=\"%s %s\" bakiye=%d dokunmak_kesmez=%s" % [hm.secili, hm.dugme_modu, hm._dugme_yazi.text, hm._dugme_fiyat_yazi.text, Save.balance, Save.balance == _defter_beklenen(b0, _defter_fark(d0))])
	_dokun(hm.ilce_ekran_noktasi(Save.dukkan2_ilce))
	await get_tree().create_timer(0.3).timeout
	_log("CHECK d3_dolu_ilce secili=%s dugme=%s (acik dukkan: ac yok)" % [hm.secili, hm.dugme_modu])
	_dokun(hm.ilce_ekran_noktasi(ilce))
	await get_tree().create_timer(0.3).timeout
	_click(hm.kart_dugme)
	await get_tree().create_timer(0.6).timeout
	_log("CHECK d3_kart acik=%s no=%s kira=%s depozito=%s toplam=%s eksik=%s" % [sk.visible, sk.no, sk.para(int(b["kira"])), sk.para(int(b["depozito"])), sk.para(int(b["toplam"])), sk.para(sk.eksik())])
	var bi := Save.balance
	var fi := _defter_fark(d0)
	_click(sk.imzala_dugmesi)
	await get_tree().process_frame
	_click(sk.imzala_dugmesi)   # a double tap
	await get_tree().create_timer(0.35).timeout
	var cizerken := sk.visible and sk.imzali
	_click(sk.kapat_dugmesi)   # × while the pen draws
	await get_tree().create_timer(0.2).timeout
	hm.dukkan_ac_istendi.emit(ilce)   # Dükkânı Aç again
	hm.dukkan_ac_istendi.emit("Geyve")   # and a fourth district
	while not Dukkanlar.liste.has(3) or sk.visible:
		await get_tree().process_frame
	await get_tree().create_timer(0.6).timeout
	var f := _defter_fark(d0)
	_log("CHECK d3_imza bakiye %d -> %d sozlesme_kesinti=%d beklenen=%d bir_kez=%s cizerken_kapatildi=%s kira3=%s sayac=%d/3 harita_sayac=\"%s\" tamam_isareti=%s calisan=%s bakiye_defterle_uyumlu=%s defter_fark=%s" % [bi, Save.balance, int(f["sozlesme"]) - int(fi["sozlesme"]), b["toplam"], int(f["sozlesme"]) - int(fi["sozlesme"]) == int(b["toplam"]), cizerken, Save.kiralar.get(3, {}), hud.dukkan_sayisi(), hm._sayac.text, hm.tamam_isareti.visible, Dukkanlar.liste.keys(), Save.balance == _defter_beklenen(b0, f), f])
	_dokun(hm.ilce_ekran_noktasi("Geyve"))
	await get_tree().create_timer(0.3).timeout
	_log("CHECK d3_dorduncu_yok secili=%s dugme=\"%s\" kart_dugme_gorunur=%s" % [hm.secili, hm.dugme_modu, hm.kart_dugme.visible])
	_dokun(hm.ilce_ekran_noktasi(ilce))
	await get_tree().create_timer(0.5).timeout
	_shot("dukkan3_harita")
	await get_tree().create_timer(0.3).timeout
	var d2: Node = Dukkanlar.liste[2]
	var d3: Node = Dukkanlar.liste[3]
	await get_tree().create_timer(1.0).timeout
	# switching 1 -> 3 -> 2 -> 1 from the maps: the orders in progress keep going, nothing is paid twice
	var once := _uc_dukkan_ozet()
	_dokun(hm.dukkan_ikon_noktasi(ilce))
	await get_tree().create_timer(0.5).timeout
	var a13 := Dukkanlar.aktif
	d3._click(d3.hud.map_button)
	await get_tree().create_timer(0.5).timeout
	d3._dokun(d3.hud.harita_ekrani.dukkan_ikon_noktasi(Save.dukkan2_ilce))
	await get_tree().create_timer(0.5).timeout
	var a32 := Dukkanlar.aktif
	d2._click(d2.hud.map_button)
	await get_tree().create_timer(0.5).timeout
	d2._dokun(d2.hud.harita_ekrani.dukkan_ikon_noktasi("Adapazarı"))
	await get_tree().create_timer(0.5).timeout
	_log("CHECK d3_gecis 1->3=%d 3->2=%d 2->1=%d ilk_onde=%s ikinci_arkada=%s ucuncu_arkada=%s ucuncu_haritasi_sayac=\"%s\" once=[%s] sonra=[%s]" % [a13, a32, Dukkanlar.aktif, visible and kamera.is_current(), not d2.visible, not d3.visible, d3.hud.harita_ekrani._sayac.text, once, _uc_dukkan_ozet()])
	# all three keep working
	await get_tree().create_timer(90.0).timeout
	f = _defter_fark(d0)
	_log("CHECK d3_gelir [%s] dukkan_toplami=%d genel_gelir=%d esit=%s cift_odeme=%d bakiye=%d bakiye_defterle_uyumlu=%s defter_fark=%s" % [_uc_dukkan_ozet(), _gelir_toplam_dukkanlar(), Dukkanlar.gelir_toplam - g0, _gelir_toplam_dukkanlar() == Dukkanlar.gelir_toplam - g0, _cift_odeme_toplam(), Save.balance, Save.balance == _defter_beklenen(b0, f), f])
	# each lease's rent: the countdowns are shortened to 2, 3 and 4 s
	var k0 := int(Save.defter["kira"])
	var bek := 0
	for no in Save.kiralar:
		Save.kiralar[no]["kalan_sn"] = 1.0 + float(no)
		bek += int(Save.kiralar[no]["kira"])
	await get_tree().create_timer(6.0).timeout
	f = _defter_fark(d0)
	var kalan := {}
	for no in Save.kiralar:
		kalan[no] = roundi(float(Save.kiralar[no]["kalan_sn"]))
	_log("CHECK d3_kira kesilen=%d beklenen=%d dogru=%s borc=%d sonraki_sn=%s bakiye=%d bakiye_defterle_uyumlu=%s defter_fark=%s" % [int(Save.defter["kira"]) - k0, bek, int(Save.defter["kira"]) - k0 == bek, Save.kira_borc, kalan, Save.balance, Save.balance == _defter_beklenen(b0, f), f])
	Save.save_game()
	_finish()


## --test-dukkan3-yeniden: the same save opened again: three shops, their districts, leases, 3/3 and the ribbon.
func _test_dukkan3_yeniden_surucu() -> void:
	var b0 := Save.balance
	var d0: Dictionary = Save.defter.duplicate()
	await get_tree().create_timer(2.0).timeout
	var hm := hud.harita_ekrani
	_click(hud.map_button)
	await get_tree().create_timer(0.6).timeout
	var f := _defter_fark(d0)
	_log("CHECK d3_yeniden dukkanlar=%s calisan=%s aktif=%d sayac=%d/3 hud_sayac=\"%s\" tamam_isareti=%s kiralar=%s borc=%d acilista_kesinti_yok=%s bakiye %d -> %d bakiye_defterle_uyumlu=%s" % [hm.dukkanlar(), Dukkanlar.liste.keys(), Dukkanlar.aktif, hm.dukkan_sayisi(), hud._harita_dukkan.text, hm.tamam_isareti.visible, Save.kiralar, Save.kira_borc, int(f["sozlesme"]) == 0 and int(f["kira"]) == 0, b0, Save.balance, Save.balance == _defter_beklenen(b0, f)])
	await get_tree().create_timer(30.0).timeout
	_log("CHECK d3_yeniden_calisiyor [%s] cift_odeme=%d" % [_uc_dukkan_ozet(), _cift_odeme_toplam()])
	_finish()


## Machine state of a shop (test log).
func makine_durumu() -> Dictionary:
	var m := 0
	var e := 0
	for id in _orders:
		if not payments.has(id):
			continue
		if bool(_orders[id]["rep"].get("makine", false)):
			m += 1
		else:
			e += 1
	return {"kimlik": makine_kimlik(), "sahip": Save.has(makine_kimlik()), "gorunur": makine != null and makine.shown(), "calisir": _makine_calisir(), "alinabilir": hud.can_buy(makine_kimlik()), "makineyle_odenen": m, "elle_odenen": e}


## --test-makine3 (a 3/3 save): go to the third shop from the map, buy its machine with the Ekipman button, check
## the second shop's equipment (its own machine) is unchanged, then let both work a minute.
func _test_makine3_surucu() -> void:
	await get_tree().create_timer(1.2).timeout
	while not (Dukkanlar.liste.has(2) and Dukkanlar.liste.has(3)):
		await get_tree().process_frame
	var d2: Node = Dukkanlar.liste[2]
	var d3: Node = Dukkanlar.liste[3]
	var b0 := Save.balance
	var df0: Dictionary = Save.defter.duplicate()
	var d2_once: Dictionary = d2.makine_durumu()
	_log("CHECK m3_baslangic sayac=%d/3 bakiye=%d d2=%s d3=%s ekipman_d2=%s ekipman_d3=%s" % [hud.dukkan_sayisi(), b0, d2_once, d3.makine_durumu(), d2.hud.upgrade_ids, d3.hud.upgrade_ids])
	_click(hud.map_button)
	await get_tree().create_timer(0.5).timeout
	_dokun(hud.harita_ekrani.dukkan_ikon_noktasi(Save.dukkan3_ilce))
	await get_tree().create_timer(0.6).timeout
	d3._click(d3.hud.equipment_button)
	await get_tree().create_timer(0.6).timeout
	var mid: String = d3.makine_kimlik()
	var b: Button = d3.hud.equip_price_buttons[mid]
	_log("CHECK m3_kart aktif=%d kart_gorunur=%s fiyat=%s etkin=%s" % [Dukkanlar.aktif, d3.hud.equip_cards[mid].is_visible_in_tree(), b.text, not b.disabled])
	d3._click(b)
	await get_tree().create_timer(0.3).timeout
	d3._click(b)   # a double tap
	await get_tree().create_timer(0.6).timeout
	var f := _defter_fark(df0)
	_log("CHECK m3_alindi d3_sahip=%s satin_alma=%d fiyat=%d bir_kez=%s bakiye %d -> %d bakiye_defterle_uyumlu=%s d3=%s" % [Save.has(mid), f["satin_alma"], cfg.oto_makine_fiyat, int(f["satin_alma"]) == cfg.oto_makine_fiyat, b0, Save.balance, Save.balance == _defter_beklenen(b0, f), d3.makine_durumu()])
	_log("CHECK m3_d2_etkilenmedi d2_once=%s d2_simdi=%s ayni_sahiplik=%s ayni_gorunum=%s" % [d2_once, d2.makine_durumu(), d2_once["sahip"] == d2.makine_durumu()["sahip"], d2_once["gorunur"] == d2.makine_durumu()["gorunur"]])
	d3._click(d3.hud.close_button)
	await get_tree().create_timer(60.0).timeout
	f = _defter_fark(df0)
	_log("CHECK m3_calisma d2=%s d3=%s cift_odeme=%d bakiye_defterle_uyumlu=%s defter_fark=%s" % [d2.makine_durumu(), d3.makine_durumu(), _cift_odeme_toplam(), Save.balance == _defter_beklenen(b0, f), f])
	_finish()


## --test-harita: is the map button on top of everything and tappable, does a finger drag move the scene but not
## the HUD, does the button bring the camera back, and what does the Sakarya counter say.
func _test_harita_surucu() -> void:
	await get_tree().create_timer(1.0).timeout
	# 1) the safe-area rule with an iPhone 13's numbers, both unit mixes iOS can give (raw rule = the old one)
	var vp := get_viewport().get_visible_rect().size
	var scr := Vector2(1170, 2532)
	for c in [["nokta", Rect2(0, 47, 390, 763)], ["piksel", Rect2(0, 141, 1170, 2289)]]:
		var s: Rect2 = c[1]
		var k := 2337.0 / scr.y
		var ham := Vector2(s.position.y * k, (scr.y - s.end.y) * k)
		var yeni := Iso.guvenli_alan_hesapla(Vector2(1080, 2337), scr, s, 3.0)
		_log("CHECK guvenli_alan iphone13 %s ham=%s yeni=%s alt_grup_y_ham=%.0f alt_grup_y_yeni=%.0f" % [c[0], ham, yeni, 2337.0 - maxf(ham.y + 16.0, 24.0), 2337.0 - maxf(yeni.y + 16.0, 24.0)])
	# 2) nothing drawn over the map button: every visible HUD control after it whose rect touches it
	var mb := hud.map_button
	var r := mb.get_global_rect()
	var ustte: Array = []
	var gecti := false
	for n in hud.find_children("*", "Control", true, false):
		if n == mb:
			gecti = true
			continue
		var ctl := n as Control
		if gecti and ctl.is_visible_in_tree() and ctl.get_global_rect().intersects(r) and not mb.is_ancestor_of(ctl) and not hud.harita_sayac.is_ancestor_of(ctl) and ctl != hud.harita_sayac:
			ustte.append(str(ctl.get_path()).get_file())
	_log("CHECK harita_dugmesi gorunur=%s rect=%s ustunde=%s sayac=\"%s\" sayac_rect=%s dukkan=%d" % [mb.is_visible_in_tree(), r, ustte, hud._harita_dukkan.text, hud.harita_sayac.get_global_rect(), hud.dukkan_sayisi()])
	_shot("harita_acilis")
	# 3) drag the scene with a finger (real touch events through the normal input path)
	var cam0 := kamera.position
	var ust0: Vector2 = hud._ust.position
	var mb0 := mb.get_global_rect().position
	var at := Vector2(560, 1500)
	var hareket := Vector2(-420, -620)
	for i in 30:
		var d := InputEventScreenDrag.new()
		d.index = 0
		d.relative = hareket / 30.0
		at += d.relative
		d.position = at
		Input.parse_input_event(d)
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	var cam1 := kamera.position
	_log("CHECK harita_kaydirma kamera %s -> %s oynadi=%s hud_ust_sabit=%s harita_dugmesi_sabit=%s" % [cam0, cam1, cam0.distance_to(cam1) > 100.0, hud._ust.position == ust0, mb.get_global_rect().position == mb0])
	# 4) tap the map button: the district map opens over the scene
	var hm := hud.harita_ekrani
	var bakiye0 := Save.balance
	_click(mb)
	await get_tree().create_timer(0.5).timeout
	_log("CHECK ilce_haritasi acik=%s ust=\"%s %s\" ev_adapazari=true ilk_dukkan_ikonu=%s dukkan=%d ilce_sayisi=%d" % [hm.visible, hm._baslik.text, hm._sayac.text, Save.has(Save.SHOP), hm.dukkan_sayisi(), hm.ilceler().size()])
	_shot("ilce_haritasi")
	# a drag on the open map must not move the scene behind it
	for i in 10:
		var d2 := InputEventScreenDrag.new()
		d2.relative = Vector2(30, 30)
		d2.position = Vector2(540, 1200) + d2.relative * i
		Input.parse_input_event(d2)
		await get_tree().process_frame
	_log("CHECK ilce_haritasi_arkasi_sabit kamera=%s ayni=%s" % [kamera.position, kamera.position == cam1])
	# 5) tap a cheap district, a central one and Sapanca; check the card and that no money moves
	for ad in ["Taraklı", "Adapazarı", "Serdivan", "Sapanca"]:
		var p := hm.ilce_ekran_noktasi(ad)
		for pressed in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = pressed
			ev.position = p
			ev.global_position = p
			get_viewport().push_input(ev, true)
		await get_tree().create_timer(0.5).timeout
		var b := hm.ilce_bilgi(ad)
		var dolu := 0
		for y in hm._kart_yildizlar:
			if (y as TextureRect).modulate == Color.WHITE:
				dolu += 1
		_log("CHECK ilce_karti dokunulan=%s secili=%s kart=%s ad=\"%s\" fiyat=\"%s\" (%d) talep_yildiz=%d/5 bakiye=%d degismedi=%s" % [ad, hm.secili, hm.kart.visible, hm._kart_ad.text, hm._kart_fiyat.text, b[0], dolu, Save.balance, Save.balance == bakiye0])
	_shot("ilce_sapanca")
	await get_tree().create_timer(0.3).timeout   # the shot is taken after the frame is drawn
	# 6) × closes it: same neighbourhood, same camera position
	_click(hm.kapat_dugmesi)
	await get_tree().create_timer(0.5).timeout
	_log("CHECK ilce_haritasi_kapandi acik=%s kamera=%s acilistaki=%s ayni=%s sahne=%s itibar_rozeti_ayri=true" % [hm.visible, kamera.position, cam1, kamera.position == cam1, "ilk_dukkan" if shop else "kaldirim"])
	_shot("ilce_kapandi")


## The visible area must stay inside the drawn map: how far it went outside (0 = never).
func _harita_disari() -> float:
	var half := get_viewport().get_visible_rect().size * 0.5
	var c := kamera.get_screen_center_position()
	return maxf(maxf(kamera.limit_left - (c.x - half.x), (c.x + half.x) - kamera.limit_right), maxf(kamera.limit_top - (c.y - half.y), (c.y + half.y) - kamera.limit_bottom))


## Test only: a recorded drag around the map and back, with real touch events through the normal input path.
func _surukle_surucu() -> void:
	if _surukle_t < 0.0:
		_surukle_t = 0.0
	_surukle_t += get_process_delta_time()
	_surukle_max_disari = maxf(_surukle_max_disari, _harita_disari())
	# [start time, end time, finger start, finger move] in viewport units; the finger starts on open ground
	var plan := [[1.5, 3.0, Vector2(560, 1500), Vector2(420, 520)], [3.6, 5.6, Vector2(560, 1500), Vector2(-900, -1000)], [6.2, 7.2, Vector2(560, 1500), Vector2(250, 300)]]
	for i in plan.size():
		var p: Array = plan[i]
		if _surukle_t >= float(p[0]) and _surukle_t <= float(p[1]):
			# the share of the move that falls in this frame (frame-rate independent)
			var k := get_process_delta_time() / (float(p[1]) - float(p[0]))
			var d := InputEventScreenDrag.new()
			d.index = 0
			d.relative = (p[3] as Vector2) * k
			d.position = (p[2] as Vector2) + (p[3] as Vector2) * ((_surukle_t - float(p[0])) / (float(p[1]) - float(p[0])))
			Input.parse_input_event(d)
			if _surukle_adim != i + 1:
				_surukle_adim = i + 1
				_log("surukle: adim %d basladi kamera=%s" % [i + 1, kamera.position])
		elif _surukle_t > float(p[1]) and _surukle_adim == i + 1:
			_surukle_adim = i + 11
			_log("surukle: adim %d bitti kamera=%s ekran_merkezi=%s disari=%.1f" % [i + 1, kamera.position, kamera.get_screen_center_position(), _harita_disari()])
			_shot("surukle_adim_%d" % (i + 1))
	if _surukle_t >= 8.0 and _surukle_adim < 100:
		_surukle_adim = 100
		_kamerayi_eve_dondur()
	if _surukle_t >= 9.4 and _surukle_adim == 100:
		_surukle_adim = 101
		_shot("surukle_eve_donus")
		_log("CHECK harita_surukleme en_cok_disari=%.1f eve_donus=%s kamera=%s ev=%s hud_ust=%s" % [_surukle_max_disari, kamera.position.distance_to(_kamera_sinirla(_cam_home)) < 2.0, kamera.position, _cam_home, hud._ust.position])


static var _sakin: ShaderMaterial


func _sakin_malzeme() -> ShaderMaterial:
	if _sakin == null:
		_sakin = ShaderMaterial.new()
		_sakin.shader = preload("res://shaders/sakin_cevre.gdshader")
	return _sakin


func _sprite_from(src: Dictionary, dir: String, file: String, z := 0) -> Sprite2D:
	var info: Dictionary = src["parcalar"][file]
	var s := Sprite2D.new()
	s.texture = load(dir + file)
	s.centered = false
	var pos := _v(info["konum"])
	if info.has("sira_y"):
		var sy := float(info["sira_y"])
		s.position = Vector2(pos.x, sy)
		s.offset = Vector2(0, pos.y - sy)
	else:
		s.position = pos
		s.z_index = z
	return s


func _helper_unlocked() -> bool:
	var by_orders := cfg.yardimci_siparis_esigi > 0 and Save.orders_done >= cfg.yardimci_siparis_esigi
	return Save.has(Save.PRESSURE_HOSE) and (Save.reputation_85_reached or by_orders)


func _helper_lock_map() -> Dictionary:
	if _helper_unlocked() or Save.has(Save.HELPER):
		return {}
	if cfg.yardimci_siparis_esigi > 0:
		return {Save.HELPER: tr("EKIPMAN_YARDIMCI_KILIT_SIPARIS") % [int(cfg.reputation_high_threshold), cfg.yardimci_siparis_esigi]}
	return {Save.HELPER: tr("EKIPMAN_YARDIMCI_KILIT") % int(cfg.reputation_high_threshold)}


func _update_helper_lock() -> void:
	hud.yardimci_kosul = {"hortum": Save.has(Save.PRESSURE_HOSE), "itibar": int(cfg.reputation_high_threshold), "itibar_tamam": Save.reputation_85_reached,
		"siparis": Save.orders_done, "siparis_esigi": cfg.yardimci_siparis_esigi}
	hud.locked_rows = _helper_lock_map()
	hud.hidden_rows = _shop_hidden_map()
	hud.refresh()


## The helper's opening condition: reputation at or above the high threshold once (saved, kept for good).
func _check_reputation_milestone() -> void:
	var r := Reputation.average(Save.recent_scores, cfg.reputation_window)
	if Save.reputation_85_reached or r < cfg.reputation_high_threshold:
		return
	Save.mark_reputation_reached()
	_event("milestone reputation %.2f reached %d (saved); helper unlocked=%s" % [r, int(cfg.reputation_high_threshold), _helper_unlocked()])
	if hud:
		_update_helper_lock()


func _apply_stage2(animate: bool) -> void:
	var on := Save.has(Save.HELPER)
	for n in _corner_nodes:
		n.visible = on
	helper.visible = on
	for n in _hidden_by_corner:
		n.visible = not on
	if animate and on and _corner_nodes.size() >= 2:
		for n in [_corner_nodes[1], helper]:
			(n as Node2D).scale = Vector2(1, 0.2)
			(n as Node2D).create_tween().tween_property(n, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_corner_nodes[0].modulate.a = 0.0
		_corner_nodes[0].create_tween().tween_property(_corner_nodes[0], "modulate:a", 1.0, 0.5)


func _sprite2(file: String, z := 0) -> Sprite2D:
	var info: Dictionary = layout2["parcalar"][file]
	var s := Sprite2D.new()
	s.texture = load(DIR2 + file)
	s.centered = false
	var pos := _v(info["konum"])
	if info.has("sira_y"):
		var sy := float(info["sira_y"])
		s.position = Vector2(pos.x, sy)
		s.offset = Vector2(0, pos.y - sy)
	else:
		s.position = pos
		s.z_index = z
	return s


# ---------------------------------------------------------------- upgrade
func _on_upgrade_pressed(id: String) -> void:
	if id.begins_with("urun_"):
		if Market.on_sale(id) and Save.try_buy(id, Market.price(id, cfg)):
			_log("market_bought %s price=%d balance=%d (button) — used from the next order" % [id, Market.price(id, cfg), Save.balance])
			if job == "idle":
				_set_pose(_tool_pose("idle"), w_left)
			hud.refresh()
		return
	if id == Save.HELPER:
		if not _helper_unlocked() or not Save.try_buy(id, cfg.drying_helper_price):
			return
		Save.set_stage(2)
		hud.gelir_siparis = cfg.payout(shop, true)
		_log("upgrade_bought %s price=%d balance=%d (button) stage=%d — Aşama 2 · Mahalle Noktası" % [id, cfg.drying_helper_price, Save.balance, Save.stage])
		_apply_stage2(true)
		hud.show_order_result(tr("ASAMA2_BASLIK"), tr("ASAMA2_ALT"), [tr("ASAMA2_SEBEP")])
		_update_helper_lock()
		return
	if id == makine_kimlik():
		if not makine_sahnesi or Save.has(id) or not Save.has(Save.HELPER) or not Save.try_buy(id, cfg.oto_makine_fiyat):
			return
		_log("upgrade_bought %s price=%d balance=%d (button) — Oto Yıkama Makinesi, wash bay 1" % [id, cfg.oto_makine_fiyat, Save.balance])
		if job in ["idle", "away"] and not w_moving:
			makine.pop_in()
			_event("makine_gorundu gantry=%.2f" % makine.gy)
		else:
			_makine_bekliyor = true
			_event("makine_bekliyor: el yıkaması (%s) bitince görünecek" % job)
		hud.refresh()
		return
	if id == Save.SHOP:
		if shop or not Save.has(Save.HELPER) or Save.has(Save.SHOP):
			return
		hud.sozlesme_ac(1, "Adapazarı", _imza_ilk)
		return
	if id == "_ilk_dukkan_imzalandi":
		_moving_to_shop = true
		next_arrival = -1.0
		_pending_early = {}
		_log("upgrade_bought ilk_dukkan (sozlesme) toplam=%d balance=%d stage=%d — finishing %d car(s) on the street, then İlk Dükkân" % [cfg.sozlesme("Adapazarı")["toplam"], Save.balance, Save.stage, all_cars.size()])
		hud.show_order_result(tr("ASAMA3_BASLIK"), tr("ASAMA3_SOKAK"), [])
		hud.refresh()
		return
	if id != Save.PRESSURE_HOSE or not Save.try_buy(id, cfg.pressure_hose_price):
		return
	_bought_at = game_time
	_log("upgrade_bought %s price=%d balance=%d (button)" % [id, cfg.pressure_hose_price, Save.balance])
	_apply_equipment(true)
	_update_helper_lock()
	hud.refresh()


# ---------------------------------------------------------------- driving
func _spawn(p: Vector2, facing: String) -> IsoCar:
	var e := IsoCar.arrival(cfg, _next_id)
	var parts := e.split(":")
	var c := IsoCar.new()
	c.auto_face = false
	c.world_pos = p
	world.add_child(c)
	c.setup(cfg, _next_id, parts[0], parts[1] if parts.size() > 1 else "", facing)
	c.turned.connect(_on_turned)
	if hava == "yagmur":
		c.camur_ekle()
	_next_id += 1
	all_cars.append(c)
	_log("spawn car=%d model=%s color=%s at %s facing %s" % [c.car_id, c.model, c.color, p, facing])
	return c


func _drive(c: IsoCar, segs: Array, done: Callable) -> void:
	c.moving = true
	var tw := create_tween()
	var prev := c.world_pos
	for s in segs:
		var to: Vector2 = s["to"]
		tw.tween_callback(func():
			c.face(s["face"], bool(s.get("blend", false)))
			if s.has("state"):
				c.state = s["state"]
			if s.has("event"):
				_event("%s car=%d" % [s["event"], c.car_id]))
		tw.tween_property(c, "world_pos", to, maxf(prev.distance_to(to) / float(s["speed"]), 0.05)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		prev = to
	tw.tween_callback(func():
		c.moving = false
		if done.is_valid():
			done.call())


func _on_turned(c: IsoCar, yon: String) -> void:
	_turns += 1
	var ok := c.layers_aligned()
	if not ok:
		_misaligned += 1
	if _test_arac:
		var t: Array = _arac_turns.get(c.car_id, [])
		t.append("%s%s" % [yon, "" if ok else "!"])
		_arac_turns[c.car_id] = t
	_log("turn car=%d %s -> %s layers_aligned=%s" % [c.car_id, c.model, yon, ok])


# ---------------------------------------------------------------- checks
func _checks() -> void:
	var in_mouth := 0
	for c in all_cars:
		if _mouth.has_point(c.world_pos):
			in_mouth += 1
	_mouth_max = maxi(_mouth_max, in_mouth)
	# the worker must be outside every car's footprint and out of the exit path while a car moves
	for c in all_cars:
		var h := c.half_extents()
		if absf(w_pos.x - c.world_pos.x) < h.x + 0.15 and absf(w_pos.y - c.world_pos.y) < h.y + 0.15:
			if not _overlap_pairs.has("w%d" % c.car_id):
				_overlap_pairs["w%d" % c.car_id] = true
				_overlaps += 1
				_log("WORKER INSIDE car=%d at %s" % [c.car_id, w_pos])
		if helper.visible and absf(helper.pos.x - c.world_pos.x) < h.x + 0.15 and absf(helper.pos.y - c.world_pos.y) < h.y + 0.15:
			if not _overlap_pairs.has("h%d" % c.car_id):
				_overlap_pairs["h%d" % c.car_id] = true
				_overlaps += 1
				_log("HELPER INSIDE car=%d at %s" % [c.car_id, helper.pos])
	var waiting_n := 0
	for c in all_cars:
		if c.state in ["arriving", "waiting"]:
			waiting_n += 1
	_waiting_max = maxi(_waiting_max, waiting_n)
	for i in all_cars.size():
		for j in range(i + 1, all_cars.size()):
			var a := all_cars[i]
			var b := all_cars[j]
			var ah := a.half_extents()
			var bh := b.half_extents()
			if absf(a.world_pos.x - b.world_pos.x) < ah.x + bh.x - 0.1 and absf(a.world_pos.y - b.world_pos.y) < ah.y + bh.y - 0.1:
				var key := "%d-%d" % [a.car_id, b.car_id]
				if not _overlap_pairs.has(key):
					_overlap_pairs[key] = true
					_overlaps += 1
					_log("OVERLAP %s" % key)


func _event(msg: String) -> void:
	_log(msg)


func _log(msg: String) -> void:
	print("[KM] t=%6.2f %s%s" % [game_time, "[D%d %s] " % [dukkan_no, Dukkanlar.ilce(dukkan_no)] if dukkan_no >= 2 else "", msg])


# ---------------------------------------------------------------- test driver
func _car(id: int) -> IsoCar:
	for c in all_cars:
		if c.car_id == id:
			return c
	return null


func _market_clicks(ids: Array) -> void:
	var getters: Array = [func(): return hud.market_button]
	for id in ids:
		getters.append(func(): return hud.market_price_buttons[id])
	getters.append(func(): return hud.market_button)
	var tt := game_time
	for g in getters:
		tt += 0.9
		_clicks.append([tt, g])


func _test_driver() -> void:
	if _test_dukkan:
		_test_dukkan_driver()
		return
	if _test_gorev != "":
		_test_gorev_driver()
		return
	if _test_menuler:
		_test_menuler_driver()
		return
	if _test_kart:
		_test_kart_driver()
		return
	if _test_makine:
		_test_makine_driver()
		return
	if _test_yagmur != "":
		_test_yagmur_driver()
		return
	if _arac_vitrini:
		_arac_vitrini_driver()
		return
	if _test_arac:
		_test_arac_driver()
		return
	if _test_ekonomi:
		_test_ekonomi_driver()
		return
	if _test_magaza != "":
		_test_magaza_driver()
		return
	if _kare_iki_is:
		# one frame: the helper drying on the near side of the corner car while the pocket car is foamed
		if helper_job == "dry" and job == "foam" and job_t > job_dur * 0.35 and corner_car and helper.pos.y > corner_car.world_pos.y + corner_car.half_extents().y:
			if not _shots.has("iki_is_ayni_anda"):
				await _shot("iki_is_ayni_anda")
				_finish()
		return
	if _test_asama2:
		_test_asama2_driver()
		return
	if _test_itibar != "":
		_test_itibar_driver()
		return
	if _test_market:
		_test_market_driver()
		return
	var c1 := _car(1)
	if pocket_car and pocket_car.car_id == 1:
		if job == "foam" and job_t > job_dur * 0.25:
			_shot("1_kopuk_birikiyor_a")
		if job == "foam" and job_t > job_dur * 0.6:
			_shot("1_kopuk_birikiyor_b")
		if job == "foam" and w_pos.x < 3.3 and w_pos.y < -1.5:
			_shot("2_calisan_arabanin_arkasinda")
		if job == "rinse" and job_t > job_dur * 0.5:
			_shot("3_durulama")
		if job == "dry" and job_t > job_dur * 0.5:
			_shot("4_bezle_kurulama")
		if job == "rinse" and w_pos.x < 3.3 and w_pos.y < -2.0:
			_shot("3b_hortum_karsi_tarafta")
	if c1 and c1.state == "reversing" and c1.yon == IN_POCKET and c1.world_pos.y > -0.8:
		_shot("5_geri_manevra")
	if c1 == null and payments.size() == 1 and next_arrival > 0.0 and game_time > _empty_since + 2.0:
		_shot("6_sokak_bos")
	if pocket_car and pocket_car.car_id == 2 and job == "foam" and job_t > job_dur * 0.4:
		_shot("7_ikinci_musteri")
	if pocket_car and pocket_car.car_id == 2 and job == "rinse" and job_t > job_dur * 0.4:
		_shot("8_basincli_durulama")
	if not _clicks.is_empty():
		if game_time >= float(_clicks[0][0]):
			var getter: Callable = _clicks.pop_front()[1]
			_click(getter.call())
	elif _bought_at < 0.0 and Save.balance >= cfg.pressure_hose_price and not Save.has(Save.PRESSURE_HOSE) and not hud.panel_open():
		var tt := game_time
		for g in [func(): return hud.equipment_button, func(): return hud.equip_price_buttons[Save.PRESSURE_HOSE], func(): return hud.equipment_button]:
			tt += 0.9
			_clicks.append([tt, g])
	if payments.size() >= 2 and _car(2) == null:
		_finish()


var _market_step := 0


func _test_market_driver() -> void:
	if hud.market_open() and not Save.has(Market.SAMPUAN):
		_shot("1_market")
	if hud.result_visible() and payments.size() >= 2:
		_shot("2_siparis_sonucu_%d" % payments.size())
	if not _clicks.is_empty():
		if game_time >= float(_clicks[0][0]):
			var getter: Callable = _clicks.pop_front()[1]
			_click(getter.call())
		return
	if job != "idle" and job != "foam":
		pass
	if _market_step == 0 and payments.size() >= 1 and Save.balance >= Market.price(Market.SAMPUAN, cfg) + Market.price(Market.SUNGER, cfg):
		_market_step = 1
		_market_clicks([Market.SAMPUAN, Market.SUNGER])
	elif _market_step == 1 and payments.size() >= 2 and Save.balance >= Market.price(Market.JANT, cfg) + Market.price(Market.BEZ, cfg):
		_market_step = 2
		_market_clicks([Market.JANT, Market.BEZ])
	if payments.size() >= 3 and _car(3) == null and not hud.result_visible():
		_finish()


## Two flows for İtibar: "standart" never buys anything, "kaliteli" buys the four Market products
## after the first and second orders. Both open the Geliştir menu before the first review and after 5 orders.
func _test_itibar_driver() -> void:
	var goal := 6 if _test_itibar == "standart" else 7
	if _want_shot != "":
		_shot(_want_shot)
		_want_shot = ""
	if not _clicks.is_empty():
		if game_time >= float(_clicks[0][0]):
			var getter: Callable = _clicks.pop_front()[1]
			_click(getter.call())
		return
	if _itibar_step == 0 and game_time > 2.0:
		_itibar_step = 1
		_menu_peek("0_itibar_henuz_yok")
	elif _test_itibar == "kaliteli" and _itibar_step == 1 and payments.size() >= 1 and Save.balance >= Market.price(Market.SAMPUAN, cfg) + Market.price(Market.SUNGER, cfg):
		_itibar_step = 2
		_market_clicks([Market.SAMPUAN, Market.SUNGER])
	elif _test_itibar == "kaliteli" and _itibar_step == 2 and payments.size() >= 2 and Save.balance >= Market.price(Market.JANT, cfg) + Market.price(Market.BEZ, cfg):
		_itibar_step = 3
		_market_clicks([Market.JANT, Market.BEZ])
	elif _itibar_step < 10 and payments.size() >= 5 and not hud.result_visible():
		_itibar_step = 10
		_menu_peek("1_itibar_menu_%s" % _test_itibar)
	# done once the customer planned after the last order has actually arrived
	if payments.size() >= goal and _gaps.size() >= goal:
		_finish()


func _menu_peek(shot_name: String) -> void:
	_want_shot = shot_name
	# the reputation badge is in the scene: the frame shows it without opening anything


func _reputation_table() -> void:
	var cases := [[], [70], [70, 80], [70, 80, 95], [70, 80, 95, 95], [70, 80, 95, 95, 95], [70, 80, 95, 95, 95, 95],
		[60, 65, 70], [70, 69], [95, 95, 95, 95, 95, 40], [40, 95, 95, 95, 95, 95]]
	for s in cases:
		var r := Reputation.average(s, cfg.reputation_window)
		_log("CHECK scores=%s -> itibar=%.2f band=%s range=%s" % [s, r, Reputation.band(r, cfg), Reputation.gap_range(r, cfg)])


## Aşama 2 play-through on a fresh save, buying with the real buttons:
## şampuan after order 1, jant temizleyici after order 2, basınçlı hortum after order 3, then the helper
## once it is open and an early customer has been seen waiting during a wash. Stops after three orders dried at the corner with both workers busy at once.
func _test_asama2_driver() -> void:
	if waiting_car != null and waiting_car.state == "waiting" and pocket_car != null and not _early.is_empty() and job in ["rinse", "dry", "away"]:
		_shot("1_musteri_yikama_sirasinda_bekliyor")
	if hud._panel.visible and hud._equip_box.visible and hud.can_buy(Save.HELPER):
		_shot("2_kurulama_yardimcisi_acik")
	if helper_job == "dry" and helper_t > helper_dur * 0.35 and job == "foam" and job_t > job_dur * 0.3 and waiting_car == null:
		_shot("3_iki_is_ayni_anda")
	if helper_job == "dry" and helper_t > helper_dur * 0.35 and job == "foam" and job_t > job_dur * 0.3:
		_shot("3b_iki_is_ayni_anda_genel")
	if not _clicks.is_empty():
		if game_time >= float(_clicks[0][0]):
			var getter: Callable = _clicks.pop_front()[1]
			_click(getter.call())
		return
	if hud.result_visible() and _a2_step == 3:
		return
	if _a2_step == 0 and payments.size() >= 1 and Save.balance >= Market.price(Market.SAMPUAN, cfg):
		_a2_step = 1
		_market_clicks([Market.SAMPUAN])
	elif _a2_step == 1 and payments.size() >= 2 and Save.balance >= Market.price(Market.JANT, cfg):
		_a2_step = 2
		_market_clicks([Market.JANT])
	elif _a2_step == 2 and payments.size() >= 3 and Save.balance >= cfg.pressure_hose_price:
		_a2_step = 3
		_equip_clicks(Save.PRESSURE_HOSE)
	elif _a2_step == 3 and _helper_unlocked() and not _waited_during_wash.is_empty() and Save.balance >= cfg.drying_helper_price:
		_a2_step = 4
		_equip_clicks(Save.HELPER)
	if (Save.has(Save.HELPER) and _corner_orders >= 3 and _both_busy > 3.0) or game_time > 640.0:
		_finish()


## İlk Dükkân: on the street (a stage-2 save) buy the shop with the real button once the balance allows,
## let the street's orders finish; in the shop run until three cars are dried with both bays working at once.
var _sozlesme_tik := 0.0


func _test_dukkan_driver() -> void:
	if not shop and hud.sozlesme.visible:
		if not hud.sozlesme.imzali and not hud.sozlesme.imzala_dugmesi.disabled and game_time > _sozlesme_tik:
			_sozlesme_tik = game_time + 1.0
			_click(hud.sozlesme.imzala_dugmesi)
		return
	if not shop:
		if hud._panel.visible and hud._equip_box.visible and hud.can_buy(Save.SHOP):
			_shot("1_ilk_dukkani_ac")
		if not _clicks.is_empty():
			if game_time >= float(_clicks[0][0]):
				var getter: Callable = _clicks.pop_front()[1]
				_click(getter.call())
			return
		if not Save.has(Save.SHOP) and Save.has(Save.HELPER) and Save.balance >= cfg.shop_price:
			_equip_clicks(Save.SHOP)
		if game_time > 400.0:
			_finish()
		return
	if helper_job == "dry" and helper_t > helper_dur * 0.3 and job == "foam" and job_t > job_dur * 0.35:
		_shot("2_iki_bolme_ayni_anda")
	if _corner_orders >= 3 and _both_busy > 3.0 or game_time > 400.0:
		_finish()


## Screen rect (viewport units) of the drawn pixels of a sprite: transparent margins do not count.
func _sprite_screen_rect(s: Sprite2D) -> Rect2:
	var img := s.texture.get_image()
	if img.is_compressed():
		img.decompress()
	var used := img.get_used_rect()
	if s.flip_h:
		used.position.x = img.get_width() - used.end.x
	var local := Rect2(s.get_rect().position + Vector2(used.position) * (s.get_rect().size / Vector2(img.get_size())), Vector2(used.size) * (s.get_rect().size / Vector2(img.get_size())))
	return s.get_global_transform_with_canvas() * local


## Does any always-on HUD part (money, gems, mission strip, side and bottom icons) sit over a car or a worker?
func _hud_cover_check() -> bool:
	var targets := {}
	for c in all_cars:
		if (c as IsoCar).visible:
			targets["car_%d" % c.car_id] = _sprite_screen_rect(c.clean)
	targets["worker"] = _sprite_screen_rect(w_sprite)
	var overlaps: Array = []
	var hud_rects: Dictionary = hud.fixed_rects()
	for t in targets:
		for h in hud_rects:
			var r: Rect2 = (targets[t] as Rect2).intersection(hud_rects[h])
			if r.has_area():
				overlaps.append("%s/%s %.0fx%.0f" % [t, h, r.size.x, r.size.y])
	var vis := {}
	for t in targets:
		var r: Rect2 = targets[t]
		vis[t] = "(%.0f,%.0f %.0fx%.0f)" % [r.position.x, r.position.y, r.size.x, r.size.y]
	_log("CHECK hud_kapatma ok=%s targets=%s overlaps=%s" % [overlaps.is_empty(), vis, overlaps])
	if itibar_rozeti != null:
		var rr := itibar_rozeti.get_global_rect()
		var rx := get_viewport().get_canvas_transform() * rr
		var bad: Array = []
		for t in targets:
			if (targets[t] as Rect2).intersects(rx):
				bad.append(t)
		_log("CHECK itibar_rozeti yazi=%s ekran=(%.0f,%.0f %.0fx%.0f) ortusme=%s" % [_rozet_yazi.text, rx.position.x, rx.position.y, rx.size.x, rx.size.y, bad])
	return overlaps.is_empty()


func _run_steps() -> bool:
	if _steps.is_empty():
		return false
	if game_time >= float(_steps[0][0]):
		var f: Callable = _steps.pop_front()[1]
		f.call()
	return true


## Mission reward: "ilk" takes it once with its button on a fresh save; "tekrar" opens the same save again
## and tries to take it a second time (button and direct call), which must change nothing.
func _test_gorev_driver() -> void:
	if _run_steps():
		return
	if _test_gorev == "ilk":
		if _gorev_step == 0 and not hud.mission_claim_button.disabled and not hud.result_visible():
			_gorev_step = 1
			_gorev_balance = Save.balance
			_log("CHECK gorev_hazir id=ilk_yikama orders_done=%d claim_enabled=%s balance=%d" % [Save.orders_done, not hud.mission_claim_button.disabled, Save.balance])
			_steps.append([game_time + 0.3, func(): _shot("g1_gorev_odul_hazir")])
			_steps.append([game_time + 1.0, func(): _click(hud.mission_claim_button)])
			_steps.append([game_time + 1.6, func():
				_log("CHECK gorev_alindi claimed=%s balance_change=%d gems=%d next=%s claim_enabled_now=%s" % [Save.mission_claimed("ilk_yikama"), Save.balance - _gorev_balance, Save.gems, hud._m_id, not hud.mission_claim_button.disabled])
				_shot("g2_gorev_sonraki")])
			_steps.append([game_time + 2.4, func():
				# a second tap / call in the same session
				_click(hud.mission_claim_button)
				_log("CHECK gorev_ayni_oturumda_tekrar refused=%s balance_change=%d" % [not Gorevler.claim("ilk_yikama"), Save.balance - _gorev_balance])
				_finish()])
		if game_time > 300.0:
			_finish()
		return
	# tekrar
	if _gorev_step == 0 and game_time > 1.0:
		_gorev_step = 1
		_gorev_balance = Save.balance
		_log("CHECK yeniden_acilis claimed_at_start=%s current=%s claim_enabled=%s balance=%d gems=%d" % [Save.mission_claimed("ilk_yikama"), hud._m_id, not hud.mission_claim_button.disabled, Save.balance, Save.gems])
		_steps.append([game_time + 0.4, func(): _click(hud.mission_claim_button)])
		_steps.append([game_time + 1.0, func():
			var again := Gorevler.claim("ilk_yikama")
			_log("CHECK yeniden_acilis_tekrar_alma refused=%s balance_change=%d still_claimed=%s" % [not again, Save.balance - _gorev_balance, Save.mission_claimed("ilk_yikama")])
			_shot("g3_yeniden_acilis")
			_finish()])


## Every HUD button with the real input path: basket opens Market, hammer opens Ekipman, side icons their panels.
func _test_menuler_driver() -> void:
	if _run_steps():
		return
	if _gorev_step != 0 or game_time < 1.5:
		return
	_gorev_step = 1
	_hud_cover_check()
	# lambdas copy locals, so the running time lives in an array
	var t := [game_time]
	var add := func(dt: float, f: Callable): t[0] += dt; _steps.append([t[0], f])
	var chk := func(n: String): _log("CHECK menu %s market=%s ekipman=%s yardimci=%s ayarlar=%s itibar_rozeti=%s" % [n, hud.market_open(), hud.equipment_open(), hud.helper_sheet.visible, hud.settings_sheet.visible, _rozet_yazi.text])
	add.call(0.5, func(): _click(hud.market_button))
	add.call(0.6, func(): chk.call("sepet"); _shot("m1_sepet_market"))
	add.call(0.4, func(): _click(hud.market_button))
	add.call(0.5, func(): chk.call("sepet_kapat"))
	add.call(0.4, func(): _click(hud.equipment_button))
	add.call(0.6, func(): chk.call("cekic"); _shot("m2_cekic_ekipman"))
	add.call(0.4, func(): _click(hud.market_button))
	add.call(0.5, func(): chk.call("cekic_acikken_sepet"))
	add.call(0.4, func(): _click(hud.market_button))
	add.call(0.4, func(): _click(hud.helper_button))
	add.call(0.6, func(): chk.call("yardimci"); _shot("m3_yardimci"))
	add.call(0.4, func(): _click(hud.settings_button))
	add.call(0.6, func(): chk.call("ayarlar"); _shot("m5_ayarlar"))
	add.call(0.4, func(): _click(hud.settings_button))
	add.call(0.4, func(): _click(hud.map_button))
	add.call(0.5, func(): chk.call("harita_pasif"))
	add.call(0.3, func():
		for b in [hud.market_button, hud.equipment_button, hud.settings_button, hud.helper_button, hud.map_button]:
			_log("CHECK erisim %s name=\"%s\" disabled=%s" % [b.name, b.get("accessibility_name") if "accessibility_name" in b else b.tooltip_text, b.disabled])
		_finish())


## Cards: a tap on a card buys nothing; its price buys it; then a tick; × closes Market and Ekipman.
func _test_kart_driver() -> void:
	if _run_steps():
		return
	if _gorev_step != 0 or game_time < 1.5:
		return
	_gorev_step = 1
	Save.balance = 1000   # test save only: enough for a product and the hose
	hud.refresh()
	var t := [game_time]
	var add := func(dt: float, f: Callable): t[0] += dt; _steps.append([t[0], f])
	var b0 := [0]
	add.call(0.5, func(): _click(hud.market_button))
	add.call(0.6, func(): _log("CHECK kart market_acik=%s detay_paneli=%s kapat_gorunur=%s kapat_boyut=%s" % [hud.market_open(), hud.find_child("Market_Secili", true, false) != null, hud.close_button.is_visible_in_tree(), hud.close_button.size]); b0[0] = Save.balance; _click(hud.market_cards[Market.JANT]))
	add.call(0.5, func(): _log("CHECK kart karta_dokunma alindi=%s bakiye_degisimi=%d" % [Save.has(Market.JANT), Save.balance - b0[0]]); b0[0] = Save.balance; _click(hud.market_price_buttons[Market.SAMPUAN]))
	add.call(0.6, func():
		var p: Dictionary = hud._card_parts[Market.SAMPUAN]
		_log("CHECK kart market_satin alindi=%s bakiye_degisimi=%d fiyat=%d tik=%s fiyat_dugmesi=%s kilitli_kavun_kilit=%s kavun_fiyat=%s" % [Save.has(Market.SAMPUAN), Save.balance - b0[0], Market.price(Market.SAMPUAN, cfg), (p["badge"] as Control).visible, hud.market_price_buttons[Market.SAMPUAN].visible, (hud._card_parts["urun_kavun_koku"]["lock"] as Control).visible, hud.market_price_buttons["urun_kavun_koku"].visible])
		_shot("k1_market"))
	add.call(0.5, func(): _click(hud.close_button))
	add.call(0.5, func(): _log("CHECK kart market_kapat market_acik=%s panel_acik=%s" % [hud.market_open(), hud.panel_open()]); _click(hud.equipment_button))
	add.call(0.6, func(): b0[0] = Save.balance; _log("CHECK kart ekipman_acik=%s detay_paneli=%s" % [hud.equipment_open(), hud.find_child("Ekipman_Secili", true, false) != null]); _click(hud.equip_price_buttons[Save.PRESSURE_HOSE]))
	add.call(0.6, func():
		var p: Dictionary = hud._equip_parts[Save.PRESSURE_HOSE]
		_log("CHECK kart ekipman_satin alindi=%s bakiye_degisimi=%d fiyat=%d tik=%s fiyat_dugmesi=%s yardimci_kilit_veya_kosul=%s" % [Save.has(Save.PRESSURE_HOSE), Save.balance - b0[0], hud._price(Save.PRESSURE_HOSE), (p["tick"] as Control).visible, hud.equip_price_buttons[Save.PRESSURE_HOSE].visible, (hud._equip_parts[Save.HELPER]["lock"] as Control).visible or (hud._equip_parts[Save.HELPER]["kosul"] as Control).visible])
		# test save only: reputation 85 once, so the helper card shows its price button beside the hose's tick
		Save.reputation_85_reached = true
		_update_helper_lock())
	add.call(0.4, func():
		_log("CHECK kart yardimci_acik fiyat_dugmesi=%s etkin=%s yazi=%s" % [hud.equip_price_buttons[Save.HELPER].visible, not hud.equip_price_buttons[Save.HELPER].disabled, hud.equip_price_buttons[Save.HELPER].text])
		_shot("k2_ekipman"))
	add.call(0.5, func(): _click(hud.close_button))
	add.call(0.5, func():
		_log("CHECK kart ekipman_kapat ekipman_acik=%s panel_acik=%s" % [hud.equipment_open(), hud.panel_open()])
		_finish())


## Rainy day: the same first car (same model) in dry or rainy weather. Logs how dirty its lower body is, how much of
## the mud the rinse reached, and the bonus. In the rain run the rain stops once car 1 has paid, so car 2 comes dry:
## the bonus must go to car 1 only, once.
func _test_yagmur_driver() -> void:
	var c1 := _car(1)
	if c1 != null and pocket_car == c1 and job == "foam" and not _y_kayit.has("once"):
		_y_kayit["once"] = true
		_log("CHECK yagmur_once hava=%s car=1 model=%s renk=%s camurlu=%s alt_kir_orani=%.3f" % [hava, c1.model, c1.color, c1.camurlu, c1.alt_kir_orani()])
	if c1 != null and pocket_car == c1 and job == "foam" and job_t > 1.2 and hava == "yagmur":
		_shot("y1_yagmur_durulama")
	if c1 != null and pocket_car == c1 and job == "dry" and not _y_kayit.has("durulama"):
		_y_kayit["durulama"] = true
		_log("CHECK yagmur_durulama car=1 camur_temizlenen=%.2f su_kapsami=%.2f" % [c1.camur_temizlenen(), float(_orders[1]["rep"].get("coverage", 0.0))])
	if payments.has(1) and hava == "yagmur" and not _y_kayit.has("dindi"):
		_y_kayit["dindi"] = true
		_yagmur_dur()
	if payments.has(2) and not _finished:
		var bonuslar := 0
		for id in [1, 2]:
			var rp: Dictionary = _orders[id]["rep"]
			if rp.get("camur_bonus", false):
				bonuslar += 1
			_log("CHECK yagmur_siparis car=%d model=%s camurlu=%s camur_temizlenen=%s bonus=%s memnuniyet=%s odeme_sayisi=%d" % [id, rp["model"], rp.get("camurlu", false), rp.get("camur_temizlenen", "-"), rp.get("camur_bonus", false), rp.get("satisfaction", "-"), int(payments.get(id, 0))])
		_log("CHECK yagmur_bonus_toplam=%d test=%s" % [bonuslar, _test_yagmur])
		_finish()
	if game_time > 240.0:
		_finish()


## Vehicle variety: the first six customers (run it with --hava=yagmur). Logs the arrival order, every turn with its
## layer check, the rinse's mud result per car, and whether a model or a model+colour came twice in a row.
func _test_arac_driver() -> void:
	if payments.size() >= 6 and not _finished:
		var seq: Array = []
		var same_model := 0
		var same_both := 0
		var models_first3 := {}
		for id in range(1, 7):
			var rp: Dictionary = _orders[id]["rep"]
			var e := IsoCar.arrival(cfg, id)
			seq.append("%d:%s" % [id, e])
			if id <= 3:
				models_first3[e.split(":")[0]] = true
			if id > 1:
				var a := IsoCar.arrival(cfg, id - 1).split(":")
				var b := e.split(":")
				if a[0] == b[0]:
					same_model += 1
				if a[0] == b[0] and a[1] == b[1]:
					same_both += 1
			_log("CHECK arac car=%d %s model=%s camurlu=%s camur_temizlenen=%s bonus=%s odeme_sayisi=%d donusler=%s" % [id, e, rp["model"], rp.get("camurlu", false), rp.get("camur_temizlenen", "-"), rp.get("camur_bonus", false), int(payments.get(id, 0)), _arac_turns.get(id, [])])
		_log("CHECK arac_sirasi %s ayni_model_arka_arkaya=%d ayni_model_renk_arka_arkaya=%d ilk3_farkli_model=%d donus=%d hizasiz_donus=%d hava=%s" % [seq, same_model, same_both, models_first3.size(), _turns, _misaligned, hava])
		_finish()
	if game_time > 900.0:
		_finish()


## One frame for the report: the three models parked side by side on the street (the pocket car is customer 1).
func _arac_vitrini_driver() -> void:
	if _vitrin.is_empty() and game_time > 0.4:
		# near lane, centred on screen; clean, so lamps, glass and wheels are what you see
		var xs := [0.9, 5.0, 10.1]
		var es := ["hatchback:mavi", "sehir_otomobili:mercan", "servis_araci:krem"]
		for i in 3:
			var p: PackedStringArray = str(es[i]).split(":")
			var c := IsoCar.new()
			c.auto_face = false
			c.world_pos = Vector2(xs[i], 2.75)
			world.add_child(c)
			c.setup(cfg, 900 + i, p[0], p[1], ON_STREET)
			c.dirt.visible = false
			_vitrin.append(c)
		next_arrival = 999.0
	if not _vitrin.is_empty() and game_time > 1.4 and not _shots.has("arac_vitrini"):
		var ok := true
		for c in _vitrin:
			ok = ok and (c as IsoCar).layers_aligned()
		_log("CHECK vitrin katmanlar_hizali=%s" % ok)
		await _shot("arac_vitrini")
		_finish()


## Machine (test scene): buy it from its Ekipman card, close with ×, then the next car goes through the machine
## (foam, rinse), the helper dries it in the dry bay, and the order pays once.
func _test_makine_driver() -> void:
	var mid := OtoMakine.kimlik(1)
	if _gorev_step == 0 and game_time >= 1.5:
		_gorev_step = 1
		var t := [game_time]
		var add := func(dt: float, f: Callable): t[0] += dt; _steps.append([t[0], f])
		add.call(0.5, func(): _click(hud.equipment_button))
		add.call(0.6, func():
			var b: Button = hud.equip_price_buttons[mid]
			_log("CHECK makine_kart gorunur=%s fiyat=%s etkin=%s ad=\"%s\" makine_gorunur_once=%s" % [hud.equip_cards[mid].is_visible_in_tree(), b.text, not b.disabled, tr("EKIPMAN_MAKINE_KISA"), makine.shown()])
			_makine_bakiye = Save.balance
			_click(b))
		add.call(0.6, func():
			_log("CHECK makine_satin alindi=%s bakiye_degisimi=%d fiyat=%d tik=%s fiyat_dugmesi=%s bekliyor=%s gorunur=%s is=%s" % [Save.has(mid), Save.balance - _makine_bakiye, cfg.oto_makine_fiyat, (hud._equip_parts[mid]["tick"] as Control).visible, hud.equip_price_buttons[mid].visible, _makine_bekliyor, makine.shown(), job])
			_shot("m0_ekipman_makine")
			_click(hud.close_button))
		add.call(0.5, func(): _log("CHECK makine_kapat ekipman_acik=%s" % hud.equipment_open()))
	_run_steps()
	if _makine_araci < 0 and job == "m_kopuk":
		_makine_araci = pocket_car.car_id
		_makine_bakiye = Save.balance
		_log("CHECK makine_basladi car=%d makine_gorunur=%s isci_isi=%s" % [_makine_araci, makine.shown(), job])
	if job == "m_durulama" and job_t > job_dur * 0.4:
		_shot("m1_makine_calisiyor")
	if _makine_araci > 0 and _car(_makine_araci) == null and not _finished:
		var rp: Dictionary = _orders[_makine_araci]["rep"]
		_log("CHECK makine_dongu car=%d makine=%s kopuk_s=%.1f durulama_s=%.1f su_kapsami=%.0f%% kurulayan=%s silinen_damla=%d odeme_sayisi=%d bakiye_degisimi=%d memnuniyet=%s" % [_makine_araci, rp.get("makine", false), rp.get("foam_s", -1.0), rp.get("rinse_s", -1.0), float(rp.get("coverage", 0.0)) * 100.0, rp.get("dried_by", "-"), int(rp.get("drops_wiped", 0)), int(payments.get(_makine_araci, 0)), Save.balance - _makine_bakiye, rp.get("satisfaction", "-")])
		_finish()
	if game_time > 240.0:
		_finish()


## Gem pack with the desktop test store: open it from the gem counter, buy once, check what reached the counter.
func _test_magaza_driver() -> void:
	if _run_steps():
		return
	if _gorev_step != 0 or game_time < 1.5:
		return
	_gorev_step = 1
	var before := [Save.gems]
	_log("CHECK magaza_baslangic etkin=%s canli=%s gem_button=%s fiyat=%s elmas=%d" % [Magaza.etkin(), Magaza.canli(), hud.gem_button.visible, Magaza.fiyat_metni, Save.gems])
	_steps.append([game_time + 0.5, func(): _click(hud.gem_button)])
	_steps.append([game_time + 1.1, func(): _click(hud.store_buy_button)])
	_steps.append([game_time + 1.8, func():
		var want := Magaza.ELMAS if _test_magaza in ["basarili", "tekrar"] else 0
		_log("CHECK magaza_sonuc test=%s panel=%s durum=%s mesaj=%s elmas_degisimi=%d beklenen=%d dogru=%s kayitli_islem=%d" % [_test_magaza, hud.store_sheet.visible, Magaza.durum, Magaza.son_mesaj_anahtari, Save.gems - int(before[0]), want, Save.gems - int(before[0]) == want, Save.purchases.size()])
		_shot("s_magaza_%s" % _test_magaza)
		_finish()])


## Economy check on a new save: takes every mission reward at once and buys each step as soon as it can.
func _test_ekonomi_driver() -> void:
	if dukkan_no == 1:
		_eko_sn += get_process_delta_time()   # active play time over the street and the shop scenes
	if not _ekonomi_uc.is_empty() and shop and dukkan_no == 1:
		_ekonomi_uc_adim()
	for m in Gorevler.LIST:
		if Gorevler.done(m[0]) and not Save.mission_claimed(m[0]):
			Gorevler.claim(m[0])
			_log("ekonomi: gorev %s odul=%d siparis=%d bakiye=%d" % [m[0], Gorevler.coins(m), Save.orders_done, Save.balance])
	if _ekonomi_acildi < 0 and _helper_unlocked():
		_ekonomi_acildi = Save.orders_done
		var r0 := Reputation.average(Save.recent_scores, cfg.reputation_window)
		_log("ekonomi: yardimci_acildi siparis=%d itibar=%.1f itibar_85=%s bakiye=%d" % [Save.orders_done, r0, Save.reputation_85_reached, Save.balance])
	var plan: Array = [Save.PRESSURE_HOSE, Save.HELPER, Save.SHOP] if _ekonomi_urunsuz else [Market.SAMPUAN, Market.JANT, Save.PRESSURE_HOSE, Save.HELPER, Save.SHOP]
	for id in plan:
		if Save.has(id):
			continue
		var price: int = Market.price(id, cfg) if id.begins_with("urun_") else hud._price(id)
		if Save.balance >= price and (id != Save.HELPER or _helper_unlocked()):
			_on_upgrade_pressed(id)
			if id == Save.SHOP and hud.sozlesme.visible:
				_log("ekonomi: sozlesme_karti toplam=%d bakiye=%d aktif_dakika=%.1f" % [price, Save.balance, _eko_sn / 60.0])
				hud.sozlesme._imzala()   # the İmzala tap
			if Save.has(id):
				var r := Reputation.average(Save.recent_scores, cfg.reputation_window)
				_log("ekonomi: alindi %s fiyat=%d siparis=%d bakiye=%d itibar=%.1f" % [id, price, Save.orders_done, Save.balance, r])
				if id == Save.HELPER:
					hud.gelir_siparis = cfg.payout(shop, true)
		break
	if Save.has(Save.SHOP) and not _finished and _ekonomi_uc.is_empty():
		_log("CHECK ekonomi yardimci_siparis=%s dukkan_siparis=%d bakiye=%d ilk_sozlesme_dakika=%.1f defter=%s" % [_ekonomi_yardimci, Save.orders_done, Save.balance, _eko_sn / 60.0, Save.defter])
		_finish()
	elif Save.has(Save.SHOP) and _eko_ilk < 0.0:
		_eko_ilk = _eko_sn
		_log("CHECK ekonomi ilk_dukkan_dakika=%.1f siparis=%d bakiye=%d defter=%s" % [_eko_sn / 60.0, Save.orders_done, Save.balance, Save.defter])
	elif Save.has(Save.HELPER) and _ekonomi_yardimci < 0:
		_ekonomi_yardimci = Save.orders_done
		if _ekonomi_dur:
			_log("CHECK yardimci acildi_siparis=%d alindi_siparis=%d urunsuz=%s" % [_ekonomi_acildi, _ekonomi_yardimci, _ekonomi_urunsuz])
			_finish()
	if _eko_sn > 900.0 and not cfg.kira_sozlesmesi or _eko_sn > (9000.0 if not _ekonomi_uc.is_empty() else 5400.0):
		_log("ekonomi: sure doldu dakika=%.1f dukkan=%d/3" % [_eko_sn / 60.0, hud.dukkan_sayisi()])
		_finish()
	if int(_eko_sn) % 300 == 0 and int(_eko_sn) != _ekonomi_rapor and dukkan_no == 1:
		_ekonomi_rapor = int(_eko_sn)
		_log("ekonomi: dakika=%d siparis=%d bakiye=%d dukkan=%d/3 borc=%d defter=%s" % [int(_eko_sn / 60.0), Save.orders_done, Save.balance, hud.dukkan_sayisi(), Save.kira_borc, Save.defter])


var _ekonomi_rapor := -1
## --ekonomi-uc=<district2>,<district3>: after İlk Dükkân the economy test goes on to the second and third shop.
var _ekonomi_uc := PackedStringArray()
static var _eko_sn := 0.0
static var _eko_ilk := -1.0
var _eko_d3_t := -1.0
var _eko_bitis := -1.0


## Rent that should have been taken so far: each paid collection of each lease at its monthly rent.
func _kira_toplami() -> int:
	var t := 0
	for no in Save.kira_sayim:
		t += int(Save.kira_sayim[no][0]) * int(Save.kiralar[no]["kira"])
	return t


## In İlk Dükkân: sign the next shop's contract once the balance covers it and every lease's next rent.
func _ekonomi_uc_adim() -> void:
	if Save.has(Save.DUKKAN3):
		if _eko_d3_t < 0.0 and Dukkanlar.liste.has(3):
			_eko_d3_t = _eko_sn
			var gelir := {}
			for no in Dukkanlar.liste:
				gelir[no] = Dukkanlar.liste[no].olcum["gelir"]
			_log("CHECK ekonomi_uc ilk_dukkan_dakika=%.1f dukkan3_dakika=%.1f sayac=%d/3 ilceler=%s kiralar=%s borc=%d bakiye=%d dukkan_gelir=%s defter=%s" % [_eko_ilk / 60.0, _eko_sn / 60.0, hud.dukkan_sayisi(), hud.harita_ekrani.dukkanlar(), Save.kiralar, Save.kira_borc, Save.balance, gelir, Save.defter])
		elif _eko_d3_t >= 0.0 and _eko_bitis < 0.0:
			# go on past every lease's first rent with all three shops open
			var hepsi := true
			for no in Save.kiralar:
				var k: Array = Save.kira_sayim.get(no, [0, 0])
				if int(k[0]) + int(k[1]) < 1:
					hepsi = false
			if hepsi:
				_eko_bitis = _eko_sn
				var d := Save.defter
				var bek := int(d["siparis"]) + int(d["gorev"]) - int(d["satin_alma"]) - int(d["sozlesme"]) - int(d["kira"]) - int(d["gider"])
				var gelir := {}
				for no in Dukkanlar.liste:
					gelir[no] = Dukkanlar.liste[no].olcum["gelir"]
				_log("CHECK ekonomi_kira dakika=%.1f kira_sayim=%s beklenen_kira=%d kesilen_kira=%d borc=%d bakiye=%d defterden_bakiye=%d uyumlu=%s dukkan_gelir=%s sonraki_sn=%s defter=%s" % [_eko_sn / 60.0, Save.kira_sayim, _kira_toplami(), d["kira"], Save.kira_borc, Save.balance, bek, Save.balance == bek, gelir, Save.kiralar.values().map(func(l): return roundi(float(l["kalan_sn"]))), d])
		elif _eko_bitis >= 0.0 and _eko_sn - _eko_bitis > 30.0:
			_finish()
		return
	if hud.sozlesme.visible:
		return
	var no := 2 if not Save.has(Save.DUKKAN2) else 3
	var ilce := _ekonomi_uc[mini(no - 2, _ekonomi_uc.size() - 1)]
	var b := cfg.sozlesme(ilce)
	var tampon := 0
	for k in Save.kiralar:
		tampon += int(Save.kiralar[k]["kira"])
	if Save.balance < int(b["toplam"]) + tampon:
		return
	_dukkan2_satin_al(ilce)
	if hud.sozlesme.visible:
		var once := Save.balance
		hud.sozlesme._imzala()
		_log("CHECK ekonomi_dukkan%d ilce=%s toplam=%d bakiye %d -> %d aktif_dakika=%.1f sayac=%d/3" % [no, ilce, b["toplam"], once, Save.balance, _eko_sn / 60.0, hud.dukkan_sayisi()])
var _ekonomi_yardimci := -1
var _ekonomi_urunsuz := false
var _ekonomi_dur := false
var _ekonomi_acildi := -1


func _equip_clicks(id: String) -> void:
	var tt := game_time
	for g in [func(): return hud.equipment_button, func(): return hud.equip_price_buttons[id], func(): return hud.equipment_button]:
		tt += 1.0
		_clicks.append([tt, g])


func _click(ctrl: Control) -> void:
	var p := ctrl.get_global_rect().get_center()
	_log("ui_click %s at %s" % [ctrl.name, p])
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = p
		ev.global_position = p
		get_viewport().push_input(ev, true)


func _finish() -> void:
	if _finished:
		return
	_finished = true
	var once := true
	for id in payments:
		if int(payments[id]) != 1:
			once = false
	for r in report:
		_log("ORDER %s" % [r])
	_log("MARKET owned=%s" % [[Market.SAMPUAN, Market.JANT, Market.SUNGER, Market.BEZ].map(func(i): return Save.has(i))])
	_log("HOSE laid_points_max_move=%.2fpx over %d rinse frames, green_hose_visible_after_purchase=%s" % [_hose_moved_max, _hose_checks, _ground_hose[1].default_color == GREEN and Save.has(Save.PRESSURE_HOSE)])
	_log("SUMMARY scene=kaldirim orders_paid=%d paid_once_per_order=%s empty_street_gaps=%s turns=%d misaligned_turns=%d max_cars_in_mouth=%d overlaps=%d hose_owned=%s balance=%d" % [payments.size(), once, _gaps, _turns, _misaligned, _mouth_max, _overlaps, Save.has(Save.PRESSURE_HOSE), Save.balance])
	var worst := 0.0
	for i in mini(_plans.size(), _gaps.size()):
		worst = maxf(worst, absf(float(_gaps[i]) - float(_plans[i]["gap"])))
	for p in _plans:
		_log("PLAN %s" % [p])
	_log("REPUTATION scores=%s final=%.2f planned_vs_actual_max_diff=%.3fs plans=%d arrivals=%d" % [Save.recent_scores, Reputation.average(Save.recent_scores, cfg.reputation_window), worst, _plans.size(), _gaps.size()])
	for e in _early:
		_log("EARLY %s" % [e])
	if shop:
		_log("SHOP stage=%d shop_owned=%s dried_in_bay=%d both_bays_busy=%.1fs safe_waits=%d apron_waits=%d max_waiting=%d balance=%d" % [Save.stage, Save.has(Save.SHOP), _corner_orders, _both_busy, _safe_waits, _apron_waits, _waiting_max, Save.balance])
	_log("STAGE2 stage=%d helper=%s reputation_85_reached=%s corner_orders=%d both_workers_busy=%.1fs safe_waits=%d waited_during_wash=%s max_waiting=%d corner_free=%s" % [Save.stage, Save.has(Save.HELPER), Save.reputation_85_reached, _corner_orders, _both_busy, _safe_waits, _waited_during_wash, _waiting_max, corner_car == null])
	_shot("son")
	await get_tree().create_timer(0.4, true, false, true).timeout
	get_tree().quit()


func _shot(name: String) -> void:
	if _shots_dir == "" or _shots.has(name) or DisplayServer.get_name() == "headless":
		return
	_shots[name] = true
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_shots_dir.path_join(name + ".png"))
	_log("shot %s" % name)


func _parse_args() -> void:
	if dukkan_no >= 2:
		# the second shop takes no test flags (the tests drive it from the first shop); screenshots only
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shots="):
				_shots_dir = a.substr(8)
			elif a.begins_with("--ekonomi="):
				cfg = load("res://config/%s.tres" % a.substr(10))
		return
	for a in OS.get_cmdline_user_args():
		if a == "--test-dukkan":
			_test = true
			_test_dukkan = true
		elif a == "--kare-iki-is":
			_test = true
			_kare_iki_is = true
		elif a == "--test-asama2":
			_test = true
			_test_asama2 = true
		elif a.begins_with("--kurulama-suresi="):
			# test only: a longer drying time, to see a rinsed car wait while the corner is busy
			cfg = CONFIG.duplicate()
			cfg.kaldirim_dry_seconds = float(a.substr(18))
		elif a.begins_with("--test-itibar="):
			_test = true
			_test_itibar = a.substr(14)
		elif a == "--check-reputation":
			_check_rep = true
		elif a.begins_with("--test-gorev="):
			# ilk: take the first mission's reward with its button · tekrar: same save again, the reward must stay taken
			_test = true
			_test_gorev = a.substr(13)
		elif a.begins_with("--magaza-test="):
			_test = true
			_test_magaza = a.substr(14)
		elif a.begins_with("--ekonomi="):
			# a trial economy: res://config/<name>.tres instead of the game's own settings
			cfg = load("res://config/%s.tres" % a.substr(10))
		elif a == "--ekonomi-urunsuz":
			_ekonomi_urunsuz = true
		elif a == "--ekonomi-yardimci-dur":
			_ekonomi_dur = true
		elif a.begins_with("--ekonomi-uc="):
			_ekonomi_uc = a.substr(13).split(",")
		elif a == "--test-ekonomi":
			_test = true
			_test_ekonomi = true
		elif a.begins_with("--hava="):
			hava = a.substr(7)
		elif a.begins_with("--test-yagmur="):
			_test = true
			_test_yagmur = a.substr(14)
			hava = _test_yagmur
		elif a.begins_with("--hava-ikonu="):
			_hava_ikonu_yol = a.substr(13)
		elif a == "--test-arac":
			_test = true
			_test_arac = true
		elif a == "--arac-vitrini":
			_test = true
			_arac_vitrini = true
		elif a == "--test-makine":
			_test = true
			_test_makine = true
		elif a.begins_with("--makine-resmi="):
			_makine_resmi = a.substr(15)
		elif a == "--test-kart":
			_test = true
			_test_kart = true
		elif a == "--test-menuler":
			_test = true
			_test_menuler = true
		elif a == "--test-market":
			_test = true
			_test_market = true
		elif a == "--test-asama1":
			_test = true
		elif a == "--test-harita":
			_test_harita = true
		elif a.begins_with("--test-dukkan2="):
			_test_dukkan2 = a.substr(15)
		elif a == "--test-dukkan2-yeniden":
			_test_dukkan2_yeniden = true
		elif a.begins_with("--test-sozlesme="):
			_test_sozlesme = a.substr(16)
		elif a == "--test-sozlesme-yeniden":
			_test_sozlesme_yeniden = true
		elif a == "--olc-ay":
			_olc_ay = true
		elif a.begins_with("--test-dukkan3="):
			_test_dukkan3 = a.substr(15)
		elif a == "--test-dukkan3-yeniden":
			_test_dukkan3_yeniden = true
		elif a == "--test-makine3":
			_test_makine3 = true
		elif a.begins_with("--shots="):
			_shots_dir = a.substr(8)
			DirAccess.make_dir_recursive_absolute(_shots_dir)
		elif a.begins_with("--quit-after-seconds="):
			_quit_after = float(a.substr(21))
		elif a.begins_with("--speed="):
			Engine.time_scale = float(a.substr(8))
