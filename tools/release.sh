#!/bin/zsh
# Packs the app for a release: a disk image to drag into Applications, and its checksum. Publishes nothing.
set -e; cd ${0:h:h}; V=$(cat VERSION); O=build/release; D=build/release-app; N=CaptureCade-$V.dmg
[[ -z $(git status --porcelain) ]] || { echo "commit first: a release must be what is in the repository"; exit 1; }
tools/build.sh $D >/dev/null; codesign --verify --deep --strict $D/CaptureCade.app
mkdir -p $O; T=$(mktemp -d); ditto $D/CaptureCade.app $T/CaptureCade.app; ln -s /Applications $T/Applications; cp docs/FIRST_START.txt "$T/Read me first.txt"
rm -f $O/$N; hdiutil create -quiet -volname "CaptureCade $V" -srcfolder $T -format ULFO -fs HFS+ $O/$N; rm -rf $T
cd $O; shasum -a 256 $N | tee $N.sha256; ls -lh $N | awk '{print $5}'
