#!/bin/zsh
# Builds dispctl and Display Toggle.app, then installs them:
#   ~/.local/bin/dispctl -> build/dispctl
#   ~/Applications/Display Toggle.app (copied)
set -euo pipefail
cd "${0:A:h}"
mkdir -p build
swiftc -O -o build/dispctl Sources/Core.swift Sources/cli/main.swift

app="build/Display Toggle.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
swiftc -O -o "$app/Contents/MacOS/DisplayToggle" Sources/Core.swift Sources/app/main.swift
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>DisplayToggle</string>
  <key>CFBundleIdentifier</key><string>io.github.killy000.display-toggle</string>
  <key>CFBundleName</key><string>Display Toggle</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"

ln -sf "$PWD/build/dispctl" ~/.local/bin/dispctl
mkdir -p ~/Applications
rm -rf ~/Applications/"Display Toggle.app"
cp -R "$app" ~/Applications/
echo "installed: ~/.local/bin/dispctl, ~/Applications/Display Toggle.app"
