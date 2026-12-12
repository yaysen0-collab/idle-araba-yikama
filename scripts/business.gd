extends Node2D
## IDLE BUSINESS LOOP — the player never washes by hand:
##   arrivals -> entry queue -> first free bay (1, or 2 once bought) -> foam + rinse
##   -> shared dryer (washed cars queue in front of it) -> pays ONCE at the exit -> leaves.
## Every move reserves its target slot first, so cars never overlap.
## Top-down vertical road: cars come down lane A, bay 2 sits in lane B on the right,
## the dryer is near the exit with its queue spot beside it.
## Tuning: res://config/wash_config.tres. Station visuals: site_view.gd. Buttons: hud.gd.
##
## Test flags (after `--`): --speed=3 --test-business --shots=C:/dir --quit-after-seconds=N
##                          --save=user://x.cfg --reset

const CONFIG: WashConfig = preload("res://config/wash_config.tres")
const TEX_BG: Texture2D = preload("res://assets/ustten/sokak.png")
const HUD := preload("res://scripts/hud.gd")
const SITE := preload("res://scripts/site_view.gd")


class Bay:
	var idx := 0
	var origin := Vector2.ZERO
	var unlocked := false
	var car: TopCar = null
	var leaver: TopCar = null   # car driving out; the bay frees once it is clear
	var state := "locked"   # locked | free | incoming | washing | done | clearing | blocked
	var phase := ""         # foam | rinse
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
var entry: Array[TopCar] = []        # waiting at the entry, front first
var dry_queue: Array[TopCar] = []    # washed cars waiting for the dryer, FIFO
var q1: TopCar = null                # car parked in the "kurulama sırası" slot
var q1_clearing := false
var q1_leaver: TopCar = null
var dryer_leaver: TopCar = null
var dryer: TopCar = null
var dryer_state := "free"            # free | incoming | drying | clearing
var dry_t := 0.0
var dry_dur := 4.5
var all_cars: Array[TopCar] = []
var exits: Array[float] = []
var payments := {}
var turned_away := 0
var hud: HUD
var site: SITE

var _next_id := 1
var _arrival_t := 0.0
var _overlaps := 0
var _overlap_pairs := {}
# test driver
var _test := false
var _test_step := "hose"
var _shots_dir := ""
var _shots := {}
var _quit_after_seconds := 0.0
var _window := "start"
var _win := {}
var _bought_at := {}
var _both_washing_seconds := 0.0
var _finished := false


func _ready() -> void:
	_parse_args()
	var bg := Sprite2D.new()
	bg.texture = TEX_BG
	bg.centered = false
	bg.z_index = -2000
	add_child(bg)
	for i in 2:
		var b := Bay.new()
		b.idx = i + 1
		b.origin = Vector2(cfg.lane_a_x if i == 0 else cfg.lane_b_x, cfg.bay_y)
		b.unlocked = i == 0 or Save.has(Save.BAY2)
		b.state = "free" if b.unlocked else "locked"
		bays.append(b)
	site = SITE.new()
	add_child(site)
	site.setup(self)
	hud = HUD.new()
	hud.config = cfg
	add_child(hud)
	hud.upgrade_pressed.connect(_on_upgrade_pressed)
	_log("start balance=%d upgrades=%s bay2_open=%s" % [Save.balance, Save.upgrades, bays[1].unlocked])
	# the first car is already in bay 1 and starts washing at once; one more waits
	var first := _spawn(bays[0].origin)
	bays[0].car = first
	_start_wash(bays[0])
	var second := _spawn(_entry_slot(0))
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
	_track(delta)
	hud.set_stats(_cars_per_minute())
	site.refresh()
	if _test:
		_test_driver()
	if _quit_after_seconds > 0.0 and game_time >= _quit_after_seconds:
		_finish()


# ---------------------------------------------------------------- arrivals / entry
func _entry_slot(i: int) -> Vector2:
	return Vector2(cfg.lane_a_x, cfg.entry_front_y - i * cfg.entry_gap)


