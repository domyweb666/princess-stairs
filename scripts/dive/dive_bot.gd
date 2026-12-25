extends RefCounted
## 模擬玩家：只看幾拍以前的畫面，照簡單規則左右移動和開槍。只信方向，不信絕對樓層。
## 打法 safe 有地就落、air 能留在空中就不落地、mix 子彈快沒了才落地、never 只射封死的地板。

const Rules := preload("res://scripts/dive/dive_rules.gd")
const Data := Rules.Data
const T := Rules.T
const F := Rules.F

# 反應幾拍、瞄準誤差（px）、多久才重新決定一次、看不看得懂怪獸的預告（機率）、往後想幾拍、同時顧得到幾隻怪
const SKILL := {
	"初玩": [26, 44.0, 24, 0.3, 14, 2],
	"新手": [21, 28.0, 17, 0.6, 22, 3],
	"一般": [15, 15.0, 11, 0.85, 32, 5],
	"高手": [9, 6.0, 6, 1.0, 46, 12],
}

var r: Rules
var react: int
var sloppy: float
var think: int
var wise: float
var ahead: int
var eyes: int
var style: String
var past: Array = []
var _was := {}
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
	ahead = SKILL[skill][4]
	eyes = SKILL[skill][5]
	style = how
	rng.seed = run_seed
	goal = r.x


## 回傳 [方向, 按不按]
func act() -> Array:
	var now: Array = []
	for f in r.foes:
		if f.y > r.feet - 260.0 and f.y < r.feet + 760.0 and f.kind != F.BOMB:
			now.append([f.kind, f.x, f.y, f.x - _was.get(f.get_instance_id(), f.x)])
			_was[f.get_instance_id()] = f.x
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
	if _was.size() > 400:
		_was.clear()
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
	# 腦中先演一遍：往哪邊走、開不開槍，接下來 0.8 秒會怎樣，挑最好的
	var close: Array = seen.filter(func(f): return f[2] < r.feet + 520.0 and f[2] > r.feet - 130.0)
	if close.size() > eyes:
		close.sort_custom(func(p, q): return absf(p[1] - r.x) + absf(p[2] - r.feet) < absf(q[1] - r.x) + absf(q[2] - r.feet))
		close.resize(eyes)
	var best := -1e9
	for i in 9:
		var at := clampf(r.x + (i - 4) * 58.0, 18.0, Rules.WIDTH - 18.0)
		for press in ([false] if style == "never" else [false, true]):
			var v := _imagine(at, press, close) + rng.randfn(0.0, sloppy * 1.2)
			if absf(at - goal) < 40.0:
				v += 8.0
			if v > best:
				best = v
				goal = at
				fire = press
	goal = clampf(goal + rng.randfn(0.0, sloppy * 0.6), 16.0, Rules.WIDTH - 16.0)


