"""옷을 한 벌씩 따로 만든 3D 모델(Meshy, 리깅 없음)을 공통 몸에 입힘.

사용: python wear.py <공통 몸 rigged.glb> <out.glb> <옷 폴더> 복장=옷:종류,옷:종류 ...
  종류: top(상의) bottom(하의) skirt(치마, 하의 칸) legwear(스타킹·레깅스) shoes(신발)
  쉼표 순서가 겹쳐 입는 순서 (뒤에 오는 옷이 바깥)
  예: office=stockings:legwear,shirt:top,skirt:skirt,heels:shoes

과정 (옷마다)
  1. 크기·위치 맞춤: 옷이 몸을 감싸되 바짝 붙도록 배율·비율·위치를 찾음 (Nelder-Mead)
  2. 팔다리 맞춤: 소매·바짓가랑이를 어깨·골반 축으로 돌려 몸 팔다리 각도에 맞춤
  3. 몸 안으로 들어간 뚜껑 면(허리·목 막힘) 제거, 몸·안쪽 옷을 뚫은 곳은 밀어내고 가까운 곳은 당김
  4. 몸에서 뼈 무게를 옮김 (치마는 다리 사이가 갈라지지 않게 무게를 고르게 펴 줌)
  5. 신발: 발 크기에 맞추고 굽 높이만큼 발목 각도·몸 띄움을 extras 로 기록
몸 숨김(옷 밑 몸 면 안 그리기)과 속옷 그리기는 dress.py 와 같음
"""
import os
import sys

import bpy  # noqa: I001 (bmesh 보다 먼저)
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dress  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
BASE_SRC, OUT, GDIR = ARGS[0], ARGS[1], ARGS[2]
OUTFITS = []
for a in ARGS[3:]:
    name, spec = a.split("=", 1)
    OUTFITS.append((name, [tuple(x.split(":")) for x in spec.split(",")]))

PIECE_OF = {"top": "top", "bottom": "bottom", "skirt": "bottom", "legwear": "legwear", "shoes": "shoes"}
GAP = {"legwear": 0.0015, "top": 0.004, "bottom": 0.004, "skirt": 0.004}   # 바로 안쪽 층과의 간격
MAX_TRIS = 19800
HIDE_REACH = 0.015
OPEN_SHOES = {"slides"}                             # 발이 보이는 신발 (발을 숨기지 않음)
SHOE_LIFT = {"slides": 0.018, "sneakers": 0.025}     # 굽 없는 신발: 깔창 높이만큼 몸을 띄움


