extends RefCounted
## 規則模組：一局遊戲的全部邏輯，不建任何節點，畫面和模擬測試都呼叫它。
## 每秒固定 60 拍，每拍呼叫一次 step(動作)。鏡頭照難度表往下捲，跟玩家無關。
## 全整數（1 像素 = 16 小單位）、自己寫的方框落地判定，不用引擎物理、不用三角函數。
## 落地判定：這一拍腳從平台頂面上方跨到下方才算，終端速度小於層距，所以不會穿過去。

const Levels := preload("res://scripts/rules/stairs_levels.gd")
const Table := preload("res://scripts/rules/stairs_table.gd")
const Rng := preload("res://scripts/rules/endless_rng.gd")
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

# 寶石升級玩法（table.build）：捲動照原本玩法。吃寶石存經驗，滿了升一級、停下來三選一拿能力
# （choosing()、offers_now()、choose()）。頭上的大嘴一直追著咬，能力分三派，是三種對付牠的方法：
# 餵食（踩小怪餵牠）、扎嘴（踩碎尖刺扎牠）、魔法（吃寶石凍住牠）。每派一個起手（LUNCH、SHARD、ICE）、
# 兩個加強，最多 SKILL_MAX 級；一派三個都拿到就集滿（full）。兩派的起手都有了，會出合體卡
# （SPIKY、FEAST、BRITTLE，只有 1 級）。HEART、GIFT 不是能力：少了血才會出的補血卡、候選不夠三張時補上的寶石袋。
# 規格、事件、畫面要讀的欄位都在 docs/流派設計.md
enum Skill { LUNCH, MUNCH, BURP, SHARD, CROWN, TOOTH, ICE, PULL, HASTE, SPIKY, FEAST, BRITTLE, HEART, GIFT }
enum Flow { FEED, STAB, MAGIC }              # 餵食、扎嘴、魔法
enum Why { NONE, CHEW, CHOKE, SLEEP, ICE, HURT }   # 大嘴為什麼停住：在嚼、噎到、睡著、凍住、被扎痛
enum Fly { MOB, SPIKED, SHARD }              # 正在飛進大嘴的是什麼：小怪、插著刺的小怪、尖刺碎片
enum Soft { NONE, GUM, CROWN }               # 被咬但不扣血的原因：牠沒牙、頭上戴著刺刺皇冠
const SKILL_COUNT: int = 12                   # 有等級的能力幾個（Skill 的前十二個，含合體）
const BASE_COUNT: int = 9                     # 屬於三派的能力幾個（前九個，每三個一派，每派第一個是起手）
const SKILL_MAX: int = 2                      # 三派的能力最多幾級。合體卡只有 1 級，問 max_level(id)
const FLOW_SIZE: int = 3
const COMBO_OF: Dictionary = {                # 合體卡 -> 要先有哪兩個起手
	Skill.SPIKY: [Skill.LUNCH, Skill.SHARD], Skill.FEAST: [Skill.LUNCH, Skill.ICE], Skill.BRITTLE: [Skill.SHARD, Skill.ICE]}
