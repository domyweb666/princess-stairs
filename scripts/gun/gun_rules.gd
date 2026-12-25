extends RefCounted
## 往下開槍原型的規則，不碰畫面。一拍 1/60 秒，同一個種子加同一串操作，結果一定一樣。
## 座標：x 從左牆內側 0 到 WIDTH，y 往下變大；feet 是公主腳底。

const Levels := preload("res://scripts/gun/gun_levels.gd")
const T := Levels.Tile
const F := Levels.Foe

enum Phase { PLAY, ALTAR, DEAD }
enum Cause { CEIL, BALL, GHOST, SPIKE, BUMP }
enum Relic { SPREAD, BLAST, PAIN, AIRSTEP, BOUNCE, RELOAD, GRAZE, SHARDS, HEAL, AMMO }

const WIDTH := Levels.COLS * Levels.CELL
const CELL := Levels.CELL
const HALF := 15.0              # 身體半寬
const BODY := 48.0
const HEAD := 62.0             # 頭頂多高會碰到天花板
const TEETH := 34.0
const START_Y := 480.0          # 第一塊地板的高度
const HP := {F.JELLY: 1, F.BAT: 1, F.SLIME: 1, F.SHELL: 1, F.BALL: 2, F.GHOST: 3}
const RED := [F.BALL, F.GHOST]  # 紅色的不能踩
const FOE_H := 18.0
const BLAST_R := 150.0


class Foe:
	var kind: int
	var x: float
	var y: float
	var ox: float
	var oy: float
	var hp: int
	var t: int = 0
	var dir: int = 1
	var lo: float = 0.0
	var hi: float = 0.0
	var hit_t: int = -99
	var awake := false


class Shot:
	var x: float
	var y: float
	var vx: float
	var vy: float
	var life: int
	var dmg: int
	var pierce: bool
	var bounces: int
	var big: int
	var hit: Array = []


class Coin:
	var x: float
	var y: float
	var vx: float = 0.0
	var vy: float = 0.0
	var t: int = 0
	var still := false


var cfg: Dictionary
var rng := RandomNumberGenerator.new()
var first := false
var tick := 0
var phase: int = Phase.PLAY
var events: Array = []

var x := WIDTH / 2.0
var feet := START_Y
var vx := 0.0
var vy := 0.0
var face := 1
var grounded := true
var hp := 4
var max_hp := 4
var safe := 0
var ammo := 8
var max_ammo := 8
var cool := 0
var held := false               # 上一拍有沒有按著
var jump_hold := false          # 這次按著是從起跳開始的，到頂點才接著射
var buffer := 0
var air_steps := 0
var combo := 0
var graze := 0                  # 「輕點不斷」剩幾拍
var grazed := false
var last_ground: int = -1

var cam := 0.0
var ceil_y := 0.0
var slack := 0.0
var rows := {}                  # 第幾排 -> [14 格種類]
var weak := {}                  # 打過一下的尖刺塊
var foes: Array = []
var shots: Array = []
var coins: Array = []
var next_row := 0
var last_chunk := -1
var next_altar := 0
var relics: Array = []
var cards: Array = []
var altar_row := -1

var got := 0                    # 撿到的金幣總數
var purse := 0                  # 補血條現在多少
var price := 50
var best_combo := 0
var kills := 0
var hits: Array = []            # 每次受傷：{"cause", "floor"}
var stat := {"shots": 0, "stomps": 0, "shot_kills": 0, "lands": 0, "ammo_out": 0}


static func load_cfg() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/gun.json"))


func _init(c: Dictionary, run_seed: int, is_first := false) -> void:
	cfg = c
	first = is_first
	rng.seed = run_seed
	hp = int(cfg.hp)
	max_hp = hp
	max_ammo = int(cfg.ammo)
	ammo = max_ammo
	price = int(cfg.heart_price)
	next_row = int(START_Y / CELL)
	next_altar = 16 if first else int(cfg.altar_every) - 10
	cam = feet - float(cfg.hero_line)
	ceil_y = cam
	_add(Levels.INTRO if first else Levels.START, false)
	_grow()


# ---------- 查詢 ----------

func floor_n() -> int:
	return maxi(0, int((feet - START_Y) / float(cfg.floor_px)))


func floor_of(y: float) -> int:
	return maxi(0, int((y - START_Y) / float(cfg.floor_px)))


