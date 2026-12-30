extends Node2D
## 公主下樓梯：畫面層。遊戲邏輯全在 scripts/rules/（規則模組），這支只負責
## 收輸入、每拍呼叫 rules.step()、把規則狀態畫出來、做特效。
## 座標換算：螢幕 x = WALL + 規則 x / 16；螢幕 y = ceiling_y + (世界 y − camera_y) / 16。

const Rules := preload("res://scripts/rules/stairs_rules.gd")
const Levels := preload("res://scripts/rules/stairs_levels.gd")
const Table := preload("res://scripts/rules/stairs_table.gd")
const Bot := preload("res://scripts/lab/stairs_bot.gd")
const StompBot := preload("res://scripts/lab/stomp_bot.gd")
const BuildBot := preload("res://scripts/lab/build_bot.gd")
const Audio := preload("res://scripts/audio.gd")
const Ach := preload("res://scripts/achievements.gd")
const Store := preload("res://scripts/save_store.gd")
const Ads := preload("res://scripts/ads.gd")
const FakeAds := preload("res://scripts/ads_fake.gd")
const AdMobAds := preload("res://scripts/ads_admob.gd")
const ResultPage := preload("res://scripts/ui/result_page.gd")
const TitlePage := preload("res://scripts/ui/title_page.gd")
const BadgePage := preload("res://scripts/ui/badge_page.gd")
const OutfitPage := preload("res://scripts/ui/outfit_page.gd")
const Outfits := preload("res://scripts/outfits.gd")
const PowerArt := preload("res://scripts/ui/power_art.gd")
const SkillArt := preload("res://scripts/ui/skill_art.gd")
const PickPage := preload("res://scripts/ui/pick_page.gd")
const BeastArt := preload("res://scripts/ui/beast_art.gd")
const K := Levels.Kind
const SUB := 16.0

const W := 720.0
const WALL := 24.0
const BODY_H := 48.0
const SPRITE_SCALE := 3.0
const PX := 3.0                 # 所有像素圖放大 3 倍
const PLAY_H := 1256.0          # 天花板到死亡線（跟規則模組 PLAY_H 一致）；720x1280 天花板在 24 時剛好到畫面底
const PLAYER_DIR := "res://assets/player/"
## 紅白機風格：全部畫面都是 8x8 磚塊（放大 3 倍 = 24 px），圖集排法見 tools/art/draw_tiles.py
const TILE := 24.0
const TILE_W := 24 * 16                # 一格磚在世界座標裡多寬
const TILESET := "res://assets/tiles/tiles.tres"
const BG_DIR := "res://scenes/bg/"     # 每個主題一張背景地圖（TileMapLayer，可在編輯器裡拼）
const DEAD_SCREEN_AFTER := 0.8      # 死掉後幾秒切到結算頁
const AD_RELEASE := 0.5             # 手指全部離開螢幕後幾秒才放全螢幕廣告：死掉時手指通常還按著
const AD_GIVE_UP := 3.0              # 等手指等太久就這次不放了，不能卡在黑畫面
const AMBIENT_PER_SEC := 0.0          # 背景飄浮粒子，多米 2026-12-17 要背景全黑：關掉
const BG_ROWS := 64                   # 背景地圖高幾格，捲動時上下接起來重複
const DEATH_TEXT := {
	Rules.Death.BOTTOM: "掉下去了！",
	Rules.Death.CEILING: "被天花板尖刺刺到了！",
	Rules.Death.SPIKE: "踩到尖刺了！",
	Rules.Death.MOB: "被怪物碰到了！",
}
const EATEN_TEXT := "被上面的大嘴怪吃掉了！"      # 寶石升級的天花板是怪獸的嘴
const MOUTH_TOP := 72.0             # 最短的螢幕天花板放在這裡（iPhone SE 本來就是這個位置），才看得出是一張嘴
const HOME_BAR := 60.0              # 長螢幕底部留給手機的橫條，天花板往下讓的時候不吃到這一段

# 主題：每過一段樓層換一次背景、牆壁和飄浮粒子
## 主題順序 = TileSet 來源編號（tools/art/build_tileset.gd）
const THEMES := [
	{"id": "castle", "from": 1, "name": "城堡塔樓", "bg_speed": 0.35, "particle": "dust",
		"pc": Color("94b0c2")},
	{"id": "lava", "from": 31, "name": "熔岩深處", "bg_speed": 0.3, "particle": "ember",
		"pc": Color("ef7d57")},
]
## 顏色只用 Sweetie 16（用途分配見 tools/art/draw_tiles.py）
const C_BG := Color("03050c")       # 背景底色 = 城堡磚縫色（draw_tiles.py 的 seam），取代純黑
const C_MOB := Color("ef7d57")      # 踩死怪物的碎屑
const C_ITEM := Color("41a6f6")     # 吃到道具
## 怪物動畫：assets/mobs/<名字>_<格>.png，踩死後用 <名字>_dead（tools/art/draw_mobs.py 產生）
const MOBS := {
	Levels.Mob.BAT: {"name": "bat", "frames": 3, "order": [0, 1, 2, 1], "fps": 10.0},
	Levels.Mob.SLIME: {"name": "slime", "frames": 2, "order": [0, 1], "fps": 5.0},
}
const ITEMS := {
	Levels.Item.HELMET: {"name": "helmet", "text": "頭盔！擋一次死"},
	Levels.Item.CLOCK: {"name": "clock", "text": "時鐘！變慢 5 秒"},
	Levels.Item.BOOTS: {"name": "boots", "text": "鐵靴！踩什麼都不怕"},
}
## 彈簧被踩之後的動畫：[到第幾秒, layout.json 的名字, 第幾格]。壓到底 → 彈過頭 → 半壓 → 回到平時
const SPRING_ANIM := [[0.08, "spring_squash", 0], [0.18, "spring_up", 0], [0.26, "spring_squash", 1], [0.32, "spring_up", 0]]
const PLANK_SHAKE_TICKS := 3        # 翻板警告時幾拍晃一次
const PLANK_SWING_TICKS := 4        # 翻到一半那格停幾拍
const PLANK_OPEN_TICKS := 18        # 翻開後再畫 0.3 秒才消失
const CORPSE_TIME := 0.5            # 踩扁的怪物留多久
const ENDING_TICKS := 90            # 道具剩 1.5 秒開始閃
## 粒子：不透明（壽命到就消失，不淡出）
const C_DUST := Color("94b0c2")     # 落地灰塵
const C_SPRING := Color("ffcd75")   # 彈簧
const C_PLANK := Color("566c86")    # 翻板碎屑
const C_HURT := Color("b13e53")     # 死亡
const C_LOST := Color("ef7d57")     # 這一串沒領到
const LOOT_MAX := 14                # 領獎最多噴幾顆寶石的圖
const LOOT_FLY := 0.45              # 噴出來多久後飛向左上角
const C_GEM := Color("73eff7")      # 寶石
const C_GRASS := Color("a7f070")    # 休息層沒選的那兩塊碎掉
const REST_HINT_AT := 4             # 離休息層幾層時出提示
const RING_TIME := 0.24             # 爆炸圈、擋天花板的圈
const RING_COLS := [Color("f4f4f4"), Color("ffcd75"), Color("ef7d57")]
## 寶石升級玩法
const RESUME_TICKS := 36            # 選完卡停多久才繼續（0.6 秒）：畫面剛亮回來，先讓人看清楚自己在哪
const PICK_DELAY := 15              # 升級後停格幾拍才跳出選卡：先看到是吃了什麼、踩了什麼才升級的
const XP_RIGHT := 486.0             # 經驗條的右緣：再過去是樓層數
const C_WHITE := Color("f4f4f4")
const C_DIM := Color("566c86")      # 用完的次數
const C_OFF := Color("333c57")      # 還沒滿的格子
const C_ICE := Color("73eff7")
const C_FEED := Color("a7f070")
## 大嘴為什麼停住 -> 表情（beast_art.gd 的 why）、嘴下面那條倒數的顏色。順序照 Rules.Why
const WHY_FACE := ["", "chew", "choke", "sleep", "ice", "hurt"]
const WHY_COLS := [Color("f4f4f4"), Color("a7f070"), Color("ef7d57"), Color("ffcd75"), Color("73eff7"), Color("ef7d57")]
const OUCH := ["好痛！", "啊嗚！", "別扎我！"]
const BACK_SPEED := 1100.0          # 大嘴往上退：規則是一拍就到，畫面用這個速度滑上去（px/s）
const BACK_WAIT := {"burp": 0.5, "stab": 0.2, "soft": 0.3, "eat": 0.25}      # 先在原地把表情演完再退，不然臉馬上跑出畫面，看不到牠怎麼了（秒）
const WORD_TIME := 1.0              # 大嘴旁邊的字留多久
const FLASH_TIME := 0.12
const GAUGE_H := 39.0               # 能力列下面那幾條（魔力、打嗝……）一行多高
const TOOTH_OLD := 90               # 牙齒平台剩幾拍開始閃
## 現在踩得碎的尖刺換顏色：平常是金色的刺尖，凍住時（脆脆冰刺）整塊變冰。原圖顏色 -> 新顏色
const SPIKE_GOLD := {"f4f4f4": "ffcd75", "94b0c2": "ef7d57"}
const SPIKE_ICE := {"5d275d": "3b5dc9", "b13e53": "41a6f6", "ef7d57": "73eff7", "ffcd75": "73eff7", "94b0c2": "73eff7", "1a1c2c": "29366f", "333c57": "3b5dc9", "566c86": "41a6f6"}

enum State { TITLE, PLAYING, DEAD }
enum AdStep { NONE, WAIT, SHOWING }     # 死掉之後、結算頁之前的全螢幕廣告

var state := State.TITLE
var H := 1280.0
var ceiling_y := 150.0
var hud_top := 40.0

# 規則
var table: Table
var tables := {}                 # 玩法（Store.MODES）-> 難度表
var rules: Rules
var run_seed := 0
var start_floor := 1             # debug build 才能改
var forced_seed := -1
var total_scroll := 0.0          # 鏡頭走了幾個螢幕像素（背景、牆捲動用）
var floor_count := 0
var anim_t := 0.0
var spring_t := {}               # 彈簧平台編號 -> 被踩之後過了幾秒
var broke_fx := {}               # 已經放過碎屑特效的翻板

# 角色
var pos := Vector2.ZERO          # 腳底中心（螢幕座標）
var facing := 1
var dead_t := 0.0
var dead_vy := 0.0
var cur_action := 0

var sprite: AnimatedSprite2D
var touches := {}                # 觸控 index -> x 座標
var font: FontFile
var lbl_floor: Label

# 主題與特效
var theme_idx := 0
var atlas_tex: Array[Texture2D] = []   # 每個主題的磚塊圖集（畫天花板、深淵用）
var stair_layer: TileMapLayer          # 樓梯＋兩側牆，跟著鏡頭捲
var bg_root: Node2D                    # 背景地圖，慢速捲動
var bg_shown := -1
var lay: Dictionary                    # 圖集排法（assets/tiles/layout.json，draw_tiles.py 產生）
var particles: Array = []
var mob_tex := {}                      # 怪物種類 -> {"live": [各格], "dead": 圖}
var item_tex := {}                     # 道具種類 -> 圖
var corpses: Array = []                # 剛踩扁的怪物：{"tex", "x", "y", "flip", "t"}（世界座標）
var lbl_pickup: Label
var heart_tex: Array[Texture2D] = []   # [還在, 沒了]
var heart_t := 0.0                     # 剛掉的那顆還要閃多久
var pickup_t := 0.0
var ambient_acc := 0.0
var shake := 0.0
var last_milestone := 0
# 連續墜落玩法
var gem_tex: Array[Texture2D] = []
var ghosts: Array = []                 # 發光時的殘影：最近幾拍的世界座標
var hints := {}                        # 第一次玩才有的提示，講過就不再講
var gem_run := 0                       # 連續吃到第幾顆，音越來越高
var gem_run_t := 0.0
var glow_heard := false                # 踩怪連擊：這一串的發光聲播過了
var rest_heard := false                # 踩怪連擊：這個休息層的天花板停住聲播過了
var smash_t := 0.0                    # 踩怪連擊：頭上「踩碎！」還要留多久
var smash_text := ""                  # 「踩碎！」，剛好把火用完就換成「踩碎！火熄了」
var chain_seen := 0                   # 上一拍這一串有幾隻：看踩碎尖刺有沒有算進去
var loot: Array = []                   # 領獎噴出來的寶石：{"p", "v", "t"}
var rings: Array = []                  # 往外擴的圈：{"x", "y"（世界座標）, "r", "t"}
var power_tex := []                    # 能力 -> [亮的圖, 暗的圖]
var debug_powers: PackedStringArray = []   # --powers=2,1,0,3,0,1（順序照 Power），debug build 才有效
var auto_idle := false                 # --idle：自動試玩時完全不按，拍天花板用
var pops: Array = []                   # 飄起來的加分字：{"text", "p", "t", "col"}
var lbl_banner: Label
var banner_t := 0.0
# 寶石升級玩法
var skill_tex := []                    # 能力 -> [亮的圖, 暗的圖]
var gem_big_tex: Array[Texture2D] = [] # 值 3 顆的大寶石
var pick_page: PickPage
var resume_left := 0                   # 選完卡還要停幾拍
var pick_wait := 0                     # 升級後已經停格幾拍
var xp_flash := 0.0                    # 升級了，經驗條還要閃多久
var xp_tick := 0.0                     # 剛吃到寶石，經驗條亮一下
var beast: BeastArt                    # 天花板的怪獸
var mouth_on := false                  # 這一局天花板是怪獸的嘴（標題頁一律是尖刺）
var hold_total := 0                    # 大嘴這一次總共停幾拍（畫倒數用）
var prop_tex := {}                     # 牙齒平台、皇冠、小怪頭上的刺、碎片
var spike_tex := {}                    # "主題_gold"、"主題_ice" -> 換過顏色的尖刺平台
var crown_pic: Sprite2D                # 公主頭上的刺刺皇冠
var flash: TextureRect                 # 結冰、集滿那一下的白色網點
var flash_t := 0.0
var calm := false                      # 手機開了「減少動態效果」：不閃白、寶石升級的畫面不震
var up_show := 0.0                     # 大嘴現在畫在退開多遠的地方（px），慢慢滑到 rules.up
var back_t := 0.0                      # 剛往上退，風的線條還要畫多久
var back_wait := 0.0                   # 還要演多久才開始退
var eat_x := W / 2                     # 上一個飛進嘴裡的東西是從哪裡進去的（螢幕 x）
var word := {}                         # 大嘴講的話，一次一句：{"text", "col", "big", "x", "t", "life"}
var said := {}                         # 不要一直講的話 -> 上次講是什麼時候
var debug_skills: PackedStringArray = []   # --skills=2,1,0,1,0,0,0,0,0,1,0,0（順序照 Skill 前十二個），debug build 才有效
var auto_pick := ""                    # --pick=feed|stab|magic：自動試玩偏選哪一派，沒給就選第一張
var debug_safe := 0.0                  # --safe=108：電腦上假裝有瀏海，debug build 才有效
var auto_secs := 0.0                   # --secs=40：自動試玩玩幾秒就結束，沒給照原本的
var auto_picks := 0                    # 自動試玩：選過幾次卡
var auto_pick_at := 0.0                # 自動試玩：選卡畫面要等到什麼時候才選（先截圖）

