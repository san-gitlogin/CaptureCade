#!/bin/zsh
# Photographs the app's own window: tools/shot.sh name [app arguments]. Uses the simulated card, never the real one.
cd ${0:h:h}; N=$1; shift; [[ -x build/window_id ]] || swiftc -O tools/window_id.swift -o build/window_id
"build/dev/Silicon Capture.app/Contents/MacOS/SiliconCapture" "$@" > /dev/null 2>&1 & P=$!
sleep ${AT:-3.2}; W=$(build/window_id $P); [[ $W == <-> ]] && screencapture -x -o -l $W build/shot-$N.png; wait $P; ls build/shot-$N.png