func tier() -> int:
	var i := 0
	for c in cfg.tiers_combo:
		if combo >= int(c):
			i += 1
	return i


func has(r: int) -> bool:
	return r in relics


func tile(row: int, col: int) -> int:
	if col < 0 or col >= Levels.COLS or not rows.has(row):
		return T.NONE
	return rows[row][col]


func ceil_speed() -> float:
	return minf(float(cfg.ceil_max), float(cfg.ceil_start) + floor_n() * float(cfg.ceil_per_floor))


static func pay_of(n: int) -> int:
	n = mini(n, 30)             # 再高就只剩面子
	return 0 if n < 3 else n * (n + 1) / 4


# ---------- 關卡 ----------

func _grow() -> void:
	while next_row * CELL < feet + 2200.0:
		var fl := floor_of(next_row * CELL)
		if fl >= next_altar:
			_add(Levels.ALTAR, false)
			next_altar = fl + int(cfg.altar_every)
			continue
		var tr := 0
		for f in cfg.tier_floors:
			if fl >= int(f):
				tr += 1
		last_chunk = Levels.pick(rng, tr, last_chunk)
		_add(Levels.CHUNKS[last_chunk][2], rng.randf() < 0.5)


func _add(map: Array, flip: bool) -> void:
	for line: String in map:
		var row: Array = []
		for c in Levels.COLS:
			var ch := line[Levels.COLS - 1 - c if flip else c]
			row.append(Levels.TILES.get(ch, T.NONE))
			var at := Vector2((c + 0.5) * CELL, (next_row + 0.5) * CELL)
			if ch == "o":
				var o := Coin.new()
				o.x = at.x
				o.y = at.y
				o.still = true
				coins.append(o)
			elif Levels.FOES.has(ch):
				_spawn(Levels.FOES[ch], at)
		rows[next_row] = row
		next_row += 1


func _spawn(kind: int, at: Vector2) -> void:
	var f := Foe.new()
	f.kind = kind
	f.x = at.x
	f.y = at.y
	f.ox = at.x
	f.oy = at.y
	f.hp = HP[kind]
	f.t = rng.randi_range(0, 200)
	f.dir = 1 if rng.randf() < 0.5 else -1
	if kind == F.SLIME:
		f.y = at.y + CELL / 2.0 - FOE_H
	foes.append(f)


# ---------- 一拍 ----------

func step(dir: int, fire: bool) -> void:
	if phase != Phase.PLAY:
		return
	tick += 1
	events.clear()
	var pressed := fire and not held
	held = fire
	cool = maxi(0, cool - 1)
	safe = maxi(0, safe - 1)
	_walk(dir)
	_trigger(fire, pressed)
	_fall()
	if phase == Phase.ALTAR:
		return
	_foes()
	_shots()
	_coins()
	_camera()
	_clean()
	_grow()


func _walk(dir: int) -> void:
	var top := float(cfg.run_max)
	if dir != 0:
		face = dir
		if vx * dir < 0.0:
			vx = move_toward(vx, 0.0, float(cfg.run_stop) * 1.6)      # 轉向要俐落
		vx = move_toward(vx, dir * top, float(cfg.run_acc))
	else:
		vx = move_toward(vx, 0.0, float(cfg.run_stop))
	x += vx
	if x < HALF or x > WIDTH - HALF:
		x = clampf(x, HALF, WIDTH - HALF)
		vx = 0.0


## 一顆按鈕：站著是跳，在空中是開槍。按住不放：跳到頂點就自動接著往下射
func _trigger(fire: bool, pressed: bool) -> void:
	buffer = maxi(0, buffer - 1)
	if not fire:
		jump_hold = false
		if not grounded and vy < -4.0 and last_ground >= 0 and tick - last_ground < 14:
			vy *= 0.8           # 早點放開就跳低一點
	if grounded:
		if pressed or buffer > 0:
			buffer = 0
			grounded = false
			vy = -float(cfg.jump)
			jump_hold = true
			last_ground = tick
			_leave_ground()
			events.append({"id": "jump", "x": x, "y": feet})
		return
	if jump_hold and vy > -2.0:
		jump_hold = false
	if not fire or jump_hold or cool > 0:
		return
	if ammo <= 0:
		if pressed:
			if has(Relic.AIRSTEP) and air_steps > 0:
				air_steps -= 1
				vy = -float(cfg.jump) * 1.05
				ammo = mini(max_ammo, 3)
				cool = 8
				events.append({"id": "airstep", "x": x, "y": feet})
				return
			buffer = 7
			stat.ammo_out += 1
			events.append({"id": "empty", "x": x, "y": feet})
		return
	_fire()


