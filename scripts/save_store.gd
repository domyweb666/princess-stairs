extends RefCounted
## 存檔：最高紀錄、聲音開關、累計數字、拿到的成就、寶石和衣服。讀寫檔案只准在這支。
## 先寫暫存檔再換名字，寫到一半當掉時舊存檔還在。內容不合理的欄位回到預設值，不影響其他欄位。

const Outfits := preload("res://scripts/outfits.gd")
const PATH := "user://save.cfg"
const NUM_MAX := 1000000000     # 超過這個數字只可能是檔案被改過
const STOMP_RULES := 2          # 踩怪連擊規則第幾版：改到舊紀錄不能比的時候加一（2 = 一條命，多米 2026-12-24）
const SIZE_RULES := 2           # 變大變小規則第幾版，改到舊紀錄不能比就加一
const MODES := ["classic", "dive", "stomp", "size"]      # 原本、連續墜落、踩怪連擊、變大變小；標題照這個順序換

var best := 0
var mode := "stomp"              # 目前選的玩法，MODES 其中一個；沒選過的人玩踩怪連擊
var dive_best := 0               # 連續墜落的最高分
var stomp_best := 0              # 踩怪連擊的最高分
var size_best := 0               # 變大變小的最高分
var stomp_old := {}              # 踩怪連擊改成一條命之前的紀錄：不能跟現在的比，收在這裡不刪，畫面不用
var music_on := true
var sfx_on := true
var totals := {"games": 0, "floors": 0, "kills": 0}
var stomp := {"floor": 0, "kills": 0, "powers": 0}     # 踩怪連擊自己的累計，算成就用；powers 是拿過哪幾種能力（一種一個位元）
var gems := 0                    # 存著可以換衣服的寶石
var owned := {Outfits.FIRST: true}       # 有哪幾套衣服 id -> true
var worn := Outfits.FIRST        # 現在穿哪套，一定是 owned 裡的
var ad_rounds := 0               # 離上一次全螢幕廣告玩了幾局
var got := {}                    # 拿到的成就 id -> true
var unseen := {}                 # 拿到了、還沒在成就頁看過的
var read_only := false           # 自動試玩、截圖用：照常計算，但不寫檔
var problem := ""                # 有字就要給玩家看

var _path := PATH


func _init(path: String = PATH) -> void:
	_path = path


func load_file(known_ids: Array) -> void:
	var from := _path
	if not FileAccess.file_exists(from) and _path == PATH:   # 改名前的存檔在舊名字的資料夾
		from = OS.get_user_data_dir().get_base_dir().path_join("小朋友下樓梯/save.cfg")
	if not FileAccess.file_exists(from):
		return
	var cf := ConfigFile.new()
	var err := cf.load(from)
	if err != OK:
		push_error("save_store：存檔讀不進來（錯誤碼 %d）" % err)
		problem = "存檔壞掉了，紀錄從 0 開始"
		return
	best = _num(cf, "game", "best")
	var m: Variant = cf.get_value("game", "mode", "")
	if m is String and m in MODES:
		mode = m
	elif cf.has_section_key("game", "dive"):      # 只有兩種玩法時的存檔記的是「是不是連續墜落」
		mode = "dive" if _flag(cf, "game", "dive") else "classic"
	dive_best = _num(cf, "game", "dive_best")
	if cf.get_value("game", "size_rules", 1) == SIZE_RULES:
		size_best = _num(cf, "game", "size_best")
	var fresh: bool = _stash_old_stomp(cf)
	if not fresh:
		stomp_best = _num(cf, "game", "stomp_best")
	music_on = _flag(cf, "sound", "music")
	sfx_on = _flag(cf, "sound", "sfx")
	for key in totals:
		totals[key] = _num(cf, "totals", key)
	if not fresh:
		for key in stomp:
			stomp[key] = _num(cf, "stomp", key)
	ad_rounds = _num(cf, "ads", "rounds")
	gems = _num(cf, "wallet", "gems")
	for o in Outfits.LIST:           # 不認得的衣服直接略過
		var has: Variant = cf.get_value("wallet", "own_" + o.id, false)
		if has is bool and has:
			owned[o.id] = true
	var on: Variant = cf.get_value("wallet", "worn", Outfits.FIRST)
	worn = on if on is String and owned.has(on) else Outfits.FIRST
	for id in known_ids:
		if fresh and id.begins_with("s_"):
			continue
		if cf.get_value("got", id, false) is bool and cf.get_value("got", id, false):
			got[id] = true
			if cf.get_value("unseen", id, false) is bool and cf.get_value("unseen", id, false):
				unseen[id] = true


