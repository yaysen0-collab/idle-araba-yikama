class_name Gorevler
## The compact mission strip's missions, in order. Each reward can be taken once; Save keeps which were taken.
## Progress is read from what the save already records (orders done, equipment owned).

## [id, text key, icon (assets/arayuz), goal, coin reward, gem reward]
const LIST := [
	["ilk_yikama", "GOREV_ILK_YIKAMA", "gorev_araba.png", 1, 50, 0],
	["basincli_hortum", "GOREV_HORTUM", "gorev_hortum.png", 1, 60, 0],
	["bes_siparis", "GOREV_BES_SIPARIS", "gorev_siparis.png", 5, 150, 5],
]


## Coin rewards from the config (same order as LIST); empty = the values above.
static var odul_ayari: PackedInt32Array = PackedInt32Array()


static func coins(m: Array) -> int:
	var i := LIST.find(m)
	return odul_ayari[i] if i >= 0 and i < odul_ayari.size() else int(m[4])


static func progress(id: String) -> int:
	match id:
		"ilk_yikama": return mini(Save.orders_done, 1)
		"basincli_hortum": return 1 if Save.has(Save.PRESSURE_HOSE) else 0
		"bes_siparis": return mini(Save.orders_done, 5)
	return 0


static func get_mission(id: String) -> Array:
	for m in LIST:
		if m[0] == id:
			return m
	return []


static func done(id: String) -> bool:
	var m := get_mission(id)
	return not m.is_empty() and progress(id) >= int(m[3])


## The first mission whose reward has not been taken yet ([] when all are taken).
static func current() -> Array:
	for m in LIST:
		if not Save.mission_claimed(m[0]):
			return m
	return []


## Takes the reward once. False when the mission is not done or its reward was already taken.
static func claim(id: String) -> bool:
	var m := get_mission(id)
	if m.is_empty() or not done(id):
		return false
	return Save.claim_mission(id, coins(m), int(m[5]))
