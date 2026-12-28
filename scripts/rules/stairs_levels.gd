extends RefCounted
## 樓層生成：每層剛好一塊平台，位置隨機，種類照難度表的權重抽（擺法照 NS-SHAFT 原版影片，見 .vibe/關卡重做規格.md）。
## 第 k 層長什麼樣只看 (seed, k) 和前面幾層，完全不看玩家，所以同一個 seed 永遠是同一組樓梯。
## 活路在生成時就保證：一路記著「從上一塊安全平台走出去，落到這個高度時 x 可能在哪些區間」，
## 尖刺不准把區間堵光，安全平台一定要接得到區間，兩邊都留 1 格容錯。不合格就照同一條亂數流重抽。
## 單位：1 像素 = 16 個小單位，全整數。x 從左牆內側算起。
## 紅白機磚格：1 美術像素 = 3 螢幕 px，一格 8×8 = 24 px。平台左緣、寬度、頂面 y 都貼齊 24 px 格線。

const Rng := preload("res://scripts/rules/endless_rng.gd")
const Table := preload("res://scripts/rules/stairs_table.gd")

enum Kind { NORMAL, SPIKE, LEFT, RIGHT, FRAGILE, SPRING }
enum Mob { NONE, BAT, SLIME }
enum Item { NONE, HELMET, CLOCK, BOOTS }

const SUB: int = 16
const CELL_W: int = 24 * SUB            # 一格磚（8 美術像素 × 3）
const CELL_COUNT: int = 28
const WORLD_W: int = CELL_COUNT * CELL_W   # 兩面牆之間的寬度（672 px）
const PLAYER_HALF_W: int = 18 * SUB
const GAP_Y: int = 144 * SUB            # 層距（6 格）
const FIRST_Y: int = 744 * SUB          # 第 0 層離天花板多遠（31 格，畫面中下；多米：起點不要太靠上）
# 走路和掉落的物理量。規則模組也用這幾個，生成要靠它們算「飄不飄得到」
const GRAVITY: int = 8                  # 小單位 / 拍²，約 1800 px/s²
const VY_MAX: int = 253                 # 約 950 px/s，每拍約 16 px，遠小於層距 144 px
const MOVE: int = 85                    # 約 318 px/s
const SPRING_VY: int = -136             # 彈簧彈高 70 px，大約半層，不會彈回上一層
const BODY_H: int = 48 * SUB            # 主角 16 美術像素高 × 3
const FOOT_HALF: int = 12 * SUB         # 腳的半寬：腳有碰到平台就算踩到
const SLAB_H: int = 24 * SUB            # 平台石座多厚，身體側面會被擋住
const MOB_HIT_W: int = 32 * SUB         # 角色和怪物的中心橫向差多少以內算碰到

