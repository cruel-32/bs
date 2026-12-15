"""Atelier v4 캐릭터 손보기 → 폴리곤 줄이기 → GLB 내보내기 (원본 GLB 4개를 한 번에).

사용:  python tools/blender/process_atelier.py <원본 GLB 폴더> <출력 폴더>
        (pip bpy 5.0.1, Python 3.11. 원본 = 사용자 Atelier_v4.zip 의 Atelier/Models)

손보는 것
1. 겨드랑이: 팔을 들면 가슴·옆구리가 팔을 따라 늘어나던 것 → 팔 둘레 밖 정점의 위팔 뼈 몫을 가슴 뼈로 옮김
2. 신발·발: 반대쪽 다리 뼈 가중치가 섞인 정점 → 정점이 있는 쪽 다리 뼈로 옮김
   (두 신발이 서 있을 때 겹치는 건 모델 자체 간격 문제라 게임에서 다리를 조금 벌려 해결: VrmGirl.leg_spread)
3. 폴리곤 줄이기: 몸·발·옷·안경테·팔·눈가만 (셰이프 키 메시는 그대로)
"""
import bpy  # noqa: I001
import sys
import os
from mathutils import Vector

FILES = ["00_Common_Body_v4.glb", "01_Office_v4.glb", "02_Sport_v4.glb", "03_Active_v4.glb"]

## 메시 이름 → 남길 비율
RATIO = {
    "Body_Upper": 0.40, "Body_Lower": 0.33, "Feet": 0.16,
    "Ivory_Top": 0.5, "Ivory_Bottom": 0.5,
    "Forearms": 0.5, "Face_Mid": 0.6,
    "Glasses_Frame": 0.4,
    "Office_Blouse": 0.33, "Office_Skirt_Hosiery": 0.45, "Office_Heels": 0.4,
    "Sport_Tank": 0.4, "Sport_Shorts": 0.3, "Sport_Slides": 0.25,
    "Active_Tee": 0.4, "Active_Leggings": 0.42, "Active_Sneakers": 0.25,
}

## 겨드랑이 가중치를 다시 나눌 메시와 뼈
ARMPIT_MESHES = ["Body_Upper", "Ivory_Top", "Office_Blouse", "Sport_Tank", "Active_Tee"]
ARM_CENTER_IN = 0.02    # 위팔 뼈 선 → 팔 중심 (몸 쪽으로, m)
ARM_R_IN = 0.055        # 팔 중심에서 이 반지름 안은 위팔 몫 그대로 (소매 두께 포함)
ARM_R_OUT = 0.08        # 이 반지름 밖은 위팔 몫 0 (옆구리·가슴)
ARM_T_MIN = -0.01       # 위팔 뼈를 따라 이 구간(m)에서만
ARM_T_MAX = 0.24

## 다리 뼈 (좌우 바꿀 대상)
LEG_BONES = ["UpperLeg", "LowerLeg", "Foot", "ToeBase"]
FOOT_MESHES = ["Feet", "Office_Heels", "Sport_Slides", "Active_Sneakers"]
## 치마 밑단: 밑단 높이 띠(z0, z1)·밀어 넣는 거리·덮였는지 볼 거리 (m)
PUSH_INNER = {"Office_Skirt_Hosiery": (0.76, 0.86, 0.006, 0.03)}
## 겹친 옷 끝을 같은 파일의 다른 옷 안으로: 덮는 메시, 이 높이 아래, 깊이(m)
SINK = {"Active_Tee": ("Active_Leggings", 0.982, 0.002)}
## 몸에 딱 붙어 맨살이 뚫고 나오는 옷 띠: 몸 메시, 높이 z0~z1, 최소 틈(m)
LIFT_OFF = {"Active_Leggings": (("Body_Lower",), 0.92, 1.01, 0.003)}
## 레깅스 허리: 맨 위에서 band(m) 구간 텍스처를 그 아래(ref_lo~ref_hi) 원단 색 한 가지로 칠함
FLAT_BAND = {"Active_Leggings": (0.03, 0.90, 0.94)}
## 치마 밑단: 높이 z0~z1 에서 밑단선 위는 치마 색, 아래는 스타킹 색으로 다시 칠함
HEM_LINE = {"Office_Skirt_Hosiery": (0.765, 0.83)}
## 티셔츠 메시가 배를 덮고 레깅스 허리 위까지 검게 칠해져 톱니로 번짐 → 이 높이 띠를 ref 높이의 맨살 색 한 가지로
SKIN_BAND = {"Active_Tee": (0.88, 1.036, 1.036, 1.06)}
## 이음새 정점 합치고 법선 다시 계산할 메시 (다시 칠한 띠 위 갈라진 선) + 구겨진 띠 펴기
WELD = {"Active_Tee": (0.96, 1.035)}   # 이 높이 띠는 구겨진 면도 폄
## 구겨진 옷 띠를 공통 바디 표면에 맞춤: 바디 메시들, 높이 z0~z1, 띄울 거리
SNAP = {"Active_Tee": (("Body_Upper", "Body_Lower"), 0.975, 1.03, 0.0015)}
## 폴리곤 줄일 때 덜 줄일 높이 띠 (다시 칠한 곳)
KEEP_BANDS = {"Active_Tee": (0.95, 1.05), "Office_Skirt_Hosiery": (0.73, 0.83), "Active_Leggings": (0.95, 1.01)}
## 메시 맨 위를 이 높이로 잘라 평평하게 (레깅스 허리 위로 삐죽 솟은 톱니)
CLAMP_TOP = {}
LEG_MESHES = ["Body_Lower", "Office_Skirt_Hosiery", "Active_Leggings", "Sport_Shorts"]


