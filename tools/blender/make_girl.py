"""BS 기본 캐릭터 생성기 (Blender 5.x 파이썬 / bpy 모듈)

검은 올림머리 + 안경 + 흰 셔츠 + 검은 플리츠 미니스커트 + 검정 스타킹 + 하이힐 차림의 오리지널 애니풍 캐릭터를
코드만으로 만들어 glTF(.glb)로 내보낸다. 특정 작품 캐릭터를 따라 하지 않은 오리지널 디자인.

- 뼈 이름은 VRoid 와 같은 J_Bip_* 를 써서 scripts/character/vrm_girl.gd 가 그대로 움직인다.
- 흔들림용 뼈: J_Sec_*_SideHair_*(옆머리), J_Sec_Skirt_*(치마) → Godot SpringBoneSimulator3D 로 흔든다.
- 표정 셰이프키: Fcl_EYE_Close(눈 감기), Fcl_EYE_Joy(웃는 눈), Fcl_MTH_A(입 벌림) — VRoid 이름과 같음.
- 모델 앞 = Blender +Y → glTF/Godot -Z.  키 약 1.60m (힐 포함).

사용:  python tools/blender/make_girl.py <출력.glb> [미리보기.png]
       (pip install bpy pillow numpy, Python 3.11)
"""
import math
import os
import sys
import tempfile

import bpy  # noqa: I001  (bpy 를 먼저 불러야 bmesh·mathutils 가 생김)
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from PIL import Image, ImageDraw, ImageFilter

OUT = sys.argv[1] if len(sys.argv) > 1 else "bs_girl.glb"
TEX_DIR = tempfile.mkdtemp(prefix="bs_girl_")   # 얼굴 텍스처는 glb 안에 들어가므로 임시 폴더에 그림

# ------------------------------------------------------------------ 색
SKIN = (0.99, 0.84, 0.77)
HAIR = (0.075, 0.07, 0.09)
SHIRT = (0.96, 0.96, 0.98)
SKIRT = (0.09, 0.09, 0.11)
STOCKING = (0.10, 0.09, 0.11)
SHOE = (0.05, 0.045, 0.055)
GLASSES = (0.20, 0.10, 0.12)
BUTTON = (0.85, 0.85, 0.88)
LIP = (0.90, 0.55, 0.55)

HEAD_C = Vector((0.0, 0.004, 1.462))      # 머리 중심
HEAD_R = Vector((0.104, 0.112, 0.124))    # 머리 반지름 (x 폭, y 깊이, z 높이)


