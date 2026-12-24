extends "res://scripts/rules/stairs_rules.gd"
## 變大變小玩法的規則：身體大小就是血量。沿用 stairs_rules.gd 的座標、時間、事件格式，跟大小有關的每一步在這裡重寫。
## 大小 1 到 3，剛好就是剩幾顆心：吃蛋糕多一層蛋糕裙（變大），往下滑甩掉一層（變小），受傷也少一層，最小的時候再受傷就結束。
## 小：快、鑽得過窄縫。大：慢，但站著的地板會被壓碎，磚塊關、尖刺也壓得碎。中間的大小兩種關卡都過不去。
## 動作 = 左右（0、1、2）加上 SHED。跟父類別一樣全整數、每秒 60 拍，同一個 seed 加同一串動作結果一定一樣。

const SizeLevels := preload("res://scripts/size/size_levels.gd")
const ICE: int = SizeLevels.ICE
const SHED: int = 4                     # 動作的這個位元 = 往下滑

# 以下用大小當索引，第 0 格不用
const SIZE_START: int = 2
const SIZE_MAX: int = 3
const HEIGHT: PackedInt64Array = [0, 32 * SUB, 48 * SUB, 80 * SUB]
const FOOT: PackedInt64Array = [0, 7 * SUB, 12 * SUB, 22 * SUB]       # 腳的半寬。窄縫 24 px：只有大小 1 掉得下去
const HALF: PackedInt64Array = [0, 10 * SUB, 15 * SUB, 25 * SUB]      # 身體半寬
const SPEED: PackedInt64Array = [0, 100, 85, 62]
const BOUNCE: PackedInt64Array = [0, -150, -136, -112]
const CRACK_TICKS: PackedInt64Array = [0, 0, 0, 30]                         # 站上去多久壓碎
const CRUSH_SIZE: int = 3                                                        # 多大開始壓碎地板

const HURT_INVULN: int = 70
const HURT_FREEZE: int = 7              # 受傷停格，看得清楚少了一顆心
const GROW_INVULN: int = 15             # 剛變大：頭可能頂到東西，給一點時間
const SHED_WAIT: int = 16               # 兩次甩掉至少隔幾拍
const TRAIT_TICKS: int = 480            # 尖刺、冰的特性留 8 秒；彈簧用一次
const ICE_GRIP: int = 5                 # 在冰上每拍最多改變多少速度
const CEILING_HIT: int = 34 * SUB       # 這個玩法的天花板尖刺比較長
const BRICK_SIZE: int = 2               # 磚塊關：多大開始壓得碎。只有最小隻壓不碎，跟窄縫剛好相反
const BRICK_TICKS: PackedInt64Array = [0, 0, 30, 14]                       # 磚塊關站上去多久壓碎，最大隻快很多
const LEARNED_SCORE: int = 60           # 最高分到這裡就算學會，之後不再走教學樓層
const LEARN_SPEED: int = 72             # 教學那幾層，畫面慢一點（百分之幾）
const GATE_PIN: int = 45                # 卡在關卡上被天花板壓著，隔幾拍再扣一次
const TRAIT_FROM: int = 20              # 從第幾層開始才會沾上特性：先學會大小
const FOLLOW: int = PLAY_H * 46 / 100   # 人低於畫面這裡，畫面就追
const FOLLOW_MAX: int = 150             # 每拍最多追多少：比全速往下掉慢，一路掉不停還是會掉出畫面
const CAKE_HIT: int = 16 * SUB
const PIECE_WAIT: int = 26              # 甩掉的裙子落地後留多久
const PIECE_FUSE: int = 22              # 裙子炸彈落地後多久爆炸
const PIECE_ANCHOR: int = 240           # 可以瞬移回去的裙子留多久
const WARD_TICKS: int = 300             # 沒有裙子寶寶時，甩掉的裙子護著人多久
const GHOST_TICKS: int = 66
const SLOW_TICKS: int = 80              # 慢動作：這幾拍裡每兩拍才動一次
const BLAST_R: int = 120 * SUB
const KIDS_MAX: int = 5
const KID_REACH: int = 120 * SUB
const PIERCE_VY: int = 225              # 掉超過大約一層半的速度
const PIERCE_COST: int = 140            # 砸穿一塊慢多少
const RUSH_COST: int = 84               # 有「越砸越快」：一開始少慢一點，連越多塊越難再砸下去
const RUSH_TIRE: int = 7
const WALL_VX: int = 150
const WALL_TICKS: int = 20
const GRAZE_W: int = 42 * SUB
const LOOSE_TICKS: int = 300
const LOOSE_PULL: int = 100 * SUB
const CRUMBS_EVERY: int = 5

