extends RefCounted
## 模擬玩家。規則式：落地後等一段反應時間，列出下面幾層所有走得到的平台和走法，在規則複本上試跑，
## 挑「落地後離天花板最遠、又禁得起手抖」的那條，再照計畫按左右。
## 一般、輸送帶、翻板、彈簧都會用；連續尖刺、不想踩的平台會從旁邊繞過去。
## 人類誤差：反應時間（含裝置延遲）、停下位置的誤差。三檔數字取自無限難度研究報告 §2.3。
## 只信它說的方向（調哪顆會變難），不信絕對樓層數。

const Rules := preload("res://scripts/rules/stairs_rules.gd")
const Levels := preload("res://scripts/rules/stairs_levels.gd")
const Rng := preload("res://scripts/rules/endless_rng.gd")
const Pick := preload("res://scripts/lab/build_pick.gd")
const K := Levels.Kind

const SUB: int = 16
const LOOK: int = Levels.MAX_SPIKE_RUN + 1   # 往下看幾層：尖刺連滿也看得到下一塊安全平台
const LAND_MARGIN: int = 40 * SUB      # 瞄平台內側一點，不瞄邊緣
const PASS_MARGIN: int = 18 * SUB      # 繞過尖刺時腳離它的側面至少多遠（生成保證 24 px，留一點餘地）；安全平台擦到沒關係，只要閃得過
const WAIT_BOTTOM: int = 200 * SUB      # 目標平台才剛從畫面底冒出來就先等，太早下去會掉出底
const TRY_TICKS: int = 900
const ROBUST_STEPS := [8, 16, 24]      # 試落點偏幾像素還活得下來
const ROBUST_WEIGHT: int = 12          # 每 1 px 容錯抵多少 px 的落地深度
const AGENT_STREAM: int = 77
const STAND_TICKS: int = 30           # 有怪物的那層，落地後站著不動這麼久都不能被撞到才算安全
const ITEM_BONUS: int = 260 * SUB      # 吃到道具值得多冒一點險（抵多少落地深度＋容錯）
const SLIME_SIDE: int = 200 * SUB       # 落在史萊姆走得到的那側，等於少掉多少落地深度
const BELT_ROOM: int = 80 * SUB        # 輸送帶落點離下游邊緣至少這麼遠，反應過來之前才不會被推下去

# 名稱、反應拍數（τ + 裝置延遲 L）、停點誤差 σ（像素）
const TIERS := {
	"新手": [25, 20],
	"一般": [19, 11],
	"高手": [16, 5],
	"零誤差": [0, 0],
}

# 計畫是一串整數：目標層、第一個要對準的層、從哪邊走出去（0 = 不用走，已經在空中或等翻板打開）、
# 道具 x、道具 y（沒有就是 -1），後面接每一層高度時要對準的 x（最後一個就是落點）
enum { TARGET, FROM, SIDE, ITEM_X, ITEM_Y, GOALS }

var react_ticks: int = 0
var bold: int = 100                    # 連續墜落玩法用：多掉一層值多少 px 的容錯。0 = 只求穩
var sd_sub: int = 0
var _noise: Rng
var _plan: PackedInt64Array = []
var _seen_level: int = -1              # 上一次落地在第幾層
var _since: int = 0                    # 落地、或發現沒踩到目標，是第幾拍


func _init(tier: String, run_seed: int) -> void:
	react_ticks = TIERS[tier][0]
	sd_sub = TIERS[tier][1] * SUB
	_noise = Rng.new(run_seed, AGENT_STREAM)


