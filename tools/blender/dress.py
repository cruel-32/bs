"""공통 몸 + 갈아입는 옷: 복장 모델(Meshy 통짜 모델)에서 옷 부분만 떼어 공통 몸에 입힌다.

사용: python dress.py <공통 몸.glb(리깅 끝)> <저장.glb> <이름=복장.glb(리깅 끝)> [<이름=복장.glb> ...]

결과 glb 하나에 뼈대 1개, 몸(Body)·눈꺼풀(Eyelids)·옷(Outfit_<이름>) 메시가 같이 들어 있다.
게임에선 옷 메시 하나만 보이게 하고, 몸에서 그 옷이 덮는 부분은 숨긴다.

1) 옷 고르기: 복장 모델의 정점 색(텍스처)을 얼굴 피부색과 비교해 피부가 아닌 곳 = 옷. 머리(목 위)는 뺀다.
2) 옮기기: 옷 정점마다 복장 뼈대 기준 위치를 공통 몸 뼈대 기준으로 옮긴다 (뼈 길이 비율도 맞춤).
3) 맞추기: 몸 속으로 들어간 곳은 몸 표면 밖 OFFSET 으로 밀어내고, 몸에서 조금 뜬 곳은 몸 쪽으로 반쯤 당긴다
   (몸은 그대로 두고 옷만 변형). 변형량은 이웃끼리 고르게 퍼뜨려 울퉁불퉁하지 않게 한다.
4) 가중치: 가장 가까운 몸 표면의 가중치를 그대로 받음 → 몸과 똑같이 움직임.
5) 조각: 옷마다 상의·하의·스타킹·신발을 따로 물체로 만든다 (Outfit_<옷>__<조각>, 피부는 하나도 안 들어감).
6) 숨김: 몸 정점에서 바깥(법선)으로 쏜 광선이 조각에 바로 닿으면 그 조각을 입을 때 숨김.
   조각마다 비트 하나(extras hide_bit), 몸 정점의 두 번째 UV(u)에 비트들을 정수로 넣음 (조각 24개까지).
7) 공통 몸의 회색 운동복은 가슴 앞·사타구니의 작은 속옷만 남기고 피부색으로 칠함.
8) 굽 높은 신발이 필요하면 옷 메시 사용자 속성(glTF extras) heel_pitch·heel_toe·heel_lift 를 넣으면
   게임이 발목을 세우고 몸을 띄운다 (지금 복장들은 0).
"""
import os
import sys

import bpy  # noqa: I001 (bmesh 보다 먼저)
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

BASE_SRC, OUT = sys.argv[sys.argv.index("--") + 1:][:2] if "--" in sys.argv else sys.argv[1:3]
PAIRS = [a.split("=", 1) for a in (sys.argv[sys.argv.index("--") + 3:] if "--" in sys.argv else sys.argv[3:])]
OFFSET = 0.003          # 옷과 몸 사이 최소 간격 (m)
PULL_MAX = 0.02         # 이보다 가까이 뜬 옷은 몸 쪽으로 당김
PULL = 0.5              # 당기는 비율
MAX_TRIS = 19800        # 몸 + 옷 한 벌 삼각형 한도 (사용자 규칙: 2만 이하)
ERODE = 4               # 텍스처 조각 가장자리에서 버릴 픽셀 수 (2048 기준)
SKIN_BR = 0.82          # 피부: 이보다 밝고
SKIN_RB = 0.03          #       R-B 가 이 이상
SHOE_Z = 0.15           # 이 높이 아래 무채색 = 신발
HIDE_REACH = 0.015      # 몸 → 옷 광선 길이 (이 안에 같은 쪽을 향한 옷 면이 있으면 숨김)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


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
    arm.name = f"{tag}_Armature"
    body.name = f"{tag}_Body"
    if lids:
        lids.name = f"{tag}_Eyelids"
    return arm, body, lids


def world_verts(ob):
    M = ob.matrix_world
    return np.array([tuple(M @ v.co) for v in ob.data.vertices])


def tex_pixels(ob):
    img = next(n.image for n in ob.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    W, H = img.size
    return np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)[:, :, :3], W, H


def vertex_colors(ob):
    px, W, H = tex_pixels(ob)
    me = ob.data
    uv = me.uv_layers[0].data
    col = np.zeros((len(me.vertices), 3))
    cnt = np.zeros(len(me.vertices))
    for l in me.loops:
        u, v = uv[l.index].uv
        col[l.vertex_index] += px[min(H - 1, max(0, int(v * H))), min(W - 1, max(0, int(u * W)))]
        cnt[l.vertex_index] += 1
    col /= np.maximum(cnt, 1)[:, None]
    return np.clip(col, 0, 1) ** (1 / 2.2)


def neighbors(me):
    nb = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        nb[a].append(b)
        nb[b].append(a)
    return nb


def islands(me, mask):
    """mask 정점끼리 이어진 덩어리 번호 (mask 밖은 -1)"""
    nb = neighbors(me)
    lab = -np.ones(len(me.vertices), int)
    k = 0
    for i in np.where(mask)[0]:
        if lab[i] >= 0:
            continue
        lab[i] = k
        st = [i]
        while st:
            x = st.pop()
            for o in nb[x]:
                if mask[o] and lab[o] < 0:
                    lab[o] = k
                    st.append(o)
        k += 1
    return lab


