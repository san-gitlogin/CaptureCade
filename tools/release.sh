#!/bin/zsh
# Packs the app for a release. Publishes nothing.
set -e; cd ${0:h:h}; V=$(cat VERSION); tools/build.sh build/release-app >/dev/null; mkdir -p build/release
ditto -c -k --keepParent "build/release-app/CaptureCade.app" build/release/CaptureCade-$V.zip; cd build/release; shasum -a 256 CaptureCade-$V.zip | tee CaptureCade-$V.zip.sha256
