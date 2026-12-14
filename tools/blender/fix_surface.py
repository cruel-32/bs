"""복장 모델 마무리: 소매 밖으로 비치는 공통 팔을 옷 안으로 밀어 넣고, 몸통·목·팔 명암을 매끄럽게 함.

사용: python fix_surface.py -- <in.glb> <out.glb>

1) 공통 팔(Arms) 정점이 옷(피부가 아닌 복장 면) 바로 밑 1cm 안에 있으면 옷 면 안쪽 6mm 로 넣는다.
   흰티 소매에 분홍 팔이 비치던 곳(구멍처럼 보임)이 사라진다.
2) Meshy 메시는 법선이 울퉁불퉁해서 셀 셰이더 그림자가 각진 얼룩이 된다.
   같은 위치 정점을 묶어(UV 이음매) 법선을 이웃끼리 여러 번 평균 낸 뒤 사용자 법선으로 넣는다.
   얼굴(머리 재질의 목 위)은 그대로 둔다.
"""
import sys

import bpy
import bmesh  # noqa: E402  (bpy 다음에 가져와야 함)
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
SRC, OUT = argv[:2]
TUCK_NEAR = 0.012     # 옷 면에서 이 거리 안의 팔 정점만
TUCK_DEPTH = 0.006    # 옷 안쪽으로 넣을 깊이
HEAD_KEEP_Z = 1.36    # 머리 재질은 이 높이 위(턱·얼굴)는 법선 그대로
NORMAL_ITERS = 12
WELD = 2000.0         # 0.5mm 격자로 같은 위치 묶기


def face_color(me, p, px, W, H):
    uv = me.uv_layers[0].data
    u, v = sum((uv[l].uv for l in p.loop_indices), Vector((0, 0))) / p.loop_total
    return px[min(H - 1, max(0, int(v * H))), min(W - 1, max(0, int(u * W))), :3] ** (1 / 2.2)


def tex_px(mat):
    img = next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE").image
    W, H = img.size
    return np.array(img.pixels[:], np.float32).reshape(H, W, 4), W, H


def is_skin(c):
    return c[0] - c[2] >= 0.02 and c.mean() > 0.55 and c[0] >= c[1]


def tuck_arms(ob, i_out, i_arms):
    me = ob.data
    M = ob.matrix_world
    Mi = M.inverted()
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.transform(M)
    bm.faces.ensure_lookup_table()
    # 흰 옷은 색으로 피부와 구분이 안 돼서, 복장 면 전체(상체) 아래로 넣는다.
    # 겹친 피부끼리 깜빡이던(z-fighting) 어깨 얼룩도 함께 사라진다.
    garment = [f for f in bm.faces if f.material_index == i_out and f.calc_center_median().z > 0.9]
    gb = bmesh.new()
    vmap = {}
    for f in garment:
        vs = []
        for v in f.verts:
            if v.index not in vmap:
                vmap[v.index] = gb.verts.new(v.co)
            vs.append(vmap[v.index])
        try:
            gb.faces.new(vs)
        except ValueError:
            pass
    gb.normal_update()
    tree = BVHTree.FromBMesh(gb)
    arm_v = {v for p in me.polygons if p.material_index == i_arms for v in p.vertices}
    moved = 0
    st = [0, 0, 0]
    for vi in arm_v:
        p = M @ me.vertices[vi].co
        loc, nrm, _, dist = tree.find_nearest(p, TUCK_NEAR)
        if loc is None:
            continue
        st[0] += 1
        d = p - loc
        if d.length > 1e-6 and abs(d.normalized().dot(nrm)) < 0.6:   # 옷 가장자리 옆(소매 끝 밖)은 건드리지 않음
            st[1] += 1
            continue
        if d.dot(nrm) > -TUCK_DEPTH:
            delta = Mi.to_3x3() @ (-nrm * (TUCK_DEPTH + d.dot(nrm)))
            me.vertices[vi].co += delta
            for kb in (me.shape_keys.key_blocks if me.shape_keys else []):   # 표정 셰이프키도 같이 옮김
                kb.data[vi].co += delta
            moved += 1
    bm.free()
    gb.free()
    print(f"[fix_surface] 옷 면 {len(garment)}개 아래로 팔 정점 {moved}개 넣음 (가까움 {st[0]}, 가장자리 {st[1]}, 팔 {len(arm_v)})")


def smooth_normals(ob, i_head):
    me = ob.data
    M = ob.matrix_world
    nv = len(me.vertices)
    co = np.array([tuple(M @ v.co) for v in me.vertices])
    key = {}
    wid = np.empty(nv, np.int64)
    for i, c in enumerate(np.round(co * WELD).astype(np.int64)):
        wid[i] = key.setdefault(tuple(c), len(key))
    nw = len(key)
    fixed = np.zeros(nw, bool)
    acc = np.zeros((nw, 3))
    nbr = [set() for _ in range(nw)]
    for p in me.polygons:
        n = np.array(tuple(M.to_3x3() @ p.normal)) * p.area
        ws = [wid[v] for v in p.vertices]
        keep = p.material_index == i_head and (M @ p.center).z > HEAD_KEEP_Z
        for a in ws:
            acc[a] += n
            if keep:
                fixed[a] = True
        for a in ws:
            nbr[a].update(ws)
    n0 = acc / np.maximum(np.linalg.norm(acc, axis=1, keepdims=True), 1e-12)
    n = n0.copy()
    rows = np.repeat(np.arange(nw), [len(s) for s in nbr])
    cols = np.fromiter((b for s in nbr for b in s), np.int64)
    for _ in range(NORMAL_ITERS):
        s = np.zeros_like(n)
        np.add.at(s, rows, n[cols])
        s /= np.maximum(np.linalg.norm(s, axis=1, keepdims=True), 1e-12)
        n = np.where(fixed[:, None], n0, s)
    inv = np.array(M.to_3x3().inverted())
    loc = n[wid] @ inv.T
    loc /= np.maximum(np.linalg.norm(loc, axis=1, keepdims=True), 1e-12)
    me.normals_split_custom_set_from_vertices([tuple(v) for v in loc])
    print(f"[fix_surface] 법선 부드럽게: 위치 {nw}개, 고정(얼굴) {int(fixed.sum())}개")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    ob = bpy.data.objects["Body"]
    mats = list(ob.data.materials)
    i_arms = next((i for i, m in enumerate(mats) if m.name == "Arms"), None)
    if i_arms is not None:
        tuck_arms(ob, 0, i_arms)
    smooth_normals(ob, 1)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
                              export_skins=True, export_morph=True, export_animations=False,
                              export_materials="EXPORT", export_image_format="JPEG", export_jpeg_quality=92)
    print("[fix_surface] 저장:", OUT)


if __name__ == "__main__":
    main()
