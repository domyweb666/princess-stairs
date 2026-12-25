extends RefCounted
## 首領戰：吃塔怪掉到下面，臉朝上。y 是牠的臉，公主一直在空中。
## 規則跟小怪一樣：閉嘴的時候整張臉都能踩（補滿子彈）；張嘴的時候中間不能碰，要往裡面射，兩邊的眼睛能踩而且最痛。
## 兩隻眼睛都踩到，牠會暈一陣子。

const Data := preload("res://scripts/dive/dive_data.gd")
const F := Data.F
const Cause := Data.Cause

enum Mode { ENTER, SHUT, TELL, OPEN, DIZZY, DYING }

const BOUNCE := 15.4           # 踩在臉上彈多高：重力變大以後，要彈得夠高才有空往嘴裡射
const VIEW := 1000.0             # 臉離畫面上緣多遠
const M0 := 168.0               # 嘴的左右邊界
const M1 := 504.0
const HP := [170, 400, 980]
const NAMES := ["吃塔怪", "吃鐘的吃塔怪", "吞火的吃塔怪"]

var y := 0.0
var area := 0
var hp := 0.0
var max_hp := 0.0
var mode: int = Mode.ENTER
var t := 0
var round_n := 0                # 第幾次張嘴
var move := ""
var eyes := [true, true]        # 這次張嘴，眼睛還沒被踩
var hit_t := -99
var stomp_t := -99
var stomps := 0
var suck := 0.0
var aim := 0.0
var tongue := 0.0
var tongue_hit := false
var pillars: Array = []         # 火柱：[x, 第幾拍噴]
var gears: Array = []           # 第二區：閉嘴時在臉上滾的齒輪 [x, dir]
var shots_left := 0
var age := 0
var orbs: Array = []            # 要從牆上射的：{left, h, t}
var beat := 0.0
var swing := 0.0                # 第二區的大鐘擺現在的角度
var hot := -1                   # 第三區閉嘴時哪半邊臉要燒：0 左 1 右
var hot_t := 0
const SWING := 0.024
const PIVOT := 640.0            # 鐘擺掛在臉上面多高
const ROD := 470.0
const BALL := 30.0
const ORB_TELL := 36
const HOT_TELL := 46
var edge := 0                   # 公主貼在同一邊多久了
var edge_side := -1
var claw := {}                  # 躲在牆邊太久，爪子從那面牆掃過來：{side, t}
const CLAW_TELL := 46
const CLAW_FAR := 176.0
const CLAW_HIGH := 470.0


func begin(r) -> void:
	area = r.area()
	max_hp = HP[area] * (1.0 + int(r.opts.hard) * 0.12)
	hp = max_hp
	y = r.cam + VIEW + 420.0


func angry() -> bool:
	return hp < max_hp * 0.5


func mouth(at: float) -> bool:
	return at > M0 and at < M1


func _go(m: int) -> void:
	mode = m
	t = 0


func step(r) -> void:
	t += 1
	age += 1
	match mode:
		Mode.ENTER:
			y -= 420.0 / 52.0
			if t >= 52:
				r.events.append({"id": "roar", "x": Data.WIDTH / 2.0, "y": y})
				_go(Mode.SHUT)
		Mode.SHUT:
			if t == 1 and area == 2:
				hot = 0 if r.x < Data.WIDTH / 2.0 else 1
				hot_t = 0
			if t == 1 and area == 1 and angry():
				gears = [[40.0, 1]] if r.x > Data.WIDTH / 2.0 else [[Data.WIDTH - 40.0, -1]]   # 從離她遠的那邊滾出來
			if t > (88 if not angry() else 62 - area * 8) or stomps >= 3 and t > 22:
				_choose(r)
		Mode.TELL:
			if t >= (38 if not angry() else 34):
				_open(r)
		Mode.OPEN:
			_attack(r)
			if t > (134 if move != "suck" else 180):
				_close()
		Mode.DIZZY:
			suck = 0.0
			if t > 134:
				_close()
		Mode.DYING:
			if t % 7 == 0 and t < 100:
				r.events.append({"id": "blast", "x": r.rng.randf_range(60.0, Data.WIDTH - 60.0), "y": y + r.rng.randf_range(-60.0, 120.0), "r": 90.0 + t})
				r._spill(r.rng.randf_range(100.0, Data.WIDTH - 100.0), y - 20.0, 4)
			if t == 76:
				r.events.append({"id": "boss_boom", "x": Data.WIDTH / 2.0, "y": y})
			if t > 76:
				y += (t - 76) * 0.5
			r.safe = maxi(r.safe, 2)
			if r.feet > y and t < 108:      # 牠還沒掉下去之前，臉上還站得住
				r.feet = y
				r.vy = -9.0
			if t > 128:
				r.end_boss()
			return
	_orbs(r)
	_swing(r)
	_heat(r)
	_claw(r)
	_gears(r)
	_pillars(r)
	_helpers(r)
	_touch(r)


