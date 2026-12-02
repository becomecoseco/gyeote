#!/bin/bash
# 곁에 — 빌드하고 응용 프로그램 폴더에 설치한 뒤 실행합니다.
#   bash install.sh              빌드 + 설치 + 실행
#   bash install.sh --build-only 빌드만 (build/곁에.app)
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="곁에"
EXECUTABLE="Gyeote"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "이 스크립트는 macOS에서만 동작해요."
  exit 1
fi

# 1) Swift 컴파일러 확인 (Xcode 또는 Command Line Tools)
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Swift 컴파일러가 아직 없어요. 설치 창을 띄울게요."
  echo "설치가 끝난 뒤 이 스크립트를 다시 실행해 주세요."
  xcode-select --install || true
  exit 1
fi

OS_MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
if [ "$OS_MAJOR" -lt 13 ]; then
  echo "macOS 13 (Ventura) 이상이 필요해요. 현재: $(sw_vers -productVersion)"
  exit 1
fi

# 2) 빌드
echo "▸ 빌드하는 중… (처음에는 1분쯤 걸릴 수 있어요)"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

xcrun swiftc -O -swift-version 5 -parse-as-library \
  -target "$(uname -m)-apple-macos13.0" \
  Sources/*.swift \
  -o "$APP/Contents/MacOS/$EXECUTABLE"

cp Resources/Info.plist "$APP/Contents/Info.plist"

# 3) 아이콘 (실패해도 앱은 동작하므로 계속 진행)
make_icon() {
  local iconset="$BUILD_DIR/AppIcon.iconset"
  rm -rf "$iconset"
  mkdir -p "$iconset"
  local s d
  for s in 16 32 128 256 512; do
    d=$((s * 2))
    sips -z "$s" "$s" Resources/icon.png --out "$iconset/icon_${s}x${s}.png" >/dev/null
    sips -z "$d" "$d" Resources/icon.png --out "$iconset/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$iconset" -o "$APP/Contents/Resources/AppIcon.icns"
  rm -rf "$iconset"
}
if [ -f Resources/icon.png ]; then
  make_icon 2>/dev/null || echo "  (아이콘은 건너뛰었어요)"
fi

# 4) 서명 (내 맥에서만 쓰는 임시 서명)
xattr -cr "$APP" 2>/dev/null || true
codesign --force --sign - "$APP" >/dev/null 2>&1 || true

echo "✓ 빌드 완료: $APP"
if [ "${1:-}" = "--build-only" ]; then
  exit 0
fi

# 5) 설치 + 실행
DEST="/Applications"
if [ ! -w "$DEST" ]; then
  DEST="$HOME/Applications"
  mkdir -p "$DEST"
fi

pkill -x "$EXECUTABLE" 2>/dev/null || true
sleep 0.5
rm -rf "$DEST/$APP_NAME.app"
ditto "$APP" "$DEST/$APP_NAME.app"

echo "✓ 설치 완료: $DEST/$APP_NAME.app"
open "$DEST/$APP_NAME.app"
echo "메뉴 막대의 ♥ 아이콘에서 액자를 추가하고 꾸밀 수 있어요."
