extends Node
## Autoload "Save": balance + bought upgrades, persisted to user:// so they survive a restart.
## Test flags (after `--` on the command line): --save=user://other.cfg  --reset

signal changed

const DEFAULT_PATH := "user://kopuk_mahallesi_save.cfg"
## Upgrade ids used by the game and the HUD.
const PRESSURE_HOSE := "pressure_hose"
const BAY2 := "bay2"
const FAST_DRYER := "fast_dryer"
## Aşama 2: the drying helper (with the drying corner on the street).
const HELPER := "kurulama_yardimcisi"
## Aşama 3: the first shop (two bays: washing on the left, drying on the right).
const SHOP := "ilk_dukkan"
## The second shop in Sakarya (bought from the district map); where it is and which shop is in front.
const DUKKAN2 := "dukkan_2"
var dukkan2_ilce := ""
## The third shop in Sakarya (same rules as the second one).
const DUKKAN3 := "dukkan_3"
var dukkan3_ilce := ""
## Money scale of the save: 2 = TL (the normal economy now). Saves without it are from before TL and are
## converted once on load (ekonomi_gecisi); the converted save is written with 2, so it never runs again.
const EKONOMI_SURUM := 2
const ESKI_EKONOMI := "res://config/ekonomi_eski.tres"
const YENI_EKONOMI := "res://config/wash_config.tres"
## What the last load did ({} = nothing): for the test log.
var gecis := {}
var aktif_dukkan := 1
## Rent contracts (when the economy has them): shop no -> {ilce, kira, depozito, kalan_sn (active seconds to the
## next rent)}. Shops opened before contracts existed have no entry and pay nothing (nothing is charged back).
var kiralar := {}
## Rent that could not be paid yet (the shop keeps running).
var kira_borc := 0
## This session's money movements by kind (not saved): every balance change is one of these.
var defter := {"siparis": 0, "gorev": 0, "satin_alma": 0, "sozlesme": 0, "kira": 0, "gider": 0}

var path: String = DEFAULT_PATH
## true when the save file was found and read (the opening screen then offers "Devam Et").
var kayit_gecerli := false
var balance: int = 0
var upgrades: Dictionary = {}
## Satisfaction of the last completed orders, oldest first (İtibar). Older saves start empty.
var recent_scores: Array = []
const SCORE_HISTORY := 20
## Progress: 1 = Aşama 1 · Kaldırım, 2 = Aşama 2 · Mahalle Noktası (after the helper is bought), 3 = Aşama 3 · İlk Dükkân,
## and whether the reputation has ever reached the helper threshold (kept even if it drops later).
var stage := 1
var reputation_85_reached := false
## Gems: only a saved counter for now (earned from missions; nothing is sold for real money).
var gems := 0
## Completed orders over the whole game (missions). Older saves start from the reviews they have.
var orders_done := 0
## Mission rewards already taken: id -> true. A reward is taken once, also across restarts.
var missions: Dictionary = {}
## Settings: sound on/off and the interface language (only Turkish can be chosen for now).
var sound_on := true
var language := "tr"
const LANGUAGES := ["tr"]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--save="):
			path = a.substr(7)
	if "--reset" in args and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		print("[KM] save_reset path=%s" % path)
	load_game()


func has(id: String) -> bool:
	return bool(upgrades.get(id, false))


