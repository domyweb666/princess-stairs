extends RefCounted
## 踩怪往下打玩法的模擬玩家。落地或踩到一隻之後等一段反應時間，列出下面幾層的怪物和平台，
## 在規則複本上試跑，挑最划算的去。人類誤差跟 stairs_bot.gd 同一組數字：反應時間、瞄準偏差。
## bold 是貪心程度：0 = 看到平台就下去領獎，100 = 普通，200 = 能踩就一直踩。
## 只信它說的方向（調哪顆會變難），不信絕對數字。

const Rules := preload("res://scripts/rules/stairs_rules.gd")
const Levels := preload("res://scripts/rules/stairs_levels.gd")
const Rng := preload("res://scripts/rules/endless_rng.gd")
const Bot := preload("res://scripts/lab/stairs_bot.gd")
const K := Levels.Kind
const SUB: int = 16
const LOOK: int = 4                    # 往下看幾層
const TRY_TICKS: int = 150
const DEEP: int = 3                    # 最好的幾條再多看一步
const NEAR_CEIL: int = 380             # 離天花板不到這麼多 px 就開始緊張
const AGENT_STREAM: int = 78
const WANT_STREAM: int = 79
const WANT_PAY: int = 4000              # 休息層落在想要的那塊加多少分：想拿，但不會拿命去換

enum { SIDE, UNTIL, MOB, LEVEL, MISS, PLAT }   # 計畫：先往哪邊、到第幾拍、目標是不是怪物、在第幾層、瞄準偏多少、這層的第幾塊平台

var react_ticks: int = 0
var bold: int = 100
var sd_px: int = 0
var _noise: Rng
var _seed: int = 0
var _plan: PackedInt64Array = []
var _since: int = 0
var _wait: int = 0
var _seen: PackedInt64Array = [-1, 0]


func _init(tier: String, run_seed: int) -> void:
	react_ticks = Bot.TIERS[tier][0]
	sd_px = Bot.TIERS[tier][1]
	_noise = Rng.new(run_seed, AGENT_STREAM)
	_seed = run_seed


func act(r: Rules) -> int:
	if r.knock_level >= 0 or r.freeze_left > 0:
		return 0
	var now: PackedInt64Array = [r.on_level if r.on_plat >= 0 else -1, r.kills + r.smashes]
	if now[1] != _seen[1] or (now[0] >= 0 and now[0] != _seen[0]):
		_since = r.tick
		_wait = react_ticks if now[0] >= 0 else react_ticks / 2     # 在空中早就在看下一隻了
		_plan = []
		_seen = now
	elif not _plan.is_empty() and r.on_plat < 0 and Bot.next_level(r) > _plan[LEVEL]:
		_since = r.tick                                             # 沒踩到，重新看
		_wait = react_ticks / 2
		_plan = []
	if _plan.is_empty() and r.tick - _since >= _wait:
		_plan = choose(r, bold, sd_px, _want(r))
		if _plan.is_empty():
			_since = r.tick
			_wait = 6
		else:
			_plan[MISS] = _gauss(sd_px * SUB)
	return 0 if _plan.is_empty() else steer(r, _plan)


## 看得到休息層的時候想要第幾塊：隨機，一局下來各種搭配都會出現
func _want(r: Rules) -> int:
	var every: int = r.levels.table.rest_every
	if every == 0:
		return -1
	return int(Rng.new(_seed, WANT_STREAM * 1000000 + (r.deepest + 1) / every).next_u32() % 3)


static func steer(r: Rules, plan: PackedInt64Array) -> int:
	if r.on_plat >= 0:
		return Rules.Action.LEFT if plan[SIDE] < 0 else Rules.Action.RIGHT
	if r.tick < plan[UNTIL]:
		return [Rules.Action.LEFT, 0, Rules.Action.RIGHT][plan[SIDE] + 1]
	var lv: Levels = r.levels
	var k: int = plan[LEVEL]
	var goal: int
	if plan[MOB] == 1:
		goal = lv.mob_x(k, r.tick + 6) + plan[MISS]
	else:
		var p: int = lv.plat_first[k] + plan[PLAT]
		var pad: int = 30 * SUB
		if lv.plat_kind[p] == K.SPIKE:             # 想閃過這塊：往比較近的那一側
			goal = lv.plat_left[p] - pad if r.x < lv.plat_center(p) else lv.plat_right[p] + pad
		else:
			goal = clampi(r.x, lv.plat_left[p] + pad, lv.plat_right[p] - pad)
		goal += plan[MISS]
	return Bot._toward(r.x, goal)


