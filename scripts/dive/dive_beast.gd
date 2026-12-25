extends RefCounted
## 在上面追的吃塔怪。y 是牙齒尖端那條線：公主的頭碰到就被咬。
## 每個函式都收規則 r，自己不記著它（互相記著會收不掉記憶體）。

const Data := preload("res://scripts/dive/dive_data.gd")
const F := Data.F
const Cause := Data.Cause

enum Mode { SLEEP, CHASE, TELL, LUNGE, BACK, TONGUE, SPIT, INHALE, STUN, WAKE, BLOCKED, DIVE, AWAY, BITE }

## 節奏是一波一波的：平常貼在後面（want），隔幾秒衝一次（lunge），衝完喘口氣離遠一點（relief），再貼回來。
const TELL := {"lunge": 40, "tongue": 50, "spit": 44, "inhale": 38}      # 預告幾拍
const LOCK := 21                # 舌頭最後幾拍鎖定不動
const LUNGE_LONG := 58          # 衝多久
const LUNGE_BASE := [13.6, 14.6, 15.2]  # 每一區衝刺時當成公主掉多快。直直往下掉就剛好咬不到，煞車、站著就會被追上
const LUNGE_AIM := 62.0         # 直直往下掉的話，衝到最後牙齒離頭頂多遠
const EASE := [1.8, 2.3, 2.8]   # 每一區，最後那一小段一拍最多再逼近幾 px
const STILL := [5.2, 6.0, 6.8]  # 她停著的時候一拍逼近幾 px：從張嘴到咬到大約半秒
const RELIEF := 130             # 衝完喘幾拍
const RELIEF_FAR := 170.0       # 喘的時候多離多遠
const CLOSE := 118.0            # 牙齒離頭頂這麼近，再逃掉就算驚險
const CLEAR := 26.0             # 從最近的那一刻又拉開這麼多，就是逃掉了
const FAR := 640.0              # 再怎麼快也不會離牠比這更遠
const TONGUE_W := 25.0
const BITE_HOLD := 9            # 咬住停幾拍

var y := 0.0
var mode: int = Mode.SLEEP
var t := 0
var move := ""                  # 正在準備或正在出的招
var anger := 0.0                # 0 到 100
var cool := 260
var burst := 0
var hang := 0                   # 貼在她後面沒動作幾拍了
var relief := 0                 # 還要喘幾拍
var pace := 0.0                 # 這一拍實際爬了多快，畫面用
var grazing := false            # 正貼在她頭上，還沒逃掉也還沒咬到
var graze_low := 0.0            # 這次最近到多近
var graze_cool := 0
var aim := 0.0
var tongue := 0.0               # 舌頭伸多長
var tongue_hit := false
var drops: Array = []           # 磚頭會掉在哪幾條線
var pull := 0.0                 # 吸氣多強
var stun := 0
var pain := 0                   # 痛的表情還有幾拍
var chew := 0
var cough := 0                  # 辣椒醬：嗆完一次要隔多久才會再嗆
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
	if mode in [Mode.TELL, Mode.LUNGE, Mode.BITE] or grazing:       # 要咬人的時候不會喊痛
		return "mad" if anger > 60.0 or mode == Mode.BITE else "angry"
	if pain > 0:
		return "hurt"
	if mode == Mode.SLEEP:
		return "calm"
	if mode == Mode.WAKE:
		return "wide"
	if anger > 66.0:
		return "mad"
	return "angry" if anger > 33.0 else "normal"


func speed(r) -> float:
	var v: float = r.info().speed * float(Data.ROUTES[r.route].beast) * (1.0 + int(r.opts.hard) * 0.06)
	v *= 1.0 + anger * 0.004
	if r.opts.outfit == "ice":
		v *= 0.8
	# 一關裡面慢慢加快，過關再放鬆
	return v * (0.88 + 0.28 * r.progress())


## 平常想貼多近：越生氣越近，剛衝完遠一點
func want(r) -> float:
	var w: float = float(r.info().want) - anger * 0.9 - r.progress() * 25.0
	if relief > 0:
		w += RELIEF_FAR
	if r.opts.outfit == "ice":
		w += 50.0
	return maxf(130.0, w)


