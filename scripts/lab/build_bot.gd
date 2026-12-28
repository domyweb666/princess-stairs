extends RefCounted
## 寶石升級玩法的模擬玩家。骨架跟 stairs_bot.gd 一樣：落地後等一段反應時間，列出下面幾層的走法，
## 在規則複本上試跑，挑落地好、禁得起手抖的那條。多會四件事：
## 1. 吃寶石：腳下平台的先走去撿；路過的空中寶石順手吃；目標平台上有寶石就落在它旁邊
## 2. 踩怪：把「先踩這隻再落地」當成一種走法，值不值得看複本上掉幾顆、大嘴被拖住多久（_mouth 換成落地深度）
## 3. 尖刺：尖刺回敬有次數（或脆脆冰刺凍住的時候）就把「踩碎穿過去」當成一種走法；牙齒平台當成一塊踏腳石
## 4. 升級：複本試跑到升級，照同一個選卡策略選完繼續跑（選卡看 seed 和選過幾次，複本和本尊會選到同一張）
## 選卡不在 act() 裡，呼叫的人看到 rules.choosing() 要自己 choose(Pick.pick(rules, bot.policy))。
## 人類誤差用 stairs_bot.gd 的三檔數字。沒用真人資料校準，只信方向，不信絕對樓層數。

const Rules := preload("res://scripts/rules/stairs_rules.gd")
const Levels := preload("res://scripts/rules/stairs_levels.gd")
const Rng := preload("res://scripts/rules/endless_rng.gd")
const Bot := preload("res://scripts/lab/stairs_bot.gd")
const Pick := preload("res://scripts/lab/build_pick.gd")
const K := Levels.Kind

const SUB: int = 16
const AGENT_STREAM: int = 82
const CRUSH_IN: int = 16 * SUB          # 想踩碎尖刺：瞄平台內側這麼多
const EDGE_IN: int = 10 * SUB           # 吃完空中的寶石飄回平台：落點離平台邊緣多遠
const MOB_LEAD: int = 6                 # 瞄怪物幾拍後的位置
const GEM_PAY: int = 90 * SUB           # 一顆寶石抵多少落地深度（預設值，可以用 gem_pay 改）
const CROWN_PAY: int = 400 * SUB        # 頭上一頂刺刺皇冠抵多少落地深度：真的沒別的路才拿去擋咬
const FLY_PAY: int = 150 * SUB          # 正在飛進大嘴的一隻小怪、一塊碎片抵多少：到了就會停住
const MANA_PAY: int = 25 * SUB          # 一份魔力抵多少：存滿會凍住
const SPIKE_STAND: int = 300 * SUB      # 落點是尖刺平台（靠無敵站著）：無敵一過就要走，算危險
const FETCH_ROOM: int = 260 * SUB       # 走去撿腳下平台的寶石：撿完頭頂離大嘴至少還要這麼遠
const DEAD_END: int = 2000 * SUB         # 落在翻板上、畫面停捲、下面看得到的地方又沒有平台可以接：幾乎一定掉出畫面底
const CALM_LO: int = Rules.PLAY_H * 30 / 100   # 落地後離大嘴不到這麼遠：逃命要緊，寶石不值錢
const CALM_HI: int = Rules.PLAY_H * 50 / 100   # 比這遠才有心情照原價算寶石，中間照比例
const FETCH_SPARE: int = 30             # 撿完到離開平台大概還要幾拍

# 計畫是一串整數：目標層、第一個要對準的層、從哪邊走出去（0 = 不用走）、
# 順路要碰的東西（Way）和它的編號（寶石編號或怪物那一層）、這次手抖偏多少，後面接每一層高度時要對準的 x
enum { TARGET, FROM, SIDE, WAY, WAY_ID, MISS, GOALS }
enum Way { NONE, GEM, MOB }

var react_ticks: int = 0
var sd_sub: int = 0
var policy: int = Pick.Policy.ANY       # 選卡策略：複本試跑到升級時照這個選
var gem_pay: int = GEM_PAY
var _noise: Rng
var _plan: PackedInt64Array = []
var _seen_level: int = -1
var _seen_tooth: int = -1
var _since: int = 0


