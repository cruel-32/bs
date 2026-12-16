extends RefCounted
## 주인공 기술 표 (기획서 5.2 평타, 5.3 홀드 링크, 5.4 가드 링크). hero_combat.gd 가 읽는다.
##
## clip      모델 동작 이름 (move_data.gd, Meshy 모션캡처)
## active    공격 판정이 켜지는 구간 [[시작, 끝], ...] (동작 길이에 대한 비율 0~1)
## recover   이 비율부터 후딜레이. 후딜레이 중 좌클릭·홀드 링크·가드를 넣으면 끊고 바로 이어짐 (캔슬)
## cancel    false 면 후딜레이를 끊을 수 없음 (끝까지 재생)
## guard_cancel  후딜레이를 가드로 끊을 수 있는지
## dmg 피해, hitstop 히트스톱(초), push 맞은 대상이 밀리는 거리(m), strong 큰 이펙트·카메라 흔들림
## cc        {type: knockback|airborne|stun|pull, dur 초, dist m, height m}
## reach     이펙트 판정: {fwd 앞 거리, up 높이, r 반지름} (발 궤적 판정과 별개로 이 구 안이면 맞음)
## ring      몸 둘레 반지름 (주변 범위기), hits/interval 다단 히트
## dist      [시작, 끝, 거리]: 이 구간 동안 앞으로 이만큼 나아감 (모션캡처 이동 대신)
## grit      근성모드: 보통 공격에 맞아도 안 끊김 (CC·특수 공격엔 끊김). 저지불가보다 아래
## cd 쿨타임(초), single 단일 스킬(표식 대상에게만), unstoppable 쓰는 동안 저지불가(CC 안 걸림, 피해는 받음)
## full_invuln 시작부터 이 시간 동안 완전무적(피해·CC 둘 다 안 받음)

const COMBO := ["kick_1", "kick_2", "kick_3", "kick_4"]

const MOVES := {
	# ---------------------------------------------------------------- 평타 4타
	"kick_1": {"name": "몸통 돌려차기", "clip": "kick_1", "grit": true, "active": [[0.22, 0.57]], "recover": 0.62,
		"dmg": 10, "hitstop": 0.06, "push": 0.2, "reach": {"fwd": 0.9, "up": 0.9, "r": 0.75}},
	"kick_2": {"name": "얼굴 돌려차기", "clip": "kick_2", "grit": true, "active": [[0.3, 0.61]], "recover": 0.66,
		"dmg": 12, "hitstop": 0.06, "push": 0.25, "reach": {"fwd": 0.9, "up": 1.3, "r": 0.8}},
	"kick_3": {"name": "뒤후려차기", "clip": "kick_3", "grit": true, "active": [[0.38, 0.75]], "recover": 0.78,
		"dmg": 16, "hitstop": 0.11, "push": 0.3, "strong": true, "cc": {"type": "knockback", "dist": 3.0, "dur": 0.45},
		"reach": {"fwd": 1.0, "up": 1.1, "r": 0.9}},
	"kick_4": {"name": "회오리 차기", "clip": "kick_4", "grit": true, "active": [[0.35, 0.68]], "recover": 0.74,
		"dmg": 20, "hitstop": 0.13, "push": 0.2, "strong": true, "cc": {"type": "airborne", "height": 1.6, "dur": 0.8},
		"ring": 1.6},
	# ---------------------------------------------------------------- 홀드 링크 (좌클릭 누른 채 방향키 / 0.6초 차지)
	"skill_w": {"name": "이단 옆차기 돌진", "clip": "skill_w", "active": [[0.24, 0.55]], "recover": 0.65, "cd": 6.0,
		"dmg": 22, "hitstop": 0.1, "push": 0.3, "strong": true, "cc": {"type": "knockback", "dist": 2.5, "dur": 0.4},
		"reach": {"fwd": 0.6, "up": 1.0, "r": 0.9}, "dist": [0.05, 0.6, 5.0]},
	"skill_s": {"name": "내려찍기", "clip": "skill_s", "active": [[0.58, 0.72]], "recover": 0.78, "cd": 5.0,
		"dmg": 24, "hitstop": 0.12, "push": 0.1, "strong": true, "cc": {"type": "stun", "dur": 0.8},
		"reach": {"fwd": 1.0, "up": 0.3, "r": 1.0}, "ring_fx": 2.5, "shock": 2.5},
	"skill_a": {"name": "다리 후리기", "clip": "skill_a", "active": [[0.43, 0.68]], "recover": 0.75, "cd": 7.0,
		"dmg": 18, "hitstop": 0.1, "push": 0.2, "strong": true, "cc": {"type": "airborne", "height": 1.2, "dur": 0.6},
		"ring": 2.2},
	"skill_d": {"name": "추적 날아차기", "clip": "skill_d", "active": [[0.57, 0.85]], "recover": 0.88, "cd": 8.0,
		"dmg": 26, "hitstop": 0.12, "push": 0.3, "strong": true, "single": true, "chase": [0.0, 0.5],
		"cc": {"type": "knockback", "dist": 2.0, "dur": 0.4}, "reach": {"fwd": 0.8, "up": 1.1, "r": 0.9}},
	"skill_c": {"name": "검은 비단 회오리", "clip": "skill_c", "active": [[0.15, 0.8]], "recover": 0.85, "cd": 12.0,
		"cancel": false, "unstoppable": true, "dmg": 8, "hits": 5, "interval": 0.11, "hitstop": 0.05, "push": 0.0,
		"strong": true, "cc": {"type": "pull", "dist": 1.0}, "ring": 2.6, "aura": true},
	# ---------------------------------------------------------------- 가드 링크 돌진 (Space 누른 채 방향키)
	"dash": {"name": "철벽 비단 돌진", "clip": "", "len": 0.32, "active": [[0.0, 1.0]], "recover": 0.9, "cd": 4.0,
		"dmg": 8, "hitstop": 0.06, "push": 0.3, "cc": {"type": "knockback", "dist": 2.0, "dur": 0.35},
		"reach": {"fwd": 0.5, "up": 0.9, "r": 0.8}, "dist": [0.0, 1.0, 4.0], "full_invuln": 0.3},
	# ---------------------------------------------------------------- 퍼펙트 가드 뒤 좌클릭
	"counter": {"name": "반려 차기", "clip": "kick_2", "active": [[0.3, 0.52]], "recover": 0.58,
		"dmg": 30, "hitstop": 0.14, "push": 0.3, "strong": true, "cc": {"type": "knockback", "dist": 3.0, "dur": 0.45},
		"reach": {"fwd": 1.0, "up": 1.2, "r": 0.9}},
}

## 홀드 링크 칸 → 기술 (나중에 스킬 트리에서 바꿔 끼움)
const SLOTS := {"W": "skill_w", "S": "skill_s", "A": "skill_a", "D": "skill_d", "C": "skill_c"}
