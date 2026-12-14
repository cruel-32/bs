extends RefCounted
## 코드로 만든 동작 클립 (vrm_girl.gd 가 재생).
## 클립 = 키프레임 목록. 키마다 [시각(초), {채널: 값}]. 채널마다 그 채널이 적힌 키끼리만 부드럽게 잇고,
## 적히지 않은 채널은 기본 동작(대기·걷기)을 그대로 쓴다. 각도는 라디안, 높이(hips_h)는 미터.
##
## 채널 (l/r = 왼쪽/오른쪽, 양쪽 같은 부호 = 좌우 대칭 동작)
##   hips_x 골반 앞숙임  hips_y 돌기(+ 왼쪽)  hips_z 기울기(+ 왼쪽)  hips_h 높이 더하기(무릎 굽힌 만큼은 자동으로 낮아짐)
##   spine_x/chest_x/neck_x/head_x 앞으로 숙임(+)   *_y 왼쪽으로 돌기(+)   *_z 왼쪽으로 기울기(+)
##   ?sh 어깨 으쓱(+)  ?ua_x 팔 앞으로(+)  ?ua_z 팔 옆으로 벌림(+)  ?ua_y 팔 안쪽 비틀기(+)
##   ?la_x 팔꿈치 굽힘(+)  ?la_z 아래팔 바깥으로(+)  ?la_y 아래팔 비틀기(+ 손바닥 위로)
##   ?hd_x 손목 손바닥 쪽으로(+)  ?hd_z 손목 바깥으로(+)  ?grip 주먹(0~1)
##   ?ul_x 허벅지 앞으로(+)  ?ul_z 다리 벌림(+)  ?ll_x 무릎 굽힘(+)  ?ft_x 발끝 들기(+)
##
## 클립 정보: len 길이, loop 반복 여부, fade 들고 나는 시간, cancel_on_move 움직이면 멈춤