func _init(tier: String, run_seed: int, pick_policy: int = Pick.Policy.ANY) -> void:
	react_ticks = Bot.TIERS[tier][0]
	sd_sub = Bot.TIERS[tier][1] * SUB
	policy = pick_policy
	_noise = Rng.new(run_seed, AGENT_STREAM)


func act(r: Rules) -> int:
	if r.knock_level >= 0:                       # 被大嘴咬到彈下去，落地前不能操作
		return Rules.Action.NONE
	if r.on_level != _seen_level or r.on_tooth >= 0 and r.on_tooth != _seen_tooth:      # 站上牙齒平台也要重新看路
		_seen_level = r.on_level
		_seen_tooth = r.on_tooth
		_since = r.tick
		_plan = []
	elif not _plan.is_empty() and not r.standing() and Bot.next_level(r) > _plan[TARGET]:
		_since = r.tick                          # 瞄的那塊沒踩到，重新看
		_plan = []
	elif r.vy == Rules.SPRING_VY:                # 又彈回同一塊彈簧：重新對準，不用再反應一次
		_plan = []
		_since = mini(_since, r.tick - react_ticks)
	if _plan.is_empty() and r.tick - _since >= react_ticks:
		var gx: int = fetch_x(r)
		if gx >= 0:
			return Bot._toward(r.x, gx)          # 先把腳下這塊平台上的寶石撿起來，再看路
		_plan = plan_route(r)
		if _plan.is_empty():
			_since = r.tick - react_ticks + 6    # 找不到路，過 0.1 秒再找
		else:
			var miss: int = _gauss(sd_sub)
			_plan[MISS] = miss
			for i in range(GOALS, _plan.size()):
				_plan[i] += miss
	if not _plan.is_empty():
		return steer(r, _plan)
	if r.on_plat >= 0 and r.tick - _since >= react_ticks - 6:
		return Bot._hold(r, r.on_plat)           # 暫時沒路可走
	if r.standing() or Bot.next_level(r) <= r.on_level + 1:
		return Rules.Action.NONE                 # 還沒反應過來：站著、剛被彈起來、翻板剛打開
	return Bot._drift_to_nearest(r)


## 腳下這塊平台上還有寶石（原本就在的、掉下來停住的）、走過去撿也不會被大嘴追到：回傳最近那顆的 x，不然 -1。
## 只在站得住的平台撿（一般、輸送帶），平台上有活的史萊姆就不撿
func fetch_x(r: Rules) -> int:
	if r.on_plat < 0:
		return -1
	var lv: Levels = r.levels
	var kind: int = lv.plat_kind[r.on_plat]
	if kind != K.NORMAL and kind != K.LEFT and kind != K.RIGHT or Bot._slime_there(r):
		return -1
	var id: int = r.on_level * 2 + 1
	var gx: int = -1 if r.gem_taken.has(id) else lv.gem_x[id]
	for g in r.loose:
		if g.on == r.on_plat and (gx < 0 or absi(g.x - r.x) < absi(gx - r.x)):
			gx = g.x
	if gx < 0:
		return -1
	var speed: int = Rules.MOVE - (0 if kind == K.NORMAL else Rules.CONVEYOR)
	var ticks: int = maxi(absi(r.x - gx) / speed + FETCH_SPARE - r.hold_left, 0)     # 大嘴停著的時候不用趕
	if r.feet - Rules.BODY_H - r.ceil_y - _per_tick(r) * ticks < FETCH_ROOM:
		return -1
	return gx


## 畫面現在每拍往下捲多少
static func _per_tick(r: Rules) -> int:
	var cam_level: int = maxi((r.camera_y + Rules.PLAY_H / 2 - Levels.FIRST_Y) / Levels.GAP_Y, 0)
	return Levels.GAP_Y * 1000 / (r.levels.table.get_level_ms(cam_level) * 60)


