#!/bin/zsh
# Builds "CaptureCade.app" into build/ (or the folder given) with the Command Line Tools; Xcode is not needed.
set -e; cd ${0:h:h}; O=${1:-build}; A="$O/CaptureCade.app/Contents"; K=$HOME/.siliconcapture-signing; V=$(cat VERSION); mkdir -p $A/MacOS $A/Resources
clang ${=SAN:+-g -fsanitize=$SAN} -O3 -Wall -target arm64-apple-macos14.0 -c Sources/Core/Native.c -o $O/Native.o
swiftc ${=SAN:+-g -sanitize=$SAN} -O -wmo -swift-version 5 -target arm64-apple-macos14.0 -parse-as-library -import-objc-header Sources/Core/Native.h Sources/Core/*.swift Sources/Mac/*.swift $O/Native.o -o $A/MacOS/CaptureCade
[[ -n $SAN ]] || strip -x $A/MacOS/CaptureCade; cp Sources/Core/Shaders.metal $A/Resources/; [[ -f assets/AppIcon.icns ]] && cp assets/AppIcon.icns $A/Resources/
cat > $A/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.siliconcapture</string><key>CFBundleName</key><string>CaptureCade</string><key>CFBundleExecutable</key><string>CaptureCade</string><key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>$V</string><key>CFBundleVersion</key><string>$(git rev-list --count HEAD)</string><key>LSMinimumSystemVersion</key><string>14.0</string><key>NSHighResolutionCapable</key><true/>
<key>NSCameraUsageDescription</key><string>macOS treats capture cards as cameras. This shows the picture from yours, and your own cameras only if you add them.</string><key>NSMicrophoneUsageDescription</key><string>Plays the sound from your capture card. Your microphone is never used.</string>
<key>NSCameraReactionEffectGesturesEnabledDefault</key><false/><key>NSCameraUseContinuityCameraDeviceType</key><true/></dict></plist>
P
if [[ -f $K/dev.keychain-db ]]; then # one stable identity, so macOS asks for the camera once; private HOME, so the real keychain list stays as it is
  export HOME=$K/home; mkdir -p $HOME/Library/Preferences; security list-keychains -d user -s $K/dev.keychain-db; security unlock-keychain -p "$(cat $K/pass)" $K/dev.keychain-db
  codesign -f -s "Silicon Capture Development" "$O/CaptureCade.app" 2>&1 | grep -v replacing || true
else codesign -s - -f "$O/CaptureCade.app" 2>/dev/null; fi
codesign -d -r- "$O/CaptureCade.app" 2>&1 | grep designated; ls -lh $A/MacOS | tail -1
