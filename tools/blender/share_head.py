"""공통 머리 씌우기: 기본 캐릭터(오피스룩)의 머리(얼굴·머리카락·안경·눈꺼풀)를 복장 모델에 옮겨 붙인다.

복장마다 Meshy 가 얼굴을 조금씩 다르게(입 위치가 틀어지거나 고개가 기울게) 만들기 때문에,
목 위는 모든 복장이 같은 머리를 쓰게 해서 얼굴이 늘 같게 보이도록 한다.

사용: python share_head.py <머리 줄 모델.glb(리깅 끝난 것)> <복장 모델.glb(리깅 끝난 것)> <저장.glb>

- 목이 가장 가는 높이(CUT)에서 둘 다 자른다. 복장은 그 위를 지우고, 머리 모델은 그 위만 남긴다.
- 머리는 목 단면 중심이 복장의 목 중심에 오게 옮기고, 이음매 근처만 복장 목 굵기에 맞춰 가로로 늘이거나 줄인다
  (위로 4cm 올라가면 원래 크기). 머리 쪽 목 아랫부분은 복장 목 표면에 바짝 붙여 덮어서 틈이 안 보이게 한다.
- 머리 모델의 셔츠 깃 같은 목 높이 조각은 지운다. 폴리곤이 2만을 넘으면 복장 몸 쪽만 살짝 줄인다.
- 복장 원본을 다시 리깅했다면(rig_meshy.py) 이 스크립트를 다시 돌려야 한다.
- 가중치는 뼈 이름(J_Bip_*)이 같으므로 그대로 옮겨진다.
"""
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

NECK, NECK_R = (0.0, 0.0), 0.05   # 복장 목 단면 중심·반지름 (main 에서 채움)
HEAD_SRC, OUTFIT_SRC, OUT = sys.argv[-3:]
CUT = float(__import__("os").environ.get("NECK_CUT", "1.39"))  # 목을 자르는 높이 (m)
KEEP = 0.03         # 복장 목을 자르는 위치 = CUT + KEEP (머리 모델 뒷목은 셔츠 깃이라 복장 목을 높게 남기고 머리 쪽 목이 감쌈)
OUT_TOP = CUT + 0.035   # 복장 목은 적어도 이 높이까지 남김(머리 목이 좁은 방향에서 틈 방지, 밖으로 나온 곳은 안쪽으로 밀어 넣음)
OVERLAP = 0.02      # 복장 목은 머리 쪽 목 끝보다 이만큼 위까지 남김(머리 목 안쪽에 겹침)
CORE_R = 0.95       # 목 심 굵기(복장 목 단면 대비)
NECK_KEEP_R = 1.6   # 겹치는 머리 쪽 목은 목 반지름의 이 배수 안쪽만 남김
SKIN_RB = 0.03     # 빨강-파랑 차이가 이보다 작으면 피부가 아님(흰 셔츠 깃)
SKIN_RB_HEAD = 0.012  # 머리 모델(얼굴이 아주 하얀 텍스처)의 피부 판정 기준
MAX_TRIS = 19800   # 캐릭터 폴리곤 한도 (사용자 규칙: 2만 이하)
BOTTOM_PCT = 15     # 방향별 머리 목 끝 높이 = 그 방향 피부 정점 높이의 이 백분위(떨어진 낮은 점 무시)
WRAP_NEAR = 0.05    # 복장 목을 붙일 머리 표면을 찾는 최대 거리
TAPER = 0.03       # 머리 목 끝에서 이 높이까지 복장 목에 맞춰 좁힘
BLEND = 0.07       # 복장 목을 머리 목에 붙이는 띠 높이


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def load(path, tag):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type == "MESH" and o.name.startswith("Icosphere"):   # 가져오기가 만든 뼈 표시용 도형
            bpy.data.objects.remove(o)
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    body = next(o for o in new if o.type == "MESH" and o.name.startswith("Body"))
    lids = next(o for o in new if o.type == "MESH" and o.name.startswith("Eyelids"))
    for o in (arm, body, lids):
        o.name = f"{tag}_{o.name.split('.')[0]}"
    return arm, body, lids


def world_verts(ob):
    M = ob.matrix_world
    return np.array([tuple(M @ v.co) for v in ob.data.vertices])


