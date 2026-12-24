extends "res://scripts/rules/stairs_levels.gd"
## 變大變小玩法的樓層。每隔幾層就有一道關卡，大小不對就過不去，會被天花板追上：
##   窄縫關：整排鐵板，再大也壓不碎，只有 1 格寬的縫，只有最小隻掉得下去
##   磚塊關：整排裂開的磚，沒有洞，只有最大隻壓得碎。磚上一定有兩個蛋糕，最小隻也補得回來
##   二選一：半排鐵板半排磚，小隻走縫、大隻壓磚，中間的大小兩邊都過不去
## 其他層是切成 3 到 6 格一塊的地板，留兩個大洞。跟原本一樣只看 (seed, 第幾層)，不看玩家。
## 生成時保證：從上一層每個洞掉下來都有安全的地方落腳，而且從那裡不用碰尖刺就走得到這一層的某個洞。
## learn = 還沒學會的人：前面幾層的關卡固定，一次只教一件事。

const SizeTable := preload("res://scripts/size/size_table.gd")
const ICE: int = 6                      # 接在 Kind 後面的第七種地板
const STEEL: int = 7                    # 窄縫關的鐵板
const BRICK: int = 8                    # 磚塊關的裂磚
enum Gate { NONE, SLIT, WALL, BOTH }    # 關卡：窄縫、磚塊、二選一
const GATE_START: int = 3               # 第一道關卡在第幾層（從 0 算）
const LEARN := {3: Gate.WALL, 6: Gate.SLIT, 9: Gate.WALL, 11: Gate.SLIT, 14: Gate.BOTH}   # 教學：先教變大，再教變小
const LEARN_END: int = 15
const SIZE_STREAM: int = 21
const CAKE_STREAM: int = 22
const SKILL_STREAM: int = 23
const GATE_STREAM: int = 24
const SEG_MIN: int = 3                  # 一塊地板幾格
const SEG_MAX: int = 6
const TRIES_ROW: int = 60
const WALK_MAX: int = 12                # 從落腳處走到洞口最多幾格
const DROP_REACH: int = 3               # 掉一層的時間裡，最慢的公主也挪得動幾格
const OPEN_RUN: int = 2                 # 同一格最多連幾層是空的，不然會一路掉到畫面底
const SLIME_ROOM: int = 7               # 有史萊姆的那段至少幾格
const SLIME_GAP: int = 4                # 史萊姆離洞口那頭幾格
const CAKE_UP: int = 18 * SUB           # 蛋糕中心離地板多高
const CAKES_MAX: int = 4
const SLIT_WALK: int = 13
const PAD := [[0, 7], [11, 6], [21, 7]]            # 休息層上面那層：兩個大洞，三塊都跳得到
const REST := [[0, 9], [9, 10], [19, 9]]           # 休息層：三塊緊接著，窄的公主也漏不下去

var cakes_x: Array[PackedInt64Array] = []        # 每層的蛋糕放在哪，一層最多 CAKES_MAX 個
var gate: PackedInt64Array = []         # 每層是哪種關卡
var learn: bool = false
var _next_gate: int = GATE_START
var _last_gate: int = Gate.NONE
var _gate_rng: Rng
var _holes: Array = []                  # 上一層的洞 [左邊第幾格, 幾格寬]
var _open: PackedInt64Array = []        # 每一格連續空了幾層
var _size_table: SizeTable


func _init(run_seed: int, diff_table: Table, teach: bool = false) -> void:
	super._init(run_seed, diff_table)
	learn = teach
	_gate_rng = Rng.new(run_seed, GATE_STREAM)
	_size_table = diff_table
	_open.resize(CELL_COUNT)


## 休息層和它上面那層
func is_calm(level: int) -> bool:
	return is_rest(level) or is_rest(level + 1)


## 這塊壓不碎也炸不掉：鐵板、休息層
func is_solid(p: int, level: int) -> bool:
	return plat_kind[p] == STEEL or is_calm(level)


## 從第 level 層（含）往下 far 層內的第一道關卡在哪，沒有回 -1
func gate_ahead(level: int, far: int) -> int:
	for k in range(level, mini(level + far + 1, gate.size())):
		if gate[k] != Gate.NONE:
			return k
	return -1


func cake_y(level: int) -> int:
	return level_y(level) - CAKE_UP


## 第 level 層的能力順序：0 到 n-1 洗牌
func skill_order(level: int, n: int) -> PackedInt64Array:
	var rng: Rng = Rng.new(_run_seed, SKILL_STREAM * 1000000 + level)
	var out: PackedInt64Array = range(n)
	for i in range(n - 1, 0, -1):
		var j: int = int(rng.next_u32() % (i + 1))
		var v: int = out[i]
		out[i] = out[j]
		out[j] = v
	return out