const SAFE_START: int = 3               # 第 0 到 3 層只給一般平台
const MAX_SPIKE_RUN: int = 3            # 尖刺最多連幾層
const MARGIN: int = CELL_W              # 活路兩側的容錯：1 格
const MIN_CELLS: int = 5                # 平台最窄幾格
const MIN_SPOTS: int = 4                # 翻板後面的尖刺，至少要留這麼多個位置給下一塊安全平台
const HOVER: int = 12                   # 從彈簧中間彈起來，飄出邊緣之後、落回彈簧高度之前，還剩幾拍可以往外飄
const TRIES: int = 60                   # 位置重抽幾次還不合格，才從左到右掃一遍找
const LEVEL_STREAM: int = 11
const MOB_STREAM: int = 12              # 怪物、道具各用自己的亂數流
const ITEM_STREAM: int = 13
const GEM_STREAM: int = 14
# 寶石路線（連續墜落玩法）：從一塊安全平台的邊緣往下，貼著尖刺閃過中間幾層，最後一定砸在某塊平台上
const TRAIL_MIN: int = 4                # 最少掉幾層才砸得到東西：跟 stairs_rules.gd 的 GLOW_LAYERS + 1 一樣，跟著吃就會發光
const TRAIL_MAX: int = 8
const TRAIL_SPREAD: int = 4             # 想掉幾層從 TRAIL_MIN 起隨機加 0 到 3，排不出那麼長就用最短的
const TRAIL_CLEAR: int = FOOT_HALF + 12 * SUB   # 路線離平台側面多近
const WALL_OPEN: int = 4                # 貼著牆最多幾層沒東西擋：不然一直按同一邊就能一路掉下去
const GEM_UP: int = 80 * SUB            # 每層兩顆：一顆在平台高度，一顆在上面這麼高
# 寶石升級玩法（table.build）：每層最多兩顆，各抽各的。平台上那顆用下面的位置（編號 k * 2 + 1），空中那顆用上面的（k * 2）
const GEM_EDGE: int = CELL_W            # 平台上的寶石離平台邊緣至少多遠
const AIR_GEM_NEAR: int = 40 * SUB      # 空中的寶石離平台側面最近多遠：站在平台邊緣碰不到，要走出去才吃得到
const AIR_GEM_FAR: int = 120 * SUB      # 最遠多遠：離開平台順路飄得到
const SPIKE_GEM: int = 3                # 尖刺平台上的是大顆，值這麼多
const SLIME_HALF_W: int = 18 * SUB
const SLIME_FREE: int = 3 * CELL_W      # 史萊姆只在平台一側來回走，另一側空這麼寬給人落腳和離開
const BAT_ABOVE: int = 60 * SUB         # 蝙蝠腳底離這層平台多高：站著的人碰不到，掉下來的人會碰到
const BAT_REACH: int = 108 * SUB        # 蝙蝠以平台為中心，左右各飛多遠
const BAT_HALF_W: int = 24 * SUB
# 踩怪往下打：飄著的怪物。排的時候盡量讓人踩完上一隻，不碰到平台就接得到下一隻
const FLY_ABOVE: int = 53 * SUB         # 腳底離這層平台多高：站著的人碰不到；踩完彈起來也不會高過上一層
const FLY_SWAY: int = 30 * SUB          # 左右各飄多遠
const FLY_STEP: int = 150 * SUB         # 上一隻在上一層時，兩隻的中心最多差多遠（不碰東西大約飄得了 230 px）
const FLY_STEP2: int = 190 * SUB        # 隔一層的話可以遠一點
const FLY_CLEAR: int = 26 * SUB         # 離同一層平台的側面多遠，才不會踩完就掉在平台上
const FLY_TRIES: int = 14
# 休息層（table.rest_every）：三塊平台鋪滿整層，中間各空 1 格，腳一定踩得到其中一塊。
# 上一層是中間的跳台，站在上面三塊都跳得到；下一層是寬平台，從哪一塊離開都接得到
const REST_CELLS := [[0, 9], [10, 8], [19, 9]]   # [左緣, 寬]，單位是格
const PAD_CELLS: int = 7
const WIDE_CELLS: int = 14
const PAD_SPOTS := [[PAD_CELLS, 5], [WIDE_CELLS, 13]]   # 跳台先試小的，從正中間往兩邊試幾個位置，再偏就有一塊跳不到
const POWER_STREAM: int = 15
const POWER_COUNT: int = 6
const ITEM_ABOVE: int = 78 * SUB        # 道具中心離這層平台多高：在平台外側上空，吃完要飄回平台

var table: Table
var plat_first: PackedInt64Array = []   # 第 k 層的平台在平台陣列的位置
var plat_count: PackedInt64Array = []   # 現在固定是 1
var plat_left: PackedInt64Array = []
var plat_right: PackedInt64Array = []
var plat_kind: PackedInt64Array = []
# 怪物、道具：每層最多一隻、一個，用層數當編號
var mob_kind: PackedInt64Array = []
var mob_l: PackedInt64Array = []        # 來回走的中心點範圍
var mob_r: PackedInt64Array = []
var mob_y: PackedInt64Array = []        # 腳底世界 y
var mob_step: PackedInt64Array = []     # 每拍走幾小單位
var mob_phase: PackedInt64Array = []
var item_kind: PackedInt64Array = []
var item_x: PackedInt64Array = []
var item_y: PackedInt64Array = []       # 中心世界 y
var gem_x: PackedInt64Array = []        # 每層兩顆：第 k 層的在 k * 2（上面那顆）和 k * 2 + 1，-1 = 沒有
var fallback_count: int = 0             # 重抽 TRIES 次都不合格、改用掃描找位置的次數

