"""공통 몸 + 갈아입는 옷: 복장 모델(Meshy 통짜 모델)에서 옷 부분만 떼어 공통 몸에 입힌다.

사용: python dress.py <공통 몸.glb(리깅 끝)> <저장.glb> <이름=복장.glb(리깅 끝)> [<이름=복장.glb> ...]

결과 glb 하나에 뼈대 1개, 몸(Body)·눈꺼풀(Eyelids)·옷(Outfit_<이름>) 메시가 같이 들어 있다.
게임에선 옷 메시 하나만 보이게 하고, 몸에서 그 옷이 덮는 부분은 숨긴다.

1) 옷 고르기: 복장 모델의 정점 색(텍스처)을 얼굴 피부색과 비교해 피부가 아닌 곳 = 옷. 머리(목 위)는 뺀다.
2) 옮기기: 옷 정점마다 복장 뼈대 기준 위치를 공통 몸 뼈대 기준으로 옮긴다 (뼈 길이 비율도 맞춤).
3) 맞추기: 몸 속으로 들어간 곳은 몸 표면 밖 OFFSET 으로 밀어내고, 몸에서 조금 뜬 곳은 몸 쪽으로 반쯤 당긴다
   (몸은 그대로 두고 옷만 변형). 변형량은 이웃끼리 고르게 퍼뜨려 울퉁불퉁하지 않게 한다.
4) 가중치: 가장 가까운 몸 표면의 가중치를 그대로 받음 → 몸과 똑같이 움직임.
5) 숨김: 몸 정점에서 바깥(법선)으로 쏜 광선이 옷에 바로 닿으면 그 옷을 입을 때 숨김.
   몸의 정점 색(COLOR_0) 채널 k(R,G,B,A)에 k번째 옷의 숨김 여부를 넣는다 (옷은 4벌까지).
6) 굽 높은 신발이 필요하면 옷 메시 사용자 속성(glTF extras) heel_pitch·heel_toe·heel_lift 를 넣으면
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
UNDERWEAR_Z = 0.87      # 이 높이 아래의 속옷은 피부색으로 칠함 (짧은 반바지용)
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


def classify(arm, body):
    """정점마다 옷이면 True"""
    me = body.data
    V = world_verts(body)
    col = vertex_colors(body)
    neck_z = bone_head_z(arm, "J_Bip_C_Neck")
    head_z = bone_head_z(arm, "J_Bip_C_Head")
    # 피부 기준색: 볼·이마 (머리 뼈 높이 위쪽 얼굴 앞면 가운데)
    face = (np.abs(V[:, 0]) < 0.035) & (V[:, 2] > head_z + 0.0) & (V[:, 2] < head_z + 0.06)
    front = V[face, 1] > np.percentile(V[face, 1], 70) if face.sum() > 10 else None
    ref_cols = col[face][front] if front is not None else np.array([[0.97, 0.93, 0.9]])
    ref = np.median(ref_cols, axis=0)
    rb_ref = ref[0] - ref[2]
    br = col.mean(1)
    rb = col[:, 0] - col[:, 2]
    skin = (br > ref.mean() - 0.28) & (rb > rb_ref * 0.45) & (np.abs(col - ref).max(1) < 0.3)
    garment = ~skin
    garment &= V[:, 2] < neck_z + 0.04                         # 머리는 공통 몸 것을 씀
    # 목 근처 어둡고 붉은 갈색 = 늘어진 머리카락 (옷깃은 흰색이라 해당 없음)
    garment &= ~((V[:, 2] > neck_z - 0.1) & (br < 0.5))
    garment &= ~((V[:, 2] > neck_z - 0.15) & (br < 0.62) & (rb > 0.08))   # 갈색 머리카락
    # 가슴 위 아주 어두운 것도 머리카락으로 봄 (지금 복장 상의는 모두 밝은 색. 어두운 상의를 추가하면 DARK_TOP=1)
    if os.environ.get("DARK_TOP", "0") != "1":
        garment &= ~((V[:, 2] > neck_z - 0.25) & (br < 0.35))
        garment &= ~((V[:, 2] > neck_z - 0.2) & (br < 0.45))
    # 이웃 다수결로 얼룩 정리
    nb = neighbors(me)
    g = garment.astype(float)
    for _ in range(3):
        g = np.array([(g[i] * 2 + sum(g[j] for j in nb[i])) / (2 + len(nb[i])) for i in range(len(g))])
    garment = g > 0.5
    garment &= V[:, 2] < neck_z + 0.04
    # 옷 속 작은 피부 조각(스타킹·레깅스의 반짝이는 부분이 피부색으로 잡힌 것)은 옷으로 메움
    lab = islands(me, ~garment & (V[:, 2] < neck_z - 0.02))
    for k in range(lab.max() + 1):
        m = lab == k
        if m.sum() < 150:
            garment[m] = True
    # 작은 조각 버림
    lab = islands(me, garment)
    for k in range(lab.max() + 1):
        m = lab == k
        if m.sum() < 40:
            garment[m] = False
    print(f"  피부 기준색 {ref.round(3)}  옷 정점 {int(garment.sum())}/{len(V)}")
    return garment


def pad_texture(ob, px_pad=16):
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
    for _ in range(ERODE):
        core = core & np.roll(core, 1, 0) & np.roll(core, -1, 0) & np.roll(core, 1, 1) & np.roll(core, -1, 1)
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


def trim_underwear(body, z_max=UNDERWEAR_Z):
    """공통 몸 속옷(회색 반바지형)의 허벅지 부분을 피부색으로 칠함 → 짧은 반바지 밑으로 속옷이 비치지 않게"""
    from PIL import Image, ImageDraw
    me = body.data
    node = next(n for n in me.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    img = node.image
    W, H = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)
    col = vertex_colors(body)
    V = world_verts(body)
    br = col.mean(1)
    rb = col[:, 0] - col[:, 2]
    legs = (V[:, 2] < z_max + 0.05) & (V[:, 2] > 0.3)
    sk = legs & (rb > 0.04) & (br > 0.6)
    # 피부색 = 허벅지 피부 정점 텍스처 색의 중앙값 (선형)
    lin = col ** 2.2
    skin_ref = np.median(lin[sk], axis=0)
    under = (V[:, 2] < z_max) & (V[:, 2] > 0.5) & (rb < 0.035)
    mask = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mask)
    uv = me.uv_layers[0].data
    n = 0
    for p in me.polygons:
        if sum(under[i] for i in p.vertices) >= 2:
            d.polygon([(uv[l].uv.x * W, uv[l].uv.y * H) for l in p.loop_indices], fill=255)
            n += 1
    m = np.asarray(mask) > 0
    px[m, :3] = skin_ref
    img.pixels[:] = px.ravel()
    img.pack()
    print(f"[dress] 속옷 허벅지 부분 {n}면을 피부색으로")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    b_arm, b_body, b_lids = load(BASE_SRC, "B")
    b_arm.name = "Armature"
    b_body.name = b_body.data.name = "Body"
    if b_lids:
        b_lids.name = "Eyelids"
    dg = bpy.context.evaluated_depsgraph_get()
    BV = world_verts(b_body)
    b_polys = [tuple(p.vertices) for p in b_body.data.polygons]
    bvh = BVHTree.FromPolygons([Vector(v) for v in BV], b_polys)
    b_normals = np.array([tuple((b_body.matrix_world.to_3x3() @ v.normal).normalized()) for v in b_body.data.vertices])
    trim_underwear(b_body)
    base_tris = tri_count(b_body) + (tri_count(b_lids) if b_lids else 0)
    hide = np.zeros((len(BV), 4), np.float32)

    for k, (name, path) in enumerate(PAIRS):
        print(f"[dress] {name}: {path}")
        o_arm, o_body, o_lids = load(path, "O")
        mask = classify(o_arm, o_body)
        gar = extract(o_body, mask, f"Outfit_{name}")
        T = bone_maps(o_arm, b_arm)
        P = retarget(gar, T)
        P = fit(P, gar.data, bvh, OFFSET)
        Mi = gar.matrix_world.inverted()
        for v, p in zip(gar.data.vertices, P):
            v.co = Mi @ Vector(p)
        # 몸 뼈대에 붙이기
        mw = gar.matrix_world.copy()
        gar.parent = b_arm
        gar.matrix_world = mw
        for md in gar.modifiers:
            if md.type == "ARMATURE":
                md.object = b_arm
        transfer_weights(gar, b_body)
        # 폴리곤 한도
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
        # 몸 숨김: 바깥으로 쏜 광선이 옷에 닿는 정점
        GV = world_verts(gar)
        gbvh = BVHTree.FromPolygons([Vector(v) for v in GV], [tuple(p.vertices) for p in gar.data.polygons])
        hid = 0
        for i, (p, n) in enumerate(zip(BV, b_normals)):
            hit, hn, _fi, dist = gbvh.ray_cast(Vector(p) - Vector(n) * 0.002, Vector(n), HIDE_REACH)
            # 바로 위를 덮는 옷만 (반대편 다리의 옷 등에 닿은 것은 제외)
            covered = hit is not None and dist < HIDE_REACH and hn.dot(Vector(n)) > 0.3
            if not covered:
                # 몸이 옷보다 바깥으로 튀어나온 곳(예: 속옷 단이 레깅스보다 두꺼움): 안쪽으로 쏴서 옷에 닿으면 숨김
                hit2, hn2, _f2, dist2 = gbvh.ray_cast(Vector(p) + Vector(n) * 0.001, -Vector(n), HIDE_REACH)
                covered = hit2 is not None and hn2.dot(Vector(n)) > 0.3
            if covered:
                hide[i, k] = 1.0
                hid += 1
        print(f"  숨길 몸 정점 {hid}")
        # 복장 원본 지우기
        for o in (o_body, o_lids, o_arm):
            if o:
                bpy.data.objects.remove(o)

    ca = b_body.data.color_attributes.new("HIDE", "BYTE_COLOR", "POINT")
    for i, c in enumerate(hide):
        ca.data[i].color = tuple(c)
    b_body.data.color_attributes.active_color = ca
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
                              export_skins=True, export_morph=True, export_animations=False,
                              export_materials="EXPORT", export_image_format="AUTO", export_extras=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    print("[dress] 저장:", OUT)


if __name__ == "__main__":
    main()