var audio: Audio
var store: Store                 # 存檔：最高紀錄、聲音、成就
var save_path := Store.PATH      # 測試可以換成別的檔案
var ach: Ach                     # 這一局的成就計數
var result := {}                 # 這一局的結算
var result_page: ResultPage
var badge_page: BadgePage
var outfit_page: OutfitPage
var title_page: TitlePage
var ads: Ads
var ads_on := true               # 測試可以關掉
var fake_ads: FakeAds            # 只有 debug build 有
var ad_cover: ColorRect          # 等全螢幕廣告時的黑畫面
var ad_step := AdStep.NONE
var ad_wait := 0.0               # 黑畫面開了多久
var ad_free := 0.0               # 手指離開螢幕多久
var show_hitbox := false         # debug build 按 H 開關：把真正的判定範圍畫出來
var autotest := false
var auto_t := 0.0
var shots_done := {}
var bot: RefCounted              # Bot、StompBot 或 BuildBot
var auto_tier := "一般"         # --tier=高手 可以換
var auto_events := {}            # 每種事件第一次發生時截一張圖

func _ready() -> void:
	randomize()
	var args := OS.get_cmdline_user_args()
	autotest = "--autotest" in args
	show_hitbox = "--hitbox" in args
	for a in args:
		if a.begins_with("--start-floor=") and OS.is_debug_build():
			start_floor = maxi(1, int(a.split("=")[1]))
		elif a.begins_with("--seed="):
			forced_seed = int(a.split("=")[1])
		elif a.begins_with("--tier="):
			auto_tier = a.split("=")[1]
		elif a.begins_with("--powers=") and OS.is_debug_build():
			debug_powers = a.split("=")[1].split(",")
		elif a.begins_with("--skills=") and OS.is_debug_build():
			debug_skills = a.split("=")[1].split(",")
		elif a.begins_with("--safe=") and OS.is_debug_build():
			debug_safe = float(a.split("=")[1])
		elif a.begins_with("--pick="):
			auto_pick = a.split("=")[1]
		elif a.begins_with("--secs="):
			auto_secs = float(a.split("=")[1])
		elif a == "--idle":
			auto_idle = true
	if autotest or "--ads=off" in args:
		ads_on = false
	tables = {Store.PURE: Table.load_file("res://data/stairs_pure.json"), "build": Table.load_file("res://data/stairs_build.json"), "classic": Table.load_file("res://data/stairs.json"),
		"dive": Table.load_file("res://data/stairs_dive.json"), "stomp": Table.load_file("res://data/stairs_stomp.json")}
	audio = Audio.new()
	add_child(audio)
	store = Store.new(save_path)
	store.read_only = autotest
	store.load_file(Ach.LIST.map(func(a): return a.id))
	Ach.backfill(store)
	for m in Store.MODES:            # --build、--classic、--dive、--stomp
		if "--" + m in args:
			store.mode = m
	table = tables[store.mode]
	audio.music_on = store.music_on
	audio.sfx_on = store.sfx_on
	if autotest and not "--sound" in args:
		audio.music_on = false
		audio.sfx_on = false
	_load_textures()
	_build_layers()
	_build_sprite()
	_build_hud()
	ads.always = "--ads=always" in args and OS.is_debug_build()
	get_viewport().size_changed.connect(_on_resize)
	_on_resize()
	_reset_world()
	_show_title()
	if autotest and not "--title" in args:
		_start_game()

# ---------- 素材 ----------

func _load_textures() -> void:
	lay = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tiles/layout.json"))
	for t in THEMES:
		atlas_tex.append(load("res://assets/tiles/%s.png" % t.id))
	for kind in MOBS:
		var m: Dictionary = MOBS[kind]
		var live := []
		for i in int(m.frames):
			live.append(load("res://assets/mobs/%s_%d.png" % [m.name, i]))
		mob_tex[kind] = {"live": live, "dead": load("res://assets/mobs/%s_dead.png" % m.name)}
	heart_tex = [load("res://assets/ui/heart.png"), load("res://assets/ui/heart_off.png")]
	gem_tex = [load("res://assets/items/gem.png"), load("res://assets/items/gem_1.png")]
	power_tex = PowerArt.load_tex()
	skill_tex = SkillArt.load_tex()
	beast = BeastArt.new()
	gem_big_tex = [load("res://assets/items/gem_big.png"), load("res://assets/items/gem_big_1.png")]
	for n in ["tooth_1", "tooth_2", "tooth_1_old", "tooth_2_old", "thorns_1", "thorns_2", "mob_spikes", "shards_0", "shards_1"]:
		prop_tex[n] = load("res://assets/beast/%s.png" % n)
	for kind in ITEMS:
		item_tex[kind] = load("res://assets/items/%s.png" % ITEMS[kind].name)

func _build_layers() -> void:
	var ts: TileSet = load(TILESET)
	bg_root = Node2D.new()
	bg_root.scale = Vector2(PX, PX)
	bg_root.z_index = -2
	add_child(bg_root)
	stair_layer = TileMapLayer.new()
	stair_layer.tile_set = ts
	stair_layer.scale = Vector2(PX, PX)
	stair_layer.z_index = -1
	add_child(stair_layer)
	calm = DisplayServer.accessibility_should_reduce_animation() == 1
	# 閃白用網點，不用半透明（會混出調色盤外的顏色）。公主畫在它上面，閃的時候還是看得到自己
	var dots := Image.create(6, 6, false, Image.FORMAT_RGBA8)
	dots.fill_rect(Rect2i(0, 0, 3, 3), C_WHITE)
	dots.fill_rect(Rect2i(3, 3, 3, 3), C_WHITE)
	flash = TextureRect.new()
	flash.texture = ImageTexture.create_from_image(dots)
	flash.stretch_mode = TextureRect.STRETCH_TILE
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.z_index = 4
	flash.visible = false
	add_child(flash)

## 換主題就整張換背景地圖（紅白機沒有淡入淡出）。放兩份上下接，捲動時無縫重複。
func _show_bg(i: int) -> void:
	if i == bg_shown:
		return
	bg_shown = i
	for n in bg_root.get_children():
		n.queue_free()
	var scene: PackedScene = load(BG_DIR + "%s.tscn" % THEMES[i].id)
	for j in 2:
		var inst: Node2D = scene.instantiate()
		inst.position.y = j * BG_ROWS * 8
		bg_root.add_child(inst)

## 對齊美術像素格（3 px），整個畫面的顆粒才會一致
func _snap(v: float) -> float:
	return round(v / PX) * PX

# ---------- 版面 ----------

func _on_resize() -> void:
	H = get_viewport_rect().size.y
	var safe := DisplayServer.get_display_safe_area()
	var screen := DisplayServer.screen_get_size()
	hud_top = 0.0
	if screen.y > 0 and safe.size.y > 0:
		hud_top = max(0.0, safe.position.y * H / float(screen.y))
	hud_top = maxf(hud_top, debug_safe)
	_place_ceiling()
	if lbl_floor:
		for page in [title_page, result_page, badge_page, outfit_page, pick_page]:
			page.layout(H, hud_top)
		ad_cover.size = Vector2(W, H)
		if fake_ads:
			fake_ads.layout(H, hud_top)
		if result_page.ad_h > 0.0:      # 視窗大小變了：重新擺，擠不下就收掉
			if not result_page.fits_banner(result_page.ad_h):
				result_page.ad_h = 0.0
			_update_banner()

## 天花板的位置，還有跟著它走的字。怪獸的臉比尖刺高，長螢幕把底下用不到的高度讓給它，看得到的樓梯不會變少
func _place_ceiling() -> void:
	# 沒有上方黑條：天花板磚帶直接貼在手機安全區下緣（對齊磚格），磚帶佔 [ceiling_y - TILE, ceiling_y)
	ceiling_y = ceil(hud_top / TILE) * TILE + TILE
	if mouth_on:
		var most := maxf(MOUTH_TOP, H - PLAY_H - HOME_BAR)
		ceiling_y = maxf(ceiling_y, floorf(minf(hud_top + BeastArt.FACE_H, most) / TILE) * TILE)
	if lbl_floor:
		# 樓層數直接疊在畫面上：右上角、天花板尖刺下面、牆內側
		lbl_floor.position = Vector2(W - TILE - 12 - 280, ceiling_y + TILE + 6)
		lbl_banner.position = Vector2(0, H * 0.22)
		title_page.stand_y = ceiling_y + Levels.FIRST_Y / SUB
		pick_page.top = _hud_bottom()
		_place_pickup()

## 算分數的玩法右上角有兩行字，提示要再低一點。寶石升級排在能力列、魔力條的下面
func _place_pickup() -> void:
	lbl_pickup.position = Vector2(0, _hud_bottom() + 6.0 if store.mode == "build" else _snap(ceiling_y + TILE * (4 if store.mode in ["classic", Store.PURE] else 6)))
	# 寶石升級集滿時大字和兩行說明一起出來：長螢幕上大字要再低一點才不會疊到
	lbl_banner.position.y = maxf(H * 0.22, lbl_pickup.position.y + 99.0) if store.mode == "build" else H * 0.22

## 愛心、經驗條、手上的能力（寶石升級還有魔力那幾條）這一段的下緣。選卡畫面從這裡往下才蓋暗
func _hud_bottom() -> float:
	var bars := _gauges()
	return _gauge_top() + (0.0 if bars.is_empty() else (bars[-1].row + 1) * GAUGE_H)

func _gauge_top() -> float:
	return _snap(ceiling_y + TILE + 54.0 + 60.0)

## 角色動畫：assets/player/ 每格一張同樣大小的圖，腳底貼齊底邊（tools/art/draw_hero.py 產生）
## 穿戴道具時換整套圖：_h 頭盔、_b 鐵靴、_hb 兩個都有；死亡動畫只有普通版
func _build_sprite() -> void:
	sprite = AnimatedSprite2D.new()
	sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	sprite.z_index = 5
	add_child(sprite)
	crown_pic = Sprite2D.new()
	crown_pic.scale = Vector2(PX, PX)
	crown_pic.centered = false
	crown_pic.z_index = 6
	crown_pic.visible = false
	add_child(crown_pic)
	_dress_sprite()
	sprite.play("idle")

## 換衣服：遊戲裡和結算頁的公主一起換
func _dress() -> void:
	_dress_sprite()
	result_page.dress(store.worn)

func _dress_sprite() -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLAYER_DIR + "meta.json"))
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	var spec := {"idle": [3, true], "run": [10, true], "fall": [6, true], "bounce": [1, false], "dying": [5, false]}
	for anim in spec:
		for wear in ([""] if anim == "dying" else ["", "_h", "_b", "_hb"]):
			var full: String = anim + wear
			frames.add_animation(full)
			frames.set_animation_speed(full, spec[anim][0])
			frames.set_animation_loop(full, spec[anim][1])
			for i in int(meta.frames[anim]):
				frames.add_frame(full, Outfits.tex(store.worn, "%s_%d" % [anim, i], wear))
	var now := sprite.animation
	sprite.sprite_frames = frames
	sprite.offset = Vector2(0, -frames.get_frame_texture("idle", 0).get_height() / 2.0)   # 讓 position 剛好是腳底中心；每套圖不一樣高
	if frames.has_animation(now):
		sprite.play(now)

func _build_hud() -> void:
	# 點陣中文字：俐方體11號（Cubic 11，免費可商用，授權 assets/fonts/Cubic_11_OFL.txt）。
	# 字是 12 像素一格：字級用 36（一點 = 3 px，跟圖同顆粒）或 72（一點 = 6 px），不要用別的。
	font = (load("res://assets/fonts/Cubic_11.ttf") as FontFile).duplicate()
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.hinting = TextServer.HINTING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	lbl_floor = _make_label(36, HORIZONTAL_ALIGNMENT_RIGHT, 280)
	layer.add_child(lbl_floor)
	lbl_banner = _make_label(72, HORIZONTAL_ALIGNMENT_CENTER, W)
	layer.add_child(lbl_banner)
	lbl_pickup = _make_label(36, HORIZONTAL_ALIGNMENT_CENTER, W)
	layer.add_child(lbl_pickup)
	title_page = TitlePage.new()
	result_page = ResultPage.new()
	badge_page = BadgePage.new()
	outfit_page = OutfitPage.new()
	for page in [title_page, result_page, badge_page, outfit_page]:
		page.setup(font)
		layer.add_child(page)
	title_page.setup_art()
	result_page.setup_art(atlas_tex[0])
	outfit_page.setup_art(atlas_tex[0])
	result_page.dress(store.worn)
	result_page.cue.connect(audio.play)
	pick_page = PickPage.new()
	pick_page.setup(font)
	pick_page.setup_art()
	layer.add_child(pick_page)
	ad_cover = ColorRect.new()
	ad_cover.color = C_BG
	ad_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ad_cover.visible = false
	layer.add_child(ad_cover)
	ads = Ads.new()
	add_child(ads)
	ads.closed.connect(_on_ad_closed)
	if not ads_on:
		pass
	elif OS.get_name() == "iOS" or ("--ads=admob" in OS.get_cmdline_user_args() and OS.is_debug_build()):
		var real := AdMobAds.new()
		add_child(real)
		ads.setup(real)
	elif OS.is_debug_build():               # 電腦上試玩用假廣告
		fake_ads = FakeAds.new()
		fake_ads.setup(font)
		layer.add_child(fake_ads)
		ads.setup(fake_ads)

func _make_label(size: int, align: HorizontalAlignment, width: float) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color("f4f4f4"))
	l.add_theme_color_override("font_outline_color", C_BG)
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = align
	l.size = Vector2(width, 100)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

# ---------- 遊戲流程 ----------

func _reset_world() -> void:
	if forced_seed >= 0:
		run_seed = forced_seed
	else:
		run_seed = randi() & 0x7fffffff
	ach = Ach.new()
	table = tables[store.mode]
	var levels := Levels.new(run_seed, table)
	rules = Rules.new(levels, start_floor - 1)
	if rules.stomp and Outfits.start_power(store.worn, run_seed) != Outfits.NO_POWER:
		rules.start_with(Outfits.start_power(store.worn, run_seed))
	if rules.stomp and not debug_powers.is_empty():
		for i in mini(debug_powers.size(), rules.powers.size()):
			rules.powers[i] = clampi(int(debug_powers[i]), 0, Rules.POWER_MAX)
		rules.crush_left = rules.powers[Rules.Power.CRUSH]
		rules.saves_left = rules.powers[Rules.Power.SAVE]
	if rules.build and not debug_skills.is_empty():
		for i in mini(debug_skills.size(), Rules.SKILL_COUNT):
			for n in mini(int(debug_skills[i]), Rules.max_level(i)):
				rules.give(i)
				rules.picks_made += 1                 # 不是第一次升級了，不然三張卡固定是起手
	resume_left = 0
	pick_wait = 0
	xp_flash = 0.0
	xp_tick = 0.0
	hold_total = 0
	up_show = 0.0
	back_t = 0.0
	back_wait = 0.0
	flash_t = 0.0
	word = {}
	said.clear()
	beast.reset()
	if pick_page:
		pick_page.close()
	floor_count = rules.floor_count()
	total_scroll = rules.camera_y / SUB
	spring_t.clear()
	broke_fx.clear()
	theme_idx = _theme_for(floor_count)
	_show_bg(theme_idx)
	particles.clear()
	corpses.clear()
	ghosts.clear()
	pops.clear()
	loot.clear()
	rings.clear()
	smash_t = 0.0
	chain_seen = 0
	gem_run_t = 0.0
	glow_heard = false
	rest_heard = rules.resting()
	pickup_t = 0.0
	heart_t = 0.0
	last_milestone = floor_count / _milestone_every()
	banner_t = 0.0
	shake = 0.0
	dead_vy = 0.0
	cur_action = Rules.Action.NONE
	if lbl_banner:
		lbl_banner.text = ""
		lbl_pickup.text = ""
		_place_pickup()
	pos = _player_screen()
	sprite.position = pos
	sprite.modulate = Color.WHITE
	sprite.play("idle")
	if autotest:
		bot = StompBot.new(auto_tier, run_seed) if rules.stomp else BuildBot.new(auto_tier, run_seed) if rules.build else Bot.new(auto_tier, run_seed)
		if not rules.build:
			bot.bold = 200

