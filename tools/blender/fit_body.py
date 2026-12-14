"""복장 모델의 몸통·다리 체형을 기준 모델(오피스룩)에 맞춤.

사용: python fit_body.py -- <기준.glb> <복장.glb(unify_skeleton 결과)> <out.glb>

뼈대는 unify_skeleton.py 로 이미 같다. 몸통·다리 뼈마다 뼈 축을 따라 잘게 자른 단면에서
방향(각도)별 바깥 반지름을 재고, 복장 단면의 중심·반지름을 기준 단면에 맞게 옮기고 늘인다.
옷은 몸과 같은 면이라 그대로 따라간다. 관절·각도 칸 경계에서 갈라지지 않게 이동량을 이웃끼리 섞는다.
팔(공통 팔로 바뀜)·목 위(공통 머리)·발(신발)은 건드리지 않는다.
"""
import sys

import bpy
import numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
REF, SRC, OUT = argv[:3]

T_BINS = np.arange(0.05, 1.45, 0.015)   # 높이(m)로 자른 단면 (1.5cm 간격)
A_BINS = 24                            # 방향 칸 (15도)
PCT = 85                               # 칸의 바깥 반지름 = 이 백분위
RATIO_CLAMP = (0.75, 1.35)             # 한 번에 늘이고 줄이는 한도
SMOOTH_ITERS = 8
# 정점 소속 뼈 → 맞출 덩어리. 덩어리마다 높이(z)로 잘라 단면을 비교한다
# (뼈별로 나누면 가슴이 한 모델은 Chest, 다른 모델은 UpperChest 에 붙어 있어서 엉뚱한 부위끼리 비교됨)
SEGMENTS = {
    "J_Bip_C_Hips": "torso", "J_Bip_C_Spine": "torso", "J_Bip_C_Chest": "torso", "J_Bip_C_UpperChest": "torso",
    "J_Bip_L_Shoulder": "torso", "J_Bip_R_Shoulder": "torso",
    "J_Bip_L_UpperLeg": "leg_L", "J_Bip_L_LowerLeg": "leg_L",
    "J_Bip_R_UpperLeg": "leg_R", "J_Bip_R_LowerLeg": "leg_R",
}
ANKLE_Z = (0.10, 0.17)   # 이 높이 아래(발목·신발)는 점점 덜 맞춤


def load(path, tag):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        o.name = f"{tag}_{o.name}"
    arm = next(o for o in new if o.type == "ARMATURE")
    body = next(o for o in new if o.type == "MESH" and o.name.endswith("Body"))
    return new, arm, body


def verts(ob):
    n = len(ob.data.vertices)
    co = np.zeros(n * 3)
    ob.data.vertices.foreach_get("co", co)
    M = np.array(ob.matrix_world)
    return (np.c_[co.reshape(-1, 3), np.ones(n)] @ M.T)[:, :3]


def weights(ob):
    """정점 → {구간 이름: 무게} (구간 밖 뼈 무게는 '_other')"""
    names = {g.index: g.name for g in ob.vertex_groups}
    out = []
    for v in ob.data.vertices:
        d = {}
        for g in v.groups:
            k = SEGMENTS.get(names.get(g.group), "_other")
            d[k] = d.get(k, 0.0) + g.weight
        s = sum(d.values()) or 1.0
        out.append({k: w / s for k, w in d.items()})
    return out


def bone_frames(arm):
    """덩어리마다 단면 좌표계: x=X, 축=Z(높이), z=Y"""
    R = np.array([[1.0, 0, 0], [0, 0, 1.0], [0, 1.0, 0]])
    return {seg: (np.zeros(3), R, 1.0) for seg in set(SEGMENTS.values())}


def local(P, frame):
    o, R, L = frame
    q = (P - o) @ R            # 뼈 좌표: x, z 가 단면, y 가 뼈 방향
    return q[:, 0], q[:, 2], q[:, 1]


def profile(P, own, frame):
    """단면 칸마다 (중심 x, 중심 z, 방향별 반지름) — 칸에 점이 모자라면 NaN"""
    x, z, t = local(P[own], frame)
    nt = len(T_BINS) - 1
    ti = np.clip(np.digitize(t, T_BINS) - 1, -1, nt)
    C = np.full((nt, 2), np.nan)
    R = np.full((nt, A_BINS), np.nan)
    for i in range(nt):
        m = ti == i
        if m.sum() < 12:
            continue
        cx, cz = (x[m].min() + x[m].max()) / 2, (z[m].min() + z[m].max()) / 2
        C[i] = cx, cz
        a = ((np.arctan2(z[m] - cz, x[m] - cx) + np.pi) / (2 * np.pi) * A_BINS).astype(int) % A_BINS
        r = np.hypot(x[m] - cx, z[m] - cz)
        for j in range(A_BINS):
            k = a == j
            if k.sum() >= 2:
                R[i, j] = np.percentile(r[k], PCT)
    return C, R


