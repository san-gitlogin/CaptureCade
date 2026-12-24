#!/bin/zsh
# Builds the app and puts it into Applications. The version before is kept in build/previous, for going back.
set -e; cd ${0:h:h}; D="/Applications/CaptureCade.app"; tools/build.sh build/release-app >/dev/null; N="build/release-app/CaptureCade.app"
codesign --verify --strict $N; P=$(pgrep -f "^/Applications/(CaptureCade|Silicon Capture).app/Contents/MacOS/" || true) # under its name before 0.4 too
[[ -z $P ]] || { kill $P; for i in {1..30}; do kill -0 $P 2>/dev/null || break; sleep 0.1; done }
O="/Applications/Silicon Capture.app" # its name before 0.4
if [[ -d $O ]]; then rm -rf build/previous; mkdir -p build/previous; ditto $O build/previous/${O:t}; rm -rf $O; fi
if [[ -d $D ]]; then rm -rf build/previous; mkdir -p build/previous; ditto $D "build/previous/CaptureCade.app"; rm -rf $D; fi
ditto $N $D; codesign --verify --strict $D; echo "CaptureCade $(cat VERSION) is in Applications"
[[ -z $P ]] || open $D