func load_game() -> void:
	var cfg := ConfigFile.new()
	kayit_gecerli = cfg.load(path) == OK and (cfg.has_section("progress") or cfg.has_section("economy"))
	if kayit_gecerli:
		balance = int(cfg.get_value("economy", "balance", 0))
		for id in [PRESSURE_HOSE, BAY2, FAST_DRYER]:
			upgrades[id] = bool(cfg.get_value("upgrades", id, false))
		# anything else bought later (Market products): older saves simply do not have these keys
		if cfg.has_section("upgrades"):
			for id in cfg.get_section_keys("upgrades"):
				upgrades[id] = bool(cfg.get_value("upgrades", id, false))
		recent_scores = []
		for s in cfg.get_value("reputation", "recent_scores", []):
			recent_scores.append(int(s))
		stage = int(cfg.get_value("progress", "stage", 1))
		reputation_85_reached = bool(cfg.get_value("progress", "reputation_85_reached", false))
		gems = int(cfg.get_value("economy", "gems", 0))
		orders_done = int(cfg.get_value("progress", "orders_done", recent_scores.size()))
		missions = {}
		if cfg.has_section("missions"):
			for id in cfg.get_section_keys("missions"):
				if bool(cfg.get_value("missions", id, false)):
					missions[id] = true
		purchases = {}
		if cfg.has_section("purchases"):
			for t in cfg.get_section_keys("purchases"):
				purchases[t] = str(cfg.get_value("purchases", t, ""))
		gider_sn = float(cfg.get_value("expenses", "active_seconds", 0.0))
		gider_donem = int(cfg.get_value("expenses", "periods", 0))
		gider_eksik = int(cfg.get_value("expenses", "unpaid", 0))
		dukkan2_ilce = str(cfg.get_value("shops", "second_district", ""))
		dukkan3_ilce = str(cfg.get_value("shops", "third_district", ""))
		aktif_dukkan = int(cfg.get_value("shops", "active", 1))
		if not dukkan_var(aktif_dukkan):
			aktif_dukkan = 1
		kiralar = {}
		var kl = cfg.get_value("leases", "contracts", {})
		if kl is Dictionary:
			for k in kl:
				kiralar[int(k)] = (kl[k] as Dictionary).duplicate()
		kira_borc = int(cfg.get_value("leases", "unpaid", 0))
		sound_on = bool(cfg.get_value("settings", "sound", true))
		language = str(cfg.get_value("settings", "language", "tr"))
		if not language in LANGUAGES:
			language = "tr"
	if kayit_gecerli and int(cfg.get_value("economy", "scale", 1)) < EKONOMI_SURUM:
		ekonomi_gecisi(cfg.has_section("leases"))
	_apply_settings()
	print("[KM] save_loaded path=%s user_dir=%s balance=%d upgrades=%s recent_scores=%s stage=%d reputation_85_reached=%s gems=%d orders_done=%d missions=%s sound=%s language=%s valid=%s dukkan2=%s dukkan3=%s aktif_dukkan=%d kiralar=%s kira_borc=%d" % [path, OS.get_user_data_dir(), balance, upgrades, recent_scores, stage, reputation_85_reached, gems, orders_done, missions.keys(), sound_on, language, kayit_gecerli, dukkan2_ilce, dukkan3_ilce, aktif_dukkan, kiralar, kira_borc])


func save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("economy", "balance", balance)
	cfg.set_value("economy", "scale", EKONOMI_SURUM)
	for id in [PRESSURE_HOSE, BAY2, FAST_DRYER]:
		cfg.set_value("upgrades", id, has(id))
	for id in upgrades:
		cfg.set_value("upgrades", id, has(id))
	cfg.set_value("reputation", "recent_scores", recent_scores)
	cfg.set_value("progress", "stage", stage)
	cfg.set_value("progress", "reputation_85_reached", reputation_85_reached)
	cfg.set_value("economy", "gems", gems)
	cfg.set_value("progress", "orders_done", orders_done)
	for id in missions:
		cfg.set_value("missions", id, true)
	for t in purchases:
		cfg.set_value("purchases", t, purchases[t])
	cfg.set_value("expenses", "active_seconds", gider_sn)
	cfg.set_value("expenses", "periods", gider_donem)
	cfg.set_value("expenses", "unpaid", gider_eksik)
	cfg.set_value("settings", "sound", sound_on)
	cfg.set_value("settings", "language", language)
	if not kiralar.is_empty() or kira_borc > 0:
		cfg.set_value("leases", "contracts", kiralar)
		cfg.set_value("leases", "unpaid", kira_borc)
	if has(DUKKAN2):
		cfg.set_value("shops", "second_district", dukkan2_ilce)
		cfg.set_value("shops", "active", aktif_dukkan)
	if has(DUKKAN3):
		cfg.set_value("shops", "third_district", dukkan3_ilce)
	var err := cfg.save(path)
	if err != OK:
		push_error("Kayıt yazılamadı: %s (%d)" % [path, err])


func add_money(amount: int) -> void:
	defter["siparis"] += amount
	balance += amount
	save_game()
	changed.emit()


func mark_reputation_reached() -> void:
	reputation_85_reached = true
	save_game()
	changed.emit()


func set_stage(n: int) -> void:
	stage = n
	save_game()
	changed.emit()


## A completed order's satisfaction (kept for İtibar).
func add_score(score: int) -> void:
	recent_scores.append(score)
	while recent_scores.size() > SCORE_HISTORY:
		recent_scores.pop_front()
	save_game()
	changed.emit()


## Gem pack purchases already credited, by store transaction id. A transaction the store delivers again
## (for example after a crash before it was finished) is never credited twice.
var purchases: Dictionary = {}
## Running costs: active seconds since the last charge, periods charged so far, and what could not be paid.
var gider_sn := 0.0
var gider_donem := 0
var gider_eksik := 0


func purchase_credited(transaction_id: String) -> bool:
	return purchases.has(transaction_id)


