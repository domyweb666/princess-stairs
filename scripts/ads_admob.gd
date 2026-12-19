extends Node
## 真廣告：AdMob（外掛 addons/admob，Poing Studios 5.1.0）。只在 iPhone 上用。
## 什麼時候放由 ads.gd 決定，這支只管載入、顯示、收掉。
## 沒網路、載入失敗、沒裝外掛，全部當成「沒有廣告」，遊戲照常走。

signal closed

## Google 公開的 iOS 測試廣告編號。上架前才換成多米 AdMob 帳號的；開發時用正式編號可能害帳號被停
const BANNER_ID := "ca-app-pub-3940256099942544/2934735716"
const FULL_ID := "ca-app-pub-3940256099942544/4411468910"
const RETRY_SEC := 30.0          # 沒載到的話隔多久再要一次
const SHOW_LIMIT := 3.0          # 叫了全螢幕卻這麼久都沒蓋上來就放棄，不能卡在黑畫面
const UNKNOWN_H := 114.0         # 問不到橫幅高度時當成這麼高（遊戲座標，比 iPhone 上實際的 92 到 96 高）

var _banner: AdView
var _banner_loaded := false
var _banner_wanted := false
var _full: InterstitialAd
var _showing := false            # 全螢幕叫出去了，還沒關
var _on_top := false             # 全螢幕真的蓋上來了


func _ready() -> void:
	# 普遍級、不追蹤：遊戲裡沒有跳「允許追蹤」的視窗，所以也拿不到廣告識別碼
	var conf := RequestConfiguration.new()
	conf.max_ad_content_rating = RequestConfiguration.MAX_AD_CONTENT_RATING_G
	MobileAds.set_request_configuration(conf)
	var done := OnInitializationCompleteListener.new()
	done.on_initialization_complete = _on_started
	MobileAds.initialize(done)


func full_ready() -> bool:
	return _full != null


func show_full() -> void:
	_showing = true
	_on_top = false
	var events := _full.full_screen_content_callback
	events.on_ad_showed_full_screen_content = func() -> void: _on_top = true
	events.on_ad_dismissed_full_screen_content = _finish_full
	events.on_ad_failed_to_show_full_screen_content = func(err: AdError) -> void:
		push_warning("ads_admob：全螢幕播不出來：" + _why(err))
		_finish_full()
	_full.show()
	get_tree().create_timer(SHOW_LIMIT).timeout.connect(func() -> void:
		if _showing and not _on_top:
			push_warning("ads_admob：全螢幕 %.0f 秒都沒出現，跳過" % SHOW_LIMIT)
			_finish_full())


func banner_ready() -> bool:
	return _banner_loaded


## 換成遊戲座標（畫面寬 720）
func banner_height() -> float:
	var px := _banner.get_height_in_pixels()
	var screen_w := DisplayServer.window_get_size().x
	return ceilf(px * 720.0 / screen_w) if px > 0 and screen_w > 0 else UNKNOWN_H


## 外掛自己貼在安全區（瀏海）下緣，比 top 高 12 px，不會壓到標題
func show_banner(_top: float) -> void:
	_banner_wanted = true
	if _banner_loaded:
		_banner.show()


func hide_banner() -> void:
	_banner_wanted = false
	if _banner:
		_banner.hide()


func tap(_at: Vector2) -> void:
	pass                           # 真廣告自己收點擊


func _on_started(_status: InitializationStatus) -> void:
	_banner = AdView.new(BANNER_ID, AdSize.BANNER, AdPosition.TOP)
	_banner.ad_listener.on_ad_loaded = _on_banner_loaded
	_banner.ad_listener.on_ad_failed_to_load = func(err: LoadAdError) -> void:
		push_warning("ads_admob：橫幅沒載到：" + _why(err))
		_retry(_load_banner)
	_banner.hide()
	_load_banner()
	_load_full()


func _load_banner() -> void:
	if not _banner_loaded:         # 載到之後 AdMob 後台會自己換新，不用再要
		_banner.load_ad(_request())


func _on_banner_loaded() -> void:
	_banner_loaded = true
	if _banner_wanted:             # 外掛載好會自己跳出來，不是結算頁就要收掉
		_banner.show()
	else:
		_banner.hide()


func _load_full() -> void:
	var events := InterstitialAdLoadCallback.new()
	events.on_ad_loaded = func(ad: InterstitialAd) -> void: _full = ad
	events.on_ad_failed_to_load = func(err: LoadAdError) -> void:
		push_warning("ads_admob：全螢幕沒載到：" + _why(err))
		_retry(_load_full)
	InterstitialAdLoader.new().load(FULL_ID, _request(), events)


## 關掉、播不出來、太久沒出現，都走這裡，而且只算一次
func _finish_full() -> void:
	if not _showing:
		return
	_showing = false
	_full.destroy()
	_full = null
	_load_full()
	closed.emit()


func _request() -> AdRequest:
	var r := AdRequest.new()
	r.extras = {"npa": "1"}        # 非個人化廣告
	return r


func _retry(what: Callable) -> void:
	get_tree().create_timer(RETRY_SEC).timeout.connect(what)


func _why(err: AdError) -> String:
	return "沒有說明" if err == null else err.message