const PICK_STREAM: int = 16                   # 抽三張卡的亂數流（11 到 15 是樓層生成在用）
const ROLL_STREAM: int = 17                   # 寶石雨、牙齒掉在哪的亂數流：第幾次抽就是第幾號，跟樓層、怪物、抽卡無關
const XP_FIRST: int = 8                       # 升第 2 級要吃幾顆
const XP_STEP: int = 5                        # 之後每一級多幾顆
const WEIGHT_MATE: int = 5                    # 抽卡權重，沒拿過的：手上已經有的那一派的加強
const WEIGHT_STARTER: int = 4                 # 別派的起手
const WEIGHT_COMBO: int = 3                   # 合體卡
const WEIGHT_UP: int = 2                      # 沒拿過的不夠三張才輪到：同一招升 2 級
const WEIGHT_HEART: int = 3                   # 沒拿過的不夠三張才輪到：愛心
const HEARTS_MAX: int = 2                     # 一局最多補幾次血
const GIFT_BAG: int = 10                      # 寶石袋給幾顆（只加換衣服的寶石，不加經驗）
const MOB_DROP: int = 1                       # 踩死一隻小怪掉幾顆，沒有能力也掉
const CRUSH_DROP: int = 1                     # 踩碎一塊尖刺掉幾顆
const BUILD_HIT_W: int = 36 * SUB             # 從上面踩小怪的範圍（別的玩法是 32 px）
const BUILD_BOUNCE: int = -112                # 踩完彈高約 49 px
# 大嘴往上退：ceil_y = camera_y - up，退開之後自己慢慢追回來
const UP_MAX: int = 150 * SUB
const UP_DECAY: int = 9                       # 每拍追回多少，每深 UP_DECAY_FLOORS 樓再多 1
const UP_DECAY_FLOORS: int = 25
# 停住的額度：一拍 100 點。停住時用掉，沒停的時候慢慢補，越深補得越慢；用完大嘴不上當（bored）
const STAM_TICK: int = 100
const STAM_MAX: int = 240 * STAM_TICK
const STAM_BACK: PackedInt64Array = [0, 24, 120, 18, 260, 9, 400, 4]   # [樓層, 每拍補幾點, ...]，中間直線補
const STOP_MIN: int = 8                       # 額度剩不到這麼多拍就不上當
# 下面每個陣列的第 0 格是「沒有這個能力」，第 1、2 格是 1、2 級
# 餵食
const FLY_MOB_TICKS: int = 24                 # 小怪飛進嘴裡要幾拍
const LUNCH_TICKS: PackedInt64Array = [0, 60, 80]      # 小怪便當：吃一隻停住幾拍
const EAT_GAP: int = 90                       # 上一隻吃下去這麼多拍內，再餵都算連著餵
const MUNCH_GEMS: PackedInt64Array = [0, 2, 3]         # 吃個不停：連著餵的時候吐幾顆寶石
const MUNCH_TICKS: int = 24                   # 吃個不停：連著餵多嚼幾拍（加在剩下的後面）
const BURP_EVERY: PackedInt64Array = [0, 4, 3]         # 打嗝：餵幾隻打一次
const BURP_BACK: int = 150                    # 打嗝退多少 px
const SLEEP_EVERY: int = 7                    # 餵食集滿：再餵幾隻睡著一次
const SLEEP_TICKS: int = 200
const SLEEP_LEAST: int = 130                  # 額度不夠也至少睡這麼久
const SLEEP_GEMS: int = 6                     # 睡著時從嘴裡掉幾顆
# 扎嘴
const FLY_SHARD_TICKS: int = 16               # 碎片飛進嘴裡要幾拍
const CRUSH_CAP: PackedInt64Array = [0, 1, 2]          # 尖刺回敬：最多存幾次
const CRUSH_FLOORS: PackedInt64Array = [0, 7, 5]       # 尖刺回敬：沒存滿時每下幾樓補 1 次
const STAB_BACK: PackedInt64Array = [75, 75, 95]       # 碎片扎到：退多少 px
const STAB_TICKS: int = 30                    # 碎片扎到：痛得停住幾拍
const CROWN_EVERY: int = 2                    # 刺刺皇冠：踩碎幾塊尖刺補一頂，最多疊到能力的級數
const CROWN_BACK: int = 110                   # 皇冠擋一次咬：退多少 px
const SOFT_INVULN: int = 40                   # 被咬不扣血之後無敵幾拍
const TEETH_MAX: int = 14                     # 牙齒：扎一次掉一顆，慢慢長回來。沒集滿只影響畫面
const TEETH_MIN: int = 3
const TEETH_EVERY: int = 240                  # 幾拍長回一顆
const TEETH_REGROW: int = 6                   # 沒牙的時間過了，先長出幾顆
const TOOTH_HALF: PackedInt64Array = [0, 42 * SUB, 58 * SUB]   # 牙齒平台：半寬
const TOOTH_LIFE: PackedInt64Array = [0, 300, 420]     # 牙齒平台：卡住之後待幾拍
const TOOTH_SPREAD: int = 120                 # 牙齒掉在人左右幾 px 內
const TOOTH_FALL: int = 14 * SUB              # 掉下來每拍多快
const TOOTH_HIT_W: int = 48 * SUB             # 掉下來砸得到的小怪：橫向、直向離多近
const TOOTH_HIT_H: int = 30 * SUB
const GUM_TICKS: int = 360                    # 扎嘴集滿：牙齒掉光幾拍，咬到不痛
const GUM_MORE: int = 60                      # 沒牙的時候再扎一次多幾拍，最多到 GUM_TICKS
const GUM_BITE: int = 150                     # 沒牙的時候咬一口，牙齒早這麼多拍長回來
# 魔法。魔力一顆寶石算 2 份，才放得下「算一半」
const MANA_GEM: int = 2
const MANA_NEED: PackedInt64Array = [5, 4, 3]          # 放一次冰凍要幾顆寶石（看急急魔力幾級）
const ICE_TICKS: PackedInt64Array = [0, 85, 110]       # 冰凍魔法：凍住幾拍
const ICE_LEAST: int = 40                     # 額度不夠也至少凍這麼久
const ICE_STAM: int = 45                      # 額度剩不到這麼多拍就先不放，魔力留著
const ICE_CHEW: int = 25                      # 凍住的時候餵牠：多停幾拍
const PULL_EVERY: int = 25                    # 寶石飛來：凍住時每幾拍飛來一顆
# 合體
const SPIKY_TICKS: int = 95                   # 刺刺便當：噎住幾拍
const SPIKY_BACK: int = 50
const FLY_SPIKED_TICKS: int = 34
const FEAST_MOBS: int = 3                     # 冰鎮大餐：凍住時餵一隻算幾隻
# 掉下來的寶石（吐出來的、睡著掉的、冰炸出來的）：真的往下掉，停在平台上，碰到才吃得到
const LOOSE_MAX: int = 50
const LOOSE_G: int = 5
const LOOSE_VY: int = 130
const LOOSE_WAIT: int = 12                    # 剛噴出來這幾拍還不能吃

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
var pure: bool = false                  # 單純下樓梯：規則跟原本玩法一樣，只差難度表和紀錄分開記
var build: bool = false                 # 寶石升級玩法
var skills: PackedInt64Array = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]   # 每個能力幾級，順序照 Skill 的前十二個
var full: Array[bool] = [false, false, false]   # 這一派集滿了沒，順序照 Flow
var xp: int = 0                         # 這一級已經吃到幾顆
var level: int = 1
var picks_due: int = 0                  # 升級了、還沒選的卡有幾次；大於 0 整局停住等 choose()
var picks_made: int = 0                 # 已經選過幾次
var hearts: int = 0                     # 這局補過幾次血
var crush_from: int = 0                 # 尖刺回敬從第幾樓開始等補充（存滿的時候不算，用掉才開始數）。剩幾次在 crush_left
var hold_left: int = 0                  # 大嘴還要停幾拍；停住的時候畫面不捲
var hold_why: int = Why.NONE            # 為什麼停住
var stam: int = STAM_MAX                # 還能讓牠停多久的額度
var held: int = 0                       # 這局總共停了幾拍，量手感用
var up: int = 0                         # 大嘴往上退開多遠（小單位）
var fly: Array = []                     # 正在飛進大嘴的東西：{kind: Fly, mob: 哪種怪, x, y: 從哪裡起飛, sx, sy: 插上去的刺從哪來, t: 飛了幾拍, total: 幾拍會到}
var loose: Array = []                   # 掉下來、還沒被吃的寶石：{x, y: 中心, vy, t: 幾拍了, on: 停在第幾塊平台，-1 是還在掉}
var extra: Array = []                   # 牙齒平台：{id, x: 中心, half: 半寬, y: 頂面, at: 掉到哪了, drop: 還在掉, life: 還剩幾拍}
var on_tooth: int = -1                  # 站在哪一塊牙齒平台上（它的 id，-1 = 沒有）。這時候 on_plat 是 -1，on_level 不變
var tooth_id: int = 0                   # 上一塊牙齒平台的 id
var fed: int = 0                        # 這局餵了幾隻
var eat_chain: int = 0                  # 連著餵第幾隻
var last_fed: int = -EAT_GAP            # 上一隻是第幾拍吃的
var burp_n: int = 0                     # 離上次打嗝餵了幾隻
var stuffed: int = 0                    # 餵食集滿：離上次睡著餵了幾隻
var crown: int = 0                      # 頭上幾頂刺刺皇冠
var crown_n: int = 0                    # 離上次補皇冠踩碎幾塊尖刺
var teeth: int = TEETH_MAX              # 大嘴剩幾顆牙（給畫面看；咬到痛不痛看 gum_left）
var gum_left: int = 0                   # 還要幾拍牙齒才長回來；大於 0 被咬不扣血
var mana: int = 0                       # 魔力，一顆寶石 MANA_GEM 份，滿的時候是 mana_need()
var rolls: int = 0                      # ROLL_STREAM 抽過幾次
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
	build = levels.table.build
	pure = levels.table.pure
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
	if build:
		c.gems = gems
		c.smashes = smashes
		c.freeze_left = freeze_left
		c.smashed = smashed.duplicate()
		c.gem_taken = gem_taken.duplicate()
		c.crush_left = crush_left
		c.skills = skills.duplicate()
		c.full = full.duplicate()
		c.xp = xp
		c.level = level
		c.picks_due = picks_due
		c.picks_made = picks_made
		c.hearts = hearts
		c.crush_from = crush_from
		c.hold_left = hold_left
		c.hold_why = hold_why
		c.stam = stam
		c.held = held
		c.up = up
		c.fly = fly.duplicate(true)
		c.loose = loose.duplicate(true)
		c.extra = extra.duplicate(true)
		c.on_tooth = on_tooth
		c.tooth_id = tooth_id
		c.fed = fed
		c.eat_chain = eat_chain
		c.last_fed = last_fed
		c.burp_n = burp_n
		c.stuffed = stuffed
		c.crown = crown
		c.crown_n = crown_n
		c.teeth = teeth
		c.gum_left = gum_left
		c.mana = mana
		c.rolls = rolls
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
	var more: Array = [pot, best_pot, big_strings, Array(powers), crush_left, saves_left, soft, glow_left] if stomp else []
	if build:                             # 只有寶石升級玩法多這些欄位，其他玩法的指紋跟以前一樣
		more = [Array(skills), full, xp, level, picks_due, picks_made, hearts, crush_left, crush_from, smashes, freeze_left, gem_taken.size(),
			smashed.size(), hold_left, hold_why, stam, held, up, on_tooth, tooth_id, rolls, fed, eat_chain, last_fed, burp_n, stuffed,
			crown, crown_n, teeth, gum_left, mana, fly, loose, extra]
	return hash([tick, camera_y, cam_acc, x, feet, vy, on_plat, hp, invuln, death, levels.plat_left.size(),
		kills, items_got, helmet, clock_left, boots_left, breather_left, knock_level, ceil_y, score, chain, fall_n, gems] + more)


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
	if choosing():                    # 等選卡：整局停住，不算拍數
		return
	if freeze_left > 0:
		freeze_left -= 1
		return
	tick += 1
	if dive:
		_chase()
	else:
		_scroll()
	if build:
		_move_teeth()
		_move_fly()
		_move_loose()
	if knock_level >= 0:
		_knock_down()             # 這段路不能操作、碰到什麼都沒事；無敵和慢捲動落地後才開始倒數
		return
	var old_feet: int = feet
	_move(action)
	_fall()
	_take_items()
	if dive:
		_take_gems()
	elif build:
		_grab_gems()
	_touch_mobs(old_feet)
	_ceiling()
	_stand_on_spike()
	if stomp and on_plat >= 0 and chain > 0:      # 放在受傷判定後面：踩到尖刺就領不到
		_bank()
	if build:
		_refill_crush()
		_tick_teeth()
		_tick_magic()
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
		if build and _can_crush():        # 無敵時落上來沒踩碎，無敵一過還站著：這時候才踩碎
			_crush(on_plat)
			on_plat = -1
			return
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
	if spare < 0 and build:
		# 寶石升級玩法的尖刺會被踩碎：連能站的都找不到時，至少挑一塊還在的（尖刺也行，放回來有無敵時間走開），
		# 不要放在已經碎掉的平台上，不然一放回來就直接再掉出去、連扣兩條命
		for k in range(first, first + 6):
			if not is_broken(levels.plat_first[k]):
				return k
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
		var reach: int = STRING_HIT_W + powers[Power.WIDE] * WIDE_STEP if stomp and from_above else MOB_HIT_W
		if build and from_above:
			reach = BUILD_HIT_W
		if absi(x - levels.mob_x(k, tick)) > reach:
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
			elif build:
				_mob_loot(k)
			if from_above:
				on_plat = -1
				on_tooth = -1
				vy = _bounce_vy() if stomp else BUILD_BOUNCE if build else STOMP_VY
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
	var packed: bool = Array(powers).filter(func(v): return v > 0).size() >= POWER_KINDS
	for id in levels.power_order(k):
		if powers[id] < POWER_MAX and out.size() < 3 and (powers[id] > 0 or not packed):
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
	if hold_left > 0:                 # 寶石升級玩法：大嘴停住，畫面也跟著不捲
		_hold_tick()
		return
	var cam_level: int = maxi((camera_y + PLAY_H / 2 - Levels.FIRST_Y) / Levels.GAP_Y, 0)
	var ticks_per_level: int = levels.table.get_level_ms(cam_level) * 60
	var speed: int = 500 if clock_left > 0 else 1000
	if breather_left > 0:
		speed = mini(speed, BREATHER_PERMILLE)
	cam_acc += Levels.GAP_Y * speed
	var adv: int = cam_acc / ticks_per_level
	cam_acc -= adv * ticks_per_level
	camera_y += adv
	if build:
		stam = mini(STAM_MAX, stam + Table.lerp_table(STAM_BACK, floor_count()))
		up = maxi(up - UP_DECAY - floor_count() / UP_DECAY_FLOORS, 0)
	ceil_y = camera_y - up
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
	if on_tooth >= 0:
		var o: Dictionary = tooth_at(on_tooth)
		if o.is_empty() or absi(x - o.x) > o.half + SUPPORT_MARGIN:      # 走出去，或時間到牙齒不見了
			if o.is_empty():
				events.append(["tooth_gone", on_tooth])
			on_tooth = -1
			vy = 0


