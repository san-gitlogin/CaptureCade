#!/bin/zsh
# Photographs of the real app for the README, without anything appearing on the screen: the windows are outside of it.
# The game is assets/demo/game.png if there is one (1920x1080), otherwise the test picture. tools/photo.sh name window-title [app arguments]
set -e; cd ${0:h:h}; N=$1; T=$2; shift 2; [[ build/photo -nt tools/photo.swift ]] || swiftc -O tools/photo.swift -o build/photo
A=build/dev/CaptureCade.app/Contents/MacOS/CaptureCade
# An app older than its sources may not know --away, and would open over someone's game.
[[ -z $(find Sources -name '*.swift' -newer $A) ]] || { echo "build first: tools/build.sh build/dev"; exit 1; }
mkdir -p build/shots; $A --sim ${SIM:-ps5} --demo assets/demo --away --seconds ${SECS:-8} "$@" > build/shots/$N.txt 2>&1 & P=$!
sleep ${AT:-4.5}; build/photo $P "$T" build/shots/$N.png || true; wait $P
