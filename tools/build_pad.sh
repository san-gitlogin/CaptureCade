#!/bin/zsh
# Compiles the iPad app for Mac Catalyst (UIKit on the Mac) with the Command Line Tools. A build for a real iPad needs Xcode.
set -e; cd ${0:h:h}; V=$(cat VERSION); S=$(xcrun --show-sdk-path); A="build/Pad.app/Contents"; T=arm64-apple-ios17.0-macabi; mkdir -p $A/MacOS $A/Resources build/obj
clang -O3 -target $T -isysroot $S -c Sources/Core/Native.c -o build/obj/NativePad.o
swiftc -O -wmo -swift-version 5 -sdk $S -target $T -Fsystem $S/System/iOSSupport/System/Library/Frameworks -I $S/System/iOSSupport/usr/lib/swift -L $S/System/iOSSupport/usr/lib/swift -parse-as-library -import-objc-header Sources/Core/Native.h Sources/Core/*.swift Sources/Pad/*.swift build/obj/NativePad.o -o $A/MacOS/Pad
cp Sources/Core/Shaders.metal $A/Resources/
cat > $A/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.siliconcapture.pad</string><key>CFBundleName</key><string>Silicon Capture</string><key>CFBundleExecutable</key><string>Pad</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>$V</string><key>CFBundleVersion</key><string>2</string>
<key>LSMinimumSystemVersion</key><string>14.0</string><key>UIDeviceFamily</key><array><integer>2</integer></array><key>NSCameraUseExternalDeviceType</key><true/>
<key>NSCameraUsageDescription</key><string>iPadOS treats capture cards as cameras. This shows the picture from yours.</string><key>NSMicrophoneUsageDescription</key><string>Plays the sound from your capture card.</string></dict></plist>
P
codesign -s - -f build/Pad.app 2>/dev/null; ls -lh $A/MacOS | tail -1