## 往下掉時身體碰到平台側面會被擋住，貼著邊滑下去，不會從尖刺中間穿過去。
## 剛離開的那塊不擋：平台常疊在正下方，走出去要能馬上往回鑽，不然會被迫貼著它垂直掉（多米 2026-12-19 抱怨過）
## 只擋「從外面進來」：被天花板推下去、從下面彈上來時本來就在平台範圍內，不管
func _block_sides(old_x: int) -> void:
	if on_plat >= 0 or on_tooth >= 0 or x == old_x:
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
	if on_tooth >= 0:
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
	if build and _land_on_tooth(old_feet):
		return
	var k: int = (feet - Levels.FIRST_Y) / Levels.GAP_Y
	var ly: int = levels.level_y(k)
	if k < 0 or k >= levels.generated_count() or old_feet >= ly or feet < ly:
		return
	var base: int = levels.plat_first[k]
	for p in range(base, base + levels.plat_count[k]):
		if not is_broken(p) and _supported(p):
			if build and levels.plat_kind[p] == K.SPIKE and _can_crush():
				_crush(p)
				return
			if (glowing() or crush_left > 0 and not build) and levels.plat_kind[p] == K.SPIKE and boots_left == 0:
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
	on_tooth = -1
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
	var at: int = ceil_y                  # 皇冠會把大嘴頂開：人從被咬到的地方彈下去，不跟著嘴往上跳
	var saved: bool = saves_left > 0 and invuln == 0
	if saved:
		saves_left -= 1
		events.append(["save", saves_left, Death.CEILING])
	elif not build or not _soft_bite():
		_hurt(Death.CEILING)
	on_plat = -1
	on_tooth = -1
	soft = false
	feet = at + CEIL_HIT + BODY_H + SUB * 2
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


