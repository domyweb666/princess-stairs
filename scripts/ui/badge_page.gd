extends "res://scripts/ui/pixel_page.gd"
## 成就頁：3 欄 5 列的徽章牆，點一個看條件和進度。沒拿到的是灰色剪影，新拿到的右上角有紅點。

const COLS := 3
const CELL := Vector2(208, 141)

var store: RefCounted
var picked := 0
var fresh := {}                  # 這次打開時還沒看過的，關掉之前紅點留著


func show_store(save: RefCounted) -> void:
	store = save
	fresh = store.unseen.duplicate()
	store.unseen.clear()
	# 先選剛拿到的；沒有就選第一個還沒拿到的；都拿完選第一個
	var ids := Ach.LIST.map(func(a): return a.id)
	var want := ids.filter(func(id): return fresh.has(id)) + ids.filter(func(id): return not store.got.has(id))
	picked = 0 if want.is_empty() else ids.find(want[0])
	open()


func tap(at: Vector2) -> String:
	var key := button_at(at)
	if key.begins_with("cell"):
		picked = int(key.substr(4))
		queue_redraw()
		return "cell"
	return key


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_BG)
	if store == null:
		return
	var spare := maxf(0.0, size.y - safe_top - 1184.0)
	var y := _snap(safe_top + 48.0 + spare * 0.3)
	_text("成就", W / 2, y, C_TEXT, 72)
	_text("拿到 %d / %d" % [store.got.size(), Ach.LIST.size()], W / 2, y + 87.0, C_DIM)
	var top := y + 144.0
	for i in Ach.LIST.size():
		_draw_cell(i, Vector2(MARGIN + (i % COLS) * CELL.x, top + (i / COLS) * CELL.y))
	_draw_detail(top + CELL.y * 5 + 12.0)
	var foot := size.y - 48.0 - spare * 0.3
	_button("back", Rect2(MARGIN, _snap(foot - 78.0), W - MARGIN * 2, 78), "回去", false)


func _draw_cell(i: int, at: Vector2) -> void:
	var a: Dictionary = Ach.LIST[i]
	var has: bool = store.got.has(a.id)
	var r := Rect2(at + Vector2(3, 0), CELL - Vector2(6, 6))
	buttons["cell%d" % i] = r
	if i == picked:
		_box(r, C_GOLD if has else C_TEXT)
	_pic(badge_tex[a.id if has else a.id + "_off"], Vector2(r.get_center().x - 36.0, at.y + 12.0), PX)
	_text(a.name, r.get_center().x, at.y + 87.0, C_TEXT if has else C_DIM)
	if fresh.has(a.id):
		draw_rect(Rect2(_snap(r.get_center().x + 36.0), _snap(at.y + 12.0), 15, 15), C_RED)


func _draw_detail(y: float) -> void:
	var a: Dictionary = Ach.LIST[picked]
	_text(a.desc, W / 2, y, C_TEXT)
	if store.got.has(a.id):
		_text("拿到了！", W / 2, y + 45.0, C_GOLD)
	elif a.stat in Ach.COUNTED:
		_text("目前 %d / %d" % [Ach.stats(store)[a.stat], a.goal], W / 2, y + 45.0, C_DIM)
	else:
		_text("還沒拿到", W / 2, y + 45.0, C_DIM)
