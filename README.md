# Kanten

**Turns the edges and corners of your MacBook trackpad into sliders and shortcuts.** Slide one finger along an edge to change volume, brightness or keyboard light, or to scrub through music and videos. You feel a click under your finger, like on a rotary knob. Free and open source, no account, no internet access. **The standard setup needs no permissions in System Settings**, only a few extras do.

*Kanten is German for "edges". The app speaks English and German.*

![Settings](docs/images/settings-light.png)

## Install
1. **[Download the latest version](https://github.com/HariHvc6090/kanten/releases/latest)**, open the DMG and drag Kanten to Applications.
2. Open Kanten. Your Mac says it could not verify the app: click **Done**.
3. Go to **System Settings → Privacy & Security**, scroll to the bottom and click **Open Anyway** next to Kanten. You only do this once.

A short introduction then lets you try every edge and asks whether Kanten should start by itself from now on.

The warning appears because the app is not notarized by Apple. If you would rather not trust a download, build it yourself (see below).

You need a MacBook with macOS 14 or later, Apple silicon or Intel.

## What it does
| Edge (default) | Controls |
|---|---|
| bottom | scrub through music or video |
| left | keyboard light |
| right | display brightness |
| top | volume |

**Edges**, assign each one yourself:
- **Sound:** volume, volume of the app in front, alerts, microphone
- **Light:** display, external monitors (over DDC, the pointer decides which one), keyboard light, warmth
- **Media:** scrub, change track
- **In apps:** switch tabs, zoom, undo and redo, scroll
- **Mac:** switch apps, go through the last things you copied and paste one
- Double-tap an edge to jump to 25, 50, 75 or 100%, once more to go back.

**Corners**, with a double tap: play/pause, next or previous track, mute sound or microphone, next audio output, lock, display off, Mission Control, screenshot, window to the left or right half or full size, clean trackpad, any shortcut or any app

**Dial:** swipe diagonally out of a corner, then circle with one finger to change volume, zoom, scrub or scroll. Off by default.

**And:**
- **Per app:** a different setup for single apps, or off there. For browsers, editors and other well-known apps Kanten has a suggestion.
- **Clicks like a rotary knob:** every 1, 5 or 10%, three strengths, a double click at the end of the range
- **Precise:** hold ⇧ to go four times as fine. In long videos a slow finger scrubs more finely.
- **No accidents:** two fingers, your palm, the moment after typing and a held mouse button are ignored. Choose how strict, and where on an edge a swipe may begin. If you like, it only reacts while you hold fn or ⌥, or corners need fn during calls.
- **Cleaning mode:** 30 seconds in which clicks and typing do nothing, so you can wipe the trackpad.
- The pointer stays put while you slide.
- **Always there:** starts by itself when you turn on your Mac, if you like
- **English or German:** switch the language in the settings.

![Introduction](docs/images/introduction.png)

![Overlays](docs/images/overlays.png)

## Permissions
Volume, light, scrubbing, playing and muting work without any. macOS asks for these only if you use the extra:

| Extra | Permission |
|---|---|
| Tabs, zoom, undo, scroll, window halves, pasting | Accessibility |
| Volume of a single app (macOS 14.2 or later) | System Audio Recording. Kanten passes the sound on more quietly, nothing is recorded. |
| Clipboard (macOS 15.4 or later) | Paste from Other Apps |

After an update macOS may want you to allow Accessibility again: remove Kanten from the list with −, then add it again.

## Build it yourself
Needs Xcode.

```sh
./build.sh install    # build, copy to /Applications, start
./build.sh package    # DMG for Apple silicon and Intel
swift test            # check the recognition and the math
build/Kanten.app/Contents/MacOS/Kanten --selftest
```

The self-test plays artificial fingers, measures on the real hardware and puts everything back afterwards. Volume and brightness change for a moment.

## How it works
- `Sources/KantenCore`: recognizes swipes and taps, holds the setup, does the math. No interface, fully testable.
- `Sources/Kanten`: sliders, overlay, menu bar, settings. `Direct/` talks to the hardware through private macOS frameworks, which is why the standard setup needs no permission.
- `helper/media.m`: since macOS 15.4 only Apple's own software can see what is playing, so this part runs inside `/usr/bin/perl`.

External monitors and the volume of a single app are new and have not been tried on many Macs yet. Reports are very welcome.

Found a bug or have an idea? Please open an [issue](https://github.com/HariHvc6090/kanten/issues). What Kanten reads and stores is described in the [privacy notes](docs/privacy.md).

## Thanks
Ideas came from [Kinara](https://github.com/0x1p0/kinara), [EdgePad](https://github.com/forkiron/EdgePad) and [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter). The code here is newly written.

License: [MIT](LICENSE)