# ---------- 寶石升級玩法 ----------

## 升級了、在等選卡：這時候 step() 不會動，要先呼叫 choose()
func choosing() -> bool:
	return build and picks_due > 0 and death == Death.NONE


## 升下一級要吃幾顆
func xp_need() -> int:
	return XP_FIRST + XP_STEP * (level - 1)


## 這個能力是哪一派的；合體卡、愛心、寶石袋不屬於哪一派，回傳 -1
static func flow_of(id: int) -> int:
	return id / FLOW_SIZE if id >= 0 and id < BASE_COUNT else -1


static func is_combo(id: int) -> bool:
	return COMBO_OF.has(id)


## 這個能力最多幾級；愛心、寶石袋沒有等級，回傳 0
static func max_level(id: int) -> int:
	return SKILL_MAX if id < BASE_COUNT else 1 if id < SKILL_COUNT else 0


## 這一派拿到幾個能力（0 到 3，不看等級）
func flow_count(flow: int) -> int:
	var n: int = 0
	for i in FLOW_SIZE:
		n += int(skills[flow * FLOW_SIZE + i] > 0)
	return n


## 合體卡可以拿了：兩個起手都有、這張還沒拿過
func combo_ready(id: int) -> bool:
	return skills[id] == 0 and skills[COMBO_OF[id][0]] > 0 and skills[COMBO_OF[id][1]] > 0


