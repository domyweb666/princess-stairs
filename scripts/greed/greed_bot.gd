extends RefCounted
## 貪心構築灰盒的模擬玩家：每次落地想一下要從哪邊走、落在下一層哪裡。
## greed：0 = 完全不碰刺，1 = 血夠才踩刺換東西，2 = 有金幣就撲。skill：0 新手、1 一般、2 高手、3 第一次玩（每層愣 0.7 秒、常看錯）。

const Rules := preload("res://scripts/greed/greed_rules.gd")
const Levels := Rules.Levels
const K := Levels.Kind
const Relic := Levels.Relic
const REACT := [28, 17, 7, 42]          # 落地後愣幾拍才動
const NOISE := [60.0, 32.0, 12.0, 80.0]    # 落點抓歪多少
const STEER := [80.0, 105.0, 125.0, 60.0] # 敢往旁邊飄多遠
const BLUNDER := [0.2, 0.08, 0.02, 0.35]  # 看錯、隨便挑一邊的機率

var r: Rules
var greed := 1
var skill := 1
var first := -1                     # 第一個祭壇指定拿哪個詞條，-1 = 隨機
var fork := 0                       # 第 6 層指定走哪邊：-1 左、1 右、0 自己選
var dawdle := false                 # 完全不動
var rng := RandomNumberGenerator.new()
var base: Levels.Plat = null
var wait := 0
var side := 1
var tx := 336.0


func _init(rules: Rules, s: int) -> void:
	r = rules
	rng.seed = s
	if r.on != null:
		_plan(r.on)
		wait = 20


func dir() -> int:
	if dawdle:
		return 0
	for e in r.events:
		if e.id == "land" and r.on != null:
			_plan(r.on)
			wait = REACT[skill]
		elif e.id == "spring":
			_plan(e.plat)
			wait = 4
		elif e.id == "break" and base == e.plat and r.on == null or e.id == "pushed":
			_plan(null)
	if wait > 0:
		wait -= 1
		return 0
	if base != null and not base.broken and r.feet <= base.y + 1.0 and r.x + 14.0 > base.x0 and r.x - 14.0 < base.x1:
		return side
	return 0 if absf(tx - r.x) < 7.0 else int(signf(tx - r.x))


func _plan(p: Levels.Plat) -> void:
	base = p
	var row := p.row if p != null else int((r.feet - r.cfg.first_y) / r.cfg.gap) + 1
	r.levels.ensure(row + 3)
	if row + 1 > r.levels.count():
		tx = r.x
		return
	var best := -INF
	var outs := []
	if p == null:
		outs = [[0, r.x - STEER[skill], r.x + STEER[skill], 0.0]]
	else:
		for s in [-1, 1]:
			var edge: float = (p.x0 if s < 0 else p.x1) + s * 14.0
			if edge < 14.0 or edge > 658.0 or _blocked(p, edge):
				continue
			outs.append([s, edge - (STEER[skill] if s < 0 else 20.0), edge + (STEER[skill] if s > 0 else 20.0), absf(edge - r.x)])
	for o in outs:
		for q in r.levels.rows[row + 1].plats:
			var lo := maxf(o[1], q.x0 - 4.0)
			var hi := minf(o[2], q.x1 + 4.0)
			if hi - lo < 12.0:
				continue
			var v: float = _worth(q, r.safe - REACT[skill] - o[3] / 5.3 - 26.0) - o[3] / 318.0 * (1.2 if r.feet - r.cam > 330.0 else 4.0) + rng.randf() * 0.3
			if fork != 0 and row == 5:
				v = 99.0 if signf(q.mid() - 336.0) == fork else -99.0
			if rng.randf() < BLUNDER[skill]:
				v += 6.0
			if v > best:
				best = v
				side = o[0]
				tx = _aim(q, lo, hi)
	if outs.is_empty() or best == -INF:       # 沒有想去的地方：往空的一邊走，掉下去再說
		side = 1 if outs.is_empty() or outs[-1][0] == 1 else -1
		tx = r.x + side * 60.0
	tx = clampf(tx + rng.randf_range(-1, 1) * NOISE[skill], 14.0, 658.0)


func _blocked(p: Levels.Plat, edge: float) -> bool:
	for q in r.levels.rows[p.row].plats:
		if q != p and not q.broken and edge + 14.0 > q.x0 and edge - 14.0 < q.x1:
			return true
	return false


func _aim(q: Levels.Plat, lo: float, hi: float) -> float:
	var mid := (lo + hi) / 2.0
	if q.kind == K.SPIKE and greed > 0:
		for it in r.levels.rows[q.row].items:
			if not it.taken and it.x > lo and it.x < hi:
				return it.x
	return clampf(q.mid(), lo + 10.0, hi - 10.0) if hi - lo > 20.0 else mid


## left：落到那塊平台時，無敵還剩幾拍
func _worth(q: Levels.Plat, left: float) -> float:
	match q.kind:
		K.BRITTLE:
			return 2.5 if r.has(Relic.WALKER) and r.shields < 2 and greed > 0 else -0.4
		K.SPRING:
			if r.has(Relic.REFRACT) and greed > 0:
				return 2.0
			return 0.4
		K.SPIKE:
			var loot := 0.0
			for it in r.levels.rows[q.row].items:
				if not it.taken and it.x > q.x0 and it.x < q.x1:
					loot += 1.0 if it.kind == Levels.Loot.COIN else 4.0       # 寶石和寶箱
			if r.has(Relic.WALLET):
				loot += 3.0
			if greed == 0 or loot == 0.0:
				return -12.0
			if greed == 2:
				return 1.0 + loot
			if left > 4.0:                       # 還在無敵：踩了不痛，白拿
				return loot
			var spare := r.hp + r.shields
			if greed == 1 and r.floor_n > 10 and r.coins >= 2 * r.price() + 25:
				return -12.0                      # 下個祭壇要買的錢夠了，不必再流血
			if spare >= 3:
				return loot - 1.5
			return loot - 3.0 if spare == 2 and r.has(Relic.WALLET) else -12.0
	return 0.0


## 在祭壇選：第一張照指定或隨機；買得起就再買一張，血少先補血
func shop() -> void:
	var want := -1
	if r.altars == 1 and first >= 0:
		want = r.cards.find(first)
	if want < 0:
		want = _choose()
	r.pick(want)
	while r.more() and greed >= 0:
		r.pick(_choose())
	r.leave_altar()


func _choose() -> int:
	var best := -1
	var top := -INF
	for i in r.cards.size():
		if i in r.picked:
			continue
		var v := rng.randf()
		match r.cards[i]:
			Relic.HEAL:
				v += 0.0 if r.hp >= r.max_hp else 3.0 - r.hp
			Relic.SHIELD:
				v += 0.6 if r.shields < 2 else -1.0
			Relic.SLOW:
				v += 0.8
			Relic.WALLET:
				v += 0.5 if greed > 0 else -0.6
			_:
				v += 0.7
		if v > top:
			top = v
			best = i
	return best