var _run_seed: int = 0
# 離開一塊平台之後的時間表：CROSS 是第幾拍落到下面第 n 層的高度，
# CLEAR 是第幾拍身體完全低於第 n 層的石座（n = 0 是剛離開的那塊）
enum { CROSS, CLEAR }
var _walk: Array = _time_fall(0)        # 走出去、翻板打開
var _bounce: Array = _time_fall(-SPRING_VY)   # 從彈簧彈出去：落回彈簧高度時已經有速度，比較快
var _fly: Array = _walk                 # 上一塊安全平台適用哪一張
var _trail_from: int = 1                # 下一條寶石路線最早從第幾層開始
var _spike_run: int = 0                 # 上一塊安全平台之後已經連幾層尖刺
# 活路區間。外層每一項都要走得通（翻板的左端、右端各算一項），內層是 [最左, 最右]、有一段走得通就行
var _routes: Array = []


func _init(run_seed: int, diff_table: Table) -> void:
	_run_seed = run_seed
	table = diff_table


func level_y(level: int) -> int:
	return FIRST_Y + level * GAP_Y


func generated_count() -> int:
	return plat_first.size()


## 這一局的 seed：規則要用它抽別的東西（升級的三張卡）時拿
func run_seed() -> int:
	return _run_seed


func ensure(level: int) -> void:
	while plat_first.size() <= level:
		_make_level(plat_first.size())


func plat_center(p: int) -> int:
	return (plat_left[p] + plat_right[p]) / 2


## 怪物中心 x：只看第幾拍，不存狀態，所以試跑和重播都一定一樣
func mob_x(level: int, tick: int) -> int:
	var span: int = mob_r[level] - mob_l[level]
	var u: int = (tick * mob_step[level] + mob_phase[level]) % (span * 2)
	return mob_l[level] + (u if u < span else span * 2 - u)


func mob_dir(level: int, tick: int) -> int:
	var span: int = mob_r[level] - mob_l[level]
	return 1 if (tick * mob_step[level] + mob_phase[level]) % (span * 2) < span else -1


static func _time_fall(vy0: int) -> Array:
	var cross: PackedInt64Array = [0]
	var clear: PackedInt64Array = []
	var y: int = vy0
	var vy: int = vy0
	var t: int = 0
	while cross.size() <= MAX_SPIKE_RUN + 1:
		t += 1
		vy = mini(vy + GRAVITY, VY_MAX)
		y += vy
		if clear.size() < cross.size() and y >= (cross.size() - 1) * GAP_Y + SLAB_H + BODY_H:
			clear.append(t)
		if y >= cross.size() * GAP_Y:
			cross.append(t)
	return [cross, clear]


## 第 level 層（從 0 算）是不是休息層：第 20、40、60 樓…
func is_rest(level: int) -> bool:
	return table.rest_every > 0 and level > 0 and (level + 1) % table.rest_every == 0


## 這個休息層的能力順序。玩家已經練滿的由規則跳過，拿前三個
func power_order(level: int) -> PackedInt64Array:
	var rng: Rng = Rng.new(_run_seed, POWER_STREAM * 1000000 + level)
	var out: PackedInt64Array = range(POWER_COUNT)
	for i in range(POWER_COUNT - 1, 0, -1):
		var j: int = int(rng.next_u32() % (i + 1))
		var v: int = out[i]
		out[i] = out[j]
		out[j] = v
	return out


func _make_rest(level: int) -> void:
	plat_first.append(plat_left.size())
	plat_count.append(REST_CELLS.size())
	_routes = []
	for c in REST_CELLS:
		plat_left.append(c[0] * CELL_W)
		plat_right.append((c[0] + c[1]) * CELL_W)
		plat_kind.append(Kind.NORMAL)
		_routes.append(_leave(plat_left[-1], plat_right[-1], Kind.NORMAL, 0)[0])
	_leave_empty(level)