func _theme_for(f: int) -> int:
	var want := 0
	for i in THEMES.size():
		if f >= THEMES[i].from:
			want = i
	return want

func _show_title() -> void:
	state = State.TITLE
	mouth_on = false
	_place_ceiling()
	pos = _player_screen()
	lbl_floor.text = ""
	audio.duck(false)
	audio.music("title")
	var notes := PackedStringArray()
	if not table.errors.is_empty():
		notes.append("難度表讀取失敗，不能開始")
		push_error("難度表：" + "、".join(table.errors))
	if store.problem != "":
		notes.append(store.problem)
	if start_floor > 1:
		notes.append("測試：從第 %d 樓開始" % start_floor)
	title_page.show_title(store, "\n".join(notes))

func _start_game() -> void:
	if not table.errors.is_empty():
		return
	mouth_on = store.mode == "build"
	_place_ceiling()
	_reset_world()
	audio.play("start")
	audio.duck(false)
	audio.music(THEMES[theme_idx].id)
	result_page.close()
	result_page.ad_h = 0.0
	ads.hide_banner()
	title_page.close()
	state = State.PLAYING
	hints = {} if (rules.dive or rules.build) and store.top() == 0 else {"start": true, "glow": true, "bank": true}
	_hint("start", "吃寶石升級！" if rules.build else "跳下去踩怪物！" if rules.stomp else "跟著寶石跳下去！")
	var gift := Outfits.start_power(store.worn, run_seed)
	if rules.stomp and gift != Outfits.NO_POWER:
		lbl_pickup.text = "開局帶「%s」！" % PowerArt.title(gift)
		pickup_t = 2.0

func _die() -> void:
	state = State.DEAD
	dead_t = 0.0
	dead_vy = -400.0 if rules.death != Rules.Death.BOTTOM else 0.0
	sprite.play("dying")
	sprite.modulate = Color.WHITE
	sprite.visible = true
	lbl_pickup.text = ""
	pick_page.close()
	resume_left = 0
	banner_t = 0.0   # 里程碑字還在就死掉時要收掉，不然會疊在結算字上
	lbl_banner.text = ""
	shake = 14.0
	audio.slow(false)
	audio.duck(true)
	audio.play("fall" if rules.death == Rules.Death.BOTTOM else "hit")
	_burst(pos - Vector2(0, BODY_H / 2), C_HURT, 12, 240.0, 0.0)
	if rules.dive:
		_finish_dive()
	elif rules.build:
		_finish_build()
	elif start_floor == 1:
		result = ach.finish(rules, store)
		if rules.pure:                  # 沒有寶石可以吃，照樓層給，衣服才換得到
			result.gems = rules.floor_count() * Outfits.FLOOR_GEMS
			store.earn(result.gems)
			result.earned = result.gems
			result.wallet = store.gems
		result.pure = rules.pure
		store.ad_rounds += 1
		store.save()
	else:              # 測試選樓：照樣看得到結算頁，但不算紀錄、不給成就
		result = Ach.new().finish(rules, Store.new())
		result.merge({"pure": rules.pure, "old_best": store.top(), "record": false, "got": []}, true)

## 連續墜落、踩怪連擊只記最高分，不算樓層紀錄。踩怪連擊有自己的一組成就
func _finish_dive() -> void:
	var old: int = store.top()
	var count: bool = start_floor == 1
	result = {"dive": true, "stomp": rules.stomp, "pot": rules.best_pot, "floor": rules.floor_count(), "score": rules.score, "old_best": old, "record": count and rules.score > old,
		"kills": rules.kills, "items": rules.items_got, "seconds": rules.tick / 60, "death": rules.death, "got": [],
		"chain": rules.best_chain, "fall": rules.best_fall, "gems": rules.gems, "smashed": rules.smashes}
	if rules.stomp:
		result.powers = Array(rules.powers)
	if rules.full_hp == 1:
		result.gems += rules.floor_count() * Outfits.FLOOR_GEMS
	if count:
		if rules.stomp:
			store.stomp_best = maxi(old, rules.score)
			result.got = ach.finish_stomp(rules, store)
		else:
			store.dive_best = maxi(old, rules.score)
		store.earn(result.gems)
		result.earned = result.gems     # 目標卡用：這局拿了幾顆、拿完有幾顆
		result.wallet = store.gems
		store.totals.games += 1        # 廣告看總局數
		store.ad_rounds += 1
		store.save()

## 寶石升級只記自己的最高樓層，寶石存進錢包；不動原本玩法的紀錄，也不給成就
func _finish_build() -> void:
	var old: int = store.build_best
	var f: int = rules.floor_count()
	var count: bool = start_floor == 1
	result = {"build": true, "floor": f, "old_best": old, "record": count and f > old, "kills": rules.kills, "items": rules.items_got,
		"seconds": rules.tick / 60, "death": rules.death, "got": [], "level": rules.level, "skills": Array(rules.skills),
		"full": rules.full.duplicate(), "gems": rules.gems}
	if count:
		store.build_best = maxi(old, f)
		store.earn(rules.gems)
		result.earned = rules.gems      # 目標卡用：這局拿了幾顆、拿完有幾顆
		result.wallet = store.gems
		store.totals.games += 1        # 廣告看總局數
		store.ad_rounds += 1
		store.save()

func _milestone_every() -> int:
	return 50 if rules.dive and rules.full_hp > 1 else 10

## 死掉的動畫演完了：該放全螢幕廣告就先放，放完（或不用放）才開結算頁
func _after_death(delta: float) -> void:
	match ad_step:
		AdStep.NONE:
			if start_floor == 1 and ads.full_due(store, result):
				ad_step = AdStep.WAIT
				ad_wait = 0.0
				ad_free = 0.0
				ad_cover.visible = true
			else:
				_show_result(true)
		AdStep.WAIT:
			ad_wait += delta
			ad_free = ad_free + delta if touches.is_empty() else 0.0
			if ad_free >= AD_RELEASE:
				if ads.show_full(store):
					ad_step = AdStep.SHOWING
					audio.hold(true)
				else:
					_show_result(true)
			elif ad_wait >= AD_GIVE_UP:
				_show_result(true)

func _on_ad_closed() -> void:
	if ad_step == AdStep.SHOWING:
		audio.hold(false)
		_show_result(false)

## 橫幅在打開這一刻決定放不放：之後才載到的留給下一局，版面不會突然往下跳
func _show_result(allow_banner: bool) -> void:
	ad_step = AdStep.NONE
	ad_cover.visible = false
	var h := ads.banner_height(result) if allow_banner and start_floor == 1 else 0.0
	if not result_page.fits_banner(h):
		h = 0.0
	result_page.show_run(result, store, EATEN_TEXT if rules.build and rules.death == Rules.Death.CEILING else DEATH_TEXT.get(rules.death, ""), h)
	_update_banner()

## 橫幅只在結算頁，打開成就頁時先收起來
func _update_banner() -> void:
	if result_page.visible and result_page.ad_h > 0.0 and not _page_open():
		ads.show_banner(result_page.banner_top())
	else:
		ads.hide_banner()

func _save() -> void:
	store.music_on = audio.music_on
	store.sfx_on = audio.sfx_on
	store.save()

# ---------- 座標換算 ----------

func _sx(world_x: int) -> float:
	return WALL + world_x / SUB

func _sy(world_y: int) -> float:
	return ceiling_y + (world_y - rules.camera_y) / SUB

func _player_screen() -> Vector2:
	return Vector2(_sx(rules.x), _sy(rules.feet))

func _death_y() -> float:
	return ceiling_y + PLAY_H

