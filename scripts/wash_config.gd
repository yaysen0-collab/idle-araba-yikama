class_name WashConfig
extends Resource
## Every tuning number of the idle car-wash. Edit res://config/wash_config.tres
## in the Inspector (or as text) — no code changes needed.

@export_group("Ekonomi")
## Paid once per car, when it leaves the dryer.
@export var payout_per_car: int = 150
## Income per car once the drying helper works (Mahalle Noktası) and in İlk Dükkân; -1 = payout_per_car.
@export var payout_mahalle: int = -1
@export var payout_dukkan: int = -1
## Mission rewards in foam coins, in mission order; empty = the values in gorevler.gd.
@export var gorev_odulleri: PackedInt32Array = PackedInt32Array()
## Running costs (0 = none). Charged every gider_donemi_saniye seconds of active play, once the helper works:
## the helper's salary, and the shop's rent once İlk Dükkân is owned.
@export var gider_donemi_saniye: float = 0.0
## The drying helper opens with the pressure hose and reputation 85 once — or, when this is above 0,
## with the pressure hose and this many completed orders.
@export var yardimci_siparis_esigi: int = 0
@export var maas_yardimci: int = 0
@export var kira_dukkan: int = 0
## "Basınçlı hortum": the first payment can buy it.
@export var pressure_hose_price: int = 120
## Second wash bay (tap the plus on the empty pad).
@export var bay2_price: int = 600
## "Hızlı kurutma".
@export var fast_dryer_price: int = 450

@export_group("Akış")
## A new car arrives every N seconds while the entry queue has room.
@export var arrival_seconds: float = 4.5
## Cars that can wait at the entry; further arrivals drive past.
@export var max_waiting: int = 4
## Driving speed between slots (pixels per second on the 1080x1920 canvas).
@export var car_speed: float = 360.0

@export_group("Süreler (saniye)")
@export var foam_seconds: float = 5.0
@export var rinse_seconds: float = 6.0
## Rinse time multiplier once the pressure hose is owned (0.4 = 2.5x faster).
@export var pressure_hose_rinse_multiplier: float = 0.4
@export var phase_pause_seconds: float = 0.4
@export var dry_seconds: float = 6.0
## Dry time multiplier once "Hızlı kurutma" is owned.
@export var fast_dryer_multiplier: float = 0.3

@export_group("Yol düzeni (piksel, üstten görünüm)")
## Main lane (cars come down it) and the side lane of the second bay.
@export var lane_a_x: float = 414.0
@export var lane_b_x: float = 744.0
## Front waiting spot; further waiting spots stack upward by entry_gap.
@export var entry_front_y: float = 430.0
@export var entry_gap: float = 340.0
@export var bay_y: float = 900.0
## Dryer sits near the exit; its queue spot is beside it in the side lane.
@export var dryer_y: float = 1370.0
@export var spawn_y: float = -1000.0
@export var exit_y: float = 2350.0
## Car body size used for spacing checks.
@export var car_size: Vector2 = Vector2(200, 316)

@export_group("Köpük")
@export var foam_stamp_count: int = 34
@export var foam_stamp_scale: Vector2 = Vector2(1.2, 1.9)

@export_group("Araçlar (çapraz görünüm)")
## Arrival order, one entry per order: "model:colour". When the list ends it starts again.
## Models: hatchback, sehir_otomobili, servis_araci (colours: assets/izometrik/arac_modelleri.json).
@export var vehicle_order: PackedStringArray = PackedStringArray(["hatchback:mavi", "sehir_otomobili:mercan", "servis_araci:krem"])
## Mixed street: the first customer is vehicle_order[0]; every later one is drawn from all models and their colours
## (never the previous model, never the same colour twice in a row). Off: vehicle_order repeats as a list.
@export var vehicle_mix: bool = true
## Seed of the mixed order (same seed, same street).
@export var vehicle_mix_seed: int = 7
## Shops in Sakarya shown on the map counter (Dükkân n/3); the street stands do not count.
@export var harita_dukkan_hedef: int = 3
## Sakarya district map: [opening price, expected customer demand 1..5 stars] per district. Balance values (first
## proposal), all in this one setting. Adapazarı's price -1 = İlk Dükkân's own price (shop_price, unchanged).
## Cheap districts 2–3 stars; Adapazarı, Serdivan, Erenler dearer and 4 stars; Sapanca the dearest, 5 stars.
@export var harita_ilceleri: Dictionary = {
	"Adapazarı": [-1, 4], "Serdivan": [900, 4], "Erenler": [850, 4], "Sapanca": [1200, 5],
	"Arifiye": [600, 3], "Akyazı": [600, 3], "Hendek": [600, 3], "Karasu": [650, 3], "Kocaali": [550, 3],
	"Geyve": [550, 3], "Söğütlü": [500, 3], "Ferizli": [500, 3],
	"Karapürçek": [400, 2], "Kaynarca": [400, 2], "Pamukova": [450, 2], "Taraklı": [350, 2]}
## Rent contracts: "Dükkânı Aç" opens a contract card; signing takes the deposit and the first month's rent once,
## then the rent comes every kira_donemi_dakika active play minutes. Off (the game as before): the card shows the
## one-time opening price (shop_price for Adapazarı, harita_ilceleri for the others) and there is no rent.
@export var kira_sozlesmesi: bool = false
## Monthly rent per district (contracts on).
@export var aylik_kira: Dictionary = {}
## Deposit, in months of rent.
@export var depozito_ay: float = 1.0
@export var kira_donemi_dakika: float = 45.0
## Shown before amounts on the contract card and the rent notice ("₺" in the TL trial; empty = the game's banknote).
@export var para_simgesi: String = ""