def fill(R):
    """빈 방향 칸은 이웃 방향으로 채움"""
    R = R.copy()
    for i in range(len(R)):
        ok = ~np.isnan(R[i])
        if ok.sum() == 0:
            continue
        idx = np.arange(A_BINS)
        R[i] = np.interp(idx, np.r_[idx[ok] - A_BINS, idx[ok], idx[ok] + A_BINS], np.tile(R[i, ok], 3))
    return R


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rnew, ra, rb = load(REF, "R")
    snew, sa, sb = load(SRC, "S")
    Pr, Ps = verts(rb), verts(sb)
    Wr, Ws = weights(rb), weights(sb)
    F = bone_frames(sa)
    disp = np.zeros_like(Ps)
    for seg, frame in F.items():
        own_r = np.array([w.get(seg, 0) > 0.5 for w in Wr])
        own_s = np.array([w.get(seg, 0) > 0.5 for w in Ws])
        Cr, Rr = profile(Pr, own_r, frame)
        Cs, Rs = profile(Ps, own_s, frame)
        Rr, Rs = fill(Rr), fill(Rs)
        ratio = np.clip(Rr / Rs, *RATIO_CLAMP)
        ratio = np.where(np.isnan(ratio), 1.0, ratio)
        shift = np.where(np.isnan(Cr - Cs), 0.0, Cr - Cs)
        # 방향·단면 이웃끼리 비율을 살짝 섞어 계단 없앰
        for _ in range(2):
            ratio = (ratio + np.roll(ratio, 1, 1) + np.roll(ratio, -1, 1)) / 3
            ratio[1:-1] = (ratio[1:-1] * 2 + ratio[:-2] + ratio[2:]) / 4
        ws = np.array([w.get(seg, 0) for w in Ws])
        m = ws > 0
        x, z, t = local(Ps[m], frame)
        nt = len(T_BINS) - 1
        ti = np.clip(np.digitize(t, T_BINS) - 1, 0, nt - 1)
        cx, cz = Cs[ti, 0], Cs[ti, 1]
        ok = ~np.isnan(cx)
        cx, cz = np.where(ok, cx, 0), np.where(ok, cz, 0)
        a = ((np.arctan2(z - cz, x - cx) + np.pi) / (2 * np.pi) * A_BINS).astype(int) % A_BINS
        rr = np.where(ok, ratio[ti, a], 1.0)
        sh = np.where(ok[:, None], shift[ti], 0.0)
        nx = cx + sh[:, 0] + (x - cx) * rr
        nz = cz + sh[:, 1] + (z - cz) * rr
        o, R, L = frame
        d_local = np.stack([nx - x, np.zeros_like(x), nz - z], 1)
        d = d_local @ R.T
        if seg.startswith("leg"):   # 발목·신발 쪽은 점점 그대로
            d *= np.clip((t - ANKLE_Z[0]) / (ANKLE_Z[1] - ANKLE_Z[0]), 0, 1)[:, None]
        disp[m] += d * ws[m][:, None]
        print(f"[fit_body] {seg}: 정점 {int(m.sum())}, 반지름 비 {np.nanmedian(ratio):.2f} "
              f"(범위 {ratio.min():.2f}~{ratio.max():.2f})")
    # 목·머리 근처(공통 머리 이음)는 점점 덜 맞춤
    neck = (sa.matrix_world @ sa.data.bones["J_Bip_C_Neck"].head_local).z
    disp *= np.clip((neck - Ps[:, 2]) / 0.05, 0, 1)[:, None]

    # UV 이음매로 갈라진 정점 묶기 + 이웃 평균으로 다듬기
    me = sb.data
    _, grp = np.unique(np.round(Ps / 1e-4).astype(np.int64), axis=0, return_inverse=True)
    grp = grp.ravel()
    gcnt = np.bincount(grp).astype(np.float64)[:, None]

    def weld(x):
        acc = np.zeros((len(gcnt), 3))
        np.add.at(acc, grp, x)
        return (acc / gcnt)[grp]
    e = np.zeros(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", e)
    e = e.reshape(-1, 2)
    deg = np.bincount(e.ravel(), minlength=len(Ps)).astype(np.float64)[:, None]
    has = deg[:, 0] > 0
    d = weld(disp)
    for _ in range(SMOOTH_ITERS):
        acc = np.zeros_like(d)
        np.add.at(acc, e[:, 0], d[e[:, 1]])
        np.add.at(acc, e[:, 1], d[e[:, 0]])
        d[has] = 0.5 * d[has] + 0.5 * acc[has] / deg[has]
        d = weld(d)
    Mi = sb.matrix_world.inverted()
    for i, v in enumerate(me.vertices):
        v.co = Mi @ Vector(Ps[i] + d[i])
    if me.shape_keys:
        for kb in me.shape_keys.key_blocks:
            for i, dd in enumerate(kb.data):
                dd.co = dd.co + (Mi.to_3x3() @ Vector(d[i]))
    print(f"[fit_body] 평균 이동 {np.linalg.norm(d, axis=1).mean() * 100:.1f}cm, 최대 {np.linalg.norm(d, axis=1).max() * 100:.1f}cm")

    for o in rnew:
        bpy.data.objects.remove(o, do_unlink=True)
    for o in snew:
        if o.name.startswith("S_"):
            o.name = o.name[2:]
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
                              export_skins=True, export_morph=True, export_animations=False,
                              export_materials="EXPORT", export_image_format="AUTO")
    print("[fit_body] 저장:", OUT)


if __name__ == "__main__":
    main()
