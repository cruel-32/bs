"""Meshy 모션캡처 한 번짜리 동작(킥·가드 등)을 BS 캐릭터 뼈(J_Bip_*)용 회전 표로 굽는다. (반복 걸음은 retarget_gait.py)

사용: python retarget_move.py <Meshy 애니 glb> <출력 json> [--from 초] [--to 초] [--fps 60] [--jbip]
  --jbip: 우리 캐릭터 뼈(J_Bip_*, 앞 +Y) 그대로 만든 애니 glb (예: motion_exports/ 의 사용자 제작 모션). 이름·앞 방향 변환 없음
  (bpy 5.0 venv: python3.11 -m venv v && v/bin/pip install bpy==5.0.1)

- Meshy 리깅 결과(Hips/Spine02/LeftUpLeg ...)는 우리 캐릭터 메시를 그대로 리깅한 것이라 휴식 자세가 같다.
  그래서 뼈마다 "휴식 자세 대비 전역 회전"만 옮기면 된다.
- 출력 회전은 vrm_girl._rot() 이 받는 형식: 부모 기준 변화량을 스켈레톤 공간 축으로 쓴 쿼터니언
  (rm = D_부모⁻¹ · D_뼈, D = 전역 포즈 · 전역 휴식⁻¹).
- Meshy 모델 앞 = -Y(Blender), 우리 캐릭터 앞 = +Y → Z축 180° 돌림. Blender(Z 위) → Godot(Y 위) 축 변환.
- --from~--to 구간을 fps 로 다시 뽑는다. 골반 위치는 첫 프레임 기준 변화량(앞뒤 이동 포함).
- travel: 끝에서 앞(-Z)으로 나간 거리, turn: 끝에서 몸이 돈 각도(+ 왼쪽). 게임은 이 둘을 몸 이동·회전으로 옮기고
  모델에선 시간에 비례해 빼서, 동작이 끝날 때 골반이 제자리로 돌아오게 한다.
"""
import bpy, sys, json, math
from mathutils import Matrix, Quaternion, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
src, out = argv[0], argv[1]
FPS = int(argv[argv.index("--fps") + 1]) if "--fps" in argv else 60
T0 = float(argv[argv.index("--from") + 1]) if "--from" in argv else None
T1 = float(argv[argv.index("--to") + 1]) if "--to" in argv else None
AIM = "--aim" in argv   # 차는 발이 가장 멀리 뻗은 순간의 방향이 캐릭터 앞(-Z)이 되게 클립 전체를 돌림

# 우리 뼈 키(vrm_girl.BONES 키) → (Meshy 뼈, 부모 키)
MAP = {
	"hips": ("Hips", None), "spine": ("Spine02", "hips"), "chest": ("Spine01", "spine"), "upperChest": ("Spine", "chest"),
	"neck": ("neck", "upperChest"), "head": ("Head", "neck"),
	"leftShoulder": ("LeftShoulder", "upperChest"), "leftUpperArm": ("LeftArm", "leftShoulder"),
	"leftLowerArm": ("LeftForeArm", "leftUpperArm"), "leftHand": ("LeftHand", "leftLowerArm"),
	"rightShoulder": ("RightShoulder", "upperChest"), "rightUpperArm": ("RightArm", "rightShoulder"),
	"rightLowerArm": ("RightForeArm", "rightUpperArm"), "rightHand": ("RightHand", "rightLowerArm"),
	"leftUpperLeg": ("LeftUpLeg", "hips"), "leftLowerLeg": ("LeftLeg", "leftUpperLeg"),
	"leftFoot": ("LeftFoot", "leftLowerLeg"), "leftToes": ("LeftToeBase", "leftFoot"),
	"rightUpperLeg": ("RightUpLeg", "hips"), "rightLowerLeg": ("RightLeg", "rightUpperLeg"),
	"rightFoot": ("RightFoot", "rightLowerLeg"), "rightToes": ("RightToeBase", "rightFoot"),
}
JBIP = "--jbip" in argv
MIXAMO = "--mixamo" in argv

bpy.ops.import_scene.gltf(filepath=src)
arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
if not JBIP and not MIXAMO and "mixamorig:Hips" in arm.data.bones:
	MIXAMO = True
if JBIP:
	# 우리 뼈 이름 그대로 (vrm_girl.BONES 와 같은 이름)
	NAMES = {"hips": "J_Bip_C_Hips", "spine": "J_Bip_C_Spine", "chest": "J_Bip_C_Chest", "upperChest": "J_Bip_C_UpperChest",
		"neck": "J_Bip_C_Neck", "head": "J_Bip_C_Head"}
	for side, S_ in (("left", "L"), ("right", "R")):
		for k, n in (("Shoulder", "Shoulder"), ("UpperArm", "UpperArm"), ("LowerArm", "LowerArm"), ("Hand", "Hand"),
				("UpperLeg", "UpperLeg"), ("LowerLeg", "LowerLeg"), ("Foot", "Foot"), ("Toes", "ToeBase")):
			NAMES[side + k] = "J_Bip_%s_%s" % (S_, n)
	MAP = {k: (NAMES[k], p) for k, (_, p) in MAP.items()}
