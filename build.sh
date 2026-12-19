#!/bin/zsh
# Builds Ginkgo.app next to this script. Needs only Apple's Command Line Tools.
set -e
cd "${0:A:h}"
rm -rf Ginkgo.app
mkdir -p Ginkgo.app/Contents/MacOS Ginkgo.app/Contents/Resources
cp Ginkgo.icns Ginkgo.app/Contents/Resources/Ginkgo.icns
cat > Ginkgo.app/Contents/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Ginkgo</string>
<key>CFBundleIdentifier</key><string>local.ginkgo.desktop</string>
<key>CFBundleName</key><string>Ginkgo</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleIconFile</key><string>Ginkgo</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
swiftc -Ounchecked -wmo -swift-version 5 -target arm64-apple-macosx14.0 Sources/*.swift -o Ginkgo.app/Contents/MacOS/Ginkgo
codesign --force -s - Ginkgo.app
