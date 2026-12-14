#!/bin/bash
# 캐릭터 모델 3종 다시 만들기 (공통 뼈대·체형 + 공통 머리 + 공통 팔·손가락)
# 사용: PY=<bpy 파이썬> tools/blender/build_characters.sh <작업 폴더>
#   원본: /mnt/project-files/bs/outfits/<복장>_rigged.glb (rig_meshy.py 결과, office_rigged = 오피스룩)
#         /mnt/project-files/bs/base/base_body_rigged.glb (맨팔·손가락이 있는 공통 몸)
set -e
PY=${PY:-python}
SRC=${SRC:-/mnt/project-files/bs/outfits}
BASE=${BASE:-/mnt/project-files/bs/base/base_body_rigged.glb}
W=${1:-/tmp/build_chars}
D=$(cd "$(dirname "$0")" && pwd)
OUT=$D/../../assets/characters
mkdir -p "$W"
HEAD=$SRC/office_rigged.glb
# 오피스룩: 팔·손가락만 공통으로, 하이힐 안 발등 살색 → 스타킹색
$PY "$D/share_arms.py" "$BASE" "$HEAD" "$W/office_arms.glb"
$PY "$D/paint_feet.py" -- "$W/office_arms.glb" "$OUT/office_girl.glb"
for n in tank_shorts tee_leggings; do
  # 1) 뼈대를 오피스룩과 똑같이 → 2) 몸통·다리 체형을 오피스룩에 → 3) 오피스룩 머리 → 4) 공통 팔·손가락
  $PY "$D/unify_skeleton.py" -- "$HEAD" "$SRC/${n}_rigged.glb" "$W/${n}_uni.glb"
  $PY "$D/fit_body.py" -- "$HEAD" "$W/${n}_uni.glb" "$W/${n}_fit.glb"
  $PY "$D/share_head.py" "$HEAD" "$W/${n}_fit.glb" "$W/${n}_head.glb"
  $PY "$D/share_arms.py" "$BASE" "$W/${n}_head.glb" "$OUT/outfit_${n}.glb"
done