func act(r: Rules) -> int:
	if r.knock_level >= 0:                       # 被天花板彈下去，落地前不能操作
		return Rules.Action.NONE
	if r.on_level != _seen_level:
		_seen_level = r.on_level
		_since = r.tick
		_plan = []
	elif not _plan.is_empty() and r.on_plat < 0 and next_level(r) > _plan[TARGET]:
		_since = r.tick                          # 瞄的那塊沒踩到，重新看
		_plan = []
	elif r.vy == Rules.SPRING_VY:                # 又彈回同一塊彈簧：重新對準，不用再反應一次
		_plan = []
		_since = mini(_since, r.tick - react_ticks)
	if _plan.is_empty() and r.tick - _since >= react_ticks:
		_plan = plan_route(r, bold)
		if _plan.is_empty():
			_since = r.tick - react_ticks + 6    # 找不到路，過 0.1 秒再找
		else:
			var miss: int = _gauss(sd_sub)
			for i in range(GOALS, _plan.size()):
				_plan[i] += miss
	if not _plan.is_empty():
		return steer(r, _plan)
	if r.on_plat >= 0 and r.tick - _since >= react_ticks - 6:
		return _hold(r, r.on_plat)               # 暫時沒路可走
	if r.on_plat >= 0 or next_level(r) <= r.on_level + 1:
		return Rules.Action.NONE                 # 還沒反應過來：站著、剛被彈起來、翻板剛打開
	return _drift_to_nearest(r)


## 腳下第一層還沒碰到的高度
static func next_level(r: Rules) -> int:
	return maxi((r.feet - Levels.FIRST_Y + Levels.GAP_Y - 1) / Levels.GAP_Y, 0)


## 沒有計畫在空中（沒踩到目標、被天花板推下來）：往最近的安全平台飄，正下方是尖刺就先閃開
static func _drift_to_nearest(r: Rules) -> int:
	var lv: Levels = r.levels
	var k: int = next_level(r)
	lv.ensure(k + 1)
	var goal: int = r.x
	for n in [k + 1, k]:
		var q: int = lv.plat_first[n]
		if lv.plat_kind[q] != K.SPIKE and not r.is_broken(q):
			goal = clampi(goal, lv.plat_left[q] + LAND_MARGIN, lv.plat_right[q] - LAND_MARGIN)
		elif n == k:
			var lo: int = lv.plat_left[q] - Rules.FOOT_HALF - PASS_MARGIN
			var hi: int = lv.plat_right[q] + Rules.FOOT_HALF + PASS_MARGIN
			if goal > lo and goal < hi:
				goal = lo if hi > Levels.WORLD_W - Levels.PLAYER_HALF_W or (lo >= Levels.PLAYER_HALF_W and r.x - lo < hi - r.x) else hi
	return _toward(r.x, goal)


static func _toward(x: int, goal: int) -> int:
	if x > goal + Rules.MOVE / 2:
		return Rules.Action.LEFT
	if x < goal - Rules.MOVE / 2:
		return Rules.Action.RIGHT
	return Rules.Action.NONE


## 每條候選走法都試跑，先用落地好壞排序，再由好到壞驗容錯，後面的不可能更好就停
static func plan_route(r: Rules, daring: int = 100) -> PackedInt64Array:
	var tried: Array = []
	for plan in candidates(r, false):
		var sim: Rules = try_plan(r, plan)
		if sim == null or not _safe_to_stand(sim):
			continue
		tried.append([landing_score(r, sim, daring) + (sim.gems - r.gems) * daring * SUB / 3 + (ITEM_BONUS if sim.items_got > r.items_got else 0), plan])
	tried.sort_custom(func(a, b): return a[0] > b[0])
	var best: PackedInt64Array = []
	var best_score: int = -(1 << 40)
	for t in tried:
		if t[0] + ROBUST_STEPS[-1] * SUB * ROBUST_WEIGHT <= best_score:
			break
		var score: int = t[0] + robust_px(r, t[1]) * SUB * ROBUST_WEIGHT
		if score > best_score:
			best_score = score
			best = t[1]
	return best


