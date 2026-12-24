extends RefCounted
## 規則模組：一局遊戲的全部邏輯，不建任何節點，畫面和模擬測試都呼叫它。
## 每秒固定 60 拍，每拍呼叫一次 step(動作)。鏡頭照難度表往下捲，跟玩家無關。
## 全整數（1 像素 = 16 小單位）、自己寫的方框落地判定，不用引擎物理、不用三角函數。
## 落地判定：這一拍腳從平台頂面上方跨到下方才算，終端速度小於層距，所以不會穿過去。

const Levels := preload("res://scripts/rules/stairs_levels.gd")
const Table := preload("res://scripts/rules/stairs_table.gd")
const K := Levels.Kind

enum Action { NONE, LEFT, RIGHT }
enum Death { NONE, BOTTOM, CEILING, SPIKE, MOB }

const SUB: int = 16
const PLAY_H: int = 1256 * SUB          # 天花板到畫面底死亡線（跟 main.gd PLAY_H 一致）
const BODY_H: int = Levels.BODY_H
const CEIL_HIT: int = 14 * SUB          # 頭碰到天花板尖刺的距離
const GRAVITY: int = Levels.GRAVITY
const VY_MAX: int = Levels.VY_MAX
const MOVE: int = Levels.MOVE
const CONVEYOR: int = 37                # 約 140 px/s：站著不動 0.7 秒左右被推下去，逆著走每秒還能前進 180 px
const SPRING_VY: int = Levels.SPRING_VY
const FOOT_HALF: int = Levels.FOOT_HALF # 腳有碰到平台就算踩到，綠的、尖刺同一套（畫面上裙襬半寬約 15 px）
const SUPPORT_MARGIN: int = FOOT_HALF   # 角色中心超出平台邊緣多少還站得住
const SLAB_H: int = Levels.SLAB_H       # 平台石座多厚，掉落時身體側面會被擋住、不會穿進去
const LIVES: int = 3                    # 三條命，不會補（多米 2026-12-20：要有容錯；以前是一碰就死）。難度表可以改少（lives）：踩怪往下打只有一條
const INVULN_TICKS: int = 90            # 掉一條命後無敵 1.5 秒，夠走下尖刺
const BREATHER_TICKS: int = 90          # 掉一條命後捲動慢下來 1.5 秒，給人看清楚位置
const BREATHER_PERMILLE: int = 250      # 這段時間的捲動速度（千分之幾）
const RESCUE_DEPTH: int = PLAY_H * 35 / 100   # 掉出畫面底還有命：從畫面這個高度往下找一塊安全平台放回來
const KNOCK_DEPTH: int = PLAY_H * 45 / 100    # 撞到天花板尖刺：往下彈到這個高度以下的安全平台，不然馬上又被刺到（多米 2026-12-22）
const DIVE_KNOCK: int = Levels.GAP_Y * 2      # 連續墜落玩法：往下彈至少兩層
const KNOCK_VY: int = VY_MAX            # 往下彈多快
const KNOCK_MARGIN: int = 36 * SUB      # 落點離平台邊緣至少多遠
const FRAGILE_TICKS: int = 21           # 翻板踩上去 0.35 秒翻開
const GEN_AHEAD: int = 2
# 怪物：碰到就死；往下掉、腳還在怪物中線以上就算踩到，踩死後小彈一下
const STOMP_VY: int = -104              # 約彈高 42 px
const MOB_HIT_W: int = Levels.MOB_HIT_W # 公主半寬 15 + 史萊姆半寬 19，只讓 2 px
const BAT_H: int = 27 * SUB
const SLIME_H: int = 27 * SUB
const HEAD_SLACK: int = 8 * SUB         # 頭頂縮一點再算碰到
# 道具
const ITEM_HIT_W: int = 30 * SUB
const ITEM_HIT_H: int = 16 * SUB
const CLOCK_TICKS: int = 300            # 時鐘：5 秒捲動減半
const BOOTS_TICKS: int = 300            # 鐵靴：5 秒踩尖刺沒事、碰到怪物就踩死
const BOOTS_GRACE: int = 45             # 鐵靴到期後的緩衝，免得剛好站在尖刺上就死
const HELMET_INVULN: int = 75           # 頭盔擋掉一次後無敵多久
# 連續墜落玩法（table.dive）：畫面跟著人往下，天花板自己追；一口氣掉過 GLOW_LAYERS 層就發光，
# 發光時落地會把天花板震退、碰到尖刺和怪物會撞碎
const DIVE_VIEW: int = PLAY_H * 35 / 100      # 人停在畫面多高，下面留給人看路
const DIVE_FOLLOW: int = 8                    # 畫面每拍追上差距的幾分之一：掉越快，前方看到的越少
const CEIL_FAR: int = Levels.FIRST_Y          # 天花板最多被甩開多遠
const SLAM_PUSH: int = 260 * SUB              # 發光落地把天花板震退多遠
const GLOW_LAYERS: int = 3
const RUSH_GAIN: int = 16                     # 發光之後每多掉一層，最高速度再快多少
const RUSH_MAX: int = 380                     # 約 1425 px/s
const SMASH_VY: int = -72                     # 撞碎尖刺後往上頓一下，夠看清楚下一層
const FREEZE_TICKS: int = 4                   # 撞碎那一下停格
const CHAIN_TICKS: int = 75                   # 站在平台上多久沒再跳，連續就斷
const CHAIN_MAX: int = 9                      # 加倍最多 1 + 9 = 10 倍
const KILL_SCORE: int = 5
const GEMS_PER_LIFE: int = 50                 # 每 50 顆補一條命，滿血（或只有一條命的玩法）就換成分數