## 休息層的上一層、下一層：一塊沒有怪物的一般平台
func _make_pad(level: int, after: bool) -> void:
	var w: int = WIDE_CELLS
	var c0: int = (CELL_COUNT - WIDE_CELLS) / 2
	if not after:
		var at: PackedInt64Array = _find_pad(level)
		if at.is_empty():
			fallback_count += 1
		else:
			c0 = at[0]
			w = at[1]
	plat_first.append(plat_left.size())
	plat_count.append(1)
	plat_left.append(c0 * CELL_W)
	plat_right.append((c0 + w) * CELL_W)
	plat_kind.append(Kind.NORMAL)
	_routes = _leave(plat_left[-1], plat_right[-1], Kind.NORMAL, 0)
	_leave_empty(level)


## 回傳 [左緣第幾格, 幾格寬]，空的 = 沒有接得到的位置
func _find_pad(level: int) -> PackedInt64Array:
	for spot in PAD_SPOTS:
		for n in int(spot[1]):
			var c: int = (CELL_COUNT - int(spot[0])) / 2 + (n + 1) / 2 * (1 if n % 2 == 1 else -1)
			var l: int = c * CELL_W
			var r: int = l + int(spot[0]) * CELL_W
			if _passable(Kind.NORMAL, l, r) and not _scrapes_side(level, l, r):
				return [c, int(spot[0])]
	return []


func _leave_empty(level: int) -> void:
	_spike_run = 0
	_add_mob(Mob.NONE, 0, 1, 0, 60, 0)
	_add_item(level, Item.NONE, 0)
	gem_x.append_array([-1, -1])


func _make_level(level: int) -> void:
	if is_rest(level):
		_make_rest(level)
		return
	if is_rest(level + 1) or is_rest(level - 1):
		_make_pad(level, is_rest(level - 1))
		return
	var rng: Rng = Rng.new(_run_seed, LEVEL_STREAM * 1000000 + level)
	var kind: int = _pick_kind(level, rng)
	var w: int = maxi(((table.get_spike_w(level) if kind == Kind.SPIKE else table.get_plat_w(level)) * SUB + CELL_W / 2) / CELL_W, 1)
	var c0: int = (CELL_COUNT - w) / 2
	if level > 0:
		c0 = _pick_cell(level, kind, w, rng)
		if c0 < 0:                       # 這種尖刺怎麼擺都會堵死（實際沒遇過）：改放一般平台
			kind = Kind.NORMAL
			w = maxi((table.get_plat_w(level) * SUB + CELL_W / 2) / CELL_W, 1)
			c0 = maxi(_scan_cell(kind, w), 0)
	var l: int = c0 * CELL_W
	var r: int = l + w * CELL_W
	plat_first.append(plat_left.size())
	plat_count.append(1)
	plat_left.append(l)
	plat_right.append(r)
	plat_kind.append(kind)
	var exit_side: int = _add_mob_and_item(level, l, r, kind)
	gem_x.append_array([-1, -1])
	if table.build:
		_place_gems(level, l, r)
	if table.dive and level >= TRAIL_MAX:
		_plan_trail(level - TRAIL_MAX)
	if kind == Kind.SPIKE:
		_spike_run += 1
		for i in _routes.size():
			_routes[i] = _past_spike(_routes[i], l, r, _spike_run)
	else:
		_spike_run = 0
		_routes = _leave(l, r, kind, exit_side)


func _pick_kind(level: int, rng: Rng) -> int:
	if level <= SAFE_START:
		return Kind.NORMAL
	var w: PackedInt64Array = table.get_kind_weights(level)
	if _spike_run >= MAX_SPIKE_RUN:
		w[Kind.SPIKE] = 0
	var total: int = 0
	for v in w:
		total += v
	var roll: int = int(rng.next_u32() % total)
	for k in w.size():
		roll -= w[k]
		if roll < 0:
			return k
	return Kind.NORMAL


func _pick_cell(level: int, kind: int, w: int, rng: Rng) -> int:
	if table.dive:
		var walls := [0, CELL_COUNT - w]
		if _open_run(level, false) > _open_run(level, true):
			walls.reverse()
		for c0 in walls:
			if _open_run(level, c0 == 0) >= WALL_OPEN and _passable(kind, c0 * CELL_W, (c0 + w) * CELL_W) \
					and not _scrapes_side(level, c0 * CELL_W, (c0 + w) * CELL_W):
				return c0
	for i in TRIES:
		var c0: int = int(rng.next_u32() % (CELL_COUNT - w + 1))
		if _passable(kind, c0 * CELL_W, (c0 + w) * CELL_W) and not _scrapes_side(level, c0 * CELL_W, (c0 + w) * CELL_W):
			return c0
	fallback_count += 1
	return _scan_cell(kind, w)


