#!/bin/bash
# 검은화면.app을 만든다. --shortcut을 붙이면 바탕화면 바로가기도 만든다.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="검은화면.app"
swift build -c release --product BlackScreen
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/BlackScreen "$APP/Contents/MacOS/BlackScreen"
cp scripts/Info.plist "$APP/Contents/Info.plist"
[ -f .build/AppIcon.icns ] || { swift scripts/icon.swift .build/AppIcon.iconset && iconutil -c icns .build/AppIcon.iconset -o .build/AppIcon.icns; }
cp .build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"
if [ "${1:-}" = "--shortcut" ]; then
  LINK="$HOME/Desktop/화면 끄기.app" # "검은화면"은 바탕화면의 검은화면.html과 헷갈린다
  if [ -e "$LINK" ] && [ ! -L "$LINK" ]; then echo "바탕화면에 같은 이름의 파일이 있어 바로가기를 만들지 않았습니다"; exit 1; fi
  ln -sfn "$PWD/$APP" "$LINK"
fi
echo "완료: $PWD/$APP"
