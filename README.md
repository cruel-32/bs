# 검스의 전설 (BS, 프로토타입)

**검스의 전설** (Legendary Black Stocking, 줄여서 BS = 블랙스타킹. 임시 제목)
원신풍 애니 그래픽에 B급 코미디를 섞은 3D 액션 RPG. 싱글 플레이. 주인공은 **김진아** (칭호 "검은 비단의 구원자").
Godot 4.7.1, Forward+.

- 다운로드 페이지: https://bs.cloudish.cloud (모바일 = Android APK, PC = 웹 체험판·Windows)
- 웹 체험판: https://bs.cloudish.cloud/play/

## 지금 들어 있는 것
- **필드**: 중앙 평지 → 언덕 → 눈 덮인 산맥으로 둘러싸인 [4,096m 필드와 바람꽃 마을](docs/design/07_월드.md), 풀·나무·바위·유적. 북쪽에 걸어 들어가는 **동굴** (햇빛 드는 입구 → 깜깜한 굽은 통로 → 등불 켜진 안쪽 방, 들어갈수록 화면 조명이 바뀜)
- **주인공 김진아**: 사용자 제공 3D 모델, 복장 3벌 (오피스룩·나시+돌핀팬츠·흰티+레깅스, O 키로 바꾸기). 무릎·고관절·팔 보정 셰이프키를 뼈 각도로 구동
- **움직임**: 걷기·달리기는 Meshy 모션캡처(Quick Walk, Run_03)를 캐릭터 뼈로 옮겨 60fps 로 재생. 걷기 1.4m/s·달리기 3.6m/s (발이 미끄러지지 않는 속도)
- **전투 (테스트 버전)**: 발차기 4타 콤보, 홀드 링크 스킬 5개, 가드·퍼펙트 가드, 격투 게임식 프레임 데이터와 캔슬, 타격감 연출(히트스톱·발광·밀림·불꽃·피해 숫자), 시험용 고블린
- **HUD**: 초상화·HP·SP·EXP, 퀘스트 판·전투 기록, 미니맵·세계 지도(M)·12곳 발견 기록, 스킬 카드(쿨타임), 아이템 칸, 적 이름판. 경험치·레벨·아이템·메뉴·지도는 아직 빈 칸
- **게임 내 업데이트**: Windows·Android 는 바뀐 파일만 받아 다시 시작하면 적용, 웹은 새로고침

아직 없는 것: 스토리·프롤로그, 레벨업·스킬 트리·아이템, 정식 적과 보스. 기획 결정은 [기획 문서 목차](docs/README.md) 를 따릅니다.

## 그래픽
- **히어로툰 UI** · [폰트·자간·외곽선·HUD 배치와 화면 검수 방법](docs/hero_toon_ui.md)
- **캐릭터**: 셀 애니풍 셰이더 (`shaders/toon_char.gdshader`). 밝은 면·중간·그늘 3단, 그늘은 검게 빼지 않고 따뜻한 분홍빛 색을 곱함, 빛 받는 쪽 림 라이트. 텍스처의 손그림 명암을 살림. 검정 스타킹은 비치는 전용 셰이더 (`shaders/stocking.gdshader`)
- **배경**: 툰 조명 (`toon_light.gdshaderinc`, 2단 명암·푸른 그림자·림) + 뒤집은 껍질 외곽선 (화면 기준 2.2px), 노이즈 풀색 → 경사면 바위 → 고지대 눈 지형, 바람에 흔들리고 플레이어 주변은 눕는 풀, 흐르는 구름 하늘
- **화면**: 필믹 톤맵, 채도 1.32·대비 1.24로 또렷하고 진한 색감, 옅은 안개·대기 원근, 블룸, SSAO·볼류메트릭 안개(높음 품질)
- **카메라**: 땅·나무에 막히지 않음. 시야를 가리는 소품은 비쳐 보이게 (`shaders/see_through.gdshaderinc`)
- **그래픽 품질**: 환경 변수 `AA_QUALITY` (1 낮음·2 보통·3 높음, 기본 PC 3 / 웹·모바일 2)