## 每條候選走法都試跑，先用落地好壞排序，再由好到壞驗容錯，後面的不可能更好就停
func plan_route(r: Rules) -> PackedInt64Array:
	var tried: Array = []
	for plan in candidates(r):
		var sim: Rules = try_plan(r, plan, policy)
		if sim == null or not _safe_to_stand(sim, policy):
			continue
		tried.append([_worth(r, sim), plan, sim.crown])
	tried.sort_custom(func(a, b): return a[0] > b[0])
	var best: PackedInt64Array = []
	var best_score: int = -(1 << 40)
	for t in tried:
		if t[0] + Bot.ROBUST_STEPS[-1] * SUB * Bot.ROBUST_WEIGHT <= best_score:
			break
		var score: int = t[0] + robust_px(r, t[1], t[2], policy) * SUB * Bot.ROBUST_WEIGHT
		if score > best_score:
			best_score = score
			best = t[1]
	return best


## 這條走法值多少：落地好壞照 stairs_bot.gd，加上吃到幾顆寶石（踩怪、踩碎尖刺掉的也算）、大嘴被拖住多少。
## 寶石值多少看落地後離大嘴多遠：快被追上時不值錢，不然會為了踩怪、撿寶石一路被壓著打。
## 寶石袋的 10 顆也會被算進來，只有能力快練滿時才會遇到，不管它
func _worth(r: Rules, sim: Rules) -> int:
	var v: int = Bot.landing_score(r, sim, 100)
	var p: int = sim.levels.plat_first[sim.on_level]
	if sim.levels.plat_kind[p] == K.SPIKE and not sim.is_broken(p):
		v -= SPIKE_STAND
	if sim.levels.plat_kind[p] == K.FRAGILE and sim.hold_left > Rules.FRAGILE_TICKS and not _floor_below(sim):
		v -= DEAD_END
	var calm: int = clampi((sim.feet - sim.ceil_y - CALM_LO) * 100 / (CALM_HI - CALM_LO), 0, 100)
	v += (sim.gems - r.gems) * gem_pay * calm / 100
	return v + _mouth(sim)


## 大嘴被拖住多少，換成落地深度：退開的距離、停住的時間、正要到嘴裡的東西、存著的魔力和皇冠
static func _mouth(sim: Rules) -> int:
	return sim.up / 2 + sim.hold_left * _per_tick(sim) / 2 + sim.fly.size() * FLY_PAY + sim.mana * MANA_PAY + sim.crown * CROWN_PAY


## 大嘴停住的時候，新的平台不會捲進來：腳下這層往下、還在畫面裡的平台，有沒有一塊站得住的
static func _floor_below(sim: Rules) -> bool:
	var lv: Levels = sim.levels
	var k: int = sim.on_level + 1
	while k < lv.generated_count() and lv.level_y(k) < sim.camera_y + Rules.PLAY_H - Bot.WAIT_BOTTOM / 2:
		var q: int = lv.plat_first[k]
		if lv.plat_kind[q] != K.SPIKE and not sim.is_broken(q):
			return true
		k += 1
	return false


