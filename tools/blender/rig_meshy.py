"""Meshy 로 만든 캐릭터(.glb, 뼈 없음)에 뼈·가중치·눈 깜빡임을 입히고 텍스처를 툰 배경에 맞게 손질해 내보낸다.

- 크기를 키 1.62m 로 맞추고 앞을 Blender +Y(= Godot -Z)로 돌린다.
- 관절 위치는 메시 단면(높이별 중심)에서 자동으로 찾고, 비율이 다른 모델은 아래 상수로 고친다.
- 뼈 이름은 VRoid 와 같은 J_Bip_* → scripts/character/vrm_girl.gd 가 그대로 걷기·달리기를 움직인다.
- 가중치: Blender 자동 가중치(뼈 열 확산). 머리카락·안경처럼 머리에 붙은 부분은 머리 뼈 100%.
- 텍스처: 채도·대비를 툰 배경에 맞게 살짝 올리고 2048 로 줄여 저장.
- 눈 깜빡임: 눈 위치에 피부색 눈꺼풀 조각을 붙이고 셰이프키 Fcl_EYE_Close 로 내린다.

사용:  python tools/blender/rig_meshy.py <meshy.glb> <출력.glb> [미리보기 폴더]
"""
import bpy  # noqa: I001  (bpy 를 먼저 불러야 bmesh·mathutils 가 생김)
import bmesh
from mathutils.kdtree import KDTree
import math
import os
import sys
import tempfile

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from PIL import Image, ImageEnhance, ImageFilter

SRC = sys.argv[1]
OUT = sys.argv[2]
HEIGHT = 1.62
TEX_SIZE = 2048

# 눈 (앞에서 본 x, z: 가운데 기준, 키 1.62 기준 미터) — 모델마다 다르면 고칠 것
EYE_L = (-0.031, 1.455)
EYE_R = (0.033, 1.455)
EYE_W, EYE_H = 0.040, 0.025
# 복장마다 다른 설정 (환경변수): STOCKINGS=0 이면 다리를 스타킹색으로 칠하지 않음(맨다리·레깅스),
# AUTO_EYES=1 이면 눈 위치를 텍스처에서 찾음 (모델마다 얼굴 비율이 조금씩 다름)
USE_STOCKINGS = os.environ.get("STOCKINGS", "1") != "0"
AUTO_EYES = os.environ.get("AUTO_EYES", "0") == "1"
STOCKING_Z = (0.085, 0.87)    # 스타킹 높이 (힐 위 ~ 치마 속). 치마처럼 이미 어두운 곳은 밝기로 걸러 그대로 둠


