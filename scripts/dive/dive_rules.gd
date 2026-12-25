extends RefCounted
## 吃塔怪的規則，不碰畫面。一拍 1/60 秒，同一個種子加同一串操作，結果一定一樣。
## 座標：x 從左牆內側 0 到 WIDTH，y 往下變大；feet 是公主腳底，cam 是畫面上緣。
## 追人的怪獸在 dive_beast.gd，首領戰在 dive_boss.gd，清單和數值在 dive_data.gd，關卡在 dive_levels.gd。

const Data := preload("res://scripts/dive/dive_data.gd")
const Levels := preload("res://scripts/dive/dive_levels.gd")
const Beast := preload("res://scripts/dive/dive_beast.gd")
const Boss := preload("res://scripts/dive/dive_boss.gd")
const T := Data.T
const F := Data.F
const R := Data.R
const Cause := Data.Cause
const FEEL := Data.FEEL
const CELL := Data.CELL
const COLS := Data.COLS
const WIDTH := Data.WIDTH

enum Phase { PLAY, CARDS, DEAD, WIN }

const HALF := 15.0              # 身體半寬
const BODY := 46.0              # 身體多高
const HEAD := 56.0              # 牙齒碰到這裡就算咬到（皇冠頂再低一點）
const START_Y := 520.0
const BLAST_R := 145.0
const FOOT_OK := [T.STONE, T.BRICK, T.GEM_BRICK, T.SPIKE, T.SPRING, T.FRAG, T.BELT_L, T.BELT_R, T.PLANK, T.SLAB, T.HATCH]


class Foe:
	var kind: int
	var x: float
	var y: float
	var ox: float
	var oy: float
	var vx: float = 0.0
	var vy: float = 0.0
	var hp: int = 1
	var t: int = 0
	var dir: int = 1
	var mode: int = 0
	var hit_t: int = -99
	var gone := false


class Shot:
	var kind := "gun"           # gun boom bomb flame casing seek
	var x: float
	var y: float
	var vx: float
	var vy: float
	var life: int
	var dmg: int = 1
	var pierce := false
	var bounces: int = 0
	var big: int = 0
	var burst := false          # 打到就爆
	var hit: Array = []
	var t: int = 0


class Coin:
	var x: float
	var y: float
	var vx: float = 0.0
	var vy: float = 0.0
	var t: int = 0
	var still := false


## 敵人射的東西
class Bolt:
	var kind := "orb"           # orb rubble fire
	var x: float
	var y: float
	var vx: float = 0.0
	var vy: float = 0.0
	var g: float = 0.0
	var t: int = 0


var rng := RandomNumberGenerator.new()
var opts := {}                  # first 第一局、outfit 衣服、hard 難度、guns／relics 解開了哪些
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
var burning := false            # 蠟燭：這次無敵會撞死怪
var ammo := 8
var max_ammo := 8
var gun := "gun"
var cool := 0
var volley := 0                 # 連發傘還有幾發沒射
var held := false
var jump_hold := false          # 這次按著是從起跳開始的，到頂點才接著射
var buffer := 0
var air_steps := 0
var spike_ok := true
var gliding := false
var combo := 0
var rush := 0                   # 流星還有幾拍
var rush_from := 0              # 這一段是從幾連擊開始算的
var rush_at := 20               # 連到幾隻變流星
var boost := 0                  # 驚險逃掉之後的衝刺還有幾拍
var moved := 0.0                # 這一拍往下走了多少
var fast := 0.0                 # 同上，但是只看最近幾拍
var flow := 0.0                 # 最近平均掉多快，怪和機關用它抓提前多久動
var graze := 0
var grazed := false
var last_ground := -99
var sold := {}                  # 每種東西買過幾次，越買越貴
var frozen := false             # 在側洞的泡泡裡，時間停住
var near_item := {}             # 側洞裡站在哪個東西前面

var cam := 0.0
var cam_lock := false
var rows := {}                  # 第幾排 -> [14 格]
var weak := {}                  # 打過一下的尖刺
var falling := {}               # 踩到、快垮的板子 -> 第幾拍垮
var foes: Array = []
var shots: Array = []
var coins: Array = []
var bolts: Array = []
var next_row := 0
var lane := 6.0                 # 一路排下去的「下一隻」現在在第幾格，見 _add_lane
var lane_t := 0
var seen: Array = []
var alcoves: Array = []

var stage := 0
var route := "plain"
var stage_y := 0.0              # 這一關從哪裡開始
var stage_floors := 20
var plan: Array = []            # 這一關的側洞：[第幾樓, 種類]
var rest := {}                  # 正在蓋或正在休息的樓梯間
var resting := false
var hatch_t := 0
var beast: Beast
var boss: Boss = null
var boss_wait := false
var shove := 0
var air_stomps := 0            # 這次離地踩了幾隻
var flows := {}                 # 每一路的流派等級：0、1（2 件）、2（3 件）
var shot_n := 0                 # 射死幾隻（射的流派用）
var shield := 0                 # 這一關還能擋幾次傷害
var tiny_rush := false               # 驚險換來的小流星，不算進連擊的流星

var relics: Array = []
var cards: Array = []
var cards_from := ""            # rest 或 boss
var gems := 0
var got := 0
var best_combo := 0
var kills := 0
var hits: Array = []
var stat := {"shots": 0, "stomps": 0, "shot_kills": 0, "lands": 0, "ammo_out": 0, "eaten": 0, "dodge": 0, "bombs": 0, "bosses": 0, "bought": 0, "gem_n": 0, "air": 0, "dry": 0, "pays": 0, "paid": 0}
var gap_t := 0                  # 多久沒事發生（檢查節奏用）
var gap_max := 0
var last_y := 0.0


func _init(run_seed: int, o := {}) -> void:
	opts = {"first": false, "outfit": "blue", "hard": 0, "guns": Data.START_GUNS, "relics": Data.START_RELICS, "flow": true}
	for p in Data.PATHS:
		flows[p] = 0
	opts.merge(o, true)
	rng.seed = run_seed
	max_hp = int(FEEL.hp)
	max_ammo = int(FEEL.ammo)
	match opts.outfit:
		"frog": max_hp -= 1
		"gold": max_hp = 2
		"bunny": max_ammo -= 1
		"santa": gems = 60
		"witch":
			max_ammo += 3
			gun = _any_gun("")
	hp = max_hp
	ammo = max_ammo
	rush_at = Data.COMBO[2]
	next_row = int(START_Y / CELL)
	feet = next_row * CELL
	cam = feet - float(FEEL.hero_line)
	stage_y = feet
	beast = Beast.new()
	beast.y = cam + 236.0
	_plan_stage()
	_add(Levels.INTRO if opts.first else Levels.START, false)
	_grow()


# ---------- 查詢 ----------

func floor_n() -> int:
	return maxi(0, int((feet - START_Y) / Data.FLOOR_PX))


func info() -> Dictionary:
	return Data.STAGES[mini(stage, Data.STAGES.size() - 1)]


func area() -> int:
	return info().area


func stage_name() -> String:
	return "%d-%d" % [area() + 1, stage % Data.PER_AREA + 1]


## 這一關走了幾成
func progress() -> float:
	return clampf((feet - stage_y) / (stage_floors * Data.FLOOR_PX), 0.0, 1.0)


## 現在的檔位：0 平常、1、2 連擊越高越快、3 流星
func tier() -> int:
	if rush > 0:
		return 3
	return 2 if combo >= Data.COMBO[1] else (1 if combo >= Data.COMBO[0] else 0)


## 落地結帳看的是連到幾隻，不是流星還在不在
func pay_tier() -> int:
	var i := 0
	for c in Data.COMBO:
		if combo >= c:
			i += 1
	return i


## 離下一檔：[從幾隻, 到幾隻]
func next_tier() -> Array:
	if combo < Data.COMBO[0]:
		return [0, Data.COMBO[0]]
	if combo < Data.COMBO[1]:
		return [Data.COMBO[0], Data.COMBO[1]]
	return [rush_from if rush_from > 0 else Data.COMBO[1], rush_at]


## 流星：什麼都撞得破。首領戰裡只有火力全開，沒有撞破
func smash() -> bool:
	return rush > 0 and boss == null


## 現在最快能掉多快
func top() -> float:
	if boss != null:
		return 15.0
	var v: float = Data.TOP[tier()] + (Data.BOOST_ADD if boost > 0 else 0.0)
	return v * (0.84 if opts.outfit == "bunny" else 1.0)


func gravity() -> float:
	var g := float(FEEL.gravity if vy >= 0.0 else FEEL.rise)
	return g * (0.84 if opts.outfit == "bunny" else 1.0)


## 怪在公主下面多遠的時候要開始動：掉越快要越早
func lead(ticks: float) -> float:
	return maxf(420.0, flow * ticks)


func has(r: int) -> bool:
	return r in relics


## 這一路手上有幾件（重複拿的只算一件）
func path_n(p: String) -> int:
	var seen := {}
	for r in relics:
		if Data.RELICS[r].path == p:
			seen[r] = true
	return seen.size()


