"""Meshy 모션캡처 걷기·달리기 클립을 BS 캐릭터 뼈(J_Bip_*)용 회전 표로 굽는다.

사용: python retarget_gait.py <Meshy 애니 glb> <출력 json> [--cycles N] [--fps 60]
  (bpy 5.0 venv: python3.11 -m venv v && v/bin/pip install bpy==5.0.1)

- Meshy 리깅 결과(Hips/Spine02/LeftUpLeg ...)는 우리 캐릭터 메시를 그대로 리깅한 것이라 휴식 자세가 같다.
  그래서 뼈마다 "휴식 자세 대비 전역 회전"만 옮기면 된다.
- 출력 회전은 vrm_girl._rot() 이 받는 형식: 부모 기준 변화량을 스켈레톤 공간 축으로 쓴 쿼터니언
  (rm = D_부모⁻¹ · D_뼈, D = 전역 포즈 · 전역 휴식⁻¹).
- Meshy 모델 앞 = -Y(Blender), 우리 캐릭터 앞 = +Y → Z축 180° 돌림. Blender(Z 위) → Godot(Y 위) 축 변환.
- 한 주기(왼발이 가장 앞에 나온 순간부터 다음 같은 순간까지)를 골라 fps 로 촘촘히 다시 뽑고,
  시작·끝 차이를 주기 전체에 나눠 빼서 이음매 없이 반복되게 한다.
"""
import bpy, sys, json, math
from mathutils import Matrix, Quaternion, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
src, out = argv[0], argv[1]
FPS = int(argv[argv.index("--fps") + 1]) if "--fps" in argv else 60
SKIP = int(argv[argv.index("--skip") + 1]) if "--skip" in argv else 0   # 앞쪽 주기 몇 개 건너뛰기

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
R = Matrix.Rotation(math.pi, 3, "Z")                  # Meshy 앞(-Y) → 우리 앞(+Y)
C = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))        # Blender (x,y,z) → Godot (x, z, -y)
K = C @ R
KI = K.inverted()

bpy.ops.import_scene.gltf(filepath=src)
arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
act = arm.animation_data.action
f0, f1 = act.frame_range
src_fps = bpy.context.scene.render.fps
sc = bpy.context.scene
Mw = arm.matrix_world
rest = {k: (Mw @ arm.data.bones[m].matrix_local).to_3x3().normalized() for k, (m, _) in MAP.items()}
hips_rest = Mw @ arm.data.bones["Hips"].head_local


LOOP = f1 - f0   # 한 주기짜리 클립은 끝 = 시작이라 길이만큼 돌려 씀


def sample(fr):
	fr = f0 + (fr - f0) % LOOP if fr > f1 else fr
	sc.frame_set(int(math.floor(fr)), subframe=fr - math.floor(fr))
	D = {}
	for k, (m, _) in MAP.items():
		g = (Mw @ arm.pose.bones[m].matrix).to_3x3().normalized()
		D[k] = K @ (g @ rest[k].inverted()) @ KI
	rot = {}
	for k, (_, p) in MAP.items():
		rm = D[k] if p is None else D[p].inverted() @ D[k]
		rot[k] = rm.to_quaternion().normalized()
	hp = K @ ((Mw @ arm.pose.bones["Hips"].head) - hips_rest)
	lf = Mw @ arm.pose.bones["LeftFoot"].head
	lf.y -= (Mw @ arm.pose.bones["Hips"].head).y   # 골반 기준 앞뒤 (제자리가 아닌 클립도 앞으로 나간 만큼 뺌)
	return rot, hp, lf


# --- 주기 찾기: 원본 프레임마다 골반 기준 왼발 앞뒤 위치(Meshy 앞 = -Y → 앞으로 나올수록 -y)
frames = []
fr = f0
while fr <= f1 + 1e-4:
	frames.append(fr)
	fr += 1.0
fwd = [-sample(f)[2].y for f in frames]
peaks = [i for i in range(1, len(fwd) - 1) if fwd[i] >= fwd[i - 1] and fwd[i] > fwd[i + 1] and fwd[i] > max(fwd) - 0.12]
if not peaks:
	sys.exit("주기를 찾지 못함")
if len(peaks) == 1:
	# 짧은 반복 클립(한 주기): 프레임 목록을 한 바퀴 더 이어 붙여 다음 최고점을 만든다
	n0 = len(frames) - 1
	frames += [frames[i] + LOOP for i in range(1, n0 + 1)]
	fwd += fwd[1:n0 + 1]
	peaks = [peaks[0], peaks[0] + n0]
a, b = peaks[min(SKIP, len(peaks) - 2)], peaks[min(SKIP, len(peaks) - 2) + 1]
# 정확한 최고점(포물선 보간)
def refine(i):
	y0, y1, y2 = fwd[i - 1], fwd[i], fwd[i + 1]
	den = y0 - 2 * y1 + y2
	return frames[i] + (0.5 * (y0 - y2) / den if abs(den) > 1e-9 else 0.0)
ta, tb = refine(a), refine(b)
period = (tb - ta) / src_fps
N = max(8, round(period * FPS))

# 걷는 속도: 땅에 디딘 발(발목 높이가 가장 낮은 근처)이 몸 기준으로 뒤로 밀리는 속도의 평균
lz = [sample(f)[2].z for f in frames[a:b + 1]]
zmin = min(lz)
vs = [(fwd[a + i] - fwd[a + i + 1]) * src_fps for i in range(b - a) if lz[i] < zmin + 0.02 and lz[i + 1] < zmin + 0.02]
vs = [v for v in vs if v > 0.0] or [0.0]
vs.sort()
speed = vs[len(vs) // 2]

S = [sample(ta + (tb - ta) * i / N) for i in range(N + 1)]
# 이음매 맞추기: 끝(=다음 주기 시작)과 시작의 차이를 선형으로 나눠 뺌
out_bones = {}
for k in MAP:
	qs = [s[0][k] for s in S]
	for i in range(1, len(qs)):
		if qs[i].dot(qs[i - 1]) < 0:
			qs[i] = -qs[i]
	err = qs[0].rotation_difference(qs[-1])   # qs[-1] = qs[0] * err  (끝이 시작에서 벗어난 양)
	fixed = []
	for i in range(N):
		corr = Quaternion().slerp(err, i / N)
		q = qs[i] @ corr.inverted()
		fixed.append(q.normalized())
	for i in range(1, N):
		if fixed[i].dot(fixed[i - 1]) < 0:
			fixed[i] = -fixed[i]
	out_bones[k] = [round(c, 5) for q in fixed for c in (q.x, q.y, q.z, q.w)]
hp = [s[1] for s in S]
dh = hp[-1] - hp[0]
hips = []
for i in range(N):
	v = hp[i] - dh * (i / N)
	hips += [round(v.x, 5), round(v.y, 5), round(v.z, 5)]
json.dump({"source": act.name, "fps": FPS, "frames": N, "period": round(period, 4),
	"speed": round(speed, 4), "bones": out_bones, "hips": hips}, open(out, "w"))
print("%s: 주기 %.3f초, %d프레임, 걷는 속도 %.2fm/s (원본 %d~%d)" % (act.name, period, N, speed, a, b))