def neck_ring(V):
    m = np.abs(V[:, 2] - CUT) < 0.004
    P = V[m]
    c = np.array([(P[:, 0].min() + P[:, 0].max()) / 2, (P[:, 1].min() + P[:, 1].max()) / 2])
    size = np.array([np.ptp(P[:, 0]), np.ptp(P[:, 1])])
    return c, size


def boundary(ob, idx=False):
    """잘린 목 테두리(면이 한쪽에만 붙은 모서리)의 정점들 (월드 좌표, 목 높이 근처만)"""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    M = ob.matrix_world
    ids = []
    for e in bm.edges:
        if not e.is_boundary:
            continue
        for v in e.verts:
            p = M @ v.co
            # 목 단면 근처만: 높이 ±1.5cm, 목 중심에서 목 반지름의 1.5배 안 (잘린 앞머리·잔머리 끝은 제외)
            if abs(p.z - CUT) < 0.015 and np.hypot(p.x - NECK[0], p.y - NECK[1]) < NECK_R * 1.5:
                ids.append(v.index)
    ids = sorted(set(ids))
    P = np.array([tuple(M @ bm.verts[i].co) for i in ids]) if not idx else ids
    bm.free()
    return P


def vertex_colors(ob):
    """정점마다 텍스처 색 (sRGB 0~1)"""
    img = next(n.image for n in ob.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    W, H = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)[:, :, :3]
    me = ob.data
    uv = me.uv_layers[0].data
    col = np.zeros((len(me.vertices), 3))
    for l in me.loops:
        u, v = uv[l.index].uv
        col[l.vertex_index] = px[min(H - 1, max(0, int(v * H))), min(W - 1, max(0, int(u * W)))]
    return np.clip(col, 0, 1) ** (1 / 2.2)


def islands(ob):
    """정점마다 연결 덩어리 번호. UV 이음매로 갈라진 같은 위치 정점은 이어진 것으로 본다
    (Meshy 모델은 이음매마다 정점이 갈라져 있어서, 안 그러면 표면이 잘게 쪼개져 보임)"""
    me = ob.data
    n = len(me.vertices)
    co = np.zeros(n * 3)
    me.vertices.foreach_get("co", co)
    _, grp = np.unique(np.round(co.reshape(-1, 3) / 1e-4).astype(np.int64), axis=0, return_inverse=True)
    grp = grp.ravel()
    parent = np.arange(n)

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x
    ev = np.zeros(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", ev)
    first = {}
    pairs = list(ev.reshape(-1, 2))
    for i, g in enumerate(grp):
        if g in first:
            pairs.append((first[g], i))
        else:
            first[g] = i
    for a_, b_ in pairs:
        ra, rb = find(int(a_)), find(int(b_))
        if ra != rb:
            parent[ra] = rb
    return np.array([find(i) for i in range(n)])


def neck_island(ob, c):
    """목 단면에 붙은 연결 덩어리(얼굴·목 피부)만 True"""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    M = ob.matrix_world
    P = np.array([tuple(M @ v.co) for v in bm.verts])
    d = np.hypot(P[:, 0] - c[0], P[:, 1] - c[1]) + np.abs(P[:, 2] - CUT) * 3
    seed = int(np.argmin(d))
    mask = np.zeros(len(P), bool)
    mask[seed] = True
    st = [bm.verts[seed]]
    while st:
        x = st.pop()
        for e in x.link_edges:
            o = e.other_vert(x)
            if not mask[o.index]:
                mask[o.index] = True
                st.append(o)
    bm.free()
    return mask


def drop_dark_bits(ob):
    """복장 모델의 목 둘레에 남은 머리카락·턱 그늘 조각(어두운 색 면)을 목 피부색으로 칠함 — 새 머리 아래로 검게 비쳐 보임.
    (지우면 목 뒤에 구멍이 나서 반대쪽 외곽선이 검게 보이므로 칠하기만 함)"""
    from PIL import Image, ImageDraw
    img = next(n.image for n in ob.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    W, H = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)
    me = ob.data
    uv = me.uv_layers[0].data
    M = ob.matrix_world
    mask = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mask)
    skin = []
    n = 0
    for p in me.polygons:
        z = (M @ p.center).z
        if z < CUT - 0.12:
            continue
        u, v = sum((uv[l].uv for l in p.loop_indices), Vector((0, 0))) / p.loop_total
        c = px[min(H - 1, max(0, int(v * H))), min(W - 1, max(0, int(u * W))), :3]
        cs = c ** (1 / 2.2)
        if cs.mean() < 0.45 and z > CUT - 0.06:
            d.polygon([(uv[l].uv.x * W, uv[l].uv.y * H) for l in p.loop_indices], fill=255, outline=255)
            n += 1
        elif cs.mean() > 0.78 and cs[0] - cs[2] >= SKIN_RB:
            skin.append(c)
    m = np.asarray(mask) > 0
    for _ in range(3):
        m = m | np.roll(m, 1, 0) | np.roll(m, -1, 0) | np.roll(m, 1, 1) | np.roll(m, -1, 1)
    if n and skin:
        px[m, :3] = np.median(np.array(skin), axis=0)
        img.pixels[:] = px.ravel()
        img.pack()
    print(f"[share_head] 목 둘레 어두운 조각 {n}면을 피부색으로 칠함")


