"""공통 팔 붙이기: 공통 몸(base_body_rigged.glb)의 맨팔·손(손가락 뼈 포함)을 복장 모델에 옮겨 붙인다.

사용: python share_arms.py <공통 몸 rigged.glb> <복장 모델.glb(머리 공통까지 끝난 것)> <저장.glb>

- 팔은 뼈 사슬(윗팔→아랫팔→손) 위치 u 로 잰다: 윗팔 0~1, 아랫팔 1~2, 손 2~3
- 복장 소매 끝(피부가 아닌 색이 끝나는 u) 바로 안쪽에서 복장 팔을 자르고, 그 아래는 공통 팔을 쓴다
  (소매가 없는 나시는 어깨 아래에서 자름). 공통 팔 윗부분은 소매 속으로 조금 겹쳐 들어가 이음매를 가림
- 공통 팔은 뼈마다 쉬는 자세 차이만큼 옮겨(팔 벌린 각도·길이 차이) 복장 팔 자리에 놓고,
  이음매 근처는 복장 팔 굵기에 맞춰 단면을 늘이거나 줄인다
- 손가락 뼈는 공통 몸 것을 손 뼈 기준으로 옮겨 복장 뼈대에 넣는다(없으면 새로 만듦) → 모든 복장이 같은 손가락 리깅
"""
import sys

import bpy  # noqa: I001
import bmesh
import numpy as np
from mathutils import Matrix, Vector

BASE_SRC, OUTFIT_SRC, OUT = sys.argv[-3:]
OVERLAP = 0.35      # 공통 팔이 자른 곳보다 위로 겹쳐 들어가는 길이 (u 단위, 윗팔 길이의 비율)
BLEND = 0.5         # 이음매 굵기 맞춤이 원래 굵기로 돌아오는 길이 (u)
SKIN_BR, SKIN_RB = 0.78, 0.03
MAX_TRIS = 19800
SIDES = ("L", "R")
CHAIN = ("UpperArm", "LowerArm", "Hand")
FINGERS = ("Thumb", "Index", "Middle", "Ring", "Little")


def load(path, tag):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type == "MESH" and o.name.startswith("Icosphere"):
            bpy.data.objects.remove(o)
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    body = next(o for o in new if o.type == "MESH" and o.name.startswith("Body"))
    lids = next((o for o in new if o.type == "MESH" and o.name.startswith("Eyelids")), None)
    arm.name, body.name = f"{tag}_Armature", f"{tag}_Body"
    if lids:
        lids.name = f"{tag}_Eyelids"
    return arm, body, lids


def wverts(ob):
    M = ob.matrix_world
    return np.array([tuple(M @ v.co) for v in ob.data.vertices])


def vcolors(ob):
    me = ob.data
    col = np.zeros((len(me.vertices), 3))
    cnt = np.zeros(len(me.vertices))
    cache = {}
    uv = me.uv_layers[0].data
    for p in me.polygons:
        mat = me.materials[p.material_index]
        if mat.name not in cache:
            img = next(n.image for n in mat.node_tree.nodes if n.type == "TEX_IMAGE")
            W, H = img.size
            cache[mat.name] = (np.array(img.pixels[:], np.float32).reshape(H, W, 4)[:, :, :3], W, H)
        px, W, H = cache[mat.name]
        for li in p.loop_indices:
            u, v = uv[li].uv
            col[me.loops[li].vertex_index] += px[min(H - 1, max(0, int(v * H))), min(W - 1, max(0, int(u * W)))]
            cnt[me.loops[li].vertex_index] += 1
    return np.clip(col / np.maximum(cnt, 1)[:, None], 0, 1) ** (1 / 2.2)


def chain_pts(arm, side):
    b = arm.data.bones
    M = arm.matrix_world
    pts = [M @ b[f"J_Bip_{side}_{n}"].head_local for n in CHAIN]
    hand = b[f"J_Bip_{side}_Hand"]
    mid = b.get(f"J_Bip_{side}_Middle1")
    tip = (M @ mid.head_local) if mid else (M @ hand.tail_local)
    pts.append(pts[2] + (tip - pts[2]) * 2.0)    # 손끝 쯤
    return np.array([tuple(p) for p in pts])