## 貼著左牆（或右牆）直直往下，已經連幾層沒有平台擋
func _open_run(level: int, left: bool) -> int:
	var n: int = 0
	while n < level:
		var p: int = plat_first[level - 1 - n] + (0 if left else plat_count[level - 1 - n] - 1)
		if plat_left[p] - FOOT_HALF <= PLAYER_HALF_W if left else plat_right[p] + FOOT_HALF >= WORLD_W - PLAYER_HALF_W:
			break
		n += 1
	return n


func _scan_cell(kind: int, w: int) -> int:
	for c0 in CELL_COUNT - w + 1:
		if _passable(kind, c0 * CELL_W, (c0 + w) * CELL_W):
			return c0
	return -1


## 這塊擺在這裡，活路還在不在：安全平台要接得到，尖刺不能堵光
func _passable(kind: int, l: int, r: int) -> bool:
	if kind != Kind.SPIKE:
		return _catches(_routes, l, r)
	var next: Array = []
	for route in _routes:
		next.append(_past_spike(route, l, r, _spike_run + 1))
		if next[-1].is_empty():
			return false
	if next.size() == 1:
		return true
	# 翻板：左端、右端掉下去的人繞過尖刺後可能離很遠，要確定還有一塊平台兩邊都接得到
	var spots: int = 0
	for c0 in CELL_COUNT - MIN_CELLS + 1:
		if _catches(next, c0 * CELL_W, (c0 + MIN_CELLS) * CELL_W):
			spots += 1
	return spots >= MIN_SPOTS


static func _catches(routes: Array, l: int, r: int) -> bool:
	for route in routes:
		if not _hits(route, l - FOOT_HALF + MARGIN, r + FOOT_HALF - MARGIN):
			return false
	return true


static func _hits(route: Array, lo: int, hi: int) -> bool:
	for s in route:
		if s[0] <= hi and s[1] >= lo:
			return true
	return false


## 從上面幾層的平台走出去、一直按著同一邊，會不會剛好差一點踩到、撞上這塊的側面被迫垂直掉
func _scrapes_side(level: int, l: int, r: int) -> bool:
	for n in range(1, mini(level, MAX_SPIKE_RUN) + 1):
		for q in range(plat_first[level - n], plat_first[level - n] + plat_count[level - n]):
			if plat_kind[q] == Kind.SPIKE:
				continue
			var gap: int = maxi(l - plat_right[q], plat_left[q] - r) - 2 * FOOT_HALF
			if gap > MOVE * (_walk[CROSS][n] - 1) and gap <= MOVE * (_walk[CLEAR][n] + 1):
				return true
	return false


## 離開一塊安全平台，落到下一層高度時 x 可能在哪。exit_side 不是 0 就只算那一邊（另一邊有史萊姆）
func _leave(l: int, r: int, kind: int, exit_side: int) -> Array:
	_fly = _bounce if kind == Kind.SPRING else _walk
	var far: int = MOVE * (_fly[CROSS][1] - 1)
	if kind == Kind.SPRING:
		far += MOVE * HOVER
	if kind == Kind.FRAGILE:             # 翻開時人可能在任何地方，左端、右端掉下去都要有路
		return [[_walls(l + CELL_W - far, l + CELL_W + far)], [_walls(r - CELL_W - far, r - CELL_W + far)]]
	var back: int = MOVE * (_fly[CROSS][1] - _fly[CLEAR][0])     # 走出去再鑽回正下方，要先等身體低於石座
	var route: Array = []
	if exit_side <= 0 and l - FOOT_HALF > PLAYER_HALF_W:
		route.append(_walls(l - FOOT_HALF - far, l - FOOT_HALF + back))
	if exit_side >= 0 and r + FOOT_HALF < WORLD_W - PLAYER_HALF_W:
		route.append(_walls(r + FOOT_HALF - back, r + FOOT_HALF + far))
	return [route]


