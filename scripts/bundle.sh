#!/bin/zsh
# Builds build/Display Toggle.app as a universal (arm64 + x86_64) app with dispctl inside.
#   scripts/bundle.sh <signing identity> [version]
# The identity is a certificate name or hash, or "-" for an ad-hoc signature.
set -euo pipefail
cd "${0:A:h}/.."
identity="$1"
version="${2:-1.1.0}"

app="build/Display Toggle.app"
rm -rf "$app" build/arch
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/arch
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp -R Resources/en.lproj Resources/zh-Hans.lproj "$app/Contents/Resources/"
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "${arch}-apple-macos13.0" -o "build/arch/dispctl-${arch}" Sources/Core.swift Sources/cli/main.swift
  swiftc -O -swift-version 5 -target "${arch}-apple-macos13.0" -o "build/arch/DisplayToggle-${arch}" Sources/Core.swift Sources/app/main.swift
done
lipo -create -output "$app/Contents/MacOS/dispctl" build/arch/dispctl-arm64 build/arch/dispctl-x86_64
lipo -create -output "$app/Contents/MacOS/DisplayToggle" build/arch/DisplayToggle-arm64 build/arch/DisplayToggle-x86_64
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>DisplayToggle</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>io.github.killy000.display-toggle</string>
  <key>CFBundleLocalizations</key>
  <array>
    <string>en</string>
    <string>zh-Hans</string>
  </array>
  <key>CFBundleName</key><string>Display Toggle</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${version}</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign "$identity" "$app/Contents/MacOS/dispctl"
codesign --force --sign "$identity" "$app"
echo "built: $app (version $version)"