func _imagine(at: float, press: bool, seen: Array) -> float:
	var b := r.beast
	var x := r.x
	var y := r.feet
	var vy := r.vy
	var vx := r.vx
	var ammo := r.ammo
	var g: Dictionary = Data.GUNS[r.gun]
	var cool := r.cool
	var v := 0.0
	var dead := {}
	var hurt := {}
	var teeth := b.y
	var held := press and not r.jump_hold
	var most := r.top()
	var smash := r.smash()
	for k in ahead:
		var late := 1.0 - k * 0.012
		if absf(at - x) > 6.0:
			vx = move_toward(vx, Data.FEEL.run_max * signf(at - x), 2.8)
		else:
			vx = move_toward(vx, 0.0, 2.2)
		x = clampf(x + vx, 15.0, Rules.WIDTH - 15.0)
		cool -= 1
		if held and cool <= 0 and ammo >= g.cost and vy > -3.0:
			ammo -= g.cost
			cool = g.every * Data.FIRE[r.tier()]
			vy = minf(vy, maxf(g.recoil, vy * g.keep)) if not r.smash() else vy
			v -= 1.5 * g.cost
			for i in seen.size():
				var f: Array = seen[i]
				if dead.has(i) or f[2] < y or f[2] > y + 430.0 or f[0] == F.SHELL or f[0] == F.BALLOON:
					continue
				var fx: float = f[1] + f[3] * (k + react) * wise
				if absf(fx - x) < 26.0 + (22.0 if r.gun == "scatter" else 0.0):
					hurt[i] = hurt.get(i, 0) + r.power() * (3 if g.cost > 1 else 1)
					if hurt[i] >= int(Data.FOES[f[0]].hp):
						dead[i] = true
						v += (70.0 if style != "safe" else 40.0) * late
					break
		vy = minf(vy + (Data.FEEL.gravity if vy >= 0.0 else Data.FEEL.rise), most)
		var was := y
		y += vy
		if b.active():
			var rush_now: bool = b.mode == b.Mode.LUNGE or b.move == "lunge" and b.mode == b.Mode.TELL and k > b.TELL.lunge - b.t
			teeth += 16.0 if heed and rush_now else r.speed_now() + maxf(0.0, y - r.HEAD - teeth - b.want(r)) * 0.07
		if b.active() and y - 60.0 < teeth and r.safe < k:
			return v - 330.0 * late
		if heed and b.move == "tongue" and absf(x - b.aim) < 46.0 and (b.mode == b.Mode.TONGUE or k > 46 - b.t):
			v -= 14.0
		if heed:
			for d in b.drops:
				if absf(x - d) < 42.0:
					v -= 5.0
			for q in r.bolts:
				if absf(q.x + q.vx * k - x) < 34.0 and absf(q.y + q.vy * k - (y - 24.0)) < 40.0:
					v -= 60.0
		for i in seen.size():
			if dead.has(i):
				continue
			var f: Array = seen[i]
			var dy: float = f[2] - y
			if dy > 24.0 or dy < -66.0:
				continue
			var fx: float = f[1] + f[3] * (k + react) * wise
			var off := absf(fx - x)
			if smash:
				if off < 58.0:
					dead[i] = true
					v += 60.0 * late
				continue
			if f[0] in Data.RED:
				if off < 38.0 + sloppy * 0.3:
					v -= (260.0 if r.safe < k else 20.0) * late
					dead[i] = true
			elif vy > 0.0 and dy > -8.0:
				if off < 40.0:
					dead[i] = true
					v += (110.0 if style != "safe" else 60.0) * late
					vy = r.bounce()
					ammo = mini(r.max_ammo, ammo + Data.STOMP_AMMO)
			elif off < 30.0 and f[0] != F.BALLOON:
				v -= (240.0 if r.safe < k else 0.0) * late
				dead[i] = true
		if vy > 0.0:
			var row := ceili(was / Rules.CELL - 0.001)
			if y >= row * Rules.CELL:
				var kind := r._support(row * Rules.CELL, x)
				if kind == T.NONE or r.tile(row, int(x / Rules.CELL)) < 0:
					continue
				if smash:
					continue
				if kind in [T.BRICK, T.GEM_BRICK, T.FRAG] and (vy >= Data.FEEL.pound or held and k > 6):
					v += 12.0
					vy *= Data.FEEL.pound_keep
					continue
				match kind:
					T.SPIKE: v -= 240.0 * late
					T.SPRING: v += 50.0
					T.PLANK: v += 120.0
					T.BRICK, T.GEM_BRICK: v += 5.0
					_:
						if style == "air" and r.combo > 0:
							v -= 45.0
						elif style == "mix" and r.combo > 0 and ammo >= 3:
							v -= 45.0
						elif ammo < 4:
							v += 60.0
						else:
							v += 5.0
				y = row * Rules.CELL
				if b.active() and y - teeth < 230.0:
					v -= 120.0
				break
	# 下面有沒有路、離怪獸多遠、剩多少子彈
	if b.active():
		v += clampf(y - teeth, 0.0, 420.0) * 0.18
	v += minf(ammo, 8) * 2.0 + (y - r.feet) * 0.02
	for a in r.alcoves:
		var dy: float = a.floor - r.feet
		if dy > 60.0 and dy < 620.0 and at > a.x0 and at < a.x1:
			v += 60.0
	return v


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


## 首領戰：一樣在腦中先演一遍，左右八個位置、開不開槍，挑最不會受傷又打得到的
func _fight(seen: Array) -> void:
	var b := r.boss
	if rng.randf() < 0.12:
		heed = rng.randf() < wise
	var best := -1e9
	for i in 9:
		var at := 26.0 + i * (Rules.WIDTH - 52.0) / 8.0
		for press in [false, true]:
			var v := _spar(at, press, seen) + rng.randfn(0.0, sloppy * 1.2)
			if absf(at - goal) < 40.0:
				v += 8.0
			if v > best:
				best = v
				goal = at
				fire = press
	goal = clampf(goal + rng.randfn(0.0, sloppy * 0.6), 16.0, Rules.WIDTH - 16.0)
	if b.mode == b.Mode.DYING:
		fire = false