def smoothstep(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ 불러오기·정리
def load():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    ob = meshes[0]
    # 변환을 메시에 굽고, 크기·방향·바닥 맞추기
    me = ob.data
    me.transform(ob.matrix_world)
    ob.matrix_world.identity()
    ob.parent = None
    for o in list(bpy.data.objects):
        if o != ob:
            bpy.data.objects.remove(o)
    zs = [v.co.z for v in me.vertices]
    z0, z1 = min(zs), max(zs)
    s = HEIGHT / (z1 - z0)
    for v in me.vertices:
        c = v.co
        v.co = Vector((-c.x * s, -c.y * s, (c.z - z0) * s))   # Z축 180° 회전: 앞 -Y → +Y
    # UV 경계에서 갈라진 정점을 다시 이어 붙임 (가중치가 이음새에서 찢어지지 않게)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(me)
    bm.free()
    me.shade_smooth()
    ob.name = me.name = "Body"
    return ob


# ------------------------------------------------------------------ 관절 찾기
def joints(ob):
    V = np.array([tuple(v.co) for v in ob.data.vertices])
    EDGES.clear()
    EDGES.extend(tuple(e.vertices) for e in ob.data.edges)

    def center(zc, cond, dz=0.012):
        m = (np.abs(V[:, 2] - zc) < dz) & cond
        if m.sum() < 3:
            return None
        P = V[m]
        return Vector(((P[:, 0].min() + P[:, 0].max()) / 2, (P[:, 1].min() + P[:, 1].max()) / 2, zc))

    mid = np.abs(V[:, 0]) < 0.09
    J = {}
    for name, z in (("hips", 0.875), ("spine", 0.98), ("chest", 1.10), ("uchest", 1.21), ("neck", 1.34), ("head", 1.405)):
        c = center(z, mid)
        J[name] = Vector((0.0, c.y, z))
    J["head_top"] = Vector((0.0, J["head"].y, V[:, 2].max()))
    # 바닥 근처 정점을 두 발로 나눔 (2-평균, 발목 위치에서 시작) — 두 발이 붙거나 엇갈려 있어도 구분
    low = V[V[:, 2] < 0.04]
    cen = {s: center(0.135, V[:, 0] * side > 0.0, 0.01) for side, s in ((1, "R"), (-1, "L"))}
    cxy = np.array([[cen["L"].x, cen["L"].y], [cen["R"].x, cen["R"].y]])
    for _ in range(10):
        lab = np.argmin(((low[:, None, :2] - cxy[None]) ** 2).sum(-1), axis=1)
        cxy = np.array([low[lab == k, :2].mean(0) for k in (0, 1)])
    feet = {"L": low[lab == 0], "R": low[lab == 1]}
    FEET.clear()
    FEET.update(feet)
    for side, s in ((1, "R"), (-1, "L")):
        sd = V[:, 0] * side > 0.0
        J[s + "upleg"] = Vector((0.072 * side, center(0.80, sd & (np.abs(V[:, 0]) < 0.16)).y, 0.835))
        k = center(0.535, sd)
        J[s + "knee"] = Vector((k.x, k.y + 0.008, 0.535))
        a = center(0.135, sd, 0.01)
        J[s + "ankle"] = Vector((a.x, a.y - 0.005, 0.125))
        foot = feet[s]
        # 발끝 = 발목에서 수평으로 가장 먼 바닥 점 (발이 몸 중심선을 넘어 비스듬히 놓여 있어도 맞게)
        # 단, 앞쪽(+Y)·발목 옆 7cm 안에서만 고름 (두 발이 붙어 있으면 다른 발 쪽을 발끝으로 잡는 일 방지)
        fw = foot[(foot[:, 1] > a.y) & (np.abs(foot[:, 0] - a.x) < 0.07)]
        fw = fw if len(fw) >= 3 else foot
        toe = fw[np.argmax(np.hypot(fw[:, 0] - a.x, fw[:, 1] - a.y))]
        J[s + "toe"] = Vector((toe[0], toe[1] - 0.01, 0.012))
        J[s + "ball"] = J[s + "toe"].lerp(Vector((a.x, a.y, 0.02)), 0.4)
        J[s + "ball"].z = 0.02
        # 팔: 몸통보다 바깥(|x| 큼) 정점의 높이별 중심
        arm = sd & (np.abs(V[:, 0]) > 0.15) & (V[:, 2] > 0.6)
        tip_z = V[arm, 2].min()                       # 손끝
        wz = tip_z + 0.085
        ez = (1.29 + wz) / 2 + 0.01
        e = center(ez, arm, 0.015)
        w = center(wz, arm, 0.012)
        J[s + "uparm"] = Vector((0.135 * side, e.y, 1.292))
        J[s + "elbow"] = Vector((e.x - 0.008 * side, e.y, ez))
        J[s + "wrist"] = Vector((w.x - 0.004 * side, w.y, wz))
        J[s + "hand"] = J[s + "wrist"] + (J[s + "wrist"] - J[s + "elbow"]).normalized() * 0.12
        J[s + "shoulder"] = Vector((0.035 * side, J[s + "uparm"].y, 1.30))
        find_fingers(V, J, s, side)
    return J


FINGERS = ("Thumb", "Index", "Middle", "Ring", "Little")
EDGES = []   # joints() 가 채움: 메시 모서리 (손가락 끝 덩어리 찾기용)


def hand_region(V, w, side, ax):
    """손 정점: 손목 근처에서 메시 모서리를 따라 퍼져 나간 덩어리(허벅지에 닿아 있어도 안 섞이게).
    모서리를 못 쓰면 예전처럼 손목 바깥쪽 정점."""
    old = (V[:, 0] * side > ax + 0.008) & (V[:, 2] < w.z) & (np.linalg.norm(V - np.array(w), axis=1) < 0.13)
    if not EDGES:
        return old
    d = np.linalg.norm(V - np.array(w), axis=1)
    # 손이 허벅지에 닿아 메시가 붙은 경우: 손목 아래 단면에서 x 가 가장 크게 벌어진 틈을 경계로 씀
    sl = (np.abs(V[:, 2] - (w.z - 0.04)) < 0.012) & (V[:, 0] * side > ax - 0.12) & (V[:, 0] * side < ax + 0.08)
    xs = np.sort(V[sl, 0] * side)
    cut = -1.0
    if len(xs) > 4:
        g = np.diff(xs)
        k = int(np.argmax(g))
        if g[k] > 0.008:
            cut = (xs[k] + xs[k + 1]) / 2
    ok = (d < 0.14) & (V[:, 2] < w.z + 0.03) & (V[:, 0] * side > cut)
    seen = set(np.where(ok & (d < 0.025))[0].tolist())
    adj = {}
    for a, b in EDGES:
        if ok[a] and ok[b]:
            adj.setdefault(a, []).append(b)
            adj.setdefault(b, []).append(a)
    stack = list(seen)
    while stack:
        i = stack.pop()
        for j in adj.get(i, ()):
            if j not in seen:
                seen.add(j)
                stack.append(j)
    m = np.zeros(len(V), bool)
    m[list(seen)] = True
    m &= V[:, 2] < w.z
    if m.sum() < 60 or (V[m, 0] * side).min() < ax - 0.06:   # 허벅지까지 이어졌으면 예전 방식
        print("  손 덩어리 찾기 실패 → 예전 방식", int(m.sum()), round(float((V[m, 0] * side).min()), 3) if m.any() else None, len(seen))
        return old
    return m


def find_fingers(V, J, s, side):
    """손가락 5개의 관절 위치를 찾는다. 손(손목 아래 메시 덩어리)에서 엄지 = 앞쪽(+Y)·안쪽 덩어리,
    나머지 정점은 앞뒤(Y) 위치로 4묶음(검지→새끼)으로 나눈다. Meshy 손은 손가락 사이가 붙어 있는 경우가
    많아 묶음 방향(주성분) 대신 묶음의 위쪽 평균(뿌리)과 아래쪽 평균(끝)을 이어 곧은 뼈를 만든다."""
    w = J[s + "wrist"]
    ax = abs(w.x)
    near = hand_region(V, w, side, ax)
    K = w.z - 0.025                                  # 손가락이 갈라지기 시작하는 높이(손 관절)
    P = V[near & (V[:, 2] < K)]
    if len(P) < 30:
        print(f"  손가락을 못 찾아 이 손은 손가락 뼈 없이 둠: {s}")
        J[s + "nofingers"] = Vector()
        return
    axp = np.abs(P[:, 0])
    y_hi = np.percentile(P[:, 1], 95)
    is_th = (P[:, 1] > y_hi - 0.015) & (axp < np.median(axp)) & (P[:, 2] > np.percentile(P[:, 2], 20))
    T, R = P[is_th], P[~is_th]
    # 검지~새끼: Y 1차원 k-평균
    c = np.percentile(R[:, 1], [87, 62, 37, 12])
    for _ in range(20):
        lab = np.argmin(np.abs(R[:, 1][:, None] - c[None]), 1)
        c = np.array([R[lab == k, 1].mean() if (lab == k).any() else c[k] for k in range(4)])
    groups = [T] + [R[lab == k] for k in range(4)]
    for name, C in zip(FINGERS, groups):
        if len(C) < 5:
            print(f"  손가락을 못 찾아 이 손은 손가락 뼈 없이 둠: {s} {name}")
            J[s + "nofingers"] = Vector()
            return
        if name == "Thumb":
            far = C[np.argsort(np.linalg.norm(C - np.array(w), axis=1))[-max(3, len(C) // 6):]]
            tip = Vector(far.mean(0))
            base = Vector(w).lerp(tip, 0.3)          # 엄지는 손목 가까이(손바닥 속)에서 시작
        else:
            zt = C[:, 2].min()
            top = C[C[:, 2] > zt + (K - zt) * 0.6]
            bot = C[C[:, 2] < zt + (K - zt) * 0.2]
            top = top if len(top) else C
            bot = bot if len(bot) else C
            base = Vector((top[:, 0].mean(), top[:, 1].mean(), K + 0.006))
            tip = Vector((bot[:, 0].mean(), bot[:, 1].mean(), zt + 0.004))
        J[f"{s}{name}0"] = base
        J[f"{s}{name}1"] = base.lerp(tip, 0.45)
        J[f"{s}{name}2"] = base.lerp(tip, 0.75)
        J[f"{s}{name}3"] = tip
    print(f"  손가락 {s}: 엄지 정점 {len(T)}, 나머지 {[int((lab == k).sum()) for k in range(4)]}")
    J[s + "fingerK"] = Vector((0, 0, K))


# ------------------------------------------------------------------ 뼈대
def make_armature(J):
    arm_data = bpy.data.armatures.new("Armature")
    arm = bpy.data.objects.new("Armature", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones
    B = {}

    def add(name, h, t, parent=None, connect=False):
        b = eb.new(name)
        b.head, b.tail = h, t
        if parent:
            b.parent = B[parent]
            b.use_connect = connect
        B[name] = b

    add("Root", Vector((0, 0, 0)), Vector((0, 0, 0.1)))
    add("J_Bip_C_Hips", J["hips"], J["spine"], "Root")
    add("J_Bip_C_Spine", J["spine"], J["chest"], "J_Bip_C_Hips", True)
    add("J_Bip_C_Chest", J["chest"], J["uchest"], "J_Bip_C_Spine", True)
    add("J_Bip_C_UpperChest", J["uchest"], J["neck"], "J_Bip_C_Chest", True)
    add("J_Bip_C_Neck", J["neck"], J["head"], "J_Bip_C_UpperChest", True)
    add("J_Bip_C_Head", J["head"], J["head_top"], "J_Bip_C_Neck", True)
    for s in ("R", "L"):
        add(f"J_Bip_{s}_Shoulder", J[s + "shoulder"], J[s + "uparm"], "J_Bip_C_UpperChest")
        add(f"J_Bip_{s}_UpperArm", J[s + "uparm"], J[s + "elbow"], f"J_Bip_{s}_Shoulder", True)
        add(f"J_Bip_{s}_LowerArm", J[s + "elbow"], J[s + "wrist"], f"J_Bip_{s}_UpperArm", True)
        add(f"J_Bip_{s}_Hand", J[s + "wrist"], J[s + "hand"], f"J_Bip_{s}_LowerArm", True)
        for f in ([] if s + "nofingers" in J else FINGERS):
            for i in (1, 2, 3):
                parent = f"J_Bip_{s}_Hand" if i == 1 else f"J_Bip_{s}_{f}{i - 1}"
                add(f"J_Bip_{s}_{f}{i}", J[f"{s}{f}{i - 1}"], J[f"{s}{f}{i}"], parent, i > 1)
        add(f"J_Bip_{s}_UpperLeg", J[s + "upleg"], J[s + "knee"], "J_Bip_C_Hips")
        add(f"J_Bip_{s}_LowerLeg", J[s + "knee"], J[s + "ankle"], f"J_Bip_{s}_UpperLeg", True)
        add(f"J_Bip_{s}_Foot", J[s + "ankle"], J[s + "ball"], f"J_Bip_{s}_LowerLeg", True)
        add(f"J_Bip_{s}_ToeBase", J[s + "ball"], J[s + "toe"], f"J_Bip_{s}_Foot", True)
    bpy.ops.object.mode_set(mode="OBJECT")
    for b in arm_data.bones:
        b.use_deform = b.name != "Root"
    return arm


# ------------------------------------------------------------------ 가중치
def skin(ob, arm, J, hair_mask):
    # 1) Blender 자동 가중치 (뼈 열 확산)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    vg = {g.name: g for g in ob.vertex_groups}
    for n in [b.name for b in arm.data.bones if b.use_deform]:
        if n not in vg:
            vg[n] = ob.vertex_groups.new(name=n)
    head = vg["J_Bip_C_Head"]
    neck = vg["J_Bip_C_Neck"]
    others = [g for g in ob.vertex_groups if g.name not in ("J_Bip_C_Head",)]
    # 2) 머리카락·안경·얼굴: 머리 뼈 100% (자동 가중치는 목·어깨로 새기 쉬움)
    hz = J["head"].z
    for v in ob.data.vertices:
        z = v.co.z
        w = None
        if z > hz + 0.012 or hair_mask[v.index]:
            w = 1.0
        elif z > hz - 0.02:
            w = smoothstep(hz - 0.02, hz + 0.012, z)
        if w is None:
            continue
        for g in others:
            try:
                old = g.weight(v.index)
            except RuntimeError:
                continue
            g.add([v.index], old * (1 - w), "REPLACE")
        head.add([v.index], w, "REPLACE")
    # 3) 정점마다 합 1, 최대 4개
    for v in ob.data.vertices:
        ws = sorted(((g.group, g.weight) for g in v.groups if g.weight > 0.001), key=lambda t: -t[1])
        keep = ws[:4]
        tot = sum(w for _, w in keep)
        for gi, _w in ws[4:]:
            ob.vertex_groups[gi].remove([v.index])
        if tot <= 0:
            # 가중치 없는 정점: 가장 가까운 몸통 뼈
            neck.add([v.index], 0.0, "REPLACE")
            vg["J_Bip_C_Hips" if v.co.z < 1.0 else "J_Bip_C_UpperChest"].add([v.index], 1.0, "REPLACE")
            continue
        for gi, w in keep:
            ob.vertex_groups[gi].add([v.index], w / tot, "REPLACE")


def fix_feet(ob, J, force=None):
    """발목 아래 정점은 가까운 쪽 발의 뼈(종아리·발·발가락)에만 붙인다.
    자동 가중치는 두 발이 가까우면 반대쪽 발이나 몸통 뼈를 섞어, 걸을 때 신발 조각이 늘어나 보임"""
    def seg(p, a, b):
        ab = b - a
        t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
        return (p - (a + ab * t)).length, t

    for v in ob.data.vertices:
        p = v.co
        if p.z > 0.2:
            continue
        best = None
        for s in ("L", "R"):
            chain = [(f"J_Bip_{s}_LowerLeg", J[s + "knee"], J[s + "ankle"]),
                     (f"J_Bip_{s}_Foot", J[s + "ankle"], J[s + "ball"]),
                     (f"J_Bip_{s}_ToeBase", J[s + "ball"], J[s + "toe"])]
            # 굽(뒤꿈치 아래 기둥)은 발 뼈에 속함
            d = min(seg(p, a, b)[0] for _n, a, b in chain + [(None, J[s + "ankle"], Vector((J[s + "ankle"].x, J[s + "ankle"].y - 0.03, 0.0)))])
            if best is None or d < best[0]:
                best = (d, s, chain)
        _d, s, chain = best
        if force is not None and v.index in force and force[v.index] != s:
            s = force[v.index]
            chain = [(f"J_Bip_{s}_LowerLeg", J[s + "knee"], J[s + "ankle"]),
                     (f"J_Bip_{s}_Foot", J[s + "ankle"], J[s + "ball"]),
                     (f"J_Bip_{s}_ToeBase", J[s + "ball"], J[s + "toe"])]
        ws = {}
        for name, a, b in chain:
            d, _t = seg(p, a, b)
            ws[name] = math.exp(-d / 0.02)
        if p.z < J[s + "ankle"].z - 0.02:
            ws[f"J_Bip_{s}_LowerLeg"] = 0.0
        tot = sum(ws.values()) or 1.0
        for gi in [g.group for g in v.groups]:
            ob.vertex_groups[gi].remove([v.index])
        for name, w in ws.items():
            if w / tot > 0.01:
                ob.vertex_groups[name].add([v.index], w / tot, "REPLACE")


def finger_weights(ob, J):
    """손 부분 가중치를 다시 매김: 가장 가까운 손가락 중심선을 고르고, 그 선을 따라
    마디 뼈에 나눠 붙인다. 손바닥 쪽으로 갈수록 손(Hand) 뼈로 부드럽게 넘어감."""
    def proj(p, a, b):
        ab = b - a
        t = (p - a).dot(ab) / ab.length_squared
        q = a + ab * max(0.0, min(1.0, t))
        return (p - q).length, t

    n_set = 0
    for s, side in (("L", -1), ("R", 1)):
        if s + "nofingers" in J:
            continue
        w = J[s + "wrist"]
        hand = f"J_Bip_{s}_Hand"
        for v in ob.data.vertices:
            p = v.co
            if p.x * side < abs(w.x) - 0.005 or p.z > w.z or (p - w).length > 0.13:
                continue
            best = None
            for f in FINGERS:
                pts = [J[f"{s}{f}{i}"] for i in range(4)]
                for i in range(3):
                    d, t = proj(p, pts[i], pts[i + 1])
                    if best is None or d < best[0]:
                        best = (d, f, i, t)
            d, f, i, t = best
            ws = {}
            if i == 0 and t < 0.0:
                # 손가락 뿌리보다 손바닥 쪽: 1.2cm 안에서 손 뼈로 넘어감
                along = -t * (J[f"{s}{f}1"] - J[f"{s}{f}0"]).length
                k = max(0.0, 1.0 - along / 0.012)
                ws[f"J_Bip_{s}_{f}1"] = k
                ws[hand] = 1.0 - k
            else:
                ws[f"J_Bip_{s}_{f}{i + 1}"] = 1.0
                if t < 0.15 and i > 0:                # 마디 근처는 앞 마디와 반반 섞음
                    m = 0.5 + t / 0.3
                    ws[f"J_Bip_{s}_{f}{i + 1}"] = m
                    ws[f"J_Bip_{s}_{f}{i}"] = 1 - m
                elif t < 0.08 and i == 0:
                    ws[hand] = 0.5 - t / 0.16
                    ws[f"J_Bip_{s}_{f}1"] = 1 - ws[hand]
            if ws.get(hand, 0) >= 0.999:
                continue
            for gi in [g.group for g in v.groups]:
                ob.vertex_groups[gi].remove([v.index])
            for n, x in ws.items():
                if x > 0.001:
                    ob.vertex_groups[n].add([v.index], x, "REPLACE")
            n_set += 1
    print("  손가락 가중치:", n_set)


SLIT_Z = 0.15      # 이 높이 위(신발 위)의 다리 틈은 가운데로 모아 닫음


def _loops(edges):
    """가장자리 모서리들을 이어진 고리(꼭짓점 순서 목록)로"""
    adj = {}
    for e in edges:
        a, b = e.verts
        adj.setdefault(a, []).append(b)
        adj.setdefault(b, []).append(a)
    seen, loops = set(), []
    for st in adj:
        if st in seen:
            continue
        loop, prev, cur = [], None, st
        while cur is not None and cur not in seen:
            seen.add(cur)
            loop.append(cur)
            nxt = [n for n in adj[cur] if n is not prev and n not in seen]
            prev, cur = cur, (nxt[0] if nxt else None)
        loops.append(loop)
    return loops


def smooth_seam(bm, seam, rings=3, iters=4):
    """꿰맨 줄 둘레를 고르게: 위치는 이웃 평균으로 다듬고, 뼈 가중치도 이웃과 섞어 굽힐 때 주름·틈이 안 생기게"""
    band = set(seam)
    edge = set(seam)
    for _ in range(rings):
        edge = {o for v in edge for e in v.link_edges for o in e.verts} - band
        band |= edge
    band = [v for v in band if v.co.z > SLIT_Z]
    dl = bm.verts.layers.deform.active
    for _ in range(iters):
        pos, wts = {}, {}
        for v in band:
            nb = [e.other_vert(v) for e in v.link_edges]
            if not nb:
                continue
            avg = sum((u.co for u in nb), Vector()) / len(nb)
            pos[v] = v.co.lerp(avg, 0.5)
            if dl is not None:
                acc = {}
                for u in [v] + nb:
                    for g, w in u[dl].items():
                        acc[g] = acc.get(g, 0.0) + w
                tot = sum(acc.values()) or 1.0
                wts[v] = {g: w / tot for g, w in acc.items() if w / tot > 0.01}
        for v, c in pos.items():
            v.co = c
        for v, d in wts.items():
            dv = v[dl]
            dv.clear()
            for g, w in d.items():
                dv[g] = w
    print(f"  꿰맨 줄 다듬기: 꼭짓점 {len(band)}")


def close_leg_slits(bm, bnd):
    """틈 고리를 가장 높은 점·낮은 점에서 두 줄로 나누고, 각 점을 같은 높이의 맞은편 줄과의 가운데로 옮김"""
    def at_z(chain, z):
        for a, b in zip(chain, chain[1:]):
            lo, hi = sorted((a.co.z, b.co.z))
            if lo <= z <= hi:
                t = 0.0 if hi - lo < 1e-9 else (z - a.co.z) / (b.co.z - a.co.z)
                return a.co.lerp(b.co, t)
        return min(chain, key=lambda v: abs(v.co.z - z)).co.copy()

    moved, weld = 0, {}
    for loop in _loops(bnd):
        zs = [v.co.z for v in loop]
        print(f"    틈 고리 {len(loop)}개 z {min(zs):.3f}~{max(zs):.3f}")
        if len(loop) < 4 or min(zs) < SLIT_Z:
            continue
        n = len(loop)
        top = max(range(n), key=lambda i: loop[i].co.z)
        bot = min(range(n), key=lambda i: loop[i].co.z)
        ring = loop[top:] + loop[:top]
        k = (bot - top) % n
        a, b = ring[:k + 1], ring[k:] + ring[:1]
        if len(a) < 2 or len(b) < 2:
            continue
        tgt = {}
        for chain, other in ((a, b), (b, a)):
            for v in chain:
                tgt[v] = (v.co + at_z(other, v.co.z)) * 0.5
        for v, c in tgt.items():
            v.co = c
        # 가운데로 모은 두 줄을 실제로 꿰맴 (떨어져 있으면 움직일 때 가중치 차이로 가는 틈·가시가 보임)
        keep = set(a)
        tmap = {v: min(a, key=lambda u: (u.co - v.co).length) for v in b if v not in keep}
        weld.update(tmap)
        moved += len(tgt)
    if weld:
        bmesh.ops.weld_verts(bm, targetmap=weld)
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges[:], dist=1e-5)
        smooth_seam(bm, {v for v in weld.values() if v.is_valid})
    print(f"  다리 틈 닫기: 옮긴 꼭짓점 {moved}, 꿰맨 꼭짓점 {len(weld)}")
FEET = {}   # joints() 가 채움: 바닥(밑창) 정점을 왼발/오른발로 나눈 것


def split_legs(ob, J, z_top=0.72):
    """Meshy 모델은 두 다리·신발이 붙어 한 덩어리 → 가까운 다리 뼈 기준으로 면을 왼/오른쪽에 나눠
    가장자리를 떼어 내고(구멍은 다시 막음), 반대쪽 다리 가중치는 같은 쪽 뼈로 옮긴다.
    (면을 지우면 신발에 구멍이 나 안쪽이 검게 보이고, 그대로 두면 걸을 때 늘어난 조각이 생김)"""
    def seg(p, a, b):
        ab = b - a
        t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
        return (p - (a + ab * t)).length

    def closest(p, a, b):
        ab = b - a
        t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
        return a + ab * t

    def side_of(p, n):
        res = {}
        for s in ("L", "R"):
            heel = Vector((J[s + "ankle"].x, J[s + "ankle"].y - 0.03, 0.0))
            pts = [J[s + "upleg"], J[s + "knee"], J[s + "ankle"], J[s + "ball"], J[s + "toe"]]
            segs = [(pts[i], pts[i + 1]) for i in range(4)] + [(J[s + "ankle"], heel)]
            cs = [closest(p, a, b) for a, b in segs]
            c = min(cs, key=lambda q: (p - q).length)
            res[s] = ((p - c).length, c)
        (dl, cl), (dr, cr) = res["L"], res["R"]
        if abs(dl - dr) < 0.025 and p.z < 0.25:
            # 두 발이 맞닿은 곳: 겉면은 자기 발 뼈에서 바깥쪽을 향하므로 법선 방향으로 판정
            sl = n.dot((p - cl).normalized())
            sr = n.dot((p - cr).normalized())
            return "L" if sl >= sr else "R"
        return "L" if dl <= dr else "R"

    me = ob.data
    vside = {v.index: side_of(v.co, v.normal) for v in me.vertices if v.co.z < z_top}
    adj = [[] for _ in me.vertices]
    for e in me.edges:
        a_, b_ = e.vertices
        adj[a_].append(b_)
        adj[b_].append(a_)
    comps = []
    seen = [False] * len(me.vertices)
    for st0 in range(len(me.vertices)):
        if seen[st0]:
            continue
        comp, st = [], [st0]
        seen[st0] = True
        while st:
            x = st.pop()
            comp.append(x)
            for o in adj[x]:
                if not seen[o]:
                    seen[o] = True
                    st.append(o)
        comps.append(comp)
    # 작은 조각(굽 덮개·안창 등)은 가장 가까운 큰 덩어리(다리·신발 몸체)와 같은 쪽으로
    big = [i for c in comps if len(c) > 150 for i in c if i in vside]
    kd = KDTree(len(big))
    for i in big:
        kd.insert(me.vertices[i].co, i)
    kd.balance()
    for comp in comps:
        if len(comp) > 150 or max(me.vertices[i].co.z for i in comp) > 0.25:
            continue
        ss = [vside[kd.find(me.vertices[i].co)[1]] for i in comp]
        win = "L" if ss.count("L") >= ss.count("R") else "R"
        for i in comp:
            vside[i] = win
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    fside = {}
    for f in bm.faces:
        ss = [vside.get(v.index) for v in f.verts]
        if None in ss:
            continue
        fside[f.index] = "L" if ss.count("L") >= ss.count("R") else "R"
    cut = [e for e in bm.edges if len(e.link_faces) == 2
           and len({fside.get(f.index, "-") for f in e.link_faces}) == 2
           and all(f.index in fside for f in e.link_faces)]
    for f in bm.faces:            # 나눈 뒤에도 쪽 정보를 알도록 면 정수 레이어에 기록
        pass
    lay = bm.faces.layers.int.new("leg_side")
    for f in bm.faces:
        f[lay] = {"L": 1, "R": 2}.get(fside.get(f.index), 0)
    res = bmesh.ops.split_edges(bm, edges=cut)
    # 새로 생긴 가장자리 고리를 막아 신발·다리 안쪽이 보이지 않게
    touched = {v for e in res["edges"] for v in e.verts}
    bnd = [e for e in bm.edges if e.is_boundary and all(v in touched for v in e.verts)]
    # 다리(신발 위) 틈: 무릎·종아리 안쪽이 맞붙어 있던 자리라 길쭉함. 그대로 막으면 넓은 마개가 무릎을
    # 굽힐 때 지느러미처럼 튀어나옴 → 틈의 두 가장자리를 가운데 선으로 모아 마개를 납작한 띠로 만든다
    close_leg_slits(bm, bnd)
    bnd = [e for e in bm.edges if e.is_valid and e.is_boundary and all(v in touched for v in e.verts)]
    filled = bmesh.ops.holes_fill(bm, edges=bnd, sides=0)["faces"]
    # 큰 n각형 마개는 삼각형 분할이 꼬여 가시·지느러미처럼 보임 → 가운데 점에서 부채꼴로 나눔
    if filled:
        # 작은 구멍(변 6개 이하)은 막지 않고 한 점으로 모아 닫음 (작은 마개가 걸을 때 별 모양으로 보임)
        small = [f for f in filled if len(f.verts) <= 6]
        for f in small:
            vs = list(f.verts)
            c = sum((v.co for v in vs), Vector()) / len(vs)
            bm.faces.remove(f)
            bmesh.ops.pointmerge(bm, verts=vs, merge_co=c)
        filled = [f for f in filled if f.is_valid]
        # 정강이 안쪽을 따라 길게 갈라진 틈은 부채꼴로 막으면 별 모양 → 귀 자르기(beauty) 삼각분할로 얇은 띠로 막음
        tri = bmesh.ops.triangulate(bm, faces=filled, quad_method="BEAUTY", ngon_method="BEAUTY")
        filled = tri["faces"]
    uv = bm.loops.layers.uv.active
    fset = set(filled)
    for f in filled:
        # 마개 삼각형은 한 꼭짓점의 UV 하나로 칠함 (꼭짓점마다 다른 UV 섬이면 엉뚱한 무늬가 늘어나 보임)
        other = []
        for l in f.loops:
            other = [ol for ol in l.vert.link_loops if ol.face not in fset]
            if other:
                break
        if other:
            # 꼭짓점 UV 는 UV 섬 가장자리(흰 여백)에 걸릴 수 있어 이웃 면의 가운데 UV 를 씀
            nf = other[0].face
            cuv = sum((ll[uv].uv for ll in nf.loops), Vector((0.0, 0.0))) / len(nf.loops)
            for l in f.loops:
                l[uv].uv = cuv
        f.material_index = other[0].face.material_index if other else 0
        nb = [lf for e in f.edges for lf in e.link_faces if lf is not f]
        f[lay] = nb[0][lay] if nb else 0
    # 두 다리 사이 막(web)을 나누고 남은 작은 조각은 어느 다리에도 안 붙어 떠다니며 가시처럼 보임 → 지움
    seen, crumbs = set(), []
    for v in bm.verts:
        if v in seen or not (SLIT_Z < v.co.z < 0.7):
            continue
        comp, st = [], [v]
        while st:
            x = st.pop()
            if x in seen:
                continue
            seen.add(x)
            comp.append(x)
            st.extend(e.other_vert(x) for e in x.link_edges)
        if len(comp) < 60 and all(SLIT_Z < u.co.z < 0.7 for u in comp):
            crumbs += comp
    if crumbs:
        bmesh.ops.delete(bm, geom=crumbs, context="VERTS")
    print(f"  다리 사이 떠 있는 조각 지움: 꼭짓점 {len(crumbs)}")
    bm.normal_update()
    vfinal = {}
    for v in bm.verts:
        ss = [f[lay] for f in v.link_faces if f[lay]]
        if ss:
            vfinal[v.index] = "L" if ss.count(1) >= ss.count(2) else "R"
    bm.faces.layers.int.remove(lay)
    bm.to_mesh(me)
    bm.free()
    names = {g.index: g.name for g in ob.vertex_groups}
    moved = 0
    for v in me.vertices:
        s = vfinal.get(v.index)
        if s is None:
            continue
        o = "R" if s == "L" else "L"
        for gi, w in [(g.group, g.weight) for g in v.groups]:   # 지우는 동안 v.groups 가 바뀌므로 먼저 복사
            n = names.get(gi, "")
            if f"_{o}_" in n and ("Leg" in n or "Foot" in n or "Toe" in n):
                ob.vertex_groups[gi].remove([v.index])
                ob.vertex_groups[n.replace(f"_{o}_", f"_{s}_")].add([v.index], w, "ADD")
                moved += 1
    print(f"  다리 나누기: 떼어 낸 모서리 {len(cut)}, 막은 구멍 {len(filled)}, 옮긴 가중치 {moved}")
    return vfinal


# ------------------------------------------------------------------ 텍스처 손질
def tone_texture(ob):
    """채도·대비를 조금 올려 배경 툰 그림과 어울리게 (Meshy 가 굽힌 조명은 이미 덜어 낸 상태)"""
    mat = ob.data.materials[0]
    img_node = next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE")
    img = img_node.image
    W, H = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)
    rgb = np.clip(px[:, :, :3], 0, 1) ** (1 / 2.2)   # 선형 → sRGB
    pil = Image.fromarray((rgb[::-1] * 255).astype(np.uint8))
    if USE_STOCKINGS:
        pil = darken_stockings(ob, pil)
    pil = paint_lips(ob, pil)
    pil = ImageEnhance.Color(pil).enhance(1.15)
    pil = ImageEnhance.Contrast(pil).enhance(1.08)
    pil = pil.resize((TEX_SIZE, TEX_SIZE), Image.LANCZOS)
    path = os.path.join(tempfile.mkdtemp(prefix="bs_meshy_"), "office_girl_albedo.png")
    pil.save(path)
    new = bpy.data.images.load(path)
    img_node.image = new
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    for name in ("Metallic", "Specular IOR Level"):
        if name in bsdf.inputs:
            bsdf.inputs[name].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = 1.0
    # 노멀·메탈 맵 등은 툰 셰이더에서 안 쓰므로 뺌
    for n in list(mat.node_tree.nodes):
        if n.type == "TEX_IMAGE" and n != img_node:
            mat.node_tree.nodes.remove(n)
    mat.name = "Body"
    return np.asarray(pil)


def paint_lips(ob, pil, color=(205, 45, 60), strength=0.55):
    """입술에 옅은 빨간색. 얼굴 앞면 가운데 세로줄에서 텍스처가 가장 어두운 높이를 입 선으로 보고,
    그 둘레 타원(가로 1.2cm·세로 0.5cm)에 가운데가 진하고 가장자리로 갈수록 옅게 칠한다"""
    me = ob.data
    me.calc_loop_triangles()
    uv = me.uv_layers[0].data
    W, H = pil.size
    px = np.asarray(pil).astype(np.float32)
    # 1) 입 높이 찾기: 코 아래~턱 사이, 얼굴 정중앙 앞면
    cands = []
    for t in me.loop_triangles:
        c = t.center
        if abs(c.x) < 0.008 and 1.388 < c.z < 1.414 and c.y > 0.0:   # 코끝(1.42) 그늘은 빼고
            cands.append(t)
    ymax = max(t.center.y for t in cands)
    rows = []
    for t in cands:
        if t.center.y < ymax - 0.012:
            continue
        u, v = sum((uv[l].uv for l in t.loops), Vector((0, 0))) / 3
        col = px[min(H - 1, int((1 - v) * H)), min(W - 1, int(u * W))]
        rows.append((col.mean(), t.center.z))
    rows.sort()
    zm = float(np.median([z for _l, z in rows[:3]]))
    print(f"  입 높이 {zm:.3f}")
    # 2) 입 둘레 삼각형을 텍스처 위에 칠하기 (픽셀마다 3D 위치로 세기 계산)
    out = px.copy()
    for t in me.loop_triangles:
        P = [me.vertices[i].co for i in t.vertices]
        if max(abs(p.x) for p in P) > 0.03 or max(abs(p.z - zm) for p in P) > 0.02 or min(p.y for p in P) < ymax - 0.03:
            continue
        UV = np.array([[uv[l].uv.x * W, (1 - uv[l].uv.y) * H] for l in t.loops])
        x0, y0 = np.floor(UV.min(0)).astype(int)
        x1, y1 = np.ceil(UV.max(0)).astype(int)
        if x1 - x0 > 200 or y1 - y0 > 200:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        T = np.array([[UV[0, 0] - UV[2, 0], UV[1, 0] - UV[2, 0]], [UV[0, 1] - UV[2, 1], UV[1, 1] - UV[2, 1]]])
        if abs(np.linalg.det(T)) < 1e-9:
            continue
        Ti = np.linalg.inv(T)
        d = np.stack([xs - UV[2, 0], ys - UV[2, 1]], -1) @ Ti.T
        b0, b1 = d[..., 0], d[..., 1]
        b2 = 1 - b0 - b1
        inside = (b0 >= -0.02) & (b1 >= -0.02) & (b2 >= -0.02)
        X = b0 * P[0].x + b1 * P[1].x + b2 * P[2].x
        Z = b0 * P[0].z + b1 * P[1].z + b2 * P[2].z
        dz = Z - zm
        hz = np.where(dz < 0, 0.0055, 0.004)          # 아랫입술이 조금 더 도톰
        r = (X / 0.0125) ** 2 + (dz / hz) ** 2
        w = np.clip(1 - r, 0, 1) ** 0.7 * strength * inside
        ok = (xs >= 0) & (xs < W) & (ys >= 0) & (ys < H) & (w > 0)
        yy, xx = ys[ok], xs[ok]
        a = w[ok][:, None]
        base = out[yy, xx, :3]
        tint = base * (np.array(color) / 255.0) * 1.15  # 곱하기 방식이라 원래 명암은 남음
        out[yy, xx, :3] = np.maximum(base * (1 - a) + tint * a, np.minimum(base, tint) * 0.0 + base * (1 - a) + tint * a)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def darken_stockings(ob, pil):
    """치마 아래~신발 위 다리 면의 텍스처를 비치는 검정 스타킹 색으로 (그림 설정에 맞춤)"""
    me = ob.data
    W, H = pil.size
    mask = Image.new("L", (W, H), 0)
    from PIL import ImageDraw
    d = ImageDraw.Draw(mask)
    uv = me.uv_layers[0].data
    for p in me.polygons:
        c = p.center
        if not (STOCKING_Z[0] < c.z < STOCKING_Z[1]) or abs(c.x) > 0.16:
            continue
        d.polygon([(uv[li].uv[0] * W, (1 - uv[li].uv[1]) * H) for li in p.loop_indices], fill=255)
    mask = mask.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(2))
    a = np.asarray(pil).astype(np.float32) / 255
    lum = a.mean(axis=2, keepdims=True)
    # 밝은 곳(무릎·정강이 하이라이트)은 살색이 조금 비치고, 나머지는 검게
    sheer = np.array([0.20, 0.17, 0.18]) + (a * np.array([0.42, 0.36, 0.36])) * np.clip(lum * 1.2, 0, 1)
    m = np.asarray(mask).astype(np.float32)[..., None] / 255
    m = m * np.clip((lum - 0.22) / 0.15, 0, 1)
    out = a * (1 - m) + sheer * m
    return Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8))