# 踩怪往下打玩法（table.stomp，建立在連續墜落上面）：在空中一直踩怪、不落地，這一串越來越值錢；
# 踩到平台才領獎，領獎前受傷就全沒了
const STRING_BOUNCE: int = -122               # 踩怪彈高約 58 px，在空中約半秒可以挑下一隻
const STRING_HIT_W: int = 40 * SUB            # 從上面踩的時候寬容一點
const STRING_GLOW: int = 3                    # 一串踩到第幾隻開始發光，尖刺也踩得碎
const GLOW_CRUSH: int = 1                     # 一串發光最多踩碎幾塊尖刺，用完火就熄了：不然串越長越安全，要不要落地沒得猶豫
const STRING_POINT: int = 2                   # 一串裡的第 n 隻值 n × 這麼多分
const STRING_TOP: int = 10                    # 第幾隻之後不再加價
const STRING_FREEZE: int = 3                  # 踩到那一下停格

# 休息層的能力（table.rest_every）：掉到哪塊平台就拿哪個，一局有效，同一個可以拿到 POWER_MAX 級
# FLOAT 踩完飄著慢慢掉（天花板等人）、BLAST 踩怪炸碎旁邊的尖刺和史萊姆、
# WIDE 踩得到的範圍變大（每一腳順便把天花板震退一點）、CRUSH 沒發光也踩得碎幾塊尖刺（領獎補一塊、休息層補滿）、
# GEMS 領獎時一隻多給幾顆寶石、SAVE 受傷先擋幾次，這一串也留著；GIFT 是能力都練滿之後的替代品
# 一局最多帶 POWER_KINDS 種：帶滿以後休息層只給手上的升級，每一局才會走出不同的搭配
enum Power { FLOAT, BLAST, WIDE, CRUSH, GEMS, SAVE, GIFT }
const POWER_MAX: int = 4
const POWER_KINDS: int = 3
const FLOAT_G: PackedInt64Array = [GRAVITY, 6, 5, 4, 3]           # 踩完彈起來到落回原高度之間的重力
const FLOAT_VY: PackedInt64Array = [STRING_BOUNCE, -111, -101, -90, -78]   # 高度都壓在 64 px 內：再高會穿過上一層，掉回它的尖刺上
const FLOAT_FALL: PackedInt64Array = [VY_MAX, 215, 190, 170, 150]         # 在空中最快掉多快
const FLOAT_CEIL: PackedInt64Array = [100, 82, 74, 66, 57]        # 飄的時候天花板的速度（百分之幾），剛好抵掉多飄的那幾拍；再慢就怎麼追都追不死
const BLAST_W: int = 110 * SUB                # 爆炸往左右多遠
const BLAST_LEVELS: PackedInt64Array = [0, 2, 2, 3, 4]   # 從怪物那層往下炸到第幾層；幾級就炸幾個，近的先
const WIDE_STEP: int = 22 * SUB               # 每級踩得到的範圍左右各多這麼多
const WIDE_PUSH: int = 28 * SUB               # 大腳每踩一隻，每級把天花板震退多遠
const CRUSH_REFILL: int = 2                   # 踩碎尖刺：一串至少踩幾隻，領獎才補一塊
const GEMS_MORE: int = 2                      # 寶石加倍：每級讓一隻多給幾顆
const SAVE_EVERY: int = 3                     # 護盾：每到第幾個休息層補一次（選到護盾那次一定補）
const GIFT_GEMS: int = 5

