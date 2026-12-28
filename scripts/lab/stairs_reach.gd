extends RefCounted
## 離線找路檢查：證明這個 seed 存在「一路走到第 N 層、完全不扣血」的走法。
## 從每個落地狀態試「往左、往右走出去，或等翻板打開，飄到下面幾層某塊安全平台的左端、右端、中間或最近點」，
## 每條都在規則複本上真的跑過，所以找到的路一定是真的。
## 附近有怪物、或人已經掉到畫面很下面時，多試幾種「先等一下再走」：路可能只是暫時被擋住，或太早下去會掉出底。
## 每層照離天花板多遠分三段，每段只留最早到的幾個狀態（剪枝），所以找不到不等於沒路：先放寬再找一次，還找不到才算紅燈。

const Rules := preload("res://scripts/rules/stairs_rules.gd")
const Levels := preload("res://scripts/rules/stairs_levels.gd")
const Table := preload("res://scripts/rules/stairs_table.gd")
const Bot := preload("res://scripts/lab/stairs_bot.gd")
const Pick := preload("res://scripts/lab/build_pick.gd")

const SUB: int = 16
const WAITS := [15, 30, 50, 80]       # 也試「先站著等幾拍再走」
const SHALLOW: int = Rules.PLAY_H * 55 / 100   # 分段：比這淺、中間、比 DEEP 深
const DEEP: int = Rules.PLAY_H * 75 / 100


## 回傳 [走到的最深層, 試過的狀態數]
static func search(run_seed: int, table: Table, goal: int, keep: int) -> PackedInt64Array:
	var lv := Levels.new(run_seed, table)
	var frontier := {0: [Rules.new(lv)]}
	var deepest: int = 0
	var states: int = 0
	for level in goal:
		if not frontier.has(level):
			continue
		var cands: Array = frontier[level]
		cands.sort_custom(func(a, b): return a.tick < b.tick)
		var seen := {}
		var kept: PackedInt64Array = [0, 0, 0]
		for st in cands:
			var band: int = int(_depth(st) > SHALLOW) + int(_depth(st) > DEEP)
			var key: int = st.x / Levels.CELL_W * 3 + band
			if seen.has(key) or kept[band] >= keep:
				continue
			seen[key] = true
			kept[band] += 1
			states += 1
			_expand(st, level, frontier)
		frontier.erase(level)
		for k in frontier:
			deepest = maxi(deepest, k)
		if deepest >= goal:
			break
	return PackedInt64Array([deepest, states])


static func _depth(st: Rules) -> int:
	return st.feet - st.camera_y


static func _expand(st: Rules, level: int, frontier: Dictionary) -> void:
	_try_from(st, level, frontier)
	var lv: Levels = st.levels
	lv.ensure(level + Bot.LOOK)
	var mobs: int = 0
	for k in range(level, level + Bot.LOOK + 1):
		mobs += lv.mob_kind[k]
	if mobs == 0 and _depth(st) <= SHALLOW:
		return
	var w: Rules = st.clone()
	for n in WAITS:
		while w.tick < st.tick + n and not w.is_over():
			if w.choosing():                 # 寶石升級：等選卡時拍數不會動，幫它選一張再繼續
				w.choose(Pick.pick(w, Pick.Policy.ANY))
				continue
			w.step(Rules.Action.NONE)
		if w.is_over() or w.on_level != level or w.hp_lost > st.hp_lost:
			return
		_try_from(w.clone(), level, frontier)


static func _try_from(st: Rules, level: int, frontier: Dictionary) -> void:
	for plan in Bot.candidates(st, true):
		var sim: Rules = Bot.try_plan(st, plan)
		if sim == null or sim.hp_lost > st.hp_lost:
			continue
		if not frontier.has(sim.on_level):
			frontier[sim.on_level] = []
		frontier[sim.on_level].append(sim)