func step(r) -> void:
	t += 1
	pain = maxi(0, pain - 1)
	chew = maxi(0, chew - 1)
	relief = maxi(0, relief - 1)
	cough = maxi(0, cough - 1)
	graze_cool = maxi(0, graze_cool - 1)
	var was := y
	_move(r)
	pace = y - was
	_graze(r)


## 牙齒擦過頭髮又逃掉：給她一大口氣
func _graze(r) -> void:
	if not active() or r.frozen or r.phase != r.Phase.PLAY or r.safe > 0 and not r.smash():
		grazing = false
		return
	var g: float = r.gap()
	if g < CLOSE and graze_cool <= 0 and not grazing and not r.smash():
		grazing = true
		graze_low = g
	if not grazing:
		return
	graze_low = minf(graze_low, g)
	if g > graze_low + CLEAR and not r.grounded:
		grazing = false
		graze_cool = 170
		relief = maxi(relief, 70)
		if mode == Mode.LUNGE:
			t = LUNGE_LONG
		r.near_miss()


func _move(r) -> void:
	match mode:
		Mode.SLEEP:
			y = r.cam + 236.0
			if r.stat.shots > 0 or r.tick > 900:       # 開槍的聲音把牠吵醒
				mode = Mode.WAKE
				t = 0
				r.events.append({"id": "wake", "x": Data.WIDTH / 2.0, "y": y})
			return
		Mode.WAKE:                      # 嚇一跳往上縮，再開始追
			y = maxf(y - 7.0, r.cam + 10.0)
			if t > 26:
				mode = Mode.CHASE
				cool = 200 if r.opts.first else 130
			return
		Mode.BLOCKED:
			y = r.rest.gate - 8.0 if not r.rest.is_empty() else y
			if t % 74 == 0:
				r.events.append({"id": "bang", "x": Data.WIDTH / 2.0, "y": y})
			return
		Mode.DIVE:
			if t > 58 and r.feet > low_feet + 620.0:
				r.start_boss()
			return
		Mode.BITE:
			if t <= BITE_HOLD:
				y = bite_y
			else:
				y = lerpf(y, r.feet - r.HEAD - (150.0 if t < 40 else 400.0), 0.2)     # 咬完還貼在後面嚼一下才退
			if t > 58:
				mode = Mode.CHASE
				t = 0
				relief = RELIEF
			return
		Mode.AWAY:
			if r.feet > low_feet + 420.0 or t > 200 and low_feet < 1e11:
				mode = Mode.CHASE
				t = 0
				y = r.feet - r.HEAD - 560.0
				cool = 150
				r.events.append({"id": "back", "x": Data.WIDTH / 2.0, "y": y})
			return
	_hunger(r)
	_eat(r)
	if stun > 0:
		stun -= 1
		pull = 0.0
		if stun == 0:
			burst = 60
		y = maxf(y, r.feet - r.HEAD - FAR)
		_bite(r)
		return
	match mode:
		Mode.CHASE:
			_follow(r)
			cool -= 1
			if r.gap() < want(r) + 90.0 and relief <= 0:       # 貼著不動太久會變成背景，差不多就要出招
				hang += 1
				if hang > (190 if r.opts.first and r.stage < 2 else 105):
					cool = mini(cool, 0)
			else:
				hang = 0
			if cool <= 0:
				_pick(r)
		Mode.TELL:
			_follow(r, 0.8)
			_tell(r)
		Mode.LUNGE:
			_charge(r)
		Mode.BACK:                      # 衝過頭，喘一下
			y += speed(r) * 0.5
			y = maxf(y, r.feet - r.HEAD - FAR)
			if t > 26:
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


## 貼在她後面。離太遠就加速補上來，已經夠近就只用自己的速度往下爬（她停下來就會被追到）
func _follow(r, k := 1.0) -> void:
	var g: float = r.gap()
	var w := want(r)
	var v := speed(r) * k * (1.35 if burst > 0 else 1.0)
	burst = maxi(0, burst - 1)
	if g > w:
		v = maxf(v, r.flow * k) + (g - w) * 0.08 * k
	elif relief > 0:
		v *= 0.3
	y = maxf(y + _ease(r, minf(v, 30.0), 170.0, EASE[r.area()]), r.feet - r.HEAD - FAR)