## 所有候選走法。跟 stairs_bot.gd 的差別：中間的尖刺可以踩碎穿過去（看尖刺回敬剩幾次）、
## 站在牙齒平台上從它的兩邊走出去、落點多看平台上的寶石、另外加「順路吃空中寶石」「先踩怪」的版本
static func candidates(r: Rules) -> Array[PackedInt64Array]:
	var lv: Levels = r.levels
	var out: Array[PackedInt64Array] = []
	var tooth: Dictionary = r.tooth_at(r.on_tooth) if r.on_tooth >= 0 else {}
	var first: int = r.on_level + 1 if r.on_plat >= 0 else Bot.next_level(r)
	var last: int = maxi(first, r.on_level + 1) + Bot.LOOK - 1
	lv.ensure(last)
	var starts: Array = []                        # [從哪邊走出去, 開始飄的 x, 額外能走的距離]
	if not tooth.is_empty():
		for side in [-1, 1]:
			var ex: int = _tooth_exit(tooth, side)
			if ex >= Levels.PLAYER_HALF_W and ex <= Levels.WORLD_W - Levels.PLAYER_HALF_W:
				starts.append([side, ex, 0])
	elif r.on_plat < 0:
		starts.append([0, r.x, lv.plat_right[lv.plat_first[first]] - lv.plat_left[lv.plat_first[first]] if first == r.on_level else 0])
	else:
		for side in [-1, 1]:
			var ex: int = Bot.exit_x(lv, r.on_plat, side)
			if ex >= Levels.PLAYER_HALF_W and ex <= Levels.WORLD_W - Levels.PLAYER_HALF_W:
				starts.append([side, ex, 0])
		if lv.plat_kind[r.on_plat] == K.FRAGILE and r.fragile_at.has(r.on_plat):
			starts.append([0, r.x, (Rules.FRAGILE_TICKS - r.tick + int(r.fragile_at[r.on_plat])) * Rules.MOVE])
	var crush: int = 0                            # 這一趟最多踩碎幾塊尖刺
	if r.skills[Rules.Skill.SHARD] > 0:
		crush = Bot.LOOK if r.free_crush() else r.crush_left
	var drift: PackedInt64Array = Bot._drift_steps(r, first, last)
	for tl in range(maxi(first, r.on_level + 1), last + 1):
		var q: int = lv.plat_first[tl]
		if r.is_broken(q) or lv.plat_kind[q] == K.SPIKE:
			continue
		for s in starts:
			var steps: PackedInt64Array = drift.slice(0, tl - first + 1)
			steps[0] += s[2]
			var zone: PackedInt64Array = [lv.plat_left[q], lv.plat_right[q]]
			var found: Array = []
			_detours(r, first, steps, [zone], s[1], crush, found)
			for zones in found:
				var head: PackedInt64Array = [tl, first, s[0], Way.NONE, -1, 0]
				var lands: PackedInt64Array = _lands(r, q, tl, s[1])
				for want in lands:
					_add_plan(r, head, steps, zones, s[1], want, out)
				_add_way_plans(r, head, steps, zones, s[1], lands, out)
	return out


## 想落在哪：照 stairs_bot.gd，再加平台上那顆寶石的位置
static func _lands(r: Rules, q: int, tl: int, from_x: int) -> PackedInt64Array:
	var lv: Levels = r.levels
	var out: PackedInt64Array = Bot._lands(lv, q, tl, from_x, false)
	var id: int = tl * 2 + 1
	if lv.gem_x[id] >= 0 and not r.gem_taken.has(id):
		var at: int = clampi(lv.gem_x[id], lv.plat_left[q] + Bot.LAND_MARGIN, lv.plat_right[q] - Bot.LAND_MARGIN)
		if not out.has(at):
			out.append(at)
	return out


## 跟 stairs_bot.gd 的 _detours 一樣從落點往上推，多一種：中間那層是尖刺、尖刺回敬還有次數，就從它上面踩碎穿過去
static func _detours(r: Rules, first: int, steps: PackedInt64Array, zones: Array, from_x: int, crush: int, out: Array) -> void:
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
		_detours(r, first, steps, [PackedInt64Array([lo, hi])] + zones, from_x, crush, out)
		return
	var spike: bool = lv.plat_kind[q] == K.SPIKE
	var gap: int = Rules.FOOT_HALF + (Bot.PASS_MARGIN if spike else Rules.MOVE)
	var left: int = lv.plat_left[q] - gap
	var right: int = lv.plat_right[q] + gap
	if left >= maxi(lo, Levels.PLAYER_HALF_W):
		_detours(r, first, steps, [PackedInt64Array([lo, mini(hi, left)])] + zones, from_x, crush, out)
	if right <= mini(hi, Levels.WORLD_W - Levels.PLAYER_HALF_W):
		_detours(r, first, steps, [PackedInt64Array([maxi(lo, right), hi])] + zones, from_x, crush, out)
	if spike and crush > 0:
		var a: int = maxi(lo, lv.plat_left[q] + CRUSH_IN)
		var b: int = mini(hi, lv.plat_right[q] - CRUSH_IN)
		if a <= b:
			_detours(r, first, steps, [PackedInt64Array([a, b])] + zones, from_x, crush - 1, out)