const PT_CRUSH: int = 1
const SMALL_MULT: int = 2               # 最小的時候每下一樓算兩倍：危險換分數
const PT_GATE: int = 5                  # 過一道關卡
const PT_MOB: int = 5
const PT_GRAZE: int = 5
const PT_BOUNCE: int = 2
const PT_FULL: int = 10                 # 已經最大還吃蛋糕

const Levels_Gate := SizeLevels.Gate
enum Trait { NONE, SPRING, SPIKE, ICE }
## 兩個兩個一對，編號差最後一個位元。單獨拿有用，湊成一對才會誇張
enum Skill { RUSH, PIERCE, CRUMBS, FULL, GHOST, GRAZE, BOMB, LOOT, KID, GUARD, SWAP, SLOW, SPRINGY, WALL, THORNS, SNAP, GIFT }
const SKILLS: int = 16

var size: int = SIZE_START
var face: int = 1
var vx: int = 0
var skills: PackedInt64Array = []       # 拿到的順序
var has: PackedByteArray = []           # Skill -> 有沒有
var trait_now: int = Trait.NONE
var trait_left: int = 0
var shed_wait: int = 0
var want_shed: bool = false             # 停格、慢動作時按的先記著
var pieces: Array = []                  # 甩掉的裙子 [x, y, vx, vy, 還剩幾拍（-1 = 還沒落地）, 落在哪塊, 不會停的那層]
var loose: Array = []                   # 掉在外面的蛋糕 [x, y, vy, 還剩幾拍]
var kids: int = 0
var ward_left: int = 0
var shield: int = 0
var snap_ready: int = 0                 # 沒有尖刺特性時，還能弄斷幾次天花板的刺
var slow_left: int = 0
var wall_left: int = 0
var wall_vx: int = 0
var cracks: Dictionary = {}             # 地板編號 -> 第幾拍碎
var cake_taken: Dictionary = {}
var grazed: Dictionary = {}
var hole_lo: int = -1                   # 正在鑽的窄縫，身體過去之前左右夾住
var hole_hi: int = -1
var run_n: int = 0                      # 沒站穩、連續壓碎幾塊
var best_run: int = 0
var crushes: int = 0
var stuck_level: int = -1               # 被天花板壓在哪道關卡上、那時候多大：結算頁說死因用
var stuck_size: int = 0
var gates: int = 0                      # 過了幾道關卡
var gate_done: Dictionary = {}
var cakes: int = 0
var grazes: int = 0
var sheds: int = 0


func _init(shared_levels: Levels, start_level: int = 0) -> void:
	has.resize(SKILLS + 1)
	super._init(shared_levels, start_level)
	full_hp = 1
	hp = 1
	stomp = false


func clone() -> RefCounted:
	var c: RefCounted = get_script().new(levels, 0)
	for key in ["tick", "camera_y", "cam_acc", "ceil_y", "x", "feet", "vy", "on_plat", "on_level", "hp", "invuln", "knock_level", "knock_x",
			"death", "last_hurt", "hp_lost", "kills", "breather_left", "deepest", "score", "freeze_left", "smashes",
			"size", "face", "vx", "trait_now", "trait_left", "shed_wait", "want_shed", "kids", "ward_left", "shield", "snap_ready", "slow_left",
			"wall_left", "wall_vx", "hole_lo", "hole_hi", "run_n", "best_run", "crushes", "gates", "stuck_level", "stuck_size", "cakes", "grazes", "sheds"]:
		c.set(key, get(key))
	for key in ["mob_dead", "smashed", "picked", "cracks", "cake_taken", "gate_done", "grazed", "skills", "has"]:
		c.set(key, get(key).duplicate())
	c.pieces = pieces.duplicate(true)
	c.loose = loose.duplicate(true)
	return c


func state_hash() -> int:
	return hash([tick, camera_y, x, feet, vy, vx, on_plat, size, death, score, trait_now, trait_left, kids, shield, Array(skills), pieces, loose, crushes, cakes])


func floor_count() -> int:
	return deepest + 1


func body() -> int:
	return HEIGHT[size]


func is_broken(p: int) -> bool:
	return smashed.has(p)


## 站在休息層、或它上面那層：畫面停住，慢慢選
func resting() -> bool:
	return levels.is_rest(deepest) or levels.is_rest(deepest + 1)


## 沒站穩而且正在一路砸
func plunging() -> bool:
	return on_plat < 0 and (run_n >= 2 or has[Skill.PIERCE] and size >= CRUSH_SIZE and vy >= PIERCE_VY)