func _fire() -> void:
	var tr := tier()
	ammo -= 1
	stat.shots += 1
	cool = int(cfg.fire_every)
	var fan := [0.0]
	if has(Relic.SPREAD):
		fan = [-0.3, 0.0, 0.3]
		cool += 3
	if tr >= 3:
		fan.append_array([-0.6, 0.6] if has(Relic.SPREAD) else [-0.35, 0.35])
	for a in fan:
		_shoot(x, feet + 12.0, PI / 2.0 - a, tr)
	if vy > 0.0:                # 往上的時候開槍不會再把人往天花板推
		vy = minf(vy, float(cfg.recoil_cap)) - float(cfg.recoil)
	events.append({"id": "shot", "x": x, "y": feet, "tier": tr, "left": ammo})


func _shoot(sx: float, sy: float, angle: float, tr: int, life := -1) -> void:
	var s := Shot.new()
	s.x = sx
	s.y = sy
	s.vx = cos(angle) * float(cfg.shot_speed)
	s.vy = sin(angle) * float(cfg.shot_speed)
	s.life = int(cfg.shot_life) if life < 0 else life
	s.dmg = 2 if tr >= 1 else 1
	s.pierce = tr >= 2
	s.big = tr
	s.bounces = 2 if has(Relic.BOUNCE) else 0
	shots.append(s)


func _fall() -> void:
	if grounded:
		if _support(feet, x) == T.NONE:
			grounded = false
			last_ground = tick
			_leave_ground()
		else:
			return
	vy = minf(vy + float(cfg.gravity), float(cfg.fall_max))
	var was := feet
	feet += vy
	if vy <= 0.0:
		return
	var row := ceili(was / CELL - 0.001)
	var y := row * CELL
	if feet < y:
		return
	var kind := _support(y, x)
	if kind == T.NONE:
		return
	if kind == T.SPIKE:
		if safe <= 0:
			feet = y
			_hurt(Cause.SPIKE)
			vy = -float(cfg.stomp_bounce)
		else:
			feet = y            # 無敵的時候站得住，不會卡在刺裡一直扣
			vy = -4.0
		return
	feet = y
	if kind == T.SPRING:
		vy = -float(cfg.spring_bounce)
		_refill()
		_push(120.0)
		for dx in [-HALF, HALF]:        # 彈一次就壞，不然會在原地一直彈到被壓死
			var col := int((x + dx) / CELL)
			if tile(row, col) == T.SPRING:
				rows[row][col] = T.NONE
				events.append({"id": "break", "kind": T.SPRING, "x": (col + 0.5) * CELL, "y": y + 24.0})
		events.append({"id": "spring", "x": x, "y": y})
		return
	_land(kind, row)


## 腳底這一排踩到什麼。只要有一邊踩到安全的，就算站在安全的上面
func _support(y: float, at: float) -> int:
	var row := roundi(y / CELL)
	var best: int = T.NONE
	for dx in [0.0, -HALF, HALF]:
		var k := tile(row, int(floorf((at + dx) / CELL)))
		if k != T.NONE and (best == T.NONE or best == T.SPIKE):
			best = k
	return best


func _refill() -> void:
	ammo = max_ammo
	air_steps = 1


func _land(kind: int, row: int) -> void:
	var hard := vy
	grounded = true
	vy = 0.0
	jump_hold = false
	_refill()
	stat.lands += 1
	events.append({"id": "land", "x": x, "y": feet, "v": hard})
	if kind == T.ALTAR:
		_pay()
		_open_altar(row)
		return
	if has(Relic.GRAZE) and combo >= 3 and not grazed:
		grazed = true
		graze = int(cfg.graze_ticks)
		events.append({"id": "graze", "x": x, "y": feet})
		return
	_pay()


func _leave_ground() -> void:
	graze = 0


func _pay() -> void:
	var n := combo
	combo = 0
	graze = 0
	grazed = false
	var c := pay_of(n)
	if n >= 3:
		events.append({"id": "pay", "n": n, "coins": c, "x": x, "y": feet})
		_earn(c)