def lin(c):
    """sRGB → 선형 (Blender 색 입력은 선형)"""
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def smoothstep(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def interp(table, x):
    """[(x, y), ...] 구간 선형 보간"""
    xs = [p[0] for p in table]
    ys = [p[1] for p in table]
    return float(np.interp(x, xs, ys))


# ------------------------------------------------------------------ 메시 도우미
def new_obj(name, verts, faces, mat=None, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.validate()
    if smooth:
        me.shade_smooth()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if mat:
        me.materials.append(mat)
    return ob


def bm_to_obj(name, bm, mat=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.shade_smooth()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if mat:
        me.materials.append(mat)
    return ob


def evaluated_copy(ob, name=None):
    """모디파이어를 적용한 결과로 오브젝트 메시를 바꾼다"""
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.clear()
    old = ob.data
    ob.data = me
    bpy.data.meshes.remove(old)
    if name:
        ob.name = name
        me.name = name
    return ob


def join(objs, name):
    """여러 오브젝트를 하나의 메시로 (재질 슬롯 유지)"""
    bm = bmesh.new()
    mats = []
    for ob in objs:
        me = ob.data
        tmp = bmesh.new()
        tmp.from_mesh(me)
        tmp.transform(ob.matrix_world)
        remap = []
        for m in me.materials:
            if m not in mats:
                mats.append(m)
            remap.append(mats.index(m))
        for f in tmp.faces:
            f.material_index = remap[f.material_index] if remap else 0
        me2 = bpy.data.meshes.new("tmp")
        tmp.to_mesh(me2)
        tmp.free()
        bm.from_mesh(me2)
        bpy.data.meshes.remove(me2)
    for ob in objs:
        bpy.data.objects.remove(ob)
    out = bm_to_obj(name, bm)
    for m in mats:
        out.data.materials.append(m)
    return out


def frame_along(points, side_hint):
    """경로 점마다 (접선 T, 옆 S, 위 U) 틀"""
    frames = []
    n = len(points)
    for i in range(n):
        a = points[max(i - 1, 0)]
        b = points[min(i + 1, n - 1)]
        t = (b - a).normalized()
        s = side_hint - t * side_hint.dot(t)
        if s.length < 1e-6:
            s = Vector((0, 1, 0)) - t * t.y
        s.normalize()
        u = t.cross(s).normalized()
        frames.append((t, s, u))
    return frames


def loft(points, radii, side_hint=Vector((1, 0, 0)), seg=24, cap=True, shape=None, offsets=None):
    """경로를 따라 타원 단면을 이어 붙인 관 (verts, faces).
    radii[i] = (옆 반지름, 위 반지름). shape(i, theta) → 반지름 배율. offsets[i] = 단면 중심 이동(Vector)"""
    frames = frame_along(points, side_hint)
    verts, faces = [], []
    for i, p in enumerate(points):
        t, s, u = frames[i]
        rs, ru = radii[i]
        c = p + (offsets[i] if offsets else Vector())
        for k in range(seg):
            th = 2 * math.pi * k / seg
            m = shape(i, th) if shape else 1.0
            verts.append(c + s * (math.cos(th) * rs * m) + u * (math.sin(th) * ru * m))
    n = len(points)
    for i in range(n - 1):
        for k in range(seg):
            a = i * seg + k
            b = i * seg + (k + 1) % seg
            faces.append((a, b, b + seg, a + seg))
    if cap:
        c0 = len(verts)
        verts.append(points[0] + (offsets[0] if offsets else Vector()))
        c1 = len(verts)
        verts.append(points[-1] + (offsets[-1] if offsets else Vector()))
        for k in range(seg):
            faces.append((c0, (k + 1) % seg, k))
            faces.append((c1, (n - 1) * seg + k, (n - 1) * seg + (k + 1) % seg))
    return verts, faces


def ellipsoid(center, radii, mat=None, name="ell", seg=24, rings=14, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    m = Matrix.Diagonal((radii[0], radii[1], radii[2], 1.0))
    if rot is not None:
        m = rot.to_4x4() @ m
    bm.transform(Matrix.Translation(center) @ m)
    return bm_to_obj(name, bm, mat)


def spline(ctrl, n):
    """카트멀-롬 곡선으로 제어점 사이를 n 개 점으로"""
    pts = [Vector(c) for c in ctrl]
    pts = [pts[0] * 2 - pts[1]] + pts + [pts[-1] * 2 - pts[-2]]
    out = []
    segs = len(pts) - 3
    for i in range(n):
        u = i / (n - 1) * segs
        k = min(int(u), segs - 1)
        t = u - k
        p0, p1, p2, p3 = pts[k], pts[k + 1], pts[k + 2], pts[k + 3]
        out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                          + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
    return out


def voxel_union(objs, name, voxel=0.005, smooth_iter=6, target_faces=None, mat=None):
    """겹친 부품을 복셀로 합쳐 매끈한 한 덩어리로 (관절 이음새 없이)"""
    ob = join(objs, name)
    r = ob.modifiers.new("remesh", "REMESH")
    r.mode = "VOXEL"
    r.voxel_size = voxel
    r.adaptivity = 0.0
    sm = ob.modifiers.new("smooth", "LAPLACIANSMOOTH")
    sm.iterations = smooth_iter
    sm.lambda_factor = 0.6
    sm.use_volume_preserve = True
    evaluated_copy(ob)
    if target_faces and len(ob.data.polygons) > target_faces:
        d = ob.modifiers.new("dec", "DECIMATE")
        d.ratio = target_faces / len(ob.data.polygons)
        evaluated_copy(ob)
    ob.data.materials.clear()
    if mat:
        ob.data.materials.append(mat)
    ob.data.shade_smooth()
    return ob


def mesh_bvh(ob):
    me = ob.data
    vs = [ob.matrix_world @ v.co for v in me.vertices]
    return BVHTree.FromPolygons(vs, [tuple(p.vertices) for p in me.polygons])


def push_out(ob, bvh, gap):
    """bvh 표면보다 안쪽(또는 gap 이내)에 있는 점을 표면 밖 gap 만큼으로 밀어낸다"""
    for v in ob.data.vertices:
        loc, nrm, _i, _d = bvh.find_nearest(v.co)
        if loc is None:
            continue
        if (v.co - loc).dot(nrm) < gap:
            v.co = loc + nrm * gap


# ------------------------------------------------------------------ 재질
def make_mat(name, color, tex=None, alpha=False, rough=0.8, cull=True):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*lin(color), 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    if tex:
        img = bpy.data.images.load(tex)
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = img
        node.interpolation = "Linear"
        nt.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha:
            nt.links.new(node.outputs["Alpha"], bsdf.inputs["Alpha"])
    if alpha:
        try:
            m.surface_render_method = "DITHERED"
        except Exception:
            pass
        m.blend_method = "CLIP" if hasattr(m, "blend_method") else None
    m.use_backface_culling = cull
    return m


# ------------------------------------------------------------------ 얼굴 텍스처 아틀라스 (1024², 알파)
# 영역 (픽셀, 좌상단 기준): 눈알 [0,0,512,512] / 위 속눈썹 [512,0,1024,256] / 눈썹 [512,256,1024,384]
#                           입 [512,384,768,512] / 볼 홍조 선 [768,384,1024,512] / 코 [0,512,128,640]
ATLAS = 1024
R_EYE = (0, 0, 512, 512)
R_LASH = (512, 0, 1024, 256)
LASH_ROWS = (40, 296)         # 속눈썹 영역이 눈알 좌표계에서 차지하는 행
R_BROW = (512, 256, 1024, 384)
R_MOUTH = (512, 384, 768, 512)
R_BLUSH = (768, 384, 1024, 512)
R_NOSE = (0, 512, 128, 640)

IRIS_TOP = (52, 40, 78)
IRIS_BOT = (150, 110, 190)
LASH_C = (34, 22, 30, 255)


def _upper_lid(x):
    """눈알 좌표계(512)에서 윗눈꺼풀 곡선 y"""
    return interp([(40, 268), (90, 175), (170, 118), (260, 100), (350, 112), (430, 150), (482, 205)], x)


def _lower_lid(x):
    return interp([(40, 268), (110, 360), (200, 410), (290, 418), (380, 380), (450, 300), (482, 205)], x)


def draw_atlas(path):
    S = 2  # 2배로 그린 뒤 줄여 계단 현상 줄임
    W = ATLAS * S
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))

    # --- 눈알 (흰자 + 홍채 + 동공 + 하이라이트), 눈꺼풀 모양으로 잘라냄
    eye = Image.new("RGBA", (512 * S, 512 * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(eye)
    poly = [(x * S, _upper_lid(x) * S) for x in range(40, 483, 4)] + \
           [(x * S, _lower_lid(x) * S) for x in range(482, 39, -4)]
    mask = Image.new("L", eye.size, 0)
    ImageDraw.Draw(mask).polygon(poly, fill=255)
    d.rectangle([0, 0, 512 * S, 512 * S], fill=(252, 250, 255, 255))
    # 흰자 위쪽 그늘
    shade = Image.new("RGBA", eye.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(shade)
    sd.polygon([(x * S, (_upper_lid(x) + 34) * S) for x in range(40, 483, 4)] +
               [(x * S, 0) for x in range(482, 39, -4)], fill=(196, 186, 222, 255))
    shade = shade.filter(ImageFilter.GaussianBlur(6 * S))
    eye.alpha_composite(shade)
    # 홍채: 세로 그라데이션 타원
    cx, cy, rx, ry = 262 * S, 268 * S, 118 * S, 150 * S
    iris = Image.new("RGBA", eye.size, (0, 0, 0, 0))
    grad = Image.new("RGBA", eye.size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(grad)
    for yy in range(cy - ry, cy + ry):
        t = (yy - (cy - ry)) / (2 * ry)
        t = t ** 1.4
        col = tuple(int(IRIS_TOP[i] * (1 - t) + IRIS_BOT[i] * t) for i in range(3)) + (255,)
        gd.line([(0, yy), (512 * S, yy)], fill=col)
    im = Image.new("L", eye.size, 0)
    ImageDraw.Draw(im).ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=255)
    iris.paste(grad, (0, 0), im)
    idr = ImageDraw.Draw(iris)
    idr.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], outline=(30, 20, 46, 255), width=7 * S)
    # 동공
    idr.ellipse([cx - 50 * S, cy - 62 * S, cx + 50 * S, cy + 62 * S], fill=(28, 18, 40, 255))
    # 홍채 아래쪽 반사광 (밝은 호)
    idr.chord([cx - 80 * S, cy + 20 * S, cx + 80 * S, cy + 130 * S], 20, 160, fill=(190, 160, 230, 255))
    eye.alpha_composite(iris)
    d = ImageDraw.Draw(eye)
    # 하이라이트
    d.ellipse([cx - 92 * S, cy - 118 * S, cx - 22 * S, cy - 40 * S], fill=(255, 255, 255, 255))
    d.ellipse([cx + 40 * S, cy + 50 * S, cx + 70 * S, cy + 82 * S], fill=(255, 255, 255, 235))
    # 아래 속눈썹 (바깥쪽 짧은 선)
    lower = [(x * S, (_lower_lid(x) - 2) * S) for x in range(300, 470, 4)]
    d.line(lower, fill=LASH_C, width=7 * S, joint="curve")
    eye.putalpha(Image.composite(eye.getchannel("A"), Image.new("L", eye.size, 0), mask))
    # 아래 속눈썹은 마스크 바깥에도 살짝 걸치도록 다시 그림
    d2 = ImageDraw.Draw(eye)
    d2.line(lower, fill=LASH_C, width=6 * S, joint="curve")
    img.paste(eye, (R_EYE[0] * S, R_EYE[1] * S))

    # --- 위 속눈썹 (두꺼운 선 + 바깥 꼬리)
    lash = Image.new("RGBA", (512 * S, 512 * S), (0, 0, 0, 0))
    ld = ImageDraw.Draw(lash)
    top = []
    for x in range(34, 490, 3):
        th = 6 + 20 * math.sin(min(max((x - 34) / 456, 0), 1) * math.pi) ** 0.6
        top.append((x, _upper_lid(x), th))
    for x, y, th in top:
        ld.ellipse([(x - th * 0.5) * S, (y - th) * S, (x + th * 0.5) * S, (y + 4) * S], fill=LASH_C)
    # 바깥 꼬리 (위로 살짝 뻗음)
    ld.polygon([(440 * S, 140 * S), (500 * S, 150 * S), (490 * S, 215 * S), (450 * S, 185 * S)], fill=LASH_C)
    ld.line([(470 * S, 170 * S), (505 * S, 140 * S)], fill=LASH_C, width=8 * S)
    # 쌍꺼풀 선
    ld.line([(x * S, (_upper_lid(x) - 34) * S) for x in range(150, 420, 4)], fill=(150, 95, 100, 255), width=4 * S)
    crop = lash.crop((0, LASH_ROWS[0] * S, 512 * S, LASH_ROWS[1] * S))
    img.paste(crop, (R_LASH[0] * S, R_LASH[1] * S))

    # --- 눈썹 (가늘고 끝이 얇아지는 호)
    brow = Image.new("RGBA", (512 * S, 128 * S), (0, 0, 0, 0))
    bd = ImageDraw.Draw(brow)
    for i in range(60):
        t = i / 59
        x = 40 + 430 * t
        y = 80 - 40 * math.sin(t * math.pi * 0.9 + 0.15)
        w = 16 * (1 - t) ** 0.7 + 3
        bd.ellipse([(x - w) * S, (y - w * 0.55) * S, (x + w) * S, (y + w * 0.55) * S], fill=(40, 30, 36, 255))
    img.paste(brow, (R_BROW[0] * S, R_BROW[1] * S))

    # --- 입 (작게 웃는 곡선 + 아랫입술 옅은 색)
    mouth = Image.new("RGBA", (256 * S, 128 * S), (0, 0, 0, 0))
    md = ImageDraw.Draw(mouth)
    md.chord([70 * S, 30 * S, 186 * S, 96 * S], 10, 170, fill=(205, 105, 110, 255))
    md.arc([60 * S, 0 * S, 196 * S, 70 * S], 25, 155, fill=(120, 50, 60, 255), width=7 * S)
    img.paste(mouth, (R_MOUTH[0] * S, R_MOUTH[1] * S))

    # --- 볼 홍조 (사선 세 줄, 불투명)
    blush = Image.new("RGBA", (256 * S, 128 * S), (0, 0, 0, 0))
    bl = ImageDraw.Draw(blush)
    for k in range(3):
        x0 = 70 + k * 45
        bl.line([(x0 * S, 90 * S), ((x0 + 30) * S, 40 * S)], fill=(240, 140, 150, 255), width=9 * S)
    img.paste(blush, (R_BLUSH[0] * S, R_BLUSH[1] * S))

    # --- 코 (작은 그늘 점)
    nose = Image.new("RGBA", (128 * S, 128 * S), (0, 0, 0, 0))
    ImageDraw.Draw(nose).line([(58 * S, 50 * S), (66 * S, 78 * S)], fill=(214, 150, 140, 255), width=7 * S)
    img.paste(nose, (R_NOSE[0] * S, R_NOSE[1] * S))

    img = img.resize((ATLAS, ATLAS), Image.LANCZOS)
    img.save(path)


# ------------------------------------------------------------------ 몸
# 관절 위치 (오른쪽 = +X, 왼쪽은 x 부호만 반대)
HIPS = Vector((0, 0, 0.88))
SPINE = Vector((0, 0, 0.96))
CHEST = Vector((0, 0, 1.07))
UCHEST = Vector((0, 0, 1.17))
NECK = Vector((0, -0.01, 1.30))
HEAD = Vector((0, -0.005, 1.365))
HEAD_TOP = Vector((0, 0, 1.59))
SHOULDER = Vector((0.025, -0.005, 1.27))
ARM_DIR = Vector((math.cos(math.radians(42)), 0, -math.sin(math.radians(42))))
UPARM = Vector((0.142, -0.01, 1.258))
ELBOW = UPARM + ARM_DIR * 0.235
WRIST = ELBOW + ARM_DIR * 0.215 + Vector((0, 0.012, 0))
HAND_TIP = WRIST + ARM_DIR * 0.13
UPLEG = Vector((0.083, 0.0, 0.835))
KNEE = Vector((0.078, 0.008, 0.47))
ANKLE = Vector((0.075, -0.018, 0.125))
BALL = Vector((0.075, 0.075, 0.018))
TOE = Vector((0.075, 0.135, 0.01))


HEAD_SCALE = 1.12   # 애니풍 비율: 머리(두상·얼굴·머리카락·안경)를 목 위 기준으로 키움
HEAD_PIVOT = Vector((0, -0.005, 1.335))


def head_scaled(p):
    return HEAD_PIVOT + (p - HEAD_PIVOT) * HEAD_SCALE


def scale_head_obj(ob):
    for v in ob.data.vertices:
        v.co = head_scaled(ob.matrix_world @ v.co)
    if ob.data.shape_keys:
        for kb in ob.data.shape_keys.key_blocks:
            for d in kb.data:
                d.co = head_scaled(d.co)


def mx(v, side):
    return Vector((v.x * side, v.y, v.z))


def torso_parts(extra=0.0, z0=0.74, z1=1.30, bust=True, name="torso"):
    """몸통 + 어깨 + 가슴. extra = 옷 두께만큼 키움"""
    zs = np.linspace(z0, z1, 26)
    tbl_rx = [(0.74, 0.125), (0.80, 0.148), (0.86, 0.150), (0.92, 0.112), (0.97, 0.100), (1.03, 0.106),
              (1.10, 0.114), (1.17, 0.118), (1.23, 0.120), (1.27, 0.098), (1.30, 0.050)]
    tbl_ry = [(0.74, 0.080), (0.80, 0.092), (0.86, 0.090), (0.92, 0.074), (0.97, 0.070), (1.03, 0.072),
              (1.10, 0.078), (1.17, 0.080), (1.23, 0.072), (1.27, 0.062), (1.30, 0.042)]
    tbl_oy = [(0.74, -0.012), (0.82, -0.016), (0.92, 0.0), (1.05, 0.0), (1.20, -0.008), (1.30, -0.01)]
    pts = [Vector((0, 0, z)) for z in zs]
    radii = [(interp(tbl_rx, z) + extra, interp(tbl_ry, z) + extra) for z in zs]
    offs = [Vector((0, interp(tbl_oy, z), 0)) for z in zs]

    def shape(i, th):
        # 엉덩이 뒤쪽을 조금 볼록하게, 앞은 평평하게
        z = zs[i]
        back = max(0.0, -math.sin(th))
        b = 0.10 * back * math.exp(-((z - 0.83) / 0.06) ** 2)
        return 1.0 + b

    # 단면 각도 0 = +X(옆), 90° = +Y(앞) 이 되게 side_hint=X, 위쪽 축 = T×S = Z×X = Y
    v, f = loft(pts, radii, Vector((1, 0, 0)), seg=32, shape=shape, offsets=offs)
    objs = [new_obj(name, v, f)]
    # 어깨 (목 → 위팔로 비스듬히 내려가는 승모근)
    for side in (1, -1):
        sp = spline([Vector((0.0, -0.012, 1.285)), mx(Vector((0.08, -0.012, 1.275)), side),
                     mx(UPARM + Vector((0.005, 0, 0.0)), side)], 8)
        rr = [(0.045 + extra, 0.040 + extra)] * 8
        v, f = loft(sp, rr, Vector((0, 1, 0)), seg=16)
        objs.append(new_obj("shoulder", v, f))
        if bust:
            c = Vector((0.052 * side, 0.058, 1.150))
            objs.append(ellipsoid(c, (0.058 + extra, 0.050 + extra, 0.056 + extra), name="bust",
                                  rot=Matrix.Rotation(math.radians(-8 * side), 3, "Z")))
    return objs


def arm_parts(side, extra=0.0, cuff=0.0, hand=True):
    pts = spline([mx(UPARM, side) - mx(ARM_DIR, side) * 0.02, mx(ELBOW, side), mx(WRIST, side)], 16)
    tbl = [(0.0, 0.043), (0.25, 0.040), (0.5, 0.032), (0.7, 0.033), (1.0, 0.024)]
    radii = []
    for i in range(len(pts)):
        t = i / (len(pts) - 1)
        r = interp(tbl, t) + extra + cuff * smoothstep(0.75, 1.0, t)
        radii.append((r, r * 0.92))
    v, f = loft(pts, radii, Vector((0, 1, 0)), seg=20)
    objs = [new_obj("arm", v, f)]
    if hand:
        d = mx(ARM_DIR, side)
        # 손바닥은 몸쪽(안쪽)을 보게: 납작한 축 = 팔 방향과 앞(Y)에 수직
        flat = d.cross(Vector((0, 1, 0))).normalized()
        fwd = Vector((0, 1, 0))
        rot = Matrix((d, fwd, flat)).transposed()
        objs.append(ellipsoid(mx(WRIST, side) + d * 0.045, (0.048, 0.034, 0.016), name="palm", rot=rot))
        # 손가락 묶음 (끝이 가늘어지는 덩어리)
        fp = [mx(WRIST, side) + d * 0.07, mx(WRIST, side) + d * 0.105, mx(WRIST, side) + d * 0.13]
        v, f = loft(fp, [(0.030, 0.012), (0.026, 0.011), (0.012, 0.008)], fwd, seg=14)
        objs.append(new_obj("fingers", v, f))
        # 엄지
        tp = [mx(WRIST, side) + d * 0.025 + fwd * 0.018, mx(WRIST, side) + d * 0.06 + fwd * 0.032,
              mx(WRIST, side) + d * 0.08 + fwd * 0.034]
        v, f = loft(tp, [(0.011, 0.011), (0.009, 0.009), (0.006, 0.006)], flat, seg=10)
        objs.append(new_obj("thumb", v, f))
    return objs


def leg_parts(side):
    pts = spline([mx(UPLEG + Vector((-0.012, 0, 0.03)), side), mx(UPLEG, side), mx(KNEE, side),
                  mx(ANKLE, side), mx(Vector((0.075, 0.02, 0.07)), side)], 30)
    tbl = [(0.0, 0.075), (0.06, 0.084), (0.35, 0.062), (0.48, 0.046), (0.55, 0.048), (0.66, 0.052),
           (0.86, 0.030), (0.93, 0.027), (1.0, 0.024)]
    radii = []
    offs = []
    for i in range(len(pts)):
        t = i / (len(pts) - 1)
        r = interp(tbl, t)
        radii.append((r, r * 0.97))
        # 종아리 뒤쪽 볼록
        offs.append(Vector((0, -0.008 * math.exp(-((t - 0.64) / 0.08) ** 2), 0)))
    v, f = loft(pts, radii, Vector((1, 0, 0)), seg=24, offsets=offs)
    return [new_obj("leg", v, f)]


def neck_part():
    pts = [Vector((0, -0.012, 1.24)), Vector((0, -0.012, 1.31)), Vector((0, -0.006, 1.40))]
    v, f = loft(pts, [(0.036, 0.034), (0.032, 0.031), (0.031, 0.030)], Vector((1, 0, 0)), seg=20)
    return [new_obj("neck", v, f)]


def shoe_parts(side):
    path = spline([Vector((0.075, -0.050, 0.110)), Vector((0.075, -0.020, 0.100)), Vector((0.075, 0.030, 0.062)),
                   Vector((0.075, 0.085, 0.020)), Vector((0.075, 0.150, 0.012))], 18)
    path = [mx(p, side) for p in path]
    tbl = [(0.0, (0.026, 0.030)), (0.2, (0.032, 0.034)), (0.5, (0.034, 0.026)), (0.75, (0.036, 0.020)),
           (0.92, (0.024, 0.014)), (1.0, (0.006, 0.006))]
    radii = []
    for i in range(len(path)):
        t = i / (len(path) - 1)
        a = interp([(p[0], p[1][0]) for p in tbl], t)
        b = interp([(p[0], p[1][1]) for p in tbl], t)
        radii.append((a, b))
    v, f = loft(path, radii, Vector((1, 0, 0)), seg=20)
    objs = [new_obj("shoe", v, f)]
    heel = [mx(Vector((0.075, -0.040, 0.095)), side), mx(Vector((0.075, -0.036, 0.04)), side),
            mx(Vector((0.075, -0.032, 0.004)), side)]
    v, f = loft(heel, [(0.014, 0.016), (0.007, 0.007), (0.005, 0.005)], Vector((1, 0, 0)), seg=12)
    objs.append(new_obj("heel", v, f))
    return objs


# ------------------------------------------------------------------ 머리(두상)
def head_mesh(scale=1.0, inflate=0.0, segs=(96, 48), floor_fn=None):
    """애니풍 두상: 구를 변형 (뾰족한 턱, 넓은 이마, 둥근 뒤통수). 반환: bmesh + 원래 단위구 좌표 목록
    floor_fn(수평각°) 를 주면 구의 위도를 [floor, 1] 로 다시 펴서, 아래 가장자리가 그 선을 매끈하게 따르는 껍데기를 만든다"""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs[0], v_segments=segs[1], radius=1.0)
    if floor_fn:
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -0.999], context="VERTS")
    units = []
    for v in bm.verts:
        u = v.co.copy()
        if floor_fn:
            phi = abs(math.degrees(math.atan2(u.x, u.y)))
            h = floor_fn(phi)
            z = h + (u.z + 1.0) * 0.5 * (1.0 - h)
            r = math.sqrt(max(0.0, 1 - z * z))
            hl = math.hypot(u.x, u.y) or 1.0
            u = Vector((u.x / hl * r, u.y / hl * r, z))
        units.append(u.copy())
        x, y, z = u
        # 아래 앞쪽(얼굴 아래)을 좁혀 V 턱
        low = smoothstep(0.05, -1.0, z)
        front = smoothstep(-0.3, 0.9, y)
        x *= 1.0 - 0.50 * low ** 1.1 * (0.35 + 0.65 * front)
        # 턱 끝을 앞·아래로
        z_ = z * (1.0 + 0.10 * low * front) * (0.93 if z < 0 else 1.0)
        y += 0.10 * low * front ** 2 * smoothstep(-0.2, -0.9, z)
        # 뒤통수 아래는 목 쪽으로 들어가게
        back = smoothstep(0.0, -0.9, y)
        y *= 1.0 - 0.18 * back * smoothstep(0.1, -0.8, z)
        # 얼굴 앞면을 살짝 평평하게
        y = y * (1.0 - 0.10 * front * smoothstep(-0.6, 0.3, z) * smoothstep(0.85, 0.3, z))
        # 볼
        x *= 1.0 + 0.04 * smoothstep(-0.6, -0.1, z) * smoothstep(-0.05, -0.1, z - 0.0) * front
        p = Vector((x * HEAD_R.x, y * HEAD_R.y, z_ * HEAD_R.z)) * scale
        p += Vector((x, y, z_)).normalized() * inflate
        v.co = HEAD_C + p
    return bm, units