func _make_level(level: int) -> void:
	gate.append(_pick_gate(level))
	if level == 0:
		_commit(level, [[10, 8, Kind.NORMAL]])
	elif gate[level] != Gate.NONE:
		_commit(level, _gate_row(level))
		if gate[level] != Gate.SLIT:               # 壓碎哪裡都可能：下一層當成到處都會有人掉下來
			_holes = [[2, 4], [8, 4], [14, 4], [20, 4]]
	elif is_rest(level):
		_commit(level, REST.map(func(c): return [c[0], c[1], Kind.NORMAL]))
		_holes = [[4, 5], [12, 5], [20, 5]]        # 選完另外兩塊會消失：人只會從選的那塊的邊上下來
	elif is_rest(level + 1):
		_commit(level, PAD.map(func(c): return [c[0], c[1], Kind.NORMAL]))
	else:
		_commit(level, _roll_row(level))


func _commit(level: int, segs: Array) -> void:
	plat_first.append(plat_left.size())
	plat_count.append(segs.size())
	for s in segs:
		plat_left.append(s[0] * CELL_W)
		plat_right.append((s[0] + s[1]) * CELL_W)
		plat_kind.append(s[2])
	_holes = holes_of(segs)
	for c in CELL_COUNT:
		_open[c] = _open[c] + 1 if _holes.any(func(h): return c >= h[0] and c < h[0] + h[1]) else 0
	var plain: bool = level == 0 or is_calm(level) or gate[level] != Gate.NONE
	_add_monster(level, segs, plain)
	_add_item(level, Item.NONE, 0)
	gem_x.append_array([-1, -1])
	_add_cakes(level, segs)


## 一排地板裡的洞
static func holes_of(segs: Array) -> Array:
	var out: Array = []
	var c: int = 0
	for s in segs:
		if s[0] > c:
			out.append([c, s[0] - c])
		c = s[0] + s[1]
	if c < CELL_COUNT:
		out.append([c, CELL_COUNT - c])
	return out


## 這層是不是關卡。間隔照難度表的 gate_gap，盡量跟上一道相反，才會一直變大變小
func _pick_gate(level: int) -> int:
	if learn and level < LEARN_END:
		_next_gate = LEARN_END + 2
		if LEARN.has(level):
			_last_gate = LEARN[level]
			return _last_gate
		return Gate.NONE
	if level < _next_gate or is_calm(level) or is_rest(level - 1):
		return Gate.NONE
	var gap: int = _size_table.at(_size_table.gate_gap, level)      # 十分之一層
	_next_gate = level + maxi((gap + int(_gate_rng.next_u32() % 10)) / 10, 2)
	var roll: int = int(_gate_rng.next_u32() % 1000)
	if roll < _size_table.at(_size_table.both_permille, level):
		return Gate.BOTH
	if roll % 100 < 72 and _last_gate != Gate.NONE:
		_last_gate = Gate.SLIT if _last_gate == Gate.WALL else Gate.WALL
	else:
		_last_gate = Gate.SLIT if roll % 2 == 0 else Gate.WALL
	return _last_gate


func _gate_row(level: int) -> Array:
	var rng: Rng = Rng.new(_run_seed, SIZE_STREAM * 1000000 + level)
	if gate[level] == Gate.WALL:
		return _split([[0, CELL_COUNT]], BRICK)
	var slit: int = 0
	for i in 12:                            # 縫離上面每個洞都不要太遠，看到了還來得及走過去
		slit = 4 + int(rng.next_u32() % (CELL_COUNT - 8))
		if _holes.all(func(h): return absi(h[0] + h[1] / 2 - slit) <= SLIT_WALK):
			break
	if gate[level] == Gate.SLIT:
		var out: Array = _split([[0, slit], [slit + 1, CELL_COUNT - slit - 1]], STEEL)
		# 深一點的樓層，鐵板貼牆那塊換成尖刺：衝過頭會受傷
		if int(rng.next_u32() % 1000) < _size_table.at(_size_table.spike_permille, level) and level >= 12:
			var s: Array = out[0 if slit > CELL_COUNT / 2 else -1]
			if _holes.all(func(h): return h[0] + h[1] < s[0] or h[0] > s[0] + s[1]):
				s[2] = Kind.SPIKE
		return out
	var cut: int = CELL_COUNT / 2
	slit = 4 + int(rng.next_u32() % 6)
	if rng.next_u32() % 2 == 0:
		return _split([[0, slit], [slit + 1, cut - slit - 1]], STEEL) + _split([[cut, cut]], BRICK)
	return _split([[0, cut]], BRICK) + _split([[cut, cut - slit - 1], [CELL_COUNT - slit, slit]], STEEL)


