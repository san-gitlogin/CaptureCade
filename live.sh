#!/bin/zsh
# Shows the demo signal in a floating window, measures what reached the screen, closes itself. No camera use.
cd ${0:h}; B="build/Silicon Capture.app/Contents/MacOS/SiliconCapture"; X=0
r(){ echo "== $*"; "$B" --demo --seconds 7 "$@" 2>&1 | tail -2; (( pipestatus[1] )) && X=1; }
r --size 1920x1080 --no-fg; r --size 1920x1080; r --size 3840x2160; r --size 1920x1080 --game-fps 30; r --size 3840x2160 --smooth; exit $X