# ------------------------------------------------------------------ 얼굴 패치 (텍스처 조각을 두상 표면에 붙임)
class Patcher:
    def __init__(self, head_ob):
        self.bvh = mesh_bvh(head_ob)
        self.verts, self.faces, self.uvs = [], [], []
        self.keys = {}   # 이름 → 정점별 좌표 목록 (셰이프키)

    def project(self, x, z, off):
        o = Vector((x, 0.5, z))
        hit, nrm, _i, _d = self.bvh.ray_cast(o, Vector((0, -1, 0)))
        if hit is None:
            hit, nrm, _i, _d = self.bvh.find_nearest(Vector((x, HEAD_C.y, z)))
        return hit + nrm * off

    def patch(self, cx, cz, w, h, rect, flip=False, off=0.0012, nx=10, nz=10, tilt=0.0, keys=None):
        """(cx,cz) 중심, w×h 크기 격자를 앞에서 두상에 투영. rect = 아틀라스 영역.
        keys = {이름: 함수(u, v) → (cx, cz, 배율 dx, dz)} 셰이프키용 변형"""
        base = len(self.verts)
        x0, y0, x1, y1 = rect

        def pos(u, v, k=None):
            px = (u - 0.5) * w
            pz = (v - 0.5) * h
            if k is not None:
                px, pz = k(u, v, px, pz)
            ct, st = math.cos(tilt), math.sin(tilt)
            px, pz = px * ct - pz * st, px * st + pz * ct
            return self.project(cx + px, cz + pz, off)

        for j in range(nz + 1):
            for i in range(nx + 1):
                u, v = i / nx, j / nz
                self.verts.append(pos(u, v))
                tu = (1 - u) if flip else u
                self.uvs.append(((x0 + (x1 - x0) * tu) / ATLAS, 1 - (y0 + (y1 - y0) * (1 - v)) / ATLAS))
                for name, k in (keys or {}).items():
                    self.keys.setdefault(name, {})[base + j * (nx + 1) + i] = pos(u, v, k)
        for j in range(nz):
            for i in range(nx):
                a = base + j * (nx + 1) + i
                self.faces.append((a, a + nx + 1, a + nx + 2, a + 1))

    def build(self, mat):
        me = bpy.data.meshes.new("FaceParts")
        me.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        uv = me.uv_layers.new(name="UVMap")
        for poly in me.polygons:
            for li in poly.loop_indices:
                uv.data[li].uv = self.uvs[me.loops[li].vertex_index]
        me.shade_smooth()
        ob = bpy.data.objects.new("FaceParts", me)
        bpy.context.scene.collection.objects.link(ob)
        me.materials.append(mat)
        ob.shape_key_add(name="Basis")
        for name, moved in self.keys.items():
            sk = ob.shape_key_add(name=name)
            for i, p in moved.items():
                sk.data[i].co = p
        return ob