var levels: Levels
var tick: int = 0
var camera_y: int = 0
var cam_acc: int = 0
var x: int = 0
var feet: int = 0
var vy: int = 0
var on_plat: int = -1
var on_level: int = 0
var hp: int = LIVES                     # 剩幾條命
var full_hp: int = LIVES                # 這個玩法總共幾條命
var invuln: int = 0
var knock_level: int = -1               # 正在被天花板彈下去，要落在第幾層（-1 = 沒有）
var knock_x: int = 0
var death: int = Death.NONE
var last_hurt: int = Death.NONE
var hp_lost: int = 0
var fragile_at: Dictionary = {}         # 平台編號 -> 第幾拍被踩
var mob_dead: Dictionary = {}           # 層數 -> 第幾拍被踩死
var item_taken: Dictionary = {}         # 層數 -> true
var items_got: int = 0
var kills: int = 0
var helmet: bool = false
var clock_left: int = 0
var boots_left: int = 0
var breather_left: int = 0
var dive: bool = false
var ceil_y: int = 0                     # 天花板在世界的哪裡；原本玩法永遠等於 camera_y
var deepest: int = 0                    # 到過第幾層
var fall_n: int = 0                     # 這次墜落已經穿過幾層，GLOW_LAYERS 以上就發光
var drop_n: int = 0                     # 上次站著到現在總共掉幾層（撞碎不歸零），給紀錄用
var chain: int = 0
var chain_left: int = 0
var best_chain: int = 0
var best_fall: int = 0
var score: int = 0
var gems: int = 0
var stomp: bool = false
var glow_left: int = 0                  # 這一串發光還能踩碎幾塊尖刺
var pot: int = 0                        # 這一串還沒領的分數
var best_pot: int = 0
var big_strings: int = 0                # 領過幾次發光以上的串，量手感用
var powers: PackedInt64Array = [0, 0, 0, 0, 0, 0]   # 每個能力幾級，順序照 Power
var picked: Dictionary = {}             # 休息層 -> 拿了左邊數來第幾塊（0 到 2）
var crush_left: int = 0                 # 沒發光時還能踩碎幾塊尖刺：領獎補一塊、到休息層補滿
var saves_left: int = 0                 # 還能擋幾次傷，每到第 SAVE_EVERY 個休息層補一次，最多存到能力的級數
var soft: bool = false                  # 踩完彈起來、還沒落回原高度
var smashes: int = 0
var freeze_left: int = 0
var smashed: Dictionary = {}            # 平台編號 -> true
var gem_taken: Dictionary = {}          # 寶石編號 -> true
var side_plat: int = -1                 # 這一拍身體側面被哪塊平台擋住（-1 = 沒有），量手感用
var events: Array = []                  # 這一拍發生的事，給畫面做特效；模擬不用看


func _init(shared_levels: Levels, start_level: int = 0) -> void:
	levels = shared_levels
	levels.ensure(start_level + GEN_AHEAD)
	# 測試選樓可能選到尖刺或有史萊姆的那層，往下找乾淨的一般平台開局
	while levels.plat_kind[levels.plat_first[start_level]] != K.NORMAL or levels.mob_kind[start_level] == Levels.Mob.SLIME \
			or levels.is_rest(start_level):
		start_level += 1
		levels.ensure(start_level + GEN_AHEAD)
	camera_y = levels.level_y(start_level) - Levels.FIRST_Y
	on_level = start_level
	on_plat = levels.plat_first[start_level]
	x = levels.plat_center(on_plat)
	feet = levels.level_y(start_level)
	dive = levels.table.dive
	stomp = levels.table.stomp
	full_hp = levels.table.lives
	hp = full_hp
	ceil_y = camera_y
	deepest = start_level
	_ensure_generated()


## 開局就帶著一個能力（衣服給的），1 級、占一個名額
func start_with(id: int) -> void:
	powers[id] = 1
	crush_left = powers[Power.CRUSH]
	saves_left = powers[Power.SAVE]