## 每層要對準的 x：在走得到的範圍裡盡早往 wants 那一層想要的位置靠（-1 = 往最後的落點靠）
static func _goals(head: PackedInt64Array, steps: PackedInt64Array, zones: Array, from_x: int, want: int, wants: PackedInt64Array) -> PackedInt64Array:
	var plan: PackedInt64Array = head.duplicate()
	var x: int = from_x
	for i in zones.size():
		var to: int = wants[i] if i < wants.size() and wants[i] >= 0 else want
		x = clampi(to, maxi(zones[i][0], x - steps[i]), mini(zones[i][1], x + steps[i]))
		plan.append(x)
	return plan


## 基本走法，再加一條「中間幾層順路吃寶石」的：經過的那一側有空中寶石就靠過去，要踩碎的尖刺上有大顆就踩在它旁邊
static func _add_plan(r: Rules, head: PackedInt64Array, steps: PackedInt64Array, zones: Array, from_x: int, want: int,
		out: Array[PackedInt64Array]) -> void:
	var plan: PackedInt64Array = _goals(head, steps, zones, from_x, want, PackedInt64Array())
	if not out.has(plan):
		out.append(plan)
	var lv: Levels = r.levels
	var wants: PackedInt64Array = []
	var any: bool = false
	for i in zones.size() - 1:
		var k: int = head[FROM] + i
		var q: int = lv.plat_first[k]
		var through: bool = zones[i][0] >= lv.plat_left[q] and zones[i][1] <= lv.plat_right[q]   # 這層是踩碎穿過去的
		wants.append(-1)
		for id in [k * 2 + 1, k * 2]:
			var gx: int = lv.gem_x[id]
			if gx < 0 or r.gem_taken.has(id) or (id % 2 == 1) != through:
				continue
			var near: int = clampi(gx, zones[i][0], zones[i][1])
			if absi(near - gx) <= Rules.ITEM_HIT_W - Rules.MOVE:
				wants[i] = near
				any = true
				break
	if any:
		plan = _goals(head, steps, zones, from_x, want, wants)
		if not out.has(plan):
			out.append(plan)


## 順路要碰東西的走法：目標平台旁邊空中的寶石（吃完飄回平台邊緣）、路上每一隻活的怪物（先踩牠再落地）
static func _add_way_plans(r: Rules, head: PackedInt64Array, steps: PackedInt64Array, zones: Array, from_x: int,
		lands: PackedInt64Array, out: Array[PackedInt64Array]) -> void:
	var lv: Levels = r.levels
	var tl: int = head[TARGET]
	var q: int = lv.plat_first[tl]
	var air: int = tl * 2
	if lv.gem_x[air] >= 0 and not r.gem_taken.has(air):
		var h2: PackedInt64Array = head.duplicate()
		h2[WAY] = Way.GEM
		h2[WAY_ID] = air
		var edge: int = lv.plat_left[q] + EDGE_IN if lv.gem_x[air] < lv.plat_left[q] else lv.plat_right[q] - EDGE_IN
		out.append(_goals(h2, steps, zones, from_x, edge, PackedInt64Array()))
	for k in range(head[FROM], tl + 1):
		if lv.mob_kind[k] == Levels.Mob.NONE or r.mob_dead.has(k):
			continue
		var h3: PackedInt64Array = head.duplicate()
		h3[WAY] = Way.MOB
		h3[WAY_ID] = k
		for n in mini(lands.size(), 2):
			out.append(_goals(h3, steps, zones, from_x, lands[n], PackedInt64Array()))


## 落地後要反應一下才會動，這段時間怪物會走過來。皇冠被用掉也算不安全
static func _safe_to_stand(sim: Rules, pick_policy: int) -> bool:
	var k: int = sim.on_level
	if sim.levels.mob_kind[k] == Levels.Mob.NONE or sim.mob_dead.has(k):
		return true
	var s2: Rules = sim.clone()
	for i in Bot.STAND_TICKS:
		if s2.choosing():
			s2.choose(Pick.pick(s2, pick_policy))
		s2.step(Rules.Action.NONE)
	return s2.hp_lost == sim.hp_lost and s2.crown >= sim.crown