def tris(me) -> int:
    return sum(len(p.vertices) - 2 for p in me.polygons)


def smoothstep(a: float, b: float, x: float) -> float:
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def armature() -> bpy.types.Object:
    return [o for o in bpy.context.scene.objects if o.type == "ARMATURE"][0]


def bone_head(arm, name: str) -> Vector:
    return arm.matrix_world @ arm.data.bones[name].head_local


def weights_of(ob, v) -> dict:
    return {ob.vertex_groups[g.group].name: g.weight for g in v.groups if g.weight > 0.0}


def set_weights(ob, vi: int, w: dict, names) -> None:
    for n in names:
        vg = ob.vertex_groups.get(n) or ob.vertex_groups.new(name=n)
        if w.get(n, 0.0) > 1e-5:
            vg.add([vi], w[n], "REPLACE")
        else:
            vg.remove([vi])


# ------------------------------------------------------------------ 1. 겨드랑이
def fix_armpits(ob, arm) -> int:
    """위팔 뼈 몫이 옆구리·가슴까지 번져 있던 것을 팔 둘레 안쪽으로만 줄임.
    위팔 뼈 선은 팔 바깥쪽 살에 붙어 있어서, 팔 중심 = 뼈 선에서 몸 쪽으로 ARM_CENTER_IN 옮긴 선.
    그 중심에서 ARM_R_IN 안은 그대로, ARM_R_OUT 밖은 위팔 몫 0 (뺀 몫은 가슴 뼈로).
    위치만 보고 정하므로 몸·속옷·옷이 같은 자리에선 같이 움직임."""
    changed = 0
    for s in ["L", "R"]:
        b = arm.data.bones["J_Bip_%s_UpperArm" % s]
        h = arm.matrix_world @ b.head_local
        ax = ((arm.matrix_world @ b.tail_local) - h).normalized()
        medial = Vector((1.0 if h.x < 0.0 else -1.0, 0.0, 0.0))
        c0 = h + medial * ARM_CENTER_IN
        ua = "J_Bip_%s_UpperArm" % s
        for v in ob.data.vertices:
            p = ob.matrix_world @ v.co
            if (p.x < 0.0) != (h.x < 0.0):
                continue
            d = p - c0
            t = d.dot(ax)
            if t < ARM_T_MIN or t > ARM_T_MAX:
                continue
            w = weights_of(ob, v)
            wu = w.get(ua, 0.0)
            if wu <= 0.0:
                continue
            r = (d - ax * t).length
            # 겨드랑이 꼭대기(어깨 근처)에선 효과를 줄여 어깨 살이 같이 올라가게
            strength = smoothstep(ARM_T_MIN, ARM_T_MIN + 0.06, t) * (1.0 - smoothstep(ARM_T_MAX - 0.04, ARM_T_MAX, t))
            keep = 1.0 - strength * smoothstep(ARM_R_IN, ARM_R_OUT, r)
            if keep >= 0.999:
                continue
            moved = wu * (1.0 - keep)
            torso = "J_Bip_C_UpperChest" if p.z > 1.2 else "J_Bip_C_Chest"
            new = {ua: wu * keep, torso: w.get(torso, 0.0) + moved}
            set_weights(ob, v.index, new, [ua, torso])
            changed += 1
    return changed


