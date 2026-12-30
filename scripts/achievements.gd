extends RefCounted
## 成就：清單、一局裡的計數、結算時看拿到哪幾個。不碰畫面、不碰檔案，模擬測試也呼叫它。
## 加一個成就：LIST 加一行，stat 用 finish() 裡算的名字，再到 tools/art/draw_badges.py 加同名的徽章圖。
## 門檻是照模擬玩家的結果訂的，量法見 tools/lab/achievement_rates.gd。
## 有寫 "mode": "stomp" 的是踩怪連擊專用，另外算、另外一頁；沒寫的是原本玩法的。連續墜落沒有成就。
## 單純下樓梯沒有怪物和道具，只用原本那頁裡做得到的那幾個（PURE），拿過的照算。

const Rules := preload("res://scripts/rules/stairs_rules.gd")

const EARLY_FLOOR := 5          # 「出師不利」：不到這一樓就掉一條命
const NEAR_FLOORS := 3          # 「就差一點」：離紀錄幾樓以內
const NEAR_MIN_BEST := 20       # 紀錄太低時差一點很容易，不算
const POWER_KINDS := 6          # 休息層有幾種能力（寶石不算）

## tier：1 銅 2 銀 3 金。順序就是成就頁的排法（一排 3 個）
const LIST := [
	{"id": "floor10", "name": "暖身結束", "desc": "下到第 10 樓", "tier": 1, "stat": "best", "goal": 10},
	{"id": "floor31", "name": "好燙好燙", "desc": "下到第 31 樓的熔岩深處", "tier": 1, "stat": "best", "goal": 31},
	{"id": "floor75", "name": "停不下來", "desc": "下到第 75 樓", "tier": 2, "stat": "best", "goal": 75},
	{"id": "floor100", "name": "百樓公主", "desc": "下到第 100 樓", "tier": 2, "stat": "best", "goal": 100},
	{"id": "floor150", "name": "地心住戶", "desc": "下到第 150 樓", "tier": 3, "stat": "best", "goal": 150},
	{"id": "floor200", "name": "還沒到底", "desc": "下到第 200 樓", "tier": 3, "stat": "best", "goal": 200},
	{"id": "stomp1", "name": "踩扁了", "desc": "第一次踩死怪物", "tier": 1, "stat": "total_kills", "goal": 1},
	{"id": "stomp5", "name": "連環踩", "desc": "同一局踩死 5 隻怪物", "tier": 2, "stat": "run_kills", "goal": 5},
	{"id": "stomp100", "name": "怪物怕你", "desc": "總共踩死 100 隻怪物", "tier": 3, "stat": "total_kills", "goal": 100},
	{"id": "geared", "name": "全副武裝", "desc": "頭盔和鐵靴同時穿在身上", "tier": 2, "stat": "geared", "goal": 1},
	{"id": "saved", "name": "頭好硬", "desc": "頭盔破掉之後再下 20 樓", "tier": 2, "stat": "after_helmet", "goal": 20},
	{"id": "bare", "name": "什麼都不撿", "desc": "不吃道具，下到第 75 樓", "tier": 3, "stat": "bare_floor", "goal": 75},
	{"id": "early", "name": "出師不利", "desc": "不到第 5 樓就掉一條命", "tier": 1, "stat": "early", "goal": 1},
	{"id": "near", "name": "就差一點", "desc": "差 3 樓以內沒破紀錄", "tier": 1, "stat": "near", "goal": 1},
	{"id": "total2000", "name": "腳很痠", "desc": "總共下了 2000 樓", "tier": 2, "stat": "total_floors", "goal": 2000},
	{"id": "s_floor10", "mode": "stomp", "name": "越踩越深", "desc": "下到第 10 樓", "tier": 1, "stat": "s_floor", "goal": 10},
	{"id": "s_floor20", "mode": "stomp", "name": "中場休息", "desc": "下到第 20 樓的休息層", "tier": 1, "stat": "s_floor", "goal": 20},
	{"id": "s_floor40", "mode": "stomp", "name": "腳不沾地", "desc": "下到第 40 樓", "tier": 2, "stat": "s_floor", "goal": 40},
	{"id": "s_floor70", "mode": "stomp", "name": "深不見底", "desc": "下到第 70 樓", "tier": 3, "stat": "s_floor", "goal": 70},
	{"id": "s_floor100", "mode": "stomp", "name": "地球背面", "desc": "下到第 100 樓", "tier": 3, "stat": "s_floor", "goal": 100},
	{"id": "s_clean", "mode": "stomp", "name": "毫髮無傷", "desc": "護盾頭盔沒破，下到第 30 樓", "tier": 2, "stat": "s_clean", "goal": 30},
	{"id": "s_chain3", "mode": "stomp", "name": "閃閃發光", "desc": "一串踩到 3 隻", "tier": 1, "stat": "s_chain", "goal": 3},
	{"id": "s_chain5", "mode": "stomp", "name": "停不了腳", "desc": "一串踩到 5 隻", "tier": 2, "stat": "s_chain", "goal": 5},
	{"id": "s_chain8", "mode": "stomp", "name": "空中飛人", "desc": "一串踩到 8 隻", "tier": 3, "stat": "s_chain", "goal": 8},
	{"id": "s_smash", "mode": "stomp", "name": "尖刺剋星", "desc": "同一局踩碎 2 塊尖刺", "tier": 2, "stat": "s_smash", "goal": 2},
	{"id": "s_run", "mode": "stomp", "name": "大掃除", "desc": "同一局踩死 8 隻怪物", "tier": 2, "stat": "s_run_kills", "goal": 8},
	{"id": "s_kills", "mode": "stomp", "name": "怪物搬家", "desc": "總共踩死 500 隻怪物", "tier": 3, "stat": "s_kills", "goal": 500},
	{"id": "s_max", "mode": "stomp", "name": "越練越強", "desc": "同一局把一種能力練到 2 級", "tier": 2, "stat": "s_max", "goal": 2},
	{"id": "s_all", "mode": "stomp", "name": "每種都要", "desc": "六種能力全部拿過", "tier": 2, "stat": "s_kinds", "goal": 6},
	{"id": "s_lost", "mode": "stomp", "name": "太貪心了", "desc": "串到 3 隻，還沒落地就受傷", "tier": 1, "stat": "s_lost", "goal": 3},
]
const PURE := ["floor10", "floor31", "floor75", "floor100", "floor150", "floor200", "early", "near", "total2000"]
## 會一局一局累積的，成就頁和「下一個成就」可以畫進度條
const COUNTED := ["best", "total_kills", "total_floors", "s_floor", "s_kills", "s_kinds"]