## 拿到寶物後重算流派，升級了就通知畫面
func _reflow() -> void:
	if not opts.flow:
		return
	for p in Data.PATHS:
		var n := path_n(p)
		var lv := 2 if n >= Data.FLOW_AT[1] else (1 if n >= Data.FLOW_AT[0] else 0)
		if lv > flows[p]:
			flows[p] = lv
			stat["流" + p] = lv
			events.append({"id": "flow", "path": p, "lv": lv, "x": x, "y": feet})
			if p == "受傷" and lv >= 2:
				shield = 1


func count(r: int) -> int:
	return relics.count(r)


func tile(row: int, col: int) -> int:
	if col < 0 or col >= COLS or not rows.has(row):
		return T.NONE
	return rows[row][col]


## 怪獸的牙齒離頭頂還有多遠
## 怪獸這一拍跑多快
func speed_now() -> float:
	return beast.speed(self)


func gap() -> float:
	return feet - HEAD - beast.y


func hot() -> bool:
	return has(R.DANGER) and boss == null and beast.active() and gap() < 250.0


func can_spike() -> bool:
	return (has(R.SPIKEBOOT) and spike_ok) or opts.outfit == "bee"


## 越深越貴，同一種東西買過一次就漲兩成
func price(kind: String) -> int:
	var p: float = Data.GOODS[kind].price * (1.0 + area() * (1.5 if kind in ["heal", "apple"] else 0.95) + int(opts.hard) * 0.12) * pow(1.5, int(sold.get(kind, 0)))
	return int(p * (0.5 if opts.outfit == "santa" else 1.0))


# ---------- 蓋關卡 ----------

func _plan_stage() -> void:
	var i := info()
	stage_floors = maxi(8, int(i.floors * float(Data.ROUTES[route].len)))
	plan.clear()
	var kinds := ["gun", "shop"]
	match route:
		"shop": kinds = ["shop", "shop"]
		"arms": kinds = ["gun", "gun"]
		"vault": kinds = ["gems", "shop"]
		"short": kinds = ["shop"]
		"nest": kinds = ["shop"]
		_:
			if stage == 0:
				kinds = ["gun"] if not opts.first else ["gun"]
			elif rng.randf() < 0.35:
				kinds = ["gems", "shop"]
	if opts.outfit == "witch":
		kinds = kinds.map(func(k): return "gems" if k == "gun" else k)
	for n in kinds.size():
		var at := (n + 0.62) / kinds.size()
		if kinds.size() == 1:
			at = 0.55
		plan.append([int(stage_floors * at) + rng.randi_range(-1, 1), kinds[n]])


func _grow() -> void:
	while boss == null and not boss_wait and rest.is_empty() and next_row * CELL < feet + 2700.0:
		var fl := (next_row * CELL - stage_y) / Data.FLOOR_PX
		if fl >= stage_floors:
			_add(Levels.FINISH, rng.randf() < 0.5)
			_add_rest(false)
			return
		if not plan.is_empty() and fl >= plan[0][0]:
			_add_alcove(plan.pop_front()[1])
			continue
		var from := _add(Levels.pick(rng, area(), info().tier, seen), rng.randf() < 0.5)
		_add_lane(from)


func _add(map: Array, mirror: bool) -> int:
	var first_row := next_row
	var more: float = float(Data.ROUTES[route].foes) + int(opts.hard) * 0.07 + maxi(0, stage - 2) * 0.1
	for line: String in map:
		if mirror:
			line = Levels.turn(line)
		var row: Array = []
		for c in COLS:
			var ch := line[c]
			row.append(Levels.TILES.get(ch, T.NONE))
			var at := Vector2((c + 0.5) * CELL, (next_row + 0.5) * CELL)
			if ch == "o":
				_put_coin(at)
			elif Levels.FOES.has(ch):
				_spawn(Levels.FOES[ch], at)
				if more > 0.0 and ch in "pvxe" and rng.randf() < more:
					var k: int = [[F.JELLY, F.BAT, F.JELLY, F.BALL], [F.BAT, F.BALL, F.JELLY, F.GHOST], [F.GHOST, F.BALL, F.BAT, F.GHOST]][area()][rng.randi_range(0, 3)]
					_extra(k, at)
		rows[next_row] = row
		next_row += 1
	return first_row


## 掉得快，下一個目標就要馬上接上。沿著一條左右慢慢飄的線，每三排補一隻能踩的，有時候一次兩三隻，中間夾寶石帶路。
## 線上已經有東西、底下就是石頭、旁邊有刺的都跳過，所以不會補出躲不掉的東西
func _add_lane(from: int) -> void:
	var pool: Array = [[F.JELLY, F.JELLY, F.BAT], [F.JELLY, F.BAT, F.JELLY, F.SHELL], [F.BAT, F.JELLY, F.JELLY, F.SHELL]][area()]
	for row in range(from, next_row):
		lane_t += 1
		if lane_t % 3 != 0:
			if lane_t % 6 == 1 and tile(row, int(lane)) == T.NONE:
				_put_coin(Vector2((int(lane) + 0.5) * CELL, (row + 0.5) * CELL))
			continue
		lane = clampf(lane + rng.randf_range(-1.3, 1.3), 1.0, COLS - 2.0)
		var kind: int = pool[rng.randi_range(0, pool.size() - 1)] if stage > 0 else F.JELLY
		var side := 2 if lane < COLS / 2.0 else -2
		var many: int = ([0, 1, 1, 1, 1, 2, 3] if stage < 3 else [0, 0, 0, 0, 1, 1, 2])[rng.randi_range(0, 6)]
		if stage >= 2 and rng.randf() < 0.05 + stage * 0.018:    # 越後面，線上越常卡一隻不能踩的
			_lane_foe([F.BALL, F.BALL, F.GHOST][area()], row, int(lane) - side)
		for n in many:
			_lane_foe(kind if n == 0 else F.JELLY, row + n % 2, int(lane) + side * n)


func _lane_foe(kind: int, row: int, c: int) -> void:
	if c < 0 or c >= COLS or tile(row, c) != T.NONE or tile(row + 1, c) != T.NONE:
		return
	var p := Vector2((c + 0.5) * CELL, (row + 0.5) * CELL)
	if foes.any(func(f): return absf(f.y - p.y) < (80.0 if f.kind in Data.RED else 44.0) and absf(f.x - p.x) < (100.0 if f.kind in Data.RED else 66.0)):
		return
	for a in alcoves:           # 側洞那一格不要放
		if p.x > a.x0 - 40.0 and p.x < a.x1 + 40.0 and p.y > a.y0 - 30.0 and p.y < a.y1:
			return
	_spawn(kind, p)


## 多擺的怪找個空位，不要疊在別隻身上
func _extra(kind: int, near: Vector2) -> void:
	for i in 5:
		var p := Vector2(clampf(near.x + rng.randf_range(-230.0, 230.0), 40.0, WIDTH - 40.0), near.y + CELL * rng.randf_range(0.6, 1.4))
		if not foes.any(func(f): return absf(f.x - p.x) < 72.0 and absf(f.y - p.y) < 66.0):
			_spawn(kind, p)
			return


func _put_coin(at: Vector2) -> void:
	var o := Coin.new()
	o.x = at.x
	o.y = at.y
	o.still = true
	coins.append(o)


func _spawn(kind: int, at: Vector2) -> Foe:
	if opts.first and stage < 2 and kind == F.BALL and at.y > START_Y + 3000.0 and rng.randf() < 0.5:
		kind = F.JELLY          # 第一局的前兩關，不能踩的少一半
	var f := Foe.new()
	f.kind = kind
	f.x = at.x
	f.y = at.y
	f.hp = Data.FOES[kind].hp
	f.t = rng.randi_range(0, 200)
	f.dir = 1 if rng.randf() < 0.5 else -1
	if kind in [F.SLIME, F.LAVA, F.BOMBS]:
		f.y = at.y + CELL / 2.0 - Data.FOE_H
	elif kind == F.GEAR:
		f.y = at.y + CELL / 2.0 - 34.0
	elif kind in [F.CANNON, F.CUCKOO]:       # 貼在牆上，臉朝井裡
		f.dir = 1 if at.x < WIDTH / 2.0 else -1
		f.x = 21.0 if f.dir > 0 else WIDTH - 21.0
		f.t = 0
	elif kind == F.EMBER:
		f.t = 0
	if kind in [F.BALL, F.GHOST]:            # 不能踩的不要疊在能踩的身上
		for o: Foe in foes:
			if Data.FOES[o.kind].stomp > 0.0 and absf(o.x - f.x) < 64.0 and absf(o.y - f.y) < 54.0:
				f.x = clampf(o.x + (72.0 if (f.x >= o.x and o.x < WIDTH - 100.0) or o.x < 100.0 else -72.0), 40.0, WIDTH - 40.0)
	f.ox = f.x
	f.oy = f.y
	foes.append(f)
	return f


