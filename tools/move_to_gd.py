"""retarget_move.py 가 만든 한 번짜리 동작 json 들을 GDScript 상수 파일로 묶는다 (내보내기에 json 이 안 들어가도 되게).

사용: python3 tools/move_to_gd.py scripts/character/move_data.gd 이름=동작.json[!빠르기][^돌기시작][&x] [...]
  !빠르기: 재생 속도 배율 (1.2 = 20% 빠르게, 길이가 그만큼 짧아짐)
  ^돌기시작: 끝에서 몸이 돈 만큼(turn)을 이 비율부터 끝까지 부드럽게 되돌림 (기본 0 = 처음부터 시간 비례)
  &x: 옆(x)으로 옮겨 간 만큼을 시간 비례로 빼서 제자리에서 차게 함 (옆걸음 없앰)
  예) python3 tools/move_to_gd.py scripts/character/move_data.gd kick_1=roundhouse.json!1.15 guard=block1.json
"""
import json, sys

out = sys.argv[1]
lines = ["extends RefCounted",
	"## 킥·가드 모션캡처 표 (자동 생성: tools/blender/retarget_move.py → tools/move_to_gd.py, 손으로 고치지 말 것)",
	"## 이름: {source, fps, frames, len 길이(초), travel [x, z] 끝까지 골반이 옮겨 간 거리(m), turn 끝까지 돈 각도,",
	"##        bones {뼈 키: [x,y,z,w]*frames}, hips [x, y, z]*frames (x·z 는 첫 프레임 기준, y 는 휴식 자세 기준)}",
	"", "const CLIPS := {"]
for arg in sys.argv[2:]:
	name, recipe = arg.split("=", 1)
	pin_x = recipe.endswith("&x")
	recipe = recipe[:-2] if pin_x else recipe
	turn_from = 0.0
	if "^" in recipe:
		recipe, turn_from = recipe.split("^"); turn_from = float(turn_from)
	sp = 1.0
	if "!" in recipe:
		recipe, sp = recipe.split("!"); sp = float(sp)
	d = json.load(open(recipe))
	d["turn_from"] = turn_from
	if pin_x:
		n = d["frames"]; tx = d["travel"][0]
		for i in range(n):
			d["hips"][i * 3] = round(d["hips"][i * 3] - tx * i / (n - 1), 5)
		d["travel"][0] = 0.0
	if sp != 1.0:
		d["len"] = round(d["len"] / sp, 4)
		d["source"] += "!%g" % sp
	print(name, d["source"], "%.2f초 %d프레임 이동 %s 회전 %.0f°" % (d["len"], d["frames"], d["travel"], d["turn"] * 57.3))
	lines.append('\t"%s": %s,' % (name, json.dumps(d, ensure_ascii=False, separators=(",", ":"))))
lines.append("}")
open(out, "w").write("\n".join(lines) + "\n")
