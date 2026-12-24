#!/bin/zsh
# Builds "Silicon Capture.app" into build/ (or the folder given) with the Command Line Tools; Xcode is not needed.
set -e; cd ${0:h}; O=${1:-build}; A="$O/Silicon Capture.app/Contents"; K=${0:h:A}/../signing; mkdir -p $A/MacOS $A/Resources
clang -O3 -Wall -target arm64-apple-macos14.0 -c Sources/Core/Native.c -o $O/Native.o
swiftc -O -wmo -swift-version 5 -target arm64-apple-macos14.0 -parse-as-library -import-objc-header Sources/Core/Native.h Sources/Core/*.swift Sources/Mac/*.swift $O/Native.o -o $A/MacOS/SiliconCapture
strip -x $A/MacOS/SiliconCapture; cp Sources/Core/Shaders.metal $A/Resources/; [[ -f Assets/AppIcon.icns ]] && cp Assets/AppIcon.icns $A/Resources/
cat > $A/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.siliconcapture</string><key>CFBundleName</key><string>Silicon Capture</string><key>CFBundleExecutable</key><string>SiliconCapture</string><key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>0.2</string><key>CFBundleVersion</key><string>2</string><key>LSMinimumSystemVersion</key><string>14.0</string><key>NSHighResolutionCapable</key><true/>
<key>NSCameraUsageDescription</key><string>macOS treats capture cards as cameras. This shows the picture from yours.</string><key>NSMicrophoneUsageDescription</key><string>Plays the sound from your capture card. Your microphone is never used.</string>
<key>NSCameraReactionEffectGesturesEnabledDefault</key><false/></dict></plist>
P
if [[ -f $K/dev.keychain-db ]]; then # one stable identity, so macOS asks for the camera once; private HOME, so the real keychain list stays as it is
  export HOME=$K/home; mkdir -p $HOME/Library/Preferences; security list-keychains -d user -s $K/dev.keychain-db; security unlock-keychain -p "$(cat $K/pass)" $K/dev.keychain-db
  codesign -f -s "Silicon Capture Development" "$O/Silicon Capture.app" 2>&1 | grep -v replacing || true
else codesign -s - -f "$O/Silicon Capture.app" 2>/dev/null; fi
codesign -d -r- "$O/Silicon Capture.app" 2>&1 | grep designated; ls -lh $A/MacOS | tail -1