# ------------------------------------------------------------------ 머리카락
def strand(path, width, thick, center=HEAD_C, seg=8, flat_dir=None):
    """머리카락 한 가닥: 경로를 따라 납작한 렌즈 단면, 끝은 뾰족. width/thick = t → 값 함수"""
    n = len(path)
    verts, faces = [], []
    for i, p in enumerate(path):
        t = i / (n - 1)
        a = path[max(i - 1, 0)]
        b = path[min(i + 1, n - 1)]
        tg = (b - a).normalized()
        out = (p - center).normalized() if flat_dir is None else flat_dir
        out = (out - tg * out.dot(tg)).normalized()
        side = tg.cross(out).normalized()
        w, th = width(t), thick(t)
        for k in range(seg):
            ang = 2 * math.pi * k / seg
            verts.append(p + side * (math.cos(ang) * w) + out * (math.sin(ang) * th))
    for i in range(n - 1):
        for k in range(seg):
            a = i * seg + k
            b = i * seg + (k + 1) % seg
            faces.append((a, a + seg, b + seg, b))
    c0 = len(verts)
    verts.append(path[0])
    c1 = len(verts)
    verts.append(path[-1])
    for k in range(seg):
        faces.append((c0, k, (k + 1) % seg))
        faces.append((c1, (n - 1) * seg + (k + 1) % seg, (n - 1) * seg + k))
    return verts, faces


