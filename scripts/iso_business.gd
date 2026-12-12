extends Node2D
## IDLE BUSINESS LOOP in the approved diagonal 2D scene — the player never washes by hand:
##   arrivals -> queue along +x -> turn into a free bay (+y) -> foam + rinse -> wait in the bay
##   for the shared dryer -> exit lane (+x) under the dryer arch -> pays ONCE as it leaves.
## Cars only ever drive down the screen; every move reserves its target first, so cars never overlap.
## Arrival order of the vehicle models: IsoCar.arrival (first vehicle_order[0], then mixed when vehicle_mix is on).
## Scene art: iso_scene.gd. Interface: iso_hud.gd. Car layers: iso_car.gd.
##
## Test flags (after `--`): --test-models --shots=C:/dir --quit-after-seconds=N --save=user://x.cfg --reset
##                          --test-business (buys upgrades with the real buttons)  --speed=N

const CONFIG: WashConfig = preload("res://config/wash_config.tres")
const HUD := preload("res://scripts/iso_hud.gd")
const SCENE := preload("res://scripts/iso_scene.gd")

# lanes in world metres (same points as assets/izometrik/sahne/yerlesim.json -> noktalar)
const QY := 1.2                 # queue lane centre
const EY := 11.6                # exit lane centre
const QUEUE_FRONT_X := -1.4
const QUEUE_GAP := 3.95
const SPAWN_X := -18.0
const BAY_XS := [4.8, 9.6]
const BAY_Y := 6.5
const DRYER_X := 11.3
const EXIT_X := 22.0
const ARCH_CLEAR_HEIGHT := 2.45  # underside of the dryer arch's beam
const ARCH_CLEAR_WIDTH := 2.55   # between its posts


class Bay:
	var idx := 0
	var origin := Vector2.ZERO
	var unlocked := false
	var car: IsoCar = null
	var leaver: IsoCar = null
	var state := "locked"   # locked | free | incoming | washing | done | clearing
	var phase := ""
	var t := 0.0
	var foam := 5.0
	var rinse := 6.0
	var hose := false

	func progress(pause: float) -> float:
		var total := foam + pause + rinse
		if state != "washing":
			return 1.0 if state == "done" else 0.0
		return clampf((t if phase == "foam" else foam + pause + t) / total, 0.0, 1.0)


var cfg: WashConfig = CONFIG
var game_time := 0.0
var bays: Array[Bay] = []
var entry: Array[IsoCar] = []
var dry_queue: Array[IsoCar] = []     # washed cars waiting (in their bay) for the dryer, FIFO
var dryer: IsoCar = null
var dryer_leaver: IsoCar = null
var dryer_state := "free"             # free | incoming | drying | clearing
var dry_t := 0.0
var dry_dur := 6.0
var all_cars: Array[IsoCar] = []
var exits: Array[float] = []
var payments := {}
var turned_away := 0
var hud: HUD
var scene: SCENE

var _next_id := 1
var _arrival_t := 0.0
var _overlaps := 0
var _overlap_pairs := {}
var _turns := 0
var _misaligned := 0
var _models_seen := {}
# test driver
var _test := false
var _test_models := false
var _test_step := "hose"
var _shots_dir := ""
var _shots := {}
var _quit_after_seconds := 0.0
var _finished := false
var _bought_at := {}
var _mud := {}       # car id -> {"mid": rear-wheel dirt left at mid rinse, "front": ..., "end": max dirt after rinse}
var _arch := {}      # car id -> {"h":, "w":, "fits":}