## 現在這次升級的三張卡（Skill 代號）。只看 seed、選過幾次、手上的能力、血量和補過幾次血，不存亂數狀態，
## 所以同一局重播、複本上試跑都會抽到一樣的。
## 沒拿過的先出：手上最多的那一派還缺加強就一定有一張，合體條件到了一定有一張，剩下的從其他沒拿過的抽。
## 沒拿過的不夠三張，才輪到升 2 級和愛心；再不夠用寶石袋補
func offers_now() -> PackedInt64Array:
	if picks_made == 0:               # 第一次固定三個起手，等於選一條路開局
		return [Skill.LUNCH, Skill.SHARD, Skill.ICE]
	var rng: Rng = Rng.new(levels.run_seed(), PICK_STREAM * 1000000 + picks_made)
	var out: PackedInt64Array = []
	var fresh: Array = []                 # [代號, 權重]
	var again: Array = []
	var lead: int = -1                    # 有起手、還沒集滿的派裡面拿最多的（一樣多就排前面的）
	for flow in full.size():
		if skills[flow * FLOW_SIZE] > 0 and flow_count(flow) < FLOW_SIZE and (lead < 0 or flow_count(flow) > flow_count(lead)):
			lead = flow
	var must: PackedInt64Array = []
	var combos: PackedInt64Array = []
	for id in SKILL_COUNT:
		if is_combo(id):
			if combo_ready(id):
				combos.append(id)
				fresh.append([id, WEIGHT_COMBO])
		elif skills[id] > 0:
			if skills[id] < SKILL_MAX:
				again.append([id, WEIGHT_UP])
		elif id % FLOW_SIZE == 0:
			fresh.append([id, WEIGHT_STARTER])
		elif skills[id - id % FLOW_SIZE] > 0:       # 加強要先有那一派的起手
			fresh.append([id, WEIGHT_MATE])
			if id / FLOW_SIZE == lead:
				must.append(id)
	if hp < full_hp and hearts < HEARTS_MAX:
		again.append([Skill.HEART, WEIGHT_HEART])
	for sure in [must, combos]:
		if not sure.is_empty():
			out.append(sure[rng.next_u32() % sure.size()])
	fresh = fresh.filter(func(c): return not out.has(c[0]))
	for pool in [fresh, again]:
		while out.size() < 3 and not pool.is_empty():
			var total: int = 0
			for c in pool:
				total += c[1]
			var roll: int = int(rng.next_u32() % total)
			var i: int = 0
			while roll >= pool[i][1]:
				roll -= pool[i][1]
				i += 1
			out.append(pool[i][0])
			pool.remove_at(i)
	for i in range(out.size() - 1, 0, -1):            # 洗牌：一定有的那兩張不要老是在左邊
		var j: int = int(rng.next_u32() % (i + 1))
		var keep: int = out[i]
		out[i] = out[j]
		out[j] = keep
	while out.size() < 3:
		out.append(Skill.GIFT)
	return out


## 選 offers_now() 的第 i 張（0 到 2）。不在選卡時呼叫沒有作用。
## events 會換成這次選卡發生的事（skill、full，和集滿當場發生的 hold、tooth……），下一次 step() 清掉
func choose(i: int) -> void:
	if not choosing():
		return
	events.clear()
	var id: int = offers_now()[clampi(i, 0, 2)]
	picks_due -= 1
	picks_made += 1
	give(id)
	while picks_due > 0 and _all_maxed():     # 剛剛那張把最後一個能力練滿，後面還欠的幾次就不用選了
		picks_due -= 1
		_auto_reward()


## 拿到一張卡：選卡用，測試要帶著能力開局也用這個（合體卡不檢查條件）
func give(id: int) -> void:
	if id == Skill.GIFT:
		gems += GIFT_BAG
		events.append(["skill", id, 0])
		return
	if id == Skill.HEART:
		hearts += 1
		hp = mini(hp + 1, full_hp)
		events.append(["skill", id, 0])
		return
	skills[id] = mini(skills[id] + 1, max_level(id))
	events.append(["skill", id, skills[id]])
	if id == Skill.SHARD:             # 拿到或升級都馬上補 1 次
		crush_left = mini(crush_left + 1, CRUSH_CAP[skills[id]])
		crush_from = floor_count()
	if id == Skill.CROWN:
		crown = mini(crown + 1, skills[id])
	var flow: int = flow_of(id)
	if flow < 0 or full[flow] or flow_count(flow) < FLOW_SIZE:
		return
	full[flow] = true
	events.append(["full", flow])
	match flow:
		Flow.FEED:
			_sleep()
		Flow.STAB:
			gum_left = GUM_TICKS
			teeth = 0
			events.append(["gums", gum_left])
			for i in 3:
				_drop_tooth((150 + 190 * i) * SUB)
		Flow.MAGIC:
			_cast()


## 三派都 2 級、合體都拿了：升級沒有東西可以選
func _all_maxed() -> bool:
	for id in SKILL_COUNT:
		if skills[id] < max_level(id):
			return false
	return true


## 能力都練滿之後的升級：不停下來選卡，少了血直接補一條命（一樣算在 HEARTS_MAX 裡），不然給寶石袋
func _auto_reward() -> void:
	give(Skill.HEART if hp < full_hp and hearts < HEARTS_MAX else Skill.GIFT)


## 入帳：換衣服的寶石和經驗一起加。這個玩法沒有「50 顆補一條命」
func _gain(n: int) -> void:
	gems += n
	xp += n
	while xp >= xp_need():
		xp -= xp_need()
		level += 1
		events.append(["levelup", level])
		if _all_maxed():
			_auto_reward()
		else:
			picks_due += 1


## 小怪或尖刺掉的寶石：直接入帳，不用去撿。at_x、at_y 是從哪裡掉出來的（世界座標），給畫面噴寶石用
func _drop(n: int, at_x: int, at_y: int) -> void:
	events.append(["drop", n, at_x, at_y])
	_gain(n)


func _touches(gx: int, gy: int) -> bool:
	return absi(x - gx) <= ITEM_HIT_W and feet >= gy - ITEM_HIT_H and feet - BODY_H <= gy + ITEM_HIT_H


## 身體碰到的寶石都吃掉：原本擺在那裡的、掉下來的
func _grab_gems() -> void:
	for k in _near_levels():
		for id in [k * 2, k * 2 + 1]:
			if levels.gem_x[id] >= 0 and not gem_taken.has(id) and _touches(levels.gem_x[id], levels.gem_y(id)):
				_take_gem(id)
	for i in range(loose.size() - 1, -1, -1):
		var g: Dictionary = loose[i]
		if g.t > LOOSE_WAIT and _touches(g.x, g.y):
			loose.remove_at(i)
			events.append(["scoop", g.x, g.y, 1])
			_add_mana(1, false)
			_gain(1)


