extends RefCounted
## 寶石升級玩法的天花板：吃塔怪的臉朝下，牙尖就是會扣血的那條線。只管表情和畫，判定在規則裡。
## 圖一點是 3 px，224 點寬剛好填滿兩面牆中間。
##
## 每一格先設狀態，再 step()，最後 draw()：
##   why     牠為什麼停住："chew" 嚼、"choke" 噎到、"sleep" 吃撐睡著、"ice" 結冰、"hurt" 被扎痛、"" 沒有。沒停的時候要設回 ""
##   teeth   剩幾顆牙，0 到 14。gum：牙齒掉光，不管 teeth 是多少都畫牙齦
##   stuffed 吃了幾隻，3 隻以上臉頰開始鼓，5 隻以上全鼓
## 一下子的動作叫一次就好，會自己播完：bite、eat、burp、stab、boom、bored、regrow。
## 臉往上退由呼叫的人改 tip，這裡不管。

const PX := 3.0
const LEFT := 24.0                 # 左牆內側
const WIDE := 224.0 * PX
const JAW_H := 90.0                # 嘴唇加牙齒
const LIP_H := 30.0                # 其中嘴唇占多高，再下面是牙齒
const EYES := [62.0, 162.0]        # 兩個眼窩中心（圖上第幾點）
const EYE_ROW := 30.0
const EYE_UP := 132.0              # 眼睛中心離牙尖多遠：眼睛下緣剛好碰到嘴唇
const EYE_LOW := 84.0              # 短螢幕放不下整張臉，眼睛最多壓低到這裡，從畫面上緣探出來
const FACE_H := EYE_UP + 78.0      # 張大嘴、臉往上抬的時候眼睛還整顆看得到，要多高
const NEAR := 190.0                # 頭頂離牙尖這麼近：變兇
const CLOSE := 80.0                # 這麼近：張大嘴、發抖
const BITE := 0.24                 # 咬合一下多久
const AFTER := 0.9                 # 咬完的表情留多久
const GULP := 0.3                  # 張嘴接住小怪
const BURP := 1.1                  # 打嗝，前 BURP_OPEN 秒嘴巴張最大
const BURP_OPEN := 0.8
const STAB := 0.8                  # 被扎到
const CRACK := 0.14                # 冰炸開：先裂開，再噴碎冰
const BOOM := 0.95
const BORED := 1.2                 # 不上當
const REGROW := 1.0                # 牙齒長回來
const GROW := 0.35                 # 一顆牙多久長好
const TEETH := 14
const C_MAW := Color("1a1c2c")
const C_TONGUE := Color("5d275d")      # 小怪是紅橘色，舌頭要暗一點才看得到牠
const C_TONGUE_TOP := Color("b13e53")
const C_SPARK := Color("f4f4f4")

## jaw.png 上大大小小 22 根尖牙分成 14 顆：[從第幾點開始, 幾點寬]，照「最後才掉」排。
## 排前面的 6 顆是單獨一根，後面 8 顆是一大一小兩根，所以滿的時候跟原圖一樣，剩 6 顆以下看到幾根就是幾顆。
const TOOTH := [[112, 14], [28, 14], [175, 12], [19, 9], [103, 9], [168, 7],
		[210, 14], [84, 19], [0, 19], [145, 23], [61, 23], [187, 23], [42, 19], [126, 19]]

## 這些眼睛的重點在正中間，露一半看不出來，短螢幕要再低一點（咬到護盾的 hurt 本來就這樣）
const LOW_EYES := ["hurt", "stab", "chew", "choke", "burp", "sleep", "bored", "boom"]
## 這些眼睛沒有瞳孔
const NO_PUPIL := ["hurt", "dizzy", "shut", "stab", "chew", "burp", "sleep", "boom"]

var tex := {}
var t := 0.0
var bite_t := 9.0                  # 咬下去之後過了幾秒
var blocked := false               # 這一口咬在護盾上
var gap := 999.0                   # 公主頭頂離牙尖多遠
var look := Vector2.ZERO           # 公主在螢幕哪裡
var held := 0                      # 停捲已經停了幾拍，0 是沒有停
var still := false                 # 選卡、死掉：不追人
var why := ""                      # 牠為什麼停住
var teeth := TEETH
var gum := false
var stuffed := 0
var eat_t := 9.0                   # 下面這幾個都是「過了幾秒」
var burp_t := 9.0
var stab_t := 9.0
var boom_t := 9.0
var bored_t := 9.0
var regrow_t := 9.0
var eat_x := 360.0                 # 小怪從哪裡進嘴巴（螢幕座標）
var prickly := false               # 上一隻身上插著尖刺
var grow := PackedFloat32Array()   # 每顆牙長出來多少，0 到 1


