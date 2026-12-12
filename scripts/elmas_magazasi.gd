extends Node
## Autoload "Magaza": one consumable gem pack, bought with real money through the App Store (StoreKit).
## Rules:
##  - a successful transaction adds the gems once (Save keeps the transaction ids), then it is finished;
##  - cancelled, pending or failed transactions add nothing;
##  - the price text comes from the store, already localized (never built here);
##  - live sales stay off: the pack is offered only when the project setting oyun/elmas_satisi_canli is true,
##    or in a test environment (App Store sandbox / TestFlight, or the desktop test store).
## The store itself is a backend object; the iOS StoreKit backend is added with the chosen plugin.
## Desktop test store (no money involved): --magaza-test=basarili|iptal|bekliyor|hata|tekrar

signal durum_degisti

const URUN := "com.idlearabayikama.app.elmas_paketi_1"
const ELMAS := 50
const CANLI_AYAR := "oyun/elmas_satisi_canli"

## "" (no store), "hazirlaniyor", "hazir", "satin_aliniyor", "bekliyor", "iptal", "hata", "tamam"
var durum := ""
var fiyat_metni := ""
var son_mesaj_anahtari := ""
var _arka: Object = null
var _test_ortami := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--magaza-test="):
			_arka = SahteMagaza.new(a.substr(14))
			_test_ortami = true
	if _arka == null:
		_arka = _ios_arka()
	if _arka == null:
		print("[KM] magaza: mağaza yok (bu platformda StoreKit bağlı değil)")
		return
	_arka.urun_geldi.connect(_urun_geldi)
	_arka.islem.connect(_islem)
	if not _test_ortami and _arka.has_method("test_ortami"):
		_test_ortami = _arka.test_ortami()
	print("[KM] magaza: arka=%s test_ortami=%s canli=%s etkin=%s" % [_arka.get_class() if not _arka.get_script() else "sahte", _test_ortami, canli(), etkin()])
	if etkin():
		durum = "hazirlaniyor"
		_arka.urun_iste(URUN)


## The StoreKit backend for iOS, from the chosen plugin (none yet: the pack stays hidden on the phone).
func _ios_arka() -> Object:
	return null


func canli() -> bool:
	return bool(ProjectSettings.get_setting(CANLI_AYAR, false))


## The pack is shown only when sales are live or this is a test environment, and the store answered.
func etkin() -> bool:
	return _arka != null and (canli() or _test_ortami)


func satin_al() -> void:
	if not etkin() or durum in ["satin_aliniyor", "hazirlaniyor"] or fiyat_metni == "":
		return
	durum = "satin_aliniyor"
	son_mesaj_anahtari = ""
	print("[KM] magaza: satın alma başladı urun=%s fiyat=%s" % [URUN, fiyat_metni])
	durum_degisti.emit()
	_arka.satin_al(URUN)


func _urun_geldi(urun: String, yerel_fiyat: String) -> void:
	if urun != URUN:
		return
	fiyat_metni = yerel_fiyat
	durum = "hazir" if yerel_fiyat != "" else "hata"
	print("[KM] magaza: urun=%s yerel_fiyat=%s" % [urun, yerel_fiyat])
	durum_degisti.emit()


## One transaction update from the store: {durum: basarili|iptal|bekliyor|hata, islem_id, urun}.
func _islem(sonuc: Dictionary) -> void:
	var d := str(sonuc.get("durum", "hata"))
	var tid := str(sonuc.get("islem_id", ""))
	var urun := str(sonuc.get("urun", ""))
	match d:
		"basarili":
			if urun == URUN and tid != "":
				var yeni := Save.credit_purchase(tid, urun, ELMAS)
				# finish only after the gems are saved; a redelivered transaction is finished without adding again
				_arka.bitir(tid)
				# a redelivery right after the success keeps the success message
				if yeni or durum != "tamam":
					son_mesaj_anahtari = "MAGAZA_TAMAM" if yeni else "MAGAZA_ZATEN"
				durum = "tamam"
			else:
				durum = "hata"
				son_mesaj_anahtari = "MAGAZA_HATA"
		"iptal":
			durum = "hazir"
			son_mesaj_anahtari = "MAGAZA_IPTAL"
		"bekliyor":
			durum = "bekliyor"
			son_mesaj_anahtari = "MAGAZA_BEKLIYOR"
		_:
			durum = "hazir" if fiyat_metni != "" else "hata"
			son_mesaj_anahtari = "MAGAZA_HATA"
	print("[KM] magaza: islem durum=%s islem=%s urun=%s -> %s elmas=%d" % [d, tid, urun, son_mesaj_anahtari, Save.gems])
	durum_degisti.emit()


## Desktop test store: answers like StoreKit would, with a fixed outcome. Nothing is charged.
class SahteMagaza extends RefCounted:
	signal urun_geldi(urun: String, yerel_fiyat: String)
	signal islem(sonuc: Dictionary)
	var sonuc := "basarili"
	var _sayac := 0
	var bitenler: Array = []

	func _init(s: String) -> void:
		sonuc = s

	func urun_iste(urun: String) -> void:
		(func(): urun_geldi.emit(urun, "TEST · 49,99")).call_deferred()

	func satin_al(urun: String) -> void:
		_sayac += 1
		var tid := "test-%d" % _sayac
		var d := "basarili" if sonuc == "tekrar" else sonuc
		(func():
			islem.emit({"durum": d, "islem_id": tid, "urun": urun})
			if sonuc == "tekrar":
				# the store delivers the same transaction again (as after a crash before finishing)
				islem.emit({"durum": "basarili", "islem_id": tid, "urun": urun})).call_deferred()

	func bitir(tid: String) -> void:
		bitenler.append(tid)
		print("[KM] magaza: islem bitirildi %s" % tid)
