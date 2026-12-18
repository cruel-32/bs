extends RefCounted
## 보구 코스튬 5종 데이터 (docs/design/03_시스템.md 3.1·3.5, 09_조작.md 9.3 기준)

const LIST := [
	{
		"id": "office",
		"name": "오피스룩",
		"short": "오피스",
		"ultimate": "괴력의 미들킥",
		"cd": 15.0,
		"outfit": 0,
		"icon": "icon_skill_kick",
		"color": Color("#e63946"),
		"desc": "처음부터 입고 있는 첫 번째 보구.\n궁극기 [괴력의 미들킥]을 사용할 수 있습니다.",
	},
	{
		"id": "sailor",
		"name": "세일러복",
		"short": "세일러",
		"ultimate": "청춘의 회오리",
		"cd": 18.0,
		"outfit": 1,
		"icon": "icon_skill_tornado",
		"color": Color("#38bdf8"),
		"desc": "두 번째 보구 (세부 능력 준비 중).\n궁극기 [청춘의 회오리]가 배정될 예정입니다.",
	},
	{
		"id": "missy",
		"name": "미시룩",
		"short": "미시룩",
		"ultimate": "우아한 연격",
		"cd": 18.0,
		"outfit": 2,
		"icon": "icon_skill_slash",
		"color": Color("#a855f7"),
		"desc": "세 번째 보구 (세부 능력 준비 중).\n궁극기 [우아한 연격]이 배정될 예정입니다.",
	},
	{
		"id": "idol",
		"name": "K팝 아이돌",
		"short": "아이돌",
		"ultimate": "앙코르 스텝",
		"cd": 20.0,
		"outfit": 0,
		"icon": "icon_skill_dash",
		"color": Color("#f472b6"),
		"desc": "네 번째 보구 (세부 능력 준비 중).\n궁극기 [앙코르 스텝]이 배정될 예정입니다.",
	},
	{
		"id": "qipao",
		"name": "치파오",
		"short": "치파오",
		"ultimate": "비단 연환각",
		"cd": 20.0,
		"outfit": 0,
		"icon": "icon_skill_stomp",
		"color": Color("#f59e0b"),
		"desc": "다섯 번째 보구 (세부 능력 준비 중).\n궁극기 [비단 연환각]이 배정될 예정입니다.",
	},
]

const SWAP_COOLDOWN := 3.0


static func get_bogu(idx: int) -> Dictionary:
	return LIST[clampi(idx, 0, LIST.size() - 1)]
