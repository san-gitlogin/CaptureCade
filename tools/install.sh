#!/bin/zsh
# Builds the app and puts it into Applications. The version before is kept in build/previous, for going back.
set -e; cd ${0:h:h}; D="/Applications/Silicon Capture.app"; tools/build.sh build/release-app >/dev/null; N="build/release-app/Silicon Capture.app"
codesign --verify --strict $N; P=$(pgrep -f "^$D/Contents/MacOS/SiliconCapture" || true)
[[ -z $P ]] || { kill $P; for i in {1..30}; do kill -0 $P 2>/dev/null || break; sleep 0.1; done }
if [[ -d $D ]]; then rm -rf build/previous; mkdir -p build/previous; ditto $D "build/previous/Silicon Capture.app"; rm -rf $D; fi
ditto $N $D; codesign --verify --strict $D; echo "Silicon Capture $(cat VERSION) is in Applications"
[[ -z $P ]] || open $D
