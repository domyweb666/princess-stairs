extends RefCounted
## 變大變小玩法：能力、特性的名字、說明、圖（tools/art/draw_size.py 產生）。順序照 size_rules.gd 的 Skill。

const Rules := preload("res://scripts/size/size_rules.gd")
const DIR := "res://assets/size/"
const SKILLS := [
	{"id": "rush", "name": "越砸越快", "text": "地板壓得更快，連砸更多分"},
	{"id": "pierce", "name": "一路砸穿", "text": "變大時從高處落下，直接砸穿"},
	{"id": "crumbs", "name": "碎磚蛋糕", "text": "每壓碎 5 塊，掉一個蛋糕"},
	{"id": "full", "name": "吃飽護盾", "text": "變大時吃蛋糕，多一層護盾"},
	{"id": "ghost", "name": "變小無敵", "text": "甩掉一層之後無敵 1 秒"},
	{"id": "graze", "name": "擦刺得分", "text": "貼著尖刺掉下去，加 5 分"},
	{"id": "bomb", "name": "裙子炸彈", "text": "甩掉的裙子會爆炸"},
	{"id": "loot", "name": "炸出蛋糕", "text": "踩死怪物、爆炸都會掉蛋糕"},
	{"id": "kid", "name": "裙子寶寶", "text": "甩掉的裙子跟著你撿蛋糕"},
	{"id": "guard", "name": "裙子擋刀", "text": "甩掉的裙子幫你擋一次"},
	{"id": "swap", "name": "瞬移裙子", "text": "再往下滑，瞬移到裙子那邊"},
	{"id": "slow", "name": "慢動作", "text": "甩掉一層之後慢動作"},
	{"id": "springy", "name": "彈簧不停", "text": "沾到彈簧就一直彈，彈了加分"},
	{"id": "wall", "name": "撞牆反彈", "text": "撞牆會彈開，每次加 2 分"},
	{"id": "thorns", "name": "不怕尖刺", "text": "踩過尖刺，8 秒不怕尖刺"},
	{"id": "snap", "name": "折斷尖刺", "text": "天花板尖刺，每 20 樓擋一次"},
	{"id": "gift", "name": "大蛋糕", "text": "馬上變到最大"},
]
const PAIRS := ["隕石流", "吃貨流", "刺客流", "炸彈流", "母子流", "換身流", "彈珠流", "刺蝟流"]
const PAIR_TEXT := ["一路砸到底！", "一直砸一直長！", "無敵時踩尖刺加 10 分！", "甩掉、炸開、吃回來！",
	"寶寶一隻擋一次！", "丟過去、慢慢看、再瞬移！", "整個人像彈珠！", "尖刺全都不怕！"]
const TRAITS := {
	Rules.Trait.SPRING: {"id": "trait_spring", "text": "沾到彈簧！下次落地會彈"},
	Rules.Trait.SPIKE: {"id": "trait_spike", "text": "沾到尖刺！碰到怪物換牠倒"},
	Rules.Trait.ICE: {"id": "trait_ice", "text": "沾到冰！變快但會滑"},
}


static func load_skills() -> Array:
	return SKILLS.map(func(s): return load(DIR + s.id + ".png"))


static func tex(name: String) -> Texture2D:
	return load(DIR + name + ".png")