## 飄的位置偏掉多少還活得下來（像素）：左右各偏 d 都沒扣血、也沒比原本多用皇冠才算
static func robust_px(r: Rules, plan: PackedInt64Array, crowns: int, pick_policy: int) -> int:
	var ok: int = 0
	for d in Bot.ROBUST_STEPS:
		for sgn in [-1, 1]:
			var p2: PackedInt64Array = plan.duplicate()
			for i in range(MISS, p2.size()):
				p2[i] += sgn * d * SUB
			var s2: Rules = try_plan(r, p2, pick_policy)
			if s2 == null or s2.crown < crowns:
				return ok
		ok = d
	return ok


## 在複本上照計畫跑到落在更下面的平台；掉了命或沒往下走就回 null。
## 試跑到升級：照同一個選卡策略選完繼續（規則在等選卡時 step() 不會動，不選就出不來）
static func try_plan(r: Rules, plan: PackedInt64Array, pick_policy: int) -> Rules:
	var sim: Rules = r.clone()
	var limit: int = sim.tick + Bot.TRY_TICKS
	while sim.hp_lost == r.hp_lost and sim.on_level == r.on_level and sim.tick < limit and not sim.is_over():
		if sim.choosing():
			sim.choose(Pick.pick(sim, pick_policy))
			continue
		sim.step(steer(sim, plan))
	if sim.hp_lost > r.hp_lost or sim.on_level <= r.on_level:
		return null
	return sim


static func steer(r: Rules, plan: PackedInt64Array) -> int:
	var lv: Levels = r.levels
	var p: int = lv.plat_first[r.on_level]
	var wait: bool = lv.level_y(plan[TARGET]) > r.camera_y + Rules.PLAY_H - Bot.WAIT_BOTTOM
	if r.on_plat >= 0 and plan[SIDE] != 0:
		if wait:
			return Bot._hold(r, p)
		var ex: int = Bot.exit_x(lv, p, plan[SIDE])
		if r.x > ex:
			return Rules.Action.LEFT
		return Rules.Action.RIGHT if r.x < ex else Rules.Action.NONE
	if r.on_tooth >= 0:                           # 牙齒平台：要走出去就走出去，不然站著等它不見
		var o: Dictionary = r.tooth_at(r.on_tooth)
		if wait or o.is_empty():
			return Bot._toward(r.x, r.x if o.is_empty() else o.x)
		var to: int = plan[GOALS]
		return Bot._toward(r.x, _tooth_exit(o, plan[SIDE] if plan[SIDE] != 0 else -1 if to < o.x else 1))
	var n: int = clampi(Bot.next_level(r), plan[FROM], plan[TARGET])
	if wait and n == r.on_level:                  # 在彈簧上等：一直彈在中間
		return Bot._toward(r.x, lv.plat_center(p))
	var goal: int = plan[GOALS + n - plan[FROM]]
	if plan[WAY] == Way.GEM:
		var id: int = plan[WAY_ID]
		if id / 2 == n and not r.gem_taken.has(id) and r.feet - Rules.BODY_H <= lv.gem_y(id) + Rules.ITEM_HIT_H:
			var gx: int = lv.gem_x[id] + plan[MISS]
			goal = clampi(goal, gx - Rules.ITEM_HIT_W + Rules.MOVE, gx + Rules.ITEM_HIT_W - Rules.MOVE)   # 擦到就好，不用對準
	elif plan[WAY] == Way.MOB:
		var k: int = plan[WAY_ID]
		if k == n and not r.mob_dead.has(k) and r.feet <= lv.mob_y[k] - Rules.BAT_H / 2:
			goal = lv.mob_x(k, r.tick + MOB_LEAD) + plan[MISS]
	return Bot._toward(r.x, goal)


## 從牙齒平台的這一邊走出去，腳剛好完全離開的 x
static func _tooth_exit(o: Dictionary, side: int) -> int:
	return o.x + side * (o.half + Rules.SUPPORT_MARGIN + Rules.MOVE)


## 4 個均勻亂數相加近似常態，只用整數
func _gauss(sd: int) -> int:
	var sum: int = 0
	for i in 4:
		sum += int(_noise.next_u32() % 10000)
	return (sum - 20000) * sd / 5774
