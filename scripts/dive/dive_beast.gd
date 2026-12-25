extends RefCounted
## 在上面追的吃塔怪。y 是牙齒尖端那條線：公主的頭碰到就被咬。
## 每個函式都收規則 r，自己不記著它（互相記著會收不掉記憶體）。

const Data := preload("res://scripts/dive/dive_data.gd")
const F := Data.F
const Cause := Data.Cause

enum Mode { SLEEP, CHASE, TELL, LUNGE, BACK, TONGUE, SPIT, INHALE, STUN, WAKE, BLOCKED, DIVE, AWAY, BITE }

const TELL := {"lunge": 48, "tongue": 54, "spit": 50, "inhale": 40}      # 預告幾拍
const LOCK := 16                # 舌頭最後幾拍鎖定不動
const LUNGE_SPEED := 17.0
const LUNGE_FAR := 340.0
const TONGUE_W := 25.0
const BITE_HOLD := 9            # 咬住停幾拍

var y := 0.0
var mode: int = Mode.SLEEP
var t := 0
var move := ""                  # 正在準備或正在出的招
var anger := 0.0                # 0 到 100
var cool := 260
var burst := 0
var slack := 0.0                # 被打退、還沒追回來的距離
var leash := 40.0             # 平常跟在畫面上緣多遠（負的在畫面外）
var from_y := 0.0
var aim := 0.0
var tongue := 0.0               # 舌頭伸多長
var tongue_hit := false
var drops: Array = []           # 磚頭會掉在哪幾條線
var pull := 0.0                 # 吸氣多強
var stun := 0
var pain := 0                   # 痛的表情還有幾拍
var chew := 0
var still := 0                  # 公主停著多久了
var low_feet := 0.0
var bite_y := 0.0
var near := false               # 這招出手時離公主夠近，躲過才算數


func active() -> bool:
	return not mode in [Mode.SLEEP, Mode.WAKE, Mode.BLOCKED, Mode.DIVE, Mode.AWAY, Mode.BITE]


## 給畫面用的心情
func mood() -> String:
	if stun > 0:
		return "dizzy"
	if pain > 0:
		return "hurt"
	if mode == Mode.SLEEP:
		return "calm"
	if mode == Mode.WAKE:
		return "wide"
	if mode in [Mode.TELL, Mode.LUNGE, Mode.BITE]:
		return "mad" if anger > 60.0 else "angry"
	if anger > 66.0:
		return "mad"
	return "angry" if anger > 33.0 else "normal"


func speed(r) -> float:
	var v: float = r.info().speed * float(Data.ROUTES[r.route].beast) * (1.0 + int(r.opts.hard) * 0.06)
	v *= 1.0 + anger * 0.0032
	if r.opts.outfit == "ice":
		v *= 0.8
	# 一關裡面慢慢加快，過關再放鬆
	return v * (0.9 + 0.22 * r.progress())


func step(r) -> void:
	t += 1
	pain = maxi(0, pain - 1)
	chew = maxi(0, chew - 1)
	slack = maxf(0.0, slack - 1.5)
	match mode:
		Mode.SLEEP:
			y = r.cam + 236.0
			if r.stat.shots > 0 or r.tick > 900:       # 開槍的聲音把牠吵醒
				mode = Mode.WAKE
				t = 0
				r.events.append({"id": "wake", "x": Data.WIDTH / 2.0, "y": y})
			return
		Mode.WAKE:                      # 嚇一跳往上縮，再開始追
			y = maxf(y - 5.0, r.cam + 20.0)
			if t > 45:
				mode = Mode.CHASE
				slack = r.cam + leash - y if y < r.cam + leash else 0.0
			return
		Mode.BLOCKED:
			y = r.rest.gate - 8.0 if not r.rest.is_empty() else y
			if t % 74 == 0:
				r.events.append({"id": "bang", "x": Data.WIDTH / 2.0, "y": y})
			return
		Mode.DIVE:
			if t > 70 and r.feet > low_feet + 620.0:
				r.start_boss()
			return
		Mode.BITE:
			if t <= BITE_HOLD:
				y = bite_y
			else:
				y = lerpf(y, r.cam + leash - 230.0, 0.13)
			if t > 46:
				mode = Mode.CHASE
				t = 0
				slack = maxf(0.0, r.cam + leash - y)
			return
		Mode.AWAY:
			if r.feet > low_feet + 480.0 or t > 260 and low_feet < 1e11:
				mode = Mode.CHASE
				t = 0
				y = r.cam - 260.0
				slack = 200.0
				cool = 240
				r.events.append({"id": "back", "x": Data.WIDTH / 2.0, "y": y})
			return
	_hunger(r)
	_eat(r)
	if stun > 0:
		stun -= 1
		pull = 0.0
		if stun == 0:
			burst = 60
		_bite(r)
		return
	match mode:
		Mode.CHASE:
			_follow(r)
			cool -= 1
			if cool <= 0:
				_pick(r)
		Mode.TELL:
			_follow(r, 0.35)
			_tell(r)
		Mode.LUNGE:
			y += LUNGE_SPEED
			if y > from_y + LUNGE_FAR or t > 26:
				_end(r, r.safe <= 0 and near)
				mode = Mode.BACK
		Mode.BACK:
			y -= 2.2
			if t > 36:
				mode = Mode.CHASE
		Mode.TONGUE:
			_lick(r)
		Mode.INHALE:
			_follow(r, 0.8)
			pull = minf(1.0, pull + 0.08) if t < 110 else pull - 0.08
			for c in r.coins:
				c.y -= 3.0 * pull
			if t > 110 and pull <= 0.0:
				pull = 0.0
				_end(r, false)
	_bite(r)