func _arrivals(delta: float) -> void:
	_arrival_t += delta
	if _arrival_t < cfg.arrival_seconds:
		return
	_arrival_t = 0.0
	if entry.size() >= cfg.max_waiting:
		turned_away += 1
		return
	var c := _spawn(Vector2(cfg.lane_a_x, cfg.spawn_y))
	c.state = "waiting"
	entry.append(c)
	_reflow_entry()


func _reflow_entry() -> void:
	for i in entry.size():
		var c := entry[i]
		var target := _entry_slot(i)
		if not c.has_meta("target") or c.get_meta("target") != target:
			_move(c, [target], Callable())


func _dispatch_entry() -> void:
	if entry.is_empty() or entry[0].moving:
		return
	for b in bays:
		if b.state != "free":
			continue
		var c: TopCar = entry.pop_front()
		b.car = c
		b.state = "incoming"
		c.state = "to_bay"
		var path: Array = [b.origin] if b.idx == 1 else [Vector2(cfg.lane_b_x, cfg.entry_front_y + 230.0), b.origin]
		_move(c, path, _start_wash.bind(b))
		_log("dispatch car=%d -> bay%d" % [c.car_id, b.idx])
		get_tree().create_timer(0.8).timeout.connect(_reflow_entry)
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
	b.car.set_meta("wash_start", game_time)
	_log("wash_start car=%d bay%d rinse=%.1f hose=%s" % [b.car.car_id, b.idx, b.rinse, b.hose])


func _update_bays(delta: float) -> void:
	for b in bays:
		if b.state == "clearing" and _clear_of(b.leaver, b.origin):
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
			if b.t >= b.rinse:
				b.car.finish_rinse()
				b.state = "done"
				b.car.state = "wait_dry"
				b.car.finished_at = game_time
				dry_queue.append(b.car)
				_log("washed car=%d bay%d in %.1fs dry_queue=%d" % [b.car.car_id, b.idx, game_time - float(b.car.get_meta("wash_start")), dry_queue.size()])


func _release_bay(b: Bay) -> void:
	b.leaver = b.car
	b.car = null
	b.state = "clearing"


## True once car c no longer overlaps a car parked at slot p (or c is gone).
func _clear_of(c: TopCar, p: Vector2) -> bool:
	if c == null or not is_instance_valid(c):
		return true
	return absf(c.world_pos.x - p.x) >= cfg.car_size.x + 10.0 or absf(c.world_pos.y - p.y) >= cfg.car_size.y + 14.0


func _dryer_pos() -> Vector2:
	return Vector2(cfg.lane_a_x, cfg.dryer_y)


func _q1_pos() -> Vector2:
	return Vector2(cfg.lane_b_x, cfg.dryer_y)


# ---------------------------------------------------------------- dryer + its queue
func _dispatch_dryer() -> void:
	if q1_clearing and _clear_of(q1_leaver, _q1_pos()):
		q1_clearing = false
		q1_leaver = null
	if dryer_state == "clearing" and _clear_of(dryer_leaver, _dryer_pos()):
		dryer = null
		dryer_leaver = null
		dryer_state = "free"
	# 1) dryer free -> oldest washed car drives in
	if dryer_state == "free" and not dry_queue.is_empty() and not dry_queue[0].moving:
		var c: TopCar = dry_queue.pop_front()
		dryer = c
		dryer_state = "incoming"
		c.state = "to_dryer"
		var target := _dryer_pos()
		var path: Array
		match c.spot:
			"q1":
				path = [target]
				q1 = null
				q1_clearing = true
				q1_leaver = c
			"bay1":
				path = [target]
				_release_bay(bays[0])
			_:
				path = [Vector2(cfg.lane_b_x, cfg.dryer_y - 120.0), target]
				_release_bay(bays[1])
		c.spot = "to_dryer"
		_move(c, path, _start_dry.bind(c))
		return
	# 2) dryer busy -> fill the queue slot in front of it (keeps FIFO order of drying)
	if dryer_state != "free" and q1 == null and not q1_clearing:
		for c in dry_queue:
			if c.moving:
				continue
			var qpos := _q1_pos()
			if c.spot == "bay2":
				q1 = c
				_release_bay(bays[1])
				c.spot = "to_q1"
				_move(c, [qpos], func(): c.spot = "q1")
				return
			if c.spot == "bay1" and bays[1].state in ["free", "locked"]:
				# cut across the empty bay 2 to reach the queue slot
				var prev := bays[1].state
				bays[1].state = "blocked"
				q1 = c
				_release_bay(bays[0])
				c.spot = "to_q1"
				_move(c, [Vector2(cfg.lane_b_x, cfg.bay_y + 60.0), qpos], func():
					c.spot = "q1"
					_unblock_bay2_later(prev)
				)
				return