func _init() -> void:
	for n in ["head", "jaw", "back_teeth", "skin", "pupil", "pupil_thin", "brow_calm", "brow_angry", "brow_mad",
			"eye_normal", "eye_calm", "eye_angry", "eye_mad", "eye_shut", "eye_hurt", "eye_dizzy",
			"eye_chew", "eye_choke", "eye_burp", "eye_stab", "eye_sleep", "eye_bored", "eye_boom",
			"ice_head", "ice_skin", "ice_jaw", "ice_back_teeth", "ice_eye_normal", "ice_pupil", "ice_brow_calm",
			"sick_head", "sick_skin", "sick_jaw", "sick_cheek", "sick_brow_angry", "cheek", "gum", "ice_gum", "icicles", "frost", "crack",
			"chunk_0", "chunk_1", "chunk_2", "tear", "bubble_0", "bubble_1", "bubble_2", "z", "z_small", "gas_0", "gas_1", "prick", "mob_spikes"]:
		tex[n] = load("res://assets/beast/%s.png" % n)
	tex.food = load("res://assets/mobs/slime_1.png")
	tex.food_flat = load("res://assets/mobs/slime_dead.png")
	grow.resize(TEETH)
	grow.fill(1.0)


func reset() -> void:
	bite_t = 9.0
	held = 0
	gap = 999.0
	why = ""
	teeth = TEETH
	gum = false
	stuffed = 0
	eat_t = 9.0
	burp_t = 9.0
	stab_t = 9.0
	boom_t = 9.0
	bored_t = 9.0
	regrow_t = 9.0
	prickly = false
	grow.fill(1.0)


func bite(on_shield: bool) -> void:
	bite_t = 0.0
	blocked = on_shield


## 小怪飛進嘴裡。x：螢幕座標。spiky：身上插著尖刺。要不要停住、嚼還是噎到，由 why 決定
func eat(x: float, spiky: bool) -> void:
	eat_t = 0.0
	eat_x = clampf(x, LEFT + 126.0, LEFT + WIDE - 126.0)
	prickly = spiky


func burp() -> void:
	burp_t = 0.0


## 被尖刺碎片扎到
func stab() -> void:
	stab_t = 0.0


## 冰炸開。why 可以同時設回 ""，裂開那一下還是會畫成冰的
func boom() -> void:
	boom_t = 0.0


## 不上當：停太多次，這次不理你
func bored() -> void:
	bored_t = 0.0


## 牙齒掉光之後長回來。gum 要先設回 false、teeth 設成長回幾顆
func regrow() -> void:
	regrow_t = 0.0
	grow.fill(0.0)


func step(delta: float) -> void:
	t += delta
	bite_t += delta
	eat_t += delta
	burp_t += delta
	stab_t += delta
	boom_t += delta
	bored_t += delta
	regrow_t += delta
	for i in TEETH:                    # 掉牙是一下子，長牙是慢慢冒出來
		grow[i] = minf(grow[i] + delta / GROW, 1.0) if i < teeth and not gum else 0.0


func mood() -> String:
	if bite_t < BITE:
		return "mad"
	if bite_t < AFTER:                 # 咬到護盾會痛，咬到人就滿足
		return "hurt" if blocked else "calm"
	if boom_t < BOOM:
		return "boom"
	if burp_t < BURP:
		return "burp"
	if eat_t < GULP and why in ["", "chew", "choke"]:
		return "eat"
	if why != "":
		return "stab" if why == "hurt" else why
	if stab_t < STAB:
		return "stab"
	if regrow_t < REGROW:
		return "regrow"
	if held > 0:                       # 剛被震到先痛一下再暈
		return "hurt" if held < 9 else "dizzy"
	if bored_t < BORED:
		return "bored"
	if gum:                            # 沒牙兇不起來
		return "shut" if fposmod(t, 3.4) < 0.12 else "sad"
	if still:
		return "normal"
	if gap < CLOSE:
		return "mad"
	if gap < NEAR:
		return "angry"
	return "shut" if fposmod(t, 3.4) < 0.12 else "normal"