func _add_alcove(kind: String) -> void:
	var mirror := rng.randf() < 0.5
	var r0 := _add(Levels.ALCOVE, mirror)
	var a := {"kind": kind, "side": 1 if mirror else -1, "y0": (r0 + 0.4) * CELL, "y1": (r0 + Levels.ALCOVE_FLOOR) * CELL + 40.0, "floor": (r0 + Levels.ALCOVE_FLOOR) * CELL, "items": []}
	a.x0 = 0.0 if not mirror else WIDTH - Levels.ALCOVE_COLS * CELL - 14.0
	a.x1 = Levels.ALCOVE_COLS * CELL + 14.0 if not mirror else WIDTH
	var goods: Array = []
	match kind:
		"gun":
			goods = [{"kind": "gun", "gun": _any_gun(gun), "bonus": "heal" if hp < max_hp and rng.randf() < 0.65 else "ammo", "price": 0}]
		"gems":
			goods = [{"kind": "gems", "price": 0, "n": 24 + area() * 12}]
		"shop":
			var pool := ["apple", "ammo", "heart", "relic", "gun"]
			if opts.outfit == "witch":
				pool.erase("gun")
			goods = [{"kind": "heal", "price": price("heal")}]
			while goods.size() < 3:
				var k: String = pool.pop_at(rng.randi_range(0, pool.size() - 1))
				var g := {"kind": k, "price": price(k)}
				if k == "gun":
					g.gun = _any_gun(gun)
					g.bonus = "ammo"
					g.price = price("ammo")
				elif k == "relic":
					var one := _relic_pool()
					if one.is_empty():
						continue
					g.relic = one[rng.randi_range(0, one.size() - 1)]
				goods.append(g)
	for i in goods.size():
		var off := 60.0 + i * 82.0 if goods.size() > 1 else 118.0
		goods[i].x = off if not mirror else WIDTH - off
		goods[i].sold = false
	a["items"] = goods
	alcoves.append(a)


func _any_gun(but: String) -> String:
	var pool: Array = opts.guns.filter(func(g): return g != but)
	return "gun" if pool.is_empty() else pool[rng.randi_range(0, pool.size() - 1)]


func _add_rest(after_boss: bool) -> void:
	var r0 := _add(Levels.REST, false)
	var pair := ["boss", "boss"]
	if after_boss or stage % Data.PER_AREA != Data.PER_AREA - 1:
		var pool := ["shop", "arms", "vault", "nest", "short"]
		if opts.outfit == "witch":
			pool.erase("arms")
		if stage == 0 and opts.first:
			pool = ["shop", "arms"]
		pair = [pool.pop_at(rng.randi_range(0, pool.size() - 1)), pool.pop_at(rng.randi_range(0, pool.size() - 1))]
	rest = {"gate": (r0 + Levels.REST_GATE) * CELL, "row": r0 + Levels.REST_FLOOR, "floor": (r0 + Levels.REST_FLOOR) * CELL,
		"closed": after_boss, "boss": after_boss, "routes": pair, "picked": -1, "carded": false}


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
	if not frozen:
		boost = maxi(0, boost - 1)
		if rush > 0:
			rush -= 1
			if rush == 0:
				_rush_over()
	flow = lerpf(flow, 0.0 if grounded else maxf(vy, 0.0), 0.03)
	if safe == 0:
		burning = false
	_bubble()
	_walk(dir)
	_trigger(fire, pressed)
	if not grounded and not frozen and boss == null:      # 量測用：在空中多久、其中多久沒子彈
		stat.air += 1
		if ammo < int(Data.GUNS[gun].cost):
			stat.dry += 1
	var was_y := feet
	_fall()
	moved = feet - was_y
	fast = lerpf(fast, maxf(moved, 0.0), 0.16)
	if phase != Phase.PLAY:
		return
	if not frozen:
		_foes()
		_bolts()
		if boss != null:
			boss.step(self)
		else:
			beast.step(self)
	if phase != Phase.PLAY:
		return
	_shots()
	_coins()
	_crumble()
	_camera()
	_rest()
	_clean()
	_grow()
	_pace()


## 在不在側洞的泡泡裡，站在哪個東西前面
func _bubble() -> void:
	var was := frozen
	frozen = false
	near_item = {}
	for a in alcoves:
		if x > a.x0 and x < a.x1 and feet > a.y0 and feet - BODY < a.y1:
			frozen = true
			if grounded:
				for it in a["items"]:
					if not it.sold and absf(x - it.x) < 40.0 and (near_item.is_empty() or absf(x - it.x) < absf(x - near_item.x)):
						near_item = it
	if frozen and not grounded and rush == 0:   # 進了泡泡就飄下來，不會衝過頭
		vy = minf(vy, 7.0)
	if frozen and not was:
		beast.calm_down()
	if frozen != was:
		events.append({"id": "bubble", "on": frozen, "x": x, "y": feet})


func _walk(dir: int) -> void:
	if shove > 0:               # 剛被首領的眼皮彈開，這幾拍不能自己轉向
		shove -= 1
		dir = signi(int(vx))
	var top := float(FEEL.run_max)
	var acc := float(FEEL.run_acc)
	var stop := float(FEEL.run_stop)
	if opts.outfit == "ice":
		acc = 0.55
		stop = 0.22
		top = 8.6
	if dir != 0:
		face = dir
		if vx * dir < 0.0:
			vx = move_toward(vx, 0.0, float(FEEL.turn) if opts.outfit != "ice" else 0.8)
		vx = move_toward(vx, dir * top, acc)
	else:
		vx = move_toward(vx, 0.0, stop)
	x += vx + _pull_to_foe(dir)
	if grounded:
		var k := _support(feet, x)
		if k == T.BELT_L or k == T.BELT_R:
			x += 3.4 if k == T.BELT_R else -3.4
	if x < HALF or x > WIDTH - HALF:
		x = clampf(x, HALF, WIDTH - HALF)
		vx = 0.0


## 掉得快不好對準：快踩到的時候往那隻身上偏一點點。玩家往反方向推就不幫
func _pull_to_foe(dir: int) -> float:
	if grounded or vy < 4.0 or frozen or boss != null:
		return 0.0
	var best := 120.0
	var go := 0.0
	for f: Foe in foes:
		var dy := f.y - feet
		if dy < 10.0 or dy > vy * 13.0 or f.kind in Data.RED or f.kind in [F.BOMB, F.BALLOON]:
			continue
		var dx := f.x - x
		if absf(dx) < best and absf(dx) > 6.0 and dx * dir >= 0.0:
			best = absf(dx)
			go = signf(dx) * 3.2
	return go


## 一顆按鈕：站著是跳，在空中是開槍，站在側洞的東西前面是拿
func _trigger(fire: bool, pressed: bool) -> void:
	buffer = maxi(0, buffer - 1)
	gliding = false
	if volley > 0:
		if cool <= int(Data.GUNS.burst.every) - (3 - volley) * 3:
			volley -= 1
			_volley_shot()
	if not fire:
		jump_hold = false
		if not grounded and vy < -4.0 and tick - last_ground < 14:
			vy *= 0.8           # 早點放開就跳低一點
	if grounded:
		if pressed or buffer > 0:
			buffer = 0
			if not near_item.is_empty():
				if pressed:
					_take(near_item)
				return
			grounded = false
			vy = -float(FEEL.jump) * (1.15 if opts.outfit == "frog" else 1.0)
			jump_hold = true
			_leave_ground()
			events.append({"id": "jump", "x": x, "y": feet})
		return
	if jump_hold and vy > -2.0:
		jump_hold = false
	if not fire or jump_hold or cool > 0:
		return
	var cost: int = Data.GUNS[gun].cost
	if ammo < cost:
		if pressed and has(R.AIRSTEP) and air_steps > 0:
			air_steps -= 1
			vy = -float(FEEL.jump) * 1.05
			ammo = mini(max_ammo, ammo + 3)
			cool = 8
			events.append({"id": "airstep", "x": x, "y": feet})
		elif has(R.GLIDE):
			gliding = true
		elif pressed:
			buffer = 7
			stat.ammo_out += 1
			events.append({"id": "empty", "x": x, "y": feet})
		return
	_fire(cost)


# ---------- 開槍 ----------

func power() -> int:
	return (2 if tier() >= 1 else 1) * (2 if hot() else 1) * (2 if flows["受傷"] >= 1 and hp == 1 else 1)


