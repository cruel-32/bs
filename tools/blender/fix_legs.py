"""복장 모델 다리·발 마무리 (Meshy 에서 두 다리·발이 붙어 있던 자리 손보기).

사용: python fix_legs.py -- <in.glb> <out.glb> <skin|leggings> [LEG_TOP]

1) 발목 아래 정점이 반대쪽 발 뼈에 붙어 있으면(구두 굽·신발 안쪽) 가까운 쪽 발 뼈로 옮긴다.
   걸을 때 굽이 가시처럼 늘어나던 문제.
2) 텍스처: 두 다리가 닿아 있던 안쪽 종아리에 Meshy 가 그린 선·얼룩을 지운다.
   skin     : 맨다리 피부 면에서 주변보다 많이 어두운 픽셀을 피부색으로
   leggings : LEG_TOP(m) 아래 레깅스 면에서 밝은 얼룩을 레깅스색으로, 전체를 LEG_DARK 배 진하게
"""
import sys

import bpy
import numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT, MODE = argv[:3]
LEG_TOP = float(argv[3]) if len(argv) > 3 else 1.0
SHOE_Z = 0.13
LEG_TARGET = 0.17   # 레깅스 원단 목표 밝기 (감마 공간, 작을수록 검음)


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


def fix_feet_weights(ob, arm):
    """발목 아래 정점마다 왼/오른쪽(L/R 발 뼈 가중치 합)을 보고, 이웃 정점 대부분과 다르면 이웃 쪽으로 바꾼다.
    (붙어 있던 두 굽 사이에 섞여 남은 몇 개 정점이 걸을 때 가시처럼 늘어나는 것 방지)"""
    me = ob.data
    M = ob.matrix_world
    names = {g.index: g.name for g in ob.vertex_groups}

    def side(v):
        l = sum(g.weight for g in v.groups if "_L_" in names[g.group])
        r = sum(g.weight for g in v.groups if "_R_" in names[g.group])
        return 0 if l + r < 0.5 else (1 if r > l else -1)

    low = [v.index for v in me.vertices if (M @ v.co).z < 0.25]
    sd = {i: side(me.vertices[i]) for i in low}
    nb = {i: set() for i in low}
    for e in me.edges:
        a_, b_ = e.vertices
        if a_ in nb and b_ in nb:
            nb[a_].add(b_)
            nb[b_].add(a_)
    moved = 0
    for _ in range(3):
        flip = []
        for i in low:
            if sd[i] == 0 or len(nb[i]) < 2:
                continue
            opp = sum(1 for j in nb[i] if sd[j] == -sd[i])
            if opp > len(nb[i]) * 0.6:
                flip.append(i)
        for i in flip:
            v = me.vertices[i]
            far, near = ("R", "L") if sd[i] == 1 else ("L", "R")
            for gi, w in [(g.group, g.weight) for g in v.groups if f"_{far}_" in names[g.group]]:
                ob.vertex_groups[gi].remove([i])
                g2 = ob.vertex_groups.get(names[gi].replace(f"_{far}_", f"_{near}_"))
                if g2:
                    g2.add([i], w, "ADD")
            sd[i] = -sd[i]
            moved += 1
        if not flip:
            break
    print(f"[fix_legs] 이웃과 반대쪽 발에 붙어 있던 정점 {moved}개 옮김")