func clone() -> RefCounted:
	## 複一份往前試跑（模擬玩家前瞻、找路檢查用），不改原本的狀態。樓層資料共用。
	var c: RefCounted = get_script().new(levels, 0)
	c.tick = tick
	c.camera_y = camera_y
	c.cam_acc = cam_acc
	c.x = x
	c.feet = feet
	c.vy = vy
	c.on_plat = on_plat
	c.on_level = on_level
	c.hp = hp
	c.full_hp = full_hp
	c.invuln = invuln
	c.knock_level = knock_level
	c.knock_x = knock_x
	c.death = death
	c.last_hurt = last_hurt
	c.hp_lost = hp_lost
	c.fragile_at = fragile_at.duplicate()
	c.mob_dead = mob_dead.duplicate()
	c.item_taken = item_taken.duplicate()
	c.items_got = items_got
	c.kills = kills
	c.helmet = helmet
	c.clock_left = clock_left
	c.boots_left = boots_left
	c.breather_left = breather_left
	c.ceil_y = ceil_y
	if dive:
		c.deepest = deepest
		c.fall_n = fall_n
		c.drop_n = drop_n
		c.chain = chain
		c.chain_left = chain_left
		c.best_chain = best_chain
		c.best_fall = best_fall
		c.score = score
		c.gems = gems
		c.smashes = smashes
		c.freeze_left = freeze_left
		c.smashed = smashed.duplicate()
		c.gem_taken = gem_taken.duplicate()
		c.pot = pot
		c.glow_left = glow_left
		c.best_pot = best_pot
		c.big_strings = big_strings
		c.powers = powers.duplicate()
		c.picked = picked.duplicate()
		c.crush_left = crush_left
		c.saves_left = saves_left
		c.soft = soft
	return c


func is_over() -> bool:
	return death != Death.NONE


## 分數：鏡頭走過幾層（第 1 樓開始）。直接對到難度表上的位置。
func floor_count() -> int:
	if dive:
		return deepest + 1
	return camera_y / Levels.GAP_Y + 1


## 狀態指紋：比兩局是不是一模一樣
func state_hash() -> int:
	var extra: Array = [pot, best_pot, big_strings, Array(powers), crush_left, saves_left, soft, glow_left] if stomp else []
	return hash([tick, camera_y, cam_acc, x, feet, vy, on_plat, hp, invuln, death, levels.plat_left.size(),
		kills, items_got, helmet, clock_left, boots_left, breather_left, knock_level, ceil_y, score, chain, fall_n, gems] + extra)


func is_broken(p: int) -> bool:
	return smashed.has(p) or fragile_at.has(p) and tick - int(fragile_at[p]) >= FRAGILE_TICKS


func _ensure_generated() -> void:
	var bottom_level: int = (camera_y + PLAY_H - Levels.FIRST_Y) / Levels.GAP_Y
	levels.ensure(maxi(bottom_level, 0) + GEN_AHEAD + (Levels.TRAIL_MAX if dive else 0))


func _supported(p: int) -> bool:
	return x >= levels.plat_left[p] - SUPPORT_MARGIN and x <= levels.plat_right[p] + SUPPORT_MARGIN


func step(action: int) -> void:
	events.clear()
	if death != Death.NONE:
		return
	if freeze_left > 0:
		freeze_left -= 1
		return
	tick += 1
	if dive:
		_chase()
	else:
		_scroll()
	if knock_level >= 0:
		_knock_down()             # 這段路不能操作、碰到什麼都沒事；無敵和慢捲動落地後才開始倒數
		return
	var old_feet: int = feet
	_move(action)
	_fall()
	_take_items()
	if dive:
		_take_gems()
	_touch_mobs(old_feet)
	_ceiling()
	_stand_on_spike()
	if stomp and on_plat >= 0 and chain > 0:      # 放在受傷判定後面：踩到尖刺就領不到
		_bank()
	_count_down()
	if feet - BODY_H > camera_y + PLAY_H:
		_fall_out()
	if hp <= 0:
		death = last_hurt


func _count_down() -> void:
	if chain_left > 0 and on_plat >= 0:
		chain_left -= 1
		if chain_left == 0:
			events.append(["chain_end", chain])
			chain = 0
	if invuln > 0:
		invuln -= 1
	if breather_left > 0:
		breather_left -= 1
	if clock_left > 0:
		clock_left -= 1
	if boots_left > 0:
		boots_left -= 1
		if boots_left == 0:
			invuln = maxi(invuln, BOOTS_GRACE)


## 無敵時間一過還賴在尖刺上：再扣一次
func _stand_on_spike() -> void:
	if on_plat >= 0 and levels.plat_kind[on_plat] == K.SPIKE and boots_left == 0:
		_hurt(Death.SPIKE)


## 掉出畫面底：一定扣一條命（頭盔、無敵都不擋），還有命就放回畫面裡的安全平台
func _fall_out() -> void:
	hp -= 1
	hp_lost += 1
	last_hurt = Death.BOTTOM
	events.append(["hurt", Death.BOTTOM])
	if hp <= 0:
		return
	var k: int = _safe_level(RESCUE_DEPTH)
	var p: int = _plat_near(k, x)
	x = levels.plat_center(p)
	invuln = INVULN_TICKS
	breather_left = BREATHER_TICKS
	_land(p, k, levels.level_y(k))        # 當成剛落地：彈簧會彈、翻板會開始倒數
	events.append(["rescue", p])