func _roll_row(level: int) -> Array:
	var rng: Rng = Rng.new(_run_seed, SIZE_STREAM * 1000000 + level)
	for i in TRIES_ROW:
		var holes: Array = _roll_holes(level, rng)
		if holes.is_empty():
			continue
		var segs: Array = _roll_segs(level, holes, rng, i < TRIES_ROW * 2 / 3)
		if _row_ok(segs):
			return segs
	fallback_count += 1
	return _safe_row()


## 洞的位置：兩個大洞，越深越窄（最窄 4 格，最大隻也過得去）
func _roll_holes(level: int, rng: Rng) -> Array:
	var more: int = 3 if level < 20 else 2
	var a: int = 4 + int(rng.next_u32() % more)
	var b: int = 4 + int(rng.next_u32() % more)
	var x: int = int(rng.next_u32() % 12)
	var y: int = x + a + 5 + int(rng.next_u32() % 9)
	if x > 0 and x < SEG_MIN:
		x = 0
	if y + b > CELL_COUNT:
		y = CELL_COUNT - b
	elif CELL_COUNT - y - b < SEG_MIN:
		b = CELL_COUNT - y
	if b > 7 or y - x - a < 4:
		return []
	return [[x, a], [y, b]]


func _roll_segs(level: int, holes: Array, rng: Rng, dress: bool) -> Array:
	var out: Array = []
	var spike_p: int = _size_table.at(_size_table.spike_permille, level)
	var spring_p: int = _size_table.at(_size_table.spring_permille, level)
	var ice_p: int = _size_table.at(_size_table.ice_permille, level)
	if learn and level < LEARN_END:         # 教學：第 8 層起才有尖刺
		spike_p = 0 if level < 7 else 500
	if gate[level - 1] != Gate.NONE and gate[level - 1] != Gate.SLIT:
		spike_p = 0                         # 剛壓碎磚塊掉下來，看不到底下
	var c: int = 0
	for h in holes + [[CELL_COUNT, 0]]:
		var n: int = h[0] - c
		if n > 0:
			var run: Array = []
			var at: int = c
			while n > 0:
				var w: int = mini(SEG_MIN + int(rng.next_u32() % (SEG_MAX - SEG_MIN + 1)), n)
				if n - w > 0 and n - w < SEG_MIN:
					w = n if n <= SEG_MAX else n - SEG_MIN
				run.append([at, w, Kind.NORMAL])
				at += w
				n -= w
			if dress:
				for s in run:
					var r: int = int(rng.next_u32() % 1000)
					if r < spring_p:
						s[2] = Kind.SPRING
					elif r < spring_p + ice_p:
						s[2] = ICE
				if int(rng.next_u32() % 1000) < spike_p:
					var left_open: bool = c > 0
					var right_open: bool = h[0] < CELL_COUNT
					var i: int = int(rng.next_u32() % run.size())
					if not left_open:            # 靠牆的那段：尖刺只能貼牆，不然牆角那塊走不出來
						i = 0
					elif not right_open:
						i = run.size() - 1
					if run.size() > 1 or (left_open and right_open and run[0][1] <= 5):
						run[i][2] = Kind.SPIKE
			out.append_array(run)
		c = h[0] + h[1]
	return out


func _row_ok(segs: Array) -> bool:
	var holes: Array = holes_of(segs)
	var kind: PackedInt64Array = []         # 每一格：-1 是洞，其他是種類
	kind.resize(CELL_COUNT)
	kind.fill(-1)
	for s in segs:
		for c in range(s[0], s[0] + s[1]):
			kind[c] = s[2]
	for c in CELL_COUNT:
		if kind[c] == -1 and _open[c] >= OPEN_RUN:
			return false
	for h in _holes:
		if not _landing_ok(h, kind, holes):
			return false
	return true


## 從上一層的洞 h 掉下來：底下尖刺不能超過一半（窄縫底下完全不行），落腳處走得到洞口
static func _landing_ok(h: Array, kind: PackedInt64Array, holes: Array) -> bool:
	var spikes: int = 0
	var spots: int = 0
	for c in range(maxi(h[0] - 1, 0), mini(h[0] + h[1] + 1, CELL_COUNT)):
		if kind[c] == Kind.SPIKE:
			spikes += 1
		elif kind[c] == -1 or _walk_out(c, kind) <= WALK_MAX:
			spots += 1
	if spikes > (0 if h[1] == 1 else (h[1] + 2) / 2):
		return false
	return spots >= (2 if h[1] == 1 else 3)