func _fire(cost: int) -> void:
	var g: Dictionary = Data.GUNS[gun]
	var tr := tier()
	ammo -= cost
	stat.shots += 1
	cool = maxi(3, roundi(g.every * Data.FIRE[tr] * (0.85 if flows["射"] >= 2 else 1.0)))
	var d := power()
	var muzzle := feet + 12.0
	var last := has(R.FOCUS) and ammo < cost
	match gun:
		"scatter":
			for a in [-0.55, -0.33, -0.11, 0.11, 0.33, 0.55]:
				_shoot("gun", x, muzzle, PI / 2.0 - a, d, 11 + tr)
		"laser":
			_beam(muzzle, 4 * d)
		"burst":
			_shoot("gun", x, muzzle, PI / 2.0, d)
			volley = 2
		"swing":
			var lean := clampf(vx / float(FEEL.run_max), -1.0, 1.0) * 0.62
			_shoot("gun", x, muzzle, PI / 2.0 - lean, d, 24)
		"bomb":
			var b := _shoot("bomb", x, muzzle, PI / 2.0 - vx * 0.03, 3 * d, 70)
			b.vy = 11.0 + maxf(vy, 0.0)
			b.burst = true
		"boom":
			var b := _shoot("boom", x, muzzle, PI / 2.0, d, 90)
			b.vy = 17.0 + maxf(vy, 0.0)
			b.pierce = true
		"flame":
			for i in 2:
				var b := _shoot("flame", x + rng.randf_range(-12.0, 12.0), muzzle, PI / 2.0 + rng.randf_range(-0.22, 0.22), d, 15 + tr * 2)
				b.vx *= 0.75
				b.vy *= 0.75
				b.pierce = true
		_:
			_shoot("gun", x, muzzle, PI / 2.0, d)
	if last:
		var b := _shoot("bomb", x, muzzle, PI / 2.0, 4 * d, 60)
		b.burst = true
	if tr >= 3 and gun != "scatter":
		for a in [-0.38, 0.38]:
			_shoot("gun", x, muzzle, PI / 2.0 - a, d, 20)
	if has(R.SPREAD):
		for a in [-0.24, 0.24]:
			_shoot("gun", x, muzzle, PI / 2.0 - a, 1, 20)
	if has(R.DRONE):
		_shoot("gun", x - face * 54.0, feet - 40.0, PI / 2.0, maxi(1, d / 2), 30)
	if has(R.CASING):
		var c := _shoot("casing", x, feet - 24.0, -PI / 2.0 + rng.randf_range(-0.7, 0.7), 1, 34)
		c.vx *= 0.55
		c.vy *= 0.62
	_recoil(float(g.keep), float(g.recoil))
	events.append({"id": "shot", "x": x, "y": feet, "tier": tr, "left": ammo, "gun": gun, "last": last})


## 開槍的反作用力：留下幾成速度，但不會煞到比 v 更慢。v 是負的就往上頂；往上飛的時候只會更慢，不會越推越高。
## 首領戰的井不會往下捲，要停得住才打得到嘴巴，所以整個煞掉。流星不煞車
func _recoil(keep: float, v: float) -> void:
	if smash():
		return
	if boss == null and keep > 0.0:
		v = maxf(v, vy * keep)
	if v >= 0.0:
		if vy > 0.0:
			vy = minf(vy, v)
	else:
		vy = minf(vy, v) if vy > v else vy


func _volley_shot() -> void:
	_shoot("gun", x, feet + 12.0, PI / 2.0, power())
	_recoil(0.55, 0.4)
	events.append({"id": "shot", "x": x, "y": feet, "tier": tier(), "left": ammo, "gun": "burst", "last": false})


func _shoot(kind: String, sx: float, sy: float, angle: float, dmg: int, life := 27) -> Shot:
	var s := Shot.new()
	s.kind = kind
	s.x = sx
	s.y = sy
	s.vx = cos(angle) * 22.0
	s.vy = sin(angle) * 22.0
	if sin(angle) > 0.3 and boss == null:       # 往下射的子彈帶著她掉的速度，不然會被她追上
		s.vy += maxf(vy, 0.0) * 0.9
	s.life = life
	s.dmg = dmg
	s.big = tier()
	s.pierce = tier() >= 2 and kind == "gun"
	s.bounces = 2 if has(R.RICO) and kind == "gun" else 0
	shots.append(s)
	return s


## 雷射：這一直線全部打到，磚和尖刺最多打穿 4 塊
func _beam(from: float, dmg: int) -> void:
	var low := cam + 1250.0
	var wide := 26.0 + tier() * 5.0
	if boss != null:
		low = boss.y + 30.0
	for f: Foe in foes.duplicate():
		if f.kind != F.BOMB and absf(f.x - x) < wide + 8.0 and f.y > from - 20.0 and f.y < low:
			_damage(f, dmg, "shot")
	var left := 4
	for row in range(int(from / CELL), int(low / CELL) + 1):
		for dx in [-10.0, 10.0]:
			var c := int((x + dx) / CELL)
			if left > 0 and tile(row, c) in [T.BRICK, T.GEM_BRICK, T.SPIKE, T.FRAG]:
				_break(row, c, true, 9)
				left -= 1
	if boss != null:
		boss.shot(self, x, dmg)
	events.append({"id": "beam", "x": x, "y": from, "low": low, "w": wide})


# ---------- 掉落、落地 ----------

func _fall() -> void:
	if grounded:
		if _support(feet, x) == T.NONE:
			grounded = false
			vy = float(FEEL.step_off)
			_leave_ground()
		else:
			return
	var grav := gravity()
	var most := top()
	if gliding:
		most = 4.2
		grav *= 0.7
	if beast.pull > 0.0 and boss == null and rush == 0:
		grav *= 1.0 - 0.35 * beast.pull
		most *= 1.0 - 0.26 * beast.pull
	if boss != null and boss.suck > 0.0:
		grav += 0.5 * boss.suck
	if boost > 0 or smash():
		grav *= 1.8
	vy = minf(vy + grav, most) if vy <= most else maxf(most, vy - 0.8)
	var was := feet
	feet += vy
	if boss != null and feet < cam + 90.0:
		feet = cam + 90.0
		vy = maxf(vy, 0.0)
	if vy <= 0.0:
		return
	var row := ceili(was / CELL - 0.001)
	var y := row * CELL
	if feet < y:
		return
	var kind := _support(y, x)
	if kind == T.NONE:
		return
	if _pound(row):
		return
	if kind == T.SPIKE:
		feet = y
		if safe <= 0:
			_hurt(Cause.SPIKE)
			vy = -float(FEEL.stomp)
		else:
			vy = -4.0           # 無敵的時候站得住，不會卡在刺裡一直扣
		return
	feet = y
	if kind == T.SPRING:
		vy = -float(FEEL.spring)
		_refill()
		beast.push(self, 120.0)
		for dx in [-HALF, HALF]:        # 彈一次就壞，不然會在原地一直彈
			var col := int((x + dx) / CELL)
			if tile(row, col) == T.SPRING:
				rows[row][col] = T.NONE
				events.append({"id": "break", "kind": T.SPRING, "x": (col + 0.5) * CELL, "y": y + 24.0})
		events.append({"id": "spring", "x": x, "y": y})
		return
	_land(kind, row)


## 掉得夠快就直接撞破腳下的磚，不停下來。流星連石頭和尖刺都撞得破，只有樓梯間和側洞的地板擋得住
func _pound(row: int) -> bool:
	if not smash() and vy < float(FEEL.pound):
		return false
	var soft: Array = [T.BRICK, T.GEM_BRICK, T.FRAG] if not smash() else [T.BRICK, T.GEM_BRICK, T.FRAG, T.SPIKE, T.STONE, T.BELT_L, T.BELT_R, T.SPRING]
	var cols := {}
	for dx in [-HALF, 0.0, HALF]:
		var c := int(floorf((x + dx) / CELL))
		var k := tile(row, c)
		if k == T.NONE:
			continue
		if not k in soft:
			return false
		cols[c] = true
	if smash():                 # 流星撞出來的洞大一圈
		for c in cols.keys():
			for d in [-1, 1]:
				if tile(row, c + d) in soft:
					cols[c + d] = true
	for c in cols:
		var k := tile(row, c)
		if k in [T.BRICK, T.GEM_BRICK, T.SPIKE, T.FRAG]:
			_break(row, c, false)
		else:
			rows[row][c] = T.NONE
			events.append({"id": "break", "kind": k, "x": (c + 0.5) * CELL, "y": (row + 0.5) * CELL})
	if not smash():
		vy *= float(FEEL.pound_keep)
	events.append({"id": "pound", "x": x, "y": row * CELL})
	return true


## 連到頂：變流星
func _rush_on() -> void:
	tiny_rush = false
	rush = Data.RUSH * 3 / 2 if flows["空中"] >= 2 else Data.RUSH
	rush_from = 0
	safe = maxi(safe, 2)
	vy = maxf(vy, 12.0)
	_refill()
	stat.rush = stat.get("rush", 0) + 1
	events.append({"id": "rush", "x": x, "y": feet})


func _rush_over() -> void:
	rush = 0
	safe = maxi(safe, 24)
	if tiny_rush:                    # 小流星結束：不動連擊離下一次流星的距離
		tiny_rush = false
		events.append({"id": "rush_over", "x": x, "y": feet})
		return
	if flows["空中"] >= 2:
		_refill()
	rush_from = combo
	rush_at = combo + Data.RUSH_AGAIN
	beast.cool = mini(beast.cool, 24)       # 爽完馬上換牠
	beast.relief = 0
	events.append({"id": "rush_over", "x": x, "y": feet})


## 連擊加 n 隻，回傳有沒有升一檔
func _add_combo(n: int) -> bool:
	var was := tier()
	combo += n
	best_combo = maxi(best_combo, combo)
	if rush == 0 and combo >= rush_at:
		_rush_on()
	return tier() > was


## 腳底這一排踩到什麼。只要有一邊踩到安全的，就算站在安全的上面
func _support(y: float, at: float) -> int:
	var row := roundi(y / CELL)
	var best: int = T.NONE
	for dx in [0.0, -HALF, HALF]:
		var k := tile(row, int(floorf((at + dx) / CELL)))
		if k != T.NONE and (best == T.NONE or best == T.SPIKE):
			best = k
	return best


