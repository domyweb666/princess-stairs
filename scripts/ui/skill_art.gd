extends RefCounted
## 寶石升級玩法的能力：名字、說明、派別的顏色、圖示（tools/art/draw_skills.py 產生），遊戲畫面、選卡、結算頁共用。
## 順序照 stairs_rules.gd 的 Skill。說明裡的數字都從 Rules 的常數讀，調數字不用改這裡。

const Rules := preload("res://scripts/rules/stairs_rules.gd")
const S := Rules.Skill
const IDS := ["lunch", "munch", "burp", "shard", "crown", "tooth", "ice", "pull", "haste", "spiky", "feast", "brittle", "heart", "gift"]
const NAMES := ["小怪便當", "吃個不停", "打嗝", "尖刺回敬", "刺刺皇冠", "牙齒平台", "冰凍魔法", "寶石飛來", "急急魔力",
	"刺刺便當", "冰鎮大餐", "脆脆冰刺", "愛心", "寶石袋"]
const FLOW_NAMES := ["餵食", "扎嘴", "魔法"]
## 派別的顏色：餵食＝草綠、扎嘴＝尖刺的橘、魔法＝寶石的青。金色留給經驗條和集滿
const FLOW_COLS := [Color("a7f070"), Color("ef7d57"), Color("73eff7")]
const C_OFF := Color("333c57")
const C_NEW := Color("ffcd75")


static func title(id: int) -> String:
	return NAMES[id]


## 這個能力在 level 級做什麼，一行。愛心、寶石袋沒有等級
static func effect(id: int, level: int) -> String:
	var lv := clampi(level, 1, maxi(Rules.max_level(id), 1))
	match id:
		S.LUNCH:
			return "踩死小怪餵大嘴，牠會嚼 %s 秒" % _secs(Rules.LUNCH_TICKS[lv])
		S.MUNCH:
			return "邊嚼邊餵，多嚼一下還吐 %d 顆寶石" % Rules.MUNCH_GEMS[lv]
		S.BURP:
			return "餵 %d 隻，牠打一個大嗝往上退" % Rules.BURP_EVERY[lv]
		S.SHARD:
			return "踩碎尖刺扎牠！%s%d 樓補 1 次" % ["存 %d 次，" % Rules.CRUSH_CAP[lv] if Rules.CRUSH_CAP[lv] > 1 else "每 ", Rules.CRUSH_FLOORS[lv]]
		S.CROWN:
			return "被咬換牠掉牙！頭上可以疊 %d 頂" % lv if lv > 1 else "被咬換牠掉牙！踩碎 %d 塊尖刺補一頂" % Rules.CROWN_EVERY
		S.TOOTH:
			return "扎下來的牙齒卡在半路，可以站 %s 秒" % _secs(Rules.TOOTH_LIFE[lv])
		S.ICE:
			return "吃滿 %d 顆寶石，大嘴凍住 %s 秒" % [Rules.MANA_NEED[0], _secs(Rules.ICE_TICKS[lv])]
		S.PULL:
			return "凍住時寶石飛向你" + ("，還能存一半魔力" if lv > 1 else "")
		S.HASTE:
			return "吃滿 %d 顆就冰凍，空中一顆算兩顆" % Rules.MANA_NEED[lv]
		S.SPIKY:
			return "尖刺插上小怪，牠吞了會噎到"
		S.FEAST:
			return "凍住時餵牠，一隻算 %d 隻" % Rules.FEAST_MOBS
		S.BRITTLE:
			return "大嘴凍住時，尖刺隨便踩"
		S.HEART:
			return "補 1 條命"
		S.GIFT:
			return "多拿 %d 顆寶石去換衣服" % Rules.GIFT_BAG
	return ""


## 這一派集滿有什麼好處，一行
static func full_effect(flow: int) -> String:
	match flow:
		Rules.Flow.FEED:
			return "每餵 %d 隻，牠就吃撐睡著" % Rules.SLEEP_EVERY
		Rules.Flow.STAB:
			return "牠牙齒掉光，咬到也不痛"
		Rules.Flow.MAGIC:
			return "冰融化時炸開，小怪和尖刺變寶石"
	return ""


