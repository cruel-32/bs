#!/bin/sh
# /game (프로젝트 소스) 를 내보내 /out (Caddy 가 bs.cloudish.cloud 로 제공하는 폴더) 에 배포
#   /                 다운로드 페이지 (deploy/web-landing) — 모바일은 Android APK, PC 는 웹 체험판·Windows
#   /play/            웹 체험판 (Godot 웹 빌드)
#   /download/        Windows zip (+ Android 작업이 따로 올리는 APK)
#   /links.json       다운로드 주소 (deploy/web-landing/links.json)
#   /update/          업데이트 정보 — 게임의 업데이트 버튼이 읽음 (scripts/update/updater.gd)
#       web/manifest.json        웹: 빌드 번호만 (새 빌드면 새로고침)
#       windows/manifest.json    Windows: 파일 목록(경로·md5·sha256·크기) + files/<md5> (바뀐 파일만 받음)
#       android/...              Android 작업이 따로 올림 (같은 형식)
# 빌드 번호는 scripts/update/build_info.gd (CI 가 내보내기 전에 GitHub 실행 번호로 덮어씀)
# Windows zip 을 건너뛰려면 BUILD_WINDOWS=0
set -e
# 컨테이너가 root 라 /game 에 만든 파일(.godot 캐시 등)이 root 소유가 된다 → 러너가 다음 체크아웃 때 지울 수 있게 돌려줌
trap 'chown -R "$(stat -c %u:%g /game)" /game 2>/dev/null || true' EXIT
echo "[web-build] 시작 (Windows zip: ${BUILD_WINDOWS:-1})"
echo "[web-build] 리소스 임포트"
godot --headless --path /game --import >/dev/null 2>&1 || true
godot --headless --path /game --import >/dev/null 2>&1

echo "[web-build] 웹 내보내기"
rm -rf /tmp/web && mkdir -p /tmp/web/play /tmp/web/download /tmp/web/assets
godot --headless --path /game --export-release "Web" /tmp/web/play/index.html >/tmp/export.log 2>&1 \
    || { tail -30 /tmp/export.log; exit 1; }
test -f /tmp/web/play/index.wasm || { echo "[web-build] 실패: index.wasm 없음"; tail -30 /tmp/export.log; exit 1; }
wc -c /tmp/web/play/index.pck /tmp/web/play/index.wasm

echo "[web-build] 다운로드 페이지"
L=/game/deploy/web-landing
cp "$L/index.html" "$L/links.json" "$L/hero.jpg" /tmp/web/
cp /game/icons/icon.png /tmp/web/assets/icon.png

if [ "${BUILD_WINDOWS:-1}" = "1" ]; then
    echo "[web-build] Windows 내보내기"
    rm -rf /tmp/win && mkdir -p /tmp/win/BS
    godot --headless --path /game --export-release "Windows" /tmp/win/BS/BS.exe >/tmp/export_win.log 2>&1 \
        || { tail -30 /tmp/export_win.log; exit 1; }
    test -f /tmp/win/BS/BS.pck || { echo "[web-build] 실패: .pck 없음"; exit 1; }
    printf '%s\r\n' "BS (Windows)" "" \
        "1. 이 zip 파일의 압축을 모두 푼다 (zip 안에서 바로 실행하지 말 것)" \
        "2. BS.exe 를 실행한다 (BS.pck 는 게임 데이터 — exe 와 같은 폴더에 있어야 한다)" \
        > /tmp/win/BS/README.txt
    (cd /tmp/win && zip -qr /tmp/web/download/BS-windows.zip BS)
fi

BUILD=$(sed -n 's/^const BUILD := \([0-9]*\).*/\1/p' /game/scripts/update/build_info.gd)
echo "[web-build] 업데이트 정보 (빌드 $BUILD)"
mkdir -p /tmp/web/update/web
printf '{"build": %s}\n' "$BUILD" > /tmp/web/update/web/manifest.json
if [ -f /tmp/win/BS/BS.pck ]; then
    godot --headless --path /game -s tools/make_update.gd -- --pck /tmp/win/BS/BS.pck \
        --out /tmp/web/update/windows --build "$BUILD" --full /download/BS-windows.zip
    test -f /tmp/web/update/windows/manifest.json
fi

echo "[web-build] /out 교체"
# Android APK 는 Android 작업이 따로 올리므로 웹만 다시 배포할 때 지워지지 않게 옮겨 둔다
if ls /out/download/*.apk >/dev/null 2>&1; then
    cp /out/download/*.apk /tmp/web/download/
fi
if [ -d /out/update/android ]; then
    cp -r /out/update/android /tmp/web/update/
fi
find /out -mindepth 1 -maxdepth 1 -exec rm -rf {} +
cp -r /tmp/web/. /out/
ls -la /out /out/download
echo "[web-build] 완료 — https://bs.cloudish.cloud (다운로드) / https://bs.cloudish.cloud/play/ (웹 체험판)"