def hair_mask_from_texture(ob, tex):
    """머리카락 정점 찾기: 높이 1.36m 이상에서 어두운 색"""
    me = ob.data
    uv = me.uv_layers[0].data
    H, W = tex.shape[:2]
    mask = np.zeros(len(me.vertices), bool)
    for p in me.polygons:
        for li in p.loop_indices:
            vi = me.loops[li].vertex_index
            if me.vertices[vi].co.z < 1.36:
                continue
            u, v = uv[li].uv
            c = tex[min(H - 1, int((1 - v) * H)), min(W - 1, int(u * W))] / 255.0
            if c.mean() < 0.42:
                mask[vi] = True
    return mask


# ------------------------------------------------------------------ 눈꺼풀 (깜빡임)
def head_island(me):
    """눈꺼풀을 붙일 표면: 얼굴이 속한 연결 덩어리 + 안경(Meshy 는 눈을 안경알에 그려 넣기도 함).
    앞머리·잔머리 조각은 빼서 눈꺼풀이 머리카락 위에 뜨지 않게 한다"""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    lab = -np.ones(len(bm.verts), int)
    k = 0
    for v in bm.verts:
        if lab[v.index] >= 0:
            continue
        lab[v.index] = k
        st = [v]
        while st:
            x = st.pop()
            for e in x.link_edges:
                o = e.other_vert(x)
                if lab[o.index] < 0:
                    lab[o.index] = k
                    st.append(o)
        k += 1
    V = np.array([tuple(v.co) for v in bm.verts])
    bm.free()
    ez = (EYE_L[1] + EYE_R[1]) / 2
    target = np.array([0.0, 0.2, ez - 0.03])
    near = np.where((np.abs(V[:, 0]) < 0.02) & (V[:, 2] < ez - 0.02))[0]
    seed = near[np.argmin(np.linalg.norm(V[near] - target, axis=1))]
    keep = {lab[seed]}
    for i in range(k):
        P = V[lab == i]
        if P[:, 2].min() > ez - 0.04 and P[:, 2].max() < ez + 0.04 and np.ptp(P[:, 0]) > 0.1:
            keep.add(i)   # 안경
    return np.isin(lab, list(keep))