def on_head(theta, phi, r=1.0):
    """두상 표면 근처 점: theta = 수평각(0=앞 +Y, +면 오른쪽 +X), phi = 높이각(0=적도, 90=정수리)"""
    th, ph = math.radians(theta), math.radians(phi)
    d = Vector((math.sin(th) * math.cos(ph), math.cos(th) * math.cos(ph), math.sin(ph)))
    return HEAD_C + Vector((d.x * HEAD_R.x, d.y * HEAD_R.y, d.z * HEAD_R.z)) * r


BUN_C = HEAD_C + Vector((0.0, -0.095, 0.115))


def hair_parts(mat):
    objs = []
    # 1) 두피를 덮는 머리 껍데기 (뒤로 넘겨 묶은 모양)
    hl = [(0, 0.50), (25, 0.48), (50, 0.40), (75, 0.22), (88, 0.12), (100, 0.10), (112, 0.02), (125, -0.30),
          (150, -0.52), (180, -0.58)]
    bm, units = head_mesh(scale=1.075, inflate=0.004, floor_fn=lambda phi: interp(hl, phi))
    cap = bm_to_obj("hair_cap", bm, mat)
    so = cap.modifiers.new("solid", "SOLIDIFY")
    so.thickness = 0.006
    so.offset = -1.0
    evaluated_copy(cap)
    objs.append(cap)

    # 2) 뒤로 넘어가는 결 가닥 (이마·옆머리 → 올림머리)
    for k in range(18):
        th = -165 + k * (330 / 17)
        start = interp(hl, abs(th))
        sphi = math.degrees(math.asin(max(-0.95, min(0.95, start)))) + 4
        ctrl = []
        for s in np.linspace(0, 1, 6):
            # 시작점에서 올림머리 쪽으로 머리 표면을 따라
            a = th * (1 - s) + (180 if th >= 0 else -180) * s ** 1.3
            p = sphi * (1 - s) + 48 * s
            q = on_head(a, p, 1.09 + 0.012 * math.sin(s * math.pi))
            ctrl.append(q.lerp(BUN_C, smoothstep(0.75, 1.0, s) * 0.6))
        path = spline(ctrl, 14)
        v, f = strand(path, lambda t: 0.016 * (0.3 + 0.7 * math.sin(min(t * 1.3, 1) * math.pi * 0.5 + 0.2)),
                      lambda t: 0.0045)
        objs.append(new_obj("flow", v, f, mat))

    # 3) 올림머리 (꼰 경단): 심 + 나선 가닥
    axis = (BUN_C - HEAD_C).normalized()
    objs.append(ellipsoid(BUN_C, (0.060, 0.054, 0.056), mat, "bun_core",
                          rot=Vector((0, 0, 1)).rotation_difference(axis).to_matrix()))
    ref = Vector((1, 0, 0))
    e1 = (ref - axis * ref.dot(axis)).normalized()
    e2 = axis.cross(e1)
    for twist in range(3):
        pts = []
        for i in range(40):
            t = i / 39
            a = twist * 2.094 + t * 2 * math.pi * 1.15
            r = 0.060 * (1 - 0.65 * t)
            h = 0.016 + 0.022 * t
            pts.append(BUN_C + (e1 * math.cos(a) + e2 * math.sin(a)) * r + axis * h)
        v, f = strand(pts, lambda t: 0.020 * (1 - 0.5 * t), lambda t: 0.012 * (1 - 0.4 * t), center=BUN_C)
        objs.append(new_obj("bun", v, f, mat))

    # 4) 앞머리 (옆가르마로 비스듬히 흘러내림)
    bangs = [  # (시작 theta, 끝 theta, 끝 높이각, 길이 배율, 폭)
        (-28, -2, 18, 1.0, 0.020), (-15, 12, 16, 1.0, 0.022), (-2, 26, 17, 1.0, 0.021),
        (10, 40, 20, 0.9, 0.019), (22, 55, 14, 0.9, 0.018), (-40, -30, 14, 0.8, 0.016),
    ]
    for th0, th1, ph1, _l, w in bangs:
        ctrl = []
        for s in np.linspace(0, 1, 5):
            a = th0 + (th1 - th0) * s ** 1.2
            p = 68 * (1 - s) + ph1 * s
            ctrl.append(on_head(a, p, 1.10 + 0.04 * math.sin(s * math.pi) - 0.02 * s))
        path = spline(ctrl, 14)
        v, f = strand(path, lambda t, w=w: w * math.sin(min(t, 0.999) * math.pi * 0.5 + 0.6) * (1 - t) ** 0.6 + 0.001,
                      lambda t: 0.006 * (1 - 0.6 * t))
        objs.append(new_obj("bang", v, f, mat))
    return objs


def side_lock_paths():
    """얼굴 양옆으로 늘어진 잔머리 (흔들림 뼈가 붙음)"""
    out = []
    for side in (1, -1):
        ctrl = [on_head(60 * side, 32, 1.08), on_head(66 * side, 10, 1.10), on_head(66 * side, -12, 1.11),
                on_head(62 * side, -32, 1.11), on_head(58 * side, -48, 1.10)]
        out.append((side, [head_scaled(p) for p in spline(ctrl, 16)]))
    return out