func _choose(r) -> void:
	var pool: Array = [["fan", "tongue"], ["fan", "tongue", "cross"], ["fan", "pillar", "tongue", "suck"]][area]
	pool = pool.filter(func(m): return m != move)
	if round_n == 0:
		pool = [["fan", "cross", "pillar"][area]]        # 每隻的第一招不一樣
	move = pool[r.rng.randi_range(0, pool.size() - 1)]
	aim = r.x
	gears.clear()
	stomps = 0
	_go(Mode.TELL)
	r.events.append({"id": "boss_tell", "move": move})


func _open(r) -> void:
	round_n += 1
	eyes = [true, true]
	tongue = 0.0
	tongue_hit = false
	shots_left = [2, 2, 3][area] + (1 if angry() else 0)
	pillars.clear()
	_go(Mode.OPEN)
	r.events.append({"id": "boss_open"})


func _close() -> void:
	suck = 0.0
	tongue = 0.0
	stomps = 0
	_go(Mode.SHUT)


func _attack(r) -> void:
	match move:
		"fan":
			if t % (36 if not angry() else 29) == 14 and shots_left > 0:
				shots_left -= 1
				var n := 3 if area < 2 or not angry() else 5
				var base := clampf((r.x - Data.WIDTH / 2.0) * 0.013, -3.0, 3.0)
				for i in n:
					r._bolt("rubble" if area < 2 else "fire", Data.WIDTH / 2.0, y - 6.0, base + (i - (n - 1) / 2.0) * (3.1 if n == 3 else 2.3), -13.6, 0.155)
				r.events.append({"id": "spit", "x": Data.WIDTH / 2.0, "y": y})
		"tongue":                    # 舌頭往上戳：先跟著、再鎖定、再出手
			var c := t % 74
			if c < 26:
				aim = clampf(r.x, M0 + 20.0, M1 - 20.0)
				tongue = 0.0
				tongue_hit = false
			elif c == 44:
				r.events.append({"id": "lick", "x": aim, "y": y})
			elif c > 44 and c <= 53:
				tongue += 100.0
			elif c > 62:
				tongue = maxf(0.0, tongue - 90.0)
			if tongue > 0.0 and not tongue_hit and absf(r.x - aim) < 34.0 and r.feet > y - tongue:
				tongue_hit = true
				if r.safe <= 0:
					r._hurt(Cause.TONGUE)
		"cross":                     # 兩邊牆上輪流射
			if t % (36 if not angry() else 30) == 16 and shots_left > 0:
				shots_left -= 1
				var left: bool = r.rng.randf() < 0.5
				var h: float = clampf(r.feet - 20.0, r.cam + 240.0, y - 130.0)
				orbs.append({"left": left, "h": h, "t": 0, "v": 5.2})
				orbs.append({"left": not left, "h": h - 190.0, "t": 0, "v": 4.2})
				r.events.append({"id": "orb_tell", "x": 10.0 if left else Data.WIDTH - 10.0, "y": h})
		"pillar":
			if t % (50 if not angry() else 42) == 8 and shots_left > 0:
				shots_left -= 1
				pillars.append([clampf(r.x, 60.0, Data.WIDTH - 60.0), age + 46])
				if angry():
					pillars.append([Data.WIDTH - clampf(r.x, 60.0, Data.WIDTH - 60.0) if absf(r.x - Data.WIDTH / 2.0) > 110.0 else 80.0, age + 46])
				r.events.append({"id": "smoke", "x": r.x, "y": y})
		"suck":                      # 往嘴裡吸：要一直開槍撐住，也正好打得最痛
			suck = clampf(suck + 0.03, 0.0, 1.0) if t < 150 else maxf(0.0, suck - 0.06)


