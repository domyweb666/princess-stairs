extends RefCounted
## 成就：清單、一局裡的計數、結算時看拿到哪幾個。不碰畫面、不碰檔案，模擬測試也呼叫它。
## 加一個成就：LIST 加一行，stat 用 finish() 裡算的名字，再到 tools/art/draw_badges.py 加同名的徽章圖。
## 門檻是照模擬玩家的結果訂的，量法見 tools/lab/achievement_rates.gd。

const Rules := preload("res://scripts/rules/stairs_rules.gd")

const EARLY_FLOOR := 5          # 「出師不利」：不到這一樓就掉一條命
const NEAR_FLOORS := 3          # 「就差一點」：離紀錄幾樓以內
const NEAR_MIN_BEST := 20       # 紀錄太低時差一點很容易，不算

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
]
## 會一局一局累積的，成就頁和「下一個成就」可以畫進度條
const COUNTED := ["best", "total_kills", "total_floors"]

var _geared := false
var _helmet_broke_at := -1
var _hurt_at := -1               # 第一次掉命在幾樓


## 每一拍 rules.step() 之後呼叫
func watch(rules: Rules) -> void:
	if rules.helmet and rules.boots_left > 0:
		_geared = true
	if _hurt_at < 0 and rules.hp_lost > 0 and rules.hp < Rules.LIVES:
		_hurt_at = rules.floor_count()
	if _helmet_broke_at < 0:
		for e in rules.events:
			if e[0] == "helmet":
				_helmet_broke_at = rules.floor_count()


## 一局結束：把這局加進 store 的總數、更新最高紀錄，回傳這局的結果給結算頁。
## 回傳 {"floor", "old_best", "record", "kills", "items", "seconds", "death", "got": [剛拿到的成就 id]}
func finish(rules: Rules, store: RefCounted) -> Dictionary:
	var f: int = rules.floor_count()
	var old_best: int = store.best
	store.best = maxi(old_best, f)
	store.totals.games += 1
	store.totals.floors += f
	store.totals.kills += rules.kills
	var v := stats(store)
	v.run_kills = rules.kills
	v.geared = int(_geared)
	v.after_helmet = f - _helmet_broke_at if _helmet_broke_at >= 0 else 0
	v.bare_floor = f if rules.items_got == 0 else 0
	v.early = int(_hurt_at >= 0 and _hurt_at < EARLY_FLOOR)
	v.near = int(old_best >= NEAR_MIN_BEST and f <= old_best and old_best - f <= NEAR_FLOORS)
	var got := []
	for a in LIST:
		if not store.got.has(a.id) and int(v[a.stat]) >= int(a.goal):
			got.append(a.id)
			store.got[a.id] = true
			store.unseen[a.id] = true
	return {"floor": f, "old_best": old_best, "record": f > old_best, "kills": rules.kills, "items": rules.items_got,
		"seconds": rules.tick / 60, "death": rules.death, "got": got}


static func stats(store: RefCounted) -> Dictionary:
	return {"best": store.best, "total_kills": store.totals.kills, "total_floors": store.totals.floors}


static func find(id: String) -> Dictionary:
	for a in LIST:
		if a.id == id:
			return a
	return {}


## 還沒拿到、數得出進度的成就裡，完成比例最高的那個；都拿完了回傳空的
static func next_goal(store: RefCounted) -> Dictionary:
	var v := stats(store)
	var pick := {}
	var top := -1.0
	for a in LIST:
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
