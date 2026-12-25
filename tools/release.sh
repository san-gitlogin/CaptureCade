#!/bin/zsh
# Packs the app for a release: a disk image to drag into Applications, and its checksum. Publishes nothing.
set -e; cd ${0:h:h}; V=$(cat VERSION); O=build/release; D=build/release-app; N=CaptureCade-$V.dmg
[[ -z $(git status --porcelain) ]] || { echo "commit first: a release must be what is in the repository"; exit 1; }
# Only what passed every tier, with exactly these sources. Repeat a tier alone: tests/run.py --tier perf
python3 - <<'P' || exit 1
import json, hashlib, pathlib, sys
R = pathlib.Path("."); key = hashlib.sha256(b"".join(p.relative_to(R).as_posix().encode() + p.read_bytes() for d in ("Sources", "tools", "tests") for p in sorted((R / d).rglob("*")) if p.is_file() and not {".reports", "__pycache__"} & set(p.parts) and p.name != ".DS_Store")).hexdigest()
b = R / "tests/.reports/passed.json"; done = json.loads(b.read_text()).get(key, []) if b.exists() else []
left = [t for t in ("static", "logic", "pixels", "face", "life", "stories", "chaos", "perf", "pad", "card") if t not in done]
if left: sys.exit("no release: these tiers have not passed with exactly this code: " + ", ".join(left))
P
tools/build.sh $D >/dev/null; codesign --verify --deep --strict $D/CaptureCade.app
mkdir -p $O; T=$(mktemp -d); ditto $D/CaptureCade.app $T/CaptureCade.app; ln -s /Applications $T/Applications; cp docs/FIRST_START.txt "$T/Read me first.txt"
rm -f $O/$N; hdiutil create -quiet -volname "CaptureCade $V" -srcfolder $T -format ULFO -fs HFS+ $O/$N; rm -rf $T
cd $O; shasum -a 256 $N | tee $N.sha256; ls -lh $N | awk '{print $5}'