# ------------------------------------------------------------------ 안경
def glasses_parts(mat):
    objs = []
    W, H, R = 0.060, 0.040, 0.010    # 렌즈 폭·높이·모서리 반지름
    ez = 1.437                       # 눈 높이
    for side in (1, -1):
        cx = 0.044 * side
        loop = []
        for i in range(48):
            a = 2 * math.pi * i / 48
            # 둥근 사각형 (슈퍼타원)
            c, s = math.cos(a), math.sin(a)
            x = (W / 2) * math.copysign(abs(c) ** 0.45, c)
            z = (H / 2) * math.copysign(abs(s) ** 0.45, s)
            # 윗변이 살짝 두꺼워 보이게 위쪽을 바깥으로
            gx = cx + x
            y = HEAD_C.y + HEAD_R.y * 1.02 + 0.010 - 0.30 * gx * gx / 0.01 * 0.01 - 0.35 * abs(gx) ** 2
            loop.append(Vector((gx, y - 2.2 * gx * gx, ez + z)))
        loop.append(loop[0])
        loop.append(loop[1])
        v, f = loft(loop, [(0.0022, 0.0022)] * len(loop), Vector((0, 1, 0)), seg=8, cap=False)
        objs.append(new_obj("rim", v, f, mat))
        # 다리 (관자놀이 → 귀 위)
        outer = max(loop, key=lambda q: q.x * side)
        tp = spline([outer, Vector((0.100 * side, outer.y - 0.04, ez + 0.006)),
                     Vector((0.108 * side, -0.02, ez + 0.004)), Vector((0.106 * side, -0.05, ez - 0.012))], 12)
        v, f = loft(tp, [(0.0024, 0.0024)] * len(tp), Vector((0, 0, 1)), seg=8)
        objs.append(new_obj("temple", v, f, mat))
    # 코받침 다리
    a = Vector((-0.044 + 0.031, 0, 0))
    yb = HEAD_C.y + HEAD_R.y * 1.02 + 0.010 - 0.0004
    bridge = spline([Vector((-0.014, yb, ez + 0.010)), Vector((0, yb + 0.004, ez + 0.014)), Vector((0.014, yb, ez + 0.010))], 8)
    v, f = loft(bridge, [(0.0022, 0.0022)] * 8, Vector((0, 1, 0)), seg=8)
    objs.append(new_obj("bridge", v, f, mat))
    return objs


# ------------------------------------------------------------------ 옷
def skirt_obj(mat, shirt_bvh):
    zs = np.linspace(0.945, 0.70, 14)
    N = 24  # 주름 수
    seg = N * 4
    pts = [Vector((0, -0.010, z)) for z in zs]
    radii = []
    for z in zs:
        t = (0.945 - z) / 0.245
        radii.append((0.125 + 0.11 * t ** 0.8, 0.095 + 0.095 * t ** 0.8))

    def shape(i, th):
        t = i / (len(zs) - 1)
        tri = abs(((th * N / (2 * math.pi)) % 1.0) * 2 - 1)   # 0..1 삼각파
        return 1.0 + (0.004 + 0.045 * t) * (tri - 0.5)

    v, f = loft(pts, radii, Vector((1, 0, 0)), seg=seg, cap=False, shape=shape)
    sk = new_obj("Skirt", v, f, mat, smooth=False)
    push_out(sk, shirt_bvh, 0.004)
    so = sk.modifiers.new("solid", "SOLIDIFY")
    so.thickness = 0.004
    so.offset = -1.0
    evaluated_copy(sk)
    # 허리 밴드
    bp = [Vector((0, -0.010, 0.955)), Vector((0, -0.010, 0.925))]
    v, f = loft(bp, [(0.127, 0.097), (0.130, 0.100)], Vector((1, 0, 0)), seg=48, cap=False)
    band = new_obj("band", v, f, mat)
    push_out(band, shirt_bvh, 0.006)
    so = band.modifiers.new("solid", "SOLIDIFY")
    so.thickness = 0.006
    evaluated_copy(band)
    return join([sk, band], "Skirt")


def collar_obj(mat, shirt_bvh):
    """셔츠 깃: 목둘레 띠 + 앞으로 뾰족하게 내려오는 날개"""
    objs = []
    # 목 띠
    gap = 0.22
    nu, nv = 40, 3
    verts, faces = [], []
    for j in range(nv + 1):
        z = 1.265 + 0.050 * j / nv
        for i in range(nu + 1):
            a = gap + (2 * math.pi - 2 * gap) * i / nu
            verts.append(Vector((math.sin(a) * 0.044, -0.012 + math.cos(a) * 0.043, z)))
    for j in range(nv):
        for i in range(nu):
            k = j * (nu + 1) + i
            faces.append((k, k + 1, k + nu + 2, k + nu + 1))
    band = new_obj("collar_band", verts, faces, mat)
    # 날개: 띠 위 가장자리에서 바깥·아래로 접혀 내려옴
    verts, faces = [], []
    nv = 4
    for j in range(nv + 1):
        s = j / nv
        for i in range(nu + 1):
            a = gap * 0.6 + (2 * math.pi - 1.2 * gap) * i / nu
            frontness = max(0.0, math.cos(a)) ** 3
            r = 0.047 + s * (0.034 + 0.040 * frontness)
            z = 1.312 - s * (0.042 + 0.055 * frontness)
            aa = a - math.copysign(0.18 * s * frontness, math.sin(a))
            verts.append(Vector((math.sin(aa) * r, -0.012 + math.cos(aa) * r * 1.02, z)))
    for j in range(nv):
        for i in range(nu):
            k = j * (nu + 1) + i
            faces.append((k, k + 1, k + nu + 2, k + nu + 1))
    wing = new_obj("collar_wing", verts, faces, mat)
    push_out(wing, shirt_bvh, 0.005)
    for ob, th in ((band, 0.004), (wing, 0.004)):
        so = ob.modifiers.new("solid", "SOLIDIFY")
        so.thickness = th
        evaluated_copy(ob)
    objs += [band, wing]
    return objs


def buttons(mat, shirt_bvh):
    objs = []
    for z in (1.205, 1.135, 1.065, 0.995):
        hit, nrm, _i, _d = shirt_bvh.ray_cast(Vector((0, 0.5, z)), Vector((0, -1, 0)))
        if hit is None:
            continue
        c = hit + nrm * 0.002
        rot = Vector((0, 0, 1)).rotation_difference(nrm).to_matrix()
        objs.append(ellipsoid(c, (0.0055, 0.0055, 0.0022), mat, "button", seg=12, rings=6, rot=rot))
    return objs


