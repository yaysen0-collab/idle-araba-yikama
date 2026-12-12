class_name Dukkanlar
extends RefCounted
## The player's shops in Sakarya while the game is open. İlk Dükkân (no 1, Adapazarı) and the second shop
## (no 2, the district the player chose) are two copies of the same shop scene, both running: the one in
## front is seen and touched, the other keeps washing and earning behind it. Switching only changes which one
## is in front, so an order in progress is never reset and never paid a second time.

const SHOP_SCENE := "res://scenes/asama3_ilk_dukkan.tscn"
## no -> the shop scene's root (asama1_kaldirim.gd)
static var liste := {}
## The shop in front.
static var aktif := 1
## Every order paid by any shop since the game started (test ledger: balance changes are checked against it).
static var gelir_toplam := 0
static var odeme_sayisi := 0


static func kaydet(n: Node) -> void:
	var no: int = n.dukkan_no
	liste[no] = n
	n.tree_exiting.connect(func():
		if liste.get(no) == n:
			liste.erase(no))


## Opens the second shop's scene next to the first one (it starts behind unless it is the active one).
static func ikinci_ac(from: Node) -> void:
	ac(2, from)


## Opens shop no (2 or 3) as another copy of the shop scene next to İlk Dükkân.
static func ac(no: int, from: Node) -> void:
	if liste.has(no) or no < 2:
		return
	var n: Node = load(SHOP_SCENE).instantiate()
	n.set("dukkan_no", no)
	n.name = "IkinciDukkan" if no == 2 else "UcuncuDukkan"
	from.get_tree().root.add_child.call_deferred(n)


static func gec(no: int) -> void:
	if not liste.has(no):
		return
	aktif = no
	for k in liste:
		liste[k].set_aktif(k == no)
	Save.aktif_dukkan = no
	Save.save_game()
	print("[KM] dukkan_gecis aktif=%d ilce=%s" % [no, ilce(no)])


static func ilce(no: int) -> String:
	return "Adapazarı" if no == 1 else Save.dukkan_ilce(no)


static func gelir_kaydet(tutar: int) -> void:
	gelir_toplam += tutar
	odeme_sayisi += 1
