extends RefCounted
## 存檔：紀錄、累計寶石（決定解鎖到哪）、穿哪套、設定。網頁存在瀏覽器裡，其他平台存 user://dive.json。
## 內容不合理的欄位回到預設值，不影響其他欄位。

const Data := preload("res://scripts/dive/dive_data.gd")
const PATH := "user://dive.json"
const VERSION := 1

var best := 0                   # 最深幾樓
var best_combo := 0
var runs := 0
var wins := 0
var hard := 0                   # 塔長高幾級，通關後才有
var hard_open := 0              # 最多可以選到幾級
var total := 0                  # 撿過的寶石總數
var worn := "blue"
var music := 2                  # 0 到 3
var sfx := 3
var shake := 1.0
var lefty := false
var kept := {}                  # 玩到一半離開時先記下來，下次打開補進紀錄
var read_only := false
var _js: JavaScriptObject


func _init(js: JavaScriptObject = null) -> void:
	_js = js


func load_file() -> void:
	var raw := ""
	if _js != null:
		raw = str(_js.load())
	elif FileAccess.file_exists(PATH):
		raw = FileAccess.get_file_as_string(PATH)
	if raw == "":
		return
	var d: Variant = JSON.parse_string(raw)
	if not d is Dictionary:
		return
	best = _num(d, "best", 0, 99999)
	best_combo = _num(d, "best_combo", 0, 99999)
	runs = _num(d, "runs", 0, 9999999)
	wins = _num(d, "wins", 0, 9999999)
	hard_open = _num(d, "hard_open", 0, Data.HARD_MAX)
	hard = mini(_num(d, "hard", 0, Data.HARD_MAX), hard_open)
	total = _num(d, "total", 0, 999999999)
	music = _num(d, "music", 2, 3)
	sfx = _num(d, "sfx", 3, 3)
	shake = clampf(float(d.shake), 0.0, 1.0) if d.get("shake") is float else 1.0
	lefty = d.get("lefty") == true
	var w: Variant = d.get("worn", "blue")
	worn = w if w is String and w in outfits() else "blue"
	var k: Variant = d.get("kept", {})
	if k is Dictionary and not k.is_empty():        # 上次玩到一半就被關掉
		runs += 1
		best = maxi(best, _num(k, "floor", 0, 99999))
		best_combo = maxi(best_combo, _num(k, "combo", 0, 99999))
		total += _num(k, "got", 0, 999999)
		store()


func _num(d: Dictionary, key: String, normal: int, most: int) -> int:
	var v: Variant = d.get(key, normal)
	return clampi(int(v), 0, most) if v is float or v is int else normal


func store() -> void:
	if read_only:
		return
	var s := JSON.stringify({"v": VERSION, "best": best, "best_combo": best_combo, "runs": runs, "wins": wins, "hard": hard, "hard_open": hard_open,
		"total": total, "worn": worn, "music": music, "sfx": sfx, "shake": float(shake), "lefty": lefty, "kept": kept})
	if _js != null:
		_js.store(s)
		return
	var f := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(s)
	f.close()
	DirAccess.rename_absolute(PATH + ".tmp", PATH)


# ---------- 解開了什麼 ----------

func guns() -> Array:
	return Data.START_GUNS + _open("gun")


func relics() -> Array:
	return Data.START_RELICS + _open("relic")


func outfits() -> Array:
	return ["blue"] + _open("outfit")


func _open(kind: String) -> Array:
	var out: Array = []
	for u in Data.UNLOCKS:
		if u[1] == kind and total >= u[0]:
			out.append(u[2])
	return out


## 要累積到多少才解開，已經有的回傳 0
static func need(kind: String, id: Variant) -> int:
	for u in Data.UNLOCKS:
		if u[1] == kind and u[2] == id:
			return u[0]
	return 0


## 下一個解鎖：[從多少開始, 到多少]，全部解開了回傳空的
func next_goal() -> Array:
	var from := 0
	for u in Data.UNLOCKS:
		if total < u[0]:
			return [from, u[0]]
		from = u[0]
	return []


## 玩到一半被切走：先存著
func keep(r) -> void:
	if r.tick < 120:
		return
	kept = {"floor": r.floor_n(), "combo": r.best_combo, "got": r.got}
	store()


## 一局結束：記紀錄、算解鎖、存檔
func bank(r, win: bool) -> Dictionary:
	var was := total
	var deep: int = r.floor_n()
	var out := {"old_best": best, "record": deep > best, "floor": deep, "got": r.got, "was": was, "new": [], "first": runs == 0}
	runs += 1
	kept = {}
	best = maxi(best, deep)
	best_combo = maxi(best_combo, r.best_combo)
	total += r.got
	for u in Data.UNLOCKS:
		if was < u[0] and total >= u[0]:
			out["new"].append(u)
	if win:
		wins += 1
		if int(r.opts.hard) >= hard_open and hard_open < Data.HARD_MAX:
			hard_open += 1
			hard = hard_open
			out.taller = hard_open
	store()
	return out