## 所有候選走法：從哪邊離開 × 下面 LOOK 層哪塊安全平台 × 中間每層從哪邊繞 × 想落在哪。
## 用落下時間先刷掉飄不到的，剩下的才值得試跑。wide 多試平台兩端（找路檢查用）
static func candidates(r: Rules, wide: bool) -> Array[PackedInt64Array]:
	var lv: Levels = r.levels
	var out: Array[PackedInt64Array] = []
	var first: int = r.on_level + 1 if r.on_plat >= 0 else next_level(r)
	var last: int = maxi(first, r.on_level + 1) + LOOK - 1
	lv.ensure(last)
	var starts: Array = []                        # [從哪邊走出去, 開始飄的 x, 額外能走的距離]
	if r.on_plat < 0:
		# 還在彈簧上面：一次彈不出去就多彈幾次
		starts.append([0, r.x, lv.plat_right[first] - lv.plat_left[first] if first == r.on_level else 0])
	else:
		for side in [-1, 1]:
			var ex: int = exit_x(lv, r.on_plat, side)
			if ex >= Levels.PLAYER_HALF_W and ex <= Levels.WORLD_W - Levels.PLAYER_HALF_W:
				starts.append([side, ex, 0])
		if lv.plat_kind[r.on_plat] == K.FRAGILE:  # 不走出去，等它打開掉下去；打開前先往要去的方向走
			starts.append([0, r.x, (Rules.FRAGILE_TICKS - r.tick + int(r.fragile_at[r.on_plat])) * Rules.MOVE])
	var drift: PackedInt64Array = _drift_steps(r, first, last)
	for tl in range(maxi(first, r.on_level + 1), last + 1):
		var q: int = lv.plat_first[tl]
		if lv.plat_kind[q] == K.SPIKE or r.is_broken(q):
			continue
		for s in starts:
			var steps: PackedInt64Array = drift.slice(0, tl - first + 1)
			steps[0] += s[2]
			# 角色中心有落在平台上就算數（生成保證的落點再往內 12 px），但會盡量往想要的位置靠
			var zone: PackedInt64Array = [lv.plat_left[q], lv.plat_right[q]]
			var found: Array = []
			_detours(r, first, steps, [zone], s[1], found)
			for zones in found:
				for want in _lands(lv, q, tl, s[1], wide):
					_add_plan(r, PackedInt64Array([tl, first, s[0], -1, -1]), steps, zones, s[1], want, out)
	return out


## 一層一層往下掉，每一段時間橫向最多能飄多遠
static func _drift_steps(r: Rules, first: int, last: int) -> PackedInt64Array:
	var out: PackedInt64Array = []
	var y: int = r.feet
	var vy: int = r.vy
	for n in range(first, last + 1):
		var t: int = 0
		while y < r.levels.level_y(n) or vy <= 0:
			vy = mini(vy + Rules.GRAVITY, Rules.VY_MAX)
			y += vy
			t += 1
		out.append(t * Rules.MOVE)
	return out


## 想落在哪：離起點最近的、正中間；輸送帶多看上游那端；史萊姆平台多看幾個（閃開或直接踩）
static func _lands(lv: Levels, q: int, tl: int, from_x: int, wide: bool) -> PackedInt64Array:
	var lo: int = lv.plat_left[q] + LAND_MARGIN
	var hi: int = lv.plat_right[q] - LAND_MARGIN
	var out: PackedInt64Array = [clampi(from_x, lo, hi), (lo + hi) / 2]
	if lv.mob_kind[tl] == Levels.Mob.SLIME:
		out.append_array([lo, (lo * 3 + hi) / 4, (lo + hi * 3) / 4, hi])
	elif wide:
		out.append_array([lo, hi])
	elif lv.plat_kind[q] == K.LEFT:
		out.append(hi)
	elif lv.plat_kind[q] == K.RIGHT:
		out.append(lo)
	return out


## 從落點往上推：中間每一層要嘛從左邊、要嘛從右邊繞過去，算出每層高度時 x 要在哪個區間才接得下去。
## zones[0] 是目前推到的那層，推到第一層而且起點飄得到，就是一種走法
static func _detours(r: Rules, first: int, steps: PackedInt64Array, zones: Array, from_x: int, out: Array) -> void:
	var i: int = steps.size() - zones.size()
	var lo: int = zones[0][0] - steps[i]
	var hi: int = zones[0][1] + steps[i]
	if i == 0:
		if from_x >= lo and from_x <= hi:
			out.append(zones)
		return
	var lv: Levels = r.levels
	var q: int = lv.plat_first[first + i - 1]
	if r.is_broken(q):
		_detours(r, first, steps, [PackedInt64Array([lo, hi])] + zones, from_x, out)
		return
	var gap: int = Rules.FOOT_HALF + (PASS_MARGIN if lv.plat_kind[q] == K.SPIKE else Rules.MOVE)
	var left: int = lv.plat_left[q] - gap
	var right: int = lv.plat_right[q] + gap
	if left >= maxi(lo, Levels.PLAYER_HALF_W):
		_detours(r, first, steps, [PackedInt64Array([lo, mini(hi, left)])] + zones, from_x, out)
	if right <= mini(hi, Levels.WORLD_W - Levels.PLAYER_HALF_W):
		_detours(r, first, steps, [PackedInt64Array([maxi(lo, right), hi])] + zones, from_x, out)