func _take_gem(id: int) -> void:
	var n: int = levels.gem_value(id)
	gem_taken[id] = true
	events.append(["gem", id, n])
	_add_mana(n, id % 2 == 0)
	_gain(n)


## 0 到 n - 1 抽一個。只看 seed 和這局抽過幾次
func _roll(n: int) -> int:
	rolls += 1
	return int(Rng.new(levels.run_seed(), ROLL_STREAM * 1000000 + rolls).next_u32() % n)


## 畫面裡（上下多一層）有哪幾層
func _seen_levels() -> Array:
	return range(maxi((camera_y - Levels.FIRST_Y) / Levels.GAP_Y, 0),
		mini((camera_y + PLAY_H - Levels.FIRST_Y) / Levels.GAP_Y + 2, levels.generated_count()))


func _on_screen(y: int) -> bool:
	return y > camera_y and y < camera_y + PLAY_H - BODY_H


func _alive(k: int) -> bool:
	return levels.mob_kind[k] != Levels.Mob.NONE and not mob_dead.has(k)


func _mob_mid(k: int) -> int:
	return levels.mob_y[k] - (BAT_H if levels.mob_kind[k] == Levels.Mob.BAT else SLIME_H) / 2


## 第 k 層的小怪死了：掉寶石；有小怪便當就飛進大嘴。冰炸死的不飛
func _mob_loot(k: int, eaten: bool = true) -> void:
	var mx: int = levels.mob_x(k, tick)
	var my: int = _mob_mid(k)
	_drop(MOB_DROP, mx, my)
	if eaten and skills[Skill.LUNCH] > 0:
		fly.append({"kind": Fly.MOB, "mob": levels.mob_kind[k], "x": mx, "y": my, "sx": mx, "sy": my, "t": 0, "total": FLY_MOB_TICKS})


# ---------- 大嘴：停住、往上退、咬人 ----------

## 讓大嘴停住 n 拍。more：加在剩下的後面，不然取比較長的。least：額度不夠也一定給的拍數。
## 額度用完牠不上當，回傳 false
func _stop(n: int, why: int, more: bool = false, least: int = 0) -> bool:
	var to: int = mini(hold_left + n if more else n, maxi(stam / STAM_TICK, least))
	if to < STOP_MIN:
		events.append(["bored", why])
		return false
	hold_left = maxi(hold_left, to)
	hold_why = why
	events.append(["hold", hold_left, why])
	return true


func _hold_tick() -> void:
	hold_left -= 1
	held += 1
	stam = maxi(0, stam - STAM_TICK)
	if hold_left > 0:
		return
	var why: int = hold_why
	hold_why = Why.NONE
	events.append(["wake", why])
	if why == Why.ICE and full[Flow.MAGIC]:
		_shatter()


## 大嘴往上退 px 像素
func _back(px: int) -> void:
	up = mini(UP_MAX, up + px * SUB)
	ceil_y = camera_y - up
	events.append(["back", px])


func iced() -> bool:
	return hold_left > 0 and hold_why == Why.ICE


## 被咬到但不扣血：牠沒牙（扎嘴集滿），或頭上有刺刺皇冠
func _soft_bite() -> bool:
	if gum_left > 0:
		gum_left = maxi(1, gum_left - GUM_BITE)      # 一直讓牠咬，牙齒會長得比較快
		events.append(["soft", Soft.GUM])
	elif crown > 0:
		crown -= 1
		events.append(["soft", Soft.CROWN])
		_back(CROWN_BACK)
		_pull_tooth()
	else:
		return false
	invuln = maxi(invuln, SOFT_INVULN)
	return true


## 飛上去的東西到嘴裡了
func _move_fly() -> void:
	for f in fly:
		f.t += 1
		if f.t >= f.total:
			if f.kind == Fly.SHARD:
				_stab()
			else:
				_eat(f.kind == Fly.SPIKED)
	if not fly.is_empty():
		fly = fly.filter(func(f): return f.t < f.total)


# ---------- 餵食 ----------

func _eat(spiky: bool) -> void:
	var ice: bool = iced()
	var n: int = FEAST_MOBS if skills[Skill.FEAST] > 0 and ice else 1
	eat_chain = eat_chain + 1 if hold_left > 0 or tick - last_fed < EAT_GAP else 1
	last_fed = tick
	fed += n
	events.append(["eat", n, int(spiky), eat_chain])
	if spiky:
		_back(SPIKY_BACK)
		_pull_tooth()
	var why: int = Why.ICE if ice else Why.CHOKE if spiky else Why.CHEW
	if skills[Skill.MUNCH] > 0 and eat_chain > 1:
		events.append(["spit", MUNCH_GEMS[skills[Skill.MUNCH]]])
		_rain(MUNCH_GEMS[skills[Skill.MUNCH]], clampi(x, 60 * SUB, Levels.WORLD_W - 60 * SUB), ceil_y + 20 * SUB, 150)
		_stop(MUNCH_TICKS, why, true)
	else:
		_stop(ICE_CHEW if ice else SPIKY_TICKS if spiky else LUNCH_TICKS[maxi(skills[Skill.LUNCH], 1)], why, ice)
	if skills[Skill.BURP] > 0:
		burp_n += n
		if burp_n >= BURP_EVERY[skills[Skill.BURP]]:
			burp_n = 0
			events.append(["burp", BURP_BACK])
			_back(BURP_BACK)
	if full[Flow.FEED]:
		stuffed += n
		if stuffed >= SLEEP_EVERY:
			_sleep()


