#!/bin/bash
# 캐릭터 모델 3종 다시 만들기 (복장마다 Meshy 한 덩어리 모델 + 오피스룩과 같은 뼈대)
# 사용: PY=<bpy 파이썬> tools/blender/build_characters.sh <작업 폴더>
#   원본: /mnt/project-files/bs/meshy/office_girl_hq_meshy_raw.glb (오피스룩)
#         /mnt/project-files/bs/outfits_v2/<복장>_raw.glb (사용자 그림 → Meshy 고품질 생성·1.9만 리메시·원본 그림 텍스처)
set -e
PY=${PY:-python}
SRC=${SRC:-/mnt/project-files/bs/outfits_v2}
OFFICE_RAW=${OFFICE_RAW:-/mnt/project-files/bs/meshy/office_girl_hq_meshy_raw.glb}
W=${1:-/tmp/build_chars}
D=$(cd "$(dirname "$0")" && pwd)
OUT=$D/../../assets/characters
mkdir -p "$W"
# 오피스룩: 리깅(손가락 포함) → 하이힐 안 발등 살색 → 스타킹색
$PY "$D/rig_meshy.py" "$OFFICE_RAW" "$W/office_rigged.glb"
$PY "$D/paint_feet.py" -- "$W/office_rigged.glb" "$OUT/office_girl.glb"
for n in tank_shorts tee_leggings; do
  # 리깅 → 뼈대를 오피스룩과 똑같이(모션 공유)
  STOCKINGS=0 AUTO_EYES=1 $PY "$D/rig_meshy.py" "$SRC/${n}_raw.glb" "$W/${n}_rigged.glb"
  $PY "$D/unify_skeleton.py" -- "$W/office_rigged.glb" "$W/${n}_rigged.glb" "$W/${n}_uni.glb"
  if [ "$n" = tee_leggings ]; then
    $PY "$D/tone_skin.py" -- "$W/${n}_uni.glb" "$OUT/outfit_${n}.glb" 1.06   # 레깅스 더 진하게
  else
    $PY -c "import bpy,sys; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=sys.argv[1]); bpy.ops.export_scene.gltf(filepath=sys.argv[2], export_format=\"GLB\", export_skins=True, export_morph=True, export_animations=False, export_image_format=\"JPEG\", export_jpeg_quality=92)" "$W/${n}_uni.glb" "$OUT/outfit_${n}.glb"   # 텍스처 JPEG 로
  fi
done
