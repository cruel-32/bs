extends RefCounted
## 로컬 저장 파일은 지도 발견 기록과 별도로 관리한다.
const PRICE := 5
const HEAL := 80
const BOUNTY := 3
var gold := 15
var potions := 0
var path: String


func _init(save_path := "user://trade.cfg") -> void:
	path = save_path
	var cfg := ConfigFile.new()
	if not path.is_empty() and cfg.load(path) == OK:
		gold = maxi(0,int(cfg.get_value("bag","gold",15)))
		potions = clampi(int(cfg.get_value("bag","potions",0)),0,99)


func _save() -> void:
	if path.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("bag","gold",gold)
	cfg.set_value("bag","potions",potions)
	if cfg.save(path) != OK:
		push_warning("소지품 저장 실패")


func purchase() -> String:
	if gold < PRICE:
		return "금화가 부족해요. 길목의 고블린을 처치해 보세요."
	if potions >= 99:
		return "포션 가방이 가득 찼어요."
	gold -= PRICE
	potions += 1
	_save()
	return "회복 포션을 구입했어요. 1번 슬롯에서 사용하세요."


func reward() -> void:
	gold += BOUNTY
	_save()


func drink(combat: Node) -> String:
	if potions <= 0:
		return "바람꽃 마을 리아의 노점에서 포션을 구매하세요."
	if combat.hp <= 0 or combat.hp >= combat.MAX_HP:
		return "지금은 포션이 필요하지 않습니다."
	var amount := minf(HEAL,combat.MAX_HP-combat.hp)
	potions -= 1
	combat.hp += amount
	combat.hp_changed.emit(combat.hp,combat.MAX_HP)
	_save()
	return "체력 +%d · 남은 포션 %d개" % [amount,potions]