def bone_head_z(arm, name):
    return (arm.matrix_world @ arm.data.bones[name].head_local).z


PIECES = ["top", "bottom", "legwear", "shoes"]   # 상의, 하의(치마·반바지·레깅스), 스타킹, 신발


def segment(arm, body):
    """정점마다 옷 조각 번호(PIECES 순서, 옷이 아니면 -1). 피부는 절대 옷에 넣지 않는다.
    - 피부: 밝고(평균 > SKIN_BR) 붉은 기(R-B > SKIN_RB)가 있는 색
    - 신발: 발 높이(SHOE_Z 아래)의 무채색
    - 스타킹: 다리의 어둡고 붉은 기 있는 색 (비치는 검정 스타킹)
    - 하의: 허리 아래 어두운 무채색 / 상의: 밝은 무채색"""
    me = body.data
    V = world_verts(body)
    col = vertex_colors(body)
    neck_z = bone_head_z(arm, "J_Bip_C_Neck")
    br = col.mean(1)
    rb = col[:, 0] - col[:, 2]
    z = V[:, 2]
    skin = (br > SKIN_BR) & (rb >= SKIN_RB)
    lab = -np.ones(len(V), int)
    cloth = ~skin & (z < neck_z + 0.04)
    cloth &= ~((z > neck_z - 0.1) & (br < 0.5))                    # 목 근처 어두운 것 = 머리카락
    cloth &= ~((z > neck_z - 0.15) & (br < 0.62) & (rb > 0.08))     # 갈색 머리카락
    neutral = rb < 0.035
    lab[cloth & (z < SHOE_Z)] = 3
    lab[cloth & (lab < 0) & ~neutral & (br < 0.8) & (z < 0.95)] = 2
    hips_z = bone_head_z(arm, "J_Bip_C_Hips")
    lab[cloth & (lab < 0) & neutral & (br < 0.75) & (z < hips_z + 0.2)] = 1
    lab[cloth & (lab < 0) & (br >= 0.75) & (z >= SHOE_Z)] = 0
    # 이웃 다수결로 얼룩 정리 (피부는 그대로)
    nb = neighbors(me)
    for _ in range(2):
        new = lab.copy()
        for i in range(len(lab)):
            if skin[i] or not nb[i]:
                continue
            vals, cnt = np.unique(lab[nb[i] + [i]], return_counts=True)
            new[i] = vals[np.argmax(cnt)]
        lab = np.where(skin, -1, new)
    # 조각 안의 작은 구멍(반짝이는 부분이 피부색으로 잡힌 것) 메우기: 같은 조각에 둘러싸인 작은 덩어리
    hole = islands(me, lab < 0)
    for k in range(hole.max() + 1):
        m = hole == k
        if m.sum() > 60:
            continue
        around = {lab[j] for i in np.where(m)[0] for j in nb[i] if lab[j] >= 0}
        if len(around) == 1:
            lab[m] = around.pop()
    # 조각마다 큰 덩어리만 (신발·스타킹은 좌우 2개, 상의·하의는 1개 + 그 절반 이상 크기)
    for pi in range(len(PIECES)):
        isl = islands(me, lab == pi)
        if isl.max() < 0:
            continue
        sizes = np.array([(isl == k).sum() for k in range(isl.max() + 1)])
        order = np.argsort(-sizes)
        n_keep = 2 if PIECES[pi] in ("shoes", "legwear") else 1
        for r, k in enumerate(order):
            if r >= n_keep and sizes[k] < sizes[order[0]] * 0.5:
                lab[isl == k] = -1
    # 작은 조각 버림. 하의는 허리·엉덩이에 걸친 덩어리만 (다리 위 그늘 줄무늬가 하의로 잡히는 것 방지)
    for pi in range(len(PIECES)):
        isl = islands(me, lab == pi)
        for k in range(isl.max() + 1):
            m = isl == k
            if m.sum() < 40 or (pi == 1 and z[m].max() < hips_z - 0.04):
                lab[m] = -1
    print("  조각 정점:", {PIECES[i]: int((lab == i).sum()) for i in range(len(PIECES)) if (lab == i).any()})
    return lab