## 牠貼到臉上又逃掉：子彈補滿、連擊加二、往下衝一段
func near_miss() -> void:
	stat.close = stat.get("close", 0) + 1
	boost = Data.BOOST
	if not grounded:
		vy = maxf(vy, 9.0)
	_refill()
	var tease: bool = flows["怪獸"] >= 1
	var up := _add_combo(4 if tease else 2)
	events.append({"id": "close", "x": x, "y": feet, "combo": combo, "tier": tier(), "up": up})
	_spill(x, feet - 30.0, 3)
	if tease and int(stat.close) % Data.FLOW_CLOSE == 0:
		_heal(1)
	if flows["怪獸"] >= 2 and rush == 0 and boss == null and Data.FLOW_RUSH > 0:
		tiny_rush = true
		rush = Data.FLOW_RUSH
		safe = maxi(safe, 2)
		vy = maxf(vy, 12.0)
		stat.mini = stat.get("mini", 0) + 1
		events.append({"id": "rush", "x": x, "y": feet})


func _refill() -> void:
	ammo = max_ammo
	air_steps = 1


func _land(kind: int, row: int) -> void:
	var hard := vy
	if rush > 0 and kind == T.PLANK:       # 流星衝進側洞：先收著，出去接著燒
		rush = maxi(rush, 100)
	elif rush > 0:              # 流星落地：炸開一圈
		_blast(x, feet - 10.0, 4, 190.0)
		events.append({"id": "crash", "x": x, "y": feet})
		_rush_over()
	grounded = true
	vy = 0.0
	jump_hold = false
	volley = 0
	spike_ok = true
	_refill()
	events.append({"id": "land", "x": x, "y": feet, "v": hard, "kind": kind})
	if kind == T.PLANK:         # 側洞裡連擊不會斷
		return
	stat.lands += 1
	air_stomps = 0
	if kind == T.FRAG:
		_loosen(row, int(x / CELL))
	if kind in [T.SLAB, T.HATCH] and not rest.is_empty() and not rest.carded:
		_pay()
		rest.carded = true
		_open_cards("boss" if rest.boss else "rest")
		return
	if has(R.GRAZE) and combo >= 3 and not grazed:
		grazed = true
		graze = 28
		events.append({"id": "graze", "x": x, "y": feet})
		return
	_pay()


func _leave_ground() -> void:
	last_ground = tick
	graze = 0


## 落地結帳
func _pay() -> void:
	var n := combo
	var tr := pay_tier()
	combo = mini(n / 2, Data.FLOW_KEEP) if flows["空中"] >= 1 else 0     # 落地就歸零：要子彈還是要連擊，只能選一個
	tiny_rush = false
	rush = 0
	rush_from = 0
	rush_at = Data.COMBO[2]
	graze = 0
	grazed = false
	if n < 3:
		return
	stat.pays += 1
	stat.paid += n
	var c: int = 3 if tr == 0 else Data.COMBO_GEMS[tr - 1]
	if tr >= 2:
		_heal(1)
	if tr >= 3:
		_more_ammo(1, true)
	events.append({"id": "pay", "n": n, "gems": _earn(c), "tier": tr, "x": x, "y": feet})


func _earn(n: int) -> int:
	if opts.outfit == "gold":
		n *= 2
	if route == "vault":
		n *= 2
	got += n
	gems += n
	return n


func _heal(n: int) -> void:
	var was := hp
	hp = mini(max_hp, hp + n)
	if hp > was:
		events.append({"id": "heal", "x": x, "y": feet, "n": hp - was})
	elif n > 0:
		_earn(8)
		events.append({"id": "full", "x": x, "y": feet})


func _more_ammo(n: int, quiet := false) -> void:
	if max_ammo >= int(FEEL.ammo_cap):
		_earn(8)
		return
	max_ammo = mini(int(FEEL.ammo_cap), max_ammo + n)
	ammo = mini(max_ammo, ammo + n)
	if not quiet:               # 連擊結帳那排字已經寫了
		events.append({"id": "more_ammo", "x": x, "y": feet, "n": n})


# ---------- 側洞 ----------

func _take(it: Dictionary) -> void:
	if gems < it.price:
		events.append({"id": "deny", "x": it.x, "y": feet})
		return
	gems -= it.price
	it.sold = true
	if it.price > 0:
		sold[it.kind] = sold.get(it.kind, 0) + 1
	stat.bought += 1
	events.append({"id": "take", "x": it.x, "y": feet, "item": it})
	match it.kind:
		"heal": _heal(1)
		"apple": _heal(3)
		"ammo": _more_ammo(2)
		"heart":
			_grow_hp()
		"relic": _gain(it.relic)
		"gun":
			gun = it.gun
			volley = 0
			if it.bonus == "heal":
				_heal(1)
			else:
				_more_ammo(2)
		"gems": _spill(it.x, feet - 30.0, it.n)


func _grow_hp() -> void:
	if max_hp >= int(FEEL.hp_cap):
		_heal(2)
		return
	max_hp += 1
	_heal(1)


# ---------- 怪 ----------

func _foes() -> void:
	for f: Foe in foes.duplicate():
		if f.gone or f.y - cam > 1600.0:
			continue
		f.t += 1
		match f.kind:
			F.JELLY:
				f.y = f.oy + sin(f.t * 0.06) * 8.0
				if boss != null:
					f.x += f.dir * 1.6
					if f.x < 30.0 or f.x > WIDTH - 30.0:     # 碰到牆就折回來，不要全擠在牆邊
						f.dir = 1 if f.x < 30.0 else -1
			F.BAT:
				f.x += f.dir * 3.2
				if f.x < 26.0 or f.x > WIDTH - 26.0 or absf(f.x - f.ox) > 150.0:
					f.dir = -1 if f.x > f.ox else 1
				f.y = f.oy + sin(f.t * 0.11) * 14.0
			F.SLIME, F.BOMBS:
				_stroll(f, 1.3)
			F.LAVA:
				_stroll(f, 1.0)
			F.MINI:
				f.vy = minf(f.vy + 0.35, 8.0)
				f.x = clampf(f.x + f.vx, 20.0, WIDTH - 20.0)
				if f.x <= 20.0 or f.x >= WIDTH - 20.0:
					f.vx = -f.vx
				var was := f.y
				f.y += f.vy
				var row := ceili((was + 10.0) / CELL - 0.001)
				if f.vy > 0.0 and f.y + 10.0 >= row * CELL and _support(row * CELL, f.x) != T.NONE:
					f.y = row * CELL - 10.0
					f.vy = -5.0
			F.SHELL:
				f.x = clampf(f.ox + sin(f.t * 0.025) * 70.0, 26.0, WIDTH - 26.0)
			F.BALL:
				f.y = f.oy + sin(f.t * 0.05) * 5.0
			F.GHOST:
				if f.y - feet < 520.0:
					f.mode = 1
				if f.mode == 1 and tick - f.hit_t > 10:
					var v := Vector2(x - f.x, feet - 24.0 - f.y).limit_length(2.3)
					f.x += v.x
					f.y += v.y
			F.GEAR:
				if _support(f.y + 34.0, f.x) != T.NONE:
					f.x += f.dir * 2.1
					if _support(f.y + 34.0, f.x + f.dir * 22.0) == T.NONE or f.x < 34.0 or f.x > WIDTH - 34.0:
						f.dir *= -1
						f.x += f.dir * 4.2
				else:
					f.x = f.ox + sin(f.t * 0.035) * 60.0
					f.y = f.oy + cos(f.t * 0.035) * 26.0
			F.CANNON:
				var see: bool = f.y - cam > 60.0 and f.y - feet < lead(52.0)
				if see:
					f.mode += 1
				if f.mode >= Data.CANNON_TELL:
					f.mode = -20
					_bolt("orb", f.x + f.dir * 30.0, f.y - 3.0, f.dir * 6.4, 0.0, 0.0)
					events.append({"id": "cannon", "x": f.x + f.dir * 34.0, "y": f.y - 3.0})
			F.CUCKOO:
				if f.mode == 0 and f.y - feet < lead(48.0):
					f.mode = 1
					f.t = 0
					events.append({"id": "cuckoo", "x": f.x, "y": f.y})
				elif f.mode == 1 and f.t > 32:
					f.mode = 2
				elif f.mode == 2:
					f.x += f.dir * 8.0
					f.y = f.oy + sin(f.t * 0.12) * 10.0
					if f.x < -30.0 or f.x > WIDTH + 30.0:
						f.gone = true
			F.EMBER:
				if f.mode == 0 and f.y - feet < lead(50.0):
					f.mode = 1
					f.t = 0
				elif f.mode == 1 and f.t > 28:
					f.mode = 2
					f.vy = -9.6
					events.append({"id": "ember", "x": f.x, "y": f.y})
				elif f.mode == 2:
					f.vy += 0.13
					f.y += f.vy
					f.x = f.ox + sin(f.t * 0.12) * 16.0
			F.BALLOON:
				f.y -= 0.7 if boss == null else 2.3
				f.x = clampf(f.ox + sin(f.t * 0.05) * 18.0, 26.0, WIDTH - 26.0)
				if boss != null and f.y < cam - 60.0:
					f.gone = true
			F.BOMB:
				f.y = f.oy + sin(f.t * 0.2) * 3.0
		if not f.gone:
			_touch(f)
		if not f.gone and f.kind != F.BOMB:         # 側洞是安全的地方，怪進不去
			for a in alcoves:
				if f.x > a.x0 - 14.0 and f.x < a.x1 + 14.0 and f.y > a.y0 - 30.0 and f.y < a.floor + 10.0:
					f.gone = true
					events.append({"id": "poof", "x": f.x, "y": f.y})
	foes = foes.filter(func(f): return not f.gone)