## 升級牌上的效果：牌很窄，一行最多五個字、最多四行，先斷好行，數字和單位放在同一行。照 prototypes/flows/flows.js 的卡片字
static func card_effect(id: int, level: int) -> PackedStringArray:
	var lv := clampi(level, 1, maxi(Rules.max_level(id), 1))
	match id:
		S.LUNCH:
			return ["踩死小怪", "飛進牠嘴裡", "牠會停下來", "慢慢嚼"] if lv == 1 else ["嚼得更久", "一隻 %s 秒" % _secs(Rules.LUNCH_TICKS[lv])]
		S.MUNCH:
			return ["還在嚼時", "再餵一隻", "嚼更久還吐", "%d 顆寶石" % Rules.MUNCH_GEMS[lv]] if lv == 1 else ["連著餵", "一次吐", "%d 顆寶石" % Rules.MUNCH_GEMS[lv]]
		S.BURP:
			return ["餵 %d 隻" % Rules.BURP_EVERY[lv], "牠打個大嗝", "往上退", "一大段"] if lv == 1 else ["餵 %d 隻" % Rules.BURP_EVERY[lv], "就打嗝"]
		S.SHARD:
			var refill := "%d 樓補 1 次" % Rules.CRUSH_FLOORS[lv]
			return ["踩碎尖刺", "不受傷！", "碎片扎牠", refill] if lv == 1 else ["可以存 %d 次" % Rules.CRUSH_CAP[lv], refill]
		S.CROWN:
			return ["被咬不痛", "換牠掉牙", "踩碎 %d 塊" % Rules.CROWN_EVERY, "尖刺補一頂"] if lv == 1 else ["刺刺皇冠", "可以疊 %d 頂" % lv]
		S.TOOTH:
			return ["扎牠會掉牙", "牙齒卡半路", "可以站上去"] if lv == 1 else ["牙齒更大顆", "卡 %s 秒" % _secs(Rules.TOOTH_LIFE[lv])]
		S.ICE:
			return ["寶石當魔力", "吃滿 %d 顆" % Rules.MANA_NEED[0], "大嘴就凍住"] if lv == 1 else ["凍得更久", "一次 %s 秒" % _secs(Rules.ICE_TICKS[lv])]
		S.PULL:
			return ["大嘴凍住時", "寶石一顆顆", "飛向你"] if lv == 1 else ["飛來的寶石", "也算一半", "魔力"]
		S.HASTE:
			return ["吃滿 %d 顆" % Rules.MANA_NEED[lv], "就放冰凍", "空中的寶石", "一顆算兩顆"] if lv == 1 else ["吃滿 %d 顆" % Rules.MANA_NEED[lv], "就放"]
		S.SPIKY:
			return ["踩碎的尖刺", "插上小怪", "牠吞了", "會噎到"]
		S.FEAST:
			return ["凍住時餵牠", "一隻", "算 %d 隻" % Rules.FEAST_MOBS]
		S.BRITTLE:
			return ["大嘴凍住時", "尖刺隨便踩", "一踩就碎"]
		S.HEART:
			return ["補 1 條命"]
		S.GIFT:
			return ["%d 顆寶石" % Rules.GIFT_BAG, "去換衣服"]
	return []


## 升級牌上的集滿效果，兩行
static func card_full(flow: int) -> PackedStringArray:
	match flow:
		Rules.Flow.FEED:
			return ["牠會吃撐", "睡著"]
		Rules.Flow.STAB:
			return ["牠牙齒掉光", "咬了不痛"]
		Rules.Flow.MAGIC:
			return ["冰會炸開", "怪和刺"]
	return []


## 選到之後寫在畫面上的兩行字
static func got_text(id: int, level: int) -> String:
	return "%s%s！\n%s" % [title(id), " %d 級" % level if level > 1 else "", effect(id, level)]


## 拍數換成秒：整數就不寫小數點
static func _secs(ticks: int) -> String:
	return str(ticks / 60) if ticks % 60 == 0 else "%.1f" % (ticks / 60.0)


## 圖示：[亮的, 暗的]
static func load_tex() -> Array:
	var out := []
	for name in IDS:
		out.append([load("res://assets/items/skill_%s.png" % name), load("res://assets/items/skill_%s_off.png" % name)])
	return out


## 等級點：total 格，前 lit 格是 col，第 next 格（從 0 算，-1 = 沒有）是即將升到的，畫成金色。at 是整排的上緣中心
static func pips(on: CanvasItem, at: Vector2, total: int, lit: int, col: Color, next: int = -1, w: float = 9.0) -> void:
	var step := w + 3.0
	var x := roundf((at.x - (total * step - 3.0) / 2.0) / 3.0) * 3.0
	for i in total:
		on.draw_rect(Rect2(x + i * step, at.y, w, 6), C_NEW if i == next else (col if i < lit else C_OFF))


## 合體卡沒有等級，下面兩小格是哪兩派合的
static func combo_pips(on: CanvasItem, at: Vector2, id: int) -> void:
	var cols := combo_cols(id)
	var x := roundf((at.x - 10.5) / 3.0) * 3.0
	for i in 2:
		on.draw_rect(Rect2(x + i * 12.0, at.y, 9, 6), cols[i])


## 合體卡是哪兩派合的：兩派的代號、顏色
static func combo_flows(id: int) -> Array:
	return Rules.COMBO_OF[id].map(func(s: int) -> int: return Rules.flow_of(s))


static func combo_cols(id: int) -> Array:
	return combo_flows(id).map(func(f: int) -> Color: return FLOW_COLS[f])