const CLIPS := {
	# ------------------------------------------------------------ 대기 중 버릇
	"glasses": {"len": 1.7, "fade": 0.3, "cancel_on_move": true, "keys": [
		[0.0, {}],
		[0.45, {"rua_x": 0.65, "rua_y": 0.9, "rla_x": 2.35, "rla_y": 0.9, "rgrip": 0.55, "head_x": 0.12, "head_z": 0.05, "rsh": 0.06}],
		[0.75, {"rua_x": 0.72, "rla_x": 2.45, "head_x": 0.06}],
		[1.05, {"rua_x": 0.65, "rla_x": 2.35, "head_x": 0.08}],
		[1.7, {}],
	]},
	"hair": {"len": 2.0, "fade": 0.35, "cancel_on_move": true, "keys": [
		[0.0, {}],
		[0.5, {"lua_x": 0.35, "lua_z": 0.95, "lua_y": 0.6, "lla_x": 2.3, "lla_y": 0.4, "lhd_x": 0.2, "lgrip": 0.35,
			"head_z": -0.14, "head_y": -0.1, "lsh": 0.08}],
		[1.0, {"lua_z": 1.05, "lla_x": 2.45, "head_z": -0.18}],
		[1.4, {"lua_z": 0.95, "lla_x": 2.3, "head_z": -0.12}],
		[2.0, {}],
	]},
	# ------------------------------------------------------------ 대화 손동작 (반복)
	"talk": {"len": 4.0, "loop": true, "fade": 0.4, "cancel_on_move": false, "keys": [
		[0.0, {"rua_x": 0.25, "rla_x": 1.25, "rla_y": 1.1, "rgrip": 0.15, "lua_x": 0.1, "lla_x": 0.45, "head_x": 0.0, "rua_y": 0.45, "lua_y": 0.45}],
		[0.6, {"rua_x": 0.42, "rua_z": 0.12, "rla_x": 1.05, "rla_y": 1.35, "rhd_x": -0.3, "head_x": 0.08, "head_y": 0.05}],
		[1.2, {"rua_x": 0.3, "rla_x": 1.3, "rla_y": 1.0, "head_x": -0.02, "spine_y": 0.05}],
		[1.8, {"rua_x": 0.15, "rla_x": 0.6, "lua_x": 0.35, "lla_x": 1.3, "lla_y": 1.2, "lgrip": 0.15, "head_y": -0.08}],
		[2.4, {"lua_x": 0.45, "lua_z": 0.15, "lla_x": 1.1, "lla_y": 1.4, "lhd_x": -0.3, "head_x": 0.07, "spine_y": -0.05}],
		[3.0, {"rua_x": 0.32, "rla_x": 1.2, "rla_y": 1.2, "lua_x": 0.4, "lla_x": 1.2, "head_x": 0.0}],
		[3.5, {"rua_x": 0.4, "rua_z": 0.2, "lua_z": 0.2, "rla_x": 1.0, "lla_x": 1.0, "head_x": 0.1}],
		[4.0, {"rua_x": 0.25, "rla_x": 1.25, "rla_y": 1.1, "lua_x": 0.1, "lla_x": 0.45, "head_x": 0.0, "spine_y": 0.0, "head_y": 0.0}],
	]},
	# ------------------------------------------------------------ 감정표현
	"joy": {"len": 1.9, "fade": 0.2, "cancel_on_move": true, "keys": [
		[0.0, {}],
		[0.18, {"hips_h": -0.06, "lll_x": 0.35, "rll_x": 0.35, "lul_x": 0.18, "rul_x": 0.18, "spine_x": 0.15,
			"lua_x": 0.3, "rua_x": 0.3, "lla_x": 1.6, "rla_x": 1.6, "lgrip": 0.9, "rgrip": 0.9}],
		[0.42, {"hips_h": 0.07, "lll_x": 0.05, "rll_x": 0.05, "lul_x": 0.0, "rul_x": 0.0, "spine_x": -0.12, "lft_x": -0.5, "rft_x": -0.5,
			"lua_z": 2.5, "rua_z": 2.5, "lua_x": 0.25, "rua_x": 0.25, "lla_x": 0.3, "rla_x": 0.3, "head_x": -0.25}],
		[0.62, {"hips_h": -0.04, "lll_x": 0.3, "rll_x": 0.3, "lul_x": 0.15, "rul_x": 0.15, "spine_x": 0.05, "lft_x": 0.0, "rft_x": 0.0,
			"lua_z": 2.2, "rua_z": 2.2, "head_x": -0.1}],
		[0.85, {"hips_h": 0.05, "lll_x": 0.05, "rll_x": 0.05, "lul_x": 0.0, "rul_x": 0.0, "lft_x": -0.45, "rft_x": -0.45,
			"lua_z": 2.6, "rua_z": 2.6, "spine_x": -0.1, "head_x": -0.22}],
		[1.1, {"hips_h": -0.02, "lll_x": 0.15, "rll_x": 0.15, "lft_x": 0.0, "rft_x": 0.0, "lua_z": 2.3, "rua_z": 2.3, "head_z": 0.12}],
		[1.5, {"hips_h": 0.0, "lll_x": 0.0, "rll_x": 0.0, "lul_x": 0.0, "rul_x": 0.0, "lua_z": 0.4, "rua_z": 0.4, "lua_x": 0.2, "rua_x": 0.2,
			"lla_x": 1.2, "rla_x": 1.2, "spine_x": 0.0, "head_x": 0.0, "head_z": 0.1}],
		[1.9, {}],
	]},
	"wave": {"len": 2.4, "fade": 0.3, "cancel_on_move": true, "keys": [
		[0.0, {}],
		[0.4, {"rua_z": 2.3, "rua_x": 0.35, "rla_x": 0.25, "rla_z": 0.3, "rla_y": 0.4, "rgrip": 0.05, "head_z": 0.12, "head_y": 0.08,
			"hips_z": -0.04, "spine_z": 0.05, "lul_z": 0.0}],
		[0.65, {"rla_z": -0.35}],
		[0.9, {"rla_z": 0.35}],
		[1.15, {"rla_z": -0.35}],
		[1.4, {"rla_z": 0.35}],
		[1.65, {"rla_z": -0.3}],
		[1.85, {"rua_z": 2.3, "rla_z": 0.0, "head_z": 0.12}],
		[2.4, {}],
	]},
	"angry": {"len": 2.6, "fade": 0.25, "cancel_on_move": true, "keys": [
		[0.0, {}],
		[0.3, {"lua_z": 0.18, "rua_z": 0.18, "lua_x": -0.1, "rua_x": -0.1, "lla_x": 0.55, "rla_x": 0.55, "lua_y": 0.3, "rua_y": 0.3,
			"lgrip": 1.0, "rgrip": 1.0, "spine_x": 0.08, "head_x": 0.12, "lsh": 0.14, "rsh": 0.14}],
		[0.55, {"rul_x": 0.35, "rll_x": 0.45, "head_x": 0.2}],
		[0.75, {"rul_x": 0.0, "rll_x": 0.0, "head_x": 0.15}],
		[1.0, {"head_y": 0.25, "head_z": -0.05}],
		[1.3, {"head_y": -0.25, "head_z": 0.05}],
		[1.6, {"head_y": 0.15}],
		[1.9, {"head_y": -0.3, "head_x": 0.05, "spine_y": -0.15, "hips_y": -0.1}],
		[2.2, {"lua_z": 0.18, "rua_z": 0.18, "lla_x": 0.55, "rla_x": 0.55}],
		[2.6, {}],
	]},
	"sad": {"len": 3.2, "fade": 0.5, "cancel_on_move": true, "keys": [
		[0.0, {}],
		[0.8, {"head_x": 0.45, "neck_x": 0.12, "spine_x": 0.18, "chest_x": 0.08, "lsh": -0.08, "rsh": -0.08,
			"lua_x": 0.3, "rua_x": 0.3, "lua_z": -0.2, "rua_z": -0.2, "lla_x": 0.75, "rla_x": 0.75, "lla_y": -0.5, "rla_y": -0.5,
			"lgrip": 0.4, "rgrip": 0.4, "lll_x": 0.08, "rll_x": 0.08}],
		[2.2, {"head_x": 0.5, "head_z": 0.08, "spine_x": 0.2}],
		[3.2, {}],
	]},
	"surprise": {"len": 1.4, "fade": 0.12, "cancel_on_move": true, "keys": [
		[0.0, {}],
		[0.12, {"hips_h": 0.02, "spine_x": -0.18, "head_x": -0.15, "lua_x": 0.5, "rua_x": 0.5, "lua_z": 0.35, "rua_z": 0.35,
			"lla_x": 1.7, "rla_x": 1.7, "lgrip": 0.0, "rgrip": 0.0, "lsh": 0.15, "rsh": 0.15, "rul_x": -0.2, "rll_x": 0.2}],
		[0.9, {"spine_x": -0.12, "head_x": -0.1}],
		[1.4, {}],
	]},
	"touched": {"len": 2.6, "fade": 0.35, "cancel_on_move": true, "keys": [
		[0.0, {}],
		[0.5, {"lua_x": 0.5, "rua_x": 0.5, "lua_z": -0.2, "rua_z": -0.2, "lua_y": 1.0, "rua_y": 1.0, "lla_x": 2.2, "rla_x": 2.2,
			"lgrip": 0.2, "rgrip": 0.2, "head_x": 0.1, "head_z": 0.1, "spine_x": 0.05, "lll_x": 0.1, "rll_x": 0.1}],
		[1.6, {"head_z": 0.15, "head_x": 0.14}],
		[2.6, {}],
	]},
	"panic": {"len": 2.2, "fade": 0.25, "cancel_on_move": true, "keys": [
		[0.0, {}],
		[0.3, {"head_x": 0.3, "spine_x": 0.12, "lsh": -0.1, "rsh": -0.1, "lua_z": 0.12, "rua_z": 0.12, "lgrip": 0.0, "rgrip": 0.0,
			"lll_x": 0.15, "rll_x": 0.15}],
		[0.8, {"head_z": 0.1, "spine_z": 0.04}],
		[1.3, {"head_z": -0.1, "spine_z": -0.04}],
		[1.7, {"head_z": 0.06}],
		[2.2, {}],
	]},
	# ------------------------------------------------------------ 회피 (시선 고정, 짧은 대시)
	"dodge_front": {"len": 0.5, "fade": 0.06, "cancel_on_move": false, "keys": [
		[0.0, {"spine_x": 0.35, "lul_x": 0.6, "lll_x": 0.6, "rul_x": -0.35, "rll_x": 0.5, "rft_x": -0.4,
			"lua_x": -0.6, "rua_x": -0.6, "lua_z": 0.2, "rua_z": 0.2, "lla_x": 0.6, "rla_x": 0.6, "head_x": -0.2}],
		[0.22, {"spine_x": 0.45, "lul_x": 0.75, "lll_x": 0.9, "rul_x": -0.5, "rll_x": 0.4}],
		[0.5, {"spine_x": 0.1, "lul_x": 0.1, "lll_x": 0.2, "rul_x": 0.0, "rll_x": 0.15, "lua_x": 0.0, "rua_x": 0.0}],
	]},
	# 뒤로 회피 = 백스텝: 살짝 웅크려 차고 나가 한 발을 뒤로 뻗어 몸 전체가 뒤로 물러남.
	# 상체는 거의 곧게(골반째 살짝만 뒤로) 두고, 팔은 균형 잡느라 앞으로 조금 나옴. 착지 때 무릎으로 받음
	"dodge_back": {"len": 0.55, "fade": 0.07, "cancel_on_move": false, "keys": [
		[0.0, {"hips_x": 0.0, "spine_x": 0.1, "chest_x": 0.03, "head_x": 0.06, "lul_x": 0.3, "lll_x": 0.45, "rul_x": 0.25, "rll_x": 0.45,
			"lua_x": 0.3, "rua_x": 0.3, "lua_z": 0.2, "rua_z": 0.2, "lla_x": 0.45, "rla_x": 0.45}],
		[0.13, {"hips_x": -0.09, "spine_x": 0.06, "chest_x": 0.02, "head_x": 0.05, "lul_x": 0.18, "lll_x": 0.35, "rul_x": -0.32, "rll_x": 0.28,
			"lua_x": 0.45, "rua_x": 0.4, "lua_z": 0.28, "rua_z": 0.28, "lla_x": 0.55, "rla_x": 0.55}],
		[0.3, {"hips_x": -0.04, "spine_x": 0.12, "chest_x": 0.04, "head_x": 0.04, "lul_x": 0.32, "lll_x": 0.55, "rul_x": -0.12, "rll_x": 0.45,
			"lua_x": 0.3, "rua_x": 0.28, "lua_z": 0.2, "rua_z": 0.2, "lla_x": 0.45, "rla_x": 0.45}],
		[0.55, {"hips_x": 0.0, "spine_x": 0.0, "chest_x": 0.0, "head_x": 0.0, "lul_x": 0.0, "lll_x": 0.0, "rul_x": 0.0, "rll_x": 0.0,
			"lua_x": 0.0, "rua_x": 0.0, "lua_z": 0.0, "rua_z": 0.0, "lla_x": 0.0, "rla_x": 0.0}],
	]},
	"dodge_left": {"len": 0.5, "fade": 0.06, "cancel_on_move": false, "keys": [
		[0.0, {"hips_z": -0.08, "spine_z": 0.26, "chest_z": 0.1, "head_z": 0.08, "lul_z": 0.35, "lll_x": 0.25, "rul_z": -0.05, "rll_x": 0.45,
			"lua_z": 0.55, "rua_z": 0.35, "lla_x": 0.5, "rla_x": 0.6}],
		[0.2, {"hips_z": -0.1, "spine_z": 0.34, "chest_z": 0.12, "lul_z": 0.45, "rll_x": 0.55}],
		[0.5, {"hips_z": 0.0, "spine_z": 0.05, "chest_z": 0.0, "head_z": 0.0, "lul_z": 0.1, "rll_x": 0.15, "lua_z": 0.15, "rua_z": 0.1}],
	]},
	"dodge_right": {"len": 0.5, "fade": 0.06, "cancel_on_move": false, "keys": [
		[0.0, {"hips_z": 0.08, "spine_z": -0.26, "chest_z": -0.1, "head_z": -0.08, "rul_z": 0.35, "rll_x": 0.25, "lul_z": -0.05, "lll_x": 0.45,
			"rua_z": 0.55, "lua_z": 0.35, "rla_x": 0.5, "lla_x": 0.6}],
		[0.2, {"hips_z": 0.1, "spine_z": -0.34, "chest_z": -0.12, "rul_z": 0.45, "lll_x": 0.55}],
		[0.5, {"hips_z": 0.0, "spine_z": -0.05, "chest_z": 0.0, "head_z": 0.0, "rul_z": 0.1, "lll_x": 0.15, "rua_z": 0.15, "lua_z": 0.1}],
	]},
	# ------------------------------------------------------------ 점프 준비·착지
	"jump_squat": {"len": 0.16, "fade": 0.04, "cancel_on_move": false, "keys": [
		[0.0, {"lll_x": 0.2, "rll_x": 0.2, "lul_x": 0.12, "rul_x": 0.12, "spine_x": 0.1}],
		[0.1, {"lll_x": 1.1, "rll_x": 1.1, "lul_x": 0.62, "rul_x": 0.62, "lft_x": 0.45, "rft_x": 0.45, "spine_x": 0.35,
			"lua_x": -0.5, "rua_x": -0.5, "lla_x": 0.4, "rla_x": 0.4}],
		[0.16, {"lll_x": 0.5, "rll_x": 0.5, "lul_x": 0.3, "rul_x": 0.3, "spine_x": 0.2}],
	]},
	"land": {"len": 0.38, "fade": 0.05, "cancel_on_move": false, "keys": [
		[0.0, {"lll_x": 0.3, "rll_x": 0.3, "lul_x": 0.2, "rul_x": 0.2, "spine_x": 0.15}],
		[0.09, {"lll_x": 1.2, "rll_x": 1.2, "lul_x": 0.68, "rul_x": 0.68, "lft_x": 0.5, "rft_x": 0.5, "spine_x": 0.38,
			"lua_z": 0.45, "rua_z": 0.45, "lla_x": 0.5, "rla_x": 0.5, "head_x": -0.15}],
		[0.38, {"lll_x": 0.05, "rll_x": 0.05, "lul_x": 0.0, "rul_x": 0.0, "lft_x": 0.0, "rft_x": 0.0, "spine_x": 0.0,
			"lua_z": 0.0, "rua_z": 0.0, "lla_x": 0.2, "rla_x": 0.2, "head_x": 0.0}],
	]},
}