def rebuild_tube(ob, cols=72, rows=36, tex=512):
    """치마를 깨끗한 통 모양 그물로 다시 만듦: 단면마다 바깥에서 쏜 광선이 닿는 겉면 위치·색만 씀
    (Meshy 치마는 옆선에 안감·접힌 면이 겹쳐 구겨진 자국이 생김)"""
    me = ob.data
    P = verts(ob)
    me.calc_loop_triangles()
    tv = np.array([tuple(t.vertices) for t in me.loop_triangles])
    tl = np.array([tuple(t.loops) for t in me.loop_triangles])
    uv = np.zeros(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get("uv", uv)
    tuv = uv.reshape(-1, 2)[tl]
    bvh = BVHTree.FromPolygons([Vector(v) for v in P], [tuple(int(i) for i in t) for t in tv])
    px, W, H = dress.tex_pixels(ob)
    lo, hi = P.min(0), P.max(0)
    z0, z1 = lo[2] + 0.002, hi[2] - 0.002
    zc = np.linspace(z0, z1, 60)
    cen = []
    for z in zc:
        m = np.abs(P[:, 2] - z) < (z1 - z0) / 40
        cen.append(((P[m, 0].min() + P[m, 0].max()) / 2, (P[m, 1].min() + P[m, 1].max()) / 2) if m.sum() > 3 else (0, 0))
    cen = np.array(cen)

    def surf(th, z):
        """각도 th, 높이 z 에서 겉면 점과 그 점의 색"""
        c = np.array([np.interp(z, zc, cen[:, 0]), np.interp(z, zc, cen[:, 1])])
        d = Vector((np.cos(th), np.sin(th), 0))
        o = Vector((c[0], c[1], z)) + d * 2.0
        hit, _n, f, _ = bvh.ray_cast(o, -d, 2.0)
        if hit is None:
            return None, None
        A, B, C = (P[tv[f, k]] for k in range(3))
        T = np.array([A - C, B - C]).T
        w = np.linalg.lstsq(T, np.array(hit) - C, rcond=None)[0]
        u = tuv[f, 0] * w[0] + tuv[f, 1] * w[1] + tuv[f, 2] * (1 - w[0] - w[1])
        col = px[min(H - 1, max(0, int(u[1] * H))), min(W - 1, max(0, int(u[0] * W)))]
        return np.array(hit), col

    ths = np.linspace(-np.pi, np.pi, cols + 1)
    zs = np.linspace(z0, z1, rows)
    R = np.zeros((rows, cols + 1, 3))
    for i, z in enumerate(zs):
        for j, th in enumerate(ths[:-1]):
            h, _c = surf(th, z)
            R[i, j] = h if h is not None else (np.nan,) * 3
        R[i, -1] = R[i, 0]
    # 빈 곳은 이웃으로, 반지름은 살짝 고르게
    for i in range(rows):
        bad = np.isnan(R[i, :, 0])
        if bad.any() and (~bad).any():
            for k in range(3):
                R[i, bad, k] = np.interp(np.where(bad)[0], np.where(~bad)[0], R[i, ~bad, k])
    # 옆선 울퉁불퉁 펴기 (가로·세로 이웃 평균, 높이는 유지)
    for _ in range(4):
        Q = R[:, :-1, :2]
        avg = (np.roll(Q, 1, 1) + np.roll(Q, -1, 1)) / 2
        vert = Q.copy()
        vert[1:-1] = (Q[:-2] + Q[2:]) / 2
        R[:, :-1, :2] = 0.4 * Q + 0.35 * avg + 0.25 * vert
        R[:, -1] = R[:, 0]
    # 텍스처: 원통 펼침
    img = np.zeros((tex, tex, 4), np.float32)
    img[..., 3] = 1
    for y in range(tex):
        z = z0 + (z1 - z0) * (y + 0.5) / tex
        for x in range(tex):
            _h, c = surf(-np.pi + 2 * np.pi * (x + 0.5) / tex, z)
            if c is not None:
                img[y, x, :3] = c
    bm = bmesh.new()
    V = [[bm.verts.new(tuple(R[i, j])) for j in range(cols + 1)] for i in range(rows)]
    uvl = bm.loops.layers.uv.new("UVMap")
    for i in range(rows - 1):
        for j in range(cols):
            q = [V[i][j], V[i][j + 1], V[i + 1][j + 1], V[i + 1][j]]
            if j == cols - 1:
                q = [V[i][j], V[i][0], V[i + 1][0], V[i + 1][j]]
            f = bm.faces.new(q)
            for l, (a, b) in zip(f.loops, [(j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1)]):
                l[uvl].uv = (a / cols, b / (rows - 1))
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    for f in bm.faces:
        f.smooth = True
    bm.normal_update()
    # 바깥을 향하게 (면 대부분이 축에서 멀어지는 쪽을 보도록)
    outward = 0
    for f in bm.faces:
        c = f.calc_center_median()
        k = int(np.clip(np.searchsorted(zc, c.z), 0, len(zc) - 1))
        outward += f.normal.x * (c.x - cen[k, 0]) + f.normal.y * (c.y - cen[k, 1]) > 0
    if outward < len(bm.faces) / 2:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    mat = me.materials[0]
    new_me = bpy.data.meshes.new(me.name)
    bm.to_mesh(new_me)
    bm.free()
    new_me.materials.append(mat)
    ob.data = new_me
    im = bpy.data.images.new(ob.name + "_tube", tex, tex, alpha=False)
    im.pixels.foreach_set(img.ravel())
    im.pack()
    next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE").image = im
    print(f"   치마를 통 그물로 다시 만듦: 삼각형 {dress.tri_count(ob)}")


def load_garment(path, name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in new:
        if o != ob and o.name in bpy.data.objects:
            bpy.data.objects.remove(o)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    repair(bm)
    # Meshy 옷 모델은 앞이 -Y, 공통 몸은 앞이 +Y → 180° 돌림
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(np.pi, 3, "Z"))
    bm.to_mesh(ob.data)
    bm.free()
    ob.name = ob.data.name = name
    return ob


HOLE_EDGES = 24        # 이보다 짧은 가장자리 고리 = 구멍 (허리·소매·발목 입구는 더 김)


def repair(bm):
    """Meshy 모델 손질: 작은 구멍 메우기 + 움푹 팬 곳(주름이 꺼진 자국) 펴기"""
    uvl = bm.loops.layers.uv.active
    bd = {e for e in bm.edges if e.is_boundary}
    seen, holes = set(), []
    for e in bd:
        if e in seen:
            continue
        comp, st = [], [e]
        while st:
            x = st.pop()
            if x in seen:
                continue
            seen.add(x)
            comp.append(x)
            for v in x.verts:
                st += [e2 for e2 in v.link_edges if e2.is_boundary and e2 not in seen]
        if len(comp) <= HOLE_EDGES:
            holes += comp
    if holes:
        res = bmesh.ops.holes_fill(bm, edges=holes, sides=0)
        new = res["faces"]
        bmesh.ops.triangulate(bm, faces=new)
        if uvl is not None:
            for f in bm.faces:
                for l in f.loops:
                    if l[uvl].uv.length == 0:
                        src = [l2 for f2 in l.vert.link_faces for l2 in f2.loops if l2.vert == l.vert and l2[uvl].uv.length > 0]
                        if src:
                            l[uvl].uv = src[0][uvl].uv
        print(f"   구멍 {len(holes)}개 가장자리 메움")
    # 면 방향을 바깥으로 통일 (Meshy 모델은 군데군데 뒤집힌 면이 있어 겹친 옷이 서로 뚫고 나옴)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    # 움푹 팬 점: 이웃 중심보다 법선 반대쪽으로 이웃 간격의 60% 넘게 들어간 곳 → 그 둘레까지 펴기
    fixed = 0
    for _ in range(8):
        bad = set()
        for v in bm.verts:
            if v.is_boundary or not v.link_edges:
                continue
            nb = [e.other_vert(v) for e in v.link_edges]
            c = sum((u.co for u in nb), Vector()) / len(nb)
            el = sum((u.co - v.co).length for u in nb) / len(nb)
            if (c - v.co).dot(v.normal) > 0.6 * el:
                bad.add(v)
                bad.update(u for u in nb if not u.is_boundary)
        if not bad:
            break
        fixed += len(bad)
        bmesh.ops.smooth_vert(bm, verts=list(bad), factor=0.6, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        bm.normal_update()
    if fixed:
        print(f"   팬 곳 정점 {fixed} 펴기")


def verts(ob):
    a = np.zeros(len(ob.data.vertices) * 3)
    ob.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def set_verts(ob, P):
    ob.data.vertices.foreach_set("co", P.ravel())
    ob.data.update()


def signed_dist(bvh, P):
    d = np.zeros(len(P))
    for i, p in enumerate(P):
        hit, n, _f, _ = bvh.find_nearest(Vector(p))
        d[i] = (Vector(p) - hit).dot(n) if hit is not None else 1.0
    return d


def nelder_mead(f, x0, step, iters=120):
    n = len(x0)
    pts = [np.array(x0, float)] + [np.array(x0, float) + np.eye(n)[i] * step[i] for i in range(n)]
    vals = [f(p) for p in pts]
    for _ in range(iters):
        o = np.argsort(vals)
        pts = [pts[i] for i in o]
        vals = [vals[i] for i in o]
        c = np.mean(pts[:-1], axis=0)
        xr = c + (c - pts[-1])
        fr = f(xr)
        if fr < vals[0]:
            xe = c + 2 * (c - pts[-1])
            fe = f(xe)
            pts[-1], vals[-1] = (xe, fe) if fe < fr else (xr, fr)
        elif fr < vals[-2]:
            pts[-1], vals[-1] = xr, fr
        else:
            xc = c + 0.5 * (pts[-1] - c)
            fc = f(xc)
            if fc < vals[-1]:
                pts[-1], vals[-1] = xc, fc
            else:
                pts = [pts[0]] + [pts[0] + 0.5 * (p - pts[0]) for p in pts[1:]]
                vals = [vals[0]] + [f(p) for p in pts[1:]]
    i = int(np.argmin(vals))
    return pts[i], vals[i]


def hug_loss(bvh, P, gap):
    """옷 점이 몸(안쪽 층) 바로 바깥 gap~수 cm 에 있도록. 몸 안은 크게 벌점 (깊이 3cm 넘는 막힌 뚜껑은 무시)"""
    d = signed_dist(bvh, P)
    inside = np.minimum(np.maximum(0, gap - d), 0.03)
    return float(np.mean(25 * inside + np.minimum(np.abs(d - gap - 0.004), 0.04)))


def body_info(arm):
    z = lambda n: dress.bone_head_z(arm, n)  # noqa: E731
    head = lambda n: np.array(arm.matrix_world @ arm.data.bones[n].head_local)  # noqa: E731
    return {"hips": z("J_Bip_C_Hips"), "neck": z("J_Bip_C_Neck"), "chest": z("J_Bip_C_Chest"), "head": head}


def slice_ext(P, z, half=0.01, xmax=None):
    m = np.abs(P[:, 2] - z) < half
    if xmax is not None:
        m &= np.abs(P[:, 0]) < xmax
    Q = P[m]
    return (Q[:, 0].min(), Q[:, 0].max(), Q[:, 1].min(), Q[:, 1].max()) if len(Q) > 3 else None


def fit_global(ob, kind, bvh, BV, info, gap):
    """기준점 맞춤: 종류별로 옷의 기준 높이·폭·두께를 몸의 같은 곳에 맞춤 (세밀한 맞춤은 fit_local)"""
    G = verts(ob)
    lo, hi = G.min(0), G.max(0)
    H = hi[2] - lo[2]
    hips = info["hips"]
    if kind == "legwear":
        # 발까지 있으면 바닥, 없으면 발목 / 위는 허리
        foot = G[G[:, 2] < lo[2] + 0.05 * H]
        has_feet = (foot[:, 1].max() - foot[:, 1].min()) > 0.12 * H
        z0, z1 = (0.0 if has_feet else 0.075), hips + 0.1
        sz = (z1 - z0) / H
        P = (G - [0, 0, lo[2]]) * [1, 1, sz] + [0, 0, z0]
        P[:, 0] -= (P[:, 0].min() + P[:, 0].max()) / 2
        kz = 0.45      # 무릎 근처 높이에서 다리 폭·두께 맞춤
        g = slice_ext(P, kz)
        b = slice_ext(BV, kz, xmax=0.25)
        sx = (b[1] - b[0] + 0.006) / (g[1] - g[0])
        sy = (b[3] - b[2] + 0.006) / (g[3] - g[2])
        P[:, 0] *= sx
        cy_g = (g[2] + g[3]) / 2
        P[:, 1] = (P[:, 1] - cy_g) * sy + (b[2] + b[3]) / 2
    elif kind in ("bottom", "skirt"):
        # 배율은 엉덩이(가장 넓은 곳) 폭·두께로, 높이는 윗단을 허리에
        wz = hips + (0.12 if kind == "skirt" else 0.07)
        zs = np.linspace(lo[2] + 0.3 * H, hi[2] - 0.1 * H, 12)
        gw = [slice_ext(G, z, half=0.015 * H) for z in zs]
        gi = int(np.argmax([(e[1] - e[0]) if e else 0 for e in gw]))
        g = gw[gi]
        bz = np.linspace(hips - 0.12, hips + 0.05, 10)
        bw = [slice_ext(BV, z, xmax=0.22) for z in bz]
        bi = int(np.argmax([(e[1] - e[0]) if e else 0 for e in bw]))
        b = bw[bi]
        s = (b[1] - b[0] + 0.012) / (g[1] - g[0])
        sy = (b[3] - b[2] + 0.012) / ((g[3] - g[2]) * s)
        sy = float(np.clip(sy, 0.8, 1.25))
        P = (G - [(g[0] + g[1]) / 2, (g[2] + g[3]) / 2, hi[2]]) * [s, s * sy, s]
        P += [0, (b[2] + b[3]) / 2, wz]
    else:   # top: 가슴 두께(앞뒤)로 배율, 가슴 앞점 높이·위치를 몸 가슴 앞점에 맞춤
        up = G[G[:, 2] > hi[2] - 0.5 * H]
        core = up[np.abs(up[:, 0] - np.median(up[:, 0])) < 0.15 * H]
        gf = core[np.argmax(core[:, 1])]                     # 옷 가슴 앞점 (앞 = +Y)
        gz = slice_ext(G, gf[2], half=0.01 * H, xmax=None)
        tb = BV[(np.abs(BV[:, 0]) < 0.12) & (BV[:, 2] > info["chest"] - 0.05) & (BV[:, 2] < info["neck"] - 0.05)]
        bf = tb[np.argmax(tb[:, 1])]
        bs = slice_ext(BV, bf[2], xmax=0.13)
        s = (bs[3] - bs[2] + 0.012) / (gz[3] - gz[2])
        P = (G - [np.median(up[:, 0]), gf[1], gf[2]]) * s + [0, bf[1] + 0.006, bf[2]]
        P[:, 1] += 0  # 앞점 기준
    set_verts(ob, P)
    print(f"   기준점 맞춤 {kind}: 높이 {P[:, 2].min():.3f}~{P[:, 2].max():.3f}")


LIMBS = [  # (뿌리 뼈, 이 팔다리에 속하는 뼈 이름 일부)
    ("J_Bip_L_UpperArm", ("L_UpperArm", "L_LowerArm", "L_Hand", "L_Thumb", "L_Index", "L_Middle", "L_Ring", "L_Little")),
    ("J_Bip_R_UpperArm", ("R_UpperArm", "R_LowerArm", "R_Hand", "R_Thumb", "R_Index", "R_Middle", "R_Ring", "R_Little")),
    ("J_Bip_L_UpperLeg", ("L_UpperLeg", "L_LowerLeg", "L_Foot", "L_ToeBase")),
    ("J_Bip_R_UpperLeg", ("R_UpperLeg", "R_LowerLeg", "R_Foot", "R_ToeBase")),
]


def limb_weights(ob, body, BV):
    """옷 정점마다 가장 가까운 몸 정점의 팔다리 무게 (뿌리 뼈별)"""
    kd_bvh = BVHTree.FromPolygons([Vector(v) for v in BV], [tuple(p.vertices) for p in body.data.polygons])
    names = {g.index: g.name for g in body.vertex_groups}
    G = verts(ob)
    W = np.zeros((len(G), len(LIMBS)))
    for i, p in enumerate(G):
        hit, _n, f, _d = kd_bvh.find_nearest(Vector(p))
        if hit is None:
            continue
        vs = body.data.polygons[f].vertices
        vi = min(vs, key=lambda j: (Vector(BV[j]) - hit).length)
        for g in body.data.vertices[vi].groups:
            n = names[g.group]
            for k, (_root, parts) in enumerate(LIMBS):
                if any(pn in n for pn in parts):
                    W[i, k] += g.weight
    return np.clip(W, 0, 1)


def rot(axis_angles):
    ax, ay = axis_angles
    return np.array(Matrix.Rotation(ax, 3, "X") @ Matrix.Rotation(ay, 3, "Y"))


def fit_limbs(ob, body, BV, arm, bvh, gap, kind):
    """소매·바짓가랑이를 뿌리 뼈 둘레로 돌려 몸 팔다리에 맞춤"""
    W = limb_weights(ob, body, BV)
    G = verts(ob)
    for k, (root, _parts) in enumerate(LIMBS):
        if ("Arm" in root) != (kind == "top"):
            continue
        m = W[:, k] > 0.5
        if m.sum() < 40:
            continue
        piv = np.array(arm.matrix_world @ arm.data.bones[root].head_local)
        idx = np.where(W[:, k] > 0.05)[0]
        sub = np.where(m)[0][:: max(1, m.sum() // 400)]

        def moved(a, ids):
            R = rot(np.clip(a, -0.35, 0.35))
            w = W[ids, k][:, None]
            return G[ids] * (1 - w) + ((G[ids] - piv) @ R.T + piv) * w

        # 팔은 들고 내리는 축(앞뒤 축 Y)만, 다리는 벌리는 축(Y)만 돌림
        x1, v = nelder_mead(lambda a: hug_loss(bvh, moved([0.0, a[0]], sub), gap), [0.0], [0.08], 40)
        x = np.array([0.0, float(np.clip(x1[0], -0.3, 0.3))])
        G[idx] = moved(x, idx)
        print(f"   {root[6:]} 돌림 {np.degrees(x[0]):.1f}°, {np.degrees(x[1]):.1f}° 손실 {v:.4f}")
    set_verts(ob, G)


def drop_caps(ob, bvh):
    """몸 안 깊이 들어간 면 = 허리·목·발목 막힌 뚜껑 → 지움 (가장자리가 열린 옷은 뚜껑이 없으니 건너뜀)"""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    open_edges = sum(1 for e in bm.edges if e.is_boundary)
    bm.free()
    if open_edges > 20:
        return
    G = verts(ob)
    d = signed_dist(bvh, G)
    deep = d < -0.03
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    kill = [f for f in bm.faces if all(deep[v.index] for v in f.verts)]
    bmesh.ops.delete(bm, geom=kill, context="FACES_ONLY")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    if kill:
        print(f"   막힌 면 {len(kill)}개 지움")


TINT = {"stockings": (0.62, 0.5, 0.44)}    # 살색에 가까운 스타킹을 시트의 갈색 스타킹처럼


def tint(ob, mul):
    node = next(n for n in ob.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    img = node.image
    px = np.zeros(img.size[0] * img.size[1] * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    px[:, :3] *= mul
    img.pixels.foreach_set(px.ravel())
    img.pack()


def tuck(objs, bottom):
    """하의보다 먼저(안쪽에) 입은 상의는 하의 허리선 아래를 잘라 하의 속에 넣은 것처럼"""
    B = verts(bottom)
    bm = bmesh.new()
    bm.from_mesh(bottom.data)
    edge_z = [v.co.z for e in bm.edges if e.is_boundary for v in e.verts]
    bm.free()
    top = B[:, 2].max()
    rim = [z for z in edge_z if z > top - 0.1]       # 허리 둘레 가장자리의 가장 낮은 곳 아래로
    zt = (min(rim) if rim else top) - 0.035
    for o, piece in objs:
        if piece != "top":
            continue
        G = dress.world_verts(o)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.verts.ensure_lookup_table()
        kill = [f for f in bm.faces if all(G[v.index][2] < zt for v in f.verts)]
        bmesh.ops.delete(bm, geom=kill, context="FACES_ONLY")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.to_mesh(o.data)
        bm.free()
        print(f"   {o.name}: 하의 속으로 넣은 면 {len(kill)}개 지움")
    # 하의 속 스타킹 윗부분: 하의 밑단보다 6cm 넘게 위는 보이지 않으니 지움 (엉덩이에서 하의를 뚫고 나오는 것 방지)
    if B[:, 2].min() > 0.45:
        hem = B[:, 2].min() + 0.06
        for o, piece in objs:
            if piece != "legwear":
                continue
            G = dress.world_verts(o)
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bm.verts.ensure_lookup_table()
            kill = [f for f in bm.faces if all(G[v.index][2] > hem for v in f.verts)]
            bmesh.ops.delete(bm, geom=kill, context="FACES_ONLY")
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
            bm.to_mesh(o.data)
            bm.free()
            print(f"   {o.name}: 치마 속 윗부분 면 {len(kill)}개 지움")


def push_out(ob, bvh, gap, reach=0.025):
    """안쪽 옷을 뚫은 점만 그 옷 바깥으로 (얕게 뚫은 곳만: 얇은 옷 껍질 반대편 점은 건드리지 않음), 이동량은 이웃과 고르게"""
    P = verts(ob)
    D = np.zeros_like(P)
    for i, p in enumerate(P):
        hit, n, _f, dist = bvh.find_nearest(Vector(p), reach)
        if hit is None:
            continue
        d = (Vector(p) - hit).dot(n)
        if -reach < d < gap:
            D[i] = np.array(n) * (gap - d)
    nb = dress.neighbors(ob.data)
    for _ in range(3):
        D2 = np.array([(D[i] * 2 + sum(D[j] for j in nb[i])) / (2 + len(nb[i])) if nb[i] else D[i] for i in range(len(D))])
        D = np.where(np.linalg.norm(D, axis=1, keepdims=True) > np.linalg.norm(D2, axis=1, keepdims=True), D, D2)
    set_verts(ob, P + D)


def fit_local(ob, bvh, gap):
    P = dress.fit(verts(ob), ob.data, bvh, gap)
    set_verts(ob, P)


def smooth_weights(ob, times=12):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.8, repeat=times, expand=0.0)
    bpy.ops.object.mode_set(mode="OBJECT")


def skin(ob, body, arm, kind):
    mw = ob.matrix_world.copy()
    ob.parent = arm
    ob.matrix_world = mw
    md = ob.modifiers.new("Armature", "ARMATURE")
    md.object = arm
    dress.transfer_weights(ob, body)
    if kind == "skirt":
        smooth_weights(ob, 25)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)


def layer_bvh(objs):
    allv, allf = [], []
    off = 0
    for o in objs:
        M = o.matrix_world
        allv += [M @ v.co for v in o.data.vertices]
        allf += [tuple(i + off for i in p.vertices) for p in o.data.polygons]
        off += len(o.data.vertices)
    return BVHTree.FromPolygons(allv, allf)


# ── 신발 ──
def foot_pose(arm, side, pitch):
    """발목(Foot 머리) 둘레로 pitch 만큼 앞꿈치를 내린 변환 (Blender X 축 회전, 몸 앞 = +Y)"""
    A = Vector(arm.matrix_world @ arm.data.bones[f"J_Bip_{side}_Foot"].head_local)
    return Matrix.Translation(A) @ Matrix.Rotation(-pitch, 4, "X") @ Matrix.Translation(-A)


def make_shoes(ob, name, arm, body, BV):
    """한 켤레를 좌우로 나눠 발에 맞춤 → (물체, 발목 각도, 몸 띄움)"""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    side_of = np.array([1 if v.co.x > 0 else -1 for v in bm.verts])
    bm.free()
    G = verts(ob)
    # 짝마다 긴 축을 앞뒤(Y)로 맞추고, 높은 끝(굽·발목 깃, 슬리퍼는 앞 끈)이 제자리에 오게
    for sgn in (1, -1):
        m = side_of == sgn
        S = G[m]
        c = S.mean(0)
        xy = S[:, :2] - c[:2]
        w, vec = np.linalg.eigh(xy.T @ xy)
        ax = vec[:, 1]                                  # 가장 긴 축
        ang = np.arctan2(ax[0], ax[1])                  # Y 축과의 각
        ca, sa = np.cos(ang), np.sin(ang)
        xy = xy @ np.array([[ca, -sa], [sa, ca]]).T
        S[:, :2] = xy + c[:2]
        y0, y1 = S[:, 1].min(), S[:, 1].max()
        L = y1 - y0
        hi_pos = S[S[:, 1] > y1 - 0.25 * L, 2].max()
        hi_neg = S[S[:, 1] < y0 + 0.25 * L, 2].max()
        want_high_front = name == "slides"
        if (hi_pos > hi_neg) != want_high_front:
            S[:, :2] = 2 * c[:2] - S[:, :2]
        G[m] = S
    set_verts(ob, G)
    out = []
    heel = name not in SHOE_LIFT
    pitch, lift = 0.0, SHOE_LIFT.get(name, 0.0)
    lx = np.array(arm.matrix_world @ arm.data.bones["J_Bip_L_Foot"].head_local)[0]
    for side in ("L", "R"):
        sgn = 1 if (lx > 0) == (side == "L") else -1
        m = side_of == sgn
        S = G[m]
        fv = BV[(BV[:, 2] < 0.1) & (np.sign(BV[:, 0]) == sgn)]
        flen = fv[:, 1].max() - fv[:, 1].min()
        slen = S[:, 1].max() - S[:, 1].min()
        out.append((side, sgn, m, fv, flen, slen))
    # 배율: 두 짝 같은 배율 (발 길이 + 여유)
    s = np.mean([o[4] for o in out]) * 1.06 / np.mean([o[5] for o in out])
    if heel:
        # 신발 깔창 뒤꿈치 높이 → 발목 각도 (발뒤꿈치가 그 높이까지 오르도록) 와 몸 띄움
        side, sgn, m, fv, flen, slen = out[0]
        S = (G[m] - G[m].min(0)) * s
        loc = -np.ones(len(G), int)
        loc[np.where(m)[0]] = np.arange(m.sum())
        faces = [tuple(int(loc[i]) for i in p.vertices) for p in ob.data.polygons if all(m[i] for i in p.vertices)]
        sb = BVHTree.FromPolygons([Vector(v) for v in S], faces)
        cx = (S[:, 0].min() + S[:, 0].max()) / 2
        yb = S[:, 1].min() + 0.3 * (S[:, 1].max() - S[:, 1].min())     # 뒤 = -Y
        hit, _n, _f, _d = sb.ray_cast(Vector((cx, yb, 1.0)), Vector((0, 0, -1)))
        h_heel = hit.z if hit is not None else 0.08
        # 발 뒤꿈치 바닥점·앞꿈치(ToeBase) 를 발목 둘레로 돌렸을 때 높이 차가 h_heel 이 되는 각도
        heel_pt = Vector((np.median(fv[:, 0]), fv[:, 1].min() + 0.01, 0.0))
        ball = Vector(arm.matrix_world @ arm.data.bones[f"J_Bip_{side}_ToeBase"].head_local)
        lo_, hi_ = 0.0, 1.2
        for _ in range(30):
            p = (lo_ + hi_) / 2
            T = foot_pose(arm, side, p)
            if (T @ heel_pt).z - (T @ ball).z < h_heel - 0.012:
                lo_ = p
            else:
                hi_ = p
        pitch = (lo_ + hi_) / 2
        T = foot_pose(arm, side, pitch)
        lift = ball.z - (T @ ball).z + 0.012
        print(f"   굽 높이 {h_heel:.3f} → 발목 {np.degrees(pitch):.1f}°, 몸 띄움 {lift:.3f}")
    P = G.copy()
    for side, sgn, m, fv, flen, slen in out:
        T = foot_pose(arm, side, pitch)
        # 실행 중 발 모양(굽 각도 + 띄움)에서의 발 위치에 신발을 놓고, 그걸 쉬는 자세로 되돌려 저장
        L = Matrix.Translation((0, 0, lift)) @ T
        fw = np.array([tuple(L @ Vector(v)) for v in fv])
        S = (G[m] - G[m].min(0)) * s
        S[:, 0] += np.median(fw[:, 0]) - (S[:, 0].min() + S[:, 0].max()) / 2
        S[:, 1] += fw[:, 1].min() - 0.012 - S[:, 1].min()
        Li = L.inverted()
        P[m] = np.array([tuple(Li @ Vector(v)) for v in S])
    set_verts(ob, P)
    return pitch, lift


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    b_arm, b_body, b_lids = dress.load(BASE_SRC, "B")
    b_arm.name = "Armature"
    b_body.name = b_body.data.name = "Body"
    if b_lids:
        b_lids.name = "Eyelids"
    BV = dress.world_verts(b_body)
    b_polys = [tuple(p.vertices) for p in b_body.data.polygons]
    body_bvh = BVHTree.FromPolygons([Vector(v) for v in BV], b_polys)
    b_normals = np.array([tuple((b_body.matrix_world.to_3x3() @ v.normal).normalized()) for v in b_body.data.vertices])
    dress.trim_underwear(b_body, b_arm)
    info = body_info(b_arm)
    body_tris = dress.tri_count(b_body) + (dress.tri_count(b_lids) if b_lids else 0)
    hide = np.zeros(len(BV), np.int64)
    bit = 0
    for oname, items in OUTFITS:
        print(f"[wear] {oname}")
        layers = [b_body]
        objs = []
        closed = {}
        for gname, kind in items:
            piece = PIECE_OF[kind]
            ob = load_garment(os.path.join(GDIR, f"{gname}_raw.glb"), f"Outfit_{oname}__{piece}")
            print(f"  {gname} ({kind}) 삼각형 {dress.tri_count(ob)}")
            if kind == "skirt":
                rebuild_tube(ob)
            if kind == "shoes":
                pitch, lift = make_shoes(ob, gname, b_arm, b_body, BV)
                skin(ob, b_body, b_arm, kind)
                # 신발은 발 뼈에만 (단단하게)
                for g in list(ob.vertex_groups):
                    ob.vertex_groups.remove(g)
                G = verts(ob)
                lx = np.array(b_arm.matrix_world @ b_arm.data.bones["J_Bip_L_Foot"].head_local)[0]
                for side in ("L", "R"):
                    vg = ob.vertex_groups.new(name=f"J_Bip_{side}_Foot")
                    sgn = 1 if (lx > 0) == (side == "L") else -1
                    vg.add([int(i) for i in np.where(np.sign(G[:, 0]) == sgn)[0]], 1.0, "REPLACE")
                ob["heel_pitch"] = float(pitch)
                ob["heel_lift"] = float(lift)
                ob["heel_toe"] = float(-pitch)
                closed[ob.name] = gname not in OPEN_SHOES
            else:
                bvh = layer_bvh(layers)
                gap = GAP[kind]
                fit_global(ob, kind, bvh, BV, info, gap)
                fit_limbs(ob, b_body, BV, b_arm, bvh, gap, kind)
                drop_caps(ob, body_bvh)
                # 안쪽 층부터 차례로: 각 층 바깥으로 밀어냄 (몸과 스타킹 사이에 낀 점도 스타킹 밖으로)
                fit_local(ob, body_bvh, gap)
                for li, lay in enumerate(layers[1:], 1):
                    push_out(ob, layer_bvh([lay]), gap + 0.0015 * li)
                if gname in TINT:
                    tint(ob, TINT[gname])
                if kind in ("bottom", "skirt"):
                    tuck(objs, ob)
                skin(ob, b_body, b_arm, kind)
                layers.append(ob)
            objs.append((ob, piece))
        # 삼각형 한도: 보이는 몸 + 옷 ≤ MAX_TRIS
        for ob, piece in objs:
            ob["hide_bit"] = bit
            GV = dress.world_verts(ob)
            gbvh = BVHTree.FromPolygons([Vector(v) for v in GV], [tuple(p.vertices) for p in ob.data.polygons])
            hid = 0
            open_shoe = piece == "shoes" and not closed.get(ob.name)
            for i, (p, n) in enumerate([] if open_shoe else zip(BV, b_normals)):
                hit, hn, _fi, _d = gbvh.ray_cast(Vector(p) - Vector(n) * 0.002, Vector(n), HIDE_REACH)
                covered = hit is not None and hn.dot(Vector(n)) > 0.3
                if not covered:
                    hit2, hn2, _f2, _d2 = gbvh.ray_cast(Vector(p) + Vector(n) * 0.001, -Vector(n), HIDE_REACH)
                    covered = hit2 is not None and hn2.dot(Vector(n)) > 0.3
                if covered:
                    hide[i] |= 1 << bit
                    hid += 1
            if piece == "shoes" and closed.get(ob.name):
                m = BV[:, 2] < 0.1      # 신발 속 발은 숨김 (굽 각도로 발이 신발을 뚫지 않게)
                hide[m] |= 1 << bit
            print(f"   {ob.name}: 삼각형 {dress.tri_count(ob)}, 숨길 몸 정점 {hid}, 비트 {bit}")
            bit += 1
        mask = sum(1 << int(o["hide_bit"]) for o, _ in objs)
        vis = sum(1 for p in b_body.data.polygons if not all(hide[v] & mask for v in p.vertices))
        vis += dress.tri_count(b_lids) if b_lids else 0
        tot = sum(dress.tri_count(o) for o, _ in objs)
        if vis + tot > MAX_TRIS:
            r = (MAX_TRIS - vis) / tot * 0.99
            for o, _ in objs:
                md = o.modifiers.new("Decimate", "DECIMATE")
                md.ratio = r
                bpy.context.view_layer.objects.active = o
                bpy.ops.object.modifier_move_to_index(modifier="Decimate", index=0)
                bpy.ops.object.modifier_apply(modifier="Decimate")
            tot = sum(dress.tri_count(o) for o, _ in objs)
        print(f"  보이는 몸 {vis} + 옷 {tot} = {vis + tot} 삼각형 (몸 전체 {body_tris})")
    assert bit <= 24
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
    print("[wear] 저장:", OUT)


if __name__ == "__main__":
    main()