func step(action: int) -> void:
	events.clear()
	if death != Death.NONE:
		return
	if action & SHED:
		want_shed = true
	if freeze_left > 0:
		freeze_left -= 1
		return
	if slow_left > 0:
		slow_left -= 1
		if slow_left % 2 == 1:
			return
	tick += 1
	_scroll()
	if knock_level >= 0:
		want_shed = false
		_knock_down()
		return
	if want_shed:
		want_shed = false
		_shed()
	var old_feet: int = feet
	_move(action & 3)
	_fall()
	_run_cracks()
	_run_pieces()
	_settle()
	_run_loose()
	_eat()
	_touch_mobs(old_feet)
	_ceiling()
	_stand_on_spike()
	_count_down()
	if death == Death.NONE and feet - body() > camera_y + PLAY_H:
		hp = 0
		hp_lost += 1
		death = Death.BOTTOM
		events.append(["hurt", Death.BOTTOM])


func _count_down() -> void:
	invuln = maxi(invuln - 1, 0)
	breather_left = maxi(breather_left - 1, 0)
	shed_wait = maxi(shed_wait - 1, 0)
	ward_left = maxi(ward_left - 1, 0)
	if trait_left > 0:
		trait_left -= 1
		if trait_left == 0:
			trait_now = Trait.NONE
			events.append(["trait_end", 0])


## 畫面照難度表往下捲；人快到畫面底時跟著追，但追不上一路全速掉
func _scroll() -> void:
	if not resting():
		var speed: int = BREATHER_PERMILLE if breather_left > 0 and not stuck() else 1000
		if levels.learn and deepest < SizeLevels.LEARN_END:
			speed = speed * LEARN_SPEED / 100
		var per: int = levels.table.get_level_ms(deepest) * 60
		cam_acc += Levels.GAP_Y * speed
		var adv: int = cam_acc / per
		cam_acc -= adv * per
		camera_y += adv
	camera_y += mini(maxi(feet - FOLLOW - camera_y, 0) / 10, FOLLOW_MAX)
	ceil_y = camera_y
	_ensure_generated()


# ---------- 左右 ----------

func _holds(p: int) -> bool:
	return not smashed.has(p) and x >= levels.plat_left[p] - FOOT[size] and x <= levels.plat_right[p] + FOOT[size]


## 第 k 層接得住人的那塊：腳下正中間的優先，一樣近就選不是尖刺的。沒有就回 -1
func _catch(k: int) -> int:
	var best: int = -1
	var near: int = 1 << 30
	for p in range(levels.plat_first[k], levels.plat_first[k] + levels.plat_count[k]):
		if not _holds(p):
			continue
		var d: int = maxi(maxi(levels.plat_left[p] - x, x - levels.plat_right[p]), 0) * 2 + int(levels.plat_kind[p] == K.SPIKE)
		if d < near:
			near = d
			best = p
	return best


func _move(action: int) -> void:
	var dir: int = -1 if action == Action.LEFT else 1 if action == Action.RIGHT else 0
	if dir != 0:
		face = dir
	var top: int = SPEED[size] * (5 if trait_now == Trait.ICE else 4) / 4
	if wall_left > 0:
		wall_left -= 1
		vx = wall_vx
	elif trait_now == Trait.ICE or on_plat >= 0 and levels.plat_kind[on_plat] == ICE:
		vx += clampi(dir * top - vx, -ICE_GRIP, ICE_GRIP)
	else:
		vx = dir * top
	var old_x: int = x
	x += vx
	if x < HALF[size] or x > Levels.WORLD_W - HALF[size]:
		x = clampi(x, HALF[size], Levels.WORLD_W - HALF[size])
		if has[Skill.WALL] and absi(vx) > 40 and wall_left == 0:
			wall_vx = -WALL_VX if vx > 0 else WALL_VX
			wall_left = WALL_TICKS
			face = -face
			score += PT_BOUNCE
			if on_plat < 0:
				vy = mini(vy, -70)
			events.append(["wall", 0])
		vx = 0
	_block_sides(old_x)
	if on_plat >= 0 and not _holds(on_plat):
		var q: int = _catch(on_level)
		if q >= 0:                      # 走到隔壁那塊
			_enter(q)
		else:
			_find_hole(on_level)
			_leave()
	if on_plat >= 0 and size >= BRICK_SIZE:
		_crack(on_level)


## 走到同一層的另一塊：尖刺在 _stand_on_spike 判斷
func _enter(p: int) -> void:
	on_plat = p
	match levels.plat_kind[p]:
		K.SPRING:
			_land(p, on_level, feet)
		ICE:
			_take_trait(Trait.ICE)


func _leave() -> void:
	on_plat = -1
	vy = 0


## 左右兩塊之間只有一格寬：記下來，掉下去時把人夾在縫裡
func _find_hole(k: int) -> void:
	hole_lo = -1
	var lo: int = -1
	var hi: int = -1
	for p in range(levels.plat_first[k], levels.plat_first[k] + levels.plat_count[k]):
		if smashed.has(p):
			continue
		if levels.plat_right[p] <= x:
			lo = levels.plat_right[p]
		elif levels.plat_left[p] >= x and hi < 0:
			hi = levels.plat_left[p]
	if lo >= 0 and hi >= 0 and hi - lo <= Levels.CELL_W:
		hole_lo = lo
		hole_hi = hi
		_pass_gate(k, Levels_Gate.SLIT)


