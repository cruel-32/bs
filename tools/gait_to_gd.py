"""retarget_gait.py 가 만든 json 들을 GDScript 상수 파일로 묶는다 (내보내기에 json 이 안 들어가도 되게).

사용: python3 tools/gait_to_gd.py <출력 .gd> 이름=조합 [이름=조합 ...]
  조합 = 기본.json[@크기][+다른.json:뼈,뼈,...][!속도]
  - @크기: 동작 폭 배율 (평균 자세를 중심으로 회전·골반 흔들림을 키우거나 줄임). 보폭도 같은 비율로 바뀐다고 보고 speed 에 곱함
  - !속도: 원본 속도(m/s)를 직접 정함. tools/gait_sheet.gd MEASURE=1 로 디딘 발이 미끄러지면 고쳐 넣음
  - +다른.json:뼈들: 그 뼈들만 다른 클립에서 가져옴 (위상 0 = 왼발이 가장 앞, 두 클립 위상을 맞춰 다시 뽑음)
  예) walk=red.json@1.25+woman.json:upperChest,neck,head,leftShoulder,leftUpperArm,...
"""
import json, math, sys


def qmul(a, b):
	ax, ay, az, aw = a; bx, by, bz, bw = b
	return (aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
		aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz)


def qinv(q):
	return (-q[0], -q[1], -q[2], q[3])


def qnorm(q):
	n = math.sqrt(sum(c * c for c in q)) or 1.0
	return tuple(c / n for c in q)


def qpow(q, s):
	q = q if q[3] >= 0 else tuple(-c for c in q)
	w = max(-1.0, min(1.0, q[3]))
	ang = 2.0 * math.acos(w)
	sn = math.sqrt(max(0.0, 1.0 - w * w))
	if sn < 1e-8:
		return (0.0, 0.0, 0.0, 1.0)
	ax = (q[0] / sn, q[1] / sn, q[2] / sn)
	h = ang * s * 0.5
	return (ax[0] * math.sin(h), ax[1] * math.sin(h), ax[2] * math.sin(h), math.cos(h))


def slerp(a, b, t):
	d = sum(x * y for x, y in zip(a, b))
	if d < 0:
		b = tuple(-c for c in b); d = -d
	if d > 0.9995:
		return qnorm(tuple(x + (y - x) * t for x, y in zip(a, b)))
	th = math.acos(d)
	sa, sb = math.sin((1 - t) * th) / math.sin(th), math.sin(t * th) / math.sin(th)
	return tuple(sa * x + sb * y for x, y in zip(a, b))


def quats(flat):
	return [tuple(flat[i:i + 4]) for i in range(0, len(flat), 4)]


def flat(qs):
	out = []
	prev = None
	for q in qs:
		q = qnorm(q)
		if prev and sum(x * y for x, y in zip(prev, q)) < 0:
			q = tuple(-c for c in q)
		prev = q
		out += [round(c, 5) for c in q]
	return out


def scale_clip(d, s):
	for k, f in d["bones"].items():
		qs = quats(f)
		acc = [0.0] * 4
		for q in qs:
			if sum(x * y for x, y in zip(acc, q)) < 0:
				q = tuple(-c for c in q)
			acc = [x + y for x, y in zip(acc, q)]
		mean = qnorm(acc)
		d["bones"][k] = flat([qmul(mean, qpow(qmul(qinv(mean), q), s)) for q in qs])
	h = d["hips"]
	n = d["frames"]
	m = [sum(h[i * 3 + j] for i in range(n)) / n for j in range(3)]
	d["hips"] = [round(m[j] + (h[i * 3 + j] - m[j]) * s, 5) for i in range(n) for j in range(3)]
	d["speed"] = round(d["speed"] * s, 4)


def resample(flat_q, n_src, n_dst):
	qs = quats(flat_q)
	out = []
	for i in range(n_dst):
		x = i * n_src / n_dst
		i0 = int(x) % n_src
		out.append(slerp(qs[i0], qs[(i0 + 1) % n_src], x - int(x)))
	return flat(out)


def build(recipe):
	fix = None
	if "!" in recipe:
		recipe, fix = recipe.split("!"); fix = float(fix)
	parts = recipe.split("+")
	base = parts[0]
	sc = 1.0
	if "@" in base:
		base, sc = base.split("@"); sc = float(sc)
	d = json.load(open(base))
	if sc != 1.0:
		scale_clip(d, sc)
	src = [d["source"] + ("@%g" % sc if sc != 1.0 else "")]
	for p in parts[1:]:
		path, keys = p.split(":")
		o = json.load(open(path))
		for k in keys.split(","):
			d["bones"][k] = resample(o["bones"][k], o["frames"], d["frames"])
		src.append("%s:%s" % (o["source"], keys))
	d["source"] = " + ".join(src)
	if fix:
		d["speed"] = fix
	return d


out = sys.argv[1]
lines = ["extends RefCounted",
	"## 걷기·달리기 모션캡처 표 (자동 생성: tools/blender/retarget_gait.py → tools/gait_to_gd.py, 손으로 고치지 말 것)",
	"## 이름: {source, fps, frames, period 주기(초), speed 원본 걷는 속도(m/s), bones {뼈 키: [x,y,z,w]*frames}, hips [x,y,z]*frames}",
	"", "const CLIPS := {"]
for arg in sys.argv[2:]:
	name, recipe = arg.split("=", 1)
	d = build(recipe)
	print(name, d["source"], "주기 %.3f초 %d프레임 속도 %.2fm/s" % (d["period"], d["frames"], d["speed"]))
	lines.append('\t"%s": %s,' % (name, json.dumps(d, ensure_ascii=False, separators=(",", ":"))))
lines.append("}")
open(out, "w").write("\n".join(lines) + "\n")