# ------------------------------------------------------------------ 2. 다리 좌우
def _components(me) -> list:
    parent = list(range(len(me.vertices)))

    def find(a: int) -> int:
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    for e in me.edges:
        x, y = find(e.vertices[0]), find(e.vertices[1])
        if x != y:
            parent[x] = y
    groups = {}
    for v in me.vertices:
        groups.setdefault(find(v.index), []).append(v)
    return list(groups.values())


def _side_mass(ob, v, s: str) -> float:
    return sum(g.weight for g in v.groups if ("_%s_" % s) in ob.vertex_groups[g.group].name)


def fix_leg_sides(ob, by_component: bool) -> int:
    """반대쪽 다리 뼈 몫을 정점이 속한 쪽 다리 뼈로 옮김.
    신발·발(by_component): 두 신발이 가운데서 겹쳐 있어 위치로는 못 가름 → 이어진 면 덩어리마다 다수결로 쪽을 정함.
    다리(그 외): 가운데(가랑이)를 뺀 정점을 위치(x 부호)로, 허벅지 위쪽(높이 0.6m 위)은 그대로."""
    jobs = []
    if by_component:
        for comp in _components(ob.data):
            lm = sum(_side_mass(ob, v, "L") for v in comp)
            rm = sum(_side_mass(ob, v, "R") for v in comp)
            s = "L" if lm >= rm else "R"
            jobs += [(v, s) for v in comp]
    else:
        for v in ob.data.vertices:
            p = ob.matrix_world @ v.co
            if abs(p.x) < 0.02 or p.z > 0.6:
                continue
            jobs.append((v, "L" if p.x < 0.0 else "R"))
    changed = 0
    for v, s in jobs:
        o = "R" if s == "L" else "L"
        w = weights_of(ob, v)
        new = {}
        names = []
        for b in LEG_BONES:
            own, other = "J_Bip_%s_%s" % (s, b), "J_Bip_%s_%s" % (o, b)
            if w.get(other, 0.0) > 0.0:
                new[own] = w.get(own, 0.0) + w[other]
                new[other] = 0.0
                names += [own, other]
        if names:
            set_weights(ob, v.index, new, names)
            changed += 1
    return changed


# ------------------------------------------------------------------ 3. 겹친 옷 가장자리
def push_inner_layer(ob, z0: float, z1: float, push: float, reach: float) -> int:
    """한 메시 안에서 두 겹이 겹친 띠(z0~z1, 예: 치마 밑단 안쪽의 허벅지)에서 바깥쪽에 다른 면이 덮고 있는
    안쪽 면을 안으로 push 만큼 밀어 넣음 → 밑단에서 안쪽 면이 뚫고 나와 들쭉날쭉해 보이던 것 제거.
    덮였는지는 면 가운데서 법선 방향으로 reach 안에 같은 메시 면이 있는지로 판단."""
    from mathutils.bvhtree import BVHTree
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    tree = BVHTree.FromBMesh(bm)
    move = {}
    for f in bm.faces:
        c = f.calc_center_median()
        if c.z < z0 - 0.02 or c.z > z1 + 0.02:
            continue
        n = f.normal
        hit = tree.ray_cast(c + n * 0.0005, n, reach)
        if hit[0] is None or hit[2] == f.index:
            continue
        # 띠 위·아래 끝에서 서서히
        k = smoothstep(z0 - 0.02, z0, c.z) * (1.0 - smoothstep(z1, z1 + 0.02, c.z))
        for v in f.verts:
            d = move.get(v.index)
            want = -v.normal * push * k
            if d is None or want.length > d.length:
                move[v.index] = want
    for i, d in move.items():
        ob.data.vertices[i].co += d
    bm.free()
    return len(move)


BODY_SURF = {}   # 공통 바디 메시 (이름 → (정점, 면)): 옷 파일을 손볼 때 몸 표면과의 틈을 재려고 기억해 둠


