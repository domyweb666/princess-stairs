extends RefCounted
## 難度表：讀 data/stairs.json，換成整數分段表，並檢查硬下限。
## 任何一點低於硬下限，整份拒讀（errors 不是空的），遊戲改用內建的安全表。

const KIND_NAMES := ["normal", "spike", "left", "right", "fragile", "spring"]

# 硬下限
const FLOOR_LEVEL_MS: int = 300          # 一次常常掉兩三層，一層 300 ms 大約是每次落地有 0.6 到 0.9 秒看路、走位
const PURE_LEVEL_MS: int = 200          # 單純下樓梯：沒有怪物，難度只靠速度，所以可以更快
const FLOOR_PLAT_W: int = 120               # 規格：最窄 5 格、最寬 7 格
const CEIL_PLAT_W: int = 168
const CEIL_SPIKE_W: int = 312              # 尖刺最寬 13 格：整層 28 格，兩邊還有得閃

var version: int = 0
var level_ms: PackedInt64Array = []        # 攤平的 [層, 值, 層, 值...]
var plat_w_px: PackedInt64Array = []        # 平台寬度（落點容錯），生成時四捨五入到整格
var spike_w_px: PackedInt64Array = []       # 尖刺平台的寬度，要比一般平台寬才寫；沒寫就跟 plat_w_px 一樣
var kind_weight: Array[PackedInt64Array] = []   # 每種平台一條權重曲線，順序跟 KIND_NAMES 一樣；沒寫就是 0
var bat_permille: PackedInt64Array = []      # 這層上方有蝙蝠的機率；沒寫就是 0
var slime_permille: PackedInt64Array = []    # 這層是一般平台時放史萊姆的機率；沒寫就是 0
var item_permille: PackedInt64Array = []     # 這層放道具的機率；沒寫就是 0
var mob_speed_px: PackedInt64Array = []      # 怪物每秒走幾像素
var item_weight: PackedInt64Array = [1, 1, 1]   # 頭盔、時鐘、鐵靴的抽選權重
var dive: bool = false                        # 連續墜落玩法（data/stairs_dive.json）：level_ms 變成天花板往下追的速度
var stomp: bool = false                       # 踩怪往下打玩法（data/stairs_stomp.json）：畫面和天花板跟連續墜落一樣，另外有飄著的怪物
var fly_permille: PackedInt64Array = []      # 踩怪往下打：這層飄著一隻怪物的機率；沒寫就是 0
var rest_every: int = 0                       # 踩怪往下打：每幾樓一個休息層（三塊平台各擺一個能力）；沒寫就是沒有
var bank_px: PackedInt64Array = []           # 踩怪往下打：領獎時一隻把天花板震退幾 px；能力越拿越多，越深震得越少才追得上；沒寫就是 130
var far_px: PackedInt64Array = []            # 踩怪往下打：天花板最多被甩開幾 px，越深跟得越緊；沒寫就是 744
var lives: int = 3                           # 幾條命；踩怪往下打第 6 版是 1（多米 2026-12-24 要超難），第 7 版回到 3
var gem_permille: PackedInt64Array = []      # 從這塊安全平台往下排一條寶石路線的機率；沒寫就是 0
var build: bool = false                       # 寶石升級玩法（data/stairs_build.json）：捲動照原本玩法，平台上和旁邊放寶石，吃了升級選能力
var plat_gem_permille: PackedInt64Array = []  # 寶石升級：這層平台上放一顆寶石的機率；沒寫就是 0
var air_gem_permille: PackedInt64Array = []   # 寶石升級：這層平台旁邊的空中放一顆寶石的機率；沒寫就是 0
var pure: bool = false                        # 單純下樓梯（data/stairs_pure.json）：規則跟原本玩法一樣，沒有怪物和道具，只有捲動越來越快
var errors: PackedStringArray = []


static func load_file(path: String) -> RefCounted:
	var t: RefCounted = new()
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		t.errors.append("讀不到 %s" % path)
		return t
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		t.errors.append("%s 不是合法的 JSON" % path)
		return t
	t._read(data)
	return t