func _ready() -> void:
	Iso.origin = Vector2(700.0, 600.0)
	_parse_args()
	scene = SCENE.new()
	add_child(scene)
	for i in 2:
		var b := Bay.new()
		b.idx = i + 1
		b.origin = Vector2(BAY_XS[i], BAY_Y)
		b.unlocked = i == 0 or Save.has(Save.BAY2)
		b.state = "free" if b.unlocked else "locked"
		bays.append(b)
	scene.setup(self)
	hud = HUD.new()
	hud.config = cfg
	add_child(hud)
	hud.upgrade_pressed.connect(_on_upgrade_pressed)
	_log("start balance=%d upgrades=%s vehicle_order=%s" % [Save.balance, Save.upgrades, cfg.vehicle_order])
	# the first order is already in bay 1 and starts washing; the next one waits in the queue
	var first := _spawn(bays[0].origin, "sol_asagi")
	bays[0].car = first
	_start_wash(bays[0])
	var second := _spawn(_entry_slot(0), "sag_asagi")
	entry.append(second)
	second.state = "waiting"


func _process(delta: float) -> void:
	if _finished:
		return
	game_time += delta
	_arrivals(delta)
	_dispatch_entry()
	_update_bays(delta)
	_dispatch_dryer()
	_update_dryer(delta)
	_check_overlaps()
	hud.set_stats(_cars_per_minute())
	scene.refresh()
	if _test_models:
		_track_models()
	if _test:
		_test_driver()
	if _quit_after_seconds > 0.0 and game_time >= _quit_after_seconds:
		_finish()


# ---------------------------------------------------------------- arrivals / queue
func _entry_slot(i: int) -> Vector2:
	return Vector2(QUEUE_FRONT_X - i * QUEUE_GAP, QY)


func _arrivals(delta: float) -> void:
	_arrival_t += delta
	if _arrival_t < cfg.arrival_seconds:
		return
	_arrival_t = 0.0
	if entry.size() >= cfg.max_waiting:
		turned_away += 1
		return
	var c := _spawn(Vector2(SPAWN_X, QY), "sag_asagi")
	c.state = "waiting"
	entry.append(c)
	_reflow_entry()


func _reflow_entry() -> void:
	for i in entry.size():
		var c := entry[i]
		var target := _entry_slot(i)
		if not c.has_meta("target") or c.get_meta("target") != target:
			_move(c, [target], Callable())


## A car still turning off the queue lane blocks the next dispatch (the lane is shared up to the turns).
func _turn_busy() -> bool:
	for c in all_cars:
		if c.state == "to_bay" and c.world_pos.y < QY + c.length_m:
			return true
	return false


func _dispatch_entry() -> void:
	if entry.is_empty() or entry[0].moving or _turn_busy():
		return
	for b in bays:
		if b.state != "free":
			continue
		var c: IsoCar = entry.pop_front()
		b.car = c
		b.state = "incoming"
		c.state = "to_bay"
		_move(c, [Vector2(b.origin.x, QY), b.origin], _start_wash.bind(b))
		_log("dispatch car=%d %s -> bay%d" % [c.car_id, c.model, b.idx])
		get_tree().create_timer(0.6).timeout.connect(_reflow_entry)
		return


# ---------------------------------------------------------------- bays
func _start_wash(b: Bay) -> void:
	b.state = "washing"
	b.phase = "foam"
	b.t = 0.0
	b.hose = Save.has(Save.PRESSURE_HOSE)
	b.foam = cfg.foam_seconds
	b.rinse = cfg.rinse_seconds * (cfg.pressure_hose_rinse_multiplier if b.hose else 1.0)
	b.car.state = "washing"
	b.car.spot = "bay%d" % b.idx
	b.car.face("sol_asagi")
	b.car.set_meta("wash_start", game_time)
	_log("wash_start car=%d %s bay%d rinse=%.1f" % [b.car.car_id, b.car.model, b.idx, b.rinse])