## 嘴張多開（幾點）：下巴不動，整張臉往上抬，牙尖才會一直對著受傷線
func _maw() -> float:
	if bite_t < BITE:
		return 0.0
	if bite_t < AFTER:
		return 0.0 if blocked else roundf(absf(sin(bite_t * 14.0)) * 4.0)      # 嚼
	match mood():
		"boom":
			return 5.0 if boom_t < CRACK else 8.0
		"burp":
			return 14.0 if burp_t < BURP_OPEN else 5.0
		"eat":
			return 12.0 if eat_t < GULP * 0.7 else 3.0
		"chew":
			return roundf(absf(sin(t * 13.0)) * 7.0)
		"choke":
			return 9.0
		"sleep":
			return 2.0 + roundf(sin(t * 2.2) * 2.0)
		"ice":
			return 5.0
		"stab":
			return 6.0
		"sad":
			return 4.0 if gap < NEAR and not still else 0.0
		"regrow", "bored":
			return 0.0
	if held > 0:
		return 4.0
	if still or gum or gap >= NEAR:
		return 0.0
	return 10.0 if gap < CLOSE else 5.0


## 牙齒往下多少：只有咬下去那一下會超過受傷線（那時候公主是無敵的）
func _drop() -> float:
	if bite_t < BITE * 0.5:
		return 18.0
	return 9.0 if bite_t < BITE else 0.0


## 牙齒要不要發抖
func _shaking(m: String) -> bool:
	match m:
		"mad":
			return bite_t >= BITE
		"burp":
			return burp_t < BURP_OPEN
		"stab":
			return stab_t < STAB * 0.5
		"boom":
			return boom_t < CRACK
		"choke":
			return true
	return false


## 整張臉用哪一套顏色：冰、噎到的綠、平常
func _tone(m: String) -> String:
	if m == "ice" or (m == "boom" and boom_t < CRACK):
		return "ice_"
	return "sick_" if m == "choke" else ""


## tip：牙尖的 y。safe：瀏海下緣
func draw(ci: CanvasItem, tip: float, safe: float) -> void:
	var m := mood()
	var tone := _tone(m)
	var maw := _maw() * PX
	var shiver := 0.0
	if _shaking(m):
		shiver = PX if int(t * 24.0) % 2 == 0 else -PX
	var jaw := tip - JAW_H + _drop()
	# 短螢幕上臉不往上抬，不然最兇的時候眼睛反而看不到
	var eye := maxf(tip - EYE_UP - maw, minf(snappedf(safe, PX) + PX, tip - EYE_LOW)) + _drop()
	if m in LOW_EYES and tone != "ice_":
		eye = maxf(eye, minf(27.0, tip - 69.0))
	var head := eye - EYE_ROW * PX
	var up := head
	while up > -30.0:                  # 臉上面用皮補滿，瀏海後面也有，不留黑條；多一點給畫面震動
		up -= 64.0 * PX
		_put(ci, tone + "skin", Vector2(LEFT, up))
	# 臉只畫到嘴唇，不然會從牙縫露出來
	var show := minf(64.0 * PX, jaw - maw + LIP_H - PX * 2 - head)
	_part(ci, tone + "head", Vector2(LEFT, head), Rect2(0, 0, 224, show / PX))
	if tone == "ice_":
		_part(ci, "frost", Vector2(LEFT, head), Rect2(0, 0, 224, show / PX))
	if m == "boom" and tone == "ice_":
		_part(ci, "crack", Vector2(LEFT, head), Rect2(0, 0, 224, show / PX))
	if maw > 0.0:
		ci.draw_rect(Rect2(LEFT, jaw - maw, WIDE, maw + PX * 5), C_MAW)
		if not gum:
			_put(ci, ("ice_" if tone == "ice_" else "") + "back_teeth", Vector2(LEFT, jaw - maw))
		_mouthful(ci, m, jaw, maw)
	_part(ci, tone + "jaw", Vector2(LEFT, jaw), Rect2(0, 0, 224, LIP_H / PX))
	_teeth(ci, tone, jaw + LIP_H, shiver)
	if tone == "ice_":
		_put(ci, "icicles", Vector2(LEFT, jaw + LIP_H))
	if m == "choke":                   # 刺從嘴唇戳出來
		_put(ci, "prick", Vector2(snappedf(eat_x, PX) - 8 * PX, jaw - 5 * PX))
	_cheeks(ci, m, tone, jaw)
	for i in 2:
		_eye(ci, Vector2(LEFT + EYES[i] * PX, eye), m, i == 1, tone)
	_extras(ci, m, eye, jaw, tip)