func _pillars(r) -> void:
	for p in pillars:
		var on: int = age - p[1]
		if on == 0:
			r.events.append({"id": "pillar", "x": p[0], "y": y})
		if on >= 0 and on < 34 and absf(r.x - p[0]) < 34.0 and r.safe <= 0:
			r._hurt(Cause.FLAME)
	pillars = pillars.filter(func(p): return age - p[1] < 34)


## 牆上先亮箭頭，0.6 秒後才射
func _orbs(r) -> void:
	for o in orbs:
		o.t += 1
		if o.t == ORB_TELL:
			r._bolt("orb", 6.0 if o.left else Data.WIDTH - 6.0, o.h, o.v if o.left else -o.v, 0.0, 0.0)
			r.events.append({"id": "cannon", "x": 10.0 if o.left else Data.WIDTH - 10.0, "y": o.h})
	orbs = orbs.filter(func(o): return o.t < ORB_TELL)


func ball() -> Vector2:
	return Vector2(Data.WIDTH / 2.0 + sin(swing) * ROD, y - PIVOT + cos(swing) * ROD)


## 鐘樓的大鐘擺：一直來回，最低點剛好掃過往嘴裡射的位置
func _swing(r) -> void:
	if area != 1 or mode == Mode.ENTER:
		return
	beat += SWING * (1.0 if not angry() else 1.2)
	swing = 0.66 * sin(beat)
	var b := ball()
	if r.safe <= 0 and absf(r.x - b.x) < BALL + 8.0 and b.y > r.feet - 48.0 - BALL * 0.7 and b.y < r.feet + BALL * 0.7:
		r._hurt(Cause.PENDULUM)


## 熔岩區：閉嘴時半邊臉會燒起來，先冒煙再燒
func _heat(r) -> void:
	if hot < 0:
		return
	hot_t += 1
	if hot_t == HOT_TELL:
		r.events.append({"id": "pillar", "x": Data.WIDTH * (0.25 if hot == 0 else 0.75), "y": y})
	if mode != Mode.SHUT and mode != Mode.TELL or hot_t > HOT_TELL + 100:
		hot = -1
		return
	if hot_t >= HOT_TELL and r.safe <= 0 and r.feet > y - 40.0 and (r.x < Data.WIDTH / 2.0) == (hot == 0):
		r._hurt(Cause.HOT)
		r.vy = -16.0


## 一直貼著同一面牆，牠就伸爪子過去掃
func _claw(r) -> void:
	if not claw.is_empty():
		claw.t += 1
		if claw.t == CLAW_TELL:
			r.events.append({"id": "claw", "x": 60.0 if claw.side == 0 else Data.WIDTH - 60.0, "y": y - 160.0})
		var near: float = r.x if claw.side == 0 else Data.WIDTH - r.x
		if claw.t >= CLAW_TELL and claw.t < CLAW_TELL + 16 and near < CLAW_FAR and r.feet > y - CLAW_HIGH and r.safe <= 0:
			r._hurt(Cause.CLAW)
			r.vx = 9.0 if claw.side == 0 else -9.0
			r.shove = 14
		if claw.t > CLAW_TELL + 34:
			claw = {}
		return
	var side := 0 if r.x < 150.0 else (1 if r.x > Data.WIDTH - 150.0 else -1)
	if side < 0 or side != edge_side:
		edge = maxi(0, edge - 4) if side < 0 else 0
		edge_side = side if side >= 0 else edge_side
		return
	edge += 1
	if edge > 150 and mode in [Mode.SHUT, Mode.TELL, Mode.OPEN]:
		claw = {"side": side, "t": 0}
		edge = 0
		r.events.append({"id": "claw_tell", "x": 30.0 if side == 0 else Data.WIDTH - 30.0, "y": r.feet})


func _gears(r) -> void:
	for g in gears:
		g[0] += g[1] * (3.2 if not angry() else 4.2)
		if g[0] < 34.0 or g[0] > Data.WIDTH - 34.0:
			g[1] = -g[1]
		if absf(r.x - g[0]) < 32.0 and r.feet > y - 44.0 and r.safe <= 0:
			var f = r.Foe.new()
			f.kind = F.GEAR
			f.x = g[0]
			f.y = y - 20.0
			r._hurt(Cause.FOE, f)
			r.vy = -16.0