## 閃過第 n 層的尖刺（兩邊各留 MARGIN），落到再下一層高度時 x 可能在哪
func _past_spike(route: Array, l: int, r: int, n: int) -> Array:
	var far: int = MOVE * (_fly[CROSS][n + 1] - _fly[CROSS][n])
	var back: int = MOVE * (_fly[CROSS][n + 1] - _fly[CLEAR][n])
	var out: Array = []
	for s in route:
		if s[0] <= l - FOOT_HALF - MARGIN:
			var hi: int = mini(s[1], l - FOOT_HALF - MARGIN)
			out.append(_walls(s[0] - far, mini(hi + far, l - FOOT_HALF + back)))
		if s[1] >= r + FOOT_HALF + MARGIN:
			var lo: int = maxi(s[0], r + FOOT_HALF + MARGIN)
			out.append(_walls(maxi(lo - far, r + FOOT_HALF - back), s[1] + far))
	return out


static func _walls(lo: int, hi: int) -> PackedInt64Array:
	return [maxi(lo, PLAYER_HALF_W), mini(hi, WORLD_W - PLAYER_HALF_W)]


## 這層的怪物和道具，只放在站得住的平台。回傳人只能從哪邊離開（0 = 兩邊都行）
func _add_mob_and_item(level: int, l: int, r: int, kind: int) -> int:
	var rng: Rng = Rng.new(_run_seed, MOB_STREAM * 1000000 + level)
	var slime: bool = int(rng.next_u32() % 1000) < table.get_slime(level) and kind == Kind.NORMAL
	# 蝙蝠不放彈簧上面：彈起來會從底下撞到牠。也不放在尖刺的下一層：從尖刺旁邊擠下來只有一條窄路，
	# 又快又沒得選，牠剛好飛在那裡就是死路
	var bat: bool = int(rng.next_u32() % 1000) < table.get_bat(level) and kind != Kind.SPIKE and kind != Kind.SPRING and _spike_run == 0
	var phase: int = int(rng.next_u32() % 100000)
	var side: int = -1 if rng.next_u32() % 2 == 0 else 1
	var speed: int = table.get_mob_speed(level)
	if slime and not _slime_side_ok(l, r, side):
		side = -side
		slime = _slime_side_ok(l, r, side)
	if slime:
		var ml: int = l + (SLIME_HALF_W if side > 0 else SLIME_FREE)
		_add_mob(Mob.SLIME, ml, ml + r - l - SLIME_HALF_W - SLIME_FREE, level_y(level), speed / 2, phase)
		_add_item(level, Item.NONE, 0)
		return side
	if table.stomp and int(rng.next_u32() % 1000) < table.get_fly(level):
		bat = true                         # 有怪物的那層就不放道具
		var at: int = _pick_fly_x(level, l, r, rng)
		_add_mob(Mob.BAT, at - FLY_SWAY, at + FLY_SWAY, level_y(level) - FLY_ABOVE, speed, phase)
	elif bat:
		var c: int = (l + r) / 2
		_add_mob(Mob.BAT, maxi(c - BAT_REACH, BAT_HALF_W), mini(c + BAT_REACH, WORLD_W - BAT_HALF_W), level_y(level) - BAT_ABOVE, speed, phase)
	else:
		_add_mob(Mob.NONE, 0, 1, 0, 60, 0)
	var irng: Rng = Rng.new(_run_seed, ITEM_STREAM * 1000000 + level)
	if int(irng.next_u32() % 1000) < table.get_item(level) and not bat and kind != Kind.SPIKE and kind != Kind.SPRING:
		# 放在平台外側 2 到 2.5 格的上空：從那邊下來順路吃得到，吃完要馬上飄回平台
		var off: int = 2 * CELL_W + int(irng.next_u32() % 2) * CELL_W / 2
		var item: int = _pick_item(irng)
		for x in ([l - off, r + off] if irng.next_u32() % 2 == 0 else [r + off, l - off]):
			if x >= PLAYER_HALF_W and x <= WORLD_W - PLAYER_HALF_W and _hits(_routes[0], x, x):
				_add_item(level, item, x)
				return 0
	_add_item(level, Item.NONE, 0)
	return 0


