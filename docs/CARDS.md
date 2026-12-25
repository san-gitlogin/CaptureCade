# Capture cards

Any card that follows the USB Video Class standard works without a driver. Cards that need their own driver
(Blackmagic, Magewell Pro, PCIe) are not supported.

| Card | Identity | What we know | How |
|---|---|---|---|
| V-Z632 (MacroSilicon MS2130), the owner's | 345f:2130 | On USB 2: 1080p30, 1080p50, 720p60 as `420v`; raw 1080p only at 10. Labels BT.709. Sound 48 kHz stereo 16 bit under the same identity. Without a console it sends black at a steady 30 a second. Its clock runs at about 60.8 beside a console's 60: about once a second one picture comes twice and another is missing. Others measured "about one lost frame a second" on this chip under Windows and Linux. On USB 3 (seen 2026-12-25): 1080p60 as `yuvs`, 1440p30. Sound comes in pieces of 512. Its sound can freeze on one number (0, later -256 after the console lost power) while the picture is fine; OBS then hears nothing either. Reopening, mute on and off, and a USB reset from software do not cure it; unplugging it did. After a replug its sound device registers after its picture | measured 2026-12-24 |
| MS2109 dongles | 534d:2109 | 1080p30 at best; raw 1080p at 5. Sound says 96 kHz mono, is 48 kHz stereo, sides swapped | rickmakes.com, Linux kernel notes. Not tested here |
| Magewell USB Capture HDMI | 2935 | Lists 1920x1200 and 2048x1080 next to 1080p60 | ffmpeg ticket 9505. Not tested here |
| AVerMedia Live Gamer Ultra 2.1 | 07ca | 4 sound channels; 3 and 4 are crackling copies | blog.claranguyen.me. Not tested here |

**PlayStation 5:** Settings, System, HDMI: turn off Enable HDCP. **GTA 6** runs at 30 fps, sent as 60 with every picture twice.
**iPad:** USB-C models, iPadOS 17 or later. **iPhone:** no USB camera support. **Vision Pro:** needs a special Apple entitlement.

## What makers and testers publish (read 2026-12-25; not tested here)

| Card | Over USB to a Mac | Source |
|---|---|---|
| Magewell USB Capture HDMI 4K Pro | At 10 Gbit/s: 4K60 `420v`, 4K50 `yuvs`, 1440p100, 1080p200. At 5: 4K30, 1440p70 `420v`, 1080p100. No 20 Gbit/s on any Mac. Uses up to 7.4 W | magewell.com/kb/detail/0002020001 |
| AVerMedia GC553G2 | 4K60, 1440p60, 1080p120. 10 Gbit/s needs macOS 14.4 and a setting in AVerMedia's own app. The maker recommends an Ultra chip for 4K60 | avermedia.com/support/faq/w5QVBQXz, /10gbps |
| AVerMedia GC553, BU113, GC551G2 | 1080p60 | the same |
| Elgato 4K X | macOS shows apps only the 8-bit modes, so HDR arrives as SDR. 10-bit needs a driver of its own with administrator rights: not done here, on purpose | github.com/talkaboutdesign/elgato-hdr. Elgato's own table could not be read |
| Genki ShadowCast 2 | 1080p60 `yuvs` and `420v` | developer.apple.com/forums/thread/765249 |
| MS2109 dongles | 720p60 or 1080p30, compressed | github.com/mattiasbrandt/protoHDMIcapture |
| MS2130 under other numbers | 345f:2130, 534d:2130, 534d:0021, 1e4e:7016 | the same |

- "4K" on the box of a cheap card is what goes in and through, not what reaches the computer.
- A stuck MS2130 is only cured without power: pull USB **and** its own 5 V cable. Pulling one of them is not enough.
- 1080p60 raw needs a USB 3 port; 4K60 `420v` needs 10 Gbit/s.
