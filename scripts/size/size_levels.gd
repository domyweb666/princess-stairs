extends "res://scripts/rules/stairs_levels.gd"
## 變大變小玩法的樓層：每層鋪一整排地板，切成 3 到 6 格一塊（壓碎時一塊一塊掉），中間留大洞或窄縫。
## 窄縫只有 1 格寬，只有最小的公主掉得下去。跟原本一樣只看 (seed, 第幾層)，不看玩家。
## 生成時保證：從上一層每個洞掉下來都有安全的地方落腳，而且從那裡不用碰尖刺就走得到這一層的某個洞。

const SizeTable := preload("res://scripts/size/size_table.gd")
const ICE: int = 6                      # 接在 Kind 後面的第七種地板
const SIZE_STREAM: int = 21
const CAKE_STREAM: int = 22
const SKILL_STREAM: int = 23
const SEG_MIN: int = 3                  # 一塊地板幾格
const SEG_MAX: int = 6
const TRIES_ROW: int = 60
const WALK_MAX: int = 12                # 從落腳處走到洞口最多幾格
const DROP_REACH: int = 3               # 掉一層的時間裡，最慢的公主也挪得動幾格
const OPEN_RUN: int = 2                 # 同一格最多連幾層是空的，不然會一路掉到畫面底
const SLIME_ROOM: int = 8               # 有史萊姆的那段至少幾格
const SLIME_GAP: int = 4                # 史萊姆離洞口那頭幾格
const CAKE_UP: int = 18 * SUB           # 蛋糕中心離地板多高
const PAD := [[0, 7], [11, 6], [21, 7]]            # 休息層上面那層：兩個大洞，三塊都跳得到
const REST := [[0, 9], [9, 10], [19, 9]]           # 休息層：三塊緊接著，窄的公主也漏不下去

var cake_x: PackedInt64Array = []       # 每層最多一個蛋糕，-1 = 沒有
var sealed: Dictionary = {}             # 只有窄縫的那幾層
var _holes: Array = []                  # 上一層的洞 [左邊第幾格, 幾格寬]
var _open: PackedInt64Array = []        # 每一格連續空了幾層
var _size_table: SizeTable


func _init(run_seed: int, diff_table: Table) -> void:
	super._init(run_seed, diff_table)
	_size_table = diff_table
	_open.resize(CELL_COUNT)


## 休息層和它上面那層：再大也壓不碎
func is_tough(level: int) -> bool:
	return is_rest(level) or is_rest(level + 1)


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
	if level == 0:
		_commit(level, [[10, 8, Kind.NORMAL]])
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
	var was_sealed: bool = sealed.has(level - 1)
	_holes = holes_of(segs)
	if _holes.all(func(h): return h[1] == 1):
		sealed[level] = true
	for c in CELL_COUNT:
		_open[c] = _open[c] + 1 if _holes.any(func(h): return c >= h[0] and c < h[0] + h[1]) else 0
	var plain: bool = level == 0 or is_tough(level)
	_add_monster(level, segs, plain)
	_add_item(level, Item.NONE, 0)
	gem_x.append_array([-1, -1])
	_add_cake(level, segs, was_sealed, plain)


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


func _roll_row(level: int) -> Array:
	var rng: Rng = Rng.new(_run_seed, SIZE_STREAM * 1000000 + level)
	var roll: int = int(rng.next_u32() % 1000)
	var seal: int = _size_table.at(_size_table.seal_permille, level)
	if sealed.has(level - 1):               # 不連兩層封死
		seal = 0
	var type: int = 2 if roll < seal else 1 if roll < seal + _size_table.at(_size_table.wall_permille, level) else 0
	for i in TRIES_ROW:
		var holes: Array = _roll_holes(type, rng)
		if holes.is_empty():
			continue
		var segs: Array = _roll_segs(level, holes, rng, i < TRIES_ROW / 2)
		if _row_ok(segs):
			return segs
		if i == TRIES_ROW * 2 / 3:
			type = 0
	fallback_count += 1
	return _safe_row()


## 洞的位置。0 = 兩個大洞、1 = 一條窄縫＋遠處一個大洞、2 = 只有窄縫
func _roll_holes(type: int, rng: Rng) -> Array:
	var out: Array = []
	if type == 0:
		var a: int = 4 + int(rng.next_u32() % 3)
		var b: int = 4 + int(rng.next_u32() % 3)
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
		out = [[x, a], [y, b]]
	elif type == 1:
		var w: int = 4 + int(rng.next_u32() % 2)
		var side: bool = rng.next_u32() % 2 == 0
		var big: int = int(rng.next_u32() % 6)
		if big < SEG_MIN:
			big = 0
		var slit: int = big + w + 9 + int(rng.next_u32() % 6)
		if slit > CELL_COUNT - 1 - SEG_MIN:
			return []
		out = [[big, w], [slit, 1]]
		if not side:                        # 左右翻
			out = [[CELL_COUNT - slit - 1, 1], [CELL_COUNT - big - w, w]]
	else:
		var x: int = SEG_MIN + int(rng.next_u32() % 9)
		var y: int = x + 9 + int(rng.next_u32() % 7)
		if y > CELL_COUNT - 1 - SEG_MIN:
			return []
		out = [[x, 1], [y, 1]]
	return out


func _roll_segs(level: int, holes: Array, rng: Rng, dress: bool) -> Array:
	var out: Array = []
	var spike_p: int = _size_table.at(_size_table.spike_permille, level)
	var spring_p: int = _size_table.at(_size_table.spring_permille, level)
	var ice_p: int = _size_table.at(_size_table.ice_permille, level)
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


static func _split(runs: Array) -> Array:
	var out: Array = []
	for r in runs:
		var at: int = r[0]
		var n: int = r[1]
		while n > 0:
			var w: int = n if n <= SEG_MAX else mini(4, n - SEG_MIN)
			out.append([at, w, Kind.NORMAL])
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


## 蛋糕放在安全的地板上。剛過封死的那層比較容易有，讓甩掉一層的人補得回來
func _add_cake(level: int, segs: Array, was_sealed: bool, plain: bool) -> void:
	var rng: Rng = Rng.new(_run_seed, CAKE_STREAM * 1000000 + level)
	var p: int = _size_table.at(_size_table.cake_permille, level) + (300 if was_sealed else 0)
	var x: int = -1
	var safe: Array = segs.filter(func(s): return s[2] in [Kind.NORMAL, ICE])
	if not plain and not safe.is_empty() and int(rng.next_u32() % 1000) < p:
		var s: Array = safe[int(rng.next_u32() % safe.size())]
		x = s[0] * CELL_W + CELL_W + int(rng.next_u32() % maxi((s[1] - 2) * CELL_W + 1, 1))
	cake_x.append(x)
