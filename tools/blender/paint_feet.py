"""스타킹 복장의 신발 안쪽 발등에 남은 살색을 스타킹 색으로 칠함.

사용: python paint_feet.py <in.glb> <out.glb>

Meshy 오피스룩 모델은 스타킹이 발목 아래에서 들쭉날쭉 끝나서, 하이힐 앞 트임 사이로
발등·발끝이 살색으로 보인다. 발목 아래(ANKLE_Z) 피부색 면을 정강이 스타킹 대표색으로 칠한다.
"""
import sys

import bpy
import numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
SRC, OUT = argv[:2]
ANKLE_Z = 0.13      # 이 높이 아래가 발
SHIN = (0.18, 0.40)  # 스타킹 대표색을 뽑을 정강이 높이


def main():
    from PIL import Image, ImageDraw
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    ob = bpy.data.objects["Body"]
    me = ob.data
    M = ob.matrix_world
    mat = me.materials[0]
    img = next(n.image for n in mat.node_tree.nodes if n.type == "TEX_IMAGE")
    W, H = img.size
    px = np.array(img.pixels[:], np.float32).reshape(H, W, 4)
    uv = me.uv_layers[0].data

    def col(p):
        u, v = sum((uv[l].uv for l in p.loop_indices), Vector((0, 0))) / p.loop_total
        return px[min(H - 1, max(0, int(v * H))), min(W - 1, max(0, int(u * W))), :3] ** (1 / 2.2)

    shin, feet = [], []
    for p in me.polygons:
        if p.material_index != 0:
            continue
        z = (M @ p.center).z
        c = col(p)
        if SHIN[0] < z < SHIN[1]:
            shin.append(c)
        elif z < ANKLE_Z and c.mean() > 0.55 and c[0] - c[2] > 0.03:   # 밝은 살색
            feet.append(p)
    stock = np.median(np.array(shin), axis=0)
    mask = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mask)
    for p in feet:
        d.polygon([(uv[l].uv.x * W, uv[l].uv.y * H) for l in p.loop_indices], fill=255, outline=255)
    m = np.asarray(mask) > 0
    for _ in range(2):
        m = m | np.roll(m, 1, 0) | np.roll(m, -1, 0) | np.roll(m, 1, 1) | np.roll(m, -1, 1)
    px[m, :3] = stock ** 2.2
    img.pixels[:] = px.ravel()
    img.pack()
    print(f"[paint_feet] 발 살색 면 {len(feet)}개를 스타킹색 {np.round(stock, 2)} 으로 칠함")
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
                              export_skins=True, export_morph=True, export_animations=False,
                              export_materials="EXPORT", export_image_format="JPEG", export_jpeg_quality=92)


if __name__ == "__main__":
    main()