## 실행
Godot 4.7.1 로 프로젝트를 열고 F5.

| 입력 | 동작 |
|---|---|
| WASD / 방향키 | 이동 (카메라 기준). 같은 방향을 빠르게 두 번 = 달리기 |
| 좌클릭 / J | 공격. 연타 = 발차기 4타 (오른발 하이킥 → 왼발 뒤돌려차기 → 오른발 상단 돌려차기 → 왼발 점프 돌려차기) |
| 공격 누를 때 방향키 | 그 방향(카메라 기준)으로 돌아서 참 |
| 좌클릭 누른 채 커맨드 | 홀드 링크 기술 (넘패드 표기, 5 = 방향키 뗌): 1 돌진 858, 2 찍기 252, 3 후리기 454, 4 추적 656, 5 회오리 236. 0.5초 안에 입력. 방향 하나만으론 안 나감 |
| Space | 가드: 누르는 순간 0.4초 동안만 가드(패링처럼, 처음 0.15초에 맞으면 퍼펙트 가드), 그 뒤 강제로 풀림 |
| Shift | 대시 2.5m (무적 없음, 첫 대시 중 한 번 더 = 두 번째 대시, 쿨타임 2초). 방향키 없으면 뒤로, 공격 중엔 상대를 본 채로 |
| 1 / 회복 카드 | 회복 포션 사용 (HP +80) |
| 공격 후딜레이 안에 다시 공격 | 다음 타. 후딜레이가 끝난 뒤 누르면 다시 1타 (모든 공격 같음) |
| Tab | PC 조작 모드 바꾸기: 키보드+마우스(위 표 그대로) ↔ 키보드 모드(쿼터뷰 고정 시야, J 공격, K 가드, 마우스 안 씀). 고른 모드는 기억함 |
| 1 ~ 3 | 아이템 칸 (아직 아이템 없음) |
| 스킬·아이템 카드 클릭 또는 터치 | 지상에서 정면으로 스킬 사용. 아이템은 준비 중 안내 표시. PC에서는 Esc로 커서를 표시 |
| O | 복장 바꾸기 |
| G | 시험용 고블린 한 마리 소환 |
| 마우스 | 카메라 회전 (화면 클릭하면 마우스 잠금, Esc 로 풀기). 휠 = 줌 (가까울수록 얼굴 높이). 오른쪽 버튼은 시야 조절용으로 비워 둠 |
| 터치 (폰·태블릿) | 왼쪽 아래 이동 조이스틱, 나머지 화면 드래그 = 카메라, 공격·방어 버튼 (공격을 누른 채 끌면 방향 입력, 제자리로 돌아오거나 손가락을 떼면 중립) |

공격마다 선딜·판정·후딜과 캔슬 창(다음 타·홀드 링크·가드)을 초 단위로 정해 둡니다 (`scripts/combat/moves.gd`). 전체 빠르기는 `Moves.SPEED`(지금 0.7)로 한 번에 조절합니다. 모션은 이 시간에 맞춰 구간별로 빠르기를 바꿔 재생하므로 모션을 바꿔도 규칙은 그대로입니다.

