#!/bin/zsh
# Rebuilds missing frames and compares them with the real ones. Fails if quality drops.
cd ${0:h}; mkdir -p build; X=0
swiftc -O -swift-version 5 -target arm64-apple-macos15.4 Sources/Engine.swift Sources/Scene.swift Tests/score.swift -parse-as-library -o build/score 2>&1 | grep error: && exit 1
./build/score ours scene 1920 1080 --min 43 || X=1; ./build/score ours scene 3840 2160 --min 43 || X=1; ./build/score ours cut || X=1
# Real camera footage, from the wallpaper clip macOS downloads; made with ffmpeg on first use.
C=("/Library/Application Support/com.apple.idleassetsd/Customer/4KSDR240FPS/"*.mov(N))
[[ -f build/fast1080.mp4 || -z "$C" ]] || ffmpeg -v error -hwaccel videotoolbox -i "$C[1]" -an -vf "select='not(mod(n\,40))',setpts=N/60/TB,scale=1920:1080" -r 60 -frames:v 41 -c:v h264_videotoolbox -b:v 150M build/fast1080.mp4
if [[ -f build/fast1080.mp4 ]]; then ./build/score ours build/fast1080.mp4 0 --min 40 || X=1; else echo "real footage: NOT RUN, no clip on this Mac"; fi
exit $X