## 跟著鏡頭往下，永遠不會被甩開太遠
func _follow(r, k := 1.0) -> void:
	var want := lerpf(40.0, 235.0, clampf(anger / 75.0, 0.0, 1.0))
	leash = move_toward(leash, want, 2.2)
	y += speed(r) * k * (1.5 if burst > 0 else 1.0)
	burst = maxi(0, burst - 1)
	y = maxf(y, r.cam + leash - slack)


## 公主停著不走，牠越來越餓
func _hunger(r) -> void:
	if r.feet > low_feet + 30.0:
		low_feet = r.feet
		still = 0
	else:
		still += 1
	if still > 45:
		anger = minf(100.0, anger + 0.4)
	else:
		anger = maxf(0.0, anger - 0.045)


## 漏掉的怪被牠吃掉：變快、變生氣。吃到炸彈就暈
func _eat(r) -> void:
	for f in r.foes.duplicate():
		if f.y > y - 6.0 or f.y < r.cam - 700.0:
			continue
		if f.kind == F.BOMB:
			f.gone = true
			r.foes.erase(f)
			stun = 270
			anger = 0.0
			slack = 0.0
			_calm()
			r.stat.bombs += 1
			r.events.append({"id": "swallow", "x": f.x, "y": y})
			r._spill(f.x, y + 20.0, 16)
			continue
		if f.kind == F.BALLOON or stun > 0:
			continue
		f.gone = true
		r.foes.erase(f)
		r.stat.eaten += 1
		chew = 26
		if r.has(Data.R.CHILI):
			stun = maxi(stun, 80)
			_calm()
			r.events.append({"id": "chili", "x": f.x, "y": y})
		else:
			anger = minf(100.0, anger + 1.5 + r.stage * 0.22)
			burst = maxi(burst, 26)
			r.events.append({"id": "eat", "x": f.x, "y": y, "kind": f.kind})


func _calm() -> void:
	mode = Mode.CHASE
	move = ""
	tongue = 0.0
	pull = 0.0
	drops.clear()
	cool = 200


func _pick(r) -> void:
	var moves: Array = r.info().moves
	if moves.is_empty() or r.frozen or r.gap() > 620.0 or not r.rest.is_empty() and r.rest.gate - r.feet < 700.0:
		cool = 30
		return
	move = moves[r.rng.randi_range(0, moves.size() - 1)]
	mode = Mode.TELL
	t = 0
	drops.clear()
	tongue_hit = false
	if move == "spit":
		_aim_drops(r)
	r.events.append({"id": "tell", "move": move, "x": r.x, "y": y})


## 磚頭掉三條線，彼此至少隔 130，一定站得進去
func _aim_drops(r) -> void:
	drops = [clampf(r.x, 60.0, Data.WIDTH - 60.0)]
	var tries := 0
	while drops.size() < 3 and tries < 40:
		tries += 1
		var at: float = r.rng.randf_range(50.0, Data.WIDTH - 50.0)
		if drops.all(func(d): return absf(d - at) > 150.0):
			drops.append(at)


func _tell(r) -> void:
	var long: int = TELL[move]
	if move == "tongue" and t < long - LOCK:
		aim = r.x
	if t < long:
		return
	t = 0
	near = r.gap() < 460.0
	match move:
		"lunge":
			mode = Mode.LUNGE
			from_y = y
			r.events.append({"id": "lunge", "x": Data.WIDTH / 2.0, "y": y})
		"tongue":
			mode = Mode.TONGUE
			tongue = 0.0
			r.events.append({"id": "lick", "x": aim, "y": y})
		"spit":
			for d in drops:
				r._bolt("rubble", d, y - 20.0, 0.0, 9.0, 0.32)
			r.events.append({"id": "spit", "x": Data.WIDTH / 2.0, "y": y})
			_end(r, false)
		"inhale":
			mode = Mode.INHALE
			pull = 0.0
			r.events.append({"id": "inhale", "x": Data.WIDTH / 2.0, "y": y})