## Adds the gems of one successful purchase and saves at once. False when this transaction was already credited.
func credit_purchase(transaction_id: String, product_id: String, gem_count: int) -> bool:
	if transaction_id == "" or purchases.has(transaction_id):
		print("[KM] purchase_credit_refused transaction=%s (already credited or empty)" % transaction_id)
		return false
	purchases[transaction_id] = product_id
	gems += gem_count
	save_game()
	print("[KM] purchase_credited transaction=%s product=%s gems=+%d total_gems=%d" % [transaction_id, product_id, gem_count, gems])
	changed.emit()
	return true


## One period's running costs: takes what the balance allows (never below 0), records the rest as unpaid,
## and saves the charge together with the counter, so a restart cannot charge the same period twice.
func gider_ode(tutar: int, donem_sn: float) -> Dictionary:
	var odenen := mini(tutar, maxi(balance, 0))
	balance -= odenen
	defter["gider"] += odenen
	gider_eksik += tutar - odenen
	gider_donem += 1
	gider_sn = maxf(0.0, gider_sn - donem_sn)
	save_game()
	changed.emit()
	return {"odenen": odenen, "eksik": tutar - odenen}


## One more completed order (missions).
func count_order() -> void:
	orders_done += 1
	save_game()
	changed.emit()


func mission_claimed(id: String) -> bool:
	return missions.has(id)


## Gives a mission's reward once and saves it at once. False when it was already taken.
func claim_mission(id: String, coins: int, gem_count: int) -> bool:
	if missions.has(id):
		print("[KM] mission_claim_refused id=%s (already taken)" % id)
		return false
	missions[id] = true
	defter["gorev"] += coins
	balance += coins
	gems += gem_count
	save_game()
	print("[KM] mission_claimed id=%s coins=%d gems=%d balance=%d total_gems=%d" % [id, coins, gem_count, balance, gems])
	changed.emit()
	return true


func set_sound(on: bool) -> void:
	sound_on = on
	_apply_settings()
	save_game()
	changed.emit()


func set_language(code: String) -> void:
	if not code in LANGUAGES:
		return
	language = code
	_apply_settings()
	save_game()
	changed.emit()


func _apply_settings() -> void:
	TranslationServer.set_locale(language)
	AudioServer.set_bus_mute(0, not sound_on)


## Returns true when the purchase happened.
func try_buy(id: String, price: int) -> bool:
	if has(id) or balance < price:
		return false
	defter["satin_alma"] += price
	balance -= price
	upgrades[id] = true
	save_game()
	changed.emit()
	return true


## Signs a shop's contract in ONE save: today's total (deposit + first month's rent, or the one-time opening price
## when the economy has no rent) is taken once, the shop is owned and the lease is stored together. A second call
## for the same shop (double tap, a card closed during the animation) does nothing. no 1 = İlk Dükkân (Adapazarı,
## the game moves to Aşama 3), no 2 = the second shop in ilce.
func kira_imzala(no: int, ilce: String, kira: int, depozito: int, toplam: int, donem_sn: float) -> bool:
	var id := dukkan_kimlik(no)
	var dolu := no > 1 and (ilce == "Adapazarı" or ilce == dukkan2_ilce or ilce == dukkan3_ilce)
	if id == "" or has(id) or balance < toplam or ilce == "" or dolu or (no == 3 and not has(DUKKAN2)):
		print("[KM] sozlesme_reddedildi no=%d ilce=%s sahip=%s bakiye=%d toplam=%d ilce_dolu=%s" % [no, ilce, has(id), balance, toplam, dolu])
		return false
	balance -= toplam
	defter["sozlesme"] += toplam
	upgrades[id] = true
	if no == 1:
		stage = 3
	elif no == 2:
		dukkan2_ilce = ilce
	else:
		dukkan3_ilce = ilce
	if kira > 0:
		kiralar[no] = {"ilce": ilce, "kira": kira, "depozito": depozito, "kalan_sn": donem_sn}
	save_game()
	print("[KM] sozlesme_imzalandi no=%d ilce=%s kira=%d depozito=%d toplam=%d bakiye=%d sonraki_kira_sn=%.0f" % [no, ilce, kira, depozito, toplam, balance, donem_sn])
	changed.emit()
	return true