## 飄著的怪物放哪：離上一隻（沒有就離上一層平台）飄得到的地方，避開這層平台的上空，
## 而且中間不用穿過上一層的平台
func _pick_fly_x(level: int, l: int, r: int, rng: Rng) -> int:
	var lo: int = PLAYER_HALF_W + FLY_SWAY
	var hi: int = WORLD_W - PLAYER_HALF_W - FLY_SWAY
	var up: int = plat_first[maxi(level - 1, 0)]
	var from: int = (plat_left[up] + plat_right[up]) / 2
	var reach: int = (plat_right[up] - plat_left[up]) / 2 + FLY_STEP * 2 / 3
	var chained: bool = false
	for n in [1, 2]:
		if level >= n and mob_kind[level - n] == Mob.BAT:
			from = (mob_l[level - n] + mob_r[level - n]) / 2
			reach = FLY_STEP if n == 1 else FLY_STEP2
			chained = n == 1
			break
	var best: int = clampi(from, lo, hi)
	var best_bad: int = 99
	for i in FLY_TRIES:
		var x: int = clampi(from - reach + int(rng.next_u32() % (reach * 2 + 1)), lo, hi)
		var bad: int = 0
		if x + FLY_SWAY > l - FLY_CLEAR and x - FLY_SWAY < r + FLY_CLEAR:
			bad += 2
		if chained and mini(x, from) < plat_right[up] + FOOT_HALF and maxi(x, from) > plat_left[up] - FOOT_HALF:
			bad += 1
		if bad < best_bad:
			best_bad = bad
			best = x
		if bad == 0:
			break
	return best


## 史萊姆空出來的那一側：人走得出去，而且從上一塊安全平台落得到
func _slime_side_ok(l: int, r: int, side: int) -> bool:
	if r - l < SLIME_HALF_W + SLIME_FREE + CELL_W:
		return false
	if (l - FOOT_HALF if side < 0 else WORLD_W - r - FOOT_HALF) <= PLAYER_HALF_W:
		return false
	var a: int = MARGIN - FOOT_HALF            # 落腳處離外緣多遠（兩側各留 1 格容錯）
	var b: int = SLIME_FREE - MOB_HIT_W - MARGIN
	for route in _routes:
		if not (_hits(route, l + a, l + b) if side < 0 else _hits(route, r - b, r - a)):
			return false
	return true


func _add_mob(kind: int, l: int, r: int, y: int, speed_px: int, phase: int) -> void:
	mob_kind.append(kind)
	mob_l.append(l)
	mob_r.append(r)
	mob_y.append(y)
	mob_step.append(speed_px * SUB / 60)
	mob_phase.append(phase % ((r - l) * 2))


func _add_item(level: int, kind: int, x: int) -> void:
	item_kind.append(kind)
	item_x.append(x)
	item_y.append(level_y(level) - ITEM_ABOVE)


func gem_y(id: int) -> int:
	return level_y(id / 2) - (GEM_UP if id % 2 == 0 else 0) - BODY_H / 2


## 這顆寶石值幾顆：只有寶石升級玩法、放在尖刺平台上的那顆是大顆
func gem_value(id: int) -> int:
	if table.build and id % 2 == 1 and plat_kind[plat_first[id / 2]] == Kind.SPIKE:
		return SPIKE_GEM
	return 1


## 寶石升級玩法：這層的兩顆寶石。只用寶石自己的亂數流，而且每層固定抽五次，
## 所以平台、怪物跟沒有寶石時一模一樣，調其中一個機率也不會動到另一顆的位置
func _place_gems(level: int, l: int, r: int) -> void:
	var rng: Rng = Rng.new(_run_seed, GEM_STREAM * 1000000 + level)
	var on_roll: int = int(rng.next_u32() % 1000)
	var on_at: int = int(rng.next_u32() % (maxi(r - l - GEM_EDGE * 2, 0) + 1))
	var air_roll: int = int(rng.next_u32() % 1000)
	var air_side: int = -1 if rng.next_u32() % 2 == 0 else 1
	var air_at: int = AIR_GEM_NEAR + int(rng.next_u32() % (AIR_GEM_FAR - AIR_GEM_NEAR + 1))
	if on_roll < table.get_plat_gem(level):
		gem_x[level * 2 + 1] = l + GEM_EDGE + on_at
	if air_roll < table.get_air_gem(level):
		for side in [air_side, -air_side]:     # 抽到的那邊貼牆放不下就換另一邊，兩邊都放不下就不放
			var x: int = l - air_at if side < 0 else r + air_at
			if x >= PLAYER_HALF_W and x <= WORLD_W - PLAYER_HALF_W:
				gem_x[level * 2] = x
				break


