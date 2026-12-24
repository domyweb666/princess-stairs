extends "res://scripts/rules/stairs_table.gd"
## 變大變小玩法的難度表（data/stairs_size.json）。共用欄位照 stairs_table.gd 讀，這裡只多讀這個玩法自己的幾條曲線。
## 每條都是 [樓層, 值] 的點，機率一律是千分之幾。

var gate_gap: PackedInt64Array = []          # 關卡隔幾層（十分之一層），越深越密
var both_permille: PackedInt64Array = []     # 關卡是「二選一」的機率
var spike_permille: PackedInt64Array = []    # 一段地板裡有一格是尖刺的機率
var spring_permille: PackedInt64Array = []   # 每一格地板是彈簧的機率
var ice_permille: PackedInt64Array = []      # 每一格地板是冰的機率
var cake_permille: PackedInt64Array = []     # 這層放蛋糕的機率


static func load_size(path: String) -> RefCounted:
	var t: RefCounted = new()
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		t.errors.append("%s 讀不到或不是合法的 JSON" % path)
		return t
	t._read(data)
	return t


func _read(d: Dictionary) -> void:
	super._read(d)
	rest_every = int(d.get("rest_every", 20))
	gate_gap = _read_curve(d, "gate_gap", 20, 100)
	both_permille = _read_curve(d, "both_permille", 0, 600)
	spike_permille = _read_curve(d, "size_spike_permille", 0, 900)
	spring_permille = _read_curve(d, "spring_permille", 0, 400)
	ice_permille = _read_curve(d, "ice_permille", 0, 400)
	cake_permille = _read_curve(d, "cake_permille", 100, 1000)


func at(curve: PackedInt64Array, level: int) -> int:
	return lerp_table(curve, level)
