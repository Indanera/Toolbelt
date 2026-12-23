#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
APP=build/Toolbelt.app
swift build -c release --product Toolbelt
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Toolbelt "$APP/Contents/MacOS/Toolbelt"
if [[ ! -f build/AppIcon.icns || scripts/make-icon.swift -nt build/AppIcon.icns ]]; then
  mkdir -p build/icon.iconset
  for s in 16 32 128 256 512; do
    swift scripts/make-icon.swift build/icon.iconset/icon_${s}x${s}.png $s
    swift scripts/make-icon.swift build/icon.iconset/icon_${s}x${s}@2x.png $((s*2))
  done
  iconutil -c icns build/icon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/"
cp scripts/Info.plist "$APP/Contents/Info.plist"
codesign --force -s - "$APP"
echo "Built $APP"
if [[ "${1:-}" == --install ]]; then
  pkill -x Toolbelt && sleep 1 || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/Toolbelt.app
  ditto "$APP" ~/Applications/Toolbelt.app
  open ~/Applications/Toolbelt.app
  echo "Installed to ~/Applications/Toolbelt.app"
fi