## 把區間變成每層要對準的 x：在走得到的範圍裡，盡早往想落的位置靠
static func _add_plan(r: Rules, head: PackedInt64Array, steps: PackedInt64Array, zones: Array, from_x: int, want: int,
		out: Array[PackedInt64Array]) -> void:
	var plan: PackedInt64Array = head
	var x: int = from_x
	for i in zones.size():
		x = clampi(want, maxi(zones[i][0], x - steps[i]), mini(zones[i][1], x + steps[i]))
		plan.append(x)
	if out.has(plan):
		return
	out.append(plan)
	var tl: int = plan[TARGET]
	if r.levels.item_kind[tl] != Levels.Item.NONE and not r.item_taken.has(tl):
		plan = plan.duplicate()
		plan[ITEM_X] = r.levels.item_x[tl]
		plan[ITEM_Y] = r.levels.item_y[tl]
		out.append(plan)


## 落地後要反應一下才會動，這段時間怪物會走過來
static func _safe_to_stand(sim: Rules) -> bool:
	var k: int = sim.on_level
	if sim.levels.mob_kind[k] == Levels.Mob.NONE or sim.mob_dead.has(k):
		return true
	var s2: Rules = sim.clone()
	for i in STAND_TICKS:
		s2.step(Rules.Action.NONE)
	return s2.hp == sim.hp and s2.helmet == sim.helmet


## 飄的位置偏掉多少還活得下來（像素）：左右各偏 d 都還安全落地才算。手會抖，所以寧可選容錯大的路
static func robust_px(r: Rules, plan: PackedInt64Array) -> int:
	var ok: int = 0
	for d in ROBUST_STEPS:
		for sgn in [-1, 1]:
			var p2: PackedInt64Array = plan.duplicate()
			for i in range(GOALS, p2.size()):
				p2[i] += sgn * d * SUB
			var s2: Rules = try_plan(r, p2)
			if s2 == null or s2.hp_lost > r.hp_lost:
				return ok
		ok = d
	return ok


## 落地好不好：離天花板遠一點好，但太靠近畫面底很危險；翻板站不久、輸送帶下游會被推下去；扣血最糟
static func landing_score(r: Rules, sim: Rules, daring: int = 100) -> int:
	var lv: Levels = sim.levels
	var p: int = lv.plat_first[sim.on_level]
	var depth: int = sim.feet - sim.camera_y
	var score: int = mini(depth, Rules.PLAY_H * 55 / 100)
	if depth > Rules.PLAY_H * 75 / 100:
		score -= (depth - Rules.PLAY_H * 75 / 100) * 4
	if r.dive:                                   # 畫面跟著人，深淺看掉了幾層
		score = (sim.on_level - r.on_level) * daring * SUB
	match lv.plat_kind[p]:
		K.FRAGILE:
			score -= 200 * SUB
		K.LEFT:
			score -= maxi(BELT_ROOM - (sim.x - lv.plat_left[p]), 0)
		K.RIGHT:
			score -= maxi(BELT_ROOM - (lv.plat_right[p] - sim.x), 0)
	if _slime_there(sim) and sim.x != _slime_free_x(sim, sim.x):
		score -= SLIME_SIDE
	score -= absi(sim.x - Levels.WORLD_W / 2) / 8
	score -= (sim.hp_lost - r.hp_lost) * 100000
	return score


## 從這一邊走出去，腳剛好完全離開平台的 x
static func exit_x(lv: Levels, p: int, side: int) -> int:
	if side < 0:
		return lv.plat_left[p] - Rules.SUPPORT_MARGIN - Rules.MOVE
	return lv.plat_right[p] + Rules.SUPPORT_MARGIN + Rules.MOVE


