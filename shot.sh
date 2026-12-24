#!/bin/zsh
# Photographs the app's own window in a given state: shot.sh name [app arguments]. Never touches a real card.
cd ${0:h}; N=$1; shift; [[ -x build/win ]] || swiftc -O Tests/win.swift -o build/win
"build/dev/Silicon Capture.app/Contents/MacOS/SiliconCapture" "$@" > build/shot-$N.txt 2>&1 & P=$!
sleep ${AT:-3.2}; W=$(build/win $P); [[ $W == <-> ]] && screencapture -x -o -l $W build/shot-$N.png; wait $P; tail -1 build/shot-$N.txt