func _update_bays(delta: float) -> void:
	for b in bays:
		if b.state == "clearing" and _clear_of(b.leaver, b.origin, Vector2(1.0, 1.9)):
			b.leaver = null
			b.state = "free"
		if b.state != "washing":
			continue
		b.t += delta
		if b.phase == "foam":
			b.car.foam_progress(b.t / b.foam)
			if b.t >= b.foam + cfg.phase_pause_seconds:
				b.phase = "rinse"
				b.t = 0.0
		else:
			b.car.water_progress(b.t / b.rinse * 1.08 - 0.04)
			_mud_probe(b.car)
			if b.t >= b.rinse:
				b.car.finish_rinse()
				_mud_probe(b.car, true)
				b.state = "done"
				b.car.state = "wait_dry"
				b.car.finished_at = game_time
				dry_queue.append(b.car)
				_log("washed car=%d %s bay%d in %.1fs" % [b.car.car_id, b.car.model, b.idx, game_time - float(b.car.get_meta("wash_start"))])


func _release_bay(b: Bay) -> void:
	b.leaver = b.car
	b.car = null
	b.state = "clearing"


func _dryer_pos() -> Vector2:
	return Vector2(DRYER_X, EY)


# ---------------------------------------------------------------- dryer (washed cars wait in their bay)
func _dispatch_dryer() -> void:
	if dryer_state == "clearing" and _clear_of(dryer_leaver, _dryer_pos(), Vector2(1.9, 1.0)):
		dryer = null
		dryer_leaver = null
		dryer_state = "free"
	if dryer_state != "free" or dry_queue.is_empty() or dry_queue[0].moving:
		return
	var c: IsoCar = dry_queue.pop_front()
	dryer = c
	dryer_state = "incoming"
	c.state = "to_dryer"
	var b: Bay = bays[0] if c.spot == "bay1" else bays[1]
	_release_bay(b)
	c.spot = "to_dryer"
	_move(c, [Vector2(b.origin.x, EY), _dryer_pos()], _start_dry.bind(c))


func _start_dry(c: IsoCar) -> void:
	dryer_state = "drying"
	dry_t = 0.0
	dry_dur = cfg.dry_seconds * (cfg.fast_dryer_multiplier if Save.has(Save.FAST_DRYER) else 1.0)
	c.state = "drying"
	c.spot = "dryer"
	c.dried_wait = game_time - c.finished_at
	var fits := c.height_m < ARCH_CLEAR_HEIGHT and c.width_m < ARCH_CLEAR_WIDTH
	_arch[c.car_id] = {"model": c.model, "h": c.height_m, "w": c.width_m, "fits": fits}
	_log("dry_start car=%d %s under arch: height %.2f < %.2f, width %.2f < %.2f -> fits=%s" % [c.car_id, c.model, c.height_m, ARCH_CLEAR_HEIGHT, c.width_m, ARCH_CLEAR_WIDTH, fits])


func _update_dryer(delta: float) -> void:
	if dryer_state != "drying":
		return
	dry_t += delta
	if dry_t < dry_dur:
		return
	var c := dryer
	if not c.paid:
		c.paid = true
		Save.add_money(cfg.payout_per_car)
		payments[c.car_id] = int(payments.get(c.car_id, 0)) + 1
		_log("paid car=%d %s amount=%d balance=%d" % [c.car_id, c.model, cfg.payout_per_car, Save.balance])
	c.state = "exiting"
	c.spot = "exit"
	c.sparkle(true)
	dryer_state = "clearing"
	dryer_leaver = c
	_move(c, [Vector2(EXIT_X, EY)], func():
		exits.append(game_time)
		_log("exit car=%d %s" % [c.car_id, c.model])
		all_cars.erase(c)
		c.queue_free())


func dry_progress() -> float:
	return clampf(dry_t / dry_dur, 0.0, 1.0) if dryer_state == "drying" else 0.0


func dry_waiting() -> int:
	return dry_queue.size()


# ---------------------------------------------------------------- upgrades
func price_of(id: String) -> int:
	match id:
		Save.PRESSURE_HOSE: return cfg.pressure_hose_price
		Save.BAY2: return cfg.bay2_price
		Save.FAST_DRYER: return cfg.fast_dryer_price
	return 0


