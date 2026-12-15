"""사용자 제공 캐릭터(Office·Dolphin·Leggings GLB, 같은 뼈 78개)를 게임용으로 손질한다.

사용: python process_hero.py <원본.glb> <저장.glb> <메시 이름 앞부분(예: Office_)>

- 뼈 이름을 VRoid 이름(J_Bip_*)으로 바꿈 → VrmGirl 의 코드 모션·손가락 주먹이 그대로 동작
  (꼬임·공유 뼈 *Twist*·*ShareBone* 은 부모를 따라가기만 함)
- 원본은 키 약 0.98m·앞 = -Y → 게임 기준(키 1.62m, VRoid 와 같은 앞 = +Y)으로 돌리고 키움
- 원본에 든 애니메이션 20개는 뺌 (크기를 키운 뒤엔 엉덩이 이동 값이 맞지 않고, 게임은 코드 모션을 씀)
- 텍스처 4096 → 2048 JPEG (모바일 메모리·웹 다운로드 크기)
"""
import sys

import bpy
from mathutils import Matrix

SRC, OUT, PREFIX = sys.argv[-3:]
HEIGHT = 1.62
TEX = 2048

SIDE = {"Thigh": "UpperLeg", "Calf": "LowerLeg", "Foot": "Foot", "ToeBase": "ToeBase",
        "Clavicle": "Shoulder", "Upperarm": "UpperArm", "Forearm": "LowerArm", "Hand": "Hand"}
FING = {"Thumb": "Thumb", "Index": "Index", "Mid": "Middle", "Ring": "Ring", "Pinky": "Little"}
CENTER = {"Hip": "J_Bip_C_Hips", "Waist": "J_Bip_C_Spine", "Spine01": "J_Bip_C_Chest",
          "Spine02": "J_Bip_C_UpperChest", "NeckTwist01": "J_Bip_C_Neck", "Head": "J_Bip_C_Head"}


def new_name(n):
    if n in CENTER:
        return CENTER[n]
    if n[:2] in ("L_", "R_"):
        s, rest = n[0], n[2:]
        if rest in SIDE:
            return f"J_Bip_{s}_{SIDE[rest]}"
        for k, v in FING.items():
            if rest.startswith(k) and rest[len(k):].isdigit():
                return f"J_Bip_{s}_{v}{rest[len(k):]}"
    return n


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
for o in list(bpy.data.objects):
    if o.type == "MESH" and o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
body = next(o for o in bpy.data.objects if o.type == "MESH")
for b in arm.data.bones:
    b.name = new_name(b.name)          # 정점 그룹 이름도 같이 바뀜
body.name = PREFIX + "Body"
body.data.name = PREFIX + "Body"
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
arm.animation_data_clear()

# 크기·방향: 발바닥 0, 키 HEIGHT, 앞 -Y → +Y (Z 축 180° 회전)
zs = [(body.matrix_world @ v.co).z for v in body.data.vertices]
k = HEIGHT / (max(zs) - min(zs))
arm.matrix_world = Matrix.Rotation(3.14159265, 4, "Z") @ Matrix.Scale(k, 4) @ Matrix.Translation((0, 0, -min(zs))) @ arm.matrix_world
bpy.context.view_layer.update()
bpy.ops.object.select_all(action="DESELECT")
for o in (arm, body):
    o.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

for i, im in enumerate(bpy.data.images):
    im.name = f"{PREFIX.lower()}tex{i}"   # 원본 이미지 이름(한글 등) 대신 단순한 이름
    if im.size[0] > TEX:
        im.scale(TEX, TEX)

tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
                          export_skins=True, export_morph=True, export_animations=False,
                          export_materials="EXPORT", export_image_format="JPEG", export_jpeg_quality=90)
print(f"[process_hero] {OUT} 키 {HEIGHT}m (x{k:.3f}) 삼각형 {tris}")