## 嘴巴裡面：舌頭、正在嚼的小怪
func _mouthful(ci: CanvasItem, m: String, jaw: float, maw: float) -> void:
	if maw <= PX * 3 or m not in ["eat", "chew", "choke", "burp"]:
		return
	var x := snappedf(eat_x, PX) if m != "burp" else LEFT + WIDE / 2.0
	ci.draw_rect(Rect2(x - 26 * PX, jaw - maw + PX * 5, 52 * PX, maw), C_TONGUE)
	ci.draw_rect(Rect2(x - 22 * PX, jaw - maw + PX * 4, 44 * PX, PX * 2), C_TONGUE_TOP)
	if m in ["eat", "chew"]:           # 剛進去還是整隻，嚼的時候已經扁了
		var food: Texture2D = tex.food if m == "eat" else tex.food_flat
		var wag := snappedf(sin(t * 20.0) * 6.0 * PX, PX) if m == "chew" else 0.0
		var size := food.get_size() * PX
		var at := Vector2(x - 7 * PX + wag, jaw - size.y + PX * (3 if m == "eat" else 1))
		if m == "eat" and prickly:
			_put(ci, "mob_spikes", at - Vector2(0, 4 * PX))
		ci.draw_texture_rect(food, Rect2(at, size), false)


## 一整排牙齒。y：牙根。掉了的地方露出牙齦
func _teeth(ci: CanvasItem, tone: String, y: float, shiver: float) -> void:
	var rows := (JAW_H - LIP_H) / PX
	var root := LIP_H / PX
	var full := not gum and teeth >= TEETH
	for i in TEETH:
		full = full and grow[i] >= 1.0
	if full:
		_part(ci, tone + "jaw", Vector2(LEFT + shiver, y), Rect2(0, root, 224, rows))
		return
	for i in TEETH:
		var x: float = TOOTH[i][0]
		var w: float = TOOTH[i][1]
		var tall := roundf(rows * grow[i]) if i < teeth and not gum else 0.0
		if tall < rows:
			_part(ci, "ice_gum" if tone == "ice_" else "gum", Vector2(LEFT + x * PX, y - PX), Rect2(x, 0, w, 8))
		if tall > 0.0:                 # 還在長的時候只露出下面那一段，看起來就是從牙齦冒出來
			_part(ci, tone + "jaw", Vector2(LEFT + x * PX + shiver, y), Rect2(x, root + rows - tall, w, tall))
		if regrow_t < REGROW and tall > 0.0 and (int(t * 12.0) + i) % 3 == 0:
			var at := Vector2(LEFT + (x + floorf(w / 2.0)) * PX, y + tall * PX - PX * 4)
			ci.draw_rect(Rect2(at - Vector2(PX * 2, 0), Vector2(PX * 5, PX)), C_SPARK)
			ci.draw_rect(Rect2(at - Vector2(0, PX * 2), Vector2(PX, PX * 5)), C_SPARK)


## 鼓起來的臉頰。嚼的時候左右輪流鼓，吃了好幾隻之後一直鼓著
func _cheeks(ci: CanvasItem, m: String, tone: String, jaw: float) -> void:
	if tone == "ice_" or m == "boom":
		return
	var out := [0.0, 0.0]              # 露出來幾點
	if stuffed >= 3:
		out = [40.0, 40.0] if stuffed >= 5 else [28.0, 28.0]
	if m == "chew":
		var left := sin(t * 6.5) > 0.0
		out = [44.0 if left else 32.0, 32.0 if left else 44.0]
	elif m in ["choke", "sleep"]:
		out = [40.0, 40.0]
	for i in 2:
		if out[i] <= 0.0:
			continue
		# 圓球靠牆的那一邊切掉，不能畫到牆上
		var n := "sick_cheek" if tone == "sick_" else "cheek"
		var at := Vector2(LEFT if i == 0 else LEFT + WIDE - out[i] * PX, jaw - 20 * PX)
		_part(ci, n, at, Rect2(48.0 - out[i], 0, out[i], 36), i == 1)


