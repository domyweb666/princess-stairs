extends RefCounted
## 寶石升級玩法的選卡策略：升級時三張卡要選哪一張。模擬玩家、量測工具、找路檢查都用這一支。
## 選卡不放在模擬玩家的 act() 裡：呼叫的人看到 rules.choosing() 就自己呼叫 rules.choose(pick(rules, 策略))。
## 不給亂數的時候，結果只看這一局的 seed 和已經選過幾次，所以在規則複本上試跑會選到跟本尊一樣的卡。

const Rules := preload("res://scripts/rules/stairs_rules.gd")
const Rng := preload("res://scripts/rules/endless_rng.gd")

const PICK_AGENT_STREAM: int = 81       # 選卡的人自己的亂數流（抽三張卡的是規則的 PICK_STREAM）

## ANY 三張隨便選；FEED、STAB、MAGIC 專走一派；HEAL 有愛心先拿愛心；FIRST 永遠選第一張
enum Policy { ANY, FEED, STAB, MAGIC, HEAL, FIRST }
const NAMES: PackedStringArray = ["隨便", "餵食", "扎嘴", "魔法", "補血優先", "第一張"]


## 策略名字換成代號，不認得回傳 -1
static func policy_of(name: String) -> int:
	return NAMES.find(name)


## 回傳要選 offers_now() 的第幾張（0 到 2）。
## 專走一派：先拿那一派還沒有的（早點集滿），再來是用得到那一派的合體卡，再來是那一派升 2 級、
## 別派的起手（湊合體）、愛心；都沒有就隨便選。
## rng 不給就用 seed 和選過幾次算出來的亂數（複本和本尊會一樣）；給了就照給的抽
static func pick(r: Rules, policy: int, rng: Rng = null) -> int:
	var offers: PackedInt64Array = r.offers_now()
	if rng == null:
		rng = Rng.new(r.levels.run_seed(), PICK_AGENT_STREAM * 1000000 + r.picks_made)
	var roll: int = int(rng.next_u32() % 3)      # 不管用不用得到都抽一次，各種策略用掉的亂數一樣多
	match policy:
		Policy.FIRST:
			return 0
		Policy.HEAL:
			var heart: int = offers.find(Rules.Skill.HEART)
			return heart if heart >= 0 else roll
		Policy.FEED, Policy.STAB, Policy.MAGIC:
			var best: int = roll
			for i in offers.size():
				if want(r, offers[i], policy - Policy.FEED) > want(r, offers[best], policy - Policy.FEED):
					best = i
			return best
	return roll


## 專走 flow 這一派的人有多想要這張卡，0 是不想要
static func want(r: Rules, id: int, flow: int) -> int:
	if Rules.flow_of(id) == flow:
		return 5 if r.skills[id] == 0 else 3
	if Rules.is_combo(id):
		return 4 if Rules.COMBO_OF[id].has(flow * Rules.FLOW_SIZE) else 1
	if id == Rules.Skill.HEART:
		return 2
	return 2 if Rules.flow_of(id) >= 0 and id % Rules.FLOW_SIZE == 0 and r.skills[id] == 0 else 0