## 從第 c 格沿著安全的地板走到最近的洞要幾格
static func _walk_out(c: int, kind: PackedInt64Array) -> int:
	var best: int = 99
	for d in [-1, 1]:
		var at: int = c
		while at >= 0 and at < CELL_COUNT and kind[at] != Kind.SPIKE:
			if kind[at] == -1:
				best = mini(best, absi(at - c))
				break
			at += d
	return best


## 怎麼抽都不合格時的備案：避開連續空的格子，挖兩個洞，全是一般地板
func _safe_row() -> Array:
	for x in range(3, 10):
		for y in range(x + 9, 21):
			var free: bool = true
			for c in 4:
				free = free and _open[x + c] < OPEN_RUN and _open[y + c] < OPEN_RUN
			if free:
				return _split([[0, x], [x + 4, y - x - 4], [y + 4, CELL_COUNT - y - 4]])
	return _split([[0, 8], [12, 8], [24, 4]])


static func _split(runs: Array, kind: int = Kind.NORMAL) -> Array:
	var out: Array = []
	for r in runs:
		var at: int = r[0]
		var n: int = r[1]
		while n > 0:
			var w: int = n if n <= SEG_MAX else mini(4, n - SEG_MIN)
			out.append([at, w, kind])
			at += w
			n -= w
	return out


func _add_monster(level: int, segs: Array, plain: bool) -> void:
	var rng: Rng = Rng.new(_run_seed, MOB_STREAM * 1000000 + level)
	var slime: bool = not plain and int(rng.next_u32() % 1000) < table.get_slime(level)
	var bat: bool = not plain and int(rng.next_u32() % 1000) < table.get_bat(level)
	var phase: int = int(rng.next_u32() % 100000)
	var speed: int = table.get_mob_speed(level)
	if slime:
		# 找一段夠長、全是一般地板或冰的，史萊姆只在離洞口遠的那頭走
		var from: int = -1
		var to: int = -1
		for s in segs + [[99, 0, Kind.SPIKE]]:
			if s[2] in [Kind.NORMAL, ICE] and (from < 0 or s[0] == to):
				if from < 0:
					from = s[0]
				to = s[0] + s[1]
				continue
			if from >= 0 and to - from >= SLIME_ROOM:
				var gap_left: bool = _holes.any(func(h): return h[0] + h[1] == from)
				var gap_right: bool = _holes.any(func(h): return h[0] == to)
				var keep_left: bool = gap_left and (not gap_right or rng.next_u32() % 2 == 0)
				var l: int = (from + (SLIME_GAP if keep_left else 0)) * CELL_W + SLIME_HALF_W
				var r: int = (to - (0 if keep_left else SLIME_GAP)) * CELL_W - SLIME_HALF_W
				_add_mob(Mob.SLIME, l, r, level_y(level), speed / 2, phase)
				return
			from = -1
			if s[2] in [Kind.NORMAL, ICE]:
				from = s[0]
				to = s[0] + s[1]
	if bat:
		var c: int = (4 + int(rng.next_u32() % 20)) * CELL_W
		_add_mob(Mob.BAT, maxi(c - BAT_REACH, BAT_HALF_W), mini(c + BAT_REACH, WORLD_W - BAT_HALF_W), level_y(level) - BAT_ABOVE, speed, phase)
	else:
		_add_mob(Mob.NONE, 0, 1, 0, 60, 0)


## 蛋糕放在安全的地板上。磚塊關上面一定有兩個、一左一右，小隻吃完剛好壓得碎；前一層也容易有
func _add_cakes(level: int, segs: Array) -> void:
	var rng: Rng = Rng.new(_run_seed, CAKE_STREAM * 1000000 + level)
	var out: PackedInt64Array = []
	if gate[level] == Gate.WALL:
		var c: int = 5 + int(rng.next_u32() % 9)
		out = [c * CELL_W, (c + 8 + int(rng.next_u32() % 3)) * CELL_W]
	elif gate[level] == Gate.NONE and not is_calm(level) and level > 0:
		var p: int = _size_table.at(_size_table.cake_permille, level)
		if learn and level < LEARN_END:
			p = 1000 if LEARN.get(level + 1, 0) == Gate.WALL or level == 1 else 0
		var safe: Array = segs.filter(func(s): return s[2] in [Kind.NORMAL, ICE])
		if not safe.is_empty() and int(rng.next_u32() % 1000) < p:
			var s: Array = safe[int(rng.next_u32() % safe.size())]
			out = [s[0] * CELL_W + CELL_W + int(rng.next_u32() % maxi((s[1] - 2) * CELL_W + 1, 1))]
	cakes_x.append(out)