## 從畫面 depth 那個高度往下找落腳處：4 層內先找沒有史萊姆的一般平台（再低就太靠近畫面底），
## 沒有就用最上面那塊不是尖刺、還沒翻開的
func _safe_level(depth: int) -> int:
	var first: int = maxi((camera_y + depth - Levels.FIRST_Y + Levels.GAP_Y - 1) / Levels.GAP_Y, 0)
	levels.ensure(first + 6)
	var spare: int = -1
	for k in range(first, first + 6):
		var p: int = levels.plat_first[k]
		if k < first + 4 and levels.plat_kind[p] == K.NORMAL and (levels.mob_kind[k] != Levels.Mob.SLIME or mob_dead.has(k)):
			return k
		if spare < 0 and levels.plat_kind[p] != K.SPIKE and not is_broken(p):
			spare = k
	return maxi(spare, first)


## 這層離 px 最近、還在的平台（休息層有三塊，其他層只有一塊）
func _plat_near(k: int, px: int) -> int:
	var best: int = levels.plat_first[k]
	for p in range(best + 1, best + levels.plat_count[k]):
		if is_broken(best) or not is_broken(p) and absi(levels.plat_center(p) - px) < absi(levels.plat_center(best) - px):
			best = p
	return best


## 身體碰得到的只有附近兩三層
func _near_levels() -> Array:
	var k: int = (feet - Levels.FIRST_Y) / Levels.GAP_Y
	return range(maxi(k - 1, 0), mini(k + 3, levels.generated_count()))


func _take_items() -> void:
	for k in _near_levels():
		var kind: int = levels.item_kind[k]
		if kind == Levels.Item.NONE or item_taken.has(k):
			continue
		var iy: int = levels.item_y[k]
		if absi(x - levels.item_x[k]) > ITEM_HIT_W or feet < iy - ITEM_HIT_H or feet - BODY_H > iy + ITEM_HIT_H:
			continue
		item_taken[k] = true
		items_got += 1
		match kind:
			Levels.Item.HELMET:
				helmet = true
			Levels.Item.CLOCK:
				clock_left = CLOCK_TICKS
			Levels.Item.BOOTS:
				boots_left = BOOTS_TICKS
		events.append(["item", k])


func _touch_mobs(old_feet: int) -> void:
	for k in _near_levels():
		var kind: int = levels.mob_kind[k]
		if kind == Levels.Mob.NONE or mob_dead.has(k):
			continue
		var bottom: int = levels.mob_y[k]
		var h: int = BAT_H if kind == Levels.Mob.BAT else SLIME_H
		if feet <= bottom - h or feet - BODY_H + HEAD_SLACK >= bottom:
			continue
		var from_above: bool = feet > old_feet and old_feet <= bottom - h / 2
		if absi(x - levels.mob_x(k, tick)) > (STRING_HIT_W + powers[Power.WIDE] * WIDE_STEP if stomp and from_above else MOB_HIT_W):
			continue
		if from_above or boots_left > 0:
			mob_dead[k] = tick
			kills += 1
			events.append(["stomp", k])
			if stomp:
				if on_plat >= 0:              # 站著（鐵靴）碰死的不算一串
					score += KILL_SCORE
				else:
					_add_string()
					ceil_y = maxi(ceil_y - powers[Power.WIDE] * WIDE_PUSH, feet - _far())
					_blast(k)
			elif dive:
				score += KILL_SCORE * mult()
				if glowing():             # 發光時直接穿過去
					_add_chain()
					continue
				fall_n = 0
			if from_above:
				on_plat = -1
				vy = _bounce_vy() if stomp else STOMP_VY
				feet = bottom - h
		else:
			_hurt(Death.MOB)


func glowing() -> bool:
	if stomp:
		return on_plat < 0 and chain >= STRING_GLOW and glow_left > 0
	return dive and on_plat < 0 and fall_n >= GLOW_LAYERS


## 現在一層算幾分
func mult() -> int:
	if stomp:
		return 1
	return 1 + chain


func _add_chain() -> void:
	chain = mini(chain + 1, CHAIN_MAX)
	chain_left = CHAIN_TICKS
	best_chain = maxi(best_chain, chain)


## 這一串多踩一隻
func _add_string() -> void:
	chain += 1
	best_chain = maxi(best_chain, chain)
	pot += mini(chain, STRING_TOP) * STRING_POINT
	if chain == STRING_GLOW:
		glow_left = GLOW_CRUSH
	freeze_left = STRING_FREEZE