def chain_u(P, C):
    """점마다 팔 사슬 위치 u(0~3)와 사슬까지 거리, 가장 가까운 축 위 점"""
    best_d = np.full(len(P), 1e9)
    U = np.zeros(len(P))
    A = np.zeros_like(P)
    for k in range(3):
        a, b = C[k], C[k + 1]
        ab = b - a
        t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
        q = a + t[:, None] * ab
        d = np.linalg.norm(P - q, axis=1)
        m = d < best_d
        best_d[m], U[m], A[m] = d[m], k + t[m], q[m]
    return U, best_d, A


def arm_mask(ob, side):
    """정점이 이 쪽 팔(윗팔·아랫팔·손·손가락) 뼈에 주로 붙어 있나"""
    names = {g.index: g.name for g in ob.vertex_groups}
    w = np.zeros(len(ob.data.vertices))
    tot = np.zeros(len(ob.data.vertices))
    for v in ob.data.vertices:
        for g in v.groups:
            n = names[g.group]
            tot[v.index] += g.weight
            if f"_{side}_" in n and any(k in n for k in CHAIN + FINGERS):
                w[v.index] += g.weight
    return w / np.maximum(tot, 1e-6)


def bone_T(b_arm, o_arm, name):
    bb = b_arm.data.bones[name]
    bo = o_arm.data.bones[name]
    Mb = b_arm.matrix_world @ bb.matrix_local
    Mo = o_arm.matrix_world @ bo.matrix_local
    s = bo.length / max(bb.length, 1e-6)
    if "Hand" in name:
        s = 1.0   # 손 뼈 길이는 glTF 에 끝점이 없어 가져올 때마다 달라짐(손가락 뼈 없는 모델) → 손 크기는 그대로
    return Mo @ Matrix.Diagonal((1.0, s, 1.0, 1.0)) @ Mb.inverted()


def paint_dark_bits(ob, arm, col):
    """목·어깨에 남은 머리카락 조각(어두운 색)을 피부색으로 칠함 — 공통 머리 아래로 검게 튀어 보임.
    복장 자기 재질(0번) 면만, 목 아래 15cm ~ 목 위 높이만"""
    from PIL import Image, ImageDraw
    me = ob.data
    V = wverts(ob)
    neck = (arm.matrix_world @ arm.data.bones["J_Bip_C_Neck"].head_local).z
    br = col.mean(1)
    rb = col[:, 0] - col[:, 2]
    skin = (br > SKIN_BR) & (rb >= SKIN_RB)
    zone = (V[:, 2] > neck - 0.15) & (V[:, 2] < neck + 0.06)
    dark = zone & (br < 0.5)
    mat = me.materials[0]
    node = next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE")
    img = node.image
    W, H = img.size
    px = np.array(img.pixels[:], np.float32).reshape(H, W, 4)
    ref = np.median((col[skin & zone]) ** 2.2, axis=0)
    mask = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mask)
    uv = me.uv_layers[0].data
    n = 0
    for p in me.polygons:
        if p.material_index == 0 and any(dark[i] for i in p.vertices):
            d.polygon([(uv[l].uv.x * W, uv[l].uv.y * H) for l in p.loop_indices], fill=255)
            n += 1
    m = np.asarray(mask) > 0
    # 조금 넓혀 칠함 (가장자리 번짐 방지)
    for _ in range(3):
        m = m | np.roll(m, 1, 0) | np.roll(m, -1, 0) | np.roll(m, 1, 1) | np.roll(m, -1, 1)
    px[m, :3] = ref
    img.pixels[:] = px.ravel()
    img.pack()
    print(f"[share_arms] 목·어깨 어두운 조각 {n}면 피부색으로")


