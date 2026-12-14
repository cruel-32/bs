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
CUT = 1.36          # 목이 가장 가는 높이 (m)
KEEP = 0.002        # 복장 목을 자르는 위치 = CUT + KEEP (머리 쪽 목이 이 부분을 덮음)
OVERLAP = 0.016     # 머리 모델은 CUT - OVERLAP 아래를 지움
SKIN_RB = 0.03     # 빨강-파랑 차이가 이보다 작으면 피부가 아님(흰 셔츠 깃)
MAX_TRIS = 19800   # 캐릭터 폴리곤 한도 (사용자 규칙: 2만 이하)
BLEND = 0.04        # 목 굵기 맞춤이 원래 크기로 돌아오는 높이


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
    """정점마다 연결 덩어리 번호"""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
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
    bm.free()
    return lab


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
    """복장 모델의 목 둘레에 남은 머리카락·턱 그늘 조각(어두운 색 면)을 지움 — 새 머리 아래로 검게 비쳐 보임"""
    img = next(n.image for n in ob.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    W, H = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)
    me = ob.data
    uv = me.uv_layers[0].data
    M = ob.matrix_world
    dead = np.zeros(len(me.vertices), bool)
    for p in me.polygons:
        if (M @ p.center).z < CUT - 0.06:
            continue
        u, v = sum((uv[l].uv for l in p.loop_indices), Vector((0, 0))) / p.loop_total
        c = px[min(H - 1, max(0, int(v * H))), min(W - 1, max(0, int(u * W))), :3]
        if (c ** (1 / 2.2)).mean() < 0.45:
            dead[list(p.vertices)] = True
    print(f"[share_head] 목 둘레 어두운 조각 정점 {int(dead.sum())}개 삭제")
    delete_verts(ob, dead)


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
    Vo = world_verts(o_body)
    Vh = world_verts(h_body)
    co, so = neck_ring(Vo)
    ch, sh = neck_ring(Vh)
    NECK, NECK_R = co, so.max() / 2
    scale_xy = so / sh * 1.02     # 머리 쪽 목을 아주 조금 굵게 → 겹친 부분에서 복장 목을 덮음
    off = co - ch
    print(f"[share_head] 목 중심 복장 {co.round(3)} 머리 {ch.round(3)}  굵기 비 {scale_xy.round(3)}")

    # 1) 복장: 목 위 삭제
    delete_verts(o_body, Vo[:, 2] > CUT + KEEP)
    drop_dark_bits(o_body)
    delete_verts(o_lids, np.ones(len(o_lids.data.vertices), bool))
    bpy.data.objects.remove(o_lids)

    # 2) 머리: 목 아래 삭제 → 옮기고 이음매 근처만 굵기 맞춤 (월드 좌표에서 계산 후 로컬로)
    # 목 아래로 겹치는 부분은 목 기둥만 (어깨로 퍼지는 부분까지 남기면 복장 어깨 위로 비져나옴)
    rh = np.hypot(Vh[:, 0] - ch[0], Vh[:, 1] - ch[1])
    delete_verts(h_body, (Vh[:, 2] < CUT - OVERLAP) | ((Vh[:, 2] < CUT + 0.004) & (rh > sh.max() / 2 * 1.2)))
    # 목 높이에 떠 있는 작은 조각(머리 모델의 셔츠 깃 등) 삭제: 맨 위가 목 위 5cm 도 안 되는 따로 떨어진 덩어리
    lab = islands(h_body)
    Vh2 = world_verts(h_body)
    vcol = vertex_colors(h_body)
    main = lab[int(np.argmax(Vh2[:, 2]))]
    small = np.zeros(len(Vh2), bool)
    for k in np.unique(lab):
        m = lab == k
        if k != main and Vh2[m, 2].max() < CUT + 0.05:
            print("   조각", int(m.sum()), "r-b", round(float(np.median(vcol[m, 0] - vcol[m, 2])), 3), "색", vcol[m].mean(0).round(2))
        # 피부색(붉은 기가 있는) 조각은 목 피부라서 남김. 흰 셔츠 깃처럼 채도 낮은 조각만 지움
        if k != main and Vh2[m, 2].max() < CUT + 0.05 and np.median(vcol[m, 0] - vcol[m, 2]) < SKIN_RB:
            small |= m
    print(f"[share_head] 목 높이 작은 조각 정점 {int(small.sum())}개 삭제")
    delete_verts(h_body, small)

    def fit(p):
        w = 1.0 - smoothstep(CUT, CUT + BLEND, p[2])
        sx = 1.0 + (scale_xy[0] - 1.0) * w
        sy = 1.0 + (scale_xy[1] - 1.0) * w
        return Vector((co[0] + (p[0] - ch[0]) * sx, co[1] + (p[1] - ch[1]) * sy, p[2]))

    skin_part = neck_island(h_body, ch)
    for ob in (h_body, h_lids):
        M = ob.matrix_world
        Mi = M.inverted()
        keys = ob.data.shape_keys.key_blocks if ob.data.shape_keys else []
        for v in ob.data.vertices:
            if ob == h_body and not skin_part[v.index]:
                p = M @ v.co   # 머리카락 조각: 굵기 맞춤 없이 위치만 옮김
                v.co = Mi @ Vector((p.x + off[0], p.y + off[1], p.z))
                continue
            v.co = Mi @ fit(M @ v.co)
        for kb in keys:
            for d in kb.data:
                d.co = Mi @ fit(M @ d.co)

    # 이음매: 머리 쪽 목 아랫부분을 복장 목 표면에 바짝 붙임(1.5mm 바깥). 복장 목은 그 안쪽에 조금 남겨 두어
    # 두 표면이 겹친 채로 이어지므로 틈·잘린 단면이 보이지 않는다. 위로 갈수록 원래 머리 모양으로 돌아감
    M = h_body.matrix_world
    neck_part = neck_island(h_body, co)
    g = h_body.vertex_groups.new(name="_wrap")
    for v in h_body.data.vertices:
        if not neck_part[v.index]:
            continue   # 잔머리 등 목과 떨어진 조각은 붙이지 않음
        q = M @ v.co
        r = np.hypot(q.x - co[0], q.y - co[1])
        # 목 기둥 안쪽만 (턱 밑·잔머리는 그대로 두어 면이 접히지 않게)
        w = (1.0 - float(smoothstep(CUT + KEEP, CUT + 0.026, q.z))) * (1.0 - float(smoothstep(NECK_R * 1.3, NECK_R * 1.8, r)))
        if w > 0:
            g.add([v.index], w, "REPLACE")
    md = h_body.modifiers.new("Wrap", "SHRINKWRAP")
    md.target = o_body
    md.wrap_method = "NEAREST_SURFACEPOINT"
    md.offset = 0.0015
    md.vertex_group = "_wrap"
    bpy.context.view_layer.objects.active = h_body
    bpy.ops.object.modifier_move_to_index(modifier="Wrap", index=0)
    bpy.ops.object.modifier_apply(modifier="Wrap")
    h_body.vertex_groups.remove(h_body.vertex_groups["_wrap"])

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
                              export_materials="EXPORT", export_image_format="AUTO")
    print("[share_head] 저장:", OUT, "삼각형:", tris)


if __name__ == "__main__":
    main()