## One-time move of a pre-TL save to the TL economy. Kept: shops and their districts, equipment, Market
## products, reputation, missions, gems. The balance keeps its purchasing power: it is scaled by how much the
## player's next goal costs now against before (with half its old price the player still has half the new price).
## Shops already open get a lease from now on without deposit or first rent: their first rent comes after one full
## rent period of active play. A save that already has leases was made in the TL trial: only marked, not scaled.
func ekonomi_gecisi(tl_denemesi: bool) -> void:
	var eski: WashConfig = load(ESKI_EKONOMI)
	var yeni: WashConfig = load(YENI_EKONOMI)
	var once := balance
	var hedef := "tl_denemesi"
	var carpan := 1.0
	if not tl_denemesi:
		var h := _gecis_hedefi(eski, yeni)
		hedef = h[0]
		carpan = float(h[2]) / maxf(1.0, float(h[1]))
		balance = roundi(balance * carpan)
		if yeni.kira_sozlesmesi:
			for no in [1, 2, 3]:
				var ilce := dukkan_ilce(no)
				if ilce != "" and not kiralar.has(no):
					kiralar[no] = {"ilce": ilce, "kira": int(yeni.sozlesme(ilce)["kira"]), "depozito": 0, "kalan_sn": yeni.kira_donemi_sn()}
	gecis = {"bakiye_once": once, "bakiye_sonra": balance, "hedef": hedef, "carpan": snappedf(carpan, 0.001), "kiralar": kiralar.keys()}
	save_game()
	print("[KM] ekonomi_gecisi eski_bakiye=%d yeni_bakiye=%d hedef=%s carpan=%.3f kiralar=%s (depozito ve ilk kira kesilmedi)" % [once, balance, hedef, carpan, kiralar])


## The player's next goal in the progression: [id, old price, new price]. Shop 2 and 3: all free districts summed.
func _gecis_hedefi(eski: WashConfig, yeni: WashConfig) -> Array:
	if not has(PRESSURE_HOSE):
		return [PRESSURE_HOSE, eski.pressure_hose_price, yeni.pressure_hose_price]
	if not has("kurulama_yardimcisi"):
		return ["kurulama_yardimcisi", eski.drying_helper_price, yeni.drying_helper_price]
	if not has(SHOP):
		return [SHOP, int(eski.sozlesme("Adapazarı")["toplam"]), int(yeni.sozlesme("Adapazarı")["toplam"])]
	if not has(DUKKAN3):
		var o := 0
		var y := 0
		for ilce in yeni.harita_ilceleri:
			if ilce == "Adapazarı" or ilce == dukkan2_ilce:
				continue
			o += int(eski.sozlesme(ilce)["toplam"])
			y += int(yeni.sozlesme(ilce)["toplam"])
		return [DUKKAN2 if not has(DUKKAN2) else DUKKAN3, o, y]
	if not has("oto_makine_1") or not has("oto_makine_d3"):
		return ["oto_makine", eski.oto_makine_fiyat, yeni.oto_makine_fiyat]
	return ["siparis_geliri", eski.payout(true, true), yeni.payout(true, true)]


## Save id of shop no (1 = İlk Dükkân, 2 and 3 = the shops opened from the map).
func dukkan_kimlik(no: int) -> String:
	match no:
		1: return SHOP
		2: return DUKKAN2
		3: return DUKKAN3
	return ""


## District of shop no ("" when it is not open).
func dukkan_ilce(no: int) -> String:
	match no:
		1: return "Adapazarı" if has(SHOP) else ""
		2: return dukkan2_ilce if has(DUKKAN2) else ""
		3: return dukkan3_ilce if has(DUKKAN3) else ""
	return ""


func dukkan_var(no: int) -> bool:
	return dukkan_ilce(no) != ""


## Active play time towards every lease's next rent; returns the shop numbers whose rent is due now.
func kira_zamani(delta: float) -> Array:
	var due: Array = []
	for no in kiralar:
		var l: Dictionary = kiralar[no]
		l["kalan_sn"] = float(l["kalan_sn"]) - delta
		if float(l["kalan_sn"]) <= 0.0:
			due.append(no)
	return due


## A lease's monthly rent (plus any rent still owed): paid in full when the balance covers it; otherwise nothing is
## taken, the amount stays owed and the shop keeps running. The next rent is one period later either way.
## Rents collected in this run per shop: no -> [paid count, unpaid count] (test log only, not saved).
var kira_sayim := {}


func kira_tahsil(no: int, donem_sn: float) -> Dictionary:
	var l: Dictionary = kiralar[no]
	if not kira_sayim.has(no):
		kira_sayim[no] = [0, 0]
	var borc := int(l["kira"]) + kira_borc
	var out := {"kira": int(l["kira"]), "odenen": 0, "eksik": 0}
	if balance >= borc:
		balance -= borc
		defter["kira"] += borc
		out["odenen"] = borc
		kira_borc = 0
		kira_sayim[no][0] += 1
	else:
		kira_borc = borc
		out["eksik"] = borc - balance
		kira_sayim[no][1] += 1
	l["kalan_sn"] = float(l["kalan_sn"]) + donem_sn
	save_game()
	changed.emit()
	return out