## 掉落時被旁邊的地板擋住。剛離開的那層不擋（走出去要能馬上往回鑽），窄縫例外
func _block_sides(old_x: int) -> void:
	if on_plat >= 0:
		return
	var k: int = (feet - Levels.FIRST_Y) / Levels.GAP_Y
	if feet <= Levels.FIRST_Y or k >= levels.generated_count():
		return
	var ly: int = levels.level_y(k)
	if hole_lo >= 0:
		if feet - body() >= ly + SLAB_H:
			hole_lo = -1
		else:
			x = clampi(x, hole_lo + FOOT[size], hole_hi - FOOT[size]) if hole_hi - hole_lo > FOOT[size] * 2 else (hole_lo + hole_hi) / 2
		return
	if x == old_x or k == on_level or feet <= ly or feet - body() >= ly + SLAB_H:
		return
	for p in range(levels.plat_first[k], levels.plat_first[k] + levels.plat_count[k]):
		if smashed.has(p):
			continue
		var lo: int = levels.plat_left[p] - FOOT[size]
		var hi: int = levels.plat_right[p] + FOOT[size]
		if old_x <= lo and x > lo:
			x = lo
			side_plat = p
		elif old_x >= hi and x < hi:
			x = hi
			side_plat = p


# ---------- 上下 ----------

func _fall() -> void:
	if on_plat >= 0:
		feet = levels.level_y(on_level)
		return
	vy = mini(vy + GRAVITY, VY_MAX + (mini(run_n, 6) * 12 if has[Skill.RUSH] else 0))
	var old_feet: int = feet
	feet += vy
	if vy <= 0:
		return
	var k: int = (feet - Levels.FIRST_Y) / Levels.GAP_Y
	var ly: int = levels.level_y(k)
	if k < 0 or k >= levels.generated_count() or old_feet >= ly or feet < ly:
		return
	var p: int = _catch(k)
	if p < 0:
		_pass(k)
		if k != on_level:
			_find_hole(k)
			_graze_row(k)
		return
	if has[Skill.PIERCE] and size >= CRUSH_SIZE and vy >= PIERCE_VY and not levels.is_solid(p, k) \
			and (levels.plat_kind[p] != K.SPIKE or _spike_proof()):
		_pass(k)
		vy -= RUSH_COST + run_n * RUSH_TIRE if has[Skill.RUSH] else PIERCE_COST
		vy = maxi(vy, 20)
		for q in _under(k):
			if not levels.is_solid(q, k):
				_crush(q)
		freeze_left = 2
		return
	_pass(k)
	_land(p, k, ly)


## 過了第 k 層的關卡：how 是用縫還是用壓的
func _pass_gate(k: int, how: int) -> void:
	if levels.gate[k] == Levels_Gate.NONE or gate_done.has(k):
		return
	gate_done[k] = true
	gates += 1
	score += PT_GATE
	events.append(["gate", k, how])


## 腳下或下面 far 層內還沒過的關卡，沒有回 -1
func next_gate(far: int) -> int:
	var k: int = levels.gate_ahead(on_level if on_plat >= 0 else deepest + 1, far)
	return -1 if k >= 0 and gate_done.has(k) else k


## 要過第 k 層該變大還是變小：1 = 變大、-1 = 變小、0 = 現在就過得去
func gate_need(k: int) -> int:
	match levels.gate[k]:
		Levels_Gate.SLIT:
			return -1 if size > 1 else 0
		Levels_Gate.WALL:
			return 1 if size < BRICK_SIZE else 0
		Levels_Gate.BOTH:
			return 0
	return 0


## 站在過不去的關卡上
func stuck() -> bool:
	return on_plat >= 0 and levels.gate[on_level] != Levels_Gate.NONE and not gate_done.has(on_level)


func _pass(k: int) -> void:
	if k > deepest:
		score += (k - deepest) * (SMALL_MULT if size == 1 else 1)
		deepest = k


func _land(p: int, k: int, ly: int) -> void:
	feet = ly
	vy = 0
	on_plat = p
	on_level = k
	hole_lo = -1
	events.append(["land", p])
	if levels.is_rest(k) and not picked.has(k):
		_pick(p, k)
		run_n = 0
		return
	var kind: int = levels.plat_kind[p]
	if kind == K.SPRING:
		_take_trait(Trait.SPRING)
		spring_off(p, k)
	elif kind == ICE:
		_take_trait(Trait.ICE)
	elif kind == K.NORMAL and trait_now == Trait.SPRING and not levels.is_calm(k):
		if not has[Skill.SPRINGY]:
			trait_now = Trait.NONE
		score += PT_BOUNCE
		spring_off(p, k)


