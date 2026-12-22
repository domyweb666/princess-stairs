extends RefCounted
## 存檔：最高紀錄、聲音開關、累計數字、拿到的成就。讀寫檔案只准在這支。
## 先寫暫存檔再換名字，寫到一半當掉時舊存檔還在。內容不合理的欄位回到預設值，不影響其他欄位。

const PATH := "user://save.cfg"
const NUM_MAX := 1000000000     # 超過這個數字只可能是檔案被改過
const MODES := ["classic", "dive", "stomp"]      # 原本、連續墜落、踩怪連擊；標題照這個順序換

var best := 0
var mode := "dive"               # 目前選的玩法，MODES 其中一個
var dive_best := 0               # 連續墜落的最高分
var stomp_best := 0              # 踩怪連擊的最高分
var music_on := true
var sfx_on := true
var totals := {"games": 0, "floors": 0, "kills": 0}
var stomp := {"floor": 0, "kills": 0, "powers": 0}     # 踩怪連擊自己的累計，算成就用；powers 是拿過哪幾種能力（一種一個位元）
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
	else:                            # 只有兩種玩法時的存檔記的是「是不是連續墜落」
		mode = "dive" if _flag(cf, "game", "dive") else "classic"
	dive_best = _num(cf, "game", "dive_best")
	stomp_best = _num(cf, "game", "stomp_best")
	music_on = _flag(cf, "sound", "music")
	sfx_on = _flag(cf, "sound", "sfx")
	for key in totals:
		totals[key] = _num(cf, "totals", key)
	for key in stomp:
		stomp[key] = _num(cf, "stomp", key)
	ad_rounds = _num(cf, "ads", "rounds")
	for id in known_ids:
		if cf.get_value("got", id, false) is bool and cf.get_value("got", id, false):
			got[id] = true
			if cf.get_value("unseen", id, false) is bool and cf.get_value("unseen", id, false):
				unseen[id] = true


## 換到下一種（d = 1）或上一種（d = -1）玩法
func turn_mode(d: int) -> void:
	mode = MODES[posmod(MODES.find(mode) + d, MODES.size())]


## 目前這種玩法的最高紀錄：原本看樓層，另外兩種看分數
func top() -> int:
	return {"classic": best, "dive": dive_best, "stomp": stomp_best}[mode]


func save() -> void:
	if read_only:
		return
	var cf := ConfigFile.new()
	cf.set_value("game", "best", best)
	cf.set_value("game", "mode", mode)
	cf.set_value("game", "dive_best", dive_best)
	cf.set_value("game", "stomp_best", stomp_best)
	cf.set_value("sound", "music", music_on)
	cf.set_value("sound", "sfx", sfx_on)
	for key in totals:
		cf.set_value("totals", key, totals[key])
	for key in stomp:
		cf.set_value("stomp", key, stomp[key])
	cf.set_value("ads", "rounds", ad_rounds)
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