elif MIXAMO:
	# 표준 Mixamo 뼈 이름 (mixamorig:Spine → Spine1 → Spine2 순서)
	MIXAMO_SPINE = {"spine": "mixamorig:Spine", "chest": "mixamorig:Spine1", "upperChest": "mixamorig:Spine2", "neck": "mixamorig:Neck"}
	MAP = {k: (MIXAMO_SPINE.get(k, "mixamorig:" + m), p) for k, (m, p) in MAP.items()}
HIPS = MAP["hips"][0]
TOES = (MAP["leftToes"][0], MAP["rightToes"][0])
R = Matrix.Identity(3) if JBIP else Matrix.Rotation(math.pi, 3, "Z")   # Meshy/Mixamo 앞(-Y) → 우리 앞(+Y)
C = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))        # Blender (x,y,z) → Godot (x, z, -y)
K = C @ R
KI = K.inverted()

act = arm.animation_data.action
f0, f1 = act.frame_range
src_fps = bpy.context.scene.render.fps
sc = bpy.context.scene
Mw = arm.matrix_world
rest = {k: (Mw @ arm.data.bones[m].matrix_local).to_3x3().normalized() for k, (m, _) in MAP.items()}
hips_rest = Mw @ arm.data.bones[HIPS].head_local


def sample(fr):
	sc.frame_set(int(math.floor(fr)), subframe=fr - math.floor(fr))
	D = {}
	for k, (m, _) in MAP.items():
		g = (Mw @ arm.pose.bones[m].matrix).to_3x3().normalized()
		D[k] = K @ (g @ rest[k].inverted()) @ KI
	rot = {}
	for k, (_, p) in MAP.items():
		rm = D[k] if p is None else D[p].inverted() @ D[k]
		rot[k] = rm.to_quaternion().normalized()
	hw = Mw @ arm.pose.bones[HIPS].head
	hp = K @ (hw - hips_rest)
	toes = [K @ ((Mw @ arm.pose.bones[t].head) - hw) for t in TOES]
	return rot, hp, toes


a = f0 + (T0 * src_fps if T0 is not None else 0.0)
b = f0 + T1 * src_fps if T1 is not None else f1
length = (b - a) / src_fps
N = max(2, round(length * FPS)) + 1
S = [sample(a + (b - a) * i / (N - 1)) for i in range(N)]
aim_deg = 0.0
if AIM:
	best, bv = -1.0, None
	for s_ in S:
		for t in s_[2]:
			h = math.hypot(t.x, t.z) + 0.5 * t.y
			if h > best:
				best, bv = h, t
	yaw = math.atan2(-bv.x, -bv.z)          # 그 방향의 rotation.y
	Q = Quaternion((0, 1, 0), -yaw)         # 돌려서 앞으로
	aim_deg = math.degrees(yaw)
	S = [({k: (Q @ q) if k == "hips" else q for k, q in s_[0].items()}, Q @ s_[1], s_[2]) for s_ in S]
out_bones = {}
for k in MAP:
	qs = [s[0][k] for s in S]
	for i in range(1, len(qs)):
		if qs[i].dot(qs[i - 1]) < 0:
			qs[i] = -qs[i]
	out_bones[k] = [round(c, 5) for q in qs for c in (q.x, q.y, q.z, q.w)]
h0 = S[0][1]
hips = []
for s in S:
	v = s[1] - h0
	hips += [round(v.x, 5), round(s[1].y, 5), round(v.z, 5)]
# 끝 자세의 앞 방향(우리 캐릭터 스켈레톤 앞 = -Z, Godot rotation.y 와 같은 부호)과 이동 거리
def yaw_of(q):
	f = q @ Vector((0, 0, -1))
	return math.atan2(-f.x, -f.z)
turn = yaw_of(S[-1][0]["hips"]) - yaw_of(S[0][0]["hips"])
turn = (turn + math.pi) % (2 * math.pi) - math.pi
d = S[-1][1] - h0
json.dump({"source": act.name, "fps": FPS, "frames": N, "len": round(length, 4),
	"travel": [round(d.x, 4), round(d.z, 4)], "turn": round(turn, 4), "bones": out_bones, "hips": hips}, open(out, "w"))
print("aim %.0f°" % aim_deg) if AIM else None
print("%s: %.2f초 (원본 %.2f~%.2f초 / 전체 %.2f초), %d프레임, 이동 x%.2f z%.2f m, 회전 %.0f°" % (
	act.name, length, (a - f0) / src_fps, (b - f0) / src_fps, (f1 - f0) / src_fps, N, d.x, d.z, math.degrees(turn)))