def bridge_neck(h_body, o_body, c):
    """머리 쪽 목 아래 가장자리를 복장 목 표면까지 끌어내려 띠를 붙임.
    머리 모델(오피스룩) 뒷목은 셔츠 깃에 가려 피부가 짧아서, 그대로 두면 뒷목에 틈이 생기고
    그 틈으로 반대편 외곽선(검정)이 보인다."""
    import bmesh
    from mathutils.bvhtree import BVHTree
    obm = bmesh.new()
    obm.from_mesh(o_body.data)
    obm.transform(o_body.matrix_world)
    tree = BVHTree.FromBMesh(obm)
    M = h_body.matrix_world
    Mi = M.inverted()
    part = neck_island(h_body, c)
    bm = bmesh.new()
    bm.from_mesh(h_body.data)
    bm.verts.ensure_lookup_table()
    def near(v):
        p = M @ v.co
        return part[v.index] and p.z < CUT + 0.07 and np.hypot(p.x - c[0], p.y - c[1]) < NECK_R * 1.8
    edges = [e for e in bm.edges if e.is_boundary and all(near(v) for v in e.verts)]
    res = bmesh.ops.extrude_edge_only(bm, edges=edges)
    newv = [x for x in res["geom"] if isinstance(x, bmesh.types.BMVert)]
    zt = CUT + KEEP - 0.015
    for v in newv:
        p = M @ v.co
        loc, nrm, _, _ = tree.find_nearest(Vector((p.x, p.y, min(p.z, zt))))
        v.co = Mi @ (loc + nrm * 0.0015)
        for sk in bm.verts.layers.shape.values():
            v[sk] = v.co.copy()
    bm.to_mesh(h_body.data)
    bm.free()
    obm.free()
    print(f"[share_head] 목 이음 띠: 가장자리 {len(edges)}개를 복장 목까지 내림")