func _unblock_bay2_later(prev: String) -> void:
	await get_tree().create_timer(cfg.clear_seconds).timeout
	if bays[1].state == "blocked":
		bays[1].state = "free" if bays[1].unlocked else prev


func _start_dry(c: TopCar) -> void:
	dryer_state = "drying"
	dry_t = 0.0
	dry_dur = cfg.dry_seconds * (cfg.fast_dryer_multiplier if Save.has(Save.FAST_DRYER) else 1.0)
	c.state = "drying"
	c.spot = "dryer"
	c.dried_wait = game_time - c.finished_at
	_record_wait(c.dried_wait)
	_log("dry_start car=%d waited=%.1fs dur=%.1f queue_left=%d" % [c.car_id, c.dried_wait, dry_dur, dry_queue.size()])


func _update_dryer(delta: float) -> void:
	if dryer_state != "drying":
		return
	dry_t += delta
	if dry_t < dry_dur:
		return
	var c := dryer
	# pay exactly once, as the car leaves
	if not c.paid:
		c.paid = true
		Save.add_money(cfg.payout_per_car)
		payments[c.car_id] = int(payments.get(c.car_id, 0)) + 1
		_log("paid car=%d amount=%d balance=%d" % [c.car_id, cfg.payout_per_car, Save.balance])
	c.state = "exiting"
	c.spot = "exit"
	dryer_state = "clearing"
	dryer_leaver = c
	_move(c, [Vector2(cfg.lane_a_x, cfg.exit_y)], func():
		exits.append(game_time)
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
		_window = "before"
	if id == Save.FAST_DRYER:
		_window = "after_backlog"   # first 10 s: the queue built before the upgrade drains
	hud.refresh()


# ---------------------------------------------------------------- helpers
func _spawn(p: Vector2) -> TopCar:
	var c := TopCar.new()
	c.world_pos = p
	add_child(c)
	c.setup(cfg, _next_id)
	_next_id += 1
	all_cars.append(c)
	return c


func _move(c: TopCar, pts: Array, done: Callable) -> void:
	if c.has_meta("tw"):
		var old: Tween = c.get_meta("tw")
		if old and old.is_valid():
			old.kill()
	c.set_meta("target", pts[-1])
	c.moving = true
	var tw := create_tween()
	var prev := c.world_pos
	for p in pts:
		tw.tween_property(c, "world_pos", p, maxf(prev.distance_to(p) / cfg.car_speed, 0.05)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		prev = p
	tw.tween_callback(func():
		c.moving = false
		if done.is_valid():
			done.call())
	c.set_meta("tw", tw)


func _cars_per_minute() -> float:
	var n := 0
	for t in exits:
		if t >= game_time - 60.0:
			n += 1
	return float(n) if game_time >= 60.0 else float(n) * 60.0 / maxf(game_time, 1.0)


func _check_overlaps() -> void:
	for i in all_cars.size():
		for j in range(i + 1, all_cars.size()):
			var a := all_cars[i].world_pos
			var b := all_cars[j].world_pos
			if absf(a.x - b.x) < cfg.car_size.x - 10.0 and absf(a.y - b.y) < cfg.car_size.y - 16.0:
				var key := "%d-%d" % [all_cars[i].car_id, all_cars[j].car_id]
				if not _overlap_pairs.has(key):
					_overlap_pairs[key] = true
					_overlaps += 1
					_log("OVERLAP cars %s at %s / %s" % [key, a, b])


func _log(msg: String) -> void:
	print("[KM] t=%6.2f %s" % [game_time, msg])


# ---------------------------------------------------------------- test driver (presses the real HUD buttons)
func _track(delta: float) -> void:
	if _window == "after_backlog" and game_time - float(_bought_at[Save.FAST_DRYER]) > 10.0:
		_window = "after"
	if not _win.has(_window):
		_win[_window] = {"max_queue": 0, "queue_area": 0.0, "time": 0.0, "waits": []}
	var w: Dictionary = _win[_window]
	w["max_queue"] = maxi(int(w["max_queue"]), dry_queue.size())
	w["queue_area"] = float(w["queue_area"]) + dry_queue.size() * delta
	w["time"] = float(w["time"]) + delta
	if bays[0].car != null and bays[0].car.car_id == 1 and bays[0].phase == "rinse" and bays[0].t > bays[0].rinse * 0.45:
		_shot("1_ilk_arac_yikaniyor")
	if bays[0].state == "washing" and bays[1].state == "washing":
		if _both_washing_seconds == 0.0:
			_log("both_bays_washing cars=%d,%d" % [bays[0].car.car_id, bays[1].car.car_id])
		_both_washing_seconds += delta
		if bays[1].phase == "rinse" and not hud.panel_open():
			_shot("2_ikinci_alan_calisiyor")
	if _window == "before" and dry_queue.size() >= 2 and not hud.panel_open():
		_shot("3_kurulama_sirasi")
	if hud._panel.visible:
		_shot("5_gelistir_paneli")
	if hud._popover.visible:
		_shot("6_alan2_fiyati")
	if _window == "after" and game_time - float(_bought_at.get(Save.FAST_DRYER, game_time)) > 30.0:
		_shot("4_hizli_kurutma_sonrasi")


func _record_wait(w: float) -> void:
	if not _win.has(_window):
		_win[_window] = {"max_queue": 0, "queue_area": 0.0, "time": 0.0, "waits": []}
	(_win[_window]["waits"] as Array).append(w)


var _clicks: Array = []   # [game_time, Callable returning the Control to press]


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
				_test_step = "observe_before"
		"observe_before":
			if (_win.get("before", {}).get("waits", []) as Array).size() >= 6 and Save.balance >= cfg.fast_dryer_price:
				_queue_clicks([func(): return hud.develop_button, func(): return hud.buy_buttons[Save.FAST_DRYER], func(): return hud.develop_button])
				_test_step = "observe_after"
		"observe_after":
			if (_win.get("after", {}).get("waits", []) as Array).size() >= 8:
				_finish()


func _queue_clicks(getters: Array) -> void:
	var t := game_time
	for g in getters:
		t += 0.8
		_clicks.append([t, g])


func _click(ctrl: Control) -> void:
	var p := ctrl.get_global_rect().get_center()
	_log("ui_click %s at %s visible=%s" % [ctrl.name, p, ctrl.is_visible_in_tree()])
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
	for k in _win:
		var w: Dictionary = _win[k]
		var waits: Array = w["waits"]
		var avg := 0.0
		for x in waits:
			avg += float(x)
		avg = avg / maxf(waits.size(), 1)
		_log("WINDOW %s cars_dried=%d avg_dryer_wait=%.2fs max_queue=%d avg_queue=%.2f seconds=%.1f" % [k, waits.size(), avg, int(w["max_queue"]), float(w["queue_area"]) / maxf(float(w["time"]), 0.01), float(w["time"])])
	_log("SUMMARY exits=%d paid_cars=%d paid_once_per_car=%s overlaps=%d both_bays_washing_s=%.1f turned_away=%d bought_at=%s balance=%d cars_per_min=%.1f" % [exits.size(), payments.size(), once, _overlaps, _both_washing_seconds, turned_away, _bought_at, Save.balance, _cars_per_minute()])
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
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--speed="):
			Engine.time_scale = float(a.substr(8))
		elif a.begins_with("--quit-after-seconds="):
			_quit_after_seconds = float(a.substr(21))
		elif a == "--test-business":
			_test = true
		elif a.begins_with("--shots="):
			_shots_dir = a.substr(8)
			DirAccess.make_dir_recursive_absolute(_shots_dir)
