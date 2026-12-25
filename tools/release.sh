#!/bin/zsh
# Packs and signs a release: a disk image to drag into Applications, SHA256SUMS and its signature. Publishes nothing.
# Needs ~/.capturecade-release (the release key) and ~/.siliconcapture-signing (the app's certificate). Ask the owner if they are missing.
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
tools/build.sh $D >/dev/null; KEY=$HOME/.capturecade-release/capturecade-release.pem; [[ -f $KEY ]] || { echo "the release key is missing: $KEY"; exit 1; }
want() { python3 -c "import json;print(json.load(open('tools/release_keys.json'))$1,end='')"; }
codesign --verify --deep --strict $D/CaptureCade.app
C=$(mktemp -d); codesign -d --extract-certificates=$C/c $D/CaptureCade.app 2>/dev/null; [[ $(shasum $C/c0 | cut -c1-40 | tr a-f A-F) == $(want "['macos_signing']['sha1']") ]] || { echo "signed with another certificate: people would lose their camera permission"; exit 1; }
[[ $(/usr/bin/openssl ec -in $KEY -pubout 2>/dev/null) == $(want "['release']['public_pem']") ]] || { echo "the release key is not the published one"; exit 1; }
mkdir -p $O; T=$(mktemp -d); ditto $D/CaptureCade.app $T/CaptureCade.app; ln -s /Applications $T/Applications; cp docs/FIRST_START.txt "$T/Read me first.txt"
rm -f $O/$N; hdiutil create -quiet -volname "CaptureCade $V" -srcfolder $T -format ULFO -fs HFS+ $O/$N; rm -rf $T
R=$PWD; cd $O; rm -f *.sha256(N) SHA256SUMS*(N); shasum -a 256 $N | tee SHA256SUMS; /usr/bin/openssl dgst -sha256 -sign $KEY -out SHA256SUMS.sig SHA256SUMS
want() { python3 -c "import json;print(json.load(open('$R/tools/release_keys.json'))$1,end='')"; }; want "['release']['public_pem']" > release.pub.pem
/usr/bin/openssl dgst -sha256 -verify release.pub.pem -signature SHA256SUMS.sig SHA256SUMS; ls -lh | awk '{print $5,$9}'