## 在平台上來回走，走到邊邊回頭；腳下沒東西就掉
func _stroll(f: Foe, speed: float) -> void:
	var foot := f.y + Data.FOE_H
	if _support(foot, f.x) == T.NONE:
		f.y += 7.0
		var row := ceili(foot / CELL - 0.001)
		if f.y + Data.FOE_H >= row * CELL and _support(row * CELL, f.x) != T.NONE:
			f.y = row * CELL - Data.FOE_H
		return
	f.x += f.dir * speed
	if _support(foot, f.x + f.dir * 20.0) == T.NONE or f.x < 24.0 or f.x > WIDTH - 24.0:
		f.dir *= -1
		f.x += f.dir * speed * 2.0


func _touch(f: Foe) -> void:
	var d: Dictionary = Data.FOES[f.kind]
	if f.kind == F.BOMB or (f.kind == F.EMBER and f.mode < 2) or (f.kind == F.CUCKOO and f.mode < 2):
		return
	var dx := absf(x - f.x)
	var red: bool = f.kind in Data.RED
	var up := maxf(float(d.hy), Data.FOE_H)          # 頭頂
	var reach: float = d.stomp if not red else 40.0
	if smash():                 # 流星：碰到就撞爛，不彈也不受傷
		if dx < HALF + 46.0 and feet + 10.0 >= f.y - up and feet - BODY - vy <= f.y + up:
			if f.kind == F.BALLOON:
				f.gone = true
				foes.erase(f)
				events.append({"id": "balloon", "x": f.x, "y": f.y})
			else:
				_kill(f, "smash")
		return
	if (not red or can_spike()) and vy > -1.0 and not grounded and dx < HALF + reach - 15.0 \
			and feet + 10.0 >= f.y - up and feet - vy <= f.y + 10.0:
		_stomp(f, red)
		return
	if f.kind in Data.HARMLESS:
		return
	if dx < HALF - 3.0 + d.hx and feet - 2.0 > f.y - d.hy and feet - BODY + 6.0 < f.y + d.hy:
		if safe > 0:
			if burning:
				_kill(f, "burn")
			return
		_hurt(Cause.FOE, f)


## 踩到以後的速度。平常只頓一下，連擊越高越像一路踩下去；首領戰才會彈高
func bounce() -> float:
	if boss != null:
		return -12.0 * (1.15 if opts.outfit == "frog" or has(R.HIGHB) else 1.0)
	var v: float = Data.STOMP[tier()]
	if has(R.HIGHB) and gap() > 290.0:
		v = minf(v, -6.6)
	elif opts.outfit == "frog":
		v = minf(v, -6.6)
	return v


func _stomp(f: Foe, red: bool) -> void:
	stat.stomps += 1
	var up := maxf(float(Data.FOES[f.kind].hy), Data.FOE_H)
	feet = minf(feet, f.y - up)
	vy = bounce()
	jump_hold = held            # 按著踩到怪：先彈起來，到頂點再接著射
	volley = 0
	ammo = mini(max_ammo, ammo + int(Data.FLOW_STOMP[flows["踩"]]))
	air_steps = 1
	if red and opts.outfit == "bee":
		ammo = maxi(0, ammo - 3)
	elif red:
		spike_ok = false
	if f.kind == F.BALLOON:
		f.gone = true
		foes.erase(f)
		events.append({"id": "balloon", "x": f.x, "y": f.y})
		_spill(f.x, f.y, 1)
		return
	if f.kind == F.BOMBS:       # 點燃引信，留在原地等怪獸來吃
		var b2 := _spawn(F.BOMB, Vector2(f.x, f.y - 14.0))
		b2.t = 0
		events.append({"id": "lit", "x": f.x, "y": f.y})
	_kill(f, "stomp")
	air_stomps += 1
	if has(R.FORK) and air_stomps % 5 == 0:
		_heal(1)
	if has(R.CHAIN):
		_zap(f)
	if has(R.BLAST):
		_blast(f.x, f.y, 3)


func _zap(from: Foe) -> void:
	var near: Array = foes.filter(func(f): return not f.kind in Data.HARMLESS and f.y > cam and Vector2(f.x - from.x, f.y - from.y).length() < 330.0)
	near.sort_custom(func(a, b): return Vector2(a.x - from.x, a.y - from.y).length_squared() < Vector2(b.x - from.x, b.y - from.y).length_squared())
	for f in near.slice(0, 2):
		events.append({"id": "zap", "x": from.x, "y": from.y, "tx": f.x, "ty": f.y})
		_damage(f, 2 * power(), "zap")


func _blast(bx: float, by: float, dmg: int, r := BLAST_R) -> void:
	events.append({"id": "blast", "x": bx, "y": by, "r": r})
	for f: Foe in foes.duplicate():
		if f.kind != F.BOMB and Vector2(f.x - bx, f.y - by).length() < r:
			_damage(f, dmg, "blast")
	var c := int(r / CELL)
	var r0 := int(by / CELL)
	var c0 := int(bx / CELL)
	for rr in range(r0 - c, r0 + c + 1):
		for k in range(c0 - c, c0 + c + 1):
			if Vector2((k + 0.5) * CELL - bx, (rr + 0.5) * CELL - by).length() < r:
				_break(rr, k, false)
	if boss != null and by > boss.y - r * 0.6:
		boss.shot(self, bx, dmg)


func _damage(f: Foe, dmg: int, how: String) -> void:
	if f.gone or f.kind == F.BOMB:
		return
	if f.kind == F.SHELL and how == "shot":
		f.hit_t = tick
		events.append({"id": "clang", "x": f.x, "y": f.y - Data.FOE_H})
		return
	if f.kind == F.BALLOON:
		f.gone = true
		foes.erase(f)
		events.append({"id": "balloon", "x": f.x, "y": f.y})
		return
	f.hp -= dmg
	f.hit_t = tick
	if f.hp > 0:
		if how == "shot" and not f.kind in [F.CANNON, F.SLIME, F.LAVA, F.GEAR]:
			f.y += 9.0
			f.oy += 9.0
		events.append({"id": "hit", "x": f.x, "y": f.y})
		return
	if f.kind == F.LAVA and how != "stomp":
		for s in [-1, 1]:
			var m := _spawn(F.MINI, Vector2(clampf(f.x + s * 14.0, 24.0, WIDTH - 24.0), f.y - 6.0))
			m.vx = s * 2.2
			m.vy = -6.0
	_kill(f, how)
	if f.kind == F.BOMBS:       # 射中炸彈：當場爆炸
		stat.bombs += 1
		_blast(f.x, f.y, 4, 170.0)


func _kill(f: Foe, how: String) -> void:
	if f.gone:
		return
	f.gone = true
	foes.erase(f)
	kills += 1
	var up := _add_combo(1)
	if how != "stomp":
		stat.shot_kills += 1
		shot_n += 1
		var per: int = Data.FLOW_SHOT[flows["射"]]
		if per > 0 and shot_n % per == 0 and ammo < max_ammo:
			ammo += 1
	events.append({"id": "kill", "kind": f.kind, "x": f.x, "y": f.y, "how": how, "combo": combo, "tier": tier(), "up": up})
	_spill(f.x, f.y, (int(Data.FOES[f.kind].gems) + (1 if has(R.MAGNET) else 0)) * (2 if hot() else 1))
	if boss == null:
		beast.push(self, 30.0 * (2.0 if has(R.ECHO) else 1.0))


func _spill(cx: float, cy: float, n: int) -> void:
	for i in n:
		var c := Coin.new()
		c.x = cx
		c.y = cy
		c.vx = rng.randf_range(-5.0, 5.0)
		c.vy = rng.randf_range(-3.0, 5.0)
		coins.append(c)


func _hurt(cause: int, f: Foe = null) -> void:
	if safe > 0 or smash():
		return
	if shield > 0:              # 護身符：這一下不算
		shield = 0
		safe = int(FEEL.safe)
		events.append({"id": "shield", "x": x, "y": feet})
		return
	boost = 0
	hp -= 1
	safe = int(FEEL.safe) * (2 if has(R.CANDLE) else 1) + (30 if opts.first else 0)
	if cause == Cause.BITE:     # 被咬到：連擊掉回第一檔
		combo = mini(combo, Data.COMBO[0])
		rush_from = 0
		rush_at = Data.COMBO[2]
	burning = has(R.CANDLE)
	hits.append({"cause": cause, "floor": floor_n(), "kind": -1 if f == null else f.kind, "stage": stage_name(),
		"note": "%s %s 怒%d 速%.0f 地%s 彈%d x%d" % [Beast.Mode.keys()[beast.mode], beast.move, beast.anger, vy, "有" if grounded else "無", ammo, x]})
	events.append({"id": "hurt", "cause": cause, "x": x, "y": feet, "foe": f})
	if hp <= 0:
		phase = Phase.DEAD
		events.append({"id": "dead", "cause": cause})
		return
	if cause != Cause.BITE:
		vy = -8.0 if f == null or feet < f.y + 30.0 else 4.0
		grounded = false
	if has(R.PAIN):
		_refill()
		for i in 14:
			_shoot("gun", x, feet - 24.0, TAU * i / 14.0, 2 * power(), 22)
		_spill(x, feet - 24.0, 8)
		events.append({"id": "nova", "x": x, "y": feet - 24.0})


