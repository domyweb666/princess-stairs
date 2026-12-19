extends Node
## 廣告：什麼時候可以放、次數限制，全在這支。真的去載廣告、畫廣告的是 provider。
## iPhone 上是 AdMob（ads_admob.gd），電腦上試玩是假廣告（ads_fake.gd，只在 debug build）。
## provider 是 null 就完全沒有廣告。
##
## provider 要有：
##   full_ready()、show_full()、banner_ready()、banner_height()、show_banner(top)、hide_banner()、tap(at)
##   signal closed：全螢幕廣告關掉時發。播放失敗也一定要發，不然遊戲會停在黑畫面

signal closed

const FREE_GAMES := 5            # 裝好之後前幾局不放全螢幕
const GAP_ROUNDS := 3            # 離上一次全螢幕至少幾局
const GAP_SEC := 120.0           # 離上一次全螢幕（或打開遊戲）至少幾秒

var provider: Node
var always := false              # 測試用（--ads=always）：不管局數和時間
var last_full := clock()         # 上一次全螢幕是什麼時候；剛打開遊戲也從這裡算起


static func clock() -> float:
	return Time.get_ticks_msec() / 1000.0


func setup(p: Node) -> void:
	provider = p
	provider.closed.connect(_on_closed)


## 這一局結束後該不該放全螢幕。run 是 Achievements.finish() 的結果
func full_due(store: RefCounted, run: Dictionary) -> bool:
	if provider == null or run.record or not run.got.is_empty() or not provider.full_ready():
		return false
	if always:
		return true
	return store.totals.games > FREE_GAMES and store.ad_rounds >= GAP_ROUNDS and clock() - last_full >= GAP_SEC


## 放不出來就回傳 false，次數不歸零
func show_full(store: RefCounted) -> bool:
	if provider == null or not provider.full_ready():
		return false
	store.ad_rounds = 0
	store.save()
	last_full = clock()
	provider.show_full()
	return true


## 這一局的結算頁可以放多高的橫幅，0 是不放
func banner_height(run: Dictionary) -> float:
	if provider == null or run.record or not provider.banner_ready():
		return 0.0
	return provider.banner_height()


func show_banner(top: float) -> void:
	if provider:
		provider.show_banner(top)


func hide_banner() -> void:
	if provider:
		provider.hide_banner()


func tap(at: Vector2) -> void:
	if provider:
		provider.tap(at)


func _on_closed() -> void:
	last_full = clock()
	closed.emit()