# ------------------------------------------------------------------ 뼈대
def make_armature():
    arm_data = bpy.data.armatures.new("Armature")
    arm = bpy.data.objects.new("Armature", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones
    bones = {}

    def add(name, head, tail, parent=None, connect=False):
        b = eb.new(name)
        b.head, b.tail = head, tail
        if parent:
            b.parent = bones[parent]
            b.use_connect = connect
        bones[name] = b
        return b

    add("Root", Vector((0, 0, 0)), Vector((0, 0, 0.1)))
    add("J_Bip_C_Hips", HIPS, SPINE, "Root")
    add("J_Bip_C_Spine", SPINE, CHEST, "J_Bip_C_Hips")
    add("J_Bip_C_Chest", CHEST, UCHEST, "J_Bip_C_Spine")
    add("J_Bip_C_UpperChest", UCHEST, NECK, "J_Bip_C_Chest")
    add("J_Bip_C_Neck", NECK, HEAD, "J_Bip_C_UpperChest")
    add("J_Bip_C_Head", HEAD, head_scaled(HEAD_TOP), "J_Bip_C_Neck")
    for side, s in ((1, "R"), (-1, "L")):
        add(f"J_Bip_{s}_Shoulder", mx(SHOULDER, side), mx(UPARM, side), "J_Bip_C_UpperChest")
        add(f"J_Bip_{s}_UpperArm", mx(UPARM, side), mx(ELBOW, side), f"J_Bip_{s}_Shoulder")
        add(f"J_Bip_{s}_LowerArm", mx(ELBOW, side), mx(WRIST, side), f"J_Bip_{s}_UpperArm")
        add(f"J_Bip_{s}_Hand", mx(WRIST, side), mx(HAND_TIP, side), f"J_Bip_{s}_LowerArm")
        add(f"J_Bip_{s}_UpperLeg", mx(UPLEG, side), mx(KNEE, side), "J_Bip_C_Hips")
        add(f"J_Bip_{s}_LowerLeg", mx(KNEE, side), mx(ANKLE, side), f"J_Bip_{s}_UpperLeg")
        add(f"J_Bip_{s}_Foot", mx(ANKLE, side), mx(BALL, side), f"J_Bip_{s}_LowerLeg")
        add(f"J_Bip_{s}_ToeBase", mx(BALL, side), mx(TOE, side), f"J_Bip_{s}_Foot")
    # 옆머리 흔들림 뼈
    for side, path in side_lock_paths():
        s = "R" if side > 0 else "L"
        idx = [0, 5, 10, 15]
        prev = "J_Bip_C_Head"
        for k in range(3):
            nm = f"J_Sec_{s}_SideHair_{k}"
            add(nm, path[idx[k]], path[idx[k + 1]], prev, connect=k > 0)
            prev = nm
    # 치마 흔들림 뼈 (8 줄 × 2 마디)
    for k in range(8):
        a = 2 * math.pi * k / 8
        d = Vector((math.sin(a), math.cos(a), 0))
        p0 = Vector((0, -0.010, 0.93)) + Vector((d.x * 0.125, d.y * 0.095, 0))
        p1 = Vector((0, -0.010, 0.82)) + Vector((d.x * 0.17, d.y * 0.135, 0))
        p2 = Vector((0, -0.010, 0.70)) + Vector((d.x * 0.222, d.y * 0.177, 0))
        add(f"J_Sec_Skirt_{k}_0", p0, p1, "J_Bip_C_Hips")
        add(f"J_Sec_Skirt_{k}_1", p1, p2, f"J_Sec_Skirt_{k}_0", connect=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


# ------------------------------------------------------------------ 스키닝 (뼈 선분까지 거리로 가중치)
def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length, t


BODY_BONES = None


def body_bones():
    global BODY_BONES
    if BODY_BONES:
        return BODY_BONES
    L = [("J_Bip_C_Hips", HIPS + Vector((0, 0, -0.08)), SPINE, 0.11, 0),
         ("J_Bip_C_Spine", SPINE, CHEST, 0.10, 0),
         ("J_Bip_C_Chest", CHEST, UCHEST, 0.11, 0),
         ("J_Bip_C_UpperChest", UCHEST, NECK + Vector((0, 0, -0.03)), 0.11, 0),
         ("J_Bip_C_Neck", NECK + Vector((0, 0, -0.03)), HEAD, 0.033, 0),
         ("J_Bip_C_Head", HEAD, HEAD_TOP, 0.10, 0)]
    for side, s in ((1, "R"), (-1, "L")):
        L += [(f"J_Bip_{s}_Shoulder", mx(SHOULDER, side) + Vector((0.03 * side, 0, 0)), mx(UPARM, side), 0.045, side),
              (f"J_Bip_{s}_UpperArm", mx(UPARM, side), mx(ELBOW, side), 0.040, side),
              (f"J_Bip_{s}_LowerArm", mx(ELBOW, side), mx(WRIST, side), 0.030, side),
              (f"J_Bip_{s}_Hand", mx(WRIST, side), mx(HAND_TIP, side), 0.02, side),
              (f"J_Bip_{s}_UpperLeg", mx(UPLEG, side), mx(KNEE, side), 0.075, side),
              (f"J_Bip_{s}_LowerLeg", mx(KNEE, side), mx(ANKLE, side), 0.045, side),
              (f"J_Bip_{s}_Foot", mx(ANKLE, side), mx(BALL, side), 0.025, side),
              (f"J_Bip_{s}_ToeBase", mx(BALL, side), mx(TOE, side), 0.015, side)]
    BODY_BONES = L
    return L


def body_weights(p):
    cand = []
    for name, a, b, r, side in body_bones():
        if side and p.x * side < -0.02:
            continue
        d, t = seg_dist(p, a, b)
        de = d - r
        mult = 1.0
        if "Leg" in name or "Foot" in name or "Toe" in name:
            mult = smoothstep(0.93, 0.80, p.z) if "UpperLeg" in name else 1.0
            if p.z > 0.93:
                continue
        if "Arm" in name or "Hand" in name:
            if abs(p.x) < 0.11:
                continue
            mult = smoothstep(0.11, 0.16, abs(p.x)) if "UpperArm" in name else 1.0
        if name == "J_Bip_C_Head" and p.z < 1.33:
            continue
        if "Shoulder" in name and abs(p.x) < 0.04:
            continue
        cand.append((name, de, mult))
    if not cand:
        return {"J_Bip_C_Hips": 1.0}
    dmin = min(c[1] for c in cand)
    ws = {}
    for name, de, mult in cand:
        w = math.exp(-(de - dmin) / 0.018) * mult
        if w > 0.02:
            ws[name] = w
    top = sorted(ws.items(), key=lambda kv: -kv[1])[:4]
    tot = sum(w for _, w in top) or 1.0
    return {k: w / tot for k, w in top}


def assign(ob, fn):
    groups = {}
    for v in ob.data.vertices:
        p = ob.matrix_world @ v.co
        for name, w in fn(p, v.index).items():
            if name not in groups:
                groups[name] = ob.vertex_groups.get(name) or ob.vertex_groups.new(name=name)
            groups[name].add([v.index], w, "REPLACE")


def skirt_weights(p, _i):
    a = math.atan2(p.x, p.y) % (2 * math.pi)
    f = a / (2 * math.pi / 8)
    k0 = int(f) % 8
    k1 = (k0 + 1) % 8
    s = f - int(f)
    t = min(max((0.935 - p.z) / 0.235, 0.0), 1.0)
    w_h = smoothstep(0.12, 0.0, t)
    w_0 = (1 - w_h) * (1 - smoothstep(0.35, 0.75, t))
    w_1 = (1 - w_h) * smoothstep(0.35, 0.75, t)
    out = {"J_Bip_C_Hips": w_h}
    for k, ks in ((k0, 1 - s), (k1, s)):
        out[f"J_Sec_Skirt_{k}_0"] = out.get(f"J_Sec_Skirt_{k}_0", 0) + w_0 * ks
        out[f"J_Sec_Skirt_{k}_1"] = out.get(f"J_Sec_Skirt_{k}_1", 0) + w_1 * ks
    top = sorted(out.items(), key=lambda kv: -kv[1])[:4]   # glTF 는 정점당 뼈 4개까지
    tot = sum(w for _, w in top) or 1.0
    return {k: w / tot for k, w in top if w > 0.001}


def side_lock_objs(mat):
    objs = []
    for side, path in side_lock_paths():
        s = "R" if side > 0 else "L"
        v, f = strand(path, lambda t: 0.017 * (1 - t) ** 0.6 + 0.002, lambda t: 0.005 * (1 - 0.5 * t))
        ob = new_obj(f"side_{s}", v, f, mat)
        n = len(path)
        seg = 8

        def fn(p, i, s=s, n=n, seg=seg):
            if i >= n * seg:
                t = 0.0 if i == n * seg else 1.0
            else:
                t = (i // seg) / (n - 1)
            # 마디 경계: 0, 1/3, 2/3
            u = t * 3
            k = min(int(u), 2)
            fr = u - k
            out = {}
            if k == 0 and fr < 0.4:
                out["J_Bip_C_Head"] = 1 - fr / 0.4
            names = [f"J_Sec_{s}_SideHair_{j}" for j in range(3)]
            out[names[k]] = out.get(names[k], 0) + (1 - out.get("J_Bip_C_Head", 0))
            return out

        assign(ob, fn)
        objs.append(ob)
    return objs


# ------------------------------------------------------------------ 조립
def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(TEX_DIR, exist_ok=True)
    atlas_path = os.path.join(TEX_DIR, "bs_girl_face.png")
    draw_atlas(atlas_path)

    m_skin = make_mat("Skin", SKIN)
    m_stock = make_mat("Stocking", STOCKING)
    m_hair = make_mat("Hair", HAIR, rough=0.5)
    m_shirt = make_mat("Shirt", SHIRT)
    m_skirt = make_mat("Skirt", SKIRT)
    m_shoe = make_mat("Shoe", SHOE, rough=0.25)
    m_glass = make_mat("Glasses", GLASSES, rough=0.3)
    m_button = make_mat("Button", BUTTON)
    m_face = make_mat("FaceParts", (1, 1, 1), tex=atlas_path, alpha=True)

    # --- 몸: 목·팔·손·다리를 복셀로 합침 (몸통은 옷 안이라 얇게 남김)
    parts = neck_part() + torso_parts(extra=-0.006, z0=0.74, z1=1.30)
    for side in (1, -1):
        parts += arm_parts(side) + leg_parts(side)
    body = voxel_union(parts, "Body", voxel=0.0045, smooth_iter=8, target_faces=14000, mat=m_skin)
    body.data.materials.append(m_stock)
    for poly in body.data.polygons:
        c = poly.center
        if c.z < 0.935 and abs(c.x) < 0.30:
            poly.material_index = 1
    # 옷에 완전히 덮이는 몸통·팔 위쪽 면은 지움 (옷 뚫고 나오는 것 방지)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    kill = []
    for f in bm.faces:
        c = f.calc_center_median()
        r_neck = math.hypot(c.x, c.y + 0.012)
        torso = 0.95 < c.z < 1.255 and abs(c.x) < 0.16
        upper_arm = c.z > 0.97 and abs(c.x) >= 0.16 and (c - Vector((math.copysign(WRIST.x, c.x), WRIST.y, WRIST.z))).length > 0.06 \
            and (c.z > WRIST.z + 0.03)
        if (torso and not (c.z > 1.22 and r_neck < 0.05)) or upper_arm:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(body.data)
    bm.free()

    # --- 두상 + 귀
    hb, _u = head_mesh()
    head = bm_to_obj("Head", hb, m_skin)
    ears = [ellipsoid(Vector((0.101 * s, -0.008, 1.444)), (0.012, 0.024, 0.034), m_skin, "ear",
                      rot=Matrix.Rotation(math.radians(-14 * s), 3, "Z")) for s in (1, -1)]

    # --- 얼굴 패치
    P = Patcher(head)
    EYE_W, EYE_H = 0.050, 0.056
    lash_h = EYE_H * (LASH_ROWS[1] - LASH_ROWS[0]) / 512
    lash_dz = EYE_H * (0.5 - (LASH_ROWS[0] + LASH_ROWS[1]) / 2 / 512)
    closed_v = 1 - 330 / 512                     # 눈 감았을 때 선 높이 (눈알 좌표 v)
    for side in (1, -1):
        cx, cz = 0.041 * side, 1.434
        tilt = math.radians(4) * side * -1

        def eyeball_close(u, v, px, pz):
            return px * 0.96, (closed_v - 0.5) * EYE_H

        def eyeball_joy(u, v, px, pz):
            return px * 0.96, (closed_v - 0.45) * EYE_H

        P.patch(cx, cz, EYE_W, EYE_H, R_EYE, flip=side < 0, tilt=tilt, off=0.0010,
                keys={"Fcl_EYE_Close": eyeball_close, "Fcl_EYE_Joy": eyeball_joy})
        # 속눈썹: 눈알 위쪽에 겹침. 감으면 아래로 내려와 ‿ 모양, 웃으면 ^ 모양
        drop = EYE_H * ((330 - 150) / 512)

        def lash_close(u, v, px, pz):
            return px * 0.94, pz * 0.6 - drop + 0.010 * (2 * u - 1) ** 2

        def lash_joy(u, v, px, pz):
            return px * 0.92, pz * 0.6 - drop * 0.8 - 0.006 * (2 * u - 1) ** 2

        P.patch(cx, cz + lash_dz, EYE_W, lash_h, R_LASH, flip=side < 0, tilt=tilt, off=0.0016, nz=6,
                keys={"Fcl_EYE_Close": lash_close, "Fcl_EYE_Joy": lash_joy})
        # 눈썹 (웃으면 살짝 올라감)
        P.patch(0.044 * side, 1.482, 0.050, 0.0125, R_BROW, flip=side < 0, tilt=math.radians(-6) * side, nz=2,
                keys={"Fcl_EYE_Joy": lambda u, v, px, pz: (px, pz + 0.003)})
        # 볼 홍조
        P.patch(0.060 * side, 1.402, 0.026, 0.013, R_BLUSH, flip=side < 0, nz=2, nx=4)
    P.patch(0.0, 1.380, 0.024, 0.012, R_MOUTH, nz=4, nx=8,
            keys={"Fcl_MTH_A": lambda u, v, px, pz: (px * 0.85, pz * 2.2 - 0.002),
                  "Fcl_EYE_Joy": lambda u, v, px, pz: (px * 1.1, pz * 1.2)})
    P.patch(0.0, 1.404, 0.008, 0.008, R_NOSE, nz=2, nx=2, off=0.0008)
    face = P.build(m_face)

    # --- 머리카락
    hair = join(hair_parts(m_hair), "Hair")
    locks = side_lock_objs(m_hair)

    # --- 안경
    glasses = join(glasses_parts(m_glass), "Glasses")

    # --- 셔츠 (몸통 + 소매, 몸보다 살짝 크게)
    sparts = torso_parts(extra=0.010, z0=0.905, z1=1.285)
    for side in (1, -1):
        sparts += arm_parts(side, extra=0.010, cuff=0.004, hand=False)
    shirt = voxel_union(sparts, "Shirt", voxel=0.005, smooth_iter=6, target_faces=9000, mat=m_shirt)
    # 목 구멍과 소매 끝을 열어 둠
    bm = bmesh.new()
    bm.from_mesh(shirt.data)
    kill = [f for f in bm.faces
            if (f.calc_center_median().z > 1.262 and math.hypot(f.calc_center_median().x, f.calc_center_median().y + 0.012) < 0.040)]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(shirt.data)
    bm.free()
    s_bvh = mesh_bvh(shirt)
    collar = join(collar_obj(m_shirt, s_bvh) + buttons(m_button, s_bvh), "Collar")
    shirt = join([shirt, collar], "Shirt")
    s_bvh = mesh_bvh(shirt)

    skirt = skirt_obj(m_skirt, s_bvh)
    shoes = voxel_union(shoe_parts(1) + shoe_parts(-1), "Shoes", voxel=0.003, smooth_iter=4, target_faces=4000, mat=m_shoe)

    # --- 뼈대 + 가중치
    arm = make_armature()

    def bw(p, _i):
        return body_weights(p)

    for ob in (body, shirt, shoes):
        assign(ob, bw)
    head_only = lambda p, _i: {"J_Bip_C_Head": 1.0}
    head_all = join([head] + ears, "Head")
    for ob in (head_all, face, hair, glasses):
        scale_head_obj(ob)
    for ob in (head_all, face, hair, glasses):
        assign(ob, head_only)
    assign(skirt, skirt_weights)

    meshes = [body, head_all, face, hair, glasses, shirt, skirt, shoes] + locks
    for ob in meshes:
        ob.parent = arm
        md = ob.modifiers.new("Armature", "ARMATURE")
        md.object = arm
    # 셰이프키가 있는 FaceParts 는 따로 둠 (glTF 모프 타깃)

    # --- 내보내기
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(
        filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
        export_skins=True, export_morph=True, export_animations=False,
        export_materials="EXPORT", export_image_format="AUTO",
    )
    print("[make_girl] 저장:", OUT, "정점 수:", sum(len(o.data.vertices) for o in meshes))
    if len(sys.argv) > 2:
        bpy.ops.wm.save_as_mainfile(filepath=sys.argv[2])


if __name__ == "__main__" and not os.environ.get("NO_MAIN"):
    main()