func _spar(at: float, press: bool, seen: Array) -> float:
	var b := r.boss
	var g: Dictionary = Data.GUNS[r.gun]
	var x := r.x
	var y := r.feet
	var vx := r.vx
	var vy := r.vy
	var ammo := r.ammo
	var cool := r.cool
	var v := 0.0
	var open: bool = b.mode == b.Mode.OPEN
	var eyes: Array = b.eyes.duplicate()
	var got := {}
	for k in mini(ahead + 10, 50):
		var late := 1.0 - k * 0.012
		if absf(at - x) > 6.0:
			vx = move_toward(vx, Data.FEEL.run_max * signf(at - x), 2.8)
		else:
			vx = move_toward(vx, 0.0, 2.2)
		x = clampf(x + vx, 15.0, Rules.WIDTH - 15.0)
		cool -= 1
		if press and cool <= 0 and ammo >= g.cost and vy > -3.0:
			ammo -= g.cost
			cool = g.every
			vy = minf(vy, g.recoil)
			v += 16.0 * g.cost if (open and b.mouth(x) or b.mode == b.Mode.DIZZY) and b.y - y < 420.0 else -3.0 * g.cost
		vy = minf(vy + (Data.FEEL.gravity if vy >= 0.0 else Data.FEEL.rise), 15.0)
		y += vy
		if y > b.y:
			y = b.y
			var side := 0 if x < Rules.WIDTH / 2.0 else 1
			if open and b.mouth(x):
				return v - 300.0 * late
			ammo = r.max_ammo
			vy = -b.BOUNCE
			if open and eyes[side]:
				eyes[side] = false
				v += 90.0
			elif b.mode == b.Mode.DIZZY:
				v += 25.0
		if r.safe > k:
			continue
		for i in seen.size():
			var f: Array = seen[i]
			if got.has(i):
				continue
			var off := absf(f[1] + f[3] * (k + react) * wise - x)
			var dy: float = f[2] - y
			if off < 34.0 and dy > -60.0 and dy < 20.0:
				got[i] = true
				v += (40.0 if vy > 0.0 and dy > -10.0 else (0.0 if f[0] == F.BALLOON else -200.0)) * late
		for q in r.bolts:
			if absf(q.x + q.vx * k - x) < 32.0 and absf(q.y + q.vy * k + q.g * k * k * 0.5 - (y - 24.0)) < 38.0:
				return v - 230.0 * late
		if not heed:
			continue
		if b.area == 1:
			var turn: float = 0.66 * sin(b.beat + k * b.SWING * (1.0 if not b.angry() else 1.2))
			var bob := Vector2(Rules.WIDTH / 2.0 + sin(turn) * b.ROD, b.y - b.PIVOT + cos(turn) * b.ROD)
			if absf(bob.x - x) < b.BALL + 14.0 and bob.y > y - 78.0 and bob.y < y + 28.0:
				return v - 230.0 * late
		if b.hot >= 0 and b.hot_t + k >= b.HOT_TELL and y > b.y - 46.0 and (x < Rules.WIDTH / 2.0) == (b.hot == 0):
			return v - 230.0 * late
		for o in b.orbs:
			var fly: float = o.t + k - b.ORB_TELL
			if fly > 0.0:
				var ox: float = 6.0 + o.v * fly if o.left else Rules.WIDTH - 6.0 - o.v * fly
				if absf(ox - x) < 30.0 and absf(o.h - (y - 22.0)) < 38.0:
					return v - 230.0 * late
		if not b.claw.is_empty() and b.claw.t + k >= b.CLAW_TELL and b.claw.t + k < b.CLAW_TELL + 16:
			if (x if b.claw.side == 0 else Rules.WIDTH - x) < b.CLAW_FAR + 8.0:
				return v - 230.0 * late
		for p in b.pillars:
			var on: float = b.age + k - p[1]
			if on >= 0.0 and on < 34.0 and absf(x - p[0]) < 42.0:
				return v - 230.0 * late
		if b.move == "tongue" and open:
			var c: int = (b.t + k) % 74
			if c > 44 and c < 66 and absf(x - (b.aim if b.t % 74 >= 26 else r.x)) < 42.0:
				return v - 230.0 * late
	if x < 140.0 or x > Rules.WIDTH - 140.0:
		v -= b.edge * 0.25
	return v + minf(ammo, 8) * 1.5