## 踩怪、踩碎尖刺之後往上彈的速度
func _bounce_vy() -> int:
	soft = true
	return FLOAT_VY[powers[Power.FLOAT]]


## 踩死第 k 層的怪物：炸碎旁邊的尖刺和史萊姆，炸到的每個加一點分，不算這一串的隻數（算的話分數會是其他能力的兩倍）。飄著的怪物留著，不然沒東西可以接著踩
func _blast(k: int) -> void:
	if powers[Power.BLAST] == 0:
		return
	var mx: int = levels.mob_x(k, tick)
	var near: Array = []                    # [距離, 是不是史萊姆, 平台編號或層數]
	for j in range(k, mini(k + BLAST_LEVELS[powers[Power.BLAST]], levels.generated_count())):
		var p: int = levels.plat_first[j]
		var down: int = (j - k) * Levels.GAP_Y
		if levels.plat_kind[p] == K.SPIKE and not is_broken(p):
			var gap: int = maxi(maxi(levels.plat_left[p] - mx, mx - levels.plat_right[p]), 0)
			if gap <= BLAST_W:
				near.append([gap + down, 0, p])
		if j != k and levels.mob_kind[j] == Levels.Mob.SLIME and not mob_dead.has(j) and absi(levels.mob_x(j, tick) - mx) <= BLAST_W:
			near.append([absi(levels.mob_x(j, tick) - mx) + down, 1, j])
	near.sort()
	events.append(["boom", k])
	for hit in near.slice(0, powers[Power.BLAST]):
		if hit[1] == 0:
			smashed[hit[2]] = true
			smashes += 1
			events.append(["blast", hit[2]])
		else:
			mob_dead[hit[2]] = tick
			kills += 1
			events.append(["blast_mob", hit[2]])
	pot += mini(near.size(), powers[Power.BLAST]) * STRING_POINT


## 天花板現在最多被甩開多遠
func _far() -> int:
	return levels.table.get_far(deepest) * SUB if stomp else CEIL_FAR


## 天花板停住的地方：休息層和它上面那層跳台
func resting() -> bool:
	return levels.is_rest(deepest) or levels.is_rest(deepest + 1)


## 休息層 k 由左到右三塊平台上的能力。只看 seed 和手上的能力，所以遠遠就看得到、不會變；拿過之後就別再問
func offers(k: int) -> PackedInt64Array:
	var out: PackedInt64Array = []
	var full: bool = Array(powers).filter(func(v): return v > 0).size() >= POWER_KINDS
	for id in levels.power_order(k):
		if powers[id] < POWER_MAX and out.size() < 3 and (powers[id] > 0 or not full):
			out.append(id)
	while out.size() < 3:
		out.append(Power.GIFT)
	return out


## 落在休息層的平台 p：拿走上面的能力，另外兩塊消失
func _pick(p: int, k: int) -> void:
	var first: int = levels.plat_first[k]
	var id: int = offers(k)[p - first]
	picked[k] = p - first
	for q in range(first, first + levels.plat_count[k]):
		if q != p:
			smashed[q] = true
	if id == Power.GIFT:
		for i in GIFT_GEMS:
			_get_gem()
	else:
		powers[id] += 1
	crush_left = powers[Power.CRUSH]
	if id == Power.SAVE or (k + 1) / levels.table.rest_every % SAVE_EVERY == 0:
		saves_left = mini(saves_left + 1, powers[Power.SAVE])
	events.append(["power", p, id, powers[id] if id != Power.GIFT else 0])


## 踩到平台：把這一串領走，天花板照隻數震退
func _bank() -> void:
	events.append(["bank", pot, chain])
	score += pot
	best_pot = maxi(best_pot, pot)
	big_strings += int(chain >= STRING_GLOW)
	ceil_y = maxi(ceil_y - chain * levels.table.get_bank(deepest) * SUB, feet - _far())
	for i in chain * (1 + GEMS_MORE * powers[Power.GEMS]):
		_get_gem()
	if chain >= CRUSH_REFILL:
		crush_left = mini(crush_left + 1, powers[Power.CRUSH])   # 沒踩怪、只是落地不補，不然尖刺永遠傷不到人
	chain = 0
	glow_left = 0
	pot = 0


func _get_gem() -> void:
	gems += 1
	if gems % GEMS_PER_LIFE == 0:
		if hp < full_hp:
			hp += 1
			events.append(["life", 0])
		else:
			score += GEMS_PER_LIFE
			if full_hp == 1:
				events.append(["gem_bonus", 0])


