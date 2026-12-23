extends RefCounted
## 休息層能力的名字、說明、圖示（tools/art/draw_powers.py 產生），遊戲畫面和結算頁共用。順序照 stairs_rules.gd 的 Power。

const Rules := preload("res://scripts/rules/stairs_rules.gd")
const C_ON := Color("73eff7")
const C_OFF := Color("333c57")
const C_NEW := Color("ffcd75")
## text 是第一次拿到寫的，up 是升級寫的；有 %d 的地方填現在幾級，寶石加倍另外乘 GEMS_MORE。護盾的 60 樓是 SAVE_EVERY 個休息層
const LIST := [
	{"id": "float", "name": "飄更久", "text": "踩完怪飄著慢慢掉", "up": "飄得更久，掉得更慢"},
	{"id": "blast", "name": "踩怪爆炸", "text": "踩怪順便炸掉旁邊 %d 個尖刺或怪物", "up": "一次最多炸掉旁邊 %d 個"},
	{"id": "wide", "name": "大腳", "text": "差一點也踩得到，天花板退一下", "up": "踩得到更遠，天花板退更多"},
	{"id": "crush", "name": "踩碎尖刺", "text": "沒發光也踩得碎 %d 塊尖刺", "up": "沒發光最多踩碎 %d 塊尖刺"},
	{"id": "gems", "name": "寶石加倍", "text": "落地領獎，一隻多給 %d 顆寶石", "up": "落地領獎，一隻多給 %d 顆寶石"},
	{"id": "save", "name": "護盾", "text": "受傷先擋 %d 次，每 60 樓補 1 次", "up": "多擋 1 次，最多存 %d 次"},
	{"id": "gift", "name": "寶石 %d 顆", "text": "能力都滿了，拿寶石！", "up": ""},
]


static func title(id: int) -> String:
	return LIST[id].name % Rules.GIFT_GEMS if id == Rules.Power.GIFT else LIST[id].name


## 拿到的時候寫的兩行字
static func got_text(id: int, level: int) -> String:
	if id == Rules.Power.GIFT:
		return LIST[id].text
	var text: String = LIST[id].up if level > 1 else LIST[id].text
	return "%s%s！\n%s" % [title(id), " %d 級" % level if level > 1 else "", text % (level * (Rules.GEMS_MORE if id == Rules.Power.GEMS else 1)) if "%d" in text else text]


## 圖示：[亮的, 暗的]。沒有次數的能力不會暗，兩張一樣
static func load_tex() -> Array:
	var out := []
	for p in LIST:
		var on: Texture2D = load("res://assets/items/power_%s.png" % p.id)
		var off := "res://assets/items/power_%s_off.png" % p.id
		out.append([on, load(off) if ResourceLoader.exists(off) else on])
	return out


## 等級點：total 格，前 lit 格亮，第 next 格（從 0 算，-1 = 沒有）是即將升到的，另外上色。at 是整排的上緣中心
static func pips(on: CanvasItem, at: Vector2, total: int, lit: int, next: int = -1, w: float = 9.0) -> void:
	var step := w + 3.0
	var x := roundf((at.x - (total * step - 3.0) / 2.0) / 3.0) * 3.0
	for i in total:
		on.draw_rect(Rect2(x + i * step, at.y, w, 6), C_NEW if i == next else (C_ON if i < lit else C_OFF))