func _earn(n: int) -> void:
	got += n
	purse += n
	while purse >= price:
		purse -= price
		price += int(cfg.heart_price_up)
		if hp < max_hp:
			hp += 1
			events.append({"id": "heal", "x": x, "y": feet})
		elif max_ammo < int(cfg.ammo_cap):
			max_ammo += 1
			ammo += 1
			events.append({"id": "more_ammo", "x": x, "y": feet})


# ---------- 怪 ----------

func _foes() -> void:
	for f: Foe in foes.duplicate():
		f.t += 1
		if f.y - cam > 1300.0:
			continue
		match f.kind:
			F.JELLY:
				f.y = f.oy + sin(f.t * 0.06) * 8.0
			F.BAT:
				f.x += f.dir * 2.6
				if f.x < 26.0 or f.x > WIDTH - 26.0 or absf(f.x - f.ox) > 150.0:
					f.dir = -1 if f.x > f.ox else 1
				f.y = f.oy + sin(f.t * 0.11) * 14.0
			F.SLIME:
				f.x += f.dir * 1.3
				if _support(f.y + FOE_H, f.x + f.dir * 20.0) == T.NONE or f.x < 24.0 or f.x > WIDTH - 24.0:
					f.dir *= -1
					f.x += f.dir * 2.6
				if _support(f.y + FOE_H, f.x) == T.NONE:
					f.y += 7.0
			F.SHELL:
				f.x = clampf(f.ox + sin(f.t * 0.025) * 70.0, 26.0, WIDTH - 26.0)
			F.BALL:
				f.y = f.oy + sin(f.t * 0.05) * 5.0
			F.GHOST:
				if f.y - cam < 1050.0:
					f.awake = true
				if f.awake and tick - f.hit_t > 10:
					var v := Vector2(x - f.x, feet - 24.0 - f.y).limit_length(2.4)
					f.x += v.x
					f.y += v.y
		_touch(f)


func _touch(f: Foe) -> void:
	if not f in foes:
		return
	var dx := absf(x - f.x)
	var red: bool = f.kind in RED
	if not red and vy > -1.0 and dx < HALF + 30.0 and not grounded \
			and feet + 10.0 >= f.y - FOE_H and feet - vy <= f.y + 8.0:
		_stomp(f)
		return
	if safe > 0:
		return
	var reach := HALF + (17.0 if red else 13.0)
	var room := FOE_H * (0.9 if red else 0.5)
	if dx < reach and feet > f.y - room and feet - BODY + 6.0 < f.y + room:
		_hurt(Cause.BALL if f.kind == F.BALL else (Cause.GHOST if f.kind == F.GHOST else Cause.BUMP), f)


func _stomp(f: Foe) -> void:
	stat.stomps += 1
	feet = minf(feet, f.y - FOE_H)
	vy = -float(cfg.stomp_bounce)
	jump_hold = held            # 按著踩到怪：先彈起來，到頂點再接著射
	_refill()
	_kill(f, "stomp")
	if has(Relic.BLAST):
		_blast(f.x, f.y)


func _blast(bx: float, by: float) -> void:
	events.append({"id": "blast", "x": bx, "y": by})
	for f: Foe in foes.duplicate():
		if Vector2(f.x - bx, f.y - by).length() < BLAST_R:
			_kill(f, "blast")
	var c := int(BLAST_R / CELL)
	var r0 := int(by / CELL)
	var c0 := int(bx / CELL)
	for r in range(r0 - c, r0 + c + 1):
		for k in range(c0 - c, c0 + c + 1):
			if Vector2((k + 0.5) * CELL - bx, (r + 0.5) * CELL - by).length() < BLAST_R:
				_break(r, k, false)


func _kill(f: Foe, how: String) -> void:
	if not f in foes:
		return
	foes.erase(f)
	kills += 1
	combo += 1
	best_combo = maxi(best_combo, combo)
	if how != "stomp":
		stat.shot_kills += 1
	events.append({"id": "kill", "kind": f.kind, "x": f.x, "y": f.y, "how": how, "combo": combo, "tier": tier()})
	_spill(f.x, f.y, 3 if f.kind in RED else 2)
	# 每殺一隻，天花板被頂回去一截：會打的人才有喘息
	_push(float(cfg.ceil_push) + tier() * float(cfg.ceil_push_tier))


func _push(d: float) -> void:
	slack = maxf(slack, minf(120.0, cam - ceil_y + d))
	ceil_y = maxf(ceil_y - d, cam - slack)


