# Capture cards

Any card that follows the USB Video Class standard works without a driver. Cards that need their own driver
(Blackmagic, Magewell Pro, PCIe) are not supported.

| Card | Identity | What we know | How |
|---|---|---|---|
| V-Z632 (MacroSilicon MS2130), the owner's | 345f:2130 | On USB 2: 1080p30, 1080p50, 720p60 as `420v`; raw 1080p only at 10. Labels BT.709. Sound 48 kHz stereo 16 bit under the same identity. Without a console it sends black at a steady 30 a second. On USB 3 (seen 2026-12-25): 1080p60 as `yuvs`, 1440p30. Sound comes in pieces of 512. Its sound can freeze on one number (0, later -256 after the console lost power) while the picture is fine; OBS then hears nothing either. Reopening, mute on and off, and a USB reset from software do not cure it; whether cutting its power does is not known yet. After a replug its sound device registers after its picture | measured 2026-12-24 |
| MS2109 dongles | 534d:2109 | 1080p30 at best; raw 1080p at 5. Sound says 96 kHz mono, is 48 kHz stereo, sides swapped | rickmakes.com, Linux kernel notes. Not tested here |
| Magewell USB Capture HDMI | 2935 | Lists 1920x1200 and 2048x1080 next to 1080p60 | ffmpeg ticket 9505. Not tested here |
| AVerMedia Live Gamer Ultra 2.1 | 07ca | 4 sound channels; 3 and 4 are crackling copies | blog.claranguyen.me. Not tested here |

**PlayStation 5:** Settings, System, HDMI: turn off Enable HDCP. **GTA 6** runs at 30 fps, sent as 60 with every picture twice.
**iPad:** USB-C models, iPadOS 17 or later. **iPhone:** no USB camera support. **Vision Pro:** needs a special Apple entitlement.