def drop_foot_crumbs(ob, arm, per_vertex, max_verts=40):
    """두 굽이 붙어 있던 자리에 남은 작은 조각(떠 있는 파편)을 지운다: 발 높이(0.15m 아래)에서
    정점 40개 이하이거나, 300개 이하인데 가까운 발과 반대쪽 발 뼈를 따라 움직이는 조각(걸을 때 굽 뒤에 남는 파편)."""
    import bmesh
    me = ob.data
    M = ob.matrix_world
    names = {g.index: g.name for g in ob.vertex_groups}
    dl_side = {}
    for v in me.vertices:
        l = sum(g.weight for g in v.groups if "_L_" in names[g.group])
        r = sum(g.weight for g in v.groups if "_R_" in names[g.group])
        dl_side[v.index] = r - l
    chain = {}
    for sd in "LR":
        pts = [arm.matrix_world @ arm.data.bones[f"J_Bip_{sd}_{b}"].head_local for b in ("LowerLeg", "Foot", "ToeBase")]
        pts.append(arm.matrix_world @ arm.data.bones[f"J_Bip_{sd}_ToeBase"].tail_local)
        chain[sd] = [(pts[i], pts[i + 1]) for i in range(3)]
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    # UV 이음매로 갈라진 정점은 같은 위치끼리 한 덩어리로
    key = {}
    for v in bm.verts:
        key.setdefault(tuple(round(c * 2000) for c in v.co), []).append(v)
    seen, kill = set(), []
    for v0 in bm.verts:
        if v0.index in seen:
            continue
        comp, st = [], [v0]
        seen.add(v0.index)
        while st:
            v = st.pop()
            comp.append(v)
            nb = [e.other_vert(v) for e in v.link_edges] + key[tuple(round(c * 2000) for c in v.co)]
            for o in nb:
                if o.index not in seen:
                    seen.add(o.index)
                    st.append(o)
        if max((M @ v.co).z for v in comp) >= 0.15 or len(comp) > 300:
            continue
        if len(comp) <= max_verts:
            kill += comp
            continue
        c = sum((M @ v.co for v in comp), Vector()) / len(comp)
        near = min("LR", key=lambda sd: min(seg_dist(c, a, b) for a, b in chain[sd]))
        ws = sum(dl_side[v.index] for v in comp) / len(comp)
        if (near == "R" and ws < -0.5) or (near == "L" and ws > 0.5):
            kill += comp
    # 정점 하나하나: 다른 발 뼈 바로 옆(5cm 안)인데 자기 가중치 쪽 발보다 1.3배 이상 가까우면 파편
    for v in (bm.verts if per_vertex else []):   # 샌들(굽 사이가 떨어진 신발)에서만. 운동화는 구멍이 남
        if (M @ v.co).z >= 0.15 or abs(dl_side[v.index]) < 0.5:
            continue
        own, oth = ("R", "L") if dl_side[v.index] > 0 else ("L", "R")
        p = M @ v.co
        d_own = min(seg_dist(p, a, b) for a, b in chain[own])
        d_oth = min(seg_dist(p, a, b) for a, b in chain[oth])
        if d_oth < 0.05 and d_own > d_oth * 1.3:
            kill.append(v)
    kill = list({v.index: v for v in kill}.values())
    bmesh.ops.delete(bm, geom=kill, context="VERTS")
    bm.to_mesh(me)
    bm.free()
    print(f"[fix_legs] 발 근처 작은 파편 정점 {len(kill)}개 지움")


def tex(mat):
    node = next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE")
    img = node.image
    W, H = img.size
    return img, np.array(img.pixels[:], np.float32).reshape(H, W, 4), W, H


def poly_mask(me, polys, W, H, grow=0):
    from PIL import Image, ImageDraw
    uv = me.uv_layers[0].data
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    for p in polys:
        d.polygon([(uv[l].uv.x * W, uv[l].uv.y * H) for l in p.loop_indices], fill=255, outline=255)
    a = np.asarray(m) > 0
    for _ in range(grow):
        a = a | np.roll(a, 1, 0) | np.roll(a, -1, 0) | np.roll(a, 1, 1) | np.roll(a, -1, 1)
    return a


def is_skin(c):
    return c[0] - c[2] >= 0.03 and c.mean() > 0.5 and c[0] >= c[1]