def lift_off_body(ob, bodies: tuple, z0: float, z1: float, gap: float) -> int:
    """옷 정점이 몸 표면에 너무 붙어 있으면(틈 < gap) 몸 법선 방향으로 띄움 → 가장자리에서 맨살이 톱니처럼 뚫고
    나오던 것(레깅스 허리) 제거. 위·아래 1cm 에서 서서히."""
    from mathutils.bvhtree import BVHTree
    verts, polys = [], []
    for body in bodies:
        if body in BODY_SURF:
            vs, ps = BODY_SURF[body]
            polys += [tuple(i + len(verts) for i in p) for p in ps]
            verts += vs
    if not verts:
        return 0
    tree = BVHTree.FromPolygons(verts, polys)
    n = 0
    for v in ob.data.vertices:
        p = ob.matrix_world @ v.co
        k = smoothstep(z0 - 0.01, z0, p.z) * (1.0 - smoothstep(z1, z1 + 0.01, p.z))
        if k <= 0.0:
            continue
        # 옷 법선 방향 바깥 3cm 에서 안으로 쏴서 가장 바깥 몸 표면을 찾음 (몸 메시가 여러 겹이라 가장 가까운 점으로는 부족)
        nw = (ob.matrix_world.to_3x3() @ v.normal).normalized()
        hit = tree.ray_cast(p + nw * 0.03, -nw, 0.03 + gap)
        if hit[0] is None:
            continue
        cur = hit[3] - 0.03          # 옷 정점이 몸 표면보다 바깥에 있는 거리 (음수 = 몸 안에 묻힘)
        if cur < gap:
            v.co += ob.matrix_world.inverted().to_3x3() @ (nw * (gap - cur) * k)
            n += 1
    return n


def sink_under(ob, other, zmax: float, depth: float) -> int:
    """액티브 티셔츠 메시는 배꼽 아래 레깅스 허리까지 내려와 있고 그 끝 텍스처가 맨살·검정 톱니로 번져 있음
    → zmax 아래 정점(팔 제외)을 레깅스(other) 표면 안쪽 depth 로 넣어 레깅스의 곧은 허리선이 보이게."""
    from mathutils.bvhtree import BVHTree
    verts = [(other.matrix_world @ v.co).copy() for v in other.data.vertices]
    polys = [tuple(p.vertices) for p in other.data.polygons]
    tree = BVHTree.FromPolygons(verts, polys)
    n = 0
    for v in ob.data.vertices:
        p = ob.matrix_world @ v.co
        k = 1.0 - smoothstep(zmax, zmax + 0.012, p.z)
        if k <= 0.0:
            continue
        w = weights_of(ob, v)
        if sum(x for b, x in w.items() if "Arm" in b or "Hand" in b) > 0.3:
            continue
        loc, nrm, _i, d = tree.find_nearest(p)
        if loc is None or d > 0.02:
            continue
        cur = (p - loc).dot(nrm)
        if cur > -depth:
            v.co += ob.matrix_world.inverted().to_3x3() @ (nrm * (-depth - cur) * k)
            n += 1
    return n


# ------------------------------------------------------------------ 3-2. 텍스처 띠 다시 칠하기
## AI 가 구운 텍스처는 색 경계(레깅스 허리 위 맨살, 치마 밑단 아래 허벅지)가 톱니처럼 번져 있음.
## 그 띠 안 삼각형만 UV 공간에서 픽셀 단위로 다시 칠함 (같은 아틀라스의 다른 부분은 그대로).
def _base_image(ob):
    for n in ob.data.materials[0].node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.outputs[0].links and n.outputs[0].links[0].to_node.type == "BSDF_PRINCIPLED":
            return n.image
    return None


def _image_array(img):
    import numpy as np
    w, h = img.size
    a = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(h, w, 4)


def _store_image(img, px) -> None:
    img.pixels.foreach_set(px.ravel())
    img.update()
    img.file_format = "JPEG"     # 원본처럼 JPEG 로 다시 넣음 (PNG 면 파일이 2MB 넘게 커짐)
    img.pack()