func _spill(cx: float, cy: float, n: int) -> void:
	for i in n:
		var c := Coin.new()
		c.x = cx
		c.y = cy
		c.vx = rng.randf_range(-5.0, 5.0)
		c.vy = rng.randf_range(-3.0, 5.0)
		coins.append(c)


func _hurt(cause: int, f: Foe = null) -> void:
	hp -= 1
	safe = int(cfg.safe_ticks)
	hits.append({"cause": cause, "floor": floor_n(), "kind": -1 if f == null else f.kind})
	events.append({"id": "hurt", "cause": cause, "x": x, "y": feet, "foe": f})
	if hp <= 0:
		phase = Phase.DEAD
		events.append({"id": "dead", "cause": cause})
		return
	if cause != Cause.CEIL:
		vy = -8.0 if f == null or feet < f.y + 30.0 else 4.0
		grounded = false
	if has(Relic.PAIN):
		_refill()
		for i in 14:
			_shoot(x, feet - 24.0, TAU * i / 14.0, maxi(1, tier()), 22)
		_spill(x, feet - 24.0, 10)
		events.append({"id": "nova", "x": x, "y": feet - 24.0})


# ---------- 子彈 ----------

func _shots() -> void:
	for s: Shot in shots:
		s.life -= 1
		for i in 2:
			s.x += s.vx * 0.5
			s.y += s.vy * 0.5
			if s.life > 0:
				_shot_hit(s)
	shots = shots.filter(func(s): return s.life > 0)


func _shot_hit(s: Shot) -> void:
	var wide := 26.0 + s.big * 5.0
	for f: Foe in foes.duplicate():
		if f in s.hit or absf(s.x - f.x) > wide or absf(s.y - f.y) > FOE_H + 12.0:
			continue
		s.hit.append(f)
		if f.kind == F.SHELL:
			f.hit_t = tick
			s.life = 0
			events.append({"id": "clang", "x": s.x, "y": f.y - FOE_H})
			return
		f.hp -= s.dmg
		f.hit_t = tick
		if f.hp <= 0:
			_kill(f, "shot")
		else:
			f.y += 9.0
			f.oy += 9.0
			events.append({"id": "hit", "x": f.x, "y": f.y})
		if not s.pierce:
			s.life = 0
			return
	if s.x < 4.0 or s.x > WIDTH - 4.0:
		if s.bounces > 0:
			s.bounces -= 1
			s.vx = -s.vx
			s.x = clampf(s.x, 5.0, WIDTH - 5.0)
		else:
			s.life = 0
		return
	var row := int(s.y / CELL)
	for dx in [0.0, -7.0, 7.0]:
		var col := int((s.x + dx) / CELL)
		var k := tile(row, col)
		if k == T.NONE or s.vy < 0.0:      # 平台只有上面是實的
			continue
		if k in [T.BRICK, T.COIN_BRICK, T.SPIKE]:
			_break(row, col, true, s.dmg)
			if not s.pierce:
				s.life = 0
			return
		if s.bounces > 0:
			s.bounces -= 1
			s.vy = -absf(s.vy)
			s.vx = rng.randf_range(-9.0, 9.0)
			s.y = row * CELL - 1.0
			s.life = maxi(s.life, 18)
			s.hit.clear()
		else:
			s.life = 0
		events.append({"id": "spark", "x": s.x, "y": row * CELL})
		return


func _break(row: int, col: int, by_shot: bool, dmg := 9) -> void:
	var k := tile(row, col)
	if not k in [T.BRICK, T.COIN_BRICK, T.SPIKE]:
		return
	var key := row * 100 + col
	var at := Vector2((col + 0.5) * CELL, (row + 0.5) * CELL)
	if k == T.SPIKE and dmg < 2 and not weak.has(key):
		weak[key] = tick
		events.append({"id": "crack", "x": at.x, "y": at.y})
		return
	rows[row][col] = T.NONE
	events.append({"id": "break", "kind": k, "x": at.x, "y": at.y})
	if k == T.COIN_BRICK:
		_spill(at.x, at.y, 4)
	elif k == T.SPIKE:
		_spill(at.x, at.y, 1)
	if has(Relic.SHARDS) and by_shot:
		for a in [-0.35, -1.1, -2.04, -2.79, 0.6, 2.54]:
			_shoot(at.x, at.y, a, 0, 12)


# ---------- 金幣、天花板、鏡頭 ----------