## 最後一小段：她還在往下掉，就慢慢逼近，讓她有機會擦著牙齒逃掉；她停住或煞太久，嘴就直接合上來，不會等她
func _ease(r, v: float, near_by: float, most: float) -> float:
	if r.gap() >= near_by:
		return v
	if r.fast < 4.5:
		most = STILL[r.area()]
		v = maxf(v, most)
	return minf(v, maxf(r.moved, 0.0) + most)


## 衝刺：照「她直直往下掉」算好剛好擦過去的速度。打倒怪會把牠往回推
func _charge(r) -> void:
	var base: float = LUNGE_BASE[r.area()] * (0.86 if r.opts.outfit == "bunny" else 1.0)
	base = maxf(base, r.fast) * (1.0 + int(r.opts.hard) * 0.02)      # 她掉多快牠就跟多快，再慢慢逼近
	var left := maxf(12.0, LUNGE_LONG - t)
	var v: float = base + clampf((r.gap() - LUNGE_AIM) / left * 1.5, -6.0, 9.0)
	y += _ease(r, v * minf(1.0, 0.4 + t * 0.06), 150.0, EASE[r.area()] * 1.8)
	if t > LUNGE_LONG:
		_end(r, r.safe <= 0 and near)
		mode = Mode.BACK
		relief = RELIEF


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
			stun = 170
			anger = 0.0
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
		if r.has(Data.R.CHILI) and cough <= 0 and mode in [Mode.CHASE, Mode.TELL]:
			stun = maxi(stun, 70)
			cough = 420
			_calm()
			r.ammo = mini(r.max_ammo, r.ammo + Data.CHILI_AMMO)
			r._spill(f.x, y + 20.0, 5)
			r.events.append({"id": "chili", "x": f.x, "y": y})
		else:
			anger = minf(100.0, anger + 1.3 + r.stage * 0.16)
			burst = maxi(burst, 20)
			r.events.append({"id": "eat", "x": f.x, "y": y, "kind": f.kind})


## 她躲進側洞：這一招作廢，出來先給一口氣
func calm_down() -> void:
	if not mode in [Mode.CHASE, Mode.TELL, Mode.LUNGE, Mode.TONGUE, Mode.INHALE, Mode.BACK]:
		return
	_calm()
	grazing = false
	graze_cool = 60
	relief = 70
	cool = 110


func _calm() -> void:
	hang = 0
	mode = Mode.CHASE
	move = ""
	tongue = 0.0
	pull = 0.0
	drops.clear()
	cool = 200


func _pick(r) -> void:
	var moves: Array = r.info().moves
	if moves.is_empty() or r.frozen or r.smash() or r.gap() > 600.0 or not r.rest.is_empty() and r.rest.gate - r.feet < 700.0:
		cool = 30
		return
	hang = 0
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
			r.events.append({"id": "lunge", "x": Data.WIDTH / 2.0, "y": y})
		"tongue":
			mode = Mode.TONGUE
			tongue = 0.0
			r.events.append({"id": "lick", "x": aim, "y": y})
		"spit":
			for d in drops:
				r._bolt("rubble", d, y - 20.0, 0.0, 17.0, 0.4)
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
	cool = int(lerpf(270.0, 170.0, anger / 100.0) * (1.0 - r.stage * 0.03)) + r.rng.randi_range(0, 50)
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
	grazing = false
	anger = maxf(0.0, anger - 40.0)
	cool = 240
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
	r.vy = 13.0


## 打倒怪、踩彈簧：牠往後縮
func push(r, d: float) -> void:
	if not active():
		return
	if d >= 30.0:
		pain = maxi(pain, 9)
	if mode == Mode.TONGUE:
		return
	if r.gap() < want(r) + 70.0:        # 只把牠頂回平常的距離，不會越打越遠
		y -= d * (0.4 if mode == Mode.LUNGE else 0.8)
	anger = maxf(0.0, anger - 1.0)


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
	relief = 0
	grazing = false
	anger = 70.0 if r.route == "short" else (0.0 if after_boss else minf(anger, 20.0))