## A district's contract: monthly rent, deposit and what is paid today.
func sozlesme(ilce: String) -> Dictionary:
	if kira_sozlesmesi:
		var kira := int(aylik_kira.get(ilce, 0))
		var dep := int(roundf(kira * depozito_ay))
		return {"kira": kira, "depozito": dep, "toplam": kira + dep}
	var fiyat := shop_price if ilce == "Adapazarı" else int((harita_ilceleri.get(ilce, [0, 1]) as Array)[0])
	if fiyat < 0:
		fiyat = shop_price
	return {"kira": 0, "depozito": 0, "toplam": fiyat}


func kira_donemi_sn() -> float:
	return kira_donemi_dakika * 60.0


## Second shop: seconds between customers (min, max) by the district's demand stars (1..5). More stars = more
## customers. İlk Dükkân in Adapazarı keeps its reputation-based gaps (reputation_gap_*).
@export var talep_gelis_araligi: Dictionary = {1: Vector2(16, 22), 2: Vector2(12, 17), 3: Vector2(9, 13), 4: Vector2(7, 10), 5: Vector2(4, 6)}


## Customer gap range for a district with this many demand stars.
func talep_araligi(yildiz: int) -> Vector2:
	var v = talep_gelis_araligi.get(clampi(yildiz, 1, 5), Vector2(9, 13))
	return v if v is Vector2 else Vector2(v[0], v[1])


## Demand stars of a district (harita_ilceleri).
func ilce_talep(ilce: String) -> int:
	var v: Array = harita_ilceleri.get(ilce, [0, 3])
	return clampi(int(v[1]), 1, 5)
## Driving speed in the diagonal view, metres per second.
@export var iso_car_speed: float = 5.0
## Foam stamps per car and their scale range.
@export var iso_foam_count: int = 12
@export var iso_foam_scale: Vector2 = Vector2(0.75, 1.0)

@export_group("Aşama 1 · Kaldırım")
## How long the worker takes for each job while walking around the car (seconds).
@export var kaldirim_foam_seconds: float = 9.0
## Rinse with the ordinary garden hose; with "Basınçlı hortum" it is multiplied by pressure_hose_rinse_multiplier.
@export var kaldirim_rinse_seconds: float = 8.0
@export var kaldirim_dry_seconds: float = 7.0
## Walking speed to and from the car (metres per second).
@export var kaldirim_walk_speed: float = 1.6
## After an order has left, the next customer arrives after a random wait in this range (seconds).
@export var customer_gap_seconds: Vector2 = Vector2(5.0, 10.0)

@export_group("Market")
## Purchase prices of the four products that stage 1 sells (bought once in this prototype).
@export var market_sampuan_price: int = 80
@export var market_jant_price: int = 100
@export var market_sunger_price: int = 60
@export var market_bez_price: int = 60
## Applicator sponge: foaming time multiplier. Microfibre cloth: drying time multiplier.
@export var sponge_foam_multiplier: float = 0.8
@export var cloth_dry_multiplier: float = 0.8
## Order satisfaction: base score and the bonus each product adds when it was really used on that order.
@export var satisfaction_base: int = 70
@export var satisfaction_sampuan: int = 10
@export var satisfaction_jant: int = 15
## Rainy day (prototype): a car that came in muddy and leaves clean adds this much satisfaction (total at most 100).
@export var satisfaction_camur: int = 5
## Share of the mud the water must have reached for "clean".
@export var camur_temiz_esigi: float = 0.8

@export_group("İtibar")
## İtibar = average satisfaction of the last N completed orders (all of them while there are fewer than N).
@export var reputation_window: int = 5
## At or above this the next customer comes within customer_gap_high_reputation.
@export var reputation_high_threshold: float = 85.0
## Below this the next customer comes within customer_gap_low_reputation.
## In between, and before the first review, the normal customer_gap_seconds (Aşama 1 group) is used.
@export var reputation_low_threshold: float = 70.0
@export var customer_gap_high_reputation: Vector2 = Vector2(4.0, 7.0)
@export var customer_gap_low_reputation: Vector2 = Vector2(8.0, 14.0)

@export_group("Aşama 2 · Mahalle Noktası")
## With the reputation at or above reputation_high_threshold and the waiting spot empty, the next customer
## arrives this many seconds after the current car's rinse starts, while that car is still being washed.
## A customer whose arrival is already planned keeps his time.
@export var early_arrival_after_rinse_seconds: Vector2 = Vector2(4.0, 7.0)
## Kurulama yardımcısı (Geliştir → Ekipman): opens once the pressure hose is owned and the reputation
## has reached reputation_high_threshold at least once.
@export var drying_helper_price: int = 300

@export_group("Aşama 3 · İlk Dükkân")
## "İlk dükkânı aç" (Geliştir → Ekipman, shown once the drying helper is owned). Paid once; the street's
## orders on site are finished first, then the game moves to the two-bay shop.
@export var shop_price: int = 800

@export_group("Oto yıkama makinesi (deneme)")
## Trial price of the automatic wash machine for one wash bay (only in the machine test scene for now).
@export var oto_makine_fiyat: int = 900
## The machine rolls over the car spraying foam (seconds), then back rinsing (seconds).
@export var makine_kopuk_saniye: float = 5.0
@export var makine_durulama_saniye: float = 4.5


## Income for one car where the game is now (street, with the helper, or in the shop).
func payout(in_shop: bool, with_helper: bool) -> int:
	if in_shop and payout_dukkan >= 0:
		return payout_dukkan
	if with_helper and payout_mahalle >= 0:
		return payout_mahalle
	return payout_per_car