def fix_black_faces(ob, max_island=40):
    """텍스처의 빈(검은) 곳을 가리키는 면 = 몸 곳곳에 튀는 검은 조각 → 주변 면 색으로 그 UV 자리를 칠함"""
    from PIL import Image, ImageDraw
    me = ob.data
    uv = me.uv_layers[0].data
    imgs = {}
    for mi, mat in enumerate(me.materials):
        img = next(n.image for n in mat.node_tree.nodes if n.type == "TEX_IMAGE")
        W, H = img.size
        imgs[mi] = [img, np.array(img.pixels[:], np.float32).reshape(H, W, 4), W, H, Image.new("L", (W, H), 0), {}]
    fc = np.zeros((len(me.polygons), 3))
    for p in me.polygons:
        _img, px, W, H, *_ = imgs[p.material_index]
        c = np.mean([px[min(H - 1, max(0, int(uv[l].uv.y * H))), min(W - 1, max(0, int(uv[l].uv.x * W))), :3] for l in p.loop_indices]
                    + [px[min(H - 1, max(0, int(np.mean([uv[l].uv.y for l in p.loop_indices]) * H))),
                          min(W - 1, max(0, int(np.mean([uv[l].uv.x for l in p.loop_indices]) * W))), :3]], axis=0)
        fc[p.index] = c
    br = (np.clip(fc, 0, 1) ** (1 / 2.2)).mean(1)
    black = br < 0.07
    adj = [[] for _ in me.polygons]
    em = {}
    for p in me.polygons:
        for k in p.edge_keys:
            em.setdefault(k, []).append(p.index)
    for fs in em.values():
        for a in fs:
            adj[a] += [b for b in fs if b != a]
    # 검은 면 덩어리 (작은 것만)
    lab = -np.ones(len(br), int)
    k = 0
    for i in np.where(black)[0]:
        if lab[i] >= 0:
            continue
        lab[i] = k
        st = [i]
        while st:
            x = st.pop()
            for o in adj[x]:
                if black[o] and lab[o] < 0:
                    lab[o] = k
                    st.append(o)
        k += 1
    n = 0
    for kk in range(k):
        fs = np.where(lab == kk)[0]
        if len(fs) > max_island:
            continue
        nbc = [fc[o] for f in fs for o in adj[f] if not black[o]]
        if not nbc:
            continue
        c = np.mean(nbc, axis=0)
        for f in fs:
            p = me.polygons[f]
            ent = imgs[p.material_index]
            W, H = ent[2], ent[3]
            m = Image.new("L", (W, H), 0)
            ImageDraw.Draw(m).polygon([(uv[l].uv.x * W, uv[l].uv.y * H) for l in p.loop_indices], fill=255, outline=255)
            mm = np.asarray(m) > 0
            for _ in range(2):
                mm = mm | np.roll(mm, 1, 0) | np.roll(mm, -1, 0) | np.roll(mm, 1, 1) | np.roll(mm, -1, 1)
            ent[1][mm, :3] = c
            n += 1
    for ent in imgs.values():
        ent[0].pixels[:] = ent[1].ravel()
        ent[0].pack()
    print(f"[share_arms] 검은 조각 면 {n}개를 주변 색으로")


def fix_normals(ob):
    """감김 방향이 뒤집힌 면(정점 법선과 반대쪽을 보는 면)만 뒤집음 — 이런 면은 뒷면으로 버려져 구멍이 나고
    외곽선 껍데기가 그 자리를 검게 덮음 (걸을 때 다리·신발에 튀는 검은 조각)"""
    me = ob.data
    cn = np.zeros(len(me.loops) * 3)
    me.corner_normals.foreach_get("vector", cn)
    cn = cn.reshape(-1, 3)
    bad = []
    for p in me.polygons:
        avg = cn[list(p.loop_indices)].sum(0)
        if np.dot(avg, np.array(p.normal)) < 0:
            bad.append(p.index)
    if bad:
        # 코너 법선은 유지한 채 감김만 뒤집기: 사용자 법선을 저장했다가 다시 넣음
        cust = cn.copy()
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.faces.ensure_lookup_table()
        bmesh.ops.reverse_faces(bm, faces=[bm.faces[i] for i in bad], flip_multires=False)
        bm.to_mesh(me)
        bm.free()
        # reverse 후 루프 순서가 바뀌므로 정점별 평균 법선으로 다시 지정
        vn = np.zeros((len(me.vertices), 3))
        for l, n in zip(me.loops, cust):
            vn[l.vertex_index] += n
        vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-9)
        me.normals_split_custom_set_from_vertices([tuple(v) for v in vn])
    print(f"[share_arms] 뒤집힌 면 {len(bad)}개 바로잡음")