func _coins() -> void:
	var keep: Array = []
	var n := 0
	for c: Coin in coins:
		var to := Vector2(x - c.x, feet - 24.0 - c.y)
		var d := to.length()
		if d > 1500.0:
			if c.y > cam - 100.0:
				keep.append(c)
			continue
		c.t += 1
		if c.still:
			if d < 80.0:
				c.still = false
				c.t = 20
		elif c.t < 14:
			c.x = clampf(c.x + c.vx, 8.0, WIDTH - 8.0)
			c.y += c.vy
			c.vx *= 0.9
			c.vy *= 0.9
		else:
			var v := to.normalized() * minf(12.0 + (c.t - 14) * 1.6, 44.0)
			c.x += v.x if absf(v.x) < absf(to.x) else to.x
			c.y += v.y if absf(v.y) < absf(to.y) else to.y
		if not c.still and c.t >= 14 and d < 46.0:
			n += 1
			events.append({"id": "coin", "x": c.x, "y": c.y})
			continue
		if c.y > cam - 100.0 or not c.still:
			keep.append(c)
	coins = keep
	if n > 0:
		var before := got
		_earn(n)
		if has(Relic.RELOAD) and not grounded:
			var add := got / 4 - before / 4
			if add > 0 and ammo < max_ammo:
				ammo = mini(max_ammo, ammo + add)
				events.append({"id": "reload", "x": x, "y": feet})


func _camera() -> void:
	var to := feet - float(cfg.hero_line) + maxf(vy, 0.0) * 5.0
	if to > cam:
		cam += (to - cam) * 0.2
	if graze > 0:
		graze -= 1
		if graze == 0 and grounded:
			_pay()
	slack = maxf(0.0, slack - 1.6)
	if tick > int(cfg.ceil_wait):
		ceil_y += ceil_speed()
	ceil_y = maxf(ceil_y, cam - slack)
	if feet - HEAD < ceil_y + TEETH and safe <= 0:
		_hurt(Cause.CEIL)
		if phase == Phase.DEAD:
			return
		slack = 260.0           # 天花板退開，人被砸穿腳下的地板
		ceil_y = cam - slack
		var row := roundi(feet / CELL)
		for dx in [-CELL, 0.0, CELL]:
			var col := int(floorf((x + dx) / CELL))
			if tile(row, col) != T.NONE and tile(row, col) != T.ALTAR:
				events.append({"id": "break", "kind": rows[row][col], "x": (col + 0.5) * CELL, "y": (row + 0.5) * CELL})
				rows[row][col] = T.NONE
		grounded = false
		vy = 9.0


func _clean() -> void:
	foes = foes.filter(func(f): return f.y > ceil_y - 30.0 or f.y > cam - 30.0)
	var top := int(cam / CELL) - 3
	for r in rows.keys():
		if r < top:
			rows.erase(r)


# ---------- 祭壇 ----------

func _open_altar(row: int) -> void:
	phase = Phase.ALTAR
	altar_row = row
	var pool: Array = []
	for r in [Relic.SPREAD, Relic.BLAST, Relic.PAIN, Relic.AIRSTEP, Relic.BOUNCE, Relic.RELOAD, Relic.GRAZE, Relic.SHARDS]:
		if not has(r):
			pool.append(r)
	cards.clear()
	while cards.size() < 3 and not pool.is_empty():
		cards.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	if hp <= 2 and not relics.is_empty():
		if cards.size() == 3:
			cards.pop_back()
		cards.append(Relic.HEAL)
	for r in [Relic.HEAL, Relic.AMMO]:
		if cards.size() < 3 and not r in cards:
			cards.append(r)
	events.append({"id": "altar"})


func choose(i: int) -> void:
	if phase != Phase.ALTAR or i < 0 or i >= cards.size():
		return
	var r: int = cards[i]
	match r:
		Relic.HEAL:
			hp = mini(max_hp, hp + 2)
		Relic.AMMO:
			max_ammo = mini(int(cfg.ammo_cap), max_ammo + 2)
		_:
			relics.append(r)
	events.clear()
	for c in Levels.COLS:
		events.append({"id": "break", "kind": T.ALTAR, "x": (c + 0.5) * CELL, "y": (altar_row + 0.5) * CELL})
		rows[altar_row][c] = T.NONE
	phase = Phase.PLAY
	grounded = false
	vy = -5.0
	slack = 260.0
	ceil_y = cam - slack
	safe = maxi(safe, 30)
	_refill()