func _on_upgrade_pressed(id: String) -> void:
	if not Save.try_buy(id, price_of(id)):
		return
	_bought_at[id] = game_time
	_log("upgrade_bought %s price=%d balance=%d (button)" % [id, price_of(id), Save.balance])
	if id == Save.BAY2:
		bays[1].unlocked = true
		if bays[1].state == "locked":
			bays[1].state = "free"
	hud.refresh()


# ---------------------------------------------------------------- helpers
func _spawn(p: Vector2, facing: String) -> IsoCar:
	var entry_s := IsoCar.arrival(cfg, _next_id)
	var parts := entry_s.split(":")
	var c := IsoCar.new()
	c.world_pos = p
	scene.world.add_child(c)
	c.setup(cfg, _next_id, parts[0], parts[1] if parts.size() > 1 else "", facing)
	c.turned.connect(_on_turned)
	_next_id += 1
	all_cars.append(c)
	_models_seen[c.car_id] = c.model
	_log("spawn car=%d model=%s color=%s yon=%s" % [c.car_id, c.model, c.color, facing])
	return c


func _on_turned(c: IsoCar, yon: String) -> void:
	_turns += 1
	var ok := c.layers_aligned()
	if not ok:
		_misaligned += 1
	_log("turn car=%d %s -> %s layers_aligned=%s" % [c.car_id, c.model, yon, ok])
	if _test_models and c.car_id == 3 and yon == "sol_asagi":
		_shot("2b_servis_doner")