## 吃撐睡著：停很久，畫面上的寶石全部鬆掉往下掉，嘴裡再掉幾顆
func _sleep() -> void:
	stuffed = 0
	events.append(["sleep", SLEEP_GEMS])
	_stop(SLEEP_TICKS, Why.SLEEP, false, SLEEP_LEAST)
	for id in _seen_gems():
		gem_taken[id] = true
		loose.append({"x": levels.gem_x[id], "y": levels.gem_y(id), "vy": -60, "t": 0, "on": -1})
	_rain(SLEEP_GEMS, Levels.WORLD_W / 2, ceil_y + 30 * SUB, 260)


# ---------- 扎嘴 ----------

## 現在落在尖刺上會不會踩碎。本來就不會受傷的時候（無敵中）不踩碎，也不用掉次數
func _can_crush() -> bool:
	return skills[Skill.SHARD] > 0 and invuln == 0 and (crush_left > 0 or free_crush())


## 脆脆冰刺：凍住的時候踩碎尖刺不用次數
func free_crush() -> bool:
	return skills[Skill.BRITTLE] > 0 and iced()


## 踩碎尖刺平台 p：不扣血，往上頓一下再繼續掉。碎片飛上去扎大嘴；有刺刺便當就改插在最近的小怪身上
func _crush(p: int) -> void:
	if not free_crush():
		crush_left -= 1
	smashed[p] = true
	smashes += 1
	vy = SMASH_VY
	freeze_left = FREEZE_TICKS
	events.append(["smash", p])
	var at: int = clampi(x, levels.plat_left[p], levels.plat_right[p])
	_drop(CRUSH_DROP, at, feet)
	if skills[Skill.CROWN] > 0:
		crown_n += 1
		if crown_n >= CROWN_EVERY:
			crown_n = 0
			if crown < skills[Skill.CROWN]:
				crown += 1
				events.append(["crown", crown])
	var k: int = _nearest_mob() if skills[Skill.SPIKY] > 0 else -1
	if k < 0:
		fly.append({"kind": Fly.SHARD, "mob": Levels.Mob.NONE, "x": at, "y": feet, "sx": at, "sy": feet, "t": 0, "total": FLY_SHARD_TICKS})
		return
	mob_dead[k] = tick
	kills += 1
	var mx: int = levels.mob_x(k, tick)
	events.append(["spiked", k, at, feet])
	fly.append({"kind": Fly.SPIKED, "mob": levels.mob_kind[k], "x": mx, "y": _mob_mid(k), "sx": at, "sy": feet, "t": 0, "total": FLY_SPIKED_TICKS})
	_more_gum()


## 畫面裡離人最近的活小怪在第幾層，沒有就 -1
func _nearest_mob() -> int:
	var best: int = -1
	var best_d: int = 0
	for k in _seen_levels():
		if not _alive(k) or not _on_screen(_mob_mid(k)):
			continue
		var dx: int = levels.mob_x(k, tick) - x
		var dy: int = _mob_mid(k) - feet
		var d: int = dx * dx + dy * dy
		if best < 0 or d < best_d:
			best = k
			best_d = d
	return best


## 碎片扎到嘴
func _stab() -> void:
	var px: int = STAB_BACK[skills[Skill.SHARD]]
	events.append(["stab", px])
	_back(px)
	_stop(STAB_TICKS, Why.ICE if iced() else Why.HURT, iced())
	_pull_tooth()
	_more_gum()


## 扎嘴集滿之後每扎一次，牙齒晚一點長回來；已經長回來的話又掉光
func _more_gum() -> void:
	if full[Flow.STAB]:
		gum_left = mini(GUM_TICKS, gum_left + GUM_MORE)
		teeth = 0


## 掉一顆牙。有牙齒平台就卡在人下面那兩層中間，可以站
func _pull_tooth() -> void:
	if gum_left <= 0:
		teeth = maxi(TEETH_MIN, teeth - 1)
	events.append(["tooth", teeth])
	if skills[Skill.TOOTH] > 0:
		_drop_tooth(x + (_roll(TOOTH_SPREAD * 2 + 1) - TOOTH_SPREAD) * SUB)


func _drop_tooth(at: int) -> void:
	var lv: int = skills[Skill.TOOTH]
	var half: int = TOOTH_HALF[lv]
	var k: int = maxi((feet - Levels.FIRST_Y) / Levels.GAP_Y, on_level) + 1
	tooth_id += 1
	extra.append({"id": tooth_id, "x": clampi(at, half + 6 * SUB, Levels.WORLD_W - half - 6 * SUB), "half": half,
		"y": levels.level_y(k) + Levels.GAP_Y / 2, "at": ceil_y, "drop": true, "life": TOOTH_LIFE[lv]})


## 編號 id 的牙齒平台，沒有就回傳空的
func tooth_at(id: int) -> Dictionary:
	for o in extra:
		if o.id == id:
			return o
	return {}


func _move_teeth() -> void:
	for o in extra:
		if not o.drop:
			o.life -= 1
			continue
		o.at += TOOTH_FALL
		for k in _seen_levels():              # 掉下來順便砸小怪
			if _alive(k) and absi(levels.mob_y[k] - o.at) < TOOTH_HIT_H and absi(levels.mob_x(k, tick) - o.x) < TOOTH_HIT_W:
				mob_dead[k] = tick
				kills += 1
				events.append(["squash", k])
				_mob_loot(k)
		if o.at >= o.y:
			o.at = o.y
			o.drop = false
			events.append(["lodge", o.id])
	if not extra.is_empty():
		extra = extra.filter(func(o): return o.life > 0 and o.y > camera_y)