## 存檔是舊規則的：最高分、累計、成就搬到 stomp_old，回傳 true（踩怪連擊從 0 開始）。寶石和衣服不動
func _stash_old_stomp(cf: ConfigFile) -> bool:
	if cf.has_section("stomp_old"):
		for key in cf.get_section_keys("stomp_old"):
			stomp_old[key] = cf.get_value("stomp_old", key)
	var rules: Variant = cf.get_value("game", "stomp_rules", 1)
	if rules is int and rules >= STOMP_RULES:
		return false
	if stomp_old.is_empty():
		if cf.has_section_key("game", "stomp_best"):
			stomp_old["best"] = cf.get_value("game", "stomp_best")
		for section in ["stomp", "got"]:
			if cf.has_section(section):
				for key in cf.get_section_keys(section):
					if section == "stomp" or key.begins_with("s_"):
						stomp_old[key] = cf.get_value(section, key)
	return true


## 換到下一種（d = 1）或上一種（d = -1）玩法
func turn_mode(d: int) -> void:
	mode = MODES[posmod(MODES.find(mode) + d, MODES.size())]


## 目前這種玩法的最高紀錄：原本看樓層，其他看分數
func top() -> int:
	return {"classic": best, "dive": dive_best, "stomp": stomp_best, "size": size_best}[mode]


func earn(n: int) -> void:
	gems = mini(gems + n, NUM_MAX)


## 用寶石換一套並穿上。不夠、已經有、沒這套都回傳 false，什麼都不變
func buy(id: String) -> bool:
	if owned.has(id) or not Outfits.has(id) or gems < Outfits.find(id).price:
		return false
	gems -= Outfits.find(id).price
	owned[id] = true
	worn = id
	return true


func wear(id: String) -> bool:
	if not owned.has(id):
		return false
	worn = id
	return true


## 下一套換得起了嗎
func can_buy_next() -> bool:
	var o := Outfits.next(owned)
	return not o.is_empty() and gems >= o.price


func save() -> void:
	if read_only:
		return
	var cf := ConfigFile.new()
	cf.set_value("game", "best", best)
	cf.set_value("game", "mode", mode)
	cf.set_value("game", "dive_best", dive_best)
	cf.set_value("game", "size_best", size_best)
	cf.set_value("game", "size_rules", SIZE_RULES)
	cf.set_value("game", "stomp_best", stomp_best)
	cf.set_value("game", "stomp_rules", STOMP_RULES)
	for key in stomp_old:
		cf.set_value("stomp_old", key, stomp_old[key])
	cf.set_value("sound", "music", music_on)
	cf.set_value("sound", "sfx", sfx_on)
	for key in totals:
		cf.set_value("totals", key, totals[key])
	for key in stomp:
		cf.set_value("stomp", key, stomp[key])
	cf.set_value("ads", "rounds", ad_rounds)
	cf.set_value("wallet", "gems", gems)
	cf.set_value("wallet", "worn", worn)
	for id in owned:
		cf.set_value("wallet", "own_" + id, true)
	for id in got:
		cf.set_value("got", id, true)
	for id in unseen:
		cf.set_value("unseen", id, true)
	var err := cf.save(_path + ".tmp")
	if err == OK:
		err = DirAccess.rename_absolute(_path + ".tmp", _path)
	if err != OK:
		push_error("save_store：存檔寫不進去（錯誤碼 %d）" % err)
	problem = "" if err == OK else "存檔寫不進去，這次的紀錄沒有留下來"


func _num(cf: ConfigFile, section: String, key: String) -> int:
	var v: Variant = cf.get_value(section, key, 0)
	if v is int and v >= 0 and v <= NUM_MAX:
		return v
	push_error("save_store：%s/%s 的內容不對，回到 0" % [section, key])
	problem = "存檔有一部分壞掉了，壞掉的數字從 0 開始"
	return 0


func _flag(cf: ConfigFile, section: String, key: String) -> bool:
	var v: Variant = cf.get_value(section, key, true)
	return v if v is bool else true