def pad_texture(ob, px_pad=16, erode=ERODE, valid=None):
    """옷 텍스처의 UV 조각 바깥을 조각 가장자리 색으로 채움 → 밉맵에서 흰 이음선이 안 보이게"""
    from PIL import Image, ImageDraw
    mat = ob.data.materials[0]
    node = next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE")
    img = node.image
    W, H = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)
    mask_img = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mask_img)
    uv = ob.data.uv_layers[0].data
    for p in ob.data.polygons:
        pts = [(uv[l].uv.x * W, uv[l].uv.y * H) for l in p.loop_indices]
        d.polygon(pts, fill=255)
    used = np.asarray(mask_img) > 0          # 행 0 = v 0 (Blender 픽셀 순서와 같음)
    # Meshy 텍스처는 UV 조각 가장자리 몇 픽셀에 옆 색(흰색·피부색)이 번져 있어 다리에 줄무늬가 생김
    # → 가장자리 ERODE 픽셀을 버리고 안쪽 색으로 다시 채움
    core = used.copy()
    for _ in range(erode):
        core = core & np.roll(core, 1, 0) & np.roll(core, -1, 0) & np.roll(core, 1, 1) & np.roll(core, -1, 1)
    if valid is not None:
        core = core & valid                  # 피부·머리카락 색이 구워진 픽셀도 버리고 주변 옷 색으로 채움
    col = px.copy()
    have = core
    for _ in range(px_pad):
        acc = np.zeros_like(col)
        cnt = np.zeros((H, W, 1), np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            sh = np.roll(np.roll(have, dy, 0), dx, 1)
            sc = np.roll(np.roll(col, dy, 0), dx, 1)
            acc += sc * sh[..., None]
            cnt += sh[..., None]
        grow = (~have) & (cnt[..., 0] > 0)
        col[grow] = acc[grow] / cnt[grow]
        have |= grow
    new = bpy.data.images.new(f"{ob.name}_tex", W, H, alpha=False)
    new.pixels[:] = col.ravel()
    new.file_format = "PNG"
    new.pack()
    node.image = new


def extract(body, mask, name):
    """mask 정점으로 된 면만 남긴 새 물체"""
    ob = body.copy()
    ob.data = body.data.copy()
    bpy.context.scene.collection.objects.link(ob)
    ob.name = ob.data.name = name
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    kill = [f for f in bm.faces if not all(mask[v.index] for v in f.verts)]
    bmesh.ops.delete(bm, geom=kill, context="FACES_ONLY")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    # glTF 로 불러오면 UV 이음매마다 정점이 갈라져 있음 → 합쳐야 맞춤·다듬기 때 이음매가 벌어지지 않음
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def bone_maps(o_arm, b_arm):
    """뼈마다 복장 휴식 자세 → 공통 몸 휴식 자세 변환 (뼈 길이 비율로 늘임)"""
    T = {}
    for bo in o_arm.data.bones:
        bb = b_arm.data.bones.get(bo.name)
        if bb is None:
            continue
        Mo = o_arm.matrix_world @ bo.matrix_local
        Mb = b_arm.matrix_world @ bb.matrix_local
        s = bb.length / max(bo.length, 1e-6)
        S = Matrix.Diagonal((1.0, s, 1.0, 1.0))        # 뼈 방향(Y)으로만 늘임
        T[bo.name] = Mb @ S @ Mo.inverted()
    return T


def retarget(gar, T):
    M = gar.matrix_world
    names = {g.index: g.name for g in gar.vertex_groups}
    out = []
    for v in gar.data.vertices:
        p = M @ v.co
        acc = Vector((0, 0, 0))
        tot = 0.0
        for g in v.groups:
            n = names[g.group]
            if n in T and g.weight > 0:
                acc += (T[n] @ p) * g.weight
                tot += g.weight
        out.append(acc / tot if tot > 0 else p)
    return np.array([tuple(p) for p in out])


def fit(P, gar_me, bvh, offset):
    """몸 표면에 맞춤: 들어간 곳은 밀어내고 가까이 뜬 곳은 당김. 변형량은 이웃과 고르게"""
    D = np.zeros_like(P)
    for i, p in enumerate(P):
        hit, n, _f, _d = bvh.find_nearest(Vector(p))
        if hit is None:
            continue
        d = (Vector(p) - hit).dot(n)
        if d < offset:
            want = offset
        elif d < PULL_MAX:
            want = offset + (d - offset) * (1 - PULL)
        else:
            continue
        D[i] = np.array(n) * (want - d)
    nb = neighbors(gar_me)
    for _ in range(4):
        D = np.array([(D[i] * 2 + sum(D[j] for j in nb[i])) / (2 + len(nb[i])) if nb[i] else D[i] for i in range(len(D))])
    P = P + D
    # 고르게 퍼뜨리며 다시 들어간 곳은 마지막으로 한 번 더 밀어냄
    for i, p in enumerate(P):
        hit, n, _f, _d = bvh.find_nearest(Vector(p))
        if hit is None:
            continue
        d = (Vector(p) - hit).dot(n)
        if d < offset * 0.6:
            P[i] = np.array(hit + n * offset)
    return P


def transfer_weights(gar, body):
    for g in list(gar.vertex_groups):
        gar.vertex_groups.remove(g)
    for g in body.vertex_groups:
        gar.vertex_groups.new(name=g.name)
    md = gar.modifiers.new("DT", "DATA_TRANSFER")
    md.object = body
    md.use_vert_data = True
    md.data_types_verts = {"VGROUP_WEIGHTS"}
    md.vert_mapping = "POLYINTERP_NEAREST"
    md.layers_vgroup_select_src = "ALL"
    md.layers_vgroup_select_dst = "NAME"
    bpy.context.view_layer.objects.active = gar
    bpy.ops.object.modifier_move_to_index(modifier="DT", index=0)
    bpy.ops.object.modifier_apply(modifier="DT")


def tri_count(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def raster_uv(me, V, W, H, tri_ok=None):
    """UV 공간에서 삼각형을 칠해 픽셀마다 3D 위치를 구함 → (픽셀 번호 y*W+x, 위치)"""
    uv = np.zeros(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) * (W, H) - 0.5
    me.calc_loop_triangles()
    pix, pos = [], []
    for t in me.loop_triangles:
        vs = list(t.vertices)
        if tri_ok is not None and not tri_ok(vs):
            continue
        q = uv[list(t.loops)]
        x0, y0 = np.floor(q.min(0)).astype(int)
        x1, y1 = np.ceil(q.max(0)).astype(int)
        xs, ys = np.meshgrid(np.arange(max(0, x0), min(W, x1 + 1)), np.arange(max(0, y0), min(H, y1 + 1)))
        g = np.stack([xs.ravel(), ys.ravel()], 1).astype(float)
        a, b, c = q
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if not len(g) or abs(den) < 1e-12:
            continue
        w0 = ((b[1] - c[1]) * (g[:, 0] - c[0]) + (c[0] - b[0]) * (g[:, 1] - c[1])) / den
        w1 = ((c[1] - a[1]) * (g[:, 0] - c[0]) + (a[0] - c[0]) * (g[:, 1] - c[1])) / den
        w2 = 1 - w0 - w1
        inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        if not inside.any():
            continue
        Wt = np.stack([w0, w1, w2], 1)[inside]
        gi = g[inside].astype(int)
        pix.append(gi[:, 1] * W + gi[:, 0])
        pos.append(Wt @ V[vs])
    pix = np.concatenate(pix)
    pix, first = np.unique(pix, return_index=True)
    return pix, np.concatenate(pos)[first]


def trim_underwear(body, arm):
    """공통 몸의 회색 운동복을 전부 피부색으로 지우고, 작은 속옷을 새로 그림
    - 브라: 어깨끈 없는 가슴 띠 (가슴 높이로 몸통을 한 바퀴)
    - 팬티: 앞뒤 삼각형 + 골반 위 가는 끈"""
    me = body.data
    node = next(n for n in me.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    img = node.image
    W, H = img.size
    px = np.zeros(W * H * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    V = world_verts(body)
    z = V[:, 2]
    col = vertex_colors(body)
    br = col.mean(1)
    rb = col[:, 0] - col[:, 2]
    skin = (br > SKIN_BR) & (rb >= SKIN_RB)
    skin_ref = np.median((col ** 2.2)[skin & (z > 0.3) & (z < 1.3)], axis=0)
    head_z = bone_head_z(arm, "J_Bip_C_Head")
    hm = (np.abs(V[:, 0]) < 0.01) & (np.abs(z - head_z - 0.02) < 0.02)
    cy = np.median(V[(z > 1.1) & (z < 1.25), 1])
    front = 1.0 if (V[hm, 1].max() - cy) > (cy - V[hm, 1].min()) else -1.0
    chest_z = bone_head_z(arm, "J_Bip_C_Chest")
    uchest_z = bone_head_z(arm, "J_Bip_C_UpperChest")
    hips_z = bone_head_z(arm, "J_Bip_C_Hips")
    neck_z = bone_head_z(arm, "J_Bip_C_Neck")
    crotch = z[(np.abs(V[:, 0]) < 0.015) & (z > hips_z - 0.25) & (z < hips_z)].min()
    z0, z1 = crotch - 0.08, neck_z - 0.03
    torso_x = 0.2
    pix, P = raster_uv(me, V, W, H, lambda vs: (z0 < z[vs]).any() and (z[vs] < z1).any() and (np.abs(V[vs, 0]) < torso_x).any())
    pz, ax = P[:, 2], np.abs(P[:, 0])
    fr = (P[:, 1] - cy) * front > 0
    zone = (pz > z0) & (pz < z1) & (ax < torso_x)
    c = np.clip(px[pix, :3], 0, 1) ** (1 / 2.2)
    cbr, crb = c.mean(1), c[:, 0] - c[:, 2]
    not_skin = ~((cbr > SKIN_BR) & (crb >= SKIN_RB))
    paint = zone & not_skin
    px[pix[paint], :3] = skin_ref
    # 브라: 가슴 아래~가슴 위 띠 (앞은 가슴 모양 따라 조금 넓게)
    b_lo, b_hi = chest_z + 0.035, uchest_z + 0.015
    bra = (pz > b_lo) & (pz < b_hi + np.where(fr, 0.01, -0.01)) & (ax < 0.17)
    # 팬티: 앞뒤 삼각형 (위 폭 → 사타구니에서 좁게) + 허리 끈
    top = hips_z - 0.005
    t = np.clip((pz - crotch) / max(1e-3, top - crotch), 0, 1)
    half = np.where(fr, 0.018 + 0.06 * t, 0.025 + 0.075 * t)
    tri = (pz > crotch - 0.02) & (pz < top) & (ax < half)
    string = (pz > top - 0.008) & (pz < top) & (ax < 0.2)
    under_col = np.array([0.80, 0.80, 0.84]) ** 2.2
    px[pix[bra | tri | string], :3] = under_col
    img.pixels.foreach_set(px.ravel())
    img.pack()
    print(f"[dress] 속옷: 운동복 {int(paint.sum())}px 지움, 브라 {int(bra.sum())}px, 팬티 {int((tri | string).sum())}px")


# ── 몸 표면에서 떠낸 옷 (상의·하의·스타킹) ─────────────────────────────
# Meshy 복장 모델은 옷과 피부가 한 껍질이라 옷만 잘라내면 피부·머리카락 조각이 섞이고 구멍이 남음
# → 공통 몸의 면을 그대로 복사해 살짝 띄우고, 그 자리의 복장 색을 구워 넣음 (옷에 피부가 섞일 수 없음)
# 치마·신발처럼 몸에서 멀리 떨어진 옷만 복장 모델의 면을 잘라 씀 (MESH_BOTTOM, 신발)
SHELL_MIN = {"top": 0.0035, "bottom": 0.005, "legwear": 0.0015}   # 몸에서 띄우는 최소 간격
SHELL_MAX = {"top": 0.02, "bottom": 0.02, "legwear": 0.004}       # 복장 표면이 멀어도 이 이상은 안 띄움
SHELL_TEX = 1024
MESH_BOTTOM = set(os.environ.get("MESH_BOTTOM", "office").split(","))   # 치마처럼 다리 사이가 뜬 하의


class OutfitSampler:
    """retarget 된 복장 모델 표면에서 색을 읽음: 몸의 점에서 법선 방향으로 쏜 광선의 첫 표면 (머리카락보다 안쪽)"""

    def __init__(self, o_body, P):
        me = o_body.data
        me.calc_loop_triangles()
        self.tv = np.array([tuple(t.vertices) for t in me.loop_triangles])
        tl = np.array([tuple(t.loops) for t in me.loop_triangles])
        uv = np.zeros(len(me.loops) * 2)
        me.uv_layers[0].data.foreach_get("uv", uv)
        self.tuv = uv.reshape(-1, 2)[tl]
        self.P = P
        self.bvh = BVHTree.FromPolygons([Vector(v) for v in P], [tuple(int(i) for i in t) for t in self.tv])
        self.px, self.W, self.H = tex_pixels(o_body)

    def sample(self, pts, nrm):
        n = len(pts)
        fi = -np.ones(n, int)
        loc = np.zeros((n, 3))
        dist = np.zeros(n)
        for i in range(n):
            p = Vector(pts[i])
            d = Vector(nrm[i])
            hit, _hn, f, t = self.bvh.ray_cast(p - d * 0.008, d, 0.058)
            if hit is None:
                hit, _hn, f, _t = self.bvh.find_nearest(p, 0.05)
                if hit is None:
                    continue
                t = 0.008 + (hit - p).dot(d)
            fi[i] = f
            loc[i] = tuple(hit)
            dist[i] = t - 0.008
        ok = fi >= 0
        f = np.where(ok, fi, 0)
        A, B, C = (self.P[self.tv[f, k]] for k in range(3))
        v0, v1, v2 = B - A, C - A, loc - A
        d00 = (v0 * v0).sum(1); d01 = (v0 * v1).sum(1); d11 = (v1 * v1).sum(1)
        d20 = (v2 * v0).sum(1); d21 = (v2 * v1).sum(1)
        den = np.where(np.abs(d00 * d11 - d01 * d01) < 1e-20, 1e-20, d00 * d11 - d01 * d01)
        wb = (d11 * d20 - d01 * d21) / den
        wc = (d00 * d21 - d01 * d20) / den
        wa = 1 - wb - wc
        uv = self.tuv[f, 0] * wa[:, None] + self.tuv[f, 1] * wb[:, None] + self.tuv[f, 2] * wc[:, None]
        x = np.clip((uv[:, 0] * self.W).astype(int), 0, self.W - 1)
        y = np.clip((uv[:, 1] * self.H).astype(int), 0, self.H - 1)
        return self.px[y, x], dist, ok


def weld_graph(ob, V):
    """UV 이음매에서 갈라진 정점을 위치로 묶은 그룹과 그룹 이웃"""
    keys = {}
    gid = np.array([keys.setdefault(tuple(np.round(v / 1e-5).astype(np.int64)), len(keys)) for v in V])
    gnb = [set() for _ in range(len(keys))]
    for e in ob.data.edges:
        a, b = gid[e.vertices[0]], gid[e.vertices[1]]
        if a != b:
            gnb[a].add(b)
            gnb[b].add(a)
    return gid, [list(s) for s in gnb]


def graph_islands(gnb, mask):
    lab = -np.ones(len(gnb), int)
    k = 0
    for i in np.where(mask)[0]:
        if lab[i] >= 0:
            continue
        lab[i] = k
        st = [i]
        while st:
            x = st.pop()
            for o in gnb[x]:
                if mask[o] and lab[o] < 0:
                    lab[o] = k
                    st.append(o)
        k += 1
    return lab


def shell_labels(b_arm, BV, BN, gid, gnb, smp, mesh_bottom):
    """공통 몸 정점마다 덮는 옷 조각(0 상의, 1 하의, 2 스타킹, -1 없음)과 복장 표면까지 거리"""
    ng = len(gnb)
    rep = np.zeros(ng, int)
    rep[gid] = np.arange(len(gid))
    col, dist, ok = smp.sample(BV[rep], BN[rep])
    col = np.clip(col, 0, 1) ** (1 / 2.2)
    z = BV[rep, 2]
    br = col.mean(1)
    rb = col[:, 0] - col[:, 2]
    hips_z = bone_head_z(b_arm, "J_Bip_C_Hips")
    neck_z = bone_head_z(b_arm, "J_Bip_C_Neck")
    skin = (br > SKIN_BR) & (rb >= SKIN_RB)
    hair = ~skin & (z > hips_z + 0.1) & (rb > 0.08) & (br < 0.7)
    neutral = rb < 0.035
    cloth = ok & ~skin & ~hair & (z >= SHOE_Z) & (z < neck_z + 0.04)
    lab = -np.ones(ng, int)
    lab[cloth & ~neutral & (br < 0.8) & (z < 0.95)] = 2
    lab[cloth & (lab < 0) & neutral & (br < 0.75) & (z < hips_z + 0.2)] = 1
    lab[cloth & (lab < 0) & (z > hips_z + 0.05)] = 0
    lab[cloth & (lab < 0)] = 1
    lab[hair & (z < neck_z + 0.04)] = -2
    # 머리카락에 가린 곳은 이웃 조각으로 채움
    for _ in range(40):
        und = np.where(lab == -2)[0]
        if not len(und):
            break
        new = lab.copy()
        for i in und:
            vals = [lab[j] for j in gnb[i] if lab[j] != -2]
            if vals:
                v, c = np.unique(vals, return_counts=True)
                new[i] = v[np.argmax(c)]
        lab = new
    lab[lab == -2] = -1
    # 이웃 다수결
    for _ in range(5):
        new = lab.copy()
        for i in range(ng):
            v, c = np.unique([lab[j] for j in gnb[i]] + [lab[i]], return_counts=True)
            new[i] = v[np.argmax(c)]
        lab = new
    # 조각에 둘러싸인 작은 빈 곳 메우기
    hole = graph_islands(gnb, lab < 0)
    for k in range(hole.max() + 1):
        m = hole == k
        if m.sum() > 80:
            continue
        around = {lab[j] for i in np.where(m)[0] for j in gnb[i] if lab[j] >= 0}
        if len(around) == 1:
            lab[m] = around.pop()
    if mesh_bottom:
        # 치마는 복장 모델 면으로 따로 씀 → 치마 밑 허벅지는 스타킹이 있으면 스타킹으로 이어줌
        # 허리 위는 상의가 치마 속으로 들어간 것으로
        b1 = lab == 1
        lab[b1] = np.where(z[b1] >= hips_z + 0.05, 0, np.where((lab == 2).any(), 2, -1))
    if ((lab == 2) & (z < SHOE_Z + 0.08)).sum() > 20:
        lab[z < SHOE_Z] = 2          # 스타킹은 발끝까지 (신발 사이로 맨발이 보이지 않게)
    for pi in range(3):
        isl = graph_islands(gnb, lab == pi)
        for k in range(isl.max() + 1):
            m = isl == k
            if m.sum() < 80:
                lab[m] = -1
    print("  몸에서 뜬 조각 정점:", {PIECES[i]: int((lab == i).sum()) for i in range(3) if (lab == i).any()})
    return lab[gid], dist[gid]


def build_shell(b_body, BV, BN, gid, gnb, vlab, vdist, pi, name, smp, hips_z):
    """공통 몸에서 조각 pi 가 덮는 면만 복사해 띄우고 텍스처를 구움"""
    pname = PIECES[pi]
    ob = b_body.copy()
    ob.data = b_body.data.copy()
    bpy.context.scene.collection.objects.link(ob)
    ob.name = ob.data.name = f"Outfit_{name}__{pname}"
    if ob.data.shape_keys:
        ob.shape_key_clear()
    src = ob.data.attributes.new("src", "INT", "POINT")
    src.data.foreach_set("value", np.arange(len(BV), dtype=np.int32))
    m = vlab == pi
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    kill = [f for f in bm.faces if sum(m[v.index] for v in f.verts) < 2]
    bmesh.ops.delete(bm, geom=kill, context="FACES_ONLY")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    me = ob.data
    S = np.zeros(len(me.vertices), np.int32)
    me.attributes["src"].data.foreach_get("value", S)
    me.attributes.remove(me.attributes["src"])
    # 띄우는 거리: 복장 표면까지 거리(최소~최대)를 이웃끼리 고르게
    ng = len(gnb)
    gm = np.zeros(ng, bool)
    gm[gid[S]] = True
    off = np.full(ng, SHELL_MIN[pname])
    gd = np.zeros(ng)
    gd[gid] = vdist
    gl = np.full(ng, -1)
    gl[gid] = vlab
    sel = gm & (gl == pi)
    off[sel] = np.clip(gd[sel], SHELL_MIN[pname], SHELL_MAX[pname])
    for _ in range(6):
        new = off.copy()
        for i in np.where(gm)[0]:
            ns = [j for j in gnb[i] if gm[j]]
            if ns:
                new[i] = 0.5 * off[i] + 0.5 * np.mean(off[ns])
        off = np.maximum(new, SHELL_MIN[pname])
    Mi = ob.matrix_world.inverted()
    for v, s in zip(me.vertices, S):
        v.co = Mi @ Vector(BV[s] + BN[s] * off[gid[s]])
    # 텍스처 굽기: 조각 면을 UV 로 래스터 → 픽셀마다 몸 위치·법선 → 복장 색
    R = SHELL_TEX
    uv = np.zeros(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) * R - 0.5
    me.calc_loop_triangles()
    pix, pos, nrm = [], [], []
    for t in me.loop_triangles:
        q = uv[list(t.loops)]
        vs = S[list(t.vertices)]
        x0, y0 = np.floor(q.min(0)).astype(int)
        x1, y1 = np.ceil(q.max(0)).astype(int)
        xs, ys = np.meshgrid(np.arange(max(0, x0), min(R, x1 + 1)), np.arange(max(0, y0), min(R, y1 + 1)))
        g = np.stack([xs.ravel(), ys.ravel()], 1).astype(float)
        if not len(g):
            continue
        a, b, c = q
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-12:
            continue
        w0 = ((b[1] - c[1]) * (g[:, 0] - c[0]) + (c[0] - b[0]) * (g[:, 1] - c[1])) / den
        w1 = ((c[1] - a[1]) * (g[:, 0] - c[0]) + (a[0] - c[0]) * (g[:, 1] - c[1])) / den
        w2 = 1 - w0 - w1
        inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        if not inside.any():
            continue
        W = np.stack([w0, w1, w2], 1)[inside]
        gi = g[inside].astype(int)
        pix.append(gi[:, 1] * R + gi[:, 0])
        pos.append(W @ BV[vs])
        nn = W @ BN[vs]
        nrm.append(nn / np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9))
    pix = np.concatenate(pix)
    pix, first = np.unique(pix, return_index=True)
    pos = np.concatenate(pos)[first]
    nrm = np.concatenate(nrm)[first]
    col, _d, ok = smp.sample(pos, nrm)
    c = np.clip(col, 0, 1) ** (1 / 2.2)
    br = c.mean(1)
    rb = c[:, 0] - c[:, 2]
    bad = ~ok | ((br > SKIN_BR) & (rb >= SKIN_RB)) | ((pos[:, 2] > hips_z + 0.1) & (rb > 0.08) & (br < 0.7))
    valid = np.zeros(R * R, bool)
    valid[pix[~bad]] = True
    img = np.zeros((R * R, 4), np.float32)
    img[:, 3] = 1
    img[pix, :3] = col
    im = bpy.data.images.new(f"{ob.name}_bake", R, R, alpha=False)
    im.pixels[:] = img.ravel()
    mat = b_body.data.materials[0].copy()
    mat.name = ob.name
    next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE").image = im
    me.materials.clear()
    me.materials.append(mat)
    pad_texture(ob, px_pad=64, erode=1, valid=valid.reshape(R, R))
    return ob


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    b_arm, b_body, b_lids = load(BASE_SRC, "B")
    b_arm.name = "Armature"
    b_body.name = b_body.data.name = "Body"
    if b_lids:
        b_lids.name = "Eyelids"
    BV = world_verts(b_body)
    b_polys = [tuple(p.vertices) for p in b_body.data.polygons]
    bvh = BVHTree.FromPolygons([Vector(v) for v in BV], b_polys)
    b_normals = np.array([tuple((b_body.matrix_world.to_3x3() @ v.normal).normalized()) for v in b_body.data.vertices])
    trim_underwear(b_body, b_arm)
    base_tris = tri_count(b_body) + (tri_count(b_lids) if b_lids else 0)
    gid, gnb = weld_graph(b_body, BV)
    hide = np.zeros(len(BV), np.int64)     # 몸 정점마다 숨길 조각 비트
    bit = 0

    for name, path in PAIRS:
        print(f"[dress] {name}: {path}")
        o_arm, o_body, o_lids = load(path, "O")
        T = bone_maps(o_arm, b_arm)
        mesh_bottom = name in MESH_BOTTOM
        # 상의·하의·스타킹: 몸에서 떠냄
        smp = OutfitSampler(o_body, retarget(o_body, T))
        vlab, vdist = shell_labels(b_arm, BV, b_normals, gid, gnb, smp, mesh_bottom)
        for pi in range(3):
            if not (vlab == pi).any():
                continue
            ob = build_shell(b_body, BV, b_normals, gid, gnb, vlab, vdist, pi, name, smp, bone_head_z(b_arm, "J_Bip_C_Hips"))
            ob["hide_bit"] = bit
            hide[vlab == pi] |= 1 << bit
            print(f"   {ob.name}: 삼각형 {tri_count(ob)}, 숨길 몸 정점 {int((vlab == pi).sum())}, 비트 {bit}")
            bit += 1
        # 신발(+치마): 복장 모델 면을 잘라 씀
        lab = segment(o_arm, o_body)
        keep = [3] + ([1] if mesh_bottom else [])
        lab = np.where(np.isin(lab, keep), lab, -1)
        if not (lab >= 0).any():
            for o in (o_body, o_lids, o_arm):
                if o:
                    bpy.data.objects.remove(o)
            continue
        attr = o_body.data.attributes.new("piece", "INT", "POINT")
        attr.data.foreach_set("value", lab.astype(np.int32))
        gar = extract(o_body, lab >= 0, f"Outfit_{name}")
        P = retarget(gar, T)
        P = fit(P, gar.data, bvh, OFFSET)
        Mi = gar.matrix_world.inverted()
        for v, p in zip(gar.data.vertices, P):
            v.co = Mi @ Vector(p)
        mw = gar.matrix_world.copy()
        gar.parent = b_arm
        gar.matrix_world = mw
        for md in gar.modifiers:
            if md.type == "ARMATURE":
                md.object = b_arm
        transfer_weights(gar, b_body)
        budget = MAX_TRIS - base_tris
        if tri_count(gar) > budget:
            md = gar.modifiers.new("Decimate", "DECIMATE")
            md.ratio = budget / tri_count(gar) * 0.995
            bpy.context.view_layer.objects.active = gar
            bpy.ops.object.modifier_move_to_index(modifier="Decimate", index=0)
            bpy.ops.object.modifier_apply(modifier="Decimate")
        mat = gar.data.materials[0].copy()
        mat.name = f"Outfit_{name}"
        gar.data.materials[0] = mat
        pad_texture(gar)
        print(f"  옷 삼각형 {tri_count(gar)}  (몸 포함 {tri_count(gar) + base_tris})")
        # 조각별 물체로 나누기
        plab = np.zeros(len(gar.data.vertices), np.int32)
        gar.data.attributes["piece"].data.foreach_get("value", plab)
        for pi, pname in enumerate(PIECES):
            if not (plab == pi).any():
                continue
            ob = gar.copy()
            ob.data = gar.data.copy()
            bpy.context.scene.collection.objects.link(ob)
            ob.name = ob.data.name = f"Outfit_{name}__{pname}"
            bm = bmesh.new()
            bm.from_mesh(ob.data)
            kill = [f for f in bm.faces if sum(plab[v.index] == pi for v in f.verts) < 2]
            bmesh.ops.delete(bm, geom=kill, context="FACES_ONLY")
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
            bm.to_mesh(ob.data)
            bm.free()
            ob.data.attributes.remove(ob.data.attributes["piece"])
            ob["hide_bit"] = bit
            # 몸 숨김: 몸 정점에서 바깥(또는 안쪽)으로 쏜 광선이 이 조각에 바로 닿으면
            GV = world_verts(ob)
            gbvh = BVHTree.FromPolygons([Vector(v) for v in GV], [tuple(p.vertices) for p in ob.data.polygons])
            hid = 0
            if pname == "shoes":
                # 발을 감싸는 신발이면 발목 아래 몸은 모두 숨김 (굽 각도 차이로 발이 신발을 뚫고 나오는 것 방지)
                foot = np.where(BV[:, 2] < 0.08)[0]
                near = np.array([(gbvh.find_nearest(Vector(BV[i]), 0.02)[0] is not None) for i in foot])
                if near.mean() > 0.7:
                    m = BV[:, 2] < SHOE_Z - 0.01
                    hide[m] |= 1 << bit
                    hid += int(m.sum())
                print(f"   신발이 발을 덮는 비율 {near.mean():.2f}")
            for i, (p, n) in enumerate(zip(BV, b_normals)):
                hit, hn, _fi, dist = gbvh.ray_cast(Vector(p) - Vector(n) * 0.002, Vector(n), HIDE_REACH)
                covered = hit is not None and hn.dot(Vector(n)) > 0.3
                if not covered:
                    hit2, hn2, _f2, _d2 = gbvh.ray_cast(Vector(p) + Vector(n) * 0.001, -Vector(n), HIDE_REACH)
                    covered = hit2 is not None and hn2.dot(Vector(n)) > 0.3
                if covered:
                    hide[i] |= 1 << bit
                    hid += 1
            print(f"   {ob.name}: 삼각형 {tri_count(ob)}, 숨길 몸 정점 {hid}, 비트 {bit}")
            bit += 1
        bpy.data.objects.remove(gar)
        for o in (o_body, o_lids, o_arm):
            if o:
                bpy.data.objects.remove(o)

    # 숨김 비트를 두 번째 UV 의 u 에 정수로 넣음 (float 로 2^24 까지 정확 → 조각 24개까지)
    assert bit <= 24, "옷 조각이 24개를 넘음"
    uvl = b_body.data.uv_layers.new(name="HIDE")
    me = b_body.data
    for l in me.loops:
        uvl.data[l.index].uv = (float(hide[l.vertex_index]), 0.0)
    me.uv_layers.active_index = 0
    for i, u in enumerate(me.uv_layers):
        u.active_render = i == 0
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
                              export_skins=True, export_morph=True, export_animations=False,
                              export_materials="EXPORT", export_image_format="AUTO", export_extras=True,
                              export_vertex_color="NONE")
    print("[dress] 저장:", OUT)


if __name__ == "__main__":
    main()
