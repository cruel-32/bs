"""Meshy 고블린(리깅 + 동작 glb 여러 개)을 게임용 glb 하나로 합친다.

사용: python build_goblin.py <리깅 glb> <출력 glb> 이름=동작.glb [이름=동작.glb ...]
  (bpy 5.0 venv. 스크립트 이름이 inspect.py·cycles.py 면 bpy 가 깨짐)
- 동작마다 액션 이름을 '이름' 으로 바꿔 리깅 모델의 뼈대에 붙인다 (Godot AnimationPlayer 에서 그 이름으로 재생).
- 텍스처는 1024 JPEG 로 줄인다 (원본은 동작 파일마다 12MB).
"""
import bpy, sys, os

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
src, out = argv[0], argv[1]
pairs = [a.split("=", 1) for a in argv[2:]]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
keep = set(bpy.data.objects)
for a in list(bpy.data.actions):
	bpy.data.actions.remove(a)

actions = []
for name, path in pairs:
	before = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=path)
	new = set(bpy.data.objects) - before
	a2 = [o for o in new if o.type == "ARMATURE"][0]
	act = a2.animation_data.action
	act.name = name
	act.use_fake_user = True
	actions.append(act)
	for o in new:
		bpy.data.objects.remove(o, do_unlink=True)

# NLA 트랙마다 액션 하나 (glTF 내보내기에서 각각 애니메이션이 됨)
arm.animation_data_create()
for act in actions:
	tr = arm.animation_data.nla_tracks.new()
	tr.name = act.name
	st = tr.strips.new(act.name, int(act.frame_range[0]), act)
	tr.mute = True
arm.animation_data.action = None

for img in bpy.data.images:
	if img.size[0] > 1024:
		img.scale(1024, 1024)

bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animation_mode="NLA_TRACKS",
	export_image_format="JPEG", export_jpeg_quality=85, export_yup=True)
print("saved", out, os.path.getsize(out), [a.name for a in actions])