## 在複本上照計畫跑到落在更下面的平台；掉了命或沒往下走就回 null（不會拿命去換路）。
## 寶石升級玩法：試跑到升級會停下來等選卡，拍數不會再動，所以幫複本隨便選一張再繼續
## （以前是看到就停、當成走不通，結果會躲開吃得到寶石的路）。選到愛心補的那條命不算，照樣不准扣血。
## 會吃寶石、踩怪、踩碎尖刺的走法在 build_bot.gd；這裡只保證原本的走法和找路檢查在這個玩法不會卡住
static func try_plan(r: Rules, plan: PackedInt64Array) -> Rules:
	var sim: Rules = r.clone()
	var limit: int = sim.tick + TRY_TICKS
	var hp: int = r.hp
	while sim.hp == hp and sim.on_level == r.on_level and sim.tick < limit:
		if sim.choosing():
			sim.choose(Pick.pick(sim, Pick.Policy.ANY))
			hp = sim.hp
			continue
		sim.step(steer(sim, plan))
	if sim.hp < hp or sim.on_level <= r.on_level:
		return null
	return sim


static func steer(r: Rules, plan: PackedInt64Array) -> int:
	var lv: Levels = r.levels
	var p: int = lv.plat_first[r.on_level]
	var wait: bool = lv.level_y(plan[TARGET]) > r.camera_y + Rules.PLAY_H - WAIT_BOTTOM
	if r.on_plat >= 0 and plan[SIDE] != 0:
		if wait:
			return _hold(r, p)
		var ex: int = exit_x(lv, p, plan[SIDE])
		if r.x > ex:
			return Rules.Action.LEFT
		return Rules.Action.RIGHT if r.x < ex else Rules.Action.NONE
	var n: int = clampi(next_level(r), plan[FROM], plan[TARGET])
	if wait and n == r.on_level:                  # 在彈簧上等：一直彈在中間
		return _toward(r.x, lv.plat_center(p))
	var goal: int = plan[GOALS + n - plan[FROM]]
	if plan[ITEM_X] >= 0 and n == plan[TARGET] and not r.item_taken.has(n) and r.feet < plan[ITEM_Y] + Rules.BODY_H:
		goal = clampi(goal, plan[ITEM_X] - Rules.ITEM_HIT_W + Rules.MOVE, plan[ITEM_X] + Rules.ITEM_HIT_W - Rules.MOVE)   # 擦到就好，不用對準
	return _toward(r.x, goal)


## 站著等：在輸送帶上要逆著走，待在中間；平台上有史萊姆就站到牠走不到的那一側
static func _hold(r: Rules, p: int) -> int:
	var lv: Levels = r.levels
	var c: int = lv.plat_center(p)
	if _slime_there(r):
		var spot: int = _slime_free_x(r, r.x)
		var mx: int = lv.mob_x(r.on_level, r.tick)
		return _toward(r.x, spot) if (mx < r.x) == (mx < spot) else Rules.Action.NONE
	if lv.plat_kind[p] == K.LEFT and r.x < c:
		return Rules.Action.RIGHT
	if lv.plat_kind[p] == K.RIGHT and r.x > c:
		return Rules.Action.LEFT
	return Rules.Action.NONE


static func _slime_there(r: Rules) -> bool:
	return r.levels.mob_kind[r.on_level] == Levels.Mob.SLIME and not r.mob_dead.has(r.on_level)


## 史萊姆走不到的那一側離 x 最近的落腳處
static func _slime_free_x(r: Rules, x: int) -> int:
	var lv: Levels = r.levels
	var k: int = r.on_level
	var p: int = lv.plat_first[k]
	if lv.mob_l[k] + lv.mob_r[k] < lv.plat_left[p] + lv.plat_right[p]:
		return maxi(x, lv.mob_r[k] + Rules.MOB_HIT_W + Rules.MOVE)
	return mini(x, lv.mob_l[k] - Rules.MOB_HIT_W - Rules.MOVE)


## 4 個均勻亂數相加近似常態，只用整數
func _gauss(sd: int) -> int:
	var sum: int = 0
	for i in 4:
		sum += int(_noise.next_u32() % 10000)
	return (sum - 20000) * sd / 5774