var _geared := false
var _helmet_broke_at := -1
var _hurt_at := -1               # 第一次掉命在幾樓
var _chain := 0                  # 這一拍之前這一串有幾隻
var _lost_chain := 0             # 沒領到就沒了的那串，最長幾隻


## 每一拍 rules.step() 之後呼叫
func watch(rules: Rules) -> void:
	if rules.helmet and rules.boots_left > 0:
		_geared = true
	if _hurt_at < 0 and rules.hp_lost > 0 and rules.hp < rules.full_hp:
		_hurt_at = rules.floor_count()
	if rules.stomp:
		if _hurt_at < 0 and rules.events.any(func(e): return e[0] in ["save", "helmet"]):     # 只有一條命：護盾、頭盔擋掉也算受過傷
			_hurt_at = rules.floor_count()
		if rules.events.any(func(e): return e[0] == "lost"):
			_lost_chain = maxi(_lost_chain, _chain)
		_chain = rules.chain
	if _helmet_broke_at < 0:
		for e in rules.events:
			if e[0] == "helmet":
				_helmet_broke_at = rules.floor_count()


## 一局結束：把這局加進 store 的總數、更新最高紀錄，回傳這局的結果給結算頁。
## 回傳 {"floor", "old_best", "record", "kills", "items", "seconds", "death", "got": [剛拿到的成就 id]}
func finish(rules: Rules, store: RefCounted) -> Dictionary:
	var f: int = rules.floor_count()
	var old_best: int = store.pure_best if rules.pure else store.best
	if rules.pure:
		store.pure_best = maxi(old_best, f)
	else:
		store.best = maxi(old_best, f)
	store.totals.games += 1
	store.totals.floors += f
	store.totals.kills += rules.kills
	var mode := "pure" if rules.pure else "classic"
	var v := stats(store, mode)
	v.run_kills = rules.kills
	v.geared = int(_geared)
	v.after_helmet = f - _helmet_broke_at if _helmet_broke_at >= 0 else 0
	v.bare_floor = f if rules.items_got == 0 else 0
	v.early = int(_hurt_at >= 0 and _hurt_at < EARLY_FLOOR)
	v.near = int(old_best >= NEAR_MIN_BEST and f <= old_best and old_best - f <= NEAR_FLOORS)
	var got := _award(store, v, mode)
	return {"floor": f, "old_best": old_best, "record": f > old_best, "kills": rules.kills, "items": rules.items_got,
		"seconds": rules.tick / 60, "death": rules.death, "got": got}


