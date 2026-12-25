extends RefCounted
## 模擬玩家：只看幾拍以前的畫面，照簡單規則左右移動和開槍。只信方向，不信絕對層數。
## 三種打法：never 只射封死的磚牆，其他時候不開槍、safe 有地就落、air 能留在空中就不落地。

const Rules := preload("res://scripts/gun/gun_rules.gd")
const T := Rules.T
const F := Rules.F

# 反應幾拍、瞄準誤差（像素）、多久才重新決定一次
const SKILL := {
	"初玩": [26, 46.0, 20],
	"新手": [20, 30.0, 14],
	"一般": [14, 16.0, 9],
	"高手": [9, 6.0, 5],
}

var r: Rules
var react: int
var sloppy: float
var think: int
var style: String
var past: Array = []            # 前幾拍看到的怪
var goal := 0.0
var fire := false
var wait := 0
var rng := RandomNumberGenerator.new()


func _init(rules: Rules, skill: String, how: String, run_seed: int) -> void:
	r = rules
	react = SKILL[skill][0]
	sloppy = SKILL[skill][1]
	think = SKILL[skill][2]
	style = how
	rng.seed = run_seed
	goal = r.x


## 回傳 [方向, 按不按]
func act() -> Array:
	var now: Array = []
	for f in r.foes:
		if f.y > r.feet - 260.0 and f.y < r.feet + 760.0:
			now.append([f.kind, f.x, f.y])
	past.append(now)
	while past.size() > react:
		past.pop_front()
	wait -= 1
	if wait <= 0:
		wait = think
		_decide(past[0])
	var dir := 0
	if absf(goal - r.x) > 9.0:
		dir = 1 if goal > r.x else -1
		if absf(goal - r.x) < absf(r.vx) * 4.0 and dir * r.vx > 0:
			dir = 0
	var f := fire
	if style == "never" and not r.grounded and not _wall_below():
		f = false
	return [dir, f]


## 下面整排都是磚，不射就過不去（never 只在這時候開槍）
func _wall_below() -> bool:
	var row := ceili(r.feet / Rules.CELL + 0.01)
	for i in 4:
		if range(14).all(func(c): return r.tile(row + i, c) != T.NONE):
			return r._support((row + i) * Rules.CELL, r.x) in [T.BRICK, T.COIN_BRICK]
	return false


func _decide(seen: Array) -> void:
	fire = false
	goal = r.x
	if r.grounded:
		_on_ground(seen)
		return
	var best := -1e9
	for i in 15:
		var at := 24.0 + i * (Rules.WIDTH - 48.0) / 14.0
		var v := _worth(at, seen)
		if v > best:
			best = v
			goal = at
	goal = clampf(goal + rng.randfn(0.0, sloppy), 16.0, Rules.WIDTH - 16.0)
	# 下面這一條有要射的東西就射
	var land := _floor_below(r.x)
	for f in seen:
		var dy: float = f[2] - r.feet
		if absf(f[1] - r.x) > 52.0 or dy < 10.0 or dy > 560.0 or f[0] == F.SHELL:
			continue
		if land > 0.0 and land < dy:
			continue
		if f[0] in Rules.RED or (dy < 360.0 and r.ammo > 3 and absf(f[1] - r.x) > 20.0):
			fire = true
	if land > 0.0 and land < 420.0:
		var k := r._support(r.feet + land, r.x)
		if k in [T.SPIKE, T.BRICK, T.COIN_BRICK]:
			fire = true
		elif style == "air" and r.combo >= 3 and r.ammo > 0 and land < 200.0 and k == T.STONE:
			fire = r.vy > 6.0   # 撐一下，找邊邊過去
	if r.vy > 11.0 and r.ammo > 5 and style == "air":
		fire = fire or rng.randf() < 0.15


## 往下看這一條直線：能踩的加分，紅的扣分，安全的地看打法
func _worth(at: float, seen: Array) -> float:
	var v := -absf(at - r.x) * 0.25
	var land := _floor_below(at)
	for f in seen:
		var dy: float = f[2] - r.feet
		if dy < 0.0 or dy > 620.0 or absf(f[1] - at) > 44.0:
			continue
		var can := minf(1.0, dy / (absf(at - r.x) + 1.0))      # 來不來得及
		if land > 0.0 and land < dy:
			continue
		if f[0] in Rules.RED:
			v -= (120.0 if r.ammo < 3 or style == "never" else 45.0)
		else:
			v += (130.0 if style != "safe" else 70.0) * can * (1.0 - dy / 900.0)
	if land > 0.0 and land < 700.0:
		var k := r._support(r.feet + land, at)
		match k:
			T.SPIKE: v -= 150.0
			T.SPRING: v += 40.0
			T.STONE, T.ALTAR:
				if style == "air" and r.combo > 0:
					v -= 60.0
				elif r.ammo < 4:
					v += 90.0
				else:
					v += 20.0
	return v


func _floor_below(at: float) -> float:
	var row := ceili(r.feet / Rules.CELL + 0.01)
	for i in 14:
		if r._support((row + i) * Rules.CELL, at) != T.NONE:
			return (row + i) * Rules.CELL - r.feet
	return -1.0


func _on_ground(seen: Array) -> void:
	# 找最近的缺口；整排都封死就跳起來射
	var row := roundi(r.feet / Rules.CELL)
	var best := 1e9
	for c in Rules.Levels.COLS:
		if r.tile(row, c) != T.NONE:
			continue
		var at := (c + 0.5) * Rules.CELL
		var cost := absf(at - r.x)
		for f in seen:
			var dy: float = f[2] - r.feet
			if f[0] in Rules.RED and dy > 0.0 and dy < 400.0 and absf(f[1] - at) < 50.0:
				cost += 150.0
		if cost < best:
			best = cost
			goal = at
	if best > 400.0 and r._support(r.feet, r.x) in [T.BRICK, T.COIN_BRICK]:
		goal = r.x
		fire = not r.held or r.jump_hold
	elif best >= 1e9:
		fire = true
	# 旁邊有怪靠過來就跳
	for f in seen:
		if absf(f[2] - (r.feet - 20.0)) < 40.0 and absf(f[1] - r.x) < 130.0:
			fire = not r.held