func _read(d: Dictionary) -> void:
	version = int(d.get("version", 0))
	dive = d.get("dive", false) == true
	stomp = dive and d.get("stomp", false) == true
	build = d.get("build", false) == true
	pure = d.get("pure", false) == true
	if pure and (dive or build):
		errors.append("pure 不能跟 dive、build 一起開")
	if build and dive:
		errors.append("build 和 dive 不能同時開")
	level_ms = _read_curve(d, "level_ms", PURE_LEVEL_MS if pure else FLOOR_LEVEL_MS, 100000)
	plat_w_px = _read_curve(d, "plat_w_px", FLOOR_PLAT_W, CEIL_PLAT_W)
	spike_w_px = _read_curve(d, "spike_w_px", FLOOR_PLAT_W, CEIL_SPIKE_W) if d.has("spike_w_px") else plat_w_px
	bat_permille = _read_curve(d, "bat_permille", 0, 1000) if d.has("bat_permille") else PackedInt64Array([0, 0])
	slime_permille = _read_curve(d, "slime_permille", 0, 1000) if d.has("slime_permille") else PackedInt64Array([0, 0])
	item_permille = _read_curve(d, "item_permille", 0, 1000) if d.has("item_permille") else PackedInt64Array([0, 0])
	mob_speed_px = _read_curve(d, "mob_speed_px", 20, 300) if d.has("mob_speed_px") else PackedInt64Array([0, 90])
	gem_permille = _read_curve(d, "gem_permille", 0, 1000) if d.has("gem_permille") else PackedInt64Array([0, 0])
	plat_gem_permille = _read_curve(d, "plat_gem_permille", 0, 1000) if d.has("plat_gem_permille") else PackedInt64Array([0, 0])
	air_gem_permille = _read_curve(d, "air_gem_permille", 0, 1000) if d.has("air_gem_permille") else PackedInt64Array([0, 0])
	fly_permille = _read_curve(d, "fly_permille", 0, 1000) if d.has("fly_permille") else PackedInt64Array([0, 0])
	bank_px = _read_curve(d, "bank_px", 0, 300) if d.has("bank_px") else PackedInt64Array([0, 130])
	far_px = _read_curve(d, "far_px", 380, 744) if d.has("far_px") else PackedInt64Array([0, 744])
	rest_every = int(d.get("rest_every", 0)) if stomp else 0
	lives = int(d.get("lives", 3))
	if lives < 1 or lives > 3:
		errors.append("lives 只能是 1 到 3：%d" % lives)
	if rest_every != 0 and (rest_every < 10 or Array(gem_permille).slice(1).any(func(v): return v is int and v > 0)):
		errors.append("rest_every 至少要 10，而且不能跟寶石路線（gem_permille）一起用")
	if d.has("item_weight"):
		item_weight = PackedInt64Array()
		for w in d.item_weight:
			item_weight.append(maxi(0, int(w)))
		if item_weight.size() != 3 or item_weight[0] + item_weight[1] + item_weight[2] <= 0:
			errors.append("item_weight 要三個數字（頭盔、時鐘、鐵靴），而且不能全是 0")
	var kinds = d.get("kind_weight", {})
	if typeof(kinds) != TYPE_DICTIONARY:
		errors.append("kind_weight 要寫成 {種類: [[樓層, 權重], ...]}")
		kinds = {}
	for key in kinds:
		if not KIND_NAMES.has(key):
			errors.append("kind_weight 裡有不認得的種類：%s" % key)
	for key in KIND_NAMES:
		kind_weight.append(_read_curve(kinds, key, 0, 1000) if kinds.has(key) else PackedInt64Array([0, 0]))
	for i in range(1, kind_weight[0].size(), 2):
		if kind_weight[0][i] <= 0:
			errors.append("一般平台的權重不能是 0")


func _read_curve(d: Dictionary, key: String, lo: int, hi: int) -> PackedInt64Array:
	var out: PackedInt64Array = []
	var pts = d.get(key, [])
	if typeof(pts) != TYPE_ARRAY or pts.is_empty():
		errors.append("%s 沒有任何點" % key)
		return PackedInt64Array([0, lo])
	var last_x: int = -1
	for p in pts:
		var x: int = int(p[0])
		var y: int = int(p[1])
		if x <= last_x:
			errors.append("%s 的樓層要由小到大：%d" % [key, x])
		if y < lo or y > hi:
			errors.append("%s 第 %d 層的值 %d 超出範圍 %d 到 %d" % [key, x, y, lo, hi])
		last_x = x
		out.append(x)
		out.append(y)
	if out[0] != 0:
		errors.append("%s 第一點要從第 0 層開始" % key)
	return out


static func lerp_table(table: PackedInt64Array, x: int) -> int:
	var last: int = table.size() - 2
	if x >= table[last]:
		return table[last + 1]
	var i: int = 0
	while table[i + 2] <= x:
		i += 2
	var x0: int = table[i]
	var y0: int = table[i + 1]
	return y0 + (table[i + 3] - y0) * (x - x0) / (table[i + 2] - x0)


func get_level_ms(level: int) -> int:
	return lerp_table(level_ms, level)


func get_plat_w(level: int) -> int:
	return lerp_table(plat_w_px, level)


func get_spike_w(level: int) -> int:
	return lerp_table(spike_w_px, level)


func get_kind_weights(level: int) -> PackedInt64Array:
	var out: PackedInt64Array = []
	for curve in kind_weight:
		out.append(lerp_table(curve, level))
	return out


func get_bat(level: int) -> int:
	return lerp_table(bat_permille, level)


func get_slime(level: int) -> int:
	return lerp_table(slime_permille, level)


func get_item(level: int) -> int:
	return lerp_table(item_permille, level)


func get_fly(level: int) -> int:
	return lerp_table(fly_permille, level)


func get_bank(level: int) -> int:
	return lerp_table(bank_px, level)


func get_far(level: int) -> int:
	return lerp_table(far_px, level)


func get_gem(level: int) -> int:
	return lerp_table(gem_permille, level)


func get_plat_gem(level: int) -> int:
	return lerp_table(plat_gem_permille, level)


func get_air_gem(level: int) -> int:
	return lerp_table(air_gem_permille, level)


func get_mob_speed(level: int) -> int:
	return lerp_table(mob_speed_px, level)