def _raster(tri_uv, w: int, h: int, margin: float = 0.7):
    """UV 삼각형 안(가장자리에서 margin 픽셀 밖까지) 픽셀 (x, y, 무게중심좌표 3개) 목록."""
    import numpy as np
    p = np.array([[u * w - 0.5, v * h - 0.5] for u, v in tri_uv])
    x0, y0 = np.floor(p.min(axis=0)).astype(int) - 3
    x1, y1 = np.ceil(p.max(axis=0)).astype(int) + 3
    x0, y0 = max(x0, 0), max(y0, 0)
    x1, y1 = min(x1, w - 1), min(y1, h - 1)
    if x1 < x0 or y1 < y0:
        return []
    xs, ys = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
    q = np.stack([xs.ravel(), ys.ravel()], axis=1).astype(np.float64)
    a, b, c = p
    m = np.array([b - a, c - a]).T
    if abs(np.linalg.det(m)) < 1e-9:
        return []
    l12 = np.linalg.solve(m, (q - a).T).T
    l0 = 1.0 - l12.sum(axis=1)
    bary = np.column_stack([l0, l12])
    # 가장자리에서 margin 픽셀까지 (UV 섬 가장자리 여백도 칠해야 이음새에 옛 색 줄이 안 생김)
    area2 = abs(np.linalg.det(m))
    edge = np.array([np.linalg.norm(c - b), np.linalg.norm(a - c), np.linalg.norm(b - a)])
    dist = bary * (area2 / np.maximum(edge, 1e-9))     # 각 변까지 부호 있는 거리(픽셀)
    inside = (dist >= -margin).all(axis=1)
    bary = np.clip(bary, 0.0, None)
    bary = bary / bary.sum(axis=1, keepdims=True)
    return [(int(q[i, 0]), int(q[i, 1]), bary[i]) for i in np.nonzero(inside)[0]]


def paint_flat_band(ob, band: float, ref_lo: float, ref_hi: float) -> int:
    import numpy as np
    img = _base_image(ob)
    px = _image_array(img)
    w, h = img.size
    me = ob.data
    me.calc_loop_triangles()
    uv = me.uv_layers.active.data
    top = max(v.co.z for v in me.vertices)
    ref = []
    for t in me.loop_triangles:
        if ref_lo <= t.center.z <= ref_hi:
            u, v = uv[t.loops[0]].uv
            ref.append(px[min(h - 1, int(v * h)), min(w - 1, int(u * w)), :3])
    col = np.median(np.array(ref), axis=0)
    n = 0
    for t in me.loop_triangles:
        if max(me.vertices[i].co.z for i in t.vertices) < top - band:
            continue
        for x, y, _b in _raster([uv[l].uv for l in t.loops], w, h, 4.0):
            px[y, x, :3] = col
            n += 1
    _store_image(img, px)
    return n


