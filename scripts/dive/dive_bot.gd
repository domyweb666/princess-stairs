extends RefCounted
## 模擬玩家：只看幾拍以前的畫面，照簡單規則左右移動和開槍。只信方向，不信絕對樓層。
## 打法 safe 有地就落、air 能留在空中就不落地、never 只射封死的地板。

const Rules := preload("res://scripts/dive/dive_rules.gd")
const Data := Rules.Data
const T := Rules.T
const F := Rules.F

# 反應幾拍、瞄準誤差（px）、多久才重新決定一次、看不看得懂怪獸的預告（機率）
const SKILL := {
	"初玩": [24, 44.0, 19, 0.3],
	"新手": [19, 28.0, 14, 0.6],
	"一般": [14, 15.0, 9, 0.85],
	"高手": [8, 5.0, 5, 1.0],
}

var r: Rules
var react: int
var sloppy: float
var think: int
var wise: float
var style: String
var past: Array = []
var goal := 0.0
var fire := false
var wait := 0
var heed := true
var last_move := ""
var stuck := 0
var rng := RandomNumberGenerator.new()


func _init(rules: Rules, skill: String, how: String, run_seed: int) -> void:
	r = rules
	react = SKILL[skill][0]
	sloppy = SKILL[skill][1]
	think = SKILL[skill][2]
	wise = SKILL[skill][3]
	style = how
	rng.seed = run_seed
	goal = r.x


## 回傳 [方向, 按不按]
func act() -> Array:
	var now: Array = []
	for f in r.foes:
		if f.y > r.feet - 260.0 and f.y < r.feet + 760.0 and f.kind != F.BOMB:
			now.append([f.kind, f.x, f.y])
	past.append(now)
	while past.size() > react:
		past.pop_front()
	wait -= 1
	if wait <= 0:
		wait = think
		if r.boss != null:
			_fight(past[0])
		else:
			_decide(past[0])
	var dir := 0
	if absf(goal - r.x) > 9.0:
		dir = 1 if goal > r.x else -1
		if absf(goal - r.x) < absf(r.vx) * 4.0 and dir * r.vx > 0:
			dir = 0
	var press := fire
	if style == "never" and not r.grounded and not _wall_below() and r.boss == null:
		press = false
	return [dir, press]


func _wall_below() -> bool:
	var row := ceili(r.feet / Rules.CELL + 0.01)
	for i in 4:
		if range(14).all(func(c): return r.tile(row + i, c) != T.NONE):
			return true
	return false


func _decide(seen: Array) -> void:
	fire = false
	goal = r.x
	if r.resting and r.grounded:
		goal = (2.5 if rng.randf() < 0.5 else 11.5) * Rules.CELL if stuck == 0 else goal
		if stuck == 0:
			stuck = 1
			set_meta("hatch", goal)
		goal = get_meta("hatch")
		return
	stuck = 0
	if r.frozen and r.grounded and _shop():
		return
	if r.grounded:
		_on_ground(seen)
		return
	var b := r.beast
	if b.move != last_move:
		last_move = b.move
		heed = rng.randf() < wise
	var best := -1e9
	for i in 15:
		var at := 24.0 + i * (Rules.WIDTH - 48.0) / 14.0
		var v := _worth(at, seen)
		if heed and b.move == "tongue" and b.t > react / 2:
			v -= maxf(0.0, 90.0 - absf(at - b.aim)) * 4.0
		if heed:
			for d in b.drops:
				v -= maxf(0.0, 60.0 - absf(at - d)) * 4.0
			for q in r.bolts:
				if q.y > r.feet - 420.0 and q.y < r.feet + 60.0 and q.vy > 3.0:
					v -= maxf(0.0, 55.0 - absf(at - q.x)) * 5.0
		if v > best:
			best = v
			goal = at
	goal = clampf(goal + rng.randfn(0.0, sloppy), 16.0, Rules.WIDTH - 16.0)
	var land := _floor_below(r.x)
	var rush: bool = heed and b.move == "lunge" or r.gap() < 120.0
	for f in seen:
		var dy: float = f[2] - r.feet
		if absf(f[1] - r.x) > 52.0 or dy < 10.0 or dy > 560.0 or f[0] == F.SHELL or f[0] == F.BALLOON:
			continue
		if land > 0.0 and land < dy:
			continue
		if f[0] in Data.RED or (dy < 360.0 and r.ammo > 3 and absf(f[1] - r.x) > 20.0 and not rush):
			fire = true
	if land > 0.0 and land < 420.0:
		var k := r._support(r.feet + land, r.x)
		if k in [T.SPIKE, T.BRICK, T.GEM_BRICK]:
			fire = true
		elif style == "air" and r.combo >= 3 and r.ammo > 0 and land < 200.0 and k in [T.STONE, T.FRAG, T.BELT_L, T.BELT_R]:
			fire = r.vy > 6.0
	if r.vy > 11.0 and r.ammo > 5 and style == "air" and not rush:
		fire = fire or rng.randf() < 0.15