static func choose(r: Rules, greed: int, sd: int, want: int = -1) -> PackedInt64Array:
	var tried: Array = []
	for plan in _options(r):
		var sim: Rules = run_plan(r, plan)
		tried.append([_worth(r, sim, greed, want), plan, sim])
	tried.sort_custom(func(a, b): return a[0] > b[0])
	var best: PackedInt64Array = []
	var best_v: int = -(1 << 40)
	for i in mini(tried.size(), DEEP):
		var v: int = 0
		for miss in ([-sd, 0, sd] if sd > 0 else [0]):           # 手抖也要划算
			var plan: PackedInt64Array = tried[i][1].duplicate()
			plan[MISS] = miss * SUB
			var sim: Rules = tried[i][2] if miss == 0 else run_plan(r, plan)
			var one: int = _worth(r, sim, greed, want)
			if miss == 0 and sim.on_plat < 0 and sim.hp == r.hp and not sim.is_over():
				var next: int = -100000                              # 還在空中：看下一步有沒有得走
				for p2 in _options(sim):
					next = maxi(next, _worth(sim, run_plan(sim, p2), greed, want))
				one += clampi(next, -20000, 3000)
			v += one
		v = v / (3 if sd > 0 else 1)
		if v > best_v:
			best_v = v
			best = tried[i][1]
	return best


## 往哪邊開頭 × 目標是下面哪隻怪物或哪塊平台
static func _options(r: Rules) -> Array:
	var lv: Levels = r.levels
	var first: int = r.on_level + 1 if r.on_plat >= 0 else Bot.next_level(r)
	lv.ensure(first + LOOK)
	var heads: Array = []
	if r.on_plat >= 0:
		for side in [-1, 1]:
			var ex: int = Bot.exit_x(lv, r.on_plat, side)
			if ex >= Levels.PLAYER_HALF_W and ex <= Levels.WORLD_W - Levels.PLAYER_HALF_W:
				heads.append([side, 0])
	else:
		heads = [[0, 0], [-1, r.tick + 14], [1, r.tick + 14]]
	var out: Array = []
	for k in range(first, first + LOOK):
		for h in heads:
			if lv.mob_kind[k] != Levels.Mob.NONE and not r.mob_dead.has(k) and lv.mob_y[k] - Rules.BAT_H > r.feet:
				out.append(PackedInt64Array([h[0], h[1], 1, k, 0, 0]))
			for i in lv.plat_count[k]:
				if not r.is_broken(lv.plat_first[k] + i):
					out.append(PackedInt64Array([h[0], h[1], 0, k, 0, i]))
	return out


## 照計畫跑到踩到東西、落地、受傷或錯過
static func run_plan(r: Rules, plan: PackedInt64Array) -> Rules:
	var sim: Rules = r.clone()
	var hits: int = r.kills + r.smashes
	var left: bool = r.on_plat < 0
	for i in TRY_TICKS:
		sim.step(steer(sim, plan))
		left = left or sim.on_plat < 0
		if sim.hp != r.hp or sim.helmet != r.helmet or sim.kills + sim.smashes != hits or (left and sim.on_plat >= 0):
			break
		if left and Bot.next_level(sim) > plan[LEVEL]:
			break
	return sim


static func _worth(r: Rules, sim: Rules, greed: int, want: int) -> int:
	if sim.hp < r.hp or (r.helmet and not sim.helmet) or (sim.saves_left < r.saves_left):
		return -30000 - r.pot * 100
	var v: int = (sim.score - r.score) * 60 + (sim.pot - r.pot) * greed
	var room: int = (sim.feet - sim.ceil_y) / SUB
	if room < NEAR_CEIL:
		v -= (NEAR_CEIL - room) * 40
	if sim.on_plat >= 0 and sim.picked.size() > r.picked.size() and sim.picked[sim.on_level] == want:
		v += WANT_PAY
	if sim.on_plat < 0:
		if sim.kills + sim.smashes == r.kills + r.smashes:
			v -= 600                                 # 什麼都沒踩到，還在往下掉
	elif sim.levels.mob_kind[sim.on_level] == Levels.Mob.SLIME and not sim.mob_dead.has(sim.on_level):
		v -= 900
	return v + (200 - greed) * int(sim.on_plat >= 0) * 3


func _gauss(sd: int) -> int:
	var sum: int = 0
	for i in 4:
		sum += int(_noise.next_u32() % 10000)
	return (sum - 20000) * sd / 5774
