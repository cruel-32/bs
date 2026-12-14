# 캐릭터 모델 넣는 곳

VRoid Studio(무료)에서 만든 캐릭터를 **VRM 으로 내보내** 이 폴더에 넣으면, 게임이 임시 캐릭터 대신 그 모델을 씁니다.

1. VRoid Studio → 촬영·내보내기 → VRM 내보내기 (VRM 0.0 / 1.0 둘 다 됨)
2. 파일을 `characters/` 에 복사 (예: `characters/girl.vrm`). 파일이 여러 개면 이름순 첫 번째를 씀
3. Godot 에디터로 프로젝트를 열면 자동으로 가져옴 (`addons/vrm_import` 플러그인이 켜져 있어야 함)
4. F5 로 실행

- 재질은 게임 안에서 spw 툰 조명(`shaders/toon_tex.gdshader`)과 외곽선으로 바뀝니다.
- 걷기·달리기·점프는 휴머노이드 뼈를 코드로 움직여 연출합니다 (`scripts/character/vrm_girl.gd`). 머리카락·치마 흔들림(스프링 본)과 표정은 아직 없습니다.
- `.vrm` 대신 `.glb` 로 이름을 바꿔 넣어도 됩니다 (VRoid 뼈 이름으로 찾음).
- 모델 파일은 `.gitignore` 로 저장소에 올라가지 않습니다. 올리려면 `.gitignore` 의 `characters/*` 줄을 고치세요.