## 구조
| 경로 | 내용 |
|---|---|
| `scenes/main.tscn` | 시작 장면 (`scripts/world/field.gd`) |
| `scripts/world/field.gd` | 하늘·조명·지형·풀·나무·바위·유적·동굴 만들고 플레이어 배치, 동굴 안 화면 조명 전환 |
| `scripts/world/cave.gd` | 북쪽 동굴 (CSG 로 깎은 뒤 노이즈로 찌그러뜨린 로우폴리 바위, 구역별 어둠) |
| `scripts/world/terrain.gd` `grass.gd` `toon.gd` `procedural.gd` `water.gd` `shapes.gd` | 지형·풀·툰 재질·로우폴리 바위·물·기본 도형 |
| `scripts/world/shader_globals.gd` | 전역 셰이더 값 (실행 시 등록. `project.godot` 을 고치면 업데이트가 전체 설치로 바뀌므로 여기에 둠) |
| `shaders/` | 캐릭터 `toon_char`·`toon_tex`·`stocking`, 배경 `toon`·`toon_light`·`outline`·`terrain`·`sky`·`grass`·`water`, `see_through` |
| `scripts/player/player.gd` | 3인칭 카메라(스프링 암), 걷기·달리기·가드 이동 |
| `scripts/character/atelier_girl.gd` | 주인공 모델·복장 3벌 (`assets/characters/hero/`, `tools/blender/process_hero.py` 로 가공) |
| `scripts/character/vrm_girl.gd` | 휴머노이드 뼈 애니메이션 (모션캡처 걸음·코드 동작·보정 셰이프키·흔들림 뼈·눈 깜빡임) |
| `scripts/character/gait_data.gd` | 걷기·달리기 모션캡처 (`tools/blender/retarget_gait.py` → `tools/gait_to_gd.py`) |
| `scripts/character/move_data.gd` `motion_clips.gd` | 킥·스킬·가드 모션캡처 표 (`tools/blender/retarget_move.py` → `tools/move_to_gd.py`), 코드로 만든 동작 |
| `scripts/character/placeholder_girl.gd` | 모델이 없을 때 쓰는 임시 도형 캐릭터 |
| `scripts/combat/hero_combat.gd` `moves.gd` | 주인공 전투: 평타·홀드 링크·가드 링크·캔슬·맞는 판정·CC, 기술 표 |
| `scripts/combat/guard_shield.gd` | 가드 방패 이펙트 (막으면 마나 실드, 퍼펙트는 금빛 폭발) |
| `scripts/combat/hit_fx.gd` `trail.gd` | 타격감 연출 (발광·불꽃·충격파·피해 숫자·발 궤적) |
| `scripts/combat/goblin.gd` | 시험용 적 고블린 (Meshy 모델 `assets/enemies/goblin/`, `tools/blender/build_goblin.py`) |
| `scripts/ui/combat_hud.gd` | 게임 화면 HUD (그림 `assets/ui/hud/`) |
| `scripts/ui/touch_controls.gd` | 터치 조작 (터치 화면에서만 나타남) |
| `scripts/update/` `scenes/ui/update_button.tscn` | 게임 내 업데이트 (자동 로드 `UpdateBoot`·`Updater`, 빌드 번호 `build_info.gd`) |
| `assets/characters/김진아/` | 주인공 원화·참고 그림·영상 |
| `addons/vrm_import/` | `.vrm` 을 glTF 로 가져오는 에디터 플러그인 |
| `characters/` | VRoid 모델을 넣으면 기본 주인공 대신 씀 → [characters/README.md](characters/README.md) |
| `icons/` | 임시 아이콘 (앱·Windows·Android) |
| `export_presets.cfg` | 내보내기 프리셋: Web, Windows, Android(APK, 패키지 `cloud.cloudish.bs`) |
| `deploy/web-build/` | 웹 빌더 Docker (웹 체험판·Windows zip·업데이트 파일·다운로드 페이지 → `/srv/bs/web`) |
| `deploy/web-landing/` | 다운로드 페이지 (`index.html`, `links.json`, `hero.jpg`) |
| `deploy/Caddyfile.example` | Caddy 설정 (bs.cloudish.cloud) |
| `docker-compose.yml` | 홈서버 서비스 (compose 프로젝트 `bs`) |
| `.github/workflows/build-deploy.yml` | 자동 빌드·배포 |
| `tools/` | 개발용 스크린샷(`shot.gd`, `cave_shot.gd`, `combat_shot.gd`…), 걸음 확인(`gait_sheet.gd`), 업데이트 파일 생성(`make_update.gd`), Blender 가공 스크립트(`blender/`) |

## 스크린샷 다시 찍기
```
godot --path . --resolution 1280x720 -s tools/shot.gd -- /tmp/shots
```
리눅스 서버에선 `xvfb-run -a` 를 앞에 붙임 (`--headless` 로는 화면이 그려지지 않음).

## 자동 빌드·배포 (홈서버)
`main` 에 푸시하면 `.github/workflows/build-deploy.yml` 이 돈다 (GitHub > Actions 에서 수동 실행도 가능).

