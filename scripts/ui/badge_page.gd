extends "res://scripts/ui/pixel_page.gd"
## 成就頁：3 欄 5 列的徽章牆，點一個看條件和進度。沒拿到的是灰色剪影，新拿到的右上角有紅點。
## 上面兩個分頁：原本玩法、踩怪連擊，打開時先看現在選的玩法。單純下樓梯只有自己一頁，不放分頁。

const COLS := 3
const CELL := Vector2(208, 141)
const TABS := {"classic": "原本", "stomp": "踩怪連擊"}
const TAB_H := 60.0

var store: RefCounted
var mode := "classic"            # 現在看哪一頁
var list := []                   # 這一頁的成就
var picked := 0
var fresh := {}                  # 這次打開時還沒看過的，關掉之前紅點留著


func show_store(save: RefCounted) -> void:
	store = save
	fresh = {}
	_show_tab(Ach.page(store.mode))
	open()


## 只有翻到的這一頁算看過，另一頁的紅點留著
func _show_tab(which: String) -> void:
	mode = which
	list = Ach.of(mode)
	var ids := list.map(func(a): return a.id)
	for id in ids:
		if store.unseen.has(id):
			fresh[id] = true
			store.unseen.erase(id)
	# 先選剛拿到的；沒有就選第一個還沒拿到的；都拿完選第一個
	var want := ids.filter(func(id): return fresh.has(id)) + ids.filter(func(id): return not store.got.has(id))
	picked = 0 if want.is_empty() else ids.find(want[0])
	queue_redraw()


func tap(at: Vector2) -> String:
	var key := button_at(at)
	if key.begins_with("cell"):
		picked = int(key.substr(4))
		queue_redraw()
		return "cell"
	if key.begins_with("tab_"):
		_show_tab(key.substr(4))
		return "tab"
	return key


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_BG)
	if store == null:
		return
	var spare := maxf(0.0, size.y - safe_top - 1184.0)
	var y := _snap(safe_top + 48.0 + spare * 0.3)
	_text("成就", W / 2, y, C_TEXT, 72)
	for which in TABS:
		buttons.erase("tab_" + which)
	if mode != "pure":
		for i in 2:
			_draw_tab(TABS.keys()[i], Rect2(MARGIN + i * 318.0, y + 90.0, 306, TAB_H))
	var top := y + 168.0
	for i in list.size():
		_draw_cell(i, Vector2(MARGIN + (i % COLS) * CELL.x, top + (i / COLS) * CELL.y))
	_draw_detail(top + CELL.y * ceili(list.size() / float(COLS)) + 12.0)
	var foot := size.y - 48.0 - spare * 0.3
	_button("back", Rect2(MARGIN, _snap(foot - 78.0), W - MARGIN * 2, 78), "回去", false)


func _draw_tab(which: String, r: Rect2) -> void:
	buttons["tab_" + which] = r
	var on := which == mode
	_box(r, C_TEXT if on else C_LOW, C_MAIN if on else C_BG)
	_text("%s %d/%d" % [TABS[which], Ach.got_in(store, which), Ach.of(which).size()], r.get_center().x, r.get_center().y - font.get_height(36) / 2.0, C_TEXT if on else C_DIM)
	if Ach.unseen_in(store, which):
		draw_rect(Rect2(r.end.x - 9.0, r.position.y - 6.0, 15, 15), C_RED)


func _draw_cell(i: int, at: Vector2) -> void:
	var a: Dictionary = list[i]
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
	var a: Dictionary = list[picked]
	_text(a.desc, W / 2, y, C_TEXT)
	if store.got.has(a.id):
		_text("拿到了！", W / 2, y + 45.0, C_GOLD)
	elif a.stat in Ach.COUNTED:
		_text("目前 %d / %d" % [Ach.stats(store, mode)[a.stat], a.goal], W / 2, y + 45.0, C_DIM)
	else:
		_text("還沒拿到", W / 2, y + 45.0, C_DIM)