## 掉下來踩到卡住的牙齒：站上去。不算新的一層，on_level 不變
func _land_on_tooth(old_feet: int) -> bool:
	for o in extra:
		if not o.drop and old_feet < o.y and feet >= o.y and absi(x - o.x) <= o.half + FOOT_HALF:
			feet = o.y
			vy = 0
			on_tooth = o.id
			events.append(["tooth_land", o.id])
			return true
	return false


## 站得穩：在平台上，或在牙齒平台上
func standing() -> bool:
	return on_plat >= 0 or on_tooth >= 0


## 尖刺回敬的次數：沒存滿時每下 CRUSH_FLOORS 樓補 1 次。存滿的時候不算樓層，不然用掉馬上又補回來
func _refill_crush() -> void:
	var lv: int = skills[Skill.SHARD]
	if lv == 0:
		return
	var f: int = floor_count()
	if crush_left >= CRUSH_CAP[lv]:
		crush_from = f
	elif f - crush_from >= CRUSH_FLOORS[lv]:
		crush_left += 1
		crush_from = f
		events.append(["refill", crush_left])


func _tick_teeth() -> void:
	if gum_left > 0:
		gum_left -= 1
		if gum_left == 0:
			teeth = TEETH_REGROW
			events.append(["regrow", teeth])
	elif teeth < TEETH_MAX and tick % TEETH_EVERY == 0:
		teeth += 1


# ---------- 魔法 ----------

## 放一次冰凍要多少魔力（一顆寶石 MANA_GEM 份）
func mana_need() -> int:
	return MANA_NEED[skills[Skill.HASTE]] * MANA_GEM


## 吃到寶石存魔力。凍住的時候不存；寶石飛來 2 級，凍住時算一半。急急魔力：空中的一顆算兩顆
func _add_mana(n: int, air: bool) -> void:
	if skills[Skill.ICE] == 0:
		return
	if not iced():
		mana += n * MANA_GEM * (2 if air and skills[Skill.HASTE] > 0 else 1)
	elif skills[Skill.PULL] > 1:
		mana += n * MANA_GEM / 2
	mana = mini(mana, mana_need())


func _cast() -> void:
	mana = 0
	if _stop(ICE_TICKS[skills[Skill.ICE]], Why.ICE, false, ICE_LEAST):
		events.append(["cast", hold_left])


func _tick_magic() -> void:
	if skills[Skill.ICE] > 0 and mana >= mana_need() and not iced() and stam >= ICE_STAM * STAM_TICK:
		_cast()
	if skills[Skill.PULL] == 0 or not iced() or tick % PULL_EVERY != 0:
		return
	var best: int = -1                    # 高度離人最近的那一顆飛過來，直接吃掉
	for id in _seen_gems():
		if best < 0 or absi(levels.gem_y(id) - feet) < absi(levels.gem_y(best) - feet):
			best = id
	if best >= 0:
		events.append(["pull", best])
		_take_gem(best)


## 畫面上還沒吃的寶石編號
func _seen_gems() -> PackedInt64Array:
	var out: PackedInt64Array = []
	for k in _seen_levels():
		for id in [k * 2, k * 2 + 1]:
			if levels.gem_x[id] >= 0 and not gem_taken.has(id) and _on_screen(levels.gem_y(id)):
				out.append(id)
	return out


## 魔法集滿：冰融化的時候炸開，畫面上的小怪和尖刺全變成寶石。腳下踩著的那塊不炸
func _shatter() -> void:
	events.append(["shatter", floor_count()])
	for k in _seen_levels():
		if _alive(k) and _on_screen(levels.mob_y[k]):
			mob_dead[k] = tick
			kills += 1
			events.append(["shatter_mob", k])
			_rain(1, levels.mob_x(k, tick), levels.mob_y[k] - 20 * SUB, 20)
			_mob_loot(k, false)
		var p: int = levels.plat_first[k]
		if levels.plat_kind[p] == K.SPIKE and not is_broken(p) and on_plat != p and _on_screen(levels.level_y(k)):
			smashed[p] = true
			smashes += 1
			events.append(["shatter_spike", p])
			_rain(2, levels.plat_center(p), levels.level_y(k) - 10 * SUB, 40)


# ---------- 掉下來的寶石 ----------

## 從 (at_x, at_y) 左右 spread 像素內噴 n 顆
func _rain(n: int, at_x: int, at_y: int, spread: int) -> void:
	for i in n:
		if loose.size() >= LOOSE_MAX:
			return
		var gx: int = at_x + (_roll(spread * 2 + 1) - spread) * SUB
		loose.append({"x": clampi(gx, Levels.PLAYER_HALF_W, Levels.WORLD_W - Levels.PLAYER_HALF_W), "y": at_y, "vy": -40 - _roll(60), "t": 0, "on": -1})


func _move_loose() -> void:
	if loose.is_empty():
		return
	for g in loose:
		if g.on >= 0 and not is_broken(g.on):
			continue
		g.on = -1
		g.t += 1
		var old: int = g.y + BODY_H / 2             # 寶石的底，停住時跟平台頂面齊
		g.vy = mini(g.vy + LOOSE_G, LOOSE_VY)
		g.y += g.vy
		var k: int = (g.y + BODY_H / 2 - Levels.FIRST_Y) / Levels.GAP_Y
		if g.vy <= 0 or k < 0 or k >= levels.generated_count():
			continue
		var ly: int = levels.level_y(k)
		var p: int = levels.plat_first[k]
		if old < ly and g.y + BODY_H / 2 >= ly and not is_broken(p) and g.x >= levels.plat_left[p] and g.x <= levels.plat_right[p]:
			g.y = ly - BODY_H / 2
			g.on = p
			g.t = maxi(g.t, LOOSE_WAIT + 1)
	loose = loose.filter(func(g): return g.y < camera_y + PLAY_H and g.y > camera_y - 60 * SUB)