# ---------- 子彈 ----------

func _shots() -> void:
	for s: Shot in shots:
		s.life -= 1
		s.t += 1
		match s.kind:
			"boom":             # 先往下衝，慢下來，再飛回公主手上、飛過頭
				if s.t > 13:
					var v := Vector2(x - s.x, feet - 60.0 - s.y)
					s.vy = maxf(s.vy - 1.5, -21.0)
					s.vx = clampf(v.x * 0.12, -9.0, 9.0)
					if s.t == 24:
						s.hit.clear()
					if s.vy < 0.0 and v.length() < 46.0 and s.t > 20:
						s.life = 0
						ammo = mini(max_ammo, ammo + 1)
						events.append({"id": "catch", "x": x, "y": feet})
			"bomb":
				s.vy = minf(s.vy + 0.5, 20.0)
			"casing":
				s.vy += 0.5
			"seek":
				var aim := _nearest(s.x, s.y, 620.0)
				var to := Vector2(0, -1) if aim == null else Vector2(aim.x - s.x, aim.y - s.y).normalized()
				var v := Vector2(s.vx, s.vy).lerp(to * 15.0, 0.2)
				s.vx = v.x
				s.vy = v.y
			"flame":
				s.vx *= 0.93
				s.vy *= 0.93
		var steps := maxi(1, ceili((absf(s.vx) + absf(s.vy)) / 20.0))
		for i in steps:
			s.x += s.vx / steps
			s.y += s.vy / steps
			if s.life > 0:
				_shot_hit(s)
	shots = shots.filter(func(s): return s.life > 0)


func _nearest(at_x: float, at_y: float, r: float) -> Foe:
	var best: Foe = null
	for f: Foe in foes:
		if f.kind in Data.HARMLESS or f.kind == F.SHELL or f.y < cam - 40.0:
			continue
		var d := Vector2(f.x - at_x, f.y - at_y).length()
		if d < r:
			r = d
			best = f
	return best


func _shot_hit(s: Shot) -> void:
	var wide := 24.0 + s.big * 5.0
	if s.kind in ["boom", "flame"]:
		wide += 8.0
	for f: Foe in foes.duplicate():
		if f.gone or f in s.hit or f.kind == F.BOMB or absf(s.x - f.x) > wide or absf(s.y - f.y) > maxf(Data.FOE_H, float(Data.FOES[f.kind].hy)) + 11.0:
			continue
		if f.kind in [F.EMBER, F.CUCKOO] and f.mode < 1:
			continue
		s.hit.append(f)
		if s.burst:
			s.life = 0
			_blast(s.x, s.y, s.dmg, 125.0)
			return
		if f.kind == F.SHELL and s.kind != "flame":
			_damage(f, 0, "shot")
			s.life = 0 if s.kind != "boom" else s.life
			return
		_damage(f, s.dmg, "shot")
		if not s.pierce:
			s.life = 0
			return
	if boss != null and s.y > boss.y:
		if s.burst:
			_blast(s.x, boss.y, s.dmg, 100.0)
		else:
			boss.shot(self, s.x, s.dmg)
		s.life = 0
		return
	if boss == null and s.vy < 0.0 and s.y < beast.y - 10.0 and beast.active():
		beast.poke(self, s)
		s.life = 0
		return
	if s.x < 4.0 or s.x > WIDTH - 4.0:
		if s.bounces > 0:
			s.bounces -= 1
			s.vx = -s.vx
			s.x = clampf(s.x, 5.0, WIDTH - 5.0)
		elif s.kind != "boom":
			s.life = 0
		return
	if s.vy < 0.0:              # 平台只有上面是實的
		return
	var row := int(s.y / CELL)
	for dx in [0.0, -7.0, 7.0]:
		var col := int((s.x + dx) / CELL)
		var k := tile(row, col)
		if k == T.NONE:
			continue
		if s.burst:
			s.life = 0
			_blast(s.x, s.y, s.dmg, 125.0)
			return
		if k in [T.BRICK, T.GEM_BRICK, T.SPIKE, T.FRAG]:
			_break(row, col, true, s.dmg)
			if not s.pierce or s.kind == "flame":
				s.life = 0
			return
		if s.bounces > 0:
			s.bounces -= 1
			s.vy = -absf(s.vy)
			s.vx = rng.randf_range(-9.0, 9.0)
			s.y = row * CELL - 1.0
			s.life = maxi(s.life, 18)
			s.hit.clear()
		elif s.kind == "boom":
			s.t = maxi(s.t, 14)
			s.vy = minf(s.vy, 0.0)
		else:
			s.life = 0
		events.append({"id": "spark", "x": s.x, "y": row * CELL})
		return


func _break(row: int, col: int, by_shot: bool, dmg := 9) -> void:
	var k := tile(row, col)
	if not k in [T.BRICK, T.GEM_BRICK, T.SPIKE, T.FRAG]:
		return
	var key := row * 100 + col
	var at := Vector2((col + 0.5) * CELL, (row + 0.5) * CELL)
	if k == T.SPIKE and dmg < 2 and not weak.has(key):
		weak[key] = tick
		events.append({"id": "crack", "x": at.x, "y": at.y})
		return
	rows[row][col] = T.NONE
	falling.erase(key)
	events.append({"id": "break", "kind": k, "x": at.x, "y": at.y})
	if k == T.GEM_BRICK:
		_spill(at.x, at.y, 4)
	elif k == T.SPIKE:
		_spill(at.x, at.y, 1)
	if has(R.SHARDS) and by_shot:
		for a in [-0.35, -1.1, -2.04, -2.79, 0.6, 2.54]:
			_shoot("casing", at.x, at.y, a, power(), 13)


# ---------- 敵人的子彈 ----------

func _bolt(kind: String, bx: float, by: float, bvx: float, bvy: float, g: float) -> void:
	var b := Bolt.new()
	b.kind = kind
	b.x = bx
	b.y = by
	b.vx = bvx
	b.vy = bvy
	b.g = g
	bolts.append(b)


func _bolts() -> void:
	var keep: Array = []
	for b: Bolt in bolts:
		b.t += 1
		b.vy = minf(b.vy + b.g, 18.0 if boss != null else 27.0)
		b.x += b.vx
		b.y += b.vy
		if b.x < -20.0 or b.x > WIDTH + 20.0 or b.y > cam + 1500.0 or b.y < cam - 500.0 or b.t > 600:
			continue
		if b.kind == "rubble" and boss == null:
			var row := int(b.y / CELL)
			var col := int(b.x / CELL)
			var k := tile(row, col)
			if k in [T.BRICK, T.GEM_BRICK, T.SPIKE, T.FRAG]:
				_break(row, col, false)
			elif k != T.NONE and b.t > 4:
				events.append({"id": "rubble", "x": b.x, "y": b.y})
				continue
			for f: Foe in foes.duplicate():     # 砸到怪也算你的
				if not f.kind in Data.HARMLESS and absf(f.x - b.x) < 34.0 and absf(f.y - b.y) < 30.0:
					_kill(f, "rubble")
		if boss != null and b.vy > 0.0 and b.y > boss.y + 6.0:
			events.append({"id": "rubble", "x": b.x, "y": b.y})
			continue
		var r: float = {"orb": 9.0, "rubble": 14.0, "fire": 13.0}[b.kind]
		if safe <= 0 and absf(x - b.x) < HALF - 3.0 + r and feet - 3.0 > b.y - r and feet - BODY + 6.0 < b.y + r:
			_hurt((Cause.ORB if boss == null else Cause.SIDE) if b.kind == "orb" else (Cause.RUBBLE if b.kind == "rubble" else Cause.FIRE))
			if phase != Phase.PLAY:
				return
			continue
		keep.append(b)
	bolts = keep


# ---------- 寶石 ----------