## 下面 TRAIL_MAX 層都生好了，才決定第 k 層要不要排一條路線
func _plan_trail(k: int) -> void:
	if k < _trail_from or plat_kind[k] == Kind.SPIKE or mob_kind[k] == Mob.SLIME:
		return
	var rng: Rng = Rng.new(_run_seed, GEM_STREAM * 1000000 + k)
	if int(rng.next_u32() % 1000) >= table.get_gem(k):
		return
	var sides := [-1, 1] if rng.next_u32() % 2 == 0 else [1, -1]
	var want: int = TRAIL_MIN + int(rng.next_u32() % TRAIL_SPREAD)
	for plan in [[sides[0], want], [sides[1], want], [sides[0], TRAIL_MIN], [sides[1], TRAIL_MIN]]:
		var side: int = plan[0]
		var x0: int = plat_left[k] - TRAIL_CLEAR if side < 0 else plat_right[k] + TRAIL_CLEAR
		if x0 < PLAYER_HALF_W or x0 > WORLD_W - PLAYER_HALF_W:
			continue
		var xs: PackedInt64Array = [x0]
		if _trail_step(k, xs, rng, plan[1]):
			for n in range(1, xs.size()):
				gem_x[(k + n) * 2] = xs[n - 1] + (xs[n] - xs[n - 1]) / 2
				gem_x[(k + n) * 2 + 1] = xs[n]
			gem_x[(k + xs.size() - 1) * 2 + 1] = -1       # 最後一層是砸下去的平台，那顆不放
			_trail_from = k + xs.size() - 1
			return


## xs 是到目前為止每層高度的 x，往下一層一層試；試得到底就回 true，xs 留著整條
func _trail_step(k: int, xs: PackedInt64Array, rng: Rng, least: int) -> bool:
	var n: int = xs.size()
	if n > TRAIL_MAX:
		return false
	var x: int = xs[n - 1]
	var t: int = _walk[CROSS][n] - _walk[CROSS][n - 1] if n <= MAX_SPIKE_RUN + 1 else 8
	var far: int = MOVE * t * 7 / 10            # 留三成餘地，不用一路壓死方向鍵
	var l: int = plat_left[k + n]
	var r: int = plat_right[k + n]
	if n >= least and x + far >= l and x - far <= r:
		xs.append(clampi(x, l + mini(far, (r - l) / 2), r - mini(far, (r - l) / 2)) if x < l or x > r else x)
		return true
	var tries: PackedInt64Array = [l - TRAIL_CLEAR, r + TRAIL_CLEAR]     # 貼著側面過
	if plat_kind[k + n] != Kind.SPIKE:
		tries = [x, x - far, x + far]             # 不是尖刺就不用貼
		if rng.next_u32() % 2 == 0:
			tries = [x + far, x, x - far]
	elif absi(tries[1] - x) < absi(tries[0] - x):
		tries = [tries[1], tries[0]]
	tries.append(x)
	for want in tries:
		var to: int = clampi(want, maxi(x - far, PLAYER_HALF_W), mini(x + far, WORLD_W - PLAYER_HALF_W))
		if to > l - TRAIL_CLEAR and to < r + TRAIL_CLEAR:
			continue
		xs.append(to)
		if _trail_step(k, xs, rng, least):
			return true
		xs.resize(n)
	return false


func _pick_item(irng: Rng) -> int:
	var w: PackedInt64Array = table.item_weight
	var r: int = int(irng.next_u32() % (w[0] + w[1] + w[2]))
	if r < w[0]:
		return Item.HELMET
	return Item.CLOCK if r < w[0] + w[1] else Item.BOOTS
