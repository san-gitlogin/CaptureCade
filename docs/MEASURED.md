# How fast it is, measured

One evening of GTA 6 on a PlayStation 5, through a 1080p60 USB 3 card (MS2130), on a MacBook Pro M3 Pro. All of this ran at
once: the game at 60, two real cameras, the stream window, and a live capture of it, as a streaming app does.

| | |
|---|---|
| Pictures on the screen | 59 to 60 a second |
| Pictures dropped | 0 |
| Pictures the streaming side gets | 58 a second |
| Card to screen, smooth motion at 60 | about 55 ms, of which 33 ms are the wait for the next picture of a 30 fps game |
| Sound | about 60 ms on the Mac's speakers, no breaks. Bluetooth headphones add 110 ms or more |
| Processor | about 20 % of one core, and 7 % of one for the cameras |
| Memory | about 350 MB with the cameras, and it did not grow |
| Heat | no warning from macOS |

**Lowest delay** in the menu bar panel shows every picture as soon as it can be there, with more small stutters. In a test with 60 fps
pictures, half reached the screen within 3.6 ms, against 8.1 ms through Apple's `AVSampleBufferDisplayLayer`. The slowest 5 % took about
as long in both, 12 to 13 ms. This leaves out the time in the card and the cable.