## 側洞：先走到買得起的東西前面，按一下
func _shop() -> bool:
	for a in r.alcoves:
		if r.x < a.x0 or r.x > a.x1 or r.feet < a.y0 or r.feet - 50.0 > a.y1:
			continue
		for it in a["items"]:
			if it.sold or it.price > r.gems or (it.kind == "heal" and r.hp >= r.max_hp) or (it.kind == "apple" and r.hp >= r.max_hp - 1):
				continue
			if it.kind == "gun" and it.price > 0:
				continue
			goal = it.x
			if absf(r.x - it.x) < 30.0:
				fire = not r.held
			return true
	return false


func _worth(at: float, seen: Array) -> float:
	var v := -absf(at - r.x) * 0.25
	var land := _floor_below(at)
	for f in seen:
		var dy: float = f[2] - r.feet
		if dy < 0.0 or dy > 620.0 or absf(f[1] - at) > 44.0:
			continue
		var can := minf(1.0, dy / (absf(at - r.x) + 1.0))
		if land > 0.0 and land < dy:
			continue
		if f[0] in Data.RED:
			v -= (120.0 if r.ammo < 3 or style == "never" else 45.0)
		else:
			v += (130.0 if style != "safe" else 70.0) * can * (1.0 - dy / 900.0)
	for a in r.alcoves:         # 側洞在下面不遠就靠過去
		var dy: float = a.floor - r.feet
		if dy > 60.0 and dy < 620.0 and at > a.x0 and at < a.x1:
			v += 95.0
	if land > 0.0 and land < 700.0:
		var k := r._support(r.feet + land, at)
		match k:
			T.SPIKE: v -= 150.0
			T.SPRING: v += 40.0
			T.STONE, T.SLAB, T.FRAG, T.BELT_L, T.BELT_R:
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
	var row := roundi(r.feet / Rules.CELL)
	var best := 1e9
	for c in Data.COLS:
		if r.tile(row, c) != T.NONE:
			continue
		var at := (c + 0.5) * Rules.CELL
		var cost := absf(at - r.x)
		for f in seen:
			var dy: float = f[2] - r.feet
			if f[0] in Data.RED and dy > 0.0 and dy < 400.0 and absf(f[1] - at) < 50.0:
				cost += 150.0
		if cost < best:
			best = cost
			goal = at
	if best > 400.0 and r._support(r.feet, r.x) in [T.BRICK, T.GEM_BRICK]:
		goal = r.x
		fire = not r.held or r.jump_hold
	elif best >= 1e9:
		fire = true
	for f in seen:
		if absf(f[2] - (r.feet - 20.0)) < 40.0 and absf(f[1] - r.x) < 130.0 and r.near_item.is_empty():
			fire = not r.held


## 首領戰：閉嘴踩臉、張嘴在中間開槍、快沒子彈就去踩眼睛
func _fight(seen: Array) -> void:
	var b := r.boss
	fire = false
	var high := b.y - r.feet
	var low_ammo: bool = r.ammo < Data.GUNS[r.gun].cost + 2
	match b.mode:
		b.Mode.OPEN:
			var side := 0 if r.x < Rules.WIDTH / 2.0 else 1
			if low_ammo or high < 170.0:
				if not b.eyes[side] and b.eyes[1 - side] and high > 260.0:
					side = 1 - side
				goal = 80.0 if side == 0 else Rules.WIDTH - 80.0
				fire = b.mouth(r.x) and high < 260.0
			else:
				goal = Rules.WIDTH / 2.0 + rng.randf_range(-70.0, 70.0)
				fire = b.mouth(r.x) and r.vy > 0.0
		_:
			goal = 90.0 if r.x < Rules.WIDTH / 2.0 else Rules.WIDTH - 90.0
			fire = b.mode == b.Mode.DIZZY and r.ammo > 1
			if b.mode == b.Mode.TELL and high < 200.0:
				fire = b.mouth(r.x)
	if rng.randf() < wise:
		for p in b.pillars:
			if absf(goal - p[0]) < 60.0:
				goal = p[0] + (90.0 if p[0] < Rules.WIDTH / 2.0 else -90.0)
		if b.move == "tongue" and b.mode == b.Mode.OPEN and b.t % 74 > 20 and absf(goal - b.aim) < 60.0:
			goal = b.aim + (110.0 if b.aim < Rules.WIDTH / 2.0 else -110.0)
		for q in r.bolts:
			if q.vy > 0.0 and q.y < r.feet and q.y > r.feet - 260.0 and absf(q.x - goal) < 44.0:
				goal += 80.0 if q.x < goal else -80.0
		for g in b.gears:
			if high < 260.0 and absf(g[0] - goal) < 90.0:
				goal = g[0] + (160.0 if g[0] < Rules.WIDTH / 2.0 else -160.0)
	for f in seen:              # 旁邊有氣球就順便踩
		if low_ammo and f[2] > r.feet and absf(f[1] - r.x) < 150.0 and f[2] < b.y - 80.0:
			goal = f[1]
	goal = clampf(goal + rng.randfn(0.0, sloppy), 16.0, Rules.WIDTH - 16.0)