func _move(c: IsoCar, pts: Array, done: Callable) -> void:
	if c.has_meta("tw"):
		var old: Tween = c.get_meta("tw")
		if old and old.is_valid():
			old.kill()
	c.set_meta("target", pts[-1])
	c.moving = true
	var tw := create_tween()
	var prev := c.world_pos
	for p in pts:
		tw.tween_property(c, "world_pos", p, maxf(prev.distance_to(p) / cfg.iso_car_speed, 0.05)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		prev = p
	tw.tween_callback(func():
		c.moving = false
		if done.is_valid():
			done.call())
	c.set_meta("tw", tw)


static func _boxes_overlap(a: Vector2, ah: Vector2, b: Vector2, bh: Vector2, margin: float) -> bool:
	return absf(a.x - b.x) < ah.x + bh.x - margin and absf(a.y - b.y) < ah.y + bh.y - margin


## True once car c no longer overlaps a car of half extents `slot_half` parked at p (or c is gone).
func _clear_of(c: IsoCar, p: Vector2, slot_half: Vector2) -> bool:
	if c == null or not is_instance_valid(c):
		return true
	return not _boxes_overlap(c.world_pos, c.half_extents(), p, slot_half, -0.3)


func _cars_per_minute() -> float:
	var n := 0
	for t in exits:
		if t >= game_time - 60.0:
			n += 1
	return float(n) if game_time >= 60.0 else float(n) * 60.0 / maxf(game_time, 1.0)


func _check_overlaps() -> void:
	for i in all_cars.size():
		for j in range(i + 1, all_cars.size()):
			var a := all_cars[i]
			var b := all_cars[j]
			if _boxes_overlap(a.world_pos, a.half_extents(), b.world_pos, b.half_extents(), 0.1):
				var key := "%d-%d" % [a.car_id, b.car_id]
				if not _overlap_pairs.has(key):
					_overlap_pairs[key] = true
					_overlaps += 1
					_log("OVERLAP cars %s at %s / %s" % [key, a.world_pos, b.world_pos])


func _log(msg: String) -> void:
	print("[KM] t=%6.2f %s" % [game_time, msg])


# ---------------------------------------------------------------- model test: mud, shots, summary
## Records how much wheel mud is still visible: mid-rinse (front cleared, rear still muddy) and after the rinse.
func _mud_probe(c: IsoCar, final: bool = false) -> void:
	if not _test_models:
		return
	var d: Dictionary = _mud.get(c.car_id, {})
	var band := c.wheel_band()
	if final:
		d["end"] = c.visible_dirt_alpha(band)
		d["all_end"] = c.visible_dirt_alpha()
	elif not d.has("mid") and c.water_t >= 0.5:
		# wheel band: what the water front has passed must be clean, what is ahead of it still muddy
		d["mid"] = true
		d["mid_left"] = c.visible_dirt_alpha(band, -INF, c.water_t - 0.05)
		d["mid_right"] = c.visible_dirt_alpha(band, c.water_t + 0.05, INF)
		_shot("%d_%s_durulama_ortasi" % [c.car_id, c.model])
	_mud[c.car_id] = d


func _track_models() -> void:
	# one frame with all three models on screen: car 2 in the bay, car 1 under/after the arch, car 3 queued
	var c1 := _car(1)
	var c2 := _car(2)
	var c3 := _car(3)
	if c1 and c2 and c3 and c2.state == "washing" and c1.state in ["drying", "exiting"] and c1.world_pos.x < 16.0 and c3.world_pos.x > -6.0:
		_shot("1_uc_model_ayni_karede")
	if c3 and c3.state == "drying" and dry_t > dry_dur * 0.3:
		_shot("3_servis_araci_kemer_altinda")
	if c3 and c3.state == "exiting" and c3.world_pos.x > 13.5:
		_shot("4_servis_araci_cikis")
	if exits.size() >= 3 and not _finished:
		_finish()


func _car(id: int) -> IsoCar:
	for c in all_cars:
		if c.car_id == id:
			return c
	return null


func _finish() -> void:
	if _finished:
		return
	_finished = true
	var once := true
	for id in payments:
		if int(payments[id]) != 1:
			once = false
	for id in _mud:
		var d: Dictionary = _mud[id]
		_log("MUD car=%d %s mid_rinse wheels_behind_water=%.2f wheels_ahead_of_water=%.2f | after_rinse wheels=%.3f whole_car=%.3f" % [id, _models_seen.get(id, "?"), float(d.get("mid_left", -1)), float(d.get("mid_right", -1)), float(d.get("end", -1)), float(d.get("all_end", -1))])
	for id in _arch:
		_log("ARCH car=%d %s" % [id, _arch[id]])
	var first3 := []
	for i in range(1, 4):
		first3.append(_models_seen.get(i, "?"))
	_log("SUMMARY first_three=%s exits=%d paid_cars=%d paid_once_per_order=%s overlaps=%d turns=%d misaligned_turns=%d balance=%d" % [first3, exits.size(), payments.size(), once, _overlaps, _turns, _misaligned, Save.balance])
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


# ---------------------------------------------------------------- upgrade test driver (real buttons)
var _clicks: Array = []


func _test_driver() -> void:
	if not _clicks.is_empty():
		if game_time >= float(_clicks[0][0]):
			var getter: Callable = _clicks.pop_front()[1]
			_click(getter.call())
		return
	match _test_step:
		"hose":
			if Save.balance >= cfg.pressure_hose_price:
				_queue_clicks([func(): return hud.develop_button, func(): return hud.buy_buttons[Save.PRESSURE_HOSE], func(): return hud.develop_button])
				_test_step = "bay2"
		"bay2":
			if Save.balance >= cfg.bay2_price:
				_queue_clicks([func(): return hud.plus_button, func(): return hud.open_bay_button])
				_test_step = "done"


func _queue_clicks(getters: Array) -> void:
	var t := game_time
	for g in getters:
		t += 0.8
		_clicks.append([t, g])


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


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--speed="):
			Engine.time_scale = float(a.substr(8))
		elif a.begins_with("--quit-after-seconds="):
			_quit_after_seconds = float(a.substr(21))
		elif a == "--test-business":
			_test = true
		elif a == "--test-models":
			_test_models = true
		elif a.begins_with("--shots="):
			_shots_dir = a.substr(8)
			DirAccess.make_dir_recursive_absolute(_shots_dir)
