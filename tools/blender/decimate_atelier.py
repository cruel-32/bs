"""Atelier v4 캐릭터 폴리곤 줄이기 (얼굴·눈·머리카락은 그대로, 몸·발·옷·안경·팔 위주).

사용:  python tools/blender/decimate_atelier.py <원본 GLB 폴더> <출력 폴더>
        (pip bpy 5.0.1, Python 3.11. 원본 = 사용자 Atelier_v4.zip 의 Atelier/Models)
블렌드셰이프(셰이프 키)가 있는 메시(눈·속눈썹·눈썹)는 줄이지 않는다.
"""
import bpy  # noqa: I001
import sys
import os

## 메시 이름 → 남길 비율
RATIO = {
    "Body_Upper": 0.40, "Body_Lower": 0.33, "Feet": 0.16,
    "Ivory_Top": 0.5, "Ivory_Bottom": 0.5,
    "Forearms": 0.5, "Face_Mid": 0.6,
    "Glasses_Frame": 0.4,
    "Office_Blouse": 0.33, "Office_Skirt_Hosiery": 0.45, "Office_Heels": 0.4,
    "Sport_Tank": 0.4, "Sport_Shorts": 0.3, "Sport_Slides": 0.25,
    "Active_Tee": 0.4, "Active_Leggings": 0.42, "Active_Sneakers": 0.25,
}
FILES = ["00_Common_Body_v4.glb", "01_Office_v4.glb", "02_Sport_v4.glb", "03_Active_v4.glb"]


def tris(me) -> int:
    return sum(len(p.vertices) - 2 for p in me.polygons)


def run(src: str, dst: str) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    total_before = total_after = 0
    # 가져오기가 뼈 표시용으로 만든 도형(Icosphere 등)은 지움: 원래 파일엔 없는 메시
    for ob in list(bpy.context.scene.objects):
        if ob.type == "MESH" and ob.name.startswith("Icosphere"):
            bpy.data.objects.remove(ob, do_unlink=True)
    for ob in bpy.context.scene.objects:
        if ob.type != "MESH":
            continue
        before = tris(ob.data)
        total_before += before
        r = RATIO.get(ob.name)
        if r and not ob.data.shape_keys:
            mod = ob.modifiers.new("decimate", "DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = r
            mod.use_collapse_triangulate = True
            bpy.context.view_layer.objects.active = ob
            # 뼈 변형(Armature)보다 먼저 적용되도록 맨 앞으로
            bpy.ops.object.modifier_move_to_index(modifier="decimate", index=0)
            bpy.ops.object.modifier_apply(modifier="decimate")
        after = tris(ob.data)
        total_after += after
        print(f"  {ob.name:24s} {before:6d} -> {after:6d}")
    print(f"  합계 {total_before} -> {total_after}")
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_skins=True, export_morph=True,
            export_animations=False, export_yup=True, export_apply=False,
            export_all_influences=True)   # 원본은 정점당 뼈 4개 넘게 씀


if __name__ == "__main__":
    src_dir, out_dir = sys.argv[1], sys.argv[2]
    os.makedirs(out_dir, exist_ok=True)
    for f in FILES:
        print("==", f)
        run(os.path.join(src_dir, f), os.path.join(out_dir, f))