## 彈起來。夠大的話順便把這塊踩碎，下次就掉過去了
func spring_off(p: int, k: int) -> void:
	if size >= CRUSH_SIZE:
		for q in _under(k):
			if not levels.is_solid(q, k):
				_crush(q)
	on_plat = -1
	vy = BOUNCE[size]
	feet -= SUB * 2
	events.append(["spring", p])


func _take_trait(t: int) -> void:
	if deepest < TRAIT_FROM and not (has[Skill.THORNS] or has[Skill.SNAP] or has[Skill.SPRINGY]):
		return
	if t != trait_now:
		events.append(["trait", t])
	trait_now = t
	trait_left = 0 if t == Trait.SPRING else TRAIT_TICKS


# ---------- 壓碎 ----------

## 第 k 層、腳碰得到的每一塊
func _under(k: int) -> Array:
	return range(levels.plat_first[k], levels.plat_first[k] + levels.plat_count[k]).filter(_holds)


func _crack(k: int) -> void:
	if levels.is_calm(k):
		return
	for p in _under(k):
		var brick: bool = levels.plat_kind[p] == SizeLevels.BRICK
		if not brick and size < CRUSH_SIZE:
			continue
		var wait: int = (BRICK_TICKS[size] if brick else CRACK_TICKS[size]) / (2 if has[Skill.RUSH] else 1)
		if not cracks.has(p) and levels.plat_kind[p] != SizeLevels.STEEL:
			cracks[p] = tick + wait
			events.append(["crack", p])


func _run_cracks() -> void:
	for p in cracks.keys():
		if tick >= cracks[p]:
			_crush(p)


## 腳下那塊沒了：隔壁還踩得到就站過去，不然掉下去
func _settle() -> void:
	if on_plat >= 0 and smashed.has(on_plat):
		var q: int = _catch(on_level)
		if q >= 0:
			_enter(q)
		else:
			_leave()
			if has[Skill.RUSH]:
				vy = 60 + mini(run_n, 6) * 16


func _crush(p: int) -> void:
	cracks.erase(p)
	if smashed.has(p):
		return
	smashed[p] = true
	crushes += 1
	run_n += 1
	best_run = maxi(best_run, run_n)
	score += PT_CRUSH + (mini(run_n, 10) if has[Skill.RUSH] else 0)
	events.append(["crush", p, run_n])
	if levels.plat_kind[p] == SizeLevels.BRICK:
		_pass_gate(_row_of(p), Levels_Gate.WALL)
	if has[Skill.CRUMBS] and crushes % CRUMBS_EVERY == 0:
		_drop_cake(clampi(x, levels.plat_left[p], levels.plat_right[p]), feet - 20 * SUB)


func _row_of(p: int) -> int:
	var k: int = levels.generated_count() - 1
	while levels.plat_first[k] > p:
		k -= 1
	return k


func _drop_cake(cx: int, cy: int) -> void:
	loose.append([cx, cy, -110, LOOSE_TICKS])


# ---------- 甩掉一層 ----------

func _shed() -> void:
	if shed_wait > 0:
		return
	if has[Skill.SWAP] and not pieces.is_empty() and pieces[0][4] != -2:
		_swap()
		return
	if size <= 1:
		shed_wait = SHED_WAIT
		events.append(["cant_shed", 0])
		return
	size -= 1
	sheds += 1
	shed_wait = SHED_WAIT
	pieces.append([x, feet - 8 * SUB, face * (70 if has[Skill.SWAP] else 30), -50, -1, -1, on_level if has[Skill.SWAP] and on_plat >= 0 and not levels.is_calm(on_level) else -1])
	events.append(["shed", size])
	if has[Skill.GHOST]:
		invuln = maxi(invuln, GHOST_TICKS)
	if has[Skill.GUARD] and not has[Skill.KID]:
		ward_left = WARD_TICKS
	if has[Skill.SLOW]:
		slow_left = SLOW_TICKS


## 瞬移到甩掉的那層裙子。有裙子炸彈的話，原本站的地方會爆炸
func _swap() -> void:
	var s: Array = pieces.pop_front()
	events.append(["swap", 0, x, feet])
	if has[Skill.BOMB]:
		_explode(x, feet)
	if has[Skill.KID]:
		_add_kid()
	x = clampi(s[0], HALF[size], Levels.WORLD_W - HALF[size])
	feet = s[1]
	vy = 0
	vx = 0
	hole_lo = -1
	on_plat = -1
	shed_wait = SHED_WAIT
	invuln = maxi(invuln, 20)
	var k: int = (feet - Levels.FIRST_Y + 8 * SUB) / Levels.GAP_Y
	if s[5] >= 0 and k >= 0 and k < levels.generated_count():
		_pass(k)
		var p: int = _catch(k)
		if p >= 0:
			_land(p, k, levels.level_y(k))
	if has[Skill.SLOW]:
		slow_left = SLOW_TICKS