## 氣球和小怪：空中的彈藥補給，也讓連擊接得下去
func _helpers(r) -> void:
	if mode == Mode.ENTER:
		return
	if age % 210 == 60 and r.foes.size() < 6:
		r._spawn(F.BALLOON, Vector2(r.rng.randf_range(90.0, Data.WIDTH - 90.0), y - 10.0))
	if age % (300 - area * 30) == 150 and r.foes.size() < 6:
		for s in [40.0, Data.WIDTH - 40.0]:
			var h: float = r.rng.randf_range(r.cam + 430.0, y - 260.0)
			if r.foes.any(func(o): return absf(o.y - h) < 70.0 and absf(o.x - s) < 220.0):      # 不疊在一起
				continue
			var f = r._spawn(F.JELLY if area < 2 or r.rng.randf() < 0.6 else F.BAT, Vector2(s, h))
			f.dir = 1 if s < 100.0 else -1


func _touch(r) -> void:
	if r.feet < y or mode == Mode.ENTER and t < 30:
		if r.feet > y and mode == Mode.ENTER:
			r.feet = y
			r.vy = -12.0
		return
	var open := mode == Mode.OPEN
	if open and mouth(r.x):
		r.feet = y
		if r.safe <= 0:
			r._hurt(Cause.BOSS)
		if r.phase == r.Phase.PLAY:
			r.vy = -19.0
			r._refill()
		return
	r.feet = y
	r.vy = -BOUNCE
	r.jump_hold = r.held
	r._refill()
	r.stat.stomps += 1
	stomps += 1
	stomp_t = r.tick
	var side := 0 if r.x < Data.WIDTH / 2.0 else 1
	if open:
		if eyes[side]:
			eyes[side] = false
			_damage(r, 8.0 * r.power(), "eye")
			r.events.append({"id": "eye", "x": 84.0 if side == 0 else Data.WIDTH - 84.0, "y": y})
			_streak(r)
			if not eyes[0] and not eyes[1] and mode == Mode.OPEN:
				tongue = 0.0
				pillars.clear()
				_go(Mode.DIZZY)
				r.events.append({"id": "boss_dizzy"})
		else:                   # 踩在閉起來的眼睛上：被眼皮彈到對面去，不能一直躲在同一邊
			r.vy = -18.0
			r.vx = 11.0 if side == 0 else -11.0
			r.shove = 20
			r.events.append({"id": "boss_fling", "x": r.x, "y": y, "dir": 1 if side == 0 else -1})
		return
	_damage(r, 3.0 * r.power() if mode == Mode.DIZZY else 0.5, "stomp")
	r.events.append({"id": "boss_stomp", "x": r.x, "y": y})
	_streak(r)


## 踩到首領也算連擊
func _streak(r) -> void:
	var up: bool = r._add_combo(1)
	r.events.append({"id": "streak", "x": r.x, "y": r.feet, "combo": r.combo, "tier": r.tier(), "up": up})


## 子彈打到臉。嘴張開打中間、暈的時候打哪裡都算；閉著嘴彈開
func shot(r, at: float, dmg: int) -> void:
	if mode == Mode.DIZZY or mode == Mode.OPEN and mouth(at):
		_damage(r, float(dmg), "shot")
		r.events.append({"id": "boss_hit", "x": at, "y": y + (40.0 if mode == Mode.OPEN else 0.0)})
	elif mode in [Mode.SHUT, Mode.TELL, Mode.OPEN]:
		r.events.append({"id": "clang", "x": at, "y": y})


func _damage(r, dmg: float, _how: String) -> void:
	if mode in [Mode.ENTER, Mode.DYING]:
		return
	var was := angry()
	hp -= dmg
	hit_t = r.tick
	if hp > 0.0:
		if angry() and not was:
			r.events.append({"id": "roar", "x": Data.WIDTH / 2.0, "y": y})
		return
	hp = 0.0
	r.stat["boss%d_sec" % (area + 1)] = r.stat.get("boss%d_sec" % (area + 1), 0) + age / 60
	suck = 0.0
	tongue = 0.0
	pillars.clear()
	claw = {}
	orbs.clear()
	hot = -1
	gears.clear()
	r.bolts.clear()
	_go(Mode.DYING)
	r.events.append({"id": "boss_dead", "x": Data.WIDTH / 2.0, "y": y})