## 踩怪連擊的一局結束：更新這個玩法自己的累計，回傳剛拿到的成就 id
func finish_stomp(rules: Rules, store: RefCounted) -> Array:
	var f: int = rules.floor_count()
	store.stomp.floor = maxi(store.stomp.floor, f)
	store.stomp.kills += rules.kills
	var top := 0
	for id in POWER_KINDS:
		top = maxi(top, rules.powers[id])
		if rules.powers[id] > 0:
			store.stomp.powers |= 1 << id
	var v := stats(store)
	v.s_clean = _hurt_at if _hurt_at >= 0 else f
	v.s_chain = rules.best_chain
	v.s_smash = rules.smashes
	v.s_run_kills = rules.kills
	v.s_max = top
	v.s_lost = _lost_chain
	return _award(store, v, "stomp")


static func _award(store: RefCounted, v: Dictionary, mode: String) -> Array:
	var got := []
	for a in of(mode):
		if not store.got.has(a.id) and int(v[a.stat]) >= int(a.goal):
			got.append(a.id)
			store.got[a.id] = true
			store.unseen[a.id] = true
	return got


## 這個玩法看哪一頁成就：踩怪連擊、單純下樓梯有自己的，其他都看原本的
static func page(mode: String) -> String:
	return mode if mode in ["stomp", "pure"] else "classic"


static func of(mode: String) -> Array:
	if mode == "pure":
		return LIST.filter(func(a): return a.id in PURE)
	return LIST.filter(func(a): return a.get("mode", "classic") == page(mode))


static func got_in(store: RefCounted, mode: String) -> int:
	return of(mode).filter(func(a): return store.got.has(a.id)).size()


static func unseen_in(store: RefCounted, mode: String) -> bool:
	return of(mode).any(func(a): return store.unseen.has(a.id))


static func stats(store: RefCounted, mode: String = "classic") -> Dictionary:
	var kinds := 0
	for id in POWER_KINDS:
		kinds += store.stomp.powers >> id & 1
	return {"best": store.pure_best if mode == "pure" else store.best, "total_kills": store.totals.kills, "total_floors": store.totals.floors,
		"s_floor": store.stomp.floor, "s_kills": store.stomp.kills, "s_kinds": kinds}


static func find(id: String) -> Dictionary:
	for a in LIST:
		if a.id == id:
			return a
	return {}


## 還沒拿到、數得出進度的成就裡，完成比例最高的那個；都拿完了回傳空的
static func next_goal(store: RefCounted, mode: String) -> Dictionary:
	var v := stats(store, mode)
	var pick := {}
	var top := -1.0
	for a in of(mode):
		if store.got.has(a.id) or not a.stat in COUNTED:
			continue
		var share: float = float(v[a.stat]) / a.goal
		if share > top:
			top = share
			pick = a
	return pick


## 加成就系統之前就有紀錄的人：樓層成就直接補給他，不跳通知
static func backfill(store: RefCounted) -> void:
	for a in LIST:
		if a.stat == "best" and store.best >= a.goal:
			store.got[a.id] = true