def paint_hem_line(ob, z0: float, z1: float) -> int:
    """치마 밑단이 텍스처에서 톱니처럼 번져 있음(치마 검정이 허벅지로 흘러내리고 스타킹 색이 치마로 파고듦).
    몸 둘레 각도마다 치마 겉면(안쪽 3cm 안에 허벅지가 있는 면)이 시작하는 높이를 매끈한 밑단선으로 정하고,
    z0~z1 의 드러난 면 픽셀을 선 위는 치마 색, 선 아래는 바로 아래(z0) 스타킹 색으로 다시 칠함.
    치마 안에 가려진 허벅지 면(바깥 3cm 안에 치마가 있음)은 밑단선 아래만 (치마가 벌어진 곳은 아래에서 보임)."""
    from mathutils.bvhtree import BVHTree
    from mathutils import Vector
    from mathutils.geometry import barycentric_transform
    import math
    import numpy as np
    import bmesh
    img = _base_image(ob)
    px = _image_array(img)
    src = px.copy()
    w, h = img.size
    me = ob.data
    me.calc_loop_triangles()
    uv = me.uv_layers.active.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    tree = BVHTree.FromBMesh(bm)
    nb = 72

    def abin(p) -> float:
        return (math.atan2(p.x, p.y) + math.pi) / (2.0 * math.pi) * nb
    kind = {}
    for t in me.loop_triangles:
        c = t.center
        if not (z0 - 0.01 <= c.z <= z1 + 0.03):
            continue
        n = t.normal
        if tree.ray_cast(c + n * 0.0005, n, 0.03)[0] is not None:
            kind[t.index] = "covered"
        elif tree.ray_cast(c - n * 0.0005, -n, 0.03)[0] is not None:
            kind[t.index] = "skirt"
        else:
            kind[t.index] = "single"
    # 밑단선: 각도별 치마 겉면 가장 낮은 높이 → 둥글게 중앙값·평균
    low = [None] * nb
    for t in me.loop_triangles:
        if kind.get(t.index) == "skirt":
            k = int(abin(t.center)) % nb
            z = min(me.vertices[j].co.z for j in t.vertices)
            low[k] = z if low[k] is None else min(low[k], z)
    for _ in range(nb):
        if all(x is not None for x in low):
            break
        low = [x if x is not None else (low[i - 1] if low[i - 1] is not None else low[(i + 1) % nb]) for i, x in enumerate(low)]
    if any(x is None for x in low):
        return 0
    med = [sorted(low[(i + j) % nb] for j in range(-3, 4))[3] for i in range(nb)]
    # 치마 겉면을 못 찾은 각도(허벅지와 3cm 넘게 떨어진 곳)는 높이가 튀므로 전체 중앙값 ±1.2cm 로 묶음
    mid = sorted(med)[nb // 2]
    med = [min(max(x, mid - 0.012), mid + 0.012) for x in med]
    line = [sum(med[(i + j) % nb] for j in range(-3, 4)) / 7.0 for i in range(nb)]

    def line_at(p) -> float:
        a = abin(p) - 0.5
        i = int(math.floor(a))
        f = a - i
        return line[i % nb] * (1.0 - f) + line[(i + 1) % nb] * f
    skirt_ref = []
    for t in me.loop_triangles:
        if kind.get(t.index) == "skirt" and t.center.z > line_at(t.center) + 0.015:
            u = sum(uv[l].uv.x for l in t.loops) / 3.0
            v = sum(uv[l].uv.y for l in t.loops) / 3.0
            skirt_ref.append(src[min(h - 1, int(v * h)), min(w - 1, int(u * w)), :3])
    skirt_col = np.median(np.array(skirt_ref), axis=0)

    def sample(q):
        loc, _nrm, fi, _d = tree.find_nearest(q)
        if loc is None:
            return None
        f = bm.faces[fi]
        vs = [l.vert.co for l in f.loops]
        uvs = [uv[l.index].uv.to_3d() for l in f.loops]
        r_ = barycentric_transform(loc, vs[0], vs[1], vs[2], uvs[0], uvs[1], uvs[2])
        return src[min(h - 1, max(0, int(r_.y * h))), min(w - 1, max(0, int(r_.x * w))), :3]
    n = 0
    for t in me.loop_triangles:
        kd = kind.get(t.index)
        if kd is None or not (z0 <= t.center.z <= z1):
            continue
        cos = [me.vertices[j].co for j in t.vertices]
        for x, y, b in _raster([uv[l].uv for l in t.loops], w, h, 2.0):
            p = cos[0] * b[0] + cos[1] * b[1] + cos[2] * b[2]
            if p.z >= line_at(p):
                # 선 위: 스타킹 색이 묻은 픽셀만 치마 색으로 (치마 무늬는 그대로).
                # 치마 안 허벅지도 치마 색: 치마 아래 끝 모양이 들쭉날쭉해 틈으로 보여도 치마처럼 이어 보이게
                c = src[y, x, :3]
                if kd != "covered" and c[0] <= skirt_col[0] + 0.1:
                    continue
                px[y, x, :3] = skirt_col
            else:
                cs = [sample(Vector((p.x, p.y, z0 - 0.004 - 0.008 * j))) for j in range(3)]
                cs = [c for c in cs if c is not None]
                if not cs:
                    continue
                px[y, x, :3] = np.mean(cs, axis=0)
            n += 1
    bm.free()
    _store_image(img, px)
    print(f"    밑단선 높이 {min(line):.3f}~{max(line):.3f}")
    return n


def paint_skin_band(ob, z0: float, z1: float, ref_lo: float, ref_hi: float) -> int:
    import numpy as np
    img = _base_image(ob)
    px = _image_array(img)
    w, h = img.size
    me = ob.data
    me.calc_loop_triangles()
    uv = me.uv_layers.active.data
    ref = []
    for t in me.loop_triangles:
        if ref_lo <= t.center.z <= ref_hi:
            u = sum(uv[l].uv.x for l in t.loops) / 3.0
            v = sum(uv[l].uv.y for l in t.loops) / 3.0
            c = px[min(h - 1, int(v * h)), min(w - 1, int(u * w)), :3]
            if c[0] > 0.8 and 0.62 < c[1] < 0.9 and 0.5 < c[2] < 0.82 and c[0] - c[2] > 0.12:   # 맨살 색만
                ref.append(c)
    if not ref:
        return 0
    col = np.median(np.array(ref), axis=0)
    n = 0
    for t in me.loop_triangles:
        zs = [me.vertices[i].co.z for i in t.vertices]
        if max(zs) < z0 or min(zs) > z1:
            continue
        for x, y, _b in _raster([uv[l].uv for l in t.loops], w, h, 4.0):
            px[y, x, :3] = col
            n += 1
    _store_image(img, px)
    return n


def clamp_top(ob, zmax: float) -> int:
    n = 0
    for v in ob.data.vertices:
        if v.co.z > zmax:
            v.co.z = zmax
            n += 1
    return n


def snap_to_body(ob, bodies: tuple, z0: float, z1: float, offset: float) -> int:
    """구겨진 옷 띠(티셔츠 배 부분) 정점을 매끈한 공통 바디 표면 + offset 위로 옮김 (위·아래 끝 1cm 서서히)."""
    from mathutils.bvhtree import BVHTree
    verts, polys = [], []
    for body in bodies:
        if body in BODY_SURF:
            vs, ps = BODY_SURF[body]
            polys += [tuple(i + len(verts) for i in p) for p in ps]
            verts += vs
    if not verts:
        return 0
    tree = BVHTree.FromPolygons(verts, polys)
    n = 0
    for v in ob.data.vertices:
        p = ob.matrix_world @ v.co
        k = smoothstep(z0 - 0.01, z0, p.z) * (1.0 - smoothstep(z1, z1 + 0.012, p.z))
        if k <= 0.0:
            continue
        w = weights_of(ob, v)
        if sum(x for b, x in w.items() if "Arm" in b or "Hand" in b) > 0.3:
            continue
        loc, nrm, _i, d = tree.find_nearest(p)
        if loc is None or d > 0.03:
            continue
        want = loc + nrm * offset
        v.co = ob.matrix_world.inverted() @ p.lerp(want, k)
        n += 1
    return n


def weld_smooth(ob, z0: float, z1: float, dist: float = 0.0002) -> int:
    """UV 이음새마다 정점이 갈라져 있고 가져온 법선도 이음새에서 끊겨 있어, 다시 칠한 맨살 위로 갈라진 선(그늘)이
    보였음 → 같은 자리 정점을 합치고 저장된 법선을 지워 부드럽게 다시 계산 (UV 는 면 모서리마다 따로라 그대로)."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    before = len(bm.verts)
    # 띠 안에서 안쪽을 보는 면(안감 겹: 양면 그리기라 틈으로 어둡게 비침)은 지움. 팔 살은 그대로
    arm = [sum(x for b, x in weights_of(ob, v).items() if "Arm" in b or "Hand" in b) > 0.3 for v in ob.data.vertices]
    kill = []
    for f in bm.faces:
        c = f.calc_center_median()
        if not (z0 < c.z < z1) or any(arm[v.index] for v in f.verts):
            continue
        r = Vector((c.x, c.y, 0.0))
        if r.length > 1e-4 and f.normal.dot(r.normalized()) < -0.2:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    print(f"    안감 면 {len(kill)} 지움")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
    after = len(bm.verts)
    bm.to_mesh(ob.data)
    bm.free()
    if ob.data.has_custom_normals:
        bpy.context.view_layer.objects.active = ob
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    for p in ob.data.polygons:
        p.use_smooth = True
    return before - after


# ------------------------------------------------------------------ 4. 줄이기
def decimate(ob) -> None:
    r = RATIO.get(ob.name)
    if not r or ob.data.shape_keys:
        return
    mod = ob.modifiers.new("decimate", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = r
    mod.use_collapse_triangulate = True
    keep = KEEP_BANDS.get(ob.name)
    if keep:
        # 다시 칠한 띠는 덜 줄임: 줄이면 삼각형이 UV 섬 경계를 넘어 칠 안 한 픽셀을 집음 (검은 조각)
        vg = ob.vertex_groups.new(name="_keep")
        ids = [v.index for v in ob.data.vertices if keep[0] <= v.co.z <= keep[1]]
        vg.add(ids, 1.0, "REPLACE")
        mod.vertex_group = vg.name
        mod.invert_vertex_group = True
        mod.vertex_group_factor = 1000.0
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_move_to_index(modifier="decimate", index=0)
    bpy.ops.object.modifier_apply(modifier="decimate")


def _drop_keep_group(ob) -> None:
    vg = ob.vertex_groups.get("_keep")
    if vg:
        ob.vertex_groups.remove(vg)


def run(src: str, dst: str, do_decimate: bool) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    # 가져오기가 뼈 표시용으로 만든 도형(Icosphere 등)은 지움: 원래 파일엔 없는 메시
    for ob in list(bpy.context.scene.objects):
        if ob.type == "MESH" and ob.name.startswith("Icosphere"):
            bpy.data.objects.remove(ob, do_unlink=True)
    arm = armature()
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for ob in meshes:
        if ob.name.startswith("Body_"):
            BODY_SURF[ob.name] = ([(ob.matrix_world @ v.co).copy() for v in ob.data.vertices],
                    [tuple(p.vertices) for p in ob.data.polygons])
    for ob in meshes:
        if ob.name in ARMPIT_MESHES:
            print(f"  겨드랑이 {ob.name}: {fix_armpits(ob, arm)} 정점")
        if ob.name in FOOT_MESHES:
            print(f"  신발·발 좌우 {ob.name}: {fix_leg_sides(ob, True)} 정점")
        if ob.name in LEG_MESHES:
            print(f"  다리 좌우 {ob.name}: {fix_leg_sides(ob, False)} 정점")
        if ob.name in LIFT_OFF:
            print(f"  몸에서 띄움 {ob.name}: {lift_off_body(ob, *LIFT_OFF[ob.name])} 정점")
        if ob.name in SNAP:
            print(f"  몸 표면에 맞춤 {ob.name}: {snap_to_body(ob, *SNAP[ob.name])} 정점")
        if ob.name in WELD:
            print(f"  이음새 합침 {ob.name}: {weld_smooth(ob, *WELD[ob.name])} 정점")
        if ob.name in SKIN_BAND:
            print(f"  맨살 색 띠 {ob.name}: {paint_skin_band(ob, *SKIN_BAND[ob.name])} 픽셀")
        if ob.name in CLAMP_TOP:
            print(f"  윗선 평평하게 {ob.name}: {clamp_top(ob, CLAMP_TOP[ob.name])} 정점")
        if ob.name in FLAT_BAND:
            print(f"  윗단 다시 칠함 {ob.name}: {paint_flat_band(ob, *FLAT_BAND[ob.name])} 픽셀")
        if ob.name in HEM_LINE:
            print(f"  치마 밑단선 다시 칠함 {ob.name}: {paint_hem_line(ob, *HEM_LINE[ob.name])} 픽셀")
        if ob.name in PUSH_INNER:
            print(f"  겹친 안쪽 면 {ob.name}: {push_inner_layer(ob, *PUSH_INNER[ob.name])} 정점")
    # 다른 메시를 다 손본 뒤: 겹친 옷 끝을 그 위 옷 안으로
    for ob in meshes:
        if ob.name in SINK:
            o, zmax, depth = SINK[ob.name]
            print(f"  {o} 안으로 넣음 {ob.name}: {sink_under(ob, bpy.data.objects[o], zmax, depth)} 정점")
    before = after = 0
    for ob in meshes:
        before += tris(ob.data)
        if do_decimate:
            decimate(ob)
        _drop_keep_group(ob)
        after += tris(ob.data)
    print(f"  삼각형 {before} -> {after}")
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_skins=True, export_morph=True,
            export_animations=False, export_yup=True, export_apply=False,
            export_all_influences=True)   # 원본은 정점당 뼈 4개 넘게 씀


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    src_dir, out_dir = args[0], args[1]
    do_dec = "--no-decimate" not in args
    os.makedirs(out_dir, exist_ok=True)
    for f in FILES:
        print("==", f)
        run(os.path.join(src_dir, f), os.path.join(out_dir, f), do_dec)
