class_name Market
## Market products: ids, icons and the service that unlocks the later ones.
## Names, sizes and effect texts are translation keys (locale/ceviri.csv): <ID>_AD, <ID>_BOYUT, <ID>_ETKI.
## Prices and effect strengths live in config/wash_config.tres ("Market" group).
## Save ids are the product ids; the four stage-1 products are bought once and used automatically.

const SAMPUAN := "urun_cilali_sampuan"
const JANT := "urun_jant_temizleyici"
const SUNGER := "urun_uygulama_sungeri"
const BEZ := "urun_mikrofiber_bez"

## [id, icon, unlock service key ("" = sold in stage 1)]
const PRODUCTS := [
	[SAMPUAN, "cilali_sampuan", ""],
	[JANT, "jant_temizleyici", ""],
	[SUNGER, "uygulama_sungeri", ""],
	[BEZ, "mikrofiber_bez", ""],
	["urun_lastik_tampon", "lastik_tampon", "HIZMET_DIS_DETAY"],
	["urun_cam_suyu", "cam_suyu", "HIZMET_CAM"],
	["urun_torpido", "torpido_parlatici", "HIZMET_IC"],
	["urun_ic_temizleyici", "ic_temizleyici", "HIZMET_IC"],
	["urun_hizli_wax", "hizli_wax", "HIZMET_CILA"],
	["urun_kavun_koku", "kavun_koku", "HIZMET_IC"],
]


static func price(id: String, cfg: WashConfig) -> int:
	match id:
		SAMPUAN: return cfg.market_sampuan_price
		JANT: return cfg.market_jant_price
		SUNGER: return cfg.market_sunger_price
		BEZ: return cfg.market_bez_price
	return 0


static func info(id: String) -> Array:
	for p in PRODUCTS:
		if p[0] == id:
			return p
	return []


static func on_sale(id: String) -> bool:
	return str(info(id)[2]) == ""


static func icon(id: String) -> String:
	return "res://assets/market/%s.png" % info(id)[1]


## Translated product text: part is AD (name), BOYUT (size) or ETKI (effect).
static func text(id: String, part: String) -> String:
	return str(TranslationServer.translate("%s_%s" % [id.to_upper(), part]))


## The translated name of the service that unlocks the product ("" when it is sold now).
static func service(id: String) -> String:
	var k := str(info(id)[2])
	return "" if k == "" else str(TranslationServer.translate(k))
