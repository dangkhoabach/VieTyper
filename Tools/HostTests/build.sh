#!/bin/zsh
# Builds the host test tools into Tools/HostTests/build (ignored by git):
# keydriver, and HostLab.app, the window with one field of each kind.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/HostLab.app/Contents/MacOS

swiftc -O -swift-version 5 -o build/keydriver Sources/keydriver/main.swift
swiftc -O -swift-version 5 -o build/HostLab.app/Contents/MacOS/HostLab Sources/hostlab/main.swift

cat > build/HostLab.app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>HostLab</string>
<key>CFBundleIdentifier</key><string>com.dangkhoabach.vietyper.hostlab</string>
<key>CFBundleName</key><string>HostLab</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - build/HostLab.app
echo "Built build/keydriver and build/HostLab.app"