def match_skin(ob, base_c, ref_c):
    """공통 팔 텍스처 색을 복장 모델 피부색에 맞춤(채널별 배율, 선형 공간) — 팔만 하얗게 뜨지 않게"""
    gain = np.clip((np.asarray(ref_c) ** 2.2) / np.maximum(np.asarray(base_c) ** 2.2, 1e-3), 0.6, 1.4)
    mat = ob.data.materials[0]
    node = next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE")
    img = node.image.copy()
    node.image = img
    W, H = img.size
    px = np.array(img.pixels[:], np.float32).reshape(H, W, 4)
    px[:, :, :3] = np.clip(px[:, :, :3] * gain, 0, 1)
    img.pixels[:] = px.ravel()
    img.pack()
    print(f"[share_arms] 팔 피부색 맞춤: 공통 {np.round(base_c, 3)} → 복장 {np.round(ref_c, 3)} (배율 {np.round(gain, 3)})")


def hide_under_arm(o_body, b_body):
    """공통 팔 표면 안쪽이나 깊숙이(1.5mm 이상) 들어간 복장 쪽 피부 면 삭제.
    복장 모델의 원래 팔 뿌리(어깨·겨드랑이) 피부가 공통 팔을 뚫고 삼각형 조각으로 튀어나오던 것."""
    from mathutils.bvhtree import BVHTree
    col = vcolors(o_body)   # 앞 단계에서 정점이 지워져 번호가 바뀌었으므로 다시 잼
    oskin = (col.mean(1) > SKIN_BR) & (col[:, 0] - col[:, 2] >= SKIN_RB)
    bb = bmesh.new()
    bb.from_mesh(b_body.data)
    bb.transform(b_body.matrix_world)
    tree = BVHTree.FromBMesh(bb)
    M = o_body.matrix_world
    bm = bmesh.new()
    bm.from_mesh(o_body.data)
    bm.verts.ensure_lookup_table()

    def under(v):
        p = M @ v.co
        loc, nrm, _, dist = tree.find_nearest(p)
        return loc is not None and dist < 0.015 and (p - loc).dot(nrm) < -0.0015
    flag = [oskin[v.index] and under(v) for v in bm.verts]
    dead = [f for f in bm.faces if all(flag[v.index] for v in f.verts)]
    bmesh.ops.delete(bm, geom=dead, context="FACES_ONLY")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(o_body.data)
    bm.free()
    bb.free()
    print(f"[share_arms] 공통 팔 밑에 깔린 복장 피부 면 {len(dead)}개 삭제")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    b_arm, b_body, b_lids = load(BASE_SRC, "B")
    o_arm, o_body, o_lids = load(OUTFIT_SRC, "O")
    if b_lids:
        bpy.data.objects.remove(b_lids)
    OV = wverts(o_body)
    BV = wverts(b_body)
    ocol = vcolors(o_body)
    obr, orb = ocol.mean(1), ocol[:, 0] - ocol[:, 2]
    oskin = (obr > SKIN_BR) & (orb >= SKIN_RB)
    if "office" not in OUTFIT_SRC:
        paint_dark_bits(o_body, o_arm, ocol)
    # 팔 피부색 맞춤 기준: 복장 모델의 원래 팔(어깨 아래~손목, 몸통 옆) 피부색
    arm_zone = (np.abs(OV[:, 0]) > 0.13) & (OV[:, 2] > 0.8) & (OV[:, 2] < 1.3)
    ref_skin = np.median(ocol[oskin & arm_zone], axis=0) if (oskin & arm_zone).sum() > 20 else np.median(ocol[oskin], axis=0)
    bcol_all = vcolors(b_body)
    bskin = (bcol_all.mean(1) > SKIN_BR) & (bcol_all[:, 0] - bcol_all[:, 2] >= SKIN_RB) & (np.abs(BV[:, 0]) > 0.13)
    bcol_ref = np.median(bcol_all[bskin], axis=0)

    # 1) 손가락 뼈를 공통 몸 것으로 (손 뼈 기준으로 옮김)
    bpy.context.view_layer.objects.active = o_arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = o_arm.data.edit_bones
    Mi = o_arm.matrix_world.inverted()
    for side in SIDES:
        Th = bone_T(b_arm, o_arm, f"J_Bip_{side}_Hand")
        for bb in b_arm.data.bones:
            if f"_{side}_" not in bb.name or not any(f in bb.name for f in FINGERS):
                continue
            e = eb.get(bb.name) or eb.new(bb.name)
            M = Mi @ Th @ b_arm.matrix_world @ bb.matrix_local
            e.head = M @ Vector((0, 0, 0))
            e.tail = M @ Vector((0, bb.length, 0))
            e.align_roll((M.to_3x3() @ Vector((0, 0, 1))))
            par = bb.parent.name if bb.parent else f"J_Bip_{side}_Hand"
            e.parent = eb[par]
    bpy.ops.object.mode_set(mode="OBJECT")

    keep_b = np.zeros(len(BV), bool)
    kill_o = np.zeros(len(OV), bool)
    newpos = BV.copy()
    for side in SIDES:
        Co, Cb = chain_pts(o_arm, side), chain_pts(b_arm, side)
        om, bm_ = arm_mask(o_body, side) > 0.6, arm_mask(b_body, side) > 0.3
        Uo, Do, Ao = chain_u(OV, Co)
        Ub, Db, Ab = chain_u(BV, Cb)
        # 소매 끝: 팔(손 제외)에서 피부가 아닌 색이 있는 가장 먼 u
        # 소매 끝: 팔 둘레 대부분(절반 이상)이 피부가 아닌 마지막 구간 (작은 얼룩은 무시)
        u_sl = 0.0
        for u0 in np.arange(0.05, 1.9, 0.05):
            m = om & (Uo >= u0) & (Uo < u0 + 0.05)
            if m.sum() > 10 and (~oskin[m]).mean() > 0.5:
                u_sl = u0 + 0.05
        u_cut = max(u_sl - 0.05, 0.22)
        print(f"[share_arms] {side}: 소매 끝 u={u_sl:.2f} → 자름 u={u_cut:.2f}")
        kill_o |= om & (Uo > u_cut + 0.03)
        keep_b |= bm_ & (Ub > u_cut - OVERLAP)
        # 공통 팔을 복장 팔 자리로: 뼈마다 변환 (손가락은 손 뼈 변환)
        names = {g.index: g.name for g in b_body.vertex_groups}
        Ts = {}
        for i in np.where(bm_ & (Ub > u_cut - OVERLAP))[0]:
            acc, tot = Vector(), 0.0
            for g in b_body.data.vertices[i].groups:
                n = names[g.group]
                if g.weight <= 0:
                    continue
                key = n if (n in o_arm.data.bones and not any(f in n for f in FINGERS)) else (
                    f"J_Bip_{side}_Hand" if any(f in n for f in FINGERS) else None)
                if key is None:
                    continue
                if key not in Ts:
                    Ts[key] = bone_T(b_arm, o_arm, key)
                acc += (Ts[key] @ Vector(BV[i])) * g.weight
                tot += g.weight
            if tot > 0:
                newpos[i] = np.array(acc / tot)
        # 이음매 굵기 맞춤: 자른 곳 단면의 복장 팔 반지름 / 공통 팔 반지름
        ring_o = om & (np.abs(Uo - u_cut) < 0.06)
        sel = bm_ & (Ub > u_cut - OVERLAP)
        Un, Dn, An = chain_u(newpos, Co)
        ring_b = sel & (np.abs(Un - u_cut) < 0.06)
        r_o = np.median(Do[ring_o]) if ring_o.any() else None
        r_b = np.median(Dn[ring_b]) if ring_b.any() else None
        if r_o and r_b:
            k = r_o / r_b
            print(f"   이음매 반지름 복장 {r_o:.4f} 공통 {r_b:.4f}")
            for i in np.where(sel)[0]:
                t = np.clip((Un[i] - u_cut) / BLEND, 0, 1)
                f = 1 - t * t * (3 - 2 * t)
                kk = (k * 0.97) * f + 1 * (1 - f)       # 소매 속으로 살짝 들어가게
                if Un[i] < u_cut:
                    kk = k * 0.93
                newpos[i] = An[i] + (newpos[i] - An[i]) * kk

    # 2) 복장 팔 지우기
    bm = bmesh.new()
    bm.from_mesh(o_body.data)
    bm.verts.ensure_lookup_table()
    dead = [f for f in bm.faces if all(kill_o[v.index] for v in f.verts)]
    bmesh.ops.delete(bm, geom=dead, context="FACES_ONLY")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(o_body.data)
    bm.free()
    # 3) 공통 팔만 남기고 옮김
    Mb_i = b_body.matrix_world.inverted()
    for v, p in zip(b_body.data.vertices, newpos):
        v.co = Mb_i @ Vector(p)
    if b_body.data.shape_keys:
        b_body.shape_key_clear()
    bm = bmesh.new()
    bm.from_mesh(b_body.data)
    bm.verts.ensure_lookup_table()
    dead = [f for f in bm.faces if not all(keep_b[v.index] for v in f.verts)]
    bmesh.ops.delete(bm, geom=dead, context="FACES_ONLY")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(b_body.data)
    bm.free()
    print(f"[share_arms] 공통 팔 삼각형 {sum(len(p.vertices) - 2 for p in b_body.data.polygons)}")
    hide_under_arm(o_body, b_body)
    for mat in b_body.data.materials:
        mat.name = "Arms"
    match_skin(b_body, bcol_ref, ref_skin)
    # 공통 팔을 복장 몸에 합침 (뼈 이름이 같아 무게 그대로)
    mw = b_body.matrix_world.copy()
    b_body.parent = o_arm
    b_body.matrix_world = mw
    for md in b_body.modifiers:
        if md.type == "ARMATURE":
            md.object = o_arm
    o_uv = o_body.data.uv_layers[0].name
    b_body.data.uv_layers[0].name = o_uv
    bpy.ops.object.select_all(action="DESELECT")
    b_body.select_set(True)
    o_body.select_set(True)
    bpy.context.view_layer.objects.active = o_body
    bpy.ops.object.join()
    tris = sum(len(p.vertices) - 2 for p in o_body.data.polygons) + (
        sum(len(p.vertices) - 2 for p in o_lids.data.polygons) if o_lids else 0)
    if tris > MAX_TRIS:
        md = o_body.modifiers.new("Decimate", "DECIMATE")
        md.ratio = (MAX_TRIS - (tris - sum(len(p.vertices) - 2 for p in o_body.data.polygons))) / \
            sum(len(p.vertices) - 2 for p in o_body.data.polygons) * 0.995
        bpy.ops.object.modifier_move_to_index(modifier="Decimate", index=0)
        bpy.ops.object.modifier_apply(modifier="Decimate")
    fix_black_faces(o_body)
    fix_normals(o_body)
    print(f"[share_arms] 전체 삼각형 {tris} → {sum(len(p.vertices) - 2 for p in o_body.data.polygons)}")
    for o in (o_arm, o_body, o_lids):
        if o:
            o.name = o.name[2:]
    bpy.data.objects.remove(b_arm)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
                              export_skins=True, export_morph=True, export_animations=False,
                              export_materials="EXPORT", export_image_format="JPEG", export_jpeg_quality=92)
    print("[share_arms] 저장:", OUT)


if __name__ == "__main__":
    main()
