"""복장 모델의 뼈대를 기준 모델(오피스룩) 뼈대와 똑같이 맞춤.

사용: python unify_skeleton.py <기준.glb> <복장.glb> <out.glb>

- 뼈마다 '복장 기본 자세 → 기준 기본 자세' 변환을 구해서(팔다리는 길이도 맞춤),
  메시 정점을 그 뼈 가중치대로 옮긴다(선형 블렌드 스키닝과 같은 계산).
- 그 다음 뼈의 위치·방향(head, tail, roll)을 기준 모델 값으로 바꾼다.
- 결과: 모든 복장이 같은 뼈대를 쓰므로 모션 하나로 똑같이 움직이고,
  공통 머리·팔을 이어 붙일 때 이음매 위치가 맞는다.
"""
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
REF, SRC, OUT = argv[:3]

SMOOTH_ITERS = 40   # 이동량 다듬기 횟수
STRETCH = ("UpperArm", "LowerArm", "UpperLeg", "LowerLeg")   # 길이까지 맞추는 뼈


def load(path, tag):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        o.name = f"{tag}_{o.name}"
    arm = next(o for o in new if o.type == "ARMATURE")
    meshes = [o for o in new if o.type == "MESH"]
    return new, arm, meshes


def bone_T(ra, sa):
    """뼈 이름 → 월드 공간 변환 (복장 기본 자세 → 기준 기본 자세)"""
    T = {}
    for b in sa.data.bones:
        r = ra.data.bones.get(b.name)
        if r is None:
            continue
        Ms = sa.matrix_world @ b.matrix_local
        Mr = ra.matrix_world @ r.matrix_local
        S = Matrix.Identity(4)
        if any(k in b.name for k in STRETCH) and b.length > 1e-4:
            S[1][1] = r.length / b.length
        T[b.name] = Mr @ S @ Ms.inverted()
    # 기준에 없는 뼈(흔들림 뼈 등)는 가장 가까운 조상의 변환을 따름
    for b in sa.data.bones:
        if b.name in T:
            continue
        p = b.parent
        while p is not None and p.name not in T:
            p = p.parent
        T[b.name] = T[p.name] if p is not None else Matrix.Identity(4)
    return T


def skin_move(ob, sa, T):
    M = ob.matrix_world
    Mi = M.inverted()
    names = {g.index: g.name for g in ob.vertex_groups}

    def mv(v, co):
        acc = Vector((0, 0, 0))
        tot = 0.0
        p = M @ co
        for g in v.groups:
            n = names.get(g.group)
            if n in T and g.weight > 0:
                acc += (T[n] @ p) * g.weight
                tot += g.weight
        return Mi @ (acc / tot) if tot > 1e-6 else co.copy()

    me = ob.data
    n = len(me.vertices)
    old = np.array([tuple(M @ v.co) for v in me.vertices])
    new = np.array([tuple(M @ mv(v, v.co)) for v in me.vertices])
    # 관절 근처 가중치 경계에서 면이 찢어지지 않게 이동량을 이웃끼리 부드럽게 섞음
    # (뼈마다 변환이 다르면 무릎·팔꿈치 같은 곳에서 갈라짐)
    d = new - old
    e = np.array([tuple(ed.vertices) for ed in me.edges], dtype=np.int64).reshape(-1, 2)
    # UV 이음매로 갈라진 같은 위치 정점들은 한 점으로 묶어서 함께 움직임(안 그러면 금이 감)
    _, grp = np.unique(np.round(old / 1e-4).astype(np.int64), axis=0, return_inverse=True)
    grp = grp.ravel()
    gcnt = np.bincount(grp).astype(np.float64)[:, None]
    def weld(x):
        acc = np.zeros((len(gcnt), 3))
        np.add.at(acc, grp, x)
        return (acc / gcnt)[grp]
    d = weld(d)
    deg = np.bincount(e.ravel(), minlength=n).astype(np.float64)[:, None]
    for _ in range(SMOOTH_ITERS):
        acc = np.zeros_like(d)
        np.add.at(acc, e[:, 0], d[e[:, 1]])
        np.add.at(acc, e[:, 1], d[e[:, 0]])
        has = deg[:, 0] > 0
        d[has] = 0.5 * d[has] + 0.5 * acc[has] / deg[has]
        d = weld(d)
    keys = me.shape_keys.key_blocks if me.shape_keys else []
    for kb in keys:
        for i, dd in enumerate(kb.data):
            dd.co = Mi @ (M @ dd.co + Vector(d[i]))
    for i, v in enumerate(me.vertices):
        v.co = Mi @ Vector(old[i] + d[i])


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rnew, ra, _ = load(REF, "R")
    snew, sa, smeshes = load(SRC, "S")
    T = bone_T(ra, sa)
    for ob in smeshes:
        skin_move(ob, sa, T)

    # 기준 뼈 값 읽기 (월드 → 복장 뼈대 로컬)
    bpy.context.view_layer.objects.active = ra
    bpy.ops.object.mode_set(mode="EDIT")
    Ri = sa.matrix_world.inverted() @ ra.matrix_world
    ref = {e.name: (Ri @ e.head, Ri @ e.tail, e.roll) for e in ra.data.edit_bones}
    bpy.ops.object.mode_set(mode="OBJECT")

    bpy.context.view_layer.objects.active = sa
    bpy.ops.object.mode_set(mode="EDIT")
    Mi = sa.matrix_world.inverted()
    Mw = sa.matrix_world
    moved = 0
    for e in sa.data.edit_bones:
        if e.name in ref:
            e.head, e.tail, e.roll = ref[e.name]
            moved += 1
        else:   # 기준에 없는 뼈: 조상 변환 그대로 따라감
            t = T[e.name]
            h, tl = Mi @ (t @ (Mw @ e.head)), Mi @ (t @ (Mw @ e.tail))
            e.head, e.tail = h, tl
    bpy.ops.object.mode_set(mode="OBJECT")
    print(f"[unify] 뼈 {moved}/{len(sa.data.bones)}개를 기준 뼈대로 맞춤")

    for o in rnew:
        bpy.data.objects.remove(o, do_unlink=True)
    for o in snew:
        if o.name.startswith("S_"):
            o.name = o.name[2:]
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
                              export_skins=True, export_morph=True, export_animations=False,
                              export_materials="EXPORT", export_image_format="AUTO")
    print("[unify] 저장:", OUT)


if __name__ == "__main__":
    main()