## 連續墜落：畫面跟著人，天花板照難度表的速度往下追，但不會被甩開太遠
func _chase() -> void:
	var speed: int = 500 if clock_left > 0 else 1000
	if breather_left > 0:
		speed = mini(speed, BREATHER_PERMILLE)
	var ticks_per_level: int = levels.table.get_level_ms(deepest) * 60
	cam_acc += Levels.GAP_Y * speed
	var adv: int = cam_acc / ticks_per_level
	cam_acc -= adv * ticks_per_level
	if knock_level < 0 and not resting():
		ceil_y += adv * FLOAT_CEIL[powers[Power.FLOAT]] / 100 if soft or on_plat < 0 else adv
	ceil_y = maxi(ceil_y, feet - _far())
	camera_y += maxi(feet - DIVE_VIEW - camera_y, 0) / DIVE_FOLLOW
	_ensure_generated()


## 穿過或落到第 k 層：新的一層才算分
func _pass_level(k: int) -> void:
	fall_n += 1
	drop_n += 1
	best_fall = maxi(best_fall, drop_n)
	if k > deepest:
		score += (k - deepest) * mult()
		deepest = k


func _smash(p: int, counts: bool = true) -> void:
	smashed[p] = true
	smashes += 1
	if stomp:
		if counts:
			_add_string()
	else:
		_add_chain()
	fall_n = 0
	vy = _bounce_vy() if stomp else SMASH_VY
	freeze_left = FREEZE_TICKS
	events.append(["smash", p])


func _take_gems() -> void:
	for k in _near_levels():
		for id in [k * 2, k * 2 + 1]:
			var gx: int = levels.gem_x[id]
			if gx < 0 or gem_taken.has(id) or absi(x - gx) > ITEM_HIT_W:
				continue
			var gy: int = levels.gem_y(id)
			if feet < gy - ITEM_HIT_H or feet - BODY_H > gy + ITEM_HIT_H:
				continue
			gem_taken[id] = true
			score += mult()
			events.append(["gem", id])
			_get_gem()


func _scroll() -> void:
	var cam_level: int = maxi((camera_y + PLAY_H / 2 - Levels.FIRST_Y) / Levels.GAP_Y, 0)
	var ticks_per_level: int = levels.table.get_level_ms(cam_level) * 60
	var speed: int = 500 if clock_left > 0 else 1000
	if breather_left > 0:
		speed = mini(speed, BREATHER_PERMILLE)
	cam_acc += Levels.GAP_Y * speed
	var adv: int = cam_acc / ticks_per_level
	cam_acc -= adv * ticks_per_level
	camera_y += adv
	ceil_y = camera_y
	_ensure_generated()


func _move(action: int) -> void:
	side_plat = -1
	var old_x: int = x
	if action == Action.LEFT:
		x -= MOVE
	elif action == Action.RIGHT:
		x += MOVE
	if on_plat >= 0:
		match levels.plat_kind[on_plat]:
			K.LEFT:
				x -= CONVEYOR
			K.RIGHT:
				x += CONVEYOR
	x = clampi(x, Levels.PLAYER_HALF_W, Levels.WORLD_W - Levels.PLAYER_HALF_W)
	_block_sides(old_x)
	if on_plat >= 0 and (not _supported(on_plat) or is_broken(on_plat)):
		if is_broken(on_plat):
			events.append(["break", on_plat])
		on_plat = -1
		vy = 0
		fall_n = 0
		drop_n = 0


## 往下掉時身體碰到平台側面會被擋住，貼著邊滑下去，不會從尖刺中間穿過去。
## 剛離開的那塊不擋：平台常疊在正下方，走出去要能馬上往回鑽，不然會被迫貼著它垂直掉（多米 2026-12-19 抱怨過）
## 只擋「從外面進來」：被天花板推下去、從下面彈上來時本來就在平台範圍內，不管
func _block_sides(old_x: int) -> void:
	if on_plat >= 0 or x == old_x:
		return
	var k: int = (feet - Levels.FIRST_Y) / Levels.GAP_Y
	if feet <= Levels.FIRST_Y or k >= levels.generated_count() or k == on_level:
		return
	var ly: int = levels.level_y(k)
	if feet <= ly or feet - BODY_H >= ly + SLAB_H:
		return
	var base: int = levels.plat_first[k]
	for p in range(base, base + levels.plat_count[k]):
		if is_broken(p):
			continue
		var lo: int = levels.plat_left[p] - FOOT_HALF
		var hi: int = levels.plat_right[p] + FOOT_HALF
		if old_x <= lo and x > lo:
			x = lo
			side_plat = p
		elif old_x >= hi and x < hi:
			x = hi
			side_plat = p