# ---------- 輸入 ----------

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			touches[event.index] = event.position.x
			if pick_page.visible:
				pick_page.press(event.index, event.position)
			else:
				_on_tap(event.position)
		else:
			touches.erase(event.index)
			if pick_page.visible:
				_choose(pick_page.release(event.index, event.position))
	elif event is InputEventScreenDrag:
		touches[event.index] = event.position.x
		if pick_page.visible:
			pick_page.drag(event.index, event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		if pick_page.visible and event.keycode in [KEY_1, KEY_2, KEY_3]:
			_choose(pick_page.key(event.keycode - KEY_1))
		elif event.keycode in [KEY_SPACE, KEY_ENTER]:
			if state == State.DEAD and result_page.visible and not _page_open():
				_start_game()
			elif state == State.TITLE and not _page_open():
				_start_game()
		elif event.keycode == KEY_H and OS.is_debug_build():
			show_hitbox = not show_hitbox
		elif state == State.TITLE and OS.is_debug_build():
			if event.keycode == KEY_UP:
				_change_start(10)
			elif event.keycode == KEY_DOWN:
				_change_start(-10)

func _change_start(d: int) -> void:
	start_floor = clampi(start_floor + d, 1, 1000)
	if start_floor == 11 and d > 0:
		start_floor = 10   # 1 → 10 → 20 ... 比較好記
	_reset_world()
	_show_title()

func _on_tap(at: Vector2) -> void:
	if ad_step == AdStep.SHOWING:
		ads.tap(at)
		return
	if badge_page.visible:
		match badge_page.tap(at):
			"back":
				audio.play("land")
				badge_page.close()
				_update_banner()
			"cell":
				audio.play("land")
			"tab":
				audio.play("land")
				store.save()          # 翻到的那一頁也算看過了
		return
	if outfit_page.visible:
		match outfit_page.tap(at):
			"back":
				audio.play("land")
				outfit_page.close()
				_update_banner()
			"cell":
				audio.play("land")
			"worn":
				audio.play("power")
				_dress()
				store.save()
			"bought":
				audio.play("power_max")
				_dress()
				store.save()
		return
	if state == State.TITLE:
		match title_page.button_at(at):
			"music":
				audio.set_music(not audio.music_on)
				_save()
			"sfx":
				audio.sfx_on = not audio.sfx_on
				audio.play("start")
				_save()
			"badges":
				_open_badges()
			"outfits":
				_open_outfits()
			"mode":
				store.turn_mode(-1 if at.x < title_page.buttons.mode.get_center().x else 1)
				audio.play("land")
				_save()
				_reset_world()
				_show_title()
			_:
				_start_game()
	elif state == State.DEAD and result_page.visible:
		match result_page.tap(at):
			"retry":
				_start_game()
			"badges", "goal_badges":
				_open_badges()
			"outfits", "goal":
				_open_outfits()

## 蓋在標題或結算頁上面的整頁：成就、衣櫃
func _page_open() -> bool:
	return badge_page.visible or outfit_page.visible

func _open_outfits() -> void:
	audio.play("land")
	outfit_page.show_store(store)
	_update_banner()

func _open_badges() -> void:
	audio.play("land")
	badge_page.show_store(store)
	_update_banner()
	store.save()          # 記下「看過了」

func _move_dir() -> float:
	var d := 0.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		d -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		d += 1.0
	# 觸控座標已是遊戲座標（寬 720），按左半邊往左、右半邊往右
	for i in touches:
		var x: float = touches[i]
		d += -1.0 if x < W / 2 else 1.0
	return clamp(d, -1.0, 1.0)

# ---------- 主迴圈 ----------

## 規則每秒 60 拍，固定跟物理拍同步
func _physics_process(_delta: float) -> void:
	if state != State.PLAYING:
		return
	if rules.choosing():             # 升級了：整局停住等選卡（規則的 step() 這時候也不會動）
		pick_wait += 1
		if not pick_page.visible and pick_wait >= PICK_DELAY:
			_open_pick()
		return
	pick_wait = 0
	if resume_left > 0:              # 剛選完：牌退場完、畫面亮回來，先停一下再動
		if not pick_page.visible:
			resume_left -= 1
		return
	var action: int
	if autotest:
		action = 0 if auto_idle else bot.act(rules)
	else:
		var d := _move_dir()
		action = Rules.Action.NONE
		if d < 0.0:
			action = Rules.Action.LEFT
		elif d > 0.0:
			action = Rules.Action.RIGHT
	cur_action = action
	for f in rules.fly:              # 飛到嘴裡那一拍 fly 就清掉了，先記下是從哪裡進去的
		if f.t + 1 >= f.total:
			eat_x = _fly_goal(f).x
	var old_cam := rules.camera_y
	rules.step(action)
	var dy: float = (rules.camera_y - old_cam) / SUB
	total_scroll = rules.camera_y / SUB
	for pt in particles:
		if pt.world:
			pt.p.y -= dy
	for w in pops:                   # 黏在東西上的字跟著畫面捲
		if w.get("stick", false):
			w.p.y -= dy
	audio.slow(rules.clock_left > 0)
	if rules.dive:
		_track_ghosts()
	if not rules.dive or rules.stomp:
		ach.watch(rules)
	_handle_events()
	_update_floor()
	pos = _player_screen()
	if rules.is_over():
		_die()
		return
	_update_sprite()

func _handle_events() -> void:
	var lv: Levels = rules.levels
	var names := rules.events.map(func(e): return e[0])
	for e in rules.events:
		var p: int = e[1]
		match e[0]:
			"land":
				audio.play("belt" if lv.plat_kind[p] in [K.LEFT, K.RIGHT] else "land")
				_burst(_player_screen(), C_DUST, 6, 120.0, 300.0)
			"spring":
				audio.play("spring")
				spring_t[p] = 0.0
				_burst(_player_screen(), C_SPRING, 10, 260.0, 0.0, PX * 2)
			"break":
				audio.play("break")
			"hurt":
				if p == Rules.Death.CEILING:
					beast.bite(false)
					word = {}
				if rules.is_over():      # 最後一條命：聲音和碎屑由 _die 處理
					continue
				shake = 12.0
				heart_t = 1.2
				audio.play("fall" if p == Rules.Death.BOTTOM else "hit")
				lbl_pickup.text = "還有 %d 條命" % rules.hp if rules.hp > 1 else "最後一條命！"
				pickup_t = 1.2
				if p != Rules.Death.BOTTOM:
					_burst(_player_screen() - Vector2(0, BODY_H / 2), C_HURT, 12, 240.0, 0.0)
			"gem":
				_gem_sound()
				_burst(Vector2(_sx(lv.gem_x[p]), _sy(lv.gem_y(p))), C_GEM, 4, 160.0, 0.0)
				if rules.build:            # [事件, 寶石編號, 顆數]
					_gem_fx(p, e[2])
			"drop":                    # [事件, 顆數, x, y]：怪物或尖刺掉的，從那裡噴出來再飛進經驗條
				_gem_sound()
				_drop_fx(p, Vector2(_sx(e[2]), _sy(e[3])))
			"levelup":
				xp_flash = 0.8
				audio.play("milestone")
				_burst(_xp_bar().get_center(), C_SPRING, 14, 240.0, 0.0, PX * 2)
			"skill":                   # [事件, 能力, 幾級]：選卡選到的
				_skill_fx(p, e[2], "full" in names)
			"full":
				_full_fx(p)
			"hold":                    # [事件, 還剩幾拍, 原因]：大嘴停住，嘴下面有一條倒數。聲音看是怎麼停的
				hold_total = p
			"soft":                    # 被咬到但不痛：牠沒牙，或咬到皇冠換牠痛
				beast.bite(p == Rules.Soft.CROWN)
				audio.play("save")
				shake = maxf(shake, 9.0)
				_say("扎到牠了！" if p == Rules.Soft.CROWN else "軟軟的，不痛！", C_SPRING)
			"scoop", "eat", "spit", "burp", "sleep", "spiked", "stab", "tooth", "lodge", "squash", "tooth_land", "tooth_gone", "crown", "refill", \
					"gums", "regrow", "cast", "shatter", "shatter_mob", "shatter_spike", "bored", "back":
				_mouth_fx(e, names)
			"life":
				if not (rules.stomp and "power" in names):     # 能力的聲音優先
					audio.play("milestone")
				if not "power" in names:       # 同時拿到能力：字寫在能力說明下面
					lbl_pickup.text = "%d 顆寶石！補一條命" % Rules.GEMS_PER_LIFE
					pickup_t = 1.5
			"gem_bonus":               # 只有一條命的玩法：湊滿換成分數
				if not "power" in names:
					audio.play("milestone")
					lbl_pickup.text = "%d 顆寶石！加 %d 分" % [Rules.GEMS_PER_LIFE, Rules.GEMS_PER_LIFE]
					pickup_t = 1.5
			"slam":
				audio.play("stomp", 0.7)
				shake = 9.0
				_pop("×%d" % rules.mult())
				for x in range(lv.plat_left[p], lv.plat_right[p] + 1, TILE_W):
					_burst(Vector2(_sx(x), _plat_y(p)), C_SPRING, 3, 260.0, 700.0, PX * 2)
			"smash":
				if rules.stomp:
					audio.play("crack")
					audio.play("kick", 1.2)
					if rules.chain > chain_seen:     # 「踩碎尖刺」能力踩的不算隻數，沒有音階
						audio.note(rules.chain)
				elif rules.build:
					audio.play("crack")
					audio.play("kick", 1.2)
				else:
					audio.play("break")
					audio.play("stomp", 1.2)
				shake = 15.0
				if rules.stomp:
					smash_t = 0.5      # 跟著頭走，不會跟隻數疊在一起
					smash_text = "踩碎！"
				elif rules.build:
					_pop("踩碎！")
				else:
					_pop("撞碎！×%d" % rules.mult())
				_spike_debris(p)
			"glow_out":                # 發光的次數用完：隻數和分數還在，只是尖刺又會刺人
				smash_t = 0.9
				smash_text = "踩碎！火熄了"
				_burst(_player_screen() - Vector2(0, BODY_H / 2), C_DUST, 14, 200.0, -200.0, PX * 2)
				_hint("glow_out", "火熄了！小心尖刺")
			"power":                   # [事件, 平台, 能力, 新等級]
				_power_fx(p, e[2], e[3], "life" in names)
			"boom":
				var hit: bool = "blast" in names or "blast_mob" in names
				rings.append({"x": lv.mob_x(p, rules.tick), "y": lv.mob_y[p] - Rules.BAT_H / 2, "r": 150.0 if hit else 54.0, "t": 0.0})
				if hit:
					audio.play("blast")
					shake = maxf(shake, 8.0)
			"blast":
				_spike_debris(p)
			"blast_mob":
				_stomp_fx(p)
			"save":
				audio.play("save")
				shake = 12.0
				rings.append({"x": rules.x, "y": rules.feet - Rules.BODY_H / 2, "r": 120.0, "t": 0.0})
				lbl_pickup.text = "護盾擋下來了！" + ("還有 %d 次" % p if p > 0 else "")
				pickup_t = 1.2
			"rescue":
				_burst(_player_screen() - Vector2(0, BODY_H / 2), C_ITEM, 14, 260.0, 0.0, PX * 2)
			"stomp":
				if rules.stomp and rules.chain > 0:     # 一隻比一隻高
					audio.play("kick")
					audio.note(rules.chain)
				else:
					audio.play("stomp")
				_stomp_fx(p)
			"bank":                    # [事件, 領到幾分, 踩了幾隻]
				audio.play("bank_1" if e[2] < Rules.STRING_GLOW or "power" in names or "life" in names or "gem_bonus" in names else "bank_2" if e[2] < 6 else "bank_3")
				_bank_fx(p, e[2])
			"lost":
				audio.play("lost")
				_pop("%d 分沒領到！" % p, C_LOST)
			"item":
				audio.play(ITEMS[lv.item_kind[p]].name)
				lbl_pickup.text = ITEMS[lv.item_kind[p]].text
				pickup_t = 1.5
				_burst(Vector2(_sx(lv.item_x[p]), _sy(lv.item_y[p])), C_ITEM, 10, 220.0, 0.0, PX * 2)
			"helmet":
				audio.play("helmet_break")
				shake = 10.0
				lbl_pickup.text = "頭盔破了！"
				pickup_t = 1.0
				_burst(_player_screen() - Vector2(0, BODY_H), C_DUST, 12, 260.0, 900.0, PX * 2)
	if rules.stomp:
		var lit: bool = rules.chain >= Rules.STRING_GLOW      # 看隻數，不看火還在不在：一串只播一次
		if lit and not glow_heard:
			audio.play("glow")
		glow_heard = lit
		chain_seen = rules.chain
		var calm: bool = rules.resting()
		if calm and not rest_heard:
			audio.play("rest")
		rest_heard = calm
	# 翻板翻開：角色已經走開時規則不會發 break 事件，所以碎屑看 is_broken，不看事件
	for q in rules.fragile_at:
		if rules.is_broken(q) and not broke_fx.has(q):
			broke_fx[q] = true
			for x in range(lv.plat_left[q] + TILE_W / 2, lv.plat_right[q], TILE_W):
				_burst(Vector2(_sx(x), _plat_y(q) + 9.0), C_PLANK, 2, 120.0, 900.0, PX)

## 尖刺平台碎掉，整條噴碎片
func _spike_debris(p: int) -> void:
	var lv: Levels = rules.levels
	for x in range(lv.plat_left[p] + TILE_W / 2, lv.plat_right[p], TILE_W):
		_burst(Vector2(_sx(x), _plat_y(p) + 9.0), C_MOB if x / TILE_W % 2 == 0 else C_HURT, 4, 420.0, 1100.0, PX * 3)

## 休息層選到平台 p：另外兩塊碎掉，寫這個能力做什麼
func _power_fx(p: int, id: int, level: int, life: bool) -> void:
	var lv: Levels = rules.levels
	audio.play("power_max" if level == Rules.POWER_MAX else "power")
	audio.play("break")          # 另外兩塊碎掉
	var k := _level_of(p)
	for q in range(lv.plat_first[k], lv.plat_first[k] + lv.plat_count[k]):
		if q == p:
			continue
		for x in range(lv.plat_left[q] + TILE_W / 2, lv.plat_right[q], TILE_W):
			_burst(Vector2(_sx(x), _plat_y(q) + 9.0), C_GRASS if x / TILE_W % 2 == 0 else C_DUST, 3, 200.0, 1100.0, PX * 2)
	_burst(_player_screen() - Vector2(0, BODY_H / 2), C_ITEM, 14, 280.0, 0.0, PX * 2)
	lbl_pickup.text = PowerArt.got_text(id, level) + ("\n補一條命！" if life else "")
	pickup_t = 2.4
	if level == 1 and Array(rules.powers).filter(func(v): return v > 0).size() == Rules.POWER_KINDS:
		lbl_pickup.text += "\n能力帶滿了，之後只會升級"
		pickup_t = 3.2

## 連續吃寶石，音越來越高
func _gem_sound() -> void:
	gem_run = gem_run + 1 if gem_run_t > 0.0 else 0
	gem_run_t = 0.8
	audio.play("gem", pow(2.0, mini(gem_run, 12) / 12.0))

## 寶石升級：吃到的寶石飛進經驗條。「寶石飛來」從遠處來的先飛到公主身上（規則是直接入帳，飛過來是畫面演的）
func _gem_fx(id: int, n: int) -> void:
	var lv: Levels = rules.levels
	var at := Vector2(_sx(lv.gem_x[id]), _sy(lv.gem_y(id)))
	var far: bool = at.distance_to(_player_screen() - Vector2(0, BODY_H / 2)) > 66.0
	for i in mini(n, LOOT_MAX):
		loot.append({"p": at, "v": Vector2.ZERO, "t": LOOT_FLY - 0.03 * i, "via": far})
	if lv.gem_value(id) > 1:         # 大顆的：多一圈白光
		_burst(at, C_WHITE, 10, 260.0, 0.0, PX * 2)
		rings.append({"x": lv.gem_x[id], "y": lv.gem_y(id), "r": 66.0, "t": 0.0})
	if n > 1:
		_pop_beside("+%d" % n, at, C_GEM)

## 怪物或尖刺掉寶石：從 at 噴出來，再飛進經驗條
func _drop_fx(n: int, at: Vector2) -> void:
	for i in mini(n, LOOT_MAX):
		loot.append({"p": at, "v": Vector2(randf_range(-240, 240), randf_range(-560, -320)), "t": -0.03 * i})
	if n > 1:
		_pop_beside("+%d" % n, at, C_GEM)

## 對付大嘴的事件：短字、碎屑、震動、聲音。樣子照 prototypes/flows/view.js 的 react()
func _mouth_fx(e: Array, names: Array) -> void:
	var lv: Levels = rules.levels
	var p: int = e[1]
	var me := _player_screen() - Vector2(0, BODY_H / 2)
	var mouth := Vector2(eat_x, _beast_tip() - 18.0)
	match e[0]:
		"scoop":                       # [x, y, 顆數]
			_gem_sound()
			var at := Vector2(_sx(p), _sy(e[2]))
			_burst(at, C_GEM, 4, 160.0, 0.0)
			loot.append({"p": at, "v": Vector2.ZERO, "t": LOOT_FLY})
		"eat":                         # [算幾隻, 有沒有插著刺, 連著第幾隻]
			beast.eat(eat_x, e[2] == 1)
			audio.play("kick", 0.75 if e[2] == 1 else 0.9)
			for col in [C_MOB, C_HURT, C_SPRING]:
				_burst(mouth, col, 4, 240.0, 600.0, PX * 2)
			if e[2] == 1:
				_say("噎到了！", C_MOB, false, eat_x)
			elif p > 1:
				_say("一隻算 %d 隻！" % p, C_ICE, false, eat_x)
			elif e[3] > 1 and rules.skills[Rules.Skill.MUNCH] > 0:
				_say("連吃 %d 隻！" % e[3], C_FEED, false, eat_x)
				audio.note(e[3])
			else:
				_say("好吃！", C_FEED, false, eat_x)
		"spit":
			_burst(mouth, C_GEM, 8, 280.0, 600.0, PX * 2)
			audio.play("bank_1")
		"burp":
			beast.burp()
			audio.play("spring", 0.55)
			_jolt(15.0)
			_say("嗝～～", C_FEED, true)
			for i in 3:
				rings.append({"x": Levels.WORLD_W / 2, "y": rules.camera_y + 40 * 16, "r": 200.0 + i * 90.0, "t": -0.1 * i, "col": C_FEED})
		"sleep":
			audio.play("rest")
			if not "full" in names:        # 集滿當場睡的那一次，字讓給集滿
				_say("吃撐睡著了", C_SPRING, true, W / 2, 1.6)
		"spiked":                      # [層, x, y]
			_pop_at("插上去！", Vector2(_sx(lv.mob_x(p, rules.tick)), _sy(lv.mob_y[p]) - 60.0), C_MOB)
		"stab":
			beast.stab()
			audio.play("kick", 1.3)
			_jolt(12.0)
			_say(OUCH[randi() % OUCH.size()], C_MOB, false, eat_x)
			_burst(mouth, C_WHITE, 8, 360.0, 0.0, PX * 2)
			_burst(mouth, C_HURT, 6, 300.0, 0.0, PX * 2)
		"tooth":
			_burst(Vector2(clampf(me.x, 90.0, W - 90.0), mouth.y), C_WHITE, 5, 270.0, 900.0, PX * 3)
			if rules.skills[Rules.Skill.TOOTH] > 0:
				audio.play("break", 1.3)
		"lodge":
			var o := rules.tooth_at(p)
			if not o.is_empty():
				var at := Vector2(_sx(o.x), _sy(o.y))
				_burst(at, C_WHITE, 8, 180.0, 600.0, PX * 2)
				if _once("lodge", 6.0):
					_pop_at("可以站！", at - Vector2(0, 33.0), C_WHITE)
					pops[-1].stick = true
			audio.play("kick", 0.6)
		"squash":
			audio.play("stomp")
			_stomp_fx(p)
		"tooth_land":
			audio.play("land")
			_burst(_player_screen(), C_WHITE, 6, 120.0, 300.0)
		"tooth_gone":
			audio.play("break")
			_burst(_player_screen(), C_DUST, 12, 200.0, 900.0, PX * 2)
		"crown":
			audio.play("helmet")
			_pop("皇冠補好了", C_SPRING)
		"refill":
			audio.play("boots")
			_pop("碎刺 +1", C_WHITE)
		"gums":                        # 集滿才有，字和聲音由 _full_fx 處理
			for x in range(90, int(W) - 60, 90):
				_burst(Vector2(x, mouth.y), C_WHITE, 4, 300.0, 900.0, PX * 3)
		"regrow":
			beast.gum = false
			beast.teeth = rules.teeth
			beast.regrow()
			audio.play("lost")
			_say("牙齒長回來了！", C_LOST, false, W / 2, 1.4)
		"cast":
			audio.play("clock")
			_flash()
			for col in [C_ICE, C_WHITE, C_ITEM]:
				_burst(Vector2(W / 2, mouth.y), col, 12, 520.0, 0.0, PX * 2)
			if not "full" in names:
				_say("結冰！", C_ICE, true)
		"shatter":
			beast.boom()
			audio.play("blast")
			audio.play("crack")
			_jolt(18.0)
			_say("炸開！", C_ICE, true)
			for x in range(90, int(W), 135):
				for col in [C_ICE, C_WHITE, C_ITEM]:
					_burst(Vector2(x, mouth.y), col, 5, 560.0, 780.0, PX * 2)
		"shatter_mob":
			var at := Vector2(_sx(lv.mob_x(p, rules.tick)), _sy(lv.mob_y[p]) - 30.0)
			_burst(at, C_ICE, 8, 300.0, 700.0, PX * 2)
			_burst(at, C_WHITE, 5, 240.0, 700.0, PX * 2)
		"shatter_spike":
			for x in range(lv.plat_left[p] + TILE_W / 2, lv.plat_right[p], TILE_W):
				_burst(Vector2(_sx(x), _plat_y(p) + 9.0), C_ICE if x / TILE_W % 2 == 0 else C_WHITE, 4, 360.0, 1000.0, PX * 2)
		"bored":
			if _once("bored", 5.0):
				beast.bored()
				audio.play("lost")
				_say("牠不上當了！", C_LOST, false, W / 2, 1.2)
		"back":
			back_t = 0.45
			for n in names:
				back_wait = maxf(back_wait, BACK_WAIT.get(n, 0.0))

## 大嘴旁邊的字，一次只有一句：大字還在的時候，小字不蓋掉它
func _say(text: String, col: Color, big: bool = false, x: float = W / 2, life: float = WORD_TIME) -> void:
	if not word.is_empty() and word.big and not big and word.t < word.life * 0.7:
		return
	word = {"text": text, "col": col, "big": big, "x": x, "t": 0.0, "life": life}

## 這句話 gap 秒內講過就不要再講
func _once(key: String, gap: float) -> bool:
	if said.has(key) and anim_t - said[key] < gap:
		return false
	said[key] = anim_t
	return true

func _jolt(power: float) -> void:
	if not calm:
		shake = maxf(shake, power)

func _flash() -> void:
	flash_t = 0.0 if calm else FLASH_TIME

## 選卡選到一個能力：名字加一行效果。這張卡順便集滿的話，字讓給集滿（_full_fx）
func _skill_fx(id: int, level: int, full_now: bool) -> void:
	var flow := Rules.flow_of(id)
	audio.play("power_max" if level == Rules.max_level(id) or full_now else "power")
	_burst(_player_screen() - Vector2(0, BODY_H / 2), SkillArt.FLOW_COLS[flow] if flow >= 0 else C_HURT if id == Rules.Skill.HEART else C_GEM, 14, 280.0, 0.0, PX * 2)
	if full_now:
		return
	lbl_pickup.text = SkillArt.got_text(id, level)
	pickup_t = 2.4
	if Rules.is_combo(id):
		_show_banner("合體！")
		_flash()

## 一派三個都拿到了：大字、兩行說明、金色的圈和碎片
func _full_fx(flow: int) -> void:
	_show_banner("%s集滿！" % SkillArt.FLOW_NAMES[flow], C_SPRING)
	banner_t = 3.0
	lbl_pickup.text = "%s的三個能力都拿到了！\n%s" % [SkillArt.FLOW_NAMES[flow], SkillArt.full_effect(flow)]
	pickup_t = 3.2
	audio.play("record")
	_jolt(10.0)
	_flash()
	word = {}
	var mid := _player_screen() - Vector2(0, BODY_H / 2)
	_burst(mid, C_SPRING, 24, 420.0, 0.0, PX * 2)
	_burst(mid, SkillArt.FLOW_COLS[flow], 16, 300.0, 0.0, PX * 3)
	for r in [70.0, 130.0, 190.0]:
		rings.append({"x": rules.x, "y": rules.feet - Rules.BODY_H / 2, "r": r, "t": 0.0})

## 升級了：開選卡畫面。上面的愛心、經驗條、手上的能力留著看
func _open_pick() -> void:
	pick_page.show_offers(rules, _hud_bottom())
	auto_pick_at = auto_t + 0.7

## 選第 i 張卡（-1 是沒選到）。choose() 之後 events 放的是選卡發生的事，要自己讀一次
func _choose(i: int) -> void:
	if i < 0 or not rules.choosing() or not pick_page.is_open():
		return
	rules.choose(i)
	_handle_events()
	pick_page.leave(i, rules.choosing())
	if rules.choosing():             # 一次升好幾級：牌退場完，_physics_process 馬上再開下一次
		pick_wait = PICK_DELAY
	else:
		resume_left = RESUME_TICKS

func _hint(key: String, text: String) -> void:
	if not hints.has(key):
		hints[key] = true
		lbl_pickup.text = text
		pickup_t = 2.0

func _pop(text: String, col: Color = C_SPRING) -> void:
	_pop_at(text, _player_screen() - Vector2(0, BODY_H + 60.0), col)

## 字寫在 at 的旁邊（靠畫面中間那一側）：吃寶石、踩怪那一下公主就在那裡，寫在正上方會被她擋住
func _pop_beside(text: String, at: Vector2, col: Color) -> void:
	var half := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x / 2.0 + 33.0
	_pop_at(text, at + Vector2(-half if at.x > W / 2 else half, 9.0), col)

func _pop_at(text: String, at: Vector2, col: Color = C_SPRING) -> void:
	if rules.build:                  # 同一下跳好幾句：往上疊，不要印在一起
		for i in 4:
			if not pops.any(func(w): return absf(w.p.x - at.x) < 150.0 and absf(w.p.y - at.y) < 39.0):
				break
			at.y -= 42.0
	pops.append({"text": text, "p": at, "t": 0.0, "col": col})

## 落地領獎：加分字，寶石一顆一顆噴出來再飛進左上角
func _bank_fx(points: int, count: int) -> void:
	_pop("+%d 分" % points)
	if not rules.resting():      # 休息層的字要留給能力說明
		_hint("bank", "落地就領獎！")
	if count >= Rules.STRING_GLOW:
		shake = minf(4.0 + count, 12.0)
		_burst(_player_screen(), C_GEM, 12, 300.0, 700.0, PX * 2)
	for i in mini(count, LOOT_MAX):
		loot.append({"p": _player_screen() - Vector2(0, 30), "v": Vector2(randf_range(-260, 260), randf_range(-620, -360)), "t": -0.04 * i})

## 發光時留最近幾拍的位置，畫成一串殘影
func _track_ghosts() -> void:
	if not rules.glowing():
		ghosts.clear()
	else:
		_hint("glow", "發光了！踩得碎 %d 塊尖刺" % Rules.GLOW_CRUSH if rules.stomp else "發光了！連尖刺都撞得碎")
	if rules.glowing() and rules.tick % 2 == 0:
		ghosts.append(Vector2i(rules.x, rules.feet))
		if ghosts.size() > 4:
			ghosts.pop_front()

## 踩扁的怪物原地留一下，再噴碎屑
func _stomp_fx(k: int) -> void:
	var lv: Levels = rules.levels
	var x: int = lv.mob_x(k, rules.tick)
	if not (rules.build and rules.skills[Rules.Skill.LUNCH] > 0):     # 有小怪便當的時候，整隻飛去嘴裡了
		corpses.append({"tex": mob_tex[lv.mob_kind[k]].dead, "x": x, "y": lv.mob_y[k], "t": 0.0,
			"flip": lv.mob_dir(k, rules.tick) < 0, "fall": lv.mob_kind[k] == Levels.Mob.BAT})
	_burst(Vector2(_sx(x), _sy(lv.mob_y[k]) - 12.0), C_MOB, 10, 220.0, 700.0, PX * 2)

func _update_floor() -> void:
	floor_count = rules.floor_count()
	if rules.stomp and rules.levels.is_rest(rules.deepest + REST_HINT_AT):
		_hint("rest", "休息層！掉到哪塊就拿哪個")
	var want := _theme_for(floor_count)
	if want != theme_idx:
		theme_idx = want
		_show_bg(want)
		_show_banner("進入%s！" % THEMES[want].name)
		audio.music(THEMES[want].id)
		audio.play("milestone")
	elif floor_count / _milestone_every() > last_milestone:
		var mark := floor_count / _milestone_every() * _milestone_every()
		var faster: bool = rules.pure and table.get_level_ms(mark) < table.get_level_ms(mark - 10)
		_show_banner(("%d 樓！加速！" if faster else "%d 樓！") % mark)
		if not rules.events.any(func(e): return e[0] == "power"):     # 剛好拿到能力：讓能力的聲音先講
			audio.play("milestone")
	last_milestone = floor_count / _milestone_every()

func _process(delta: float) -> void:
	delta = min(delta, 1.0 / 30.0)
	anim_t += delta
	if autotest:
		_autotest_step(delta)
	if state == State.DEAD:
		dead_t += delta
		if dead_t > DEAD_SCREEN_AFTER and not result_page.visible:
			_after_death(delta)
		dead_vy = min(dead_vy + 1900.0 * delta, 950.0)
		if pos.y < H + 200:
			pos.y += dead_vy * delta * 0.5
		sprite.position = Vector2(_snap(pos.x), _snap(pos.y))
	if state == State.TITLE:      # 公主跟著示範的手左右走
		var d := title_page.demo_dir()
		sprite.position = Vector2(_snap(pos.x + title_page.demo_x()), _snap(pos.y))
		if d != 0:
			sprite.flip_h = d < 0
		var want := "run" if d != 0 else "idle"
		if sprite.animation != want:
			sprite.play(want)
	if state == State.PLAYING:
		lbl_floor.text = "%d 分\n第 %d 樓" % [rules.score, floor_count] if rules.dive else "第 %d 樓" % floor_count
	for p in spring_t:
		spring_t[p] += delta
	_update_effects(delta)
	if mouth_on:
		_update_beast(delta)
		_place_pickup()                # 多了魔力那幾條，提示就往下讓
	_update_crown()
	_update_tiles()
	lbl_floor.visible = not result_page.visible
	queue_redraw()

## 牙尖的 y：規則的受傷線。往下對齊像素格，看起來一定是先碰到牙齒才扣血
func _mouth_y() -> float:
	return ceilf((ceiling_y + (rules.ceil_y + Rules.CEIL_HIT - rules.camera_y) / SUB) / PX) * PX

func _update_beast(delta: float) -> void:
	var me := pos if state == State.DEAD else _player_screen()
	beast.look = me - Vector2(0, BODY_H / 2)
	beast.gap = me.y - BODY_H - _mouth_y()
	beast.why = WHY_FACE[rules.hold_why] if rules.hold_left > 0 else ""
	beast.teeth = rules.teeth
	beast.gum = rules.gum_left > 0
	beast.stuffed = rules.stuffed
	var far := rules.up / SUB
	back_wait = maxf(0.0, back_wait - delta)
	if far <= up_show:
		up_show = far
	elif back_wait <= 0.0:
		up_show = move_toward(up_show, far, BACK_SPEED * delta)
	if back_wait <= 0.0:
		back_t = maxf(0.0, back_t - delta)
	beast.still = state != State.PLAYING or rules.choosing() or resume_left > 0
	beast.step(delta)

## 大嘴現在畫在哪裡。往上退的時候比規則晚一點點到，才看得出是退上去的；追回來就跟規則一樣
func _beast_tip() -> float:
	return _snap(_mouth_y() + rules.up / SUB - up_show)

## 刺刺皇冠：蓋在公主原本的皇冠上，跟著她閃
func _update_crown() -> void:
	crown_pic.visible = state == State.PLAYING and rules.crown > 0 and sprite.visible
	if crown_pic.visible:
		crown_pic.texture = prop_tex["thorns_%d" % mini(rules.crown, 2)]
		crown_pic.flip_h = sprite.flip_h
		crown_pic.position = sprite.position + Vector2(-18.0 if sprite.flip_h else -21.0, -36.0 - crown_pic.texture.get_height() * PX)

func _update_effects(delta: float) -> void:
	# 大字提示淡出
	if banner_t > 0.0:
		banner_t -= delta
		lbl_banner.visible = banner_t > 0.0   # 不淡出，時間到直接消失（半透明會混出調色盤外的顏色）
		lbl_banner.pivot_offset = Vector2(W / 2, 40)
	if pickup_t > 0.0:
		pickup_t -= delta
	heart_t = maxf(0.0, heart_t - delta)
	gem_run_t = maxf(0.0, gem_run_t - delta)
	smash_t = maxf(0.0, smash_t - delta)
	xp_flash = maxf(0.0, xp_flash - delta)
	xp_tick = maxf(0.0, xp_tick - delta)
	flash_t = maxf(0.0, flash_t - delta)
	flash.visible = flash_t > 0.0 and state == State.PLAYING
	flash.size = Vector2(W, H)
	if not word.is_empty():
		word.t += delta
		if word.t >= word.life:
			word = {}
	for w in pops:
		w.t += delta
		w.p.y -= (24.0 if w.get("stick", false) else 90.0) * delta
	pops = pops.filter(func(w): return w.t < 0.7)
	for g in loot:
		g.t += delta
		if g.get("via", false):      # 磁鐵吸到的：先飛到公主身上，再飛進經驗條
			var me := _player_screen() - Vector2(0, BODY_H / 2 - 12.0)
			g.p = g.p.move_toward(me, 1300.0 * delta)
			g.via = g.p.distance_to(me) > 9.0
		elif g.t > LOOT_FLY:
			g.p = g.p.move_toward(_loot_goal(), 1500.0 * delta)
		elif g.t > 0.0:
			g.v.y += 1500.0 * delta
			g.p += g.v * delta
	for r in rings:
		r.t += delta
	rings = rings.filter(func(r): return r.t < RING_TIME)
	var flying := loot.size()
	loot = loot.filter(func(g): return g.get("via", false) or g.t < LOOT_FLY or g.p.distance_to(_loot_goal()) > 6.0)
	if rules.build and loot.size() < flying:      # 飛到了：經驗條亮一下
		xp_tick = 0.1
	lbl_pickup.visible = pickup_t > 0.0 and state == State.PLAYING and not pick_page.visible
	if pick_page.visible:
		lbl_banner.visible = false
	for c in corpses:
		c.t += delta
	corpses = corpses.filter(func(c): return c.t < CORPSE_TIME)
	# 畫面震動
	if shake > 0.0:
		shake = max(0.0, shake - delta * 30.0)
		position = Vector2(_snap(randf_range(-shake, shake)), _snap(randf_range(-shake, shake)))
	else:
		position = Vector2.ZERO
	# 背景飄浮粒子
	ambient_acc += delta * AMBIENT_PER_SEC
	while ambient_acc >= 1.0:
		ambient_acc -= 1.0
		_spawn_ambient()
	for pt in particles:
		pt.life -= delta
		pt.v.y += pt.g * delta
		pt.p += pt.v * delta
		if pt.kind == "firefly":
			pt.p.x += sin(anim_t * 3.0 + pt.seed) * 20.0 * delta
	particles = particles.filter(func(pt): return pt.life > 0.0)

func _spawn_ambient() -> void:
	var t: Dictionary = THEMES[theme_idx]
	var kind: String = t.particle
	var bottom: float = min(H, _death_y())
	var p := Vector2(randf_range(WALL, W - WALL), randf_range(ceiling_y, bottom))
	var v := Vector2(randf_range(-10, 10), randf_range(-20, -5))
	var size := PX
	match kind:
		"ember":
			p.y = bottom + 10
			v = Vector2(randf_range(-20, 20), randf_range(-160, -80))
			size = PX * (1 if randf() < 0.6 else 2)
		"sparkle":
			v = Vector2.ZERO
			size = PX * 2
		"firefly":
			v = Vector2(randf_range(-15, 15), randf_range(-25, 25))
			size = PX * 2
	particles.append({"p": p, "v": v, "g": 0.0, "life": randf_range(1.5, 3.5), "max": 3.5,
		"col": t.pc, "size": size, "kind": kind, "world": false, "seed": randf() * 10.0})

func _burst(at: Vector2, col: Color, n: int, speed: float, grav: float, size: float = PX) -> void:
	for i in n:
		var a := randf_range(PI, TAU) if grav > 0 else randf() * TAU
		var v := Vector2(cos(a), sin(a)) * randf_range(speed * 0.4, speed)
		particles.append({"p": at, "v": v, "g": grav, "life": randf_range(0.3, 0.6), "max": 0.6,
			"col": col, "size": size, "kind": "burst", "world": true, "seed": 0.0})

func _show_banner(text: String, col: Color = C_WHITE) -> void:
	lbl_banner.add_theme_color_override("font_color", col)
	lbl_banner.text = text
	banner_t = 2.0

func _update_sprite() -> void:
	sprite.position = Vector2(_snap(pos.x), _snap(pos.y))
	if cur_action == Rules.Action.LEFT:
		facing = -1
	elif cur_action == Rules.Action.RIGHT:
		facing = 1
	sprite.flip_h = facing < 0
	var want := "fall"
	if rules.standing():
		want = "run" if cur_action != Rules.Action.NONE else "idle"
	elif rules.vy < 0:
		want = "bounce"          # 被彈簧彈起來、還在往上
	want += _wear()
	if sprite.animation != want:
		sprite.play(want)
	# 掉了一條命、頭盔剛擋掉一次：無敵時間內一閃一閃。被天花板彈下去那段不閃，才看得出掉到哪
	if rules.knock_level >= 0 and rules.tick % 3 == 0:
		_burst(pos - Vector2(0, BODY_H), C_DUST, 2, 60.0, 0.0, PX * 2)
	if rules.soft and rules.powers[Rules.Power.FLOAT] > 0 and rules.tick % 5 == 0:   # 飄更久：腳邊掉小白點
		_burst(pos + Vector2(randf_range(-18, 18), 0), Color("f4f4f4"), 1, 30.0, 0.0, PX * 2)
	sprite.modulate = C_SPRING if rules.glowing() and rules.tick / 3 % 2 == 0 else Color.WHITE
	sprite.visible = rules.knock_level >= 0 or rules.invuln == 0 or rules.boots_left > 0 or (rules.tick / 4) % 2 == 0

## 現在要用哪一套圖。鐵靴快到期時跟普通鞋交替，提醒快沒了
func _wear() -> String:
	var b := rules.boots_left > 0 and not _blink_off(rules.boots_left)
	if rules.helmet:
		return "_hb" if b else "_h"
	return "_b" if b else ""

func _blink_off(left: int) -> bool:
	return left < ENDING_TICKS and (left / 8) % 2 == 0

# ---------- 繪圖 ----------

func _plat_y(p: int) -> float:
	var lv: Levels = rules.levels
	# 平台編號 → 第幾層：往回找所屬層（平台陣列照層排）
	var k := _level_of(p)
	return _sy(lv.level_y(k))

func _level_of(p: int) -> int:
	var lv: Levels = rules.levels
	var lo := 0
	var hi := lv.generated_count() - 1
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if lv.plat_first[mid] <= p:
			lo = mid
		else:
			hi = mid - 1
	return lo

## 每幀把看得到的樓梯和牆重新擺進 TileMapLayer。
## 磚格 (欄, 列)：欄 0 是左牆、29 是右牆；列 r 的上緣在世界 y = r * TILE_W。
func _update_tiles() -> void:
	if rules == null:
		return
	stair_layer.position = Vector2(0, _snap(ceiling_y - rules.camera_y / SUB))
	bg_root.position = Vector2(0, _snap(ceiling_y - fposmod(total_scroll * THEMES[theme_idx].bg_speed, BG_ROWS * TILE)))
	if mouth_on and bg_root.position.y > ceiling_y - BeastArt.JAW_H:      # 牙縫後面也要有背景
		bg_root.position.y -= BG_ROWS * TILE
	stair_layer.clear()
	var src := theme_idx
	var lv: Levels = rules.levels
	var top_k: int = maxi(int((rules.camera_y - Levels.FIRST_Y) / Levels.GAP_Y) - 1, 0)
	var bot_k: int = int((rules.camera_y + (H - ceiling_y) * SUB - Levels.FIRST_Y) / Levels.GAP_Y) + 1
	lv.ensure(bot_k)
	for k in range(top_k, bot_k + 1):
		if state == State.TITLE and k != rules.on_level:
			continue      # 標題只留公主腳下那塊，下面要放方向鍵和手
		var row: int = lv.level_y(k) / TILE_W
		for p in range(lv.plat_first[k], lv.plat_first[k] + lv.plat_count[k]):
			_put_platform(p, row, src)
	var r0: int = floori(rules.camera_y / float(TILE_W)) - 1 - (ceili(ceiling_y / TILE) if mouth_on else 0)      # 怪獸兩邊的牆要一路到畫面頂
	for r in range(r0, r0 + int(H / TILE) + 4):
		var v := posmod(r, 2)
		stair_layer.set_cell(Vector2i(0, r), src, _v2(lay.wall_left[v]))
		stair_layer.set_cell(Vector2i(29, r), src, _v2(lay.wall_right[v]))

## 這塊平台現在要畫哪一種圖的第幾格：[layout.json 的名字, 第幾格]。空陣列 = 不畫
func _plat_look(p: int) -> Array:
	if rules.smashed.has(p):
		return []
	match rules.levels.plat_kind[p]:
		K.SPIKE:
			return ["spike", 0]
		K.LEFT, K.RIGHT:   # 皮帶移動速度 = 規則推人的速度，一格動畫走 1 美術像素
			return ["conveyor", int(anim_t * Rules.CONVEYOR * 60.0 / SUB / PX)]
		K.SPRING:
			var t: float = spring_t.get(p, INF)
			for step in SPRING_ANIM:
				if t < step[0]:
					return [step[1], step[2]]
			return ["spring", 0]
		K.FRAGILE:   # 踩了：頂面變黃來回晃 → 變橘晃更大 → 翻開垂下來 → 消失
			if not rules.fragile_at.has(p):
				return ["fragile", 0]
			var t: int = rules.tick - int(rules.fragile_at[p])
			if t >= Rules.FRAGILE_TICKS + PLANK_OPEN_TICKS:
				return []
			if rules.is_broken(p):
				return ["fragile_swing" if t < Rules.FRAGILE_TICKS + PLANK_SWING_TICKS else "fragile_open", 0]
			return ["fragile_warn" if t < Rules.FRAGILE_TICKS / 2 else "fragile_late", t / PLANK_SHAKE_TICKS]
	return ["normal", 0]

## 一塊平台 = 左端＋中段重複＋右端。每種圖幾列高、有幾種中段，寫在 assets/tiles/layout.json
func _put_platform(p: int, row: int, src: int) -> void:
	var look := _plat_look(p)
	if look.is_empty():
		return
	var lv: Levels = rules.levels
	var c0: int = 1 + roundi(lv.plat_left[p] / float(TILE_W))
	var n: int = roundi((lv.plat_right[p] - lv.plat_left[p]) / float(TILE_W))
	var st: Dictionary = lay.stairs[look[0]]
	var at := _v2(st.frames[look[1] % st.frames.size()])
	var mids := int(st.mids)
	# 輸送帶的圖是往右的，往左的整塊左右翻
	var mirror: bool = lv.plat_kind[p] == K.LEFT
	for i in n:
		# 中段有好幾種就跳著輪（步距 2，跟 5 種互質），同一塊平台裡不重複
		var part := 0 if i == 0 else (mids + 1 if i == n - 1 else 1 + (p * 3 + i * 2) % mids)
		var col := c0 + (n - 1 - i if mirror else i)
		for j in int(st.h):
			stair_layer.set_cell(Vector2i(col, row - int(st.above) + j), src, at + Vector2i(part, j),
				TileSetAtlasSource.TRANSFORM_FLIP_H if mirror else 0)

func _v2(a: Array) -> Vector2i:
	return Vector2i(int(a[0]), int(a[1]))

## 從目前主題的圖集畫一格磚（天花板、深淵這些固定在螢幕上的東西用）
func _tile(at: Vector2i, p: Vector2) -> void:
	draw_texture_rect_region(atlas_tex[theme_idx], Rect2(p, Vector2(TILE, TILE)), Rect2(at.x * 8, at.y * 8, 8, 8))

## 底邊中心對齊 at 畫一張圖（放大 3 倍、對齊像素格）
func _sprite_at(tex: Texture2D, at: Vector2, flip: bool) -> void:
	var sz := tex.get_size() * PX
	var p := Vector2(_snap(at.x - sz.x / 2), _snap(at.y - sz.y))
	draw_texture_rect(tex, Rect2(p, Vector2(-sz.x if flip else sz.x, sz.y)), false)

func _draw_mobs_and_items() -> void:
	var lv: Levels = rules.levels
	var k0: int = maxi((rules.camera_y - Levels.FIRST_Y) / Levels.GAP_Y, 0)
	var k1: int = mini(int((rules.camera_y + (H - ceiling_y) * SUB - Levels.FIRST_Y) / Levels.GAP_Y) + 2, lv.generated_count())
	for k in range(k0, k1):
		var mk: int = lv.mob_kind[k]
		if mk != Levels.Mob.NONE and not rules.mob_dead.has(k):
			var m: Dictionary = MOBS[mk]
			var i: int = m.order[int(anim_t * m.fps + k) % m.order.size()]
			_sprite_at(mob_tex[mk].live[i], Vector2(_sx(lv.mob_x(k, rules.tick)), _sy(lv.mob_y[k])), lv.mob_dir(k, rules.tick) < 0)
		var ik: int = lv.item_kind[k]
		if ik != Levels.Item.NONE and not rules.item_taken.has(k):
			var tex: Texture2D = item_tex[ik]
			var bob := PX if int(anim_t * 3.0 + k) % 2 == 0 else 0.0   # 一上一下，跟平台分得開
			_sprite_at(tex, Vector2(_sx(lv.item_x[k]), _sy(lv.item_y[k]) + tex.get_height() * PX / 2 + bob), false)
		for id in ([k * 2, k * 2 + 1] if rules.dive or rules.build else []):
			if lv.gem_x[id] >= 0 and not rules.gem_taken.has(id):
				var shine := int(anim_t * 6.0 + id) % 8 == 0
				if lv.gem_value(id) > 1:      # 值 3 顆的：大一圈，閃得比較勤
					shine = int(anim_t * 6.0 + id) % 4 == 0
					_sprite_at(gem_big_tex[1 if shine else 0], Vector2(_sx(lv.gem_x[id]), _sy(lv.gem_y(id)) + 18.0), false)
				else:
					_sprite_at(gem_tex[1 if shine else 0], Vector2(_sx(lv.gem_x[id]), _sy(lv.gem_y(id)) + 12.0), false)
		if rules.stomp and lv.is_rest(k) and not rules.picked.has(k):
			_draw_offers(k)
	for c in corpses:
		var drop: float = 600.0 * c.t * c.t if c.fall else 0.0
		_sprite_at(c.tex, Vector2(_sx(c.x), _sy(c.y) + drop), c.flip)

## 休息層還沒選：每塊平台上飄一個大圖示，下面寫名字和拿了會變幾級
func _draw_offers(k: int) -> void:
	var lv: Levels = rules.levels
	var ids := rules.offers(k)
	var y := _snap(_sy(lv.level_y(k)))
	for i in ids.size():
		var p: int = lv.plat_first[k] + i
		var cx := _snap(_sx(lv.plat_center(p)))
		var bob := PX * 2 if int(anim_t * 3.0 + i) % 2 == 0 else 0.0
		draw_texture_rect(power_tex[ids[i]][0], Rect2(cx - 36.0, y - 90.0 + bob, 72, 72), false)
		_outlined(PowerArt.title(ids[i]), Vector2(cx, y + 60.0), Color("f4f4f4"))
		if ids[i] != Rules.Power.GIFT:
			var have: int = rules.powers[ids[i]]
			PowerArt.pips(self, Vector2(cx, y + 75.0), Rules.POWER_MAX, have, have if int(anim_t * 4.0) % 2 == 0 else -1, 21.0)

## 往外擴的方塊圈
func _draw_rings() -> void:
	for r in rings:
		if r.t < 0.0:
			continue
		var share: float = r.t / RING_TIME
		var at := Vector2(_sx(r.x), _sy(r.y))
		var size := PX * (4 - int(share * 3.0))
		for i in 20:
			var p: Vector2 = (at + Vector2.from_angle(TAU * i / 20.0) * r.r * (0.3 + 0.7 * share)).snapped(Vector2(PX, PX))
			draw_rect(Rect2(p - Vector2(size, size) / 2, Vector2(size, size)).abs(), r.get("col", RING_COLS[mini(int(share * 3.0), 2)]))

## 手上的能力：愛心下面一排，圖示下面是等級點。有次數的能力點數是剩幾次，用完整個變暗。回傳道具從哪裡接著排
func _draw_powers(y: float) -> float:
	var x := TILE + 12.0
	for id in rules.powers.size():
		var lv: int = rules.powers[id]
		if lv == 0:
			continue
		var left: int = lv
		if id == Rules.Power.CRUSH:
			left = rules.crush_left
		elif id == Rules.Power.SAVE:
			left = rules.saves_left
		draw_texture_rect(power_tex[id][0 if left > 0 else 1], Rect2(x + 6.0, y, 36, 36), false)
		PowerArt.pips(self, Vector2(x + 24.0, y + 42.0), lv, left)
		x += 60.0
	return x

## 寶石升級：手上的能力，愛心下面一排，照派別排（餵食、扎嘴、魔法、合體）。圖示下面是等級點，顏色是哪一派；
## 集滿的那一派圖示外面多一圈金框。尖刺回敬和刺刺皇冠旁邊的數字是還剩幾次、幾頂，沒有了圖示變暗。
## 回傳道具從哪裡接著排
func _draw_skills(y: float) -> float:
	var x := TILE + 15.0
	var step := _skill_step()
	for id in Rules.SKILL_COUNT:
		var lv: int = rules.skills[id]
		if lv == 0:
			continue
		var flow := Rules.flow_of(id)
		var count := -1                    # 旁邊要寫的數字，-1 是不寫
		if id == Rules.Skill.SHARD:
			count = rules.crush_left
		elif id == Rules.Skill.CROWN:
			count = rules.crown
		draw_texture_rect(skill_tex[id][1 if count == 0 else 0], Rect2(x, y, 36, 36), false)
		if flow >= 0 and rules.full[flow]:
			_frame(Rect2(x - 6.0, y - 6.0, 48, 48), C_SPRING)
		if flow >= 0:
			SkillArt.pips(self, Vector2(x + 18.0, y + 45.0), Rules.max_level(id), lv, SkillArt.FLOW_COLS[flow])
		else:
			SkillArt.combo_pips(self, Vector2(x + 18.0, y + 45.0), id)
		x += step
		if count >= 0:
			_outlined(str(count), Vector2(x + 54.0 - step, y + 30.0), C_WHITE if count > 0 else C_DIM)
			x += 24.0
	return x

## 一個能力占多寬：全部都拿到也要排得下一行，數字的位置另外留
func _skill_step() -> float:
	return 54.0 if Array(rules.skills).filter(func(v): return v > 0).size() <= 9 else 48.0

## 能力列畫到哪裡為止
func _skills_end() -> float:
	var have := Array(rules.skills).filter(func(v): return v > 0).size()
	var counts := int(rules.skills[Rules.Skill.SHARD] > 0) + int(rules.skills[Rules.Skill.CROWN] > 0)
	return TILE + 15.0 + have * _skill_step() + counts * 24.0

## 能力列下面那幾條：魔力、再餵幾隻會打嗝、再餵幾隻會睡著、牙齒還要多久長回來。
## 一條是 {name, col, share: 填到哪, cells: 幾格, blink, row, x}，由左往右排，放不下換行。會突然出現的「沒牙」排最後，其他的才不會跳位置
func _gauges() -> Array:
	var out := []
	if rules == null or not rules.build:
		return out
	var s := rules.skills
	if s[Rules.Skill.ICE] > 0:
		out.append({"name": "魔力", "col": C_ICE, "share": 1.0 if rules.iced() else float(rules.mana) / rules.mana_need(), "cells": rules.mana_need() / Rules.MANA_GEM, "blink": rules.iced()})
	if s[Rules.Skill.BURP] > 0:
		var need: int = Rules.BURP_EVERY[s[Rules.Skill.BURP]]
		out.append({"name": "打嗝", "col": C_FEED, "share": float(rules.burp_n) / need, "cells": need, "blink": false})
	if rules.full[Rules.Flow.FEED]:
		out.append({"name": "吃撐", "col": C_FEED, "share": float(rules.stuffed) / Rules.SLEEP_EVERY, "cells": Rules.SLEEP_EVERY, "blink": false})
	if rules.gum_left > 0:
		out.append({"name": "沒牙", "col": C_SPRING, "share": float(rules.gum_left) / Rules.GUM_TICKS, "cells": 1, "blink": rules.gum_left < 120})
	var x := TILE + 15.0
	var row := 0
	for g in out:
		var w := 81.0 + _gauge_w(g) + 24.0
		if x + w > W - TILE and x > TILE + 15.0:
			x = TILE + 15.0
			row += 1
		g.x = x
		g.row = row
		x += w
	return out

func _gauge_w(g: Dictionary) -> float:
	return 105.0 if g.cells == 1 else g.cells * 15.0

func _draw_gauges() -> void:
	for g in _gauges():
		var y: float = _gauge_top() + g.row * GAUGE_H
		_outlined(g.name, Vector2(g.x + 36.0, y + 30.0), g.col)
		var bar := Rect2(g.x + 81.0, y + 9.0, _gauge_w(g), 18.0)
		draw_rect(bar.grow(PX), C_BG)
		draw_rect(bar, C_OFF)
		var lit: Color = C_WHITE if g.blink and int(anim_t * 8.0) % 2 == 0 else g.col
		draw_rect(Rect2(bar.position, Vector2(_snap(bar.size.x * clampf(g.share, 0.0, 1.0)), bar.size.y)), lit)
		for i in range(1, g.cells):
			draw_rect(Rect2(bar.position.x + i * 15.0 - PX, bar.position.y, PX, bar.size.y), C_BG)

## 3 px 的空心框，線畫在 r 裡面（draw_rect 的空心框會壓在半格上，對不齊像素格）
func _frame(r: Rect2, col: Color) -> void:
	draw_rect(Rect2(r.position, Vector2(r.size.x, PX)), col)
	draw_rect(Rect2(r.position.x, r.end.y - PX, r.size.x, PX), col)
	draw_rect(Rect2(r.position, Vector2(PX, r.size.y)), col)
	draw_rect(Rect2(r.end.x - PX, r.position.y, PX, r.size.y), col)

## 經驗條的位置：愛心右邊先寫「Lv 3」，後面一條到樓層數前面
func _xp_bar() -> Rect2:
	var w := font.get_string_size("Lv %d" % rules.level, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
	var left := _snap(TILE + 12.0 + rules.full_hp * 36.0 + 12.0 + w + 15.0)
	return Rect2(left, _snap(ceiling_y + TILE + 21.0), XP_RIGHT - left, 12.0)

## 經驗條現在填到哪裡（寶石飛過去的地方）
func _xp_tip() -> Vector2:
	var bar := _xp_bar()
	return Vector2(bar.position.x + _snap(bar.size.x * minf(1.0, float(rules.xp) / rules.xp_need())), bar.position.y + 6.0)

## 經驗條：一格是一顆寶石（格子太密就不畫格線）。吃到亮一下，升級整條閃
func _draw_xp() -> void:
	var bar := _xp_bar()
	var need := rules.xp_need()
	var blink: bool = xp_flash > 0.0 and int(xp_flash * 10.0) % 2 == 0
	var s := "Lv %d" % rules.level
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
	_outlined(s, Vector2(bar.position.x - 15.0 - w / 2, bar.position.y + 18.0), C_SPRING if xp_flash > 0.0 and not blink else C_WHITE)
	draw_rect(bar.grow(PX), C_BG)
	draw_rect(bar, Color("333c57"))
	var fill := bar.size.x if xp_flash > 0.0 else _xp_tip().x - bar.position.x
	draw_rect(Rect2(bar.position, Vector2(fill, bar.size.y)), C_WHITE if blink or xp_tick > 0.0 else C_SPRING)
	if bar.size.x / need >= 15.0:
		for i in range(1, need):
			draw_rect(Rect2(_snap(bar.position.x + bar.size.x * i / need), bar.position.y, PX, bar.size.y), C_BG)

## 現在踩下去會碎的尖刺：蓋一層換過顏色的圖，再加往上冒的亮點
func _draw_soft_spikes() -> void:
	if rules.skills[Rules.Skill.SHARD] == 0 or not (rules.crush_left > 0 or rules.free_crush()):
		return
	var lv: Levels = rules.levels
	var ice := rules.free_crush()
	var tex := _spike_pic("ice" if ice else "gold")
	var st: Dictionary = lay.stairs.spike
	var k0: int = maxi((rules.camera_y - Levels.FIRST_Y) / Levels.GAP_Y - 1, 0)
	var k1: int = mini(int((rules.camera_y + (H - ceiling_y) * SUB - Levels.FIRST_Y) / Levels.GAP_Y) + 2, lv.generated_count())
	for k in range(k0, k1):
		var p: int = lv.plat_first[k]
		if lv.plat_kind[p] != K.SPIKE or rules.is_broken(p):
			continue
		var n: int = roundi((lv.plat_right[p] - lv.plat_left[p]) / float(TILE_W))
		var at := Vector2((1 + roundi(lv.plat_left[p] / float(TILE_W))) * TILE, stair_layer.position.y + (lv.level_y(k) / TILE_W - int(st.above)) * TILE)
		for i in n:
			var part := 0 if i == 0 else 2 if i == n - 1 else 1
			draw_texture_rect_region(tex, Rect2(at + Vector2(i * TILE, 0), Vector2(TILE, TILE * int(st.h))), Rect2(part * 8, 0, 8, 8 * int(st.h)))
		for i in 4:
			var f := fposmod(anim_t * 1.6 + i * 0.27 + p * 0.13, 1.0)
			var spot := Vector2(at.x + fposmod(p * 41.0 + i * 47.0, n * TILE - 6.0), at.y + 3.0 - f * 27.0)
			draw_rect(Rect2(spot.snapped(Vector2(PX, PX)), Vector2(PX * 2, PX * 2)), C_ICE if ice else C_SPRING)

## 尖刺平台左端、中段、右端三格，照表換顏色。每個主題做一次就留著
func _spike_pic(kind: String) -> Texture2D:
	var key := "%d_%s" % [theme_idx, kind]
	if not spike_tex.has(key):
		var st: Dictionary = lay.stairs.spike
		var from := _v2(st.frames[0]) * 8
		var img := atlas_tex[theme_idx].get_image()
		if img.is_compressed():
			img.decompress()
		img = img.get_region(Rect2i(from, Vector2i(24, 8 * int(st.h))))
		var swap: Dictionary = SPIKE_ICE if kind == "ice" else SPIKE_GOLD
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a > 0.0 and swap.has(c.to_html(false)):
					img.set_pixel(x, y, Color(swap[c.to_html(false)]))
		spike_tex[key] = ImageTexture.create_from_image(img)
	return spike_tex[key]

## 牙齒平台：站的那條線是圖的第 2 列。快消失的時候跟裂開的那張輪流畫
func _draw_teeth() -> void:
	for o in rules.extra:
		var n: String = "tooth_%d" % (2 if o.half >= Rules.TOOTH_HALF[2] else 1)
		if not o.drop and o.life < TOOTH_OLD and int(o.life) / 6 % 2 == 0:
			n += "_old"
		var tex: Texture2D = prop_tex[n]
		_sprite_at(tex, Vector2(_sx(o.x), _sy(o.at if o.drop else o.y) - PX + tex.get_height() * PX), false)

## 掉下來還沒被吃的寶石
func _draw_loose() -> void:
	for g in rules.loose:
		_sprite_at(gem_tex[1 if int(anim_t * 9.0 + g.x) % 4 == 0 else 0], Vector2(_sx(g.x), _sy(g.y) + 12.0), false)

## 飛進嘴裡的東西要飛去哪裡（螢幕座標）。左右太靠牆會跑出嘴巴
func _fly_goal(f: Dictionary) -> Vector2:
	return Vector2(clampf(_sx(f.x), 150.0, W - 150.0), _beast_tip() - 36.0)

## 飛進嘴裡的小怪、插著刺的小怪、碎片
func _draw_fly() -> void:
	for f in rules.fly:
		var share: float = f.t / float(f.total)
		var from := Vector2(_sx(f.x), _sy(f.y))
		var at := from.lerp(_fly_goal(f), share) - Vector2(0, sin(share * PI) * 30.0)
		if f.kind == Rules.Fly.SHARD:
			_sprite_at(prop_tex["shards_%d" % (int(anim_t * 14.0) % 2)], at + Vector2(0, 18.0), false)
			continue
		var tex: Texture2D = mob_tex[f.mob].live[int(anim_t * 12.0) % 2]
		var size := tex.get_size() * PX
		var spot := (at - size / 2.0).snapped(Vector2(PX, PX))
		if f.kind == Rules.Fly.MOB:    # 一路翻跟斗
			var over: bool = int(share * 6.0) % 2 == 1
			draw_texture_rect(tex, Rect2(spot, Vector2(size.x, -size.y if over else size.y)), false)
			continue
		draw_texture_rect(tex, Rect2(spot, size), false)
		if f.t < 10:                   # 刺還在路上
			var spike := Vector2(_sx(f.sx), _sy(f.sy)).lerp(at - Vector2(0, 21.0), f.t / 10.0)
			_sprite_at(prop_tex["shards_%d" % (int(anim_t * 14.0) % 2)], spike + Vector2(0, 18.0), false)
		else:
			var head := spot.y + (PX * 3 if f.mob == Levels.Mob.BAT else 0.0)
			_sprite_at(prop_tex.mob_spikes, Vector2(spot.x + size.x / 2.0, head + PX * 2), false)

## 大嘴往上退：嘴和原本的位置中間一條一條往上刷的風。追回來的時候牙齒下面有往下的紅箭頭
func _draw_back() -> void:
	var tip := _beast_tip()
	if up_show <= 0.0:
		return
	if back_wait > 0.0:
		return
	if back_t > 0.0:
		var home := tip + up_show
		for i in 14:
			var x := _snap(60.0 + i * 46.0)
			var y := _snap(home - fposmod(back_t * -900.0 + i * 67.0, maxf(up_show, 30.0)))
			draw_rect(Rect2(x, maxf(y, 0.0), PX, 27), C_WHITE if i % 2 == 0 else C_DUST)
	elif rules.hold_left == 0 and up_show > 36.0:
		var y := _snap(maxf(tip, 0.0) + 9.0 + PX * (int(anim_t * 8.0) % 4))
		for i in 5:
			var x := _snap(W / 2 + (i - 2) * 120.0)
			for j in 3:
				draw_rect(Rect2(x - (9.0 - j * PX), y + j * PX, (9.0 - j * PX) * 2.0 + PX, PX), C_HURT)

## 大嘴旁邊的那句話：平常寫在能力列下面，那裡有提示的時候換到大字的下面
func _draw_word() -> void:
	if word.is_empty() or pick_page.visible:
		return
	var y := _hud_bottom() + 6.0
	if lbl_pickup.visible:
		y = lbl_banner.position.y + (96.0 if lbl_banner.visible else 0.0)
	var px := 72 if word.big else 36
	var w := font.get_string_size(word.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var hop := PX * 2 if word.t < 0.08 else 0.0
	var at := Vector2(_snap(clampf(word.x - w / 2, TILE + 12.0, W - TILE - 12.0 - w)), _snap(y + hop) + font.get_ascent(px))
	draw_string_outline(font, at, word.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 12, C_BG)
	draw_string(font, at, word.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, word.col)

## 寶石升級：圈、飄起來的字、飛向經驗條的寶石、選完卡的「準備！」
func _draw_build() -> void:
	_draw_rings()
	_draw_word()
	for w in pops:
		_outlined(w.text, w.p, w.col)
	for g in loot:
		if g.t > 0.0:
			_sprite_at(gem_tex[int(g.t * 12.0) % 2], g.p, false)
	var at := _player_screen() + Vector2(0, -BODY_H - 21.0)
	if resume_left > 0:
		if resume_left / 6 % 2 == 0:
			_outlined("準備！", at + Vector2(0, -9.0), C_WHITE)
		draw_rect(Rect2(_snap(at.x - 27.0), _snap(at.y), 54, 9), C_BG)
		draw_rect(Rect2(_snap(at.x - 24.0), _snap(at.y + 3.0), _snap(48.0 * resume_left / RESUME_TICKS), PX), C_WHITE)

## 左上角：身上有效的道具，有時限的下面加一條倒數
## 左上角：剩幾條命。剛掉的那顆閃幾下才變暗。只有一條命的玩法不畫
func _draw_hearts() -> void:
	if rules.full_hp == 1:
		return
	for i in rules.full_hp:
		var on: bool = i < rules.hp or (i == rules.hp and heart_t > 0.0 and int(heart_t * 10.0) % 2 == 0)
		var tex := heart_tex[0 if on else 1]
		draw_texture_rect(tex, Rect2(Vector2(TILE + 12.0 + i * 36.0, _snap(ceiling_y + TILE + 12)), tex.get_size() * PX), false)

## 身上的道具：愛心下面一排
func _draw_active_items() -> void:
	var y := _snap(ceiling_y + TILE + 54)
	var x := _draw_skills(y) if rules.build else _draw_powers(y)
	for it in [[Levels.Item.HELMET, 1 if rules.helmet else 0, 0], [Levels.Item.CLOCK, rules.clock_left, Rules.CLOCK_TICKS],
			[Levels.Item.BOOTS, rules.boots_left, Rules.BOOTS_TICKS]]:
		if it[1] <= 0:
			continue
		var tex: Texture2D = item_tex[it[0]]
		if it[2] == 0 or not _blink_off(it[1]):
			draw_texture_rect(tex, Rect2(Vector2(x, y), tex.get_size() * PX), false)
		if it[2] > 0:
			draw_rect(Rect2(x, y + 42, 36, PX * 2), Color("333c57"))
			draw_rect(Rect2(x, y + 42, _snap(36.0 * it[1] / it[2]), PX * 2), C_ITEM)
		x += 48

## 發光的殘影、加分字、頭上的倍數和倒數
func _draw_dive() -> void:
	var tex := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	for i in ghosts.size():
		var sz := tex.get_size() * PX
		draw_texture_rect(tex, Rect2(Vector2(_snap(_sx(ghosts[i].x) - sz.x / 2), _snap(_sy(ghosts[i].y) - sz.y)), sz), false,
			[C_HURT, C_MOB, C_SPRING, C_SPRING][i])
	_draw_rings()
	if rules.powers[Rules.Power.WIDE] > 0 and rules.on_plat < 0 and rules.vy > 0:   # 大腳：腳下的橫線就是踩得到的寬度
		var half := _snap((Rules.STRING_HIT_W + rules.powers[Rules.Power.WIDE] * Rules.WIDE_STEP) / SUB - 24.0)
		var foot := _player_screen().snapped(Vector2(PX, PX))
		for side in [-1.0, 1.0]:
			draw_rect(Rect2(foot + Vector2(side * half - (0.0 if side < 0 else 12.0), 0), Vector2(12, PX * 2)), C_GEM)
		draw_rect(Rect2(foot + Vector2(-half + 12.0, PX), Vector2(half * 2 - 24.0, PX)), C_ITEM)
	for w in pops:
		_outlined(w.text, w.p, w.col)
	for g in loot:
		if g.t > 0.0:
			_sprite_at(gem_tex[int(g.t * 12.0) % 2], g.p, false)
	if rules.stomp:
		if rules.chain > 0:       # 踩了幾隻、落地可以領多少
			var head := _player_screen() + Vector2(0, -BODY_H - 36.0)
			var col := C_SPRING if rules.glowing() else Color("f4f4f4")
			_outlined("+%d" % rules.pot, head, col)
			_draw_string_count(head + Vector2(0, -42.0), col)
			if smash_t > 0.0:
				_outlined(smash_text, head + Vector2(0, -84.0), col)
	elif rules.chain > 0:
		var at := _player_screen() + Vector2(0, -BODY_H - 21.0)
		draw_rect(Rect2(_snap(at.x - 27.0), _snap(at.y), 54, 9), C_BG)
		draw_rect(Rect2(_snap(at.x - 24.0), _snap(at.y + 3.0), _snap(48.0 * rules.chain_left / Rules.CHAIN_TICKS), PX), C_SPRING)
		if pops.is_empty():
			_outlined("×%d" % rules.mult(), at + Vector2(0, -9.0), C_SPRING)

## 頭上的隻數。發光以後右邊多幾格：亮的是還能踩碎幾塊尖刺，全暗就是火熄了
func _draw_string_count(at: Vector2, col: Color) -> void:
	var text := "%d 隻" % rules.chain
	if rules.chain < Rules.STRING_GLOW:
		_outlined(text, at, col)
		return
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
	var tail := 9.0 + Rules.GLOW_CRUSH * 21.0
	var mid := clampf(at.x, TILE + (w + tail) / 2, W - TILE - (w + tail) / 2)
	_outlined(text, Vector2(mid - tail / 2, at.y), col)
	for i in Rules.GLOW_CRUSH:
		var box := Rect2(_snap(mid - tail / 2 + w / 2 + 9.0 + i * 21.0), _snap(at.y - 24.0), 15, 18)
		draw_rect(box.grow(PX), C_BG)
		draw_rect(box, C_SPRING if i < rules.glow_left else Color("333c57"))

func _outlined(text: String, at: Vector2, col: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
	var p := Vector2(_snap(clampf(at.x, TILE + w / 2, W - TILE - w / 2) - w / 2), _snap(at.y))
	draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, 12, C_BG)
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, col)

## 領到的寶石飛去哪裡：寶石升級是經驗條的前端，其他玩法是左上角的寶石數
func _loot_goal() -> Vector2:
	return _xp_tip() + Vector2(0, 18.0) if rules.build else _gem_icon() + Vector2(12, 24)

## 寶石數的位置：愛心右邊；沒有愛心就靠左
func _gem_icon() -> Vector2:
	return Vector2(TILE + 12.0 + (rules.full_hp * 36.0 + 18.0 if rules.full_hp > 1 else 0.0), _snap(ceiling_y + TILE + 12))

func _draw_gem_count() -> void:
	var at := _gem_icon()
	draw_texture_rect(gem_tex[0], Rect2(at, gem_tex[0].get_size() * PX), false)
	var s := "%d/%d" % [rules.gems % Rules.GEMS_PER_LIFE, Rules.GEMS_PER_LIFE]
	_outlined(s, at + Vector2(36.0 + font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x / 2, 27.0), Color("f4f4f4"))

## 判定框：白＝公主的腳和身體、綠＝可以站、紅＝碰到會死、藍＝道具
func _draw_hitboxes() -> void:
	var lv: Levels = rules.levels
	var foot := Rules.FOOT_HALF / SUB
	var px := _sx(rules.x)
	var feet := _sy(rules.feet)
	draw_rect(Rect2(px - foot, feet - BODY_H, foot * 2, BODY_H), Color("f4f4f4"), false, PX)
	draw_rect(Rect2(WALL, _sy(rules.ceil_y + Rules.CEIL_HIT), W - WALL * 2, 1), C_ITEM)      # 頭頂進到這條線就扣血
	var k0: int = maxi((rules.camera_y - Levels.FIRST_Y) / Levels.GAP_Y, 0)
	for k in range(k0, mini(k0 + 11, lv.generated_count())):
		for p in range(lv.plat_first[k], lv.plat_first[k] + lv.plat_count[k]):
			var col := Color("b13e53") if lv.plat_kind[p] == K.SPIKE else Color("a7f070")
			draw_rect(Rect2(_sx(lv.plat_left[p]), _sy(lv.level_y(k)), (lv.plat_right[p] - lv.plat_left[p]) / SUB, Rules.SLAB_H / SUB), col, false, PX)
		if lv.mob_kind[k] != Levels.Mob.NONE and not rules.mob_dead.has(k):
			var half := Rules.MOB_HIT_W / SUB - foot
			var h: float = (Rules.BAT_H if lv.mob_kind[k] == Levels.Mob.BAT else Rules.SLIME_H) / SUB
			draw_rect(Rect2(_sx(lv.mob_x(k, rules.tick)) - half, _sy(lv.mob_y[k]) - h, half * 2, h), Color("b13e53"), false, PX)
		if lv.item_kind[k] != Levels.Item.NONE and not rules.item_taken.has(k):
			var iw := Rules.ITEM_HIT_W / SUB - foot
			var ih := Rules.ITEM_HIT_H / SUB
			draw_rect(Rect2(_sx(lv.item_x[k]) - iw, _sy(lv.item_y[k]) - ih, iw * 2, ih * 2), Color("41a6f6"), false, PX)

func _draw_particles() -> void:
	# 粒子：不透明、對齊 3 px 格子、大小是 3 的倍數；壽命到就直接消失（不做半透明）
	for pt in particles:
		if pt.kind == "sparkle" and sin(anim_t * 8.0 + pt.seed) <= 0.0:
			continue   # 紅白機式一閃一閃
		var sz: float = pt.size
		draw_rect(Rect2((pt.p - Vector2(sz, sz) / 2).snapped(Vector2(PX, PX)), Vector2(sz, sz)), pt.col)

func _draw() -> void:
	if state != State.TITLE:
		if rules.build:
			_draw_soft_spikes()
			_draw_teeth()
		_draw_mobs_and_items()
		if rules.build:
			_draw_loose()
	if not mouth_on:
		_draw_particles()

	# 畫面底的深淵：死亡線以下蓋成底色
	var dy := _snap(_death_y())
	if dy < H and state != State.TITLE:   # 像瑪利歐掉出畫面；標題讓背景鋪到底
		draw_rect(Rect2(0, dy, W, H - dy), C_BG)

	if rules.dive and state == State.PLAYING:
		_draw_dive()
	# 天花板帶＋往下的尖刺＋安全區（瀏海）底色。連續墜落玩法的天花板會自己壓下來，上面補滿磚
	var cy := _snap(ceiling_y + (rules.ceil_y - rules.camera_y) / SUB)
	if mouth_on:                       # 嘴邊的碎屑、飛進去的小怪要畫在嘴的上面
		_draw_back()
		beast.draw(self, _beast_tip(), hud_top)
		_draw_fly()
		_draw_particles()
	else:
		for r in range(1, maxi(1, ceili((cy - ceiling_y) / TILE) + 1) + 1):
			for c in 30:
				_tile(_v2(lay.ceiling), Vector2(c * TILE, cy - TILE * r))
		for c in 30:
			_tile(_v2(lay.ceiling_spike), Vector2(c * TILE, cy))
		draw_rect(Rect2(-20, -20, W + 40, ceiling_y - TILE + 20), C_BG)
	if rules.build and rules.hold_left > 0 and state == State.PLAYING:      # 大嘴停住了：愛心上面一條往中間縮的倒數，一閃一閃，顏色看牠怎麼了
		var w := _snap((W - TILE * 2) * rules.hold_left / float(maxi(hold_total, 1)) / 2.0) * 2.0
		draw_rect(Rect2(W / 2 - w / 2, _snap(ceiling_y + TILE), w, PX * 2), C_WHITE if rules.hold_left / 6 % 2 == 0 else WHY_COLS[rules.hold_why])
	if state == State.PLAYING:
		if rules.dive:
			_draw_gem_count()
		elif rules.build:
			_draw_xp()
		_draw_hearts()
		_draw_active_items()
		if rules.build:
			_draw_gauges()
			_draw_build()
	if show_hitbox and state != State.TITLE:
		_draw_hitboxes()


# ---------- 自動測試（只有命令列加 -- --autotest 才會跑）----------
# 用模擬玩家自己玩（預設「一般」檔，--tier=高手 可換），固定時間截圖，踩怪、吃道具、頭盔破時也各截一張。

func _autotest_step(delta: float) -> void:
	auto_t += delta
	if state == State.TITLE:    # -- --autotest --title：只拍標題畫面
		if auto_t >= 1.0:
			_shot("shot_title")
			get_tree().quit()
		return
	for t in [1.0, 3.0, 6.0, 15.0]:
		if auto_t >= t and not shots_done.has(t):
			shots_done[t] = true
			_shot("shot_%d" % int(t))
			print("[autotest] t=%.0f floor=%d state=%d seed=%d on_plat=%d" % [t, floor_count, state, run_seed, rules.on_plat])
	if state == State.PLAYING:
		if pick_page.visible and auto_picks == 0:             # 第一次選卡：發牌、翻牌、選中退場的中途各拍一張
			for at: float in [0.06, 0.14, 0.2, 0.26]:
				if pick_page.t >= at and not shots_done.has("deal%.2f" % at):
					shots_done["deal%.2f" % at] = true
					_shot("shot_pick_deal_%.2f" % at)
					break
		if pick_page.picked >= 0:
			for at: float in [0.03, 0.09, 0.15, 0.22]:
				if pick_page.leave_t >= at and not shots_done.has("leave%.2f" % at):
					shots_done["leave%.2f" % at] = true
					_shot("shot_pick_leave_%.2f" % at)
					break
		if pick_page.is_open() and auto_t >= auto_pick_at:    # 選卡畫面：先截圖再選。前幾次和有金框（會集滿）的都拍
			var ids := rules.offers_now()
			var gold := range(ids.size()).filter(func(i): return pick_page.completes(ids[i]))
			var name := "shot_pick_gold_%d" % Rules.flow_of(ids[gold[0]]) if not gold.is_empty() else "shot_pick_%d" % rules.picks_made
			if (auto_picks < 4 or not gold.is_empty()) and not shots_done.has(name):
				shots_done[name] = true
				_shot(name)
			print("[autotest] pick %d: %s -> %d" % [rules.picks_made, Array(ids).map(func(id): return SkillArt.title(id)), _auto_choice()])
			auto_picks += 1
			_choose(_auto_choice())
		for e in rules.events:
			var key: String = e[0] + (str(rules.levels.item_kind[e[1]]) if e[0] == "item" else str(e[1]) if e[0] in ["skill", "full"] else "")
			if e[0] in ["power", "blast", "blast_mob", "boom", "save", "stomp", "item", "helmet", "slam", "smash", "life", "bank", "lost",
					"skill", "full", "drop", "hold", "levelup", "eat", "spit", "burp", "sleep", "stab", "lodge", "tooth_land", "crown", "soft", "cast", "pull", "shatter", "spiked", "bored", "refill", "gums", "regrow", "squash", "scoop"] and not auto_events.has(key):
				auto_events[key] = auto_t + (0.5 if e[0] == "full" else 0.12)   # 晚幾格再拍，特效才出來
			if rules.build and e[0] == "gem" and rules.levels.gem_value(e[1]) > 1 and not auto_events.has("gem_big"):
				auto_events.gem_big = auto_t + 0.1
		if mouth_on:                     # 怪獸的表情：變兇、張大嘴、咬到人、咬到護盾、暈
			var face := beast.mood()
			var key := "mouth_" + face
			if beast.bite_t < 0.5:
				key = "bite" + ("_shield" if beast.blocked else "")
			if face not in ["normal", "shut"] and not auto_events.has(key):
				auto_events[key] = auto_t + 0.02
		if rules.stomp and rules.levels.is_rest(rules.deepest + 3) and not auto_events.has("rest"):
			auto_events.rest = auto_t
		if rules.stomp and rules.on_plat >= 0 and rules.levels.is_rest(rules.on_level + 1) and not auto_events.has("pad"):
			auto_events.pad = auto_t + 0.1
		if rules.powers[Rules.Power.WIDE] > 0 and rules.on_plat < 0 and rules.vy > 60 and not auto_events.has("wide"):
			auto_events.wide = auto_t
	for key in auto_events:
		if auto_t >= auto_events[key] and not shots_done.has(key):
			shots_done[key] = true
			_shot("shot_" + key)
			print("[autotest] %s floor=%d kills=%d items=%d" % [key, floor_count, rules.kills, rules.items_got])
	if auto_t >= (auto_secs if auto_secs > 0.0 else 60.0 if auto_tier != "一般" else 16.0) and state == State.PLAYING:
		rules.death = Rules.Death.BOTTOM   # 測結算畫面：強制結束
		_die()
	if state == State.DEAD and dead_t > 0.3 and not shots_done.has("eaten"):
		shots_done.eaten = true
		_shot("shot_eaten")
	if state == State.DEAD and not shots_done.has("dead") and dead_t > 4.0:
		shots_done["dead"] = true
		_shot("shot_dead")
		print("[autotest] dead floor=%d cause=%d seed=%d" % [floor_count, rules.death, run_seed])
		get_tree().quit()

## 自動試玩選哪一張：--pick 指定的那一派優先（沒拿過的先拿，才集得滿），沒有那一派的卡就補血，再沒有就第一張
func _auto_choice() -> int:
	var want := ["feed", "stab", "magic"].find(auto_pick)
	var ids := rules.offers_now()
	var best := 0
	var top := 0
	for i in ids.size():
		var score := 0
		if want >= 0 and Rules.flow_of(ids[i]) == want:
			score = 3 if rules.skills[ids[i]] == 0 else 2
		elif want >= 0 and ids[i] == Rules.Skill.HEART:
			score = 1
		if score > top:
			top = score
			best = i
	return best

func _shot(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var dir := OS.get_cmdline_user_args()[-1] if OS.get_cmdline_user_args().size() > 1 else "user://"
	img.save_png(dir.path_join(name + ".png"))