func _coins() -> void:
	var keep: Array = []
	var n := 0
	var far := 210.0 if has(R.MAGNET) else 110.0
	for c: Coin in coins:
		var to := Vector2(x - c.x, feet - 24.0 - c.y)
		var d := to.length()
		if d > 1500.0:
			if c.y > cam - 100.0:
				keep.append(c)
			continue
		c.t += 1
		if c.still:
			if d < far:
				c.still = false
				c.t = 20
		elif c.t < 9:
			c.x = clampf(c.x + c.vx, 8.0, WIDTH - 8.0)
			c.y += c.vy
			c.vx *= 0.9
			c.vy *= 0.9
		else:
			var v := to.normalized() * minf(18.0 + (c.t - 14) * 2.6, 60.0)
			c.x += v.x if absf(v.x) < absf(to.x) else to.x
			c.y += v.y if absf(v.y) < absf(to.y) else to.y
		if not c.still and c.t >= 9 and d < 46.0:
			n += 1
			events.append({"id": "coin", "x": c.x, "y": c.y})
			continue
		if c.y > cam - 100.0 or not c.still:
			keep.append(c)
	coins = keep
	if n == 0:
		return
	var before: int = stat.gem_n
	stat.gem_n += n
	_earn(n + (stat.gem_n * 3 / 10 - before * 3 / 10 if flows["寶石"] >= 1 else 0))
	if flows["寶石"] >= 2:
		for i in stat.gem_n / Data.FLOW_GEMS - before / Data.FLOW_GEMS:
			if hp < max_hp:
				_heal(1)
	if has(R.RELOAD) and not grounded:
		var add: int = stat.gem_n / 4 - before / 4
		if add > 0 and ammo < max_ammo:
			ammo = mini(max_ammo, ammo + add)
			events.append({"id": "reload", "x": x, "y": feet})
	if has(R.GEMSHOT):
		for i in stat.gem_n / 3 - before / 3:
			var s := _shoot("seek", x, feet - 40.0, -PI / 2.0 + rng.randf_range(-0.8, 0.8), 2 * power(), 80)
			s.vx *= 0.5
			s.vy *= 0.5


# ---------- 會垮的板子 ----------

## 踩到一塊，連在一起的整片一起鬆
func _loosen(row: int, col: int) -> void:
	for dx in [-HALF, 0.0, HALF]:
		var c := int((x + dx) / CELL)
		if tile(row, c) == T.FRAG:
			col = c
	for d in [-1, 1]:
		var c := col if d < 0 else col + 1
		while tile(row, c) == T.FRAG:
			var key: int = row * 100 + c
			if not falling.has(key):
				falling[key] = tick + 26 + absi(c - col) * 2
			c += d
	events.append({"id": "loosen", "x": x, "y": feet})


func _crumble() -> void:
	if frozen:
		return
	for key in falling.keys():
		if tick >= falling[key]:
			falling.erase(key)
			var row: int = key / 100
			var col: int = key % 100
			if tile(row, col) == T.FRAG:
				rows[row][col] = T.NONE
				events.append({"id": "break", "kind": T.FRAG, "x": (col + 0.5) * CELL, "y": (row + 0.5) * CELL})


# ---------- 鏡頭、樓梯間、清掉過去的 ----------

func _camera() -> void:
	if graze > 0:
		graze -= 1
		if graze == 0 and grounded:
			_pay()
	if boss != null:
		cam = lerpf(cam, boss.y - boss.VIEW, 0.12)
		return
	var to := feet - float(FEEL.hero_line) + maxf(vy, 0.0) * float(FEEL.look)
	if not rest.is_empty() and rest.closed and feet <= rest.floor + 4.0 and not rest.boss:
		to = minf(to, rest.gate - 190.0)     # 樓梯間：看得到鐵門和門外的臉
	if to > cam:
		cam += (to - cam) * 0.2


func _rest() -> void:
	if rest.is_empty():
		return
	if not rest.closed and feet > rest.gate + 90.0:
		rest.closed = true
		boost = 0
		if rush > 0:
			_rush_over()
		foes = foes.filter(func(f): return f.y > rest.gate)
		bolts.clear()
		beast.block(self, rest.gate)
		if has(R.PIGGY):
			var n := mini(60, int(gems * 0.4))
			if n > 0:
				_earn(n)
				events.append({"id": "piggy", "x": x, "y": feet, "n": n})
		events.append({"id": "gate", "x": WIDTH / 2.0, "y": rest.gate})
	resting = rest.closed and feet <= rest.floor + 4.0
	if not resting:
		return
	if grounded and rest.carded:
		var c := int(x / CELL)
		var side := 0 if c >= Levels.HATCH_A[0] and c <= Levels.HATCH_A[1] else (1 if c >= Levels.HATCH_B[0] and c <= Levels.HATCH_B[1] else -1)
		if side < 0:
			hatch_t = 0
			return
		hatch_t += 1
		if hatch_t == 1:
			events.append({"id": "hatch", "x": x, "y": feet})
		if hatch_t < 7:
			return
		hatch_t = 0
		var from: Array = Levels.HATCH_A if side == 0 else Levels.HATCH_B
		for col in range(from[0], from[1] + 1):
			rows[rest.row][col] = T.NONE
			events.append({"id": "break", "kind": T.HATCH, "x": (col + 0.5) * CELL, "y": rest.floor + 14.0})
		_leave(rest.routes[side])


## 從洞裡跳下去，開始下一關或首領戰
func _leave(to: String) -> void:
	var old_boss: bool = rest.boss
	var floor_y: float = rest.floor
	rest = {}
	resting = false
	grounded = false
	_leave_ground()
	route = to
	if flows["受傷"] >= 2:
		shield = 1
	if to == "boss":
		boss_wait = true
		beast.dive(self)
		events.append({"id": "boss_soon"})
		return
	stage += 1
	stage_y = next_row * CELL
	if opts.outfit == "witch":
		gun = _any_gun(gun)
	beast.resume(self, floor_y, old_boss)
	_plan_stage()
	events.append({"id": "stage", "name": stage_name(), "area": area(), "new_area": stage % Data.PER_AREA == 0})
	_grow()


## 怪獸掉到下面、首領戰開始
func start_boss() -> void:
	boss_wait = false
	boss = Boss.new()
	boss.begin(self)
	foes.clear()
	bolts.clear()
	coins.clear()
	rows.clear()
	alcoves.clear()
	events.append({"id": "boss"})


## 首領倒了：下面接樓梯間，或是結局
func end_boss() -> void:
	stat.bosses += 1
	var last := stage >= Data.STAGES.size() - 1
	var low := boss.y
	boss = null
	bolts.clear()
	for f: Foe in foes.duplicate():
		events.append({"id": "poof", "x": f.x, "y": f.y})
	foes.clear()
	if last:
		_pay()
		phase = Phase.WIN
		events.append({"id": "win"})
		return
	next_row = int(maxf(low + 420.0, feet + 240.0) / CELL)
	_add_rest(true)
	beast.mode = Beast.Mode.AWAY
	beast.low_feet = 1e12       # 等公主離開樓梯間才爬回來


func _clean() -> void:
	var high := minf(cam, beast.y) - 160.0
	foes = foes.filter(func(f): return f.y > high and f.y < cam + 6000.0)
	alcoves = alcoves.filter(func(a): return a.y1 > cam - 300.0)
	var top := int(cam / CELL) - 3
	for r in rows.keys():
		if r < top:
			rows.erase(r)


## 記錄多久沒有事情可以做：腳下 1.2 秒會掉到的範圍裡有沒有東西
func _pace() -> void:
	if grounded or frozen or resting or boss != null or boss_wait or not rest.is_empty():
		gap_t = 0
		return
	var busy := false
	for e in events:
		if e.id in ["kill", "shot", "land", "hit", "break", "hurt", "coin", "spring", "clang", "close"]:
			busy = true
	gap_t = 0 if busy else gap_t + 1
	gap_max = maxi(gap_max, gap_t)


# ---------- 三選一 ----------

func _relic_pool() -> Array:
	return opts.relics.filter(func(r):
		if r == R.APPLE:
			return hp <= max_hp - 2
		if r == R.HEART:
			return max_hp < int(FEEL.hp_cap) and count(r) < 3
		if r == R.BIGMAG:
			return max_ammo < int(FEEL.ammo_cap) - 2 and count(r) < 3
		if r == R.SPIKEBOOT and opts.outfit == "bee":
			return false
		return not has(r))


func _open_cards(from: String) -> void:
	phase = Phase.CARDS
	cards_from = from
	var pool := _relic_pool()
	cards.clear()
	var n := 3
	if opts.outfit == "santa":
		n = 2
	if route == "nest" and from == "rest":
		n += 1
	if from == "boss":
		_heal(1 + int(stage < Data.PER_AREA))
	elif stage % Data.PER_AREA == Data.PER_AREA - 1:     # 下面就是首領，先喘口氣
		_heal(1)
	while cards.size() < n and not pool.is_empty():
		cards.append(pool.pop_at(_lean(pool)))
	if cards.is_empty():
		cards.append(R.APPLE)
	events.append({"id": "cards"})


## 從池子裡抽一張：已經拿了一兩件、還沒湊滿的那一路，機會多幾倍
func _lean(pool: Array) -> int:
	var w: Array = []
	var sum := 0
	for r in pool:
		var n := path_n(Data.RELICS[r].path)
		var one: int = Data.CARD_LEAN if opts.flow and r != R.APPLE and n >= 1 and n < Data.FLOW_AT[1] else 1
		w.append(one)
		sum += one
	var at := rng.randi_range(0, sum - 1)
	for i in w.size():
		at -= w[i]
		if at < 0:
			return i
	return 0


func _gain(r: int) -> void:
	if r != R.APPLE:
		relics.append(r)
		_reflow()
	match r:
		R.APPLE: _heal(3)
		R.HEART: _grow_hp()
		R.BIGMAG: _more_ammo(3)


func choose(i: int) -> void:
	if phase != Phase.CARDS or i < 0 or i >= cards.size():
		return
	events.clear()
	phase = Phase.PLAY
	events.append({"id": "chosen", "relic": cards[i], "x": x, "y": feet})
	_gain(cards[i])
	hatch_t = 0