func _run_pieces() -> void:
	for s in pieces.duplicate():
		if s[4] >= 0:
			if s[5] >= 0 and smashed.has(s[5]):
				s[5] = -1
				s[3] = 0
			s[4] -= 1
			if s[4] <= 0:
				_end_piece(s)
				continue
		if s[5] < 0:
			s[3] = mini(s[3] + GRAVITY, 200)
			var old: int = s[1]
			s[0] = clampi(s[0] + s[2], 12 * SUB, Levels.WORLD_W - 12 * SUB)
			s[1] += s[3]
			var k: int = (s[1] - Levels.FIRST_Y) / Levels.GAP_Y
			var ly: int = levels.level_y(k)
			if s[3] > 0 and k >= 0 and k < levels.generated_count() and k != s[6] and old < ly and s[1] >= ly:
				for p in range(levels.plat_first[k], levels.plat_first[k] + levels.plat_count[k]):
					if not smashed.has(p) and s[0] >= levels.plat_left[p] - 8 * SUB and s[0] <= levels.plat_right[p] + 8 * SUB:
						s[1] = ly
						s[5] = p
						if s[4] < 0:
							s[4] = PIECE_ANCHOR if has[Skill.SWAP] else PIECE_FUSE if has[Skill.BOMB] else PIECE_WAIT
						break
		if s[1] < ceil_y or s[1] > camera_y + PLAY_H:
			_end_piece(s)


func _end_piece(s: Array) -> void:
	pieces.erase(s)
	if has[Skill.BOMB]:
		_explode(s[0], s[1])
	if has[Skill.KID]:
		_add_kid()
	events.append(["piece_end", 0, s[0], s[1]])


func _add_kid() -> void:
	kids = mini(kids + 1, KIDS_MAX)
	events.append(["kid", kids])


## 炸掉這一層和下一層附近的地板、尖刺、怪物
func _explode(ex: int, ey: int) -> void:
	events.append(["blast_at", 0, ex, ey])
	var n: int = 0
	var k0: int = maxi((ey - Levels.FIRST_Y + 40 * SUB) / Levels.GAP_Y, 0)
	for k in range(k0, mini(k0 + 2, levels.generated_count())):
		if not levels.is_calm(k):
			for p in range(levels.plat_first[k], levels.plat_first[k] + levels.plat_count[k]):
				var spike: bool = levels.plat_kind[p] == K.SPIKE
				# 同一層炸得比較寬，下一層只炸尖刺，不然會一路掉到底
				if smashed.has(p) or k > k0 and not spike or levels.plat_kind[p] == SizeLevels.STEEL:
					continue
				if maxi(levels.plat_left[p] - ex, ex - levels.plat_right[p]) <= (BLAST_R if spike else BLAST_R / 3):
					_crush(p)
					n += 1
		if levels.mob_kind[k] != Levels.Mob.NONE and not mob_dead.has(k) and absi(levels.mob_x(k, tick) - ex) <= BLAST_R:
			_kill(k, "stomp")
			n += 1
	score += n * 2
	if has[Skill.LOOT] and n > 0:
		_drop_cake(ex, ey - 30 * SUB)


# ---------- 吃蛋糕 ----------

func _run_loose() -> void:
	for c in loose.duplicate():
		c[3] -= 1
		if c[3] <= 0:
			loose.erase(c)
			continue
		if c[3] < LOOSE_TICKS - 24 and absi(c[0] - x) + absi(c[1] - feet) < LOOSE_PULL * 2:     # 靠近就被吸過來
			c[0] += clampi(x - c[0], -110, 110)
			c[1] += clampi(feet - body() / 2 - c[1], -260, 260)
			c[2] = 0
			continue
		c[2] = mini(c[2] + GRAVITY, 180)
		var old: int = c[1]
		c[1] += c[2]
		var k: int = (c[1] + 12 * SUB - Levels.FIRST_Y) / Levels.GAP_Y
		if c[2] <= 0 or k < 0 or k >= levels.generated_count():
			continue
		var ly: int = levels.level_y(k) - 12 * SUB
		if old <= ly and c[1] >= ly:
			for p in range(levels.plat_first[k], levels.plat_first[k] + levels.plat_count[k]):
				if not smashed.has(p) and c[0] >= levels.plat_left[p] and c[0] <= levels.plat_right[p]:
					c[1] = ly
					c[2] = 0
					break