func _fall() -> void:
	if on_plat >= 0:
		feet = levels.level_y(on_level)
		return
	var rush: int = 0 if stomp else maxi(fall_n - GLOW_LAYERS, 0) * RUSH_GAIN
	var pull: int = GRAVITY
	if soft:
		pull = FLOAT_G[powers[Power.FLOAT]]
		soft = vy + pull < -FLOAT_VY[powers[Power.FLOAT]]
	var top: int = FLOAT_FALL[powers[Power.FLOAT]] if stomp else VY_MAX
	vy = mini(vy + pull, mini(top + rush, RUSH_MAX))
	var old_feet: int = feet
	feet += vy
	if vy <= 0:
		return
	var k: int = (feet - Levels.FIRST_Y) / Levels.GAP_Y
	var ly: int = levels.level_y(k)
	if k < 0 or k >= levels.generated_count() or old_feet >= ly or feet < ly:
		return
	var base: int = levels.plat_first[k]
	for p in range(base, base + levels.plat_count[k]):
		if not is_broken(p) and _supported(p):
			if (glowing() or crush_left > 0) and levels.plat_kind[p] == K.SPIKE and boots_left == 0:
				var strong: bool = glowing()       # 沒發光就用掉一次「踩碎尖刺」，不算這一串的隻數
				if not strong:
					crush_left -= 1
				elif stomp:
					glow_left -= 1
				_pass_level(k)
				_smash(p, strong)
				if strong and stomp and glow_left == 0:
					events.append(["glow_out", p])
				return
			var slam: bool = glowing()
			if dive and k != on_level:
				_pass_level(k)
			_land(p, k, ly)
			if slam and not stomp:
				_slam(p)
			fall_n = 0
			drop_n = 0
			return
	if dive and k != on_level:
		_pass_level(k)


## 發光落地：把天花板震退
func _slam(p: int) -> void:
	_add_chain()
	ceil_y = maxi(ceil_y - SLAM_PUSH, feet - _far())
	events.append(["slam", p])


func _land(p: int, k: int, ly: int) -> void:
	feet = ly
	vy = 0
	on_plat = p
	on_level = k
	soft = false
	events.append(["land", p])
	if stomp:
		if levels.is_rest(k) and not picked.has(k):
			_pick(p, k)
	match levels.plat_kind[p]:
		K.SPIKE:
			pass          # 扣血在 _stand_on_spike，鐵靴、頭盔都在那裡判斷
		K.SPRING:
			on_plat = -1
			vy = SPRING_VY
			feet -= SUB * 2
			events.append(["spring", p])
		K.FRAGILE:
			if not fragile_at.has(p):
				fragile_at[p] = tick


## 碰到天花板尖刺：扣一條命，還活著就往下彈到安全的地方。
## 以前只推下一層，慢捲動一結束天花板剛好又追上來，等於一路耗到死
func _ceiling() -> void:
	if feet - BODY_H >= ceil_y + CEIL_HIT:
		return
	var saved: bool = saves_left > 0 and invuln == 0
	if saved:
		saves_left -= 1
		events.append(["save", saves_left, Death.CEILING])
	else:
		_hurt(Death.CEILING)
	on_plat = -1
	soft = false
	feet = ceil_y + CEIL_HIT + BODY_H + SUB * 2
	if hp <= 0:
		return
	knock_level = _safe_level(feet - camera_y + DIVE_KNOCK if dive else KNOCK_DEPTH)
	var p: int = _plat_near(knock_level, x)
	knock_x = clampi(x, levels.plat_left[p] + KNOCK_MARGIN, levels.plat_right[p] - KNOCK_MARGIN)
	vy = KNOCK_VY
	if dive and not saved:
		ceil_y -= SLAM_PUSH               # 天花板也往上縮，落地後才有喘息。自動彈開的只往下送兩層，不然怎麼追都追不死


## 直線飛向落點，穿過中間的平台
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
	_land(_plat_near(k, x), k, levels.level_y(k))


func _hurt(source: int) -> void:
	if invuln > 0:
		return
	if saves_left > 0:                    # 擋下來：不扣命，這一串也留著
		saves_left -= 1
		invuln = HELMET_INVULN
		events.append(["save", saves_left, source])
		return
	hp_lost += 1
	if pot > 0:
		events.append(["lost", pot])
	pot = 0
	glow_left = 0
	chain = 0
	chain_left = 0
	fall_n = 0
	if helmet:
		helmet = false
		invuln = HELMET_INVULN
		events.append(["helmet", source])
		return
	hp -= 1
	invuln = INVULN_TICKS
	breather_left = BREATHER_TICKS
	last_hurt = source
	events.append(["hurt", source])