| 작업 | 어디서 | 하는 일 |
|---|---|---|
| deploy | 홈서버 (셀프 호스티드 러너, 라벨 `homeserver`) | 웹 빌더 Docker 로 다운로드 페이지·웹 체험판·Windows zip 을 `/srv/bs/web` 에 배포 |
| android | GitHub 리눅스 러너 (공개 저장소라 무료) | 폰 테스트용 APK 빌드 (서명 키 시크릿이 없으면 디버그 키로 서명) |
| android-apk | 홈서버 | 그 APK 를 `https://bs.cloudish.cloud/download/BS-android.apk` 에 게시 |

### 포트 (같은 홈서버의 spw 와 겹치지 않게)
| 용도 | spw | bs |
|---|---|---|
| 게임 서버 (WebSocket) | 7777 | 7787 (멀티플레이 구현 때 사용) |
| 서버 상태 페이지 | 7778 | 7788 (멀티플레이 구현 때 사용) |
| 관리 서버 | 7780 | 7790 (예약) |
| 웹 폴더 | `/srv/small_party_world/web` | `/srv/bs/web` (Caddy 가 443 으로 바로 제공, 포트 없음) |

### 홈서버 설정 (한 번)
1. **DNS**: `bs.cloudish.cloud` 를 spw 와 같은 홈서버 IP 로 (A 레코드, 또는 spw 도메인으로 CNAME)
2. **Caddy**: `deploy/Caddyfile.example` 의 `bs.cloudish.cloud { … }` 블록을 기존 Caddyfile 에 추가 → `sudo systemctl reload caddy`
3. **러너**: 개인 계정 저장소의 러너는 저장소마다 따로 등록해야 한다 (spw 러너는 bs 작업을 받지 않음)
   1. GitHub `cruel-32/bs` > Settings > Actions > Runners > New self-hosted runner > Linux
   2. 나오는 명령을 홈서버의 **새 폴더**(예: `~/actions-runner-bs`)에서 실행. `./config.sh` 에서 라벨을 물으면 `homeserver` 추가
   3. 서비스로 등록: `sudo ./svc.sh install && sudo ./svc.sh start`
   4. 러너 사용자가 docker 를 쓸 수 있어야 함 (spw 러너와 같은 사용자면 이미 됨)
4. **공개 저장소 보안**: Settings > Actions > General > "Fork pull request workflows from outside collaborators" 를
   **Require approval for all outside collaborators** 로. 워크플로는 main 푸시에만 반응한다

### Android (나중에, Play 출시 때)
- 업로드 키: `keytool -genkeypair -v -keystore bs-release.keystore -alias bs -keyalg RSA -keysize 2048 -validity 10000` (분실하면 앱 업데이트 불가)
- 시크릿: `ANDROID_KEYSTORE_BASE64`(= `base64 -w0 bs-release.keystore`), `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`
- 패키지 이름 `cloud.cloudish.bs` 는 Play 에 처음 올린 뒤에는 바꿀 수 없음
- AAB·Play 업로드 작업은 키가 생기면 spw 워크플로의 android 작업을 따라 추가

### 바람꽃 마을과 길목

시작 지점에서 서쪽 흙길로 들어가 깃발을 지나면 안내인 로웬과 약초상 리아를 만난다. 가까이에서 E 또는 화면의 상호작용 버튼을 누른다. 시작 금화는 15 G, 포션은 5 G이며 최대 99개까지 보유한다. 금화와 포션은 기기의 `user://trade.cfg`에 자동 저장한다.

플레이어는 점프 없이 지면을 따라 이동한다. 동쪽 호수는 다리로 건넌다. 지도와 지면의 네 갈래 도로는 `scripts/world/roads.gd`의 경로를 공유한다. 길목 13곳에서 근접 또는 새총 고블린이 등장하며 처치하면 3 G를 얻는다. 재등장 대기 시간은 플레이 중 90초다. 수동 소환한 적은 보상을 주지 않는다.

`godot --headless --fixed-fps 60 -s tools/trails_check.gd`로 점프 입력 제거, 포션 구매와 회복, 길목 보상, 양방향 도보 횡단을 검사한다.
