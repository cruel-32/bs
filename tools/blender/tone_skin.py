"""복장 모델 피부색을 공통 머리(오피스룩) 피부색으로 통일하고, 레깅스를 진하게 칠함.

사용: python tone_skin.py -- <in.glb> <out.glb> [LEGGINGS_TOP_Z]

- 재질 0번(복장)·Arms(공통 팔) 텍스처에서 피부 면을 찾아, 머리 목 피부 대표색으로 바꾼다.
  Meshy 텍스처의 분홍·흰 얼룩과 팔·몸 이음매 색 차이가 사라진다. 명암은 30%만 남김(셀 셰이더가 명암을 줌).
- LEGGINGS_TOP_Z 를 주면 그 높이 아래 복장 면(신발 제외)을 레깅스로 보고 더 진한 검정으로 칠한다
  (허벅지 안쪽 흰 얼룩 등 구멍처럼 보이던 곳 포함).
"""
import sys

import bpy
import numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
SRC, OUT = argv[:2]
LEG_TOP = float(argv[2]) if len(argv) > 2 else None
SHOE_Z = 0.12
SKIN_RB = 0.02
KEEP_SHADE = 0.3          # 피부 명암 남기는 비율
LEG_DARK = 0.72           # 레깅스 밝기 배율 (작을수록 진함)
LEG_SHADE = 1.3


def tex(mat):
    node = next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE")
    img = node.image
    W, H = img.size
    px = np.array(img.pixels[:], np.float32).reshape(H, W, 4)
    return img, px, W, H


def face_colors(me, M, mi, px, W, H):
    uv = me.uv_layers[0].data
    out = []
    for p in me.polygons:
        if p.material_index != mi:
            continue
        u, v = sum((uv[l].uv for l in p.loop_indices), Vector((0, 0))) / p.loop_total
        c = px[min(H - 1, max(0, int(v * H))), min(W - 1, max(0, int(u * W))), :3] ** (1 / 2.2)
        out.append((p, (M @ p.center), c))
    return out


def poly_mask(me, polys, W, H, grow=2):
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
    return c[0] - c[2] >= SKIN_RB and c.mean() > 0.55 and c[0] >= c[1]


def darken_legs(me, M, mat):
    """한 덩어리 모델용: 텍스처에서 무채색 어두운 픽셀(레깅스 원단)만 더 진하게.
    면 단위로 칠하면 Meshy UV 가 겹친 곳이 얼룩지므로 픽셀 색으로만 고른다(머리는 갈색이라 제외)."""
    img, px, W, H = tex(mat)
    s = px[:, :, :3] ** (1 / 2.2)
    L = s.mean(2)
    sat = s.max(2) - s.min(2)
    m = (L < 0.5) & (sat < 0.06)
    k = np.where(m, LEG_DARK * 0.75 + (1 - LEG_DARK * 0.75) * np.clip((L - 0.3) / 0.2, 0, 1) * 0, 1.0)
    s = s * k[:, :, None]
    px[:, :, :3] = s ** 2.2
    img.pixels[:] = px.ravel()
    img.pack()
    print(f"[tone_skin] 무채색 어두운 픽셀 {int(m.sum())}개 진하게 (x{LEG_DARK * 0.75:.2f})")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    ob = bpy.data.objects["Body"]
    me = ob.data
    M = ob.matrix_world
    mats = list(me.materials)
    i_out = 0
    i_head = 1
    i_arms = next((i for i, m in enumerate(mats) if m.name == "Arms"), None)

    if len(mats) == 1:            # 한 덩어리 모델(머리 공유 없음): 피부는 그대로, 레깅스만 진하게
        darken_legs(me, M, mats[0])
        export()
        return
    # 목표 피부색: 공통 머리의 목·턱 아래 피부
    img_h, px_h, Wh, Hh = tex(mats[i_head])
    hc = [c for p, w, c in face_colors(me, M, i_head, px_h, Wh, Hh) if 1.30 < w.z < 1.42 and is_skin(c)]
    target = np.median(np.array(hc), axis=0)
    print(f"[tone_skin] 목표 피부색 {np.round(target, 3)} (머리 목 면 {len(hc)}개)")

    for mi in [i_out] + ([i_arms] if i_arms is not None else []):
        img, px, W, H = tex(mats[mi])
        fc = face_colors(me, M, mi, px, W, H)
        skin_faces = [p for p, w, c in fc if is_skin(c) and w.z > (SHOE_Z if LEG_TOP is None else LEG_TOP)]
        m = poly_mask(me, skin_faces, W, H)
        cloth = [p for p, w, c in fc if not is_skin(c)]
        m &= ~poly_mask(me, cloth, W, H, grow=0)   # 옷 면 자리(반바지 등)는 피부색으로 칠하지 않음
        s = px[:, :, :3] ** (1 / 2.2)
        pix_skin = m & (s[:, :, 0] - s[:, :, 2] >= 0.0) & (s.mean(2) > 0.45)
        L = s.mean(2)
        Lm = np.median(L[pix_skin]) if pix_skin.any() else 1.0
        k = 1.0 + (L / Lm - 1.0) * KEEP_SHADE
        new = np.clip(target[None, None, :] * k[:, :, None], 0, 1)
        s[pix_skin] = new[pix_skin]
        if mi == i_out and LEG_TOP is not None:
            leg = [(p, c) for p, w, c in fc if SHOE_Z < w.z < LEG_TOP and not is_skin(c)
                   and (w.z < LEG_TOP - 0.1 or c.mean() < 0.7)]   # 허리 근처는 흰 상의 빼고
            dark = np.array([c for p, c in leg if c.mean() < 0.45])
            base = np.median(dark, axis=0) * LEG_DARK
            lm = poly_mask(me, [p for p, c in leg], W, H)
            Lleg = np.median(L[lm & (L < 0.45)])
            kk = np.where(L < 0.45, 1.0 + (L / Lleg - 1.0) * LEG_SHADE, 1.0)   # 밝은 얼룩은 평평하게 레깅스색
            s[lm] = np.clip(base[None, :] * kk[lm][:, None], 0, 1)
            print(f"[tone_skin] 레깅스 면 {len(leg)}개 → {np.round(base, 3)}")
        px[:, :, :3] = s ** 2.2
        img.pixels[:] = px.ravel()
        img.pack()
        print(f"[tone_skin] {mats[mi].name}: 피부 면 {len(skin_faces)}개 색 통일")

    export()


def export():
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
                              export_skins=True, export_morph=True, export_animations=False,
                              export_materials="EXPORT", export_image_format="JPEG", export_jpeg_quality=92)
    print("[tone_skin] 저장:", OUT)


if __name__ == "__main__":
    main()