func _eat() -> void:
	var reach: int = HALF[size] + CAKE_HIT + (KID_REACH if kids > 0 else 0)
	for k in _near_levels():
		for i in levels.cakes_x[k].size():
			var id: int = k * SizeLevels.CAKES_MAX + i
			var cx: int = levels.cakes_x[k][i]
			if cake_taken.has(id) or absi(x - cx) > reach:
				continue
			var cy: int = levels.cake_y(k)
			if feet < cy - CAKE_HIT or feet - body() > cy + CAKE_HIT:
				continue
			cake_taken[id] = true
			_grow(cx, cy)
	for c in loose.duplicate():
		if c[3] < LOOSE_TICKS - 14 and absi(x - c[0]) <= reach and c[1] > feet - body() - CAKE_HIT and c[1] < feet + CAKE_HIT:
			loose.erase(c)
			_grow(c[0], c[1])


func _grow(cx: int, cy: int) -> void:
	cakes += 1
	events.append(["cake", size, cx, cy])
	if size < SIZE_MAX:
		size += 1
		invuln = maxi(invuln, GROW_INVULN)
		x = clampi(x, HALF[size], Levels.WORLD_W - HALF[size])
		events.append(["grow", size])
	else:
		score += PT_FULL
		events.append(["full", PT_FULL])
	if has[Skill.FULL] and size >= CRUSH_SIZE and shield == 0:
		shield = 1
		events.append(["shield", 1])


# ---------- 怪物、尖刺、天花板 ----------

func _touch_mobs(old_feet: int) -> void:
	for k in _near_levels():
		var kind: int = levels.mob_kind[k]
		if kind == Levels.Mob.NONE or mob_dead.has(k):
			continue
		var bottom: int = levels.mob_y[k]
		var h: int = BAT_H if kind == Levels.Mob.BAT else SLIME_H
		if feet <= bottom - h or feet - body() + HEAD_SLACK >= bottom:
			continue
		if absi(x - levels.mob_x(k, tick)) > HALF[size] + 16 * SUB:
			continue
		if on_plat < 0 and feet > old_feet and old_feet <= bottom - h / 2:
			_kill(k, "stomp")
			vy = STOMP_VY
			feet = bottom - h
		elif trait_now == Trait.SPIKE:
			_kill(k, "stomp")
		elif invuln == 0:
			_hurt(Death.MOB)


func _kill(k: int, why: String) -> void:
	mob_dead[k] = tick
	kills += 1
	score += PT_MOB
	events.append([why, k])
	if has[Skill.LOOT] and why == "stomp":
		_drop_cake(levels.mob_x(k, tick), levels.mob_y[k] - 20 * SUB)


## 吸過尖刺的人不怕尖刺（刺蝟流）
func _spike_proof() -> bool:
	return has[Skill.THORNS] and trait_now == Trait.SPIKE


func _stand_on_spike() -> void:
	if on_plat < 0 or levels.plat_kind[on_plat] != K.SPIKE:
		if on_plat >= 0 and cracks.is_empty():
			run_n = 0
		return
	var p: int = on_plat
	if _spike_proof():
		trait_left = TRAIT_TICKS
		_graze(p, 1)
		return
	if invuln > 0:
		_graze(p, 2)
		return
	var was: int = size
	_hurt(Death.SPIKE)
	_take_trait(Trait.SPIKE)
	if was >= CRUSH_SIZE and death == Death.NONE:
		_crush(p)
		_settle()


## 從尖刺旁邊擦過去
func _graze_row(k: int) -> void:
	if not has[Skill.GRAZE]:
		return
	for p in range(levels.plat_first[k], levels.plat_first[k] + levels.plat_count[k]):
		if levels.plat_kind[p] == K.SPIKE and not smashed.has(p) and maxi(levels.plat_left[p] - x, x - levels.plat_right[p]) <= GRAZE_W:
			_graze(p, 1)


func _graze(p: int, times: int) -> void:
	if not has[Skill.GRAZE] or grazed.has(p):
		return
	grazed[p] = true
	grazes += 1
	score += PT_GRAZE * times
	events.append(["graze", p, PT_GRAZE * times])


func _hurt(source: int) -> void:
	if invuln > 0:
		return
	invuln = HURT_INVULN
	if shield > 0:
		shield -= 1
		events.append(["guard", 0])
		return
	if has[Skill.GUARD] and (kids > 0 or ward_left > 0):
		if kids > 0:
			kids -= 1
		ward_left = 0
		events.append(["guard", 1])
		return
	hp_lost += 1
	last_hurt = source
	breather_left = BREATHER_TICKS
	if size <= 1:
		hp = 0
		death = source
		events.append(["hurt", source])
		return
	size -= 1
	freeze_left = HURT_FREEZE
	events.append(["ouch", source])


