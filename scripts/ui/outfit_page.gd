extends "res://scripts/ui/pixel_page.gd"
## 衣櫃：用寶石換公主的衣服。點格子只是試看，下面那顆大按鈕才會換、才會穿上。
## 上面的公主一直走給你看現在選的這套；剛換到新衣服會跳起來、灑紙片。

const Outfits := preload("res://scripts/outfits.gd")
const PowerArt := preload("res://scripts/ui/power_art.gd")
const COLS := 2
const CELL := Vector2(312, 138)
const ZOOM := PX * 2
const PARTY := 3.0               # 換到新衣服慶祝幾秒
const HOPS := 1.2

var store: RefCounted
var picked := 0
var bought_at := -1.0            # 這一頁開了幾秒時換到新衣服，-1 = 沒有
var ground: Texture2D
var gem_tex: Texture2D
var power_at := Rect2()          # 能力說明寫在哪裡
var power_tex := []              # 能力圖示，跟休息層同一組
var icons := {}                  # 每套站著的圖


func setup_art(atlas: Texture2D) -> void:
	ground = atlas
	gem_tex = load("res://assets/items/gem.png")
	power_tex = PowerArt.load_tex()
	for o in Outfits.LIST:
		icons[o.id] = Outfits.tex(o.id, "idle_0")


## 打開時先選下一套目標；全部都有了就選身上穿的
func show_store(save: RefCounted) -> void:
	store = save
	bought_at = -1.0
	var goal := Outfits.next(store.owned)
	picked = Outfits.LIST.find(Outfits.find(store.worn if goal.is_empty() else goal.id))
	open()


func _process(delta: float) -> void:
	if visible:
		t += minf(delta, 1.0 / 30.0)
		queue_redraw()


func current() -> Dictionary:
	return Outfits.LIST[picked]


## 這套開局帶什麼能力
func power_text() -> String:
	if store.mode == "pure":          # 衣服只換外觀
		return "每下一樓拿 1 顆寶石"
	var p: int = current().power
	if p == Outfits.NO_POWER:
		return "不帶能力，三種都自己選"
	return "踩怪連擊開局帶「%s」" % PowerArt.title(p) if p != Outfits.ANY_POWER else "踩怪連擊每局隨機帶一種能力"


## 大按鈕現在是什麼：[寫什麼, 能不能按]
func action() -> Array:
	var o := current()
	if store.worn == o.id:
		return ["穿著了", false]
	if store.owned.has(o.id):
		return ["穿上", true]
	if store.gems >= o.price:
		return ["換這件　%d 顆" % o.price, true]
	return ["還差 %d 顆" % (o.price - store.gems), false]


## 回傳做了什麼："cell" 換一格看、"worn" 穿上、"bought" 換到新的、"back" 回去
func tap(at: Vector2) -> String:
	var key := button_at(at)
	if key.begins_with("cell"):
		picked = int(key.substr(4))
		bought_at = -1.0
		return "cell"
	if key == "do":
		if not action()[1]:
			return ""
		if store.owned.has(current().id):
			store.wear(current().id)
			return "worn"
		if store.buy(current().id):
			bought_at = t
			return "bought"
		return ""
	return key


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_BG)
	if store == null:
		return
	var since := t - bought_at if bought_at >= 0.0 else PARTY
	if since < PARTY:
		_draw_confetti(since + 1.0)
	var spare := maxf(0.0, size.y - safe_top - 1184.0)
	var y := _snap(safe_top + 48.0 + spare * 0.3)
	_text("衣櫃", W / 2, y, C_TEXT, 72)
	_draw_gems(str(store.gems), W / 2, y + 84.0, C_TEXT, 0)
	var floor_y := y + 276.0
	_grass(ground, floor_y)
	var hop := absf(sin(since * 6.0)) * 36.0 if since < HOPS else 0.0
	var hero := Outfits.tex(current().id, "bounce_0" if hop > 9.0 else "run_%d" % (int(t * 8.0) % 4))
	_pic(hero, Vector2(W / 2 - hero.get_width() * ZOOM / 2.0, floor_y - hero.get_height() * ZOOM - hop), ZOOM)
	for i in Outfits.LIST.size():
		_draw_cell(i, Vector2(MARGIN + (i % COLS) * CELL.x, y + 336.0 + (i / COLS) * CELL.y))
	var foot := size.y - 48.0 - spare * 0.3
	var todo := action()
	var main := Rect2(MARGIN, _snap(foot - 180.0), W - MARGIN * 2, 96)
	buttons["do"] = main
	var under := y + 336.0 + CELL.y * 4 - 3.0      # 能力說明放在格子和大按鈕正中間
	power_at = Rect2(MARGIN, _snap((under + main.position.y - font.get_height(36)) / 2.0), W - MARGIN * 2, font.get_height(36))
	_text(power_text(), W / 2, power_at.position.y, C_TEXT)
	_box(main, C_TEXT if todo[1] else C_LOW, C_MAIN if todo[1] else C_BG)
	_text(todo[0], W / 2, main.get_center().y - font.get_height(36) / 2.0, C_TEXT if todo[1] else C_DIM)
	_button("back", Rect2(MARGIN, _snap(foot - 72.0), W - MARGIN * 2, 72), "回去", false)


func _draw_cell(i: int, at: Vector2) -> void:
	var o: Dictionary = Outfits.LIST[i]
	var r := Rect2(at + Vector2(3, 3), CELL - Vector2(6, 6))
	buttons["cell%d" % i] = r
	_box(r, C_TEXT if i == picked else C_LOW)
	var tex: Texture2D = icons[o.id]
	_pic(tex, Vector2(r.position.x + 24.0, r.end.y - 24.0 - tex.get_height() * PX), PX)
	var x := r.position.x + 120.0
	var has: bool = store.owned.has(o.id)
	if store.mode == "pure":
		pass
	elif o.power >= 0:
		_pic(power_tex[o.power][0], Vector2(r.end.x - 51.0, r.position.y + 21.0), PX)
	elif o.power == Outfits.ANY_POWER:
		_text("?", r.end.x - 33.0, r.position.y + 21.0, C_GOLD)
	_text(o.name, x, r.position.y + 21.0, C_TEXT if has else C_DIM, 36, -1)
	if has:
		_text("穿著" if store.worn == o.id else "有了", x, r.position.y + 66.0, C_TEXT if store.worn == o.id else C_DIM, 36, -1)
	else:
		_draw_gems(str(o.price), x, r.position.y + 66.0, C_GOLD if store.gems >= o.price else C_DIM, -1)


## 寶石圖示加數字。align：-1 靠 x 左邊、0 以 x 置中
func _draw_gems(s: String, x: float, y: float, col: Color, align: int) -> void:
	var icon := gem_tex.get_width() * PX
	var left := x - (icon + 9.0 + text_w(s)) / 2.0 * (align + 1)
	_pic(gem_tex, Vector2(left, y + (font.get_height(36) - gem_tex.get_height() * PX) / 2.0), PX)
	_text(s, left + icon + 9.0, y, col, 36, -1)