func _eye(ci: CanvasItem, mid: Vector2, m: String, right: bool, tone: String) -> void:
	var kind := m
	match m:
		"ice", "eat", "sad":
			kind = "normal"
		"regrow":
			kind = "angry"
		"boom":
			kind = "normal" if tone == "ice_" else "boom"
	if tone == "ice_":                 # 凍住了，眼睛不會動
		_put(ci, "ice_eye_normal", mid - Vector2(23, 15) * PX, right)
		var s: Vector2 = tex.ice_pupil.get_size() * PX
		ci.draw_texture_rect(tex.ice_pupil, Rect2((mid - s / 2.0).snapped(Vector2(PX, PX)), s), false)
		_put(ci, "ice_brow_calm", mid - Vector2(27, 27) * PX, right)
		return
	_put(ci, "eye_" + kind, mid - Vector2(23, 15) * PX, right)
	if kind in NO_PUPIL:
		return
	var to := look - mid
	var p: Texture2D = tex["pupil_thin" if kind in ["mad", "choke"] else "pupil"]
	var off := Vector2(clampf(to.x * 0.09, -33.0, 33.0), clampf(to.y * 0.03, 3.0, 15.0))
	if m == "bored":                   # 眼珠轉到公主的另一邊，不看她
		off = Vector2(-24.0 if look.x > LEFT + WIDE / 2.0 else 24.0, 15.0)
	elif m == "choke":                 # 鬥雞眼，一直抖
		off = Vector2((-18.0 if right else 18.0) + (PX if int(t * 16.0) % 2 == 0 else 0.0), 0.0)
	elif m == "eat":                   # 看著嘴裡的東西
		off = Vector2(clampf((eat_x - mid.x) * 0.09, -33.0, 33.0), 18.0)
	var at := mid + off - p.get_size() * PX / 2.0
	ci.draw_texture_rect(p, Rect2(at.snapped(Vector2(PX, PX)), p.get_size() * PX), false)
	if m in ["sad", "choke"]:          # 兇的眉毛左右對調就是八字眉
		_put(ci, ("sick_" if tone == "sick_" else "") + "brow_angry", mid - Vector2(27, 27) * PX, not right)
	elif m == "bored":                 # 一邊挑眉
		_put(ci, "brow_calm", mid - Vector2(27, 30 if right else 22) * PX, right)
	elif kind != "calm":
		_put(ci, "brow_" + ("calm" if kind == "normal" else kind), mid - Vector2(27, 27 if kind == "normal" else 25) * PX, right)


## 眼淚、鼻涕泡泡、Z、臭氣、碎冰
func _extras(ci: CanvasItem, m: String, eye: float, jaw: float, tip: float) -> void:
	match m:
		"stab", "choke":
			for i in 2:
				var fall := fposmod(t * 1.8 + i * 0.5, 1.0)
				var x: float = LEFT + (EYES[i] + (17.0 if i == 1 else -24.0)) * PX
				_put(ci, "tear", Vector2(x, snappedf(eye + 12.0 + fall * 54.0, PX)))
		"sleep":
			var n := "bubble_%d" % clampi(roundi(1.0 + sin(t * 2.2) * 1.4), 0, 2)
			var s: Vector2 = tex[n].get_size() * PX
			_put(ci, n, Vector2(LEFT + 123 * PX, eye + 12 * PX - snappedf(s.y / 2.0, PX)))
			for i in 3:
				var f := fposmod(t * 0.5 + i / 3.0, 1.0)
				_put(ci, "z" if i == 1 else "z_small", Vector2(LEFT + (178.0 + i * 9.0) * PX + f * 24.0, tip - 21.0 - f * 105.0).snapped(Vector2(PX, PX)))
		"burp":
			if burp_t < BURP_OPEN:         # 從喉嚨往下噴，最多到牙尖
				for i in 5:
					var f := fposmod(burp_t * 2.6 + i * 0.37, 1.0)
					var at := Vector2(LEFT + (8.0 + i * 43.0) * PX, lerpf(jaw - 45.0, tip - 57.0, f))
					_put(ci, "gas_%d" % (int(burp_t * 10.0 + i) % 2), at.snapped(Vector2(PX, PX)))
		"boom":
			if boom_t >= CRACK:
				var s := boom_t - CRACK
				for i in 18:               # 從臉上往外噴再掉下來，位置照編號排，每次都一樣
					var x0 := LEFT + (12.0 + i * 11.6) * PX
					var y0 := jaw - 60.0 + (i * 37) % 75
					var at := Vector2(x0 + (x0 - 360.0) * 0.9 * s, y0 - (150.0 + (i * 53) % 170) * s + 700.0 * s * s)
					at.x = clampf(at.x, LEFT, LEFT + WIDE - 39.0)
					_put(ci, "chunk_%d" % (i % 3), at.snapped(Vector2(PX, PX)))


func _put(ci: CanvasItem, n: String, at: Vector2, flip: bool = false) -> void:
	var s: Vector2 = tex[n].get_size() * PX
	ci.draw_texture_rect(tex[n], Rect2(at, Vector2(-s.x if flip else s.x, s.y)), false)


## 只畫圖的一塊。part 是圖上的點
func _part(ci: CanvasItem, n: String, at: Vector2, part: Rect2, flip: bool = false) -> void:
	var s := part.size * PX
	ci.draw_texture_rect_region(tex[n], Rect2(at, Vector2(-s.x if flip else s.x, s.y)), part)
