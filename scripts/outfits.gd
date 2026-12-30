extends RefCounted
## 公主的衣服：清單、價錢、拿圖。穿哪套，踩怪連擊開局就帶那個能力 1 級（占一個名額）；另外兩種玩法只換外觀。寶石存在 save_store.gd。
## 價錢照模擬收入訂：第一套一兩局，全部 7810 顆。訂價時平均一局新手 77 顆、一般 195；後來護盾、爆炸、踩碎尖刺調弱，一般大約剩 140 到 170；改成一條命（難度表 v6）後一局很短，加上樓層的份大約 10 到 17 顆，照遊玩時間算跟以前差不多，價錢沒動。
## 加一套：LIST 加一行，再到 tools/art/draw_hero.py 的 OUTFITS 加同名的配色和帽子，重跑、匯入。
## 藍洋裝用 assets/player/ 原本一格一張的圖；其他一套一張大圖 assets/player/outfits/<id>.png，
## 欄照 FRAMES、列照 WEARS，每格 CELL × CELL，腳底貼齊格子底邊（比原本的 20 高，帽子才放得下）。

const Power := preload("res://scripts/rules/stairs_rules.gd").Power
const NO_POWER := -1
const ANY_POWER := -2           # 每局隨機一種
const FIRST := "blue"
const FLOOR_GEMS := 1           # 只有一條命的玩法（踩怪連擊）：結算時每下一樓另外給幾顆。一局才踩兩三隻，光靠怪物永遠換不到衣服。單純下樓梯沒有寶石可以吃，也是照樓層給
const LIST := [
	{"id": "blue", "name": "藍洋裝", "price": 0, "power": NO_POWER},
	{"id": "frog", "name": "青蛙裝", "price": 60, "power": Power.WIDE},
	{"id": "bunny", "name": "兔子裝", "price": 200, "power": Power.FLOAT},
	{"id": "bee", "name": "蜜蜂裝", "price": 450, "power": Power.CRUSH},
	{"id": "santa", "name": "聖誕裝", "price": 800, "power": Power.GEMS},
	{"id": "ice", "name": "冰雪裝", "price": 1300, "power": Power.SAVE},
	{"id": "witch", "name": "女巫裝", "price": 2000, "power": Power.BLAST},
	{"id": "gold", "name": "黃金裝", "price": 3000, "power": ANY_POWER},
]
const FRAMES := ["idle_0", "idle_1", "run_0", "run_1", "run_2", "run_3", "fall_0", "fall_1", "bounce_0", "dying_0", "dying_1", "dying_2"]
const WEARS := ["", "_h", "_b", "_hb"]     # 普通、頭盔、鐵靴、兩個都有；dying 只有普通版
const CELL := 24


static func has(id: String) -> bool:
	return LIST.any(func(o): return o.id == id)


static func find(id: String) -> Dictionary:
	for o in LIST:
		if o.id == id:
			return o
	return LIST[0]


## 穿這套開局帶哪個能力，沒有就回傳 NO_POWER。隨機的只看這局的 seed
static func start_power(id: String, run_seed: int) -> int:
	var p: int = find(id).power
	return posmod(hash(run_seed), Power.GIFT) if p == ANY_POWER else p


## 還沒有的衣服裡最便宜的；都有了回傳空的
static func next(owned: Dictionary) -> Dictionary:
	var pick := {}
	for o in LIST:
		if not owned.has(o.id) and (pick.is_empty() or o.price < pick.price):
			pick = o
	return pick


## 某套衣服的某一格，例如 tex("frog", "run_2", "_h")
static func tex(id: String, frame: String, wear: String = "") -> Texture2D:
	if id == FIRST:
		return load("res://assets/player/%s%s.png" % [frame, wear])
	var one := AtlasTexture.new()
	one.atlas = load("res://assets/player/outfits/%s.png" % id)
	one.region = Rect2(FRAMES.find(frame) * CELL, WEARS.find(wear) * CELL, CELL, CELL)
	return one