def paint(ob):
    me = ob.data
    M = ob.matrix_world
    img, px, W, H = tex(me.materials[0])
    s = px[:, :, :3] ** (1 / 2.2)
    uv = me.uv_layers[0].data

    def fcol(p):
        u, v = sum((uv[l].uv for l in p.loop_indices), Vector((0, 0))) / p.loop_total
        return s[min(H - 1, int(v * H)), min(W - 1, int(u * W))]

    fz = [(p, (M @ p.center).z, fcol(p)) for p in me.polygons]
    names = {g.index: g.name for g in ob.vertex_groups}

    def dom(vi):
        gs = me.vertices[vi].groups
        return names[max(gs, key=lambda g: g.weight).group] if len(gs) else ""
    vleg = {}
    for v in me.vertices:
        d = dom(v.index)
        vleg[v.index] = "UpperLeg" in d or "LowerLeg" in d
    legf = {p.index for p in me.polygons if all(vleg[i] for i in p.vertices)}
    # 엉덩이·허리(레깅스 윗부분)도: 다리·엉덩이·척추 뼈가 주인인 LEG_TOP 아래 면
    hipf = {p.index for p in me.polygons if (M @ p.center).z < LEG_TOP and all(
        any(k in dom(i) for k in ("UpperLeg", "LowerLeg", "Hips", "Spine")) for i in p.vertices)}
    L = s.mean(2)
    if MODE == "skin":
        legs = [p for p, z, c in fz if SHOE_Z < z < 0.75 and is_skin(c)]
        other = [p for p, z, c in fz if not (SHOE_Z < z < 0.75 and is_skin(c))]
        m = poly_mask(me, legs, W, H) & ~poly_mask(me, other, W, H)
        med = np.median(s[m], axis=0)
        Lm = np.median(L[m])
        dark = m & (L < Lm * 0.9)                        # 선·얼룩 = 피부보다 많이 어두운 곳
        k = 1.0 + (np.clip(L / Lm, 0.9, 1.1) - 1.0)
        s[dark] = np.clip(med[None, :] * k[dark][:, None], 0, 1)
        print(f"[fix_legs] 다리 피부 어두운 선 픽셀 {int(dark.sum())}개 지움")
    else:
        # 두 다리가 붙어 있던 안쪽에 Meshy 가 살색으로 칠한 면: UV 를 레깅스 원단 한 점으로 모음
        def dark_face(c):
            return c.mean() < 0.4 and c.max() - c.min() < 0.06
        cand = [(p, c) for p, z, c in fz if 0.3 < z < 0.6 and p.index in legf]
        lm = np.median([c.mean() for p, c in cand])
        ref = min(cand, key=lambda pc: abs(pc[1].mean() - lm) + (pc[1].max() - pc[1].min()))[0]
        print(f"[fix_legs] 종아리 면 밝기 중앙값 {lm:.2f}")
        ref_uv = sum((uv[l].uv for l in ref.loop_indices), Vector((0, 0))) / ref.loop_total
        n_fix = 0
        for p, z, c in fz:
            if p.index not in legf or not (0.16 < z < LEG_TOP - 0.12):
                continue
            cs = [s[min(H - 1, int(uv[l].uv.y * H)), min(W - 1, int(uv[l].uv.x * W))] for l in p.loop_indices] + [c]
            if sum(1 for x in cs if x.mean() > lm + 0.2) >= 2:
                for l in p.loop_indices:
                    uv[l].uv = ref_uv
                n_fix += 1
        print(f"[fix_legs] 레깅스 위 밝은 면 {n_fix}개 → 원단색")
        # 원단 어둡게: 면 단위로 칠하면 Meshy UV 섬마다 얼룩이 생겨서 픽셀 색(무채색·원단 밝기 이하)으로 고른다
        sat = s.max(2) - s.min(2)
        fab = (sat < 0.07) & (L < min(lm + 0.15, 0.8)) & poly_mask(me, [p for p in me.polygons if p.index in legf | hipf], W, H, grow=2)
        k = LEG_TARGET / lm
        s[fab] = s[fab] * k
        print(f"[fix_legs] 레깅스 원단 픽셀 {int(fab.sum())}개 x{k:.2f} (밝기 {lm:.2f} → {LEG_TARGET})")
    px[:, :, :3] = s ** 2.2
    img.pixels[:] = px.ravel()
    img.pack()


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    ob = bpy.data.objects["Body"]
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    fix_feet_weights(ob, arm)
    drop_foot_crumbs(ob, arm, MODE == "skin")
    drop_foot_crumbs(ob, arm, False)   # 지운 뒤 남은 작은 조각
    paint(ob)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
                              export_skins=True, export_morph=True, export_animations=False,
                              export_materials="EXPORT", export_image_format="JPEG", export_jpeg_quality=92)
    print("[fix_legs] 저장:", OUT)


if __name__ == "__main__":
    main()
