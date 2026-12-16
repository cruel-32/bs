# BS (프로토타입)

툰 그래픽 필드를 미소녀 캐릭터가 걸어 다니는 3D 액션 게임 프로토타입. Godot 4.7.1, Forward+.

- 다운로드 페이지: https://bs.cloudish.cloud (모바일 = Android APK, PC = 웹 체험판·Windows)
- 웹 체험판: https://bs.cloudish.cloud/play/

배경 그래픽은 [Small Party World](https://github.com/cruel-32/spw) 의 방식을 그대로 가져왔습니다.

## 실행
Godot 4.7.1 로 프로젝트를 열고 F5.

| 입력 | 동작 |
|---|---|
| WASD / 방향키 | 이동 (카메라 기준). 같은 방향을 빠르게 두 번 = 달리기 |
| 좌클릭 / J | 공격. 연타 = 발차기 4타 (몸통 돌려차기 → 하이킥 → 뒤후려차기 → 회오리 차기) |
| 공격 누를 때 방향키 | 그 방향(카메라 기준)으로 돌아서 참. 공중에서 공격 = 점프 공격(점프 한 번에 한 번) |
| 좌클릭 누른 채 커맨드 | 홀드 링크 기술 (넘패드 표기, 5 = 방향키 뗌): 1 돌진 858, 2 찍기 252, 3 후리기 454, 4 추적 656, 5 회오리 236. 0.5초 안에 입력. 방향 하나만으론 안 나감 |
| G | 시험용 고블린 한 마리 소환 (왼쪽 위 버튼도 같음) |
| Space | 가드: 누르는 순간 0.4초 동안만 가드(패링처럼, 처음 0.15초에 맞으면 퍼펙트 가드), 그 뒤 강제로 풀림. 가드 중 따닥 = 점프 |
| 마우스 | 카메라 회전 (화면 클릭하면 마우스 잠금, Esc 로 풀기). 휠 = 줌 |
| 터치 (폰·태블릿) | 왼쪽 = 이동 조이스틱, 오른쪽 드래그 = 카메라, 공격·방어 버튼 (공격을 누른 채 끌면 방향 입력, 제자리로 돌아오거나 손가락을 떼면 중립) |

공격마다 선딜·판정·후딜과 캔슬 창(다음 타·홀드 링크·가드)을 초 단위로 정해 둡니다 (`scripts/combat/moves.gd`). 캔슬 창 안에 공격을 넣으면 다음 타, 창이 지나면 다시 1타. 전체 빠르기는 `Moves.SPEED`(지금 0.7)로 한 번에 조절합니다. 모션은 이 시간에 맞춰 구간별로 빠르기를 바꿔 재생하므로 모션을 바꿔도 규칙은 그대로입니다.

## 구조
| 경로 | 내용 |
|---|---|
| `scenes/main.tscn` | 시작 장면 (`scripts/world/field.gd`) |
| `scripts/world/field.gd` | 하늘·조명·지형·풀·나무·바위·유적 만들고 플레이어 배치 (spw `world.gd` 에서 게임·온라인 연결을 걷어낸 것) |
| `scripts/world/terrain.gd` `grass.gd` `toon.gd` `procedural.gd` `water.gd` `shapes.gd` | spw 에서 그대로 복사 |
| `shaders/` | spw 셰이더 그대로 (toon, toon_light, outline, terrain, sky, grass, water) + VRM 용 `toon_tex` |
| `scripts/player/player.gd` | 3인칭 카메라(스프링 암), 걷기 2.6m/s·달리기 6m/s, 점프(코요테 0.1초·버퍼 0.12초) |
| `scripts/character/placeholder_girl.gd` | 임시 미소녀 툰 캐릭터 (기본 도형 조립, 걷기·달리기·점프·트윈테일 흔들림·눈 깜빡임) |
| `scripts/character/vrm_girl.gd` | VRoid(VRM) 모델 겉모습 + 뼈 애니메이션 |
| `scripts/combat/hero_combat.gd` `moves.gd` | 주인공 전투: 평타·홀드 링크·가드 링크·캔슬·맞는 판정·CC, 기술 표 |
| `scripts/combat/goblin.gd` | 시험용 적 고블린 (Meshy 모델 `assets/enemies/goblin/`, `tools/blender/build_goblin.py`) |
| `scripts/combat/hit_fx.gd` `trail.gd` | 타격감 연출 (발광·불꽃·충격파·피해 숫자·발 궤적) |
| `scripts/character/move_data.gd` | 킥·스킬·가드 모션캡처 표 (`tools/blender/retarget_move.py` → `tools/move_to_gd.py`) |
| `addons/vrm_import/` | `.vrm` 을 glTF 로 가져오는 작은 에디터 플러그인 (휴머노이드 뼈 표를 meta 로 남김) |
| `characters/` | VRoid 모델 넣는 곳 → [characters/README.md](characters/README.md) |
| `scripts/ui/touch_controls.gd` | 터치 조작 (터치 화면에서만 나타남) |
| `icons/` | 임시 아이콘 (앱·Windows·Android) |
| `export_presets.cfg` | 내보내기 프리셋: Web, Windows, Android(APK, 패키지 `cloud.cloudish.bs`) |
| `deploy/web-build/` | 웹 빌더 Docker (웹 체험판·Windows zip·다운로드 페이지 → `/srv/bs/web`) |
| `deploy/web-landing/` | 다운로드 페이지 (`index.html`, `links.json`, `hero.jpg`) |
| `deploy/Caddyfile.example` | Caddy 설정 (bs.cloudish.cloud) |
| `docker-compose.yml` | 홈서버 서비스 (compose 프로젝트 `bs`) |
| `.github/workflows/build-deploy.yml` | 자동 빌드·배포 |
| `tools/shot.gd` | 개발용 스크린샷 |

## 그래픽 (spw 와 같음)
- 툰 조명: 부드러운 2단 명암, 그림자에 푸른 틴트, 림 라이트 (`toon_light.gdshaderinc`)
- 외곽선: 뒤집은 껍질, 화면 기준 2.2px (720p 기준)
- 지형: 256m 높이맵, 중앙 평지 → 언덕 → 눈 덮인 산맥. 노이즈 풀색 → 경사면 바위 → 고지대 눈
- 하늘: 그라데이션 + 태양 글로우 + 흐르는 노이즈 구름
- 풀: 16m 청크 MultiMesh, 바람에 흔들리고 플레이어 주변은 눕혀짐
- 화면: 필믹 톤맵, 주변광 0.34, 안개·대기 원근, 블룸, 채도 1.14·대비 1.09, SSAO·볼류메트릭 안개(Forward+)
- 그래픽 품질: 환경 변수 `AA_QUALITY` (1 낮음·2 보통·3 높음, 기본 PC 3 / 웹·모바일 2)

## 스크린샷 다시 찍기
```
godot --path . --resolution 1280x720 -s tools/shot.gd -- /tmp/shots
```
리눅스 서버에선 `xvfb-run -a` 를 앞에 붙임 (`--headless` 로는 화면이 그려지지 않음).

## 자동 빌드·배포 (spw 와 같은 방식, 같은 홈서버)
`main` 에 푸시하면 `.github/workflows/build-deploy.yml` 이 돈다 (GitHub > Actions 에서 수동 실행도 가능).

| 작업 | 어디서 | 하는 일 |
|---|---|---|
| deploy | 홈서버 (셀프 호스티드 러너, 라벨 `homeserver`) | 웹 빌더 Docker 로 다운로드 페이지·웹 체험판·Windows zip 을 `/srv/bs/web` 에 배포 |
| android | GitHub 리눅스 러너 (공개 저장소라 무료) | 폰 테스트용 APK 빌드 (서명 키 시크릿이 없으면 디버그 키로 서명) |
| android-apk | 홈서버 | 그 APK 를 `https://bs.cloudish.cloud/download/BS-android.apk` 에 게시 |

### 포트 (spw 와 겹치지 않게)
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
