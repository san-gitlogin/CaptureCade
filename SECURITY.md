# Security and privacy

Found a problem? Please use "Report a vulnerability" under this repository's Security tab, not a public issue.

The app has no network code (a test checks this), stores no pictures or sound, and opens only capture cards. macOS asks for
the camera and microphone because that is how it presents a card. The log holds device names, modes and counts.

**Not checked by Apple.** Apple checks only apps from its paid developer programme. Open only a copy from this repository's release page.
To check the download, put the files of a release in one folder and run
`shasum -a 256 -c SHA256SUMS && openssl dgst -sha256 -verify release.pub.pem -signature SHA256SUMS.sig SHA256SUMS`;
`release.pub.pem` must match `tools/release_keys.json` here. Or build the app yourself with `tools/install.sh`.
It installs no driver and changes no system setting. To remove it, drag it to the Bin.