func _ceiling() -> void:
	if feet - body() >= ceil_y + CEILING_HIT:
		return
	if stuck():                             # 過不去又被追上：壓在關卡上一直扣，扣到最小隻才鑽得過縫
		if stuck_level != on_level:
			stuck_level = on_level
			stuck_size = size
		if invuln == 0:
			_hurt(Death.CEILING)
			invuln = mini(invuln, GATE_PIN)
		if feet < ceil_y + CEILING_HIT and death == Death.NONE:      # 天花板壓到腳了
			hp = 0
			size = 1
			death = Death.CEILING
			events.append(["hurt", Death.CEILING])
		return
	if has[Skill.SNAP] and invuln == 0 and (trait_now == Trait.SPIKE or snap_ready > 0):
		if trait_now != Trait.SPIKE:
			snap_ready -= 1
		invuln = HURT_INVULN
		breather_left = BREATHER_TICKS
		score += PT_MOB
		events.append(["snap", 0])
	else:
		_hurt(Death.CEILING)
	feet = ceil_y + CEILING_HIT + body() + SUB * 2
	if death != Death.NONE:
		return
	on_plat = -1
	hole_lo = -1
	_plan_knock()
	vy = KNOCK_VY


## 撞到天花板往下彈到哪：畫面中段以下找一塊安全的地板。中間有還沒選的休息層就停在那裡
func _plan_knock() -> void:
	var first: int = maxi((camera_y + KNOCK_DEPTH - Levels.FIRST_Y + Levels.GAP_Y - 1) / Levels.GAP_Y, on_level + 1)
	for k in range(on_level + 1, first):
		if levels.is_rest(k) and not picked.has(k) or levels.gate[k] != Levels_Gate.NONE and not gate_done.has(k):
			first = k
			break
	levels.ensure(first + 5)
	var best: int = -1
	var best_d: int = 1 << 40
	for k in range(first, first + 5):
		if k > first and best >= 0 and levels.gate[first] != Levels_Gate.NONE:
			break
		for p in range(levels.plat_first[k], levels.plat_first[k] + levels.plat_count[k]):
			if smashed.has(p) or levels.plat_kind[p] in [K.SPIKE, K.SPRING]:
				continue
			if levels.mob_kind[k] == Levels.Mob.SLIME and not mob_dead.has(k):
				continue
			var d: int = absi(levels.plat_center(p) - x) + (k - first) * 300 * SUB
			if d < best_d:
				best_d = d
				best = p
				knock_level = k
	if best < 0:
		knock_level = first
		knock_x = x
		return
	knock_x = clampi(x, levels.plat_left[best] + 20 * SUB, levels.plat_right[best] - 20 * SUB)


func _knock_down() -> void:
	side_plat = -1
	var left: int = levels.level_y(knock_level) - feet
	if left > vy:
		x += (knock_x - x) * vy / left
		feet += vy
		return
	x = knock_x
	var k: int = knock_level
	knock_level = -1
	deepest = maxi(deepest, k)            # 被彈下去的樓層不給分
	var p: int = _catch(k)
	if p < 0:
		feet = levels.level_y(k)
		on_level = k
		vy = 0
		return
	_land(p, k, levels.level_y(k))


# ---------- 休息層：三選一 ----------

## 由左到右三個能力。手上有一半的，一定出現另外一半，才湊得成一對。只看 seed 和手上有什麼，遠遠就看得到
func offers(k: int) -> PackedInt64Array:
	var order: PackedInt64Array = levels.skill_order(k, SKILLS)
	var out: Array = []
	for id in order:
		if not has[id] and has[id ^ 1]:
			out.append(id)
			break
	for id in order:
		if out.size() < 3 and not has[id] and not out.has(id) and not out.has(id ^ 1):
			out.append(id)
	while out.size() < 3:
		out.append(Skill.GIFT)
	var turn: int = order[0] % 3            # 另外一半不要每次都在最左邊
	return PackedInt64Array([out[turn], out[(turn + 1) % 3], out[(turn + 2) % 3]])


func _pick(p: int, k: int) -> void:
	var first: int = levels.plat_first[k]
	var id: int = offers(k)[p - first]
	picked[k] = p - first
	for q in range(first, first + levels.plat_count[k]):
		if q != p:
			smashed[q] = true
	learn(id)
	events.append(["skill", p, id])
	if id < SKILLS and has[id ^ 1]:
		events.append(["pair", p, id / 2])


## 拿到能力 id
func learn(id: int) -> void:
	if id == Skill.GIFT:
		size = SIZE_MAX
	elif not has[id]:
		has[id] = 1
		skills.append(id)
	if has[Skill.SNAP]:
		snap_ready = 1
	if has[Skill.FULL] and size >= CRUSH_SIZE:
		shield = 1
