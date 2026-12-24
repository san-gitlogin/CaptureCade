#!/bin/zsh
# Builds build/Silicon Capture.app with the Command Line Tools; Xcode is not needed.
set -e; cd ${0:h}; A="build/Silicon Capture.app/Contents"; mkdir -p $A/MacOS $A/Resources
swiftc -O -wmo -swift-version 5 -target arm64-apple-macos15.0 -parse-as-library Sources/*.swift -o $A/MacOS/SiliconCapture
cp Sources/Shaders.metal $A/Resources/
cat > $A/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.siliconcapture</string><key>CFBundleName</key><string>Silicon Capture</string><key>CFBundleExecutable</key><string>SiliconCapture</string>
<key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>0.1</string><key>LSMinimumSystemVersion</key><string>15.0</string><key>NSHighResolutionCapable</key><true/>
<key>NSCameraUsageDescription</key><string>Shows the picture from your capture card.</string><key>NSMicrophoneUsageDescription</key><string>Plays the sound from your capture card.</string></dict></plist>
P
codesign -s - -f "build/Silicon Capture.app" 2>/dev/null; ls -lh $A/MacOS | tail -1