def neck_core(h_body, o_body, c):
    """목 안쪽에 피부색 심(기둥)을 넣음. 머리·복장 이음매에 작은 틈이 남아도 뒤쪽 외곽선(검정) 대신
    피부색이 보이게 한다. 높이마다 실제 목 단면의 80% 크기로 만들어 겉으로는 드러나지 않는다."""
    import bmesh
    Ph = world_verts(h_body)
    Po = world_verts(o_body)
    part = neck_island(h_body, c)
    # 복장 목은 CUT+KEEP 까지 온전한 고리 → 그 바로 아래 단면 크기의 기둥을 위로 세움
    zr = CUT + KEEP - 0.012
    q = Po[(np.abs(Po[:, 2] - zr) < 0.004) & (np.hypot(Po[:, 0] - c[0], Po[:, 1] - c[1]) < NECK_R * 1.4)]
    cx, cy = (q[:, 0].min() + q[:, 0].max()) / 2, (q[:, 1].min() + q[:, 1].max()) / 2
    rx, ry = (q[:, 0].max() - q[:, 0].min()) / 2 * CORE_R, (q[:, 1].max() - q[:, 1].min()) / 2 * CORE_R
    seg, zs = 20, np.linspace(CUT - 0.04, CUT + 0.05, 7)
    rings = [(z, cx, cy, rx, ry) for z in zs]
    # 피부 UV·재질: 목 앞쪽 피부 정점 하나에서 가져옴
    me = h_body.data
    vcol = vertex_colors(h_body)
    nm = part & (np.abs(Ph[:, 2] - (CUT + 0.03)) < 0.03)
    skin = np.median(vcol[nm], axis=0)   # 목 피부 대표색에 가장 가까운 점의 UV 를 씀
    best, uv, mat = 1e9, None, 0
    uvl = me.uv_layers.active.data
    for poly in me.polygons:
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            if not part[vi]:
                continue
            d = abs(Ph[vi, 2] - (CUT + 0.02)) * 0.2 + float(np.abs(vcol[vi] - skin).sum())
            if d < best:
                best, uv, mat = d, uvl[li].uv.copy(), poly.material_index
    gi = {g.name: g.index for g in h_body.vertex_groups}
    for n in ("J_Bip_C_Neck", "J_Bip_C_Head", "J_Bip_C_UpperChest"):
        if n not in gi:
            gi[n] = h_body.vertex_groups.new(name=n).index
    bm = bmesh.new()
    bm.from_mesh(me)
    dl = bm.verts.layers.deform.verify()
    ul = bm.loops.layers.uv.active
    Mi = h_body.matrix_world.inverted()
    grid = []
    for k, (z, cx, cy, rx, ry) in enumerate(rings):
        t = k / (len(rings) - 1)
        row = []
        for i in range(seg):
            a = 2 * np.pi * i / seg
            v = bm.verts.new(Mi @ Vector((cx + rx * np.cos(a), cy + ry * np.sin(a), z)))
            if t < 0.5:
                v[dl][gi["J_Bip_C_UpperChest"]] = 1 - t * 2
                v[dl][gi["J_Bip_C_Neck"]] = t * 2
            else:
                v[dl][gi["J_Bip_C_Neck"]] = 2 - t * 2
                v[dl][gi["J_Bip_C_Head"]] = t * 2 - 1
            row.append(v)
        grid.append(row)
    for k in range(len(grid) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            f = bm.faces.new((grid[k][i], grid[k][j], grid[k + 1][j], grid[k + 1][i]))
            f.material_index = mat
            for l in f.loops:
                l[ul].uv = uv
    bm.to_mesh(me)
    bm.free()
    print(f"[share_head] 목 심 추가: {len(rings)}단 x {seg}")


def drop_slivers(ob, c, rmax=2.2):
    """목 둘레의 가장자리에 붙은 가늘고 긴 면(이음매 정리 중 늘어난 조각) 삭제.
    외곽선이 이런 면을 따라 검은 줄로 보인다."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    M = ob.matrix_world
    total = 0
    for _ in range(4):
        kill = []
        for f in bm.faces:
            p = M @ f.calc_center_median()
            if not (CUT - 0.09 < p.z < CUT + 0.08) or np.hypot(p.x - c[0], p.y - c[1]) > NECK_R * rmax:
                continue
            if not any(e.is_boundary for e in f.edges):
                continue
            L = max(e.calc_length() for e in f.edges)
            if L > 0.008 and f.calc_area() * 2 / L < L * 0.12:
                kill.append(f)
        if not kill:
            break
        total += len(kill)
        bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    print(f"[share_head] 목 둘레 가는 조각 면 {total}개 삭제")


def drop_inward(ob, c, zmax):
    """목 둘레에서 안쪽(목 중심)을 향한 면 삭제. 셔츠 깃을 지운 자리 등에서 표면 안쪽이 드러나면
    뒷면이 외곽선 색으로 검게 보인다."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    M = ob.matrix_world
    R = M.to_3x3()
    kill = []
    for f in bm.faces:
        p = M @ f.calc_center_median()
        rv = Vector((p.x - c[0], p.y - c[1], 0))
        if p.z > zmax or p.z < CUT - 0.08 or rv.length > NECK_R * 1.6 or rv.length < NECK_R * 0.4:
            continue
        n = (R @ f.normal).normalized()
        if n.dot(rv.normalized()) < -0.5:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    print(f"[share_head] 목 둘레 안쪽을 향한 면 {len(kill)}개 삭제")


def taper_head_neck(h_body, o_body, co, bottom, ang):
    """머리 쪽 목 아래 끝이 복장 목보다 튀어나와 뒷목에 턱이 지는 곳: 끝으로 갈수록 복장 목 표면 바로 바깥에 붙임"""
    import bmesh
    from mathutils.bvhtree import BVHTree
    obm = bmesh.new()
    obm.from_mesh(o_body.data)
    obm.transform(o_body.matrix_world)
    tree = BVHTree.FromBMesh(obm)
    M = h_body.matrix_world
    Mi = M.inverted()
    Vh = world_verts(h_body)
    ah = ang(Vh)
    rh = np.hypot(Vh[:, 0] - co[0], Vh[:, 1] - co[1])
    n = 0
    for i, v in enumerate(h_body.data.vertices):
        if rh[i] > NECK_R * 1.8:
            continue
        b = bottom[ah[i]]
        w = 1.0 - float(smoothstep(b, b + TAPER, Vh[i, 2]))
        if w <= 0:
            continue
        p = Vector(Vh[i])
        loc, nrm, _, dist = tree.find_nearest(p)
        if loc is None or dist > 0.03:
            continue
        rl = Vector((loc.x - co[0], loc.y - co[1], 0))
        if rl.length < NECK_R * 0.4 or nrm.dot(rl.normalized()) < 0.0:
            continue
        out = (p - loc).dot(nrm)
        if out <= 0.001:
            continue
        v.co = Mi @ (p - nrm * (out - 0.001) * w)
        n += 1
    obm.free()
    print(f"[share_head] 머리 목 끝 정점 {n}개를 복장 목 표면으로 좁힘")


def delete_verts(ob, mask):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for v in ob.data.vertices:
        v.select = bool(mask[v.index])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete(type="VERT")
    bpy.ops.object.mode_set(mode="OBJECT")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    o_arm, o_body, o_lids = load(OUTFIT_SRC, "O")
    h_arm, h_body, h_lids = load(HEAD_SRC, "H")

    global NECK, NECK_R
    # 복장은 unify_skeleton.py 로 머리 모델과 같은 뼈대에 맞춘 상태 → 머리는 옮기지 않고 그대로 씀
    # (원래 캐릭터 얼굴·목 모양 유지). 이음매는 복장 목 쪽을 머리 목 안쪽에 맞춰 넣는다.
    Vh = world_verts(h_body)
    vcol_h = vertex_colors(h_body)
    skin_h = (vcol_h[:, 0] - vcol_h[:, 2] >= SKIN_RB_HEAD) & (vcol_h.mean(1) > 0.5)
    ring = skin_h & (np.abs(Vh[:, 2] - (CUT + 0.03)) < 0.006)
    q = Vh[ring, :2]
    NECK = np.median(q, axis=0)
    rr = np.hypot(q[:, 0] - NECK[0], q[:, 1] - NECK[1])
    q = q[rr < np.median(rr) * 1.5]   # 귀·턱 같은 먼 점 빼고 다시
    NECK = (q.min(0) + q.max(0)) / 2
    NECK_R = float(np.median(np.hypot(q[:, 0] - NECK[0], q[:, 1] - NECK[1])))
    co = NECK
    print(f"[share_head] 머리 목 중심 {np.round(co, 3)} 반지름 {NECK_R:.3f}")

    # 1) 머리 모델: 목 높이의 셔츠 깃(피부 아닌 면)과 그 아래 전부 지움
    rh = np.hypot(Vh[:, 0] - co[0], Vh[:, 1] - co[1])
    delete_verts(h_body, (Vh[:, 2] < CUT - 0.07) | ((Vh[:, 2] < CUT + 0.03) & ~skin_h & (rh < NECK_R * 2.2))
                 | ((Vh[:, 2] < CUT + 0.004) & (rh > NECK_R * NECK_KEEP_R)))
    lab = islands(h_body)
    Vh = world_verts(h_body)
    vcol = vertex_colors(h_body)
    main_k = lab[int(np.argmax(Vh[:, 2]))]
    small = np.zeros(len(Vh), bool)
    for k in np.unique(lab):
        m = lab == k
        if k != main_k and Vh[m, 2].max() < CUT + 0.05 and np.median(vcol[m, 0] - vcol[m, 2]) < SKIN_RB:
            small |= m
    delete_verts(h_body, small)
    print(f"[share_head] 목 높이 작은 조각 정점 {int(small.sum())}개 삭제")

    # 방향(각도)마다 머리 쪽 목 피부가 끝나는 높이 → 복장은 그보다 OVERLAP 위까지만 남김
    Vh = world_verts(h_body)
    vc = vertex_colors(h_body)
    part = (vc[:, 0] - vc[:, 2] >= SKIN_RB_HEAD) & (vc.mean(1) > 0.5)
    rh = np.hypot(Vh[:, 0] - co[0], Vh[:, 1] - co[1])
    nb = 24
    ang = lambda P: ((np.arctan2(P[:, 1] - co[1], P[:, 0] - co[0]) + np.pi) / (2 * np.pi) * nb).astype(int) % nb
    ah = ang(Vh)
    bottom = np.full(nb, np.nan)
    for i in range(nb):
        m = part & (ah == i) & (rh < NECK_R * 1.6) & (Vh[:, 2] < CUT + 0.1)
        if m.sum() > 3:
            bottom[i] = min(np.percentile(Vh[m, 2], BOTTOM_PCT), CUT + 0.02)   # 귀·턱까지 올라가지 않게
    ok = ~np.isnan(bottom)
    idx = np.arange(nb)
    bottom = np.interp(idx, np.r_[idx[ok] - nb, idx[ok], idx[ok] + nb], np.tile(bottom[ok], 3))
    bottom = np.maximum.reduce([np.roll(bottom, k) for k in (-1, 0, 1)])   # 이웃 방향 중 높은 쪽 (틈 방지)
    print("[share_head] 방향별 머리 목 끝 높이", bottom.round(3))

    Vo = world_verts(o_body)
    ao = ang(Vo)
    delete_verts(o_body, Vo[:, 2] > np.maximum(bottom[ao] + OVERLAP, OUT_TOP))
    # 복장 모델의 머리카락이 목·어깨에 떨어져 남은 조각(어두운 색 덩어리) 삭제
    lab = islands(o_body)
    Vo = world_verts(o_body)
    vco = vertex_colors(o_body)
    dark = np.zeros(len(Vo), bool)
    for k in np.unique(lab):
        m = lab == k
        if m.sum() < len(Vo) * 0.2 and Vo[m, 2].max() > CUT - 0.12 and np.median(vco[m].mean(1)) < 0.45:
            dark |= m
    delete_verts(o_body, dark)
    print(f"[share_head] 복장 머리카락 조각 정점 {int(dark.sum())}개 삭제")
    drop_dark_bits(o_body)
    delete_verts(o_lids, np.ones(len(o_lids.data.vertices), bool))
    bpy.data.objects.remove(o_lids)

    # 2) 복장 목 윗부분을 머리 목 표면 바로 안쪽으로 붙임(위로 갈수록 강하게) → 겹친 채로 이어져 틈이 없음
    # 머리 표면이 가까이(WRAP_NEAR 이내) 있을 때만 붙임 — 멀리 있는 엉뚱한 면으로 끌려가 찢어지지 않게
    import bmesh
    from mathutils.bvhtree import BVHTree
    hbm = bmesh.new()
    hbm.from_mesh(h_body.data)
    hbm.transform(h_body.matrix_world)
    tree = BVHTree.FromBMesh(hbm)
    M = o_body.matrix_world
    Mi = M.inverted()
    Vo = world_verts(o_body)
    ao = ang(Vo)
    ro = np.hypot(Vo[:, 0] - co[0], Vo[:, 1] - co[1])
    moved = 0
    me = o_body.data
    n_before = [p_.normal.copy() for p_ in me.polygons]
    orig = [v.co.copy() for v in me.vertices]
    tgt = {}
    for i, v in enumerate(o_body.data.vertices):
        if ro[i] > NECK_R * 1.6:
            continue
        w = float(smoothstep(bottom[ao[i]] - BLEND, bottom[ao[i]] + 0.005, Vo[i, 2]))
        if w <= 0:
            continue
        p = Vector(Vo[i])
        loc, nrm, _, dist = tree.find_nearest(p)
        if loc is None or dist > WRAP_NEAR:
            continue
        rl = Vector((loc.x - co[0], loc.y - co[1], 0))
        if rl.length < NECK_R * 0.4 or rl.length > NECK_R * 1.7 or nrm.dot(rl.normalized()) < -0.2:
            continue   # 목 바깥면이 아닌 곳(안쪽 면)으로는 끌지 않음
        if (p - loc).dot(nrm) < -0.002:
            continue   # 이미 머리 목 안쪽이면 그대로
        w *= 1.0 - float(smoothstep(WRAP_NEAR * 0.5, WRAP_NEAR, dist))
        v.co = Mi @ p.lerp(loc - nrm * 0.002, w)
        tgt[i] = v.co.copy()
        moved += 1
    hbm.free()
    # 옮기다 뒤집힌 면(접힌 면)이 있으면 그 꼭짓점은 원래 자리로 — 뒤집힌 면은 외곽선이 검게 드러남
    # 한 번에 원래 자리로 되돌리면 목 옆에 턱(계단)이 남음 → 접힌 곳만 조금씩 덜 옮김
    undone = 0
    frac = {i: 1.0 for i in tgt}
    for _ in range(8):
        me.update()
        bad = set()
        for p_, nb_ in zip(me.polygons, n_before):
            if p_.normal.dot(nb_) < 0.2:
                bad.update(p_.vertices)
        bad = [i for i in bad if i in frac and frac[i] > 0.0]
        if not bad:
            break
        for i in bad:
            frac[i] = max(0.0, frac[i] - 0.25)
            me.vertices[i].co = orig[i].lerp(tgt[i], frac[i])
        undone += len(bad)
    print(f"[share_head] 복장 목 정점 {moved}개를 머리 목 안쪽에 붙임 (접혀서 되돌린 정점 {undone}개)")
    taper_head_neck(h_body, o_body, co, bottom, ang)
    drop_inward(h_body, co, CUT + 0.04)
    drop_slivers(h_body, co)
    for ob in (o_body, h_body):
        lab = islands(ob)
        P = world_verts(ob)
        crumbs = np.zeros(len(P), bool)
        for k in np.unique(lab):
            m = lab == k
            if m.sum() <= 25 and np.all((P[m, 2] > CUT - 0.08) & (P[m, 2] < CUT + 0.07)) \
                    and np.hypot(P[m, 0] - co[0], P[m, 1] - co[1]).max() < NECK_R * 2.2:
                crumbs |= m
        delete_verts(ob, crumbs)
        print(f"[share_head] 목 둘레 떠 있는 부스러기 정점 {int(crumbs.sum())}개 삭제")

    # 폴리곤 한도(2만) 지키기: 넘치면 복장 몸 쪽만 살짝 줄임
    ntri = lambda ob: sum(len(p.vertices) - 2 for p in ob.data.polygons)
    budget = MAX_TRIS - ntri(h_body) - ntri(h_lids)
    if ntri(o_body) > budget:
        md = o_body.modifiers.new("Decimate", "DECIMATE")
        md.ratio = budget / ntri(o_body) * 0.995
        bpy.context.view_layer.objects.active = o_body
        bpy.ops.object.modifier_move_to_index(modifier="Decimate", index=0)
        bpy.ops.object.modifier_apply(modifier="Decimate")
        print(f"[share_head] 복장 몸 줄임 → {ntri(o_body)} 삼각형")

    # 3) 머리를 복장 뼈대에 붙임: 몸은 합치고(가중치는 뼈 이름으로 이어짐), 눈꺼풀은 부모·모디파이어만 바꿈
    bpy.ops.object.select_all(action="DESELECT")
    h_body.select_set(True)
    o_body.select_set(True)
    bpy.context.view_layer.objects.active = o_body
    bpy.ops.object.join()
    mw = h_lids.matrix_world.copy()
    h_lids.parent = o_arm
    h_lids.matrix_world = mw
    for md in h_lids.modifiers:
        if md.type == "ARMATURE":
            md.object = o_arm
    h_lids.name = "Eyelids"
    o_body.name = "Body"
    for c in list(h_arm.children):
        bpy.data.objects.remove(c)
    bpy.data.objects.remove(h_arm)

    tris = sum(len(p.vertices) - 2 for ob in (o_body, h_lids) for p in ob.data.polygons)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
                              export_skins=True, export_morph=True, export_animations=False,
                              export_materials="EXPORT", export_image_format="JPEG", export_jpeg_quality=92)
    print("[share_head] 저장:", OUT, "삼각형:", tris)


if __name__ == "__main__":
    main()