func _lick(r) -> void:
	_follow(r, 0.3)
	if t <= 9:
		tongue += 105.0
	elif t > 22:
		tongue -= 62.0
	if tongue > 0.0 and t <= 24:
		for f in r.foes.duplicate():
			if f.kind != F.BOMB and absf(f.x - aim) < TONGUE_W + 14.0 and f.y > y and f.y < y + tongue:
				f.gone = true
				r.foes.erase(f)
				r.events.append({"id": "poof", "x": f.x, "y": f.y})
		if not tongue_hit and absf(r.x - aim) < TONGUE_W + 10.0 and r.feet - r.BODY < y + tongue and r.feet > y:
			tongue_hit = true
			if r.safe <= 0:
				r._hurt(Cause.TONGUE)
				r.vy = -7.0
	if t > 22 and tongue <= 0.0:
		tongue = 0.0
		_end(r, near and not tongue_hit and absf(r.x - aim) < 220.0)


## 一招結束。dodged：離得夠近又沒被打到
func _end(r, dodged: bool) -> void:
	mode = Mode.CHASE
	t = 0
	move = ""
	drops.clear()
	pull = 0.0
	anger = maxf(0.0, anger - 26.0)
	cool = int(lerpf(330.0, 170.0, anger / 100.0) * (1.0 - r.stage * 0.03)) + r.rng.randi_range(0, 60)
	if not dodged:
		return
	r.stat.dodge += 1
	r.events.append({"id": "dodge", "x": r.x, "y": r.feet})
	if r.has(Data.R.DODGE):
		r._refill()
		stun = 60
		r._spill(r.x, r.feet - 30.0, 4)


func _bite(r) -> void:
	if r.feet - r.HEAD >= y or r.safe > 0 or r.phase != r.Phase.PLAY:
		return
	r._hurt(Cause.BITE)
	_calm()
	anger = maxf(0.0, anger - 40.0)
	cool = 260
	if r.phase != r.Phase.PLAY:
		return
	mode = Mode.BITE            # 嘴合在她頭上停一下，再慢慢縮回去
	t = 0
	bite_y = r.feet - r.HEAD + 34.0
	y = bite_y
	# 嘴一合把腳下的地板咬穿，人往下掉
	var row := roundi(r.feet / Data.CELL)
	for dx in [-Data.CELL, 0.0, Data.CELL]:
		var col := int(floorf((r.x + dx) / Data.CELL))
		var k: int = r.tile(row, col)
		if not k in [Data.T.NONE, Data.T.SLAB, Data.T.HATCH, Data.T.PLANK]:
			r.events.append({"id": "break", "kind": k, "x": (col + 0.5) * Data.CELL, "y": (row + 0.5) * Data.CELL})
			r.rows[row][col] = Data.T.NONE
	r.grounded = false
	r.vy = 10.0


## 打倒怪、踩彈簧：牠往後縮
func push(r, d: float) -> void:
	if not active():
		return
	if d >= 54.0:
		pain = maxi(pain, 9)
	if mode in [Mode.LUNGE, Mode.TONGUE]:
		return
	slack = maxf(slack, minf(240.0, r.cam + leash - y + d))
	y = maxf(y - d, r.cam + leash - slack)
	anger = maxf(0.0, anger - 1.6)


## 往上飛的子彈打到臉
func poke(r, s) -> void:
	push(r, 14.0 + s.dmg * 6.0)
	r.events.append({"id": "poke", "x": s.x, "y": y})


func block(_r, _gate: float) -> void:
	_calm()
	mode = Mode.BLOCKED
	stun = 0
	t = 0
	anger = maxf(0.0, anger * 0.4)


func dive(r) -> void:
	mode = Mode.DIVE
	t = 0
	low_feet = r.feet
	y = r.cam - 2000.0


## 離開樓梯間：牠撞破鐵門追下來。首領戰之後是從上面爬回來
func resume(r, floor_y: float, after_boss: bool) -> void:
	mode = Mode.AWAY
	low_feet = floor_y
	t = 0
	y = r.cam - 900.0
	leash = 0.0
	anger = 70.0 if r.route == "short" else (0.0 if after_boss else minf(anger, 20.0))