def detect_eyes(ob, tex):
    """눈 위치 찾기: 얼굴 앞면(안경알 포함) 1.40~1.51m, 좌우 1~6cm 에서 텍스처가 가장 어두운 곳(눈동자)"""
    global EYE_L, EYE_R
    me = ob.data
    uv = me.uv_layers[0].data
    H, W = tex.shape[:2]
    pts = []
    for p in me.polygons:
        c = p.center
        if 1.40 < c.z < 1.51 and 0.008 < abs(c.x) < 0.065 and c.y > 0.0:
            pts.append(p)
    ymax = max(p.center.y for p in pts)
    res = {}
    for side in (-1, 1):
        best = []
        for p in pts:
            c = p.center
            if c.x * side <= 0 or c.y < ymax - 0.03:
                continue
            u, v = sum((uv[l].uv for l in p.loop_indices), Vector((0, 0))) / p.loop_total
            col = tex[min(H - 1, int((1 - v) * H)), min(W - 1, int(u * W))][:3].astype(float)
            best.append((col.mean(), c.x, c.z))
        best.sort()
        top = best[:max(4, len(best) // 12)]
        res[side] = (float(np.mean([b[1] for b in top])), float(np.mean([b[2] for b in top])))
    EYE_L, EYE_R = res[-1], res[1]
    print(f"  눈 위치 왼 {EYE_L[0]:.3f},{EYE_L[1]:.3f}  오른 {EYE_R[0]:.3f},{EYE_R[1]:.3f}")


def eyelids(ob, tex):
    """눈 위에 피부색 눈꺼풀 조각: 기본은 눈 위쪽에 접혀 숨고, Fcl_EYE_Close 에서 아래로 덮음"""
    me = ob.data
    # 얼굴 표면만으로 광선 검사 (앞머리·안경은 따로 떨어진 조각이라 빼야 눈꺼풀이 얼굴에 붙음)
    face_isl = head_island(me)
    face_polys = [p for p in me.polygons if face_isl[p.vertices[0]]]
    bvh = BVHTree.FromPolygons([v.co for v in me.vertices], [tuple(p.vertices) for p in face_polys])
    # 피부색: 코·볼 높이 얼굴 면들의 텍스처 색 중앙값 (안경·눈썹 피해서)
    uv = me.uv_layers[0].data
    H, W = tex.shape[:2]
    ez = (EYE_L[1] + EYE_R[1]) / 2
    cols = []
    for p in me.polygons:
        c = p.center
        if abs(c.x) < 0.045 and ez - 0.05 < c.z < ez - 0.025 and c.y > 0.04:
            for li in p.loop_indices:
                u, v = uv[li].uv
                cols.append(tex[min(H - 1, int((1 - v) * H)), min(W - 1, int(u * W))] / 255.0)
    cols = np.array(cols) if cols else np.array([[0.98, 0.86, 0.80]])
    bright = cols[cols.mean(1) > np.median(cols.mean(1))]   # 그늘 빼고 밝은 쪽
    skin = tuple(np.median(bright, axis=0))
    print("  눈꺼풀 피부색", tuple(round(c, 3) for c in skin))
    lid_mat = bpy.data.materials.new("Eyelid")
    lid_mat.use_nodes = True
    bs = lid_mat.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Roughness"].default_value = 1.0
    # 몸과 같은 셰이더(텍스처 캐릭터용)를 타도록 피부색 한 장짜리 텍스처로 칠함
    lid_png = os.path.join(tempfile.mkdtemp(prefix="bs_lid_"), "eyelid_skin.png")
    Image.new("RGB", (4, 4), tuple(int(c * 255) for c in skin[:3])).save(lid_png)
    tn = lid_mat.node_tree.nodes.new("ShaderNodeTexImage")
    tn.image = bpy.data.images.load(lid_png)
    lid_mat.node_tree.links.new(tn.outputs["Color"], bs.inputs["Base Color"])
    lash_mat = bpy.data.materials.new("Lash")
    lash_mat.use_nodes = True
    lash_mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (0.02, 0.015, 0.02, 1.0)

    verts, faces, mats = [], [], []
    open_pos, close_pos = [], []
    nx, nz = 8, 4

    def proj(x, z, off):
        h, n, _i, _d = bvh.ray_cast(Vector((x, 0.5, z)), Vector((0, -1, 0)))
        if h is None:
            return Vector((x, 0.1, z))
        return h + n * off

    for (cx, cz) in (EYE_L, EYE_R):
        for part, (mat_i, h_open, h_close, off) in (("lid", (0, 0.0, 1.0, 0.0022)), ("lash", (1, 0.0, 0.0, 0.0026))):
            base = len(verts)
            for j in range(nz + 1):
                for i in range(nx + 1):
                    u = i / nx
                    v = j / nz
                    x = cx + (u - 0.5) * EYE_W
                    arc = 1 - (2 * u - 1) ** 2                 # 눈꺼풀 곡선
                    top = cz + EYE_H * 0.5 + 0.003 * arc
                    if part == "lid":
                        # 열림: 위 가장자리에 얇게 접힘 / 감김: 위에서 눈 아래 선까지 덮음
                        z_open = top - 0.0008 * v
                        z_close = top - (EYE_H * 1.05 + 0.002 * arc) * v
                    else:
                        # 속눈썹 선: 감긴 눈꺼풀 아래 가장자리를 따라감
                        thick = 0.0028
                        z_open = top + 0.0004             # 뜬 눈에선 납작하게 접혀 안 보임
                        bottom = top - (EYE_H * 1.05 + 0.002 * arc)
                        z_close = bottom + thick * (1 - v) - 0.0005
                    open_pos.append(proj(x, z_open, off))
                    close_pos.append(proj(x, z_close, off))
                    verts.append(open_pos[-1])
            for j in range(nz):
                for i in range(nx):
                    a = base + j * (nx + 1) + i
                    faces.append((a, a + 1, a + nx + 2, a + nx + 1))   # v 가 아래로 커지므로 이 순서가 앞면
                    mats.append(mat_i)
    lm = bpy.data.meshes.new("Eyelids")
    lm.from_pydata([tuple(v) for v in verts], [], faces)
    lm.materials.append(lid_mat)
    lm.materials.append(lash_mat)
    for p, m in zip(lm.polygons, mats):
        p.material_index = m
    lm.shade_smooth()
    lo = bpy.data.objects.new("Eyelids", lm)
    bpy.context.scene.collection.objects.link(lo)
    lo.shape_key_add(name="Basis")
    sk = lo.shape_key_add(name="Fcl_EYE_Close")
    for i, p in enumerate(close_pos):
        sk.data[i].co = p
    return lo


# ------------------------------------------------------------------ 실행
def main():
    ob = load()
    J = joints(ob)
    for k in sorted(J):
        print(f"  {k:10s} {tuple(round(c, 3) for c in J[k])}")
    tex = tone_texture(ob)
    hair = hair_mask_from_texture(ob, tex)
    arm = make_armature(J)
    skin(ob, arm, J, hair)
    sides = split_legs(ob, J)
    fix_feet(ob, J, sides)
    finger_weights(ob, J)
    if AUTO_EYES:
        detect_eyes(ob, tex)
    lids = eyelids(ob, tex)
    lids.parent = arm
    g = lids.vertex_groups.new(name="J_Bip_C_Head")
    g.add(list(range(len(lids.data.vertices))), 1.0, "REPLACE")
    md = lids.modifiers.new("Armature", "ARMATURE")
    md.object = arm
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons) + sum(len(p.vertices) - 2 for p in lids.data.polygons)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
                              export_skins=True, export_morph=True, export_animations=False,
                              export_materials="EXPORT", export_image_format="AUTO")
    print("[rig_meshy] 저장:", OUT, "삼각형:", tris)


if __name__ == "__main__":
    main()
