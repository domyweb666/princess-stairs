extends RefCounted
## 變大變小玩法的模擬玩家。每隔一段反應時間，列出十幾種「往哪走多久、再往哪、要不要先甩掉一層」，
## 在規則複本上試跑，挑最划算的。人類誤差：反應時間、按多久不準。只信它說的方向（調哪顆會變難），不信絕對樓層數。
## style 是打法：普通 = 看到關卡就變成它要的大小；不變 = 從來不往下滑、也不管關卡，只會往下走（量「不理大小會不會死」用）。

const Rules := preload("res://scripts/size/size_rules.gd")
const Rng := preload("res://scripts/rules/endless_rng.gd")
const SUB: int = 16
const AGENT_STREAM: int = 81
## 名稱 -> [反應拍數, 按多久的誤差（拍）, 多久重看一次, 往下看幾層找關卡]
const TIERS := {"新手": [20, 9, 22, 0], "一般": [12, 5, 14, 1], "高手": [5, 2, 9, 3]}
const HORIZON: int = 80
const FIRST := [[0, 200], [-1, 200], [1, 200], [-1, 14], [1, 14], [-1, 32], [1, 32], [-1, 55], [1, 55]]

var style := "普通"
var tier: Array
var _rng: Rng
var _plan: Array = []                   # [先按哪邊, 到第幾拍, 之後按哪邊, 要不要甩]
var _next: int = 0
var _start: int = 0                     # 想好之後，手指要到第幾拍才跟上
var _side: int = 0
var _held: int = 0                      # 手指還按著哪邊


func _init(tier_name: String, run_seed: int) -> void:
	tier = TIERS.get(tier_name, TIERS["一般"])
	_rng = Rng.new(run_seed, AGENT_STREAM)
	_side = run_seed


func act(r: Rules) -> int:
	if r.knock_level >= 0:
		_next = r.tick + tier[0]
		_plan = []
		_held = 0
		return 0
	if r.on_plat >= 0 and r.levels.is_calm(r.on_level):      # 休息層：隨便挑一邊走到底，各種能力都會拿到
		_next = 0
		_plan = []
		if r.levels.plat_left[r.on_plat] == 0:
			return Rules.Action.RIGHT
		if r.levels.plat_right[r.on_plat] == Rules.Levels.WORLD_W:
			return Rules.Action.LEFT
		return _dir(1 if hash([_side, r.on_level]) % 2 == 0 else -1)
	if r.tick >= _next:
		_next = r.tick + tier[0] + tier[2]
		_plan = _choose(r)
		_start = r.tick + tier[0]
		_plan[1] = _start + maxi(_plan[1] + _noise(tier[1]), 1)
	if _plan.is_empty():
		return 0
	if r.tick < _start:
		return _held
	var a: int = _dir(_plan[0] if r.tick < _plan[1] else _plan[2])
	_held = a
	if _plan[3]:
		_plan[3] = false
		a |= Rules.SHED
	return a


func _choose(r: Rules) -> Array:
	var best: Array = [0, 200, 0, false]
	var best_v: int = -(1 << 40)
	var sheds := [false]
	if style != "不變" and r.size > 1 and r.shed_wait == 0 or r.has[Rules.Skill.SWAP] and not r.pieces.is_empty():
		sheds.append(true)
	for shed in sheds:
		for f in FIRST:
			for then in ([0] if f[1] >= 200 else [0, -f[0]]):
				var v: int = _try(r, f[0], f[1], then, shed)
				if v > best_v:
					best_v = v
					best = [f[0], f[1], then, shed]
	return best


func _try(r: Rules, d1: int, n: int, d2: int, shed: bool) -> int:
	var s: Rules = r.clone()
	for i in HORIZON:
		s.step(_dir(d1 if i < n else d2) | (Rules.SHED if shed and i == 0 else 0))
		if s.is_over():
			return -100000 + i * 100
	return _worth(r, s)


func _worth(r: Rules, s: Rules) -> int:
	var room: int = (s.feet - s.body() - s.ceil_y) / SUB
	var low: int = (s.camera_y + Rules.PLAY_H - s.feet) / SUB
	var v: int = (s.score - r.score) * 12 + (s.deepest - r.deepest) * 20
	v -= (s.hp_lost - r.hp_lost) * 500
	v += (s.shield + s.kids - r.shield - r.kids) * 60
	if room < 300:
		v -= (300 - room) * 2
	if low < 260:
		v -= (260 - low) * 5
	v += mini(room, 700) / 4
	if style == "不變":
		return v
	v += (s.gates - r.gates) * 300
	var k: int = s.next_gate(tier[3])
	if k < 0:
		return v + (mini(s.size, 2) - mini(r.size, 2)) * 200 + (s.size - r.size) * 30     # 沒關卡時至少維持中間大小，才禁得起一次
	# 看得到關卡：照它要的大小走，站上去之後往縫或蛋糕靠
	var need: int = s.gate_need(k)
	if need == 0:
		v += 200
	else:
		v += (s.size - r.size) * need * 160
	if s.on_plat >= 0 and s.on_level == k:
		var goal: int = -1
		var lv: Rules.SizeLevels = s.levels
		if need > 0:
			goal = _near_cake(s, k)
		elif lv.gate[k] == Rules.SizeLevels.Gate.WALL:
			goal = s.x
		else:
			for p in range(lv.plat_first[k], lv.plat_first[k] + lv.plat_count[k] - 1):
				if lv.plat_right[p] != lv.plat_left[p + 1]:
					goal = lv.plat_right[p] + 192
			if lv.gate[k] == Rules.SizeLevels.Gate.BOTH and s.size > 1:
				goal = -1
				for p in range(lv.plat_first[k], lv.plat_first[k] + lv.plat_count[k]):
					if lv.plat_kind[p] == Rules.SizeLevels.BRICK and (goal < 0 or absi(lv.plat_center(p) - s.x) < absi(goal - s.x)):
						goal = lv.plat_center(p)
		if goal >= 0:
			v -= absi(goal - s.x) / SUB / 2
	return v


static func _near_cake(s: Rules, k: int) -> int:
	var best: int = -1
	for i in s.levels.cakes_x[k].size():
		var cx: int = s.levels.cakes_x[k][i]
		if not s.cake_taken.has(k * Rules.SizeLevels.CAKES_MAX + i) and (best < 0 or absi(cx - s.x) < absi(best - s.x)):
			best = cx
	return best


static func _dir(d: int) -> int:
	return Rules.Action.LEFT if d < 0 else Rules.Action.RIGHT if d > 0 else 0


func _noise(n: int) -> int:
	return int(_rng.next_u32() % (n * 2 + 1)) - n
