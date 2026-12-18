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
	# ------------------------------------------------------------ 대시 (12-18 사용자: 고개를 더 숙이고 빨라 보이게)
	# 대시(0.25초) 동안 몸을 낮게 숙인 채 미끄러지듯 나감 → 끝나면 0.17초에 걸쳐 일어섬. 머리는 앞(진행 방향)으로 숙임.
	# 채널 부호: spine_x·head_x + = 앞으로 숙임, *ul_x + = 허벅지 앞으로, *ll_x + = 무릎 굽힘, *ua_x + = 팔 뒤로
	# 앞 대시 = 달리다 튀어 나가는 스프린트 런지 (12-18 사용자 참고 GIF): 골반째 몸 전체를 앞으로 크게 기울이고
	# 머리는 등과 한 줄로 낮게. 왼다리는 몸 밑에서 무릎 굽혀 디디고 오른다리는 뒤로 길게 뻗어 발이 뜸.
	# 팔은 달리기처럼 엇갈림(오른팔 앞으로 굽힘, 왼팔 뒤로). 끝나면 달리기·서기로 자연스럽게 이어짐
	"dodge_front": {"len": 0.42, "fade": 0.03, "cancel_on_move": false, "keys": [
		[0.0, {"hips_x": 0.1, "spine_x": 0.25, "chest_x": 0.08, "head_x": 0.05, "lul_x": 0.45, "lll_x": 0.7, "rul_x": -0.35, "rll_x": 0.45,
			"lua_x": 0.4, "rua_x": -0.35, "rla_x": 0.8, "lla_x": 0.3}],
		[0.05, {"hips_x": 0.28, "spine_x": 0.5, "chest_x": 0.18, "head_x": 0.12, "lul_x": 0.65, "lll_x": 1.15, "lft_x": -0.15,
			"rul_x": -0.65, "rll_x": 0.85, "rft_x": -0.5,
			"lua_x": 1.45, "lua_z": 0.2, "lla_x": 0.5, "rua_x": -1.15, "rua_z": 0.2, "rla_x": 1.55}],
		[0.25, {"hips_x": 0.26, "spine_x": 0.48, "chest_x": 0.16, "head_x": 0.1, "lul_x": 0.6, "lll_x": 1.1, "lft_x": -0.12,
			"rul_x": -0.7, "rll_x": 0.9, "rft_x": -0.5,
			"lua_x": 1.4, "lua_z": 0.2, "lla_x": 0.5, "rua_x": -1.1, "rua_z": 0.2, "rla_x": 1.5}],
		[0.42, {}],
	]},
	# 뒤로 대시: 보던 쪽을 본 채 몸을 웅크리고 고개를 숙여 뒤로 쭉 미끄러짐. 팔은 앞에서 막는 자세
	"dodge_back": {"len": 0.42, "fade": 0.03, "cancel_on_move": false, "keys": [
		[0.0, {"spine_x": 0.2, "head_x": 0.15, "lll_x": 0.4, "rll_x": 0.4, "lul_x": 0.25, "rul_x": 0.25}],
		[0.05, {"hips_x": 0.15, "spine_x": 0.48, "chest_x": 0.18, "head_x": 0.5, "lul_x": 0.75, "lll_x": 1.0, "rul_x": -0.25, "rll_x": 0.7,
			"lua_x": 0.55, "rua_x": 0.5, "lua_z": 0.25, "rua_z": 0.25, "lla_x": 1.1, "rla_x": 1.1}],
		[0.25, {"hips_x": 0.12, "spine_x": 0.44, "chest_x": 0.16, "head_x": 0.46, "lul_x": 0.7, "lll_x": 0.95, "rul_x": -0.3, "rll_x": 0.65,
			"lua_x": 0.5, "rua_x": 0.45, "lua_z": 0.25, "rua_z": 0.25, "lla_x": 1.05, "rla_x": 1.05}],
		[0.42, {}],
	]},
	# 옆 대시: 가는 쪽으로 몸을 기울이고 낮게 숙여 미끄러짐
	"dodge_left": {"len": 0.42, "fade": 0.03, "cancel_on_move": false, "keys": [
		[0.0, {"spine_x": 0.2, "head_x": 0.15, "spine_z": 0.15}],
		[0.05, {"hips_z": -0.12, "spine_x": 0.42, "head_x": 0.46, "spine_z": 0.32, "chest_z": 0.12, "head_z": 0.1,
			"lul_z": 0.45, "lll_x": 0.5, "rul_z": -0.1, "rll_x": 0.85, "lul_x": 0.3, "rul_x": 0.3,
			"lua_z": 0.6, "rua_z": 0.4, "lua_x": 0.35, "rua_x": 0.35, "lla_x": 0.4, "rla_x": 0.5}],
		[0.25, {"hips_z": -0.1, "spine_x": 0.4, "head_x": 0.44, "spine_z": 0.3, "chest_z": 0.1, "head_z": 0.08,
			"lul_z": 0.4, "lll_x": 0.45, "rul_z": -0.1, "rll_x": 0.8, "lul_x": 0.28, "rul_x": 0.28,
			"lua_z": 0.55, "rua_z": 0.38, "lua_x": 0.3, "rua_x": 0.3, "lla_x": 0.4, "rla_x": 0.5}],
		[0.42, {}],
	]},
	"dodge_right": {"len": 0.42, "fade": 0.03, "cancel_on_move": false, "keys": [
		[0.0, {"spine_x": 0.2, "head_x": 0.15, "spine_z": -0.15}],
		[0.05, {"hips_z": 0.12, "spine_x": 0.42, "head_x": 0.46, "spine_z": -0.32, "chest_z": -0.12, "head_z": -0.1,
			"rul_z": 0.45, "rll_x": 0.5, "lul_z": -0.1, "lll_x": 0.85, "lul_x": 0.3, "rul_x": 0.3,
			"rua_z": 0.6, "lua_z": 0.4, "lua_x": 0.35, "rua_x": 0.35, "rla_x": 0.4, "lla_x": 0.5}],
		[0.25, {"hips_z": 0.1, "spine_x": 0.4, "head_x": 0.44, "spine_z": -0.3, "chest_z": -0.1, "head_z": -0.08,
			"rul_z": 0.4, "rll_x": 0.45, "lul_z": -0.1, "lll_x": 0.8, "lul_x": 0.28, "rul_x": 0.28,
			"rua_z": 0.55, "lua_z": 0.38, "lua_x": 0.3, "rua_x": 0.3, "rla_x": 0.4, "lla_x": 0.5}],
		[0.42, {}],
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
