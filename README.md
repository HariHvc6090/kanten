# Kanten

**Turns the edges and corners of your MacBook trackpad into sliders and shortcuts.** Slide one finger along an edge to change volume, brightness or keyboard light, or to scrub through music and videos. You feel a click under your finger, like on a rotary knob. Free and open source, no account, no internet access, and **no permissions to grant in System Settings**.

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

- **Assign every edge yourself:** scrub, change track, volume, microphone, display, keyboard light or off
- **Corners:** double-tap for play/pause, next or previous track, mute sound or microphone, lock, display off, Mission Control, screenshot, any shortcut or any app
- **Per app:** a different setup for single apps, or off there
- **Clicks like a rotary knob:** every 1, 5 or 10%, three strengths, a double click at the end of the range
- **Precise:** hold ⇧ to go four times as fine. In long videos a slow finger scrubs more finely.
- **No accidents:** two fingers, your palm, the moment after typing and a held mouse button are ignored. If you like, it only reacts while you hold fn or ⌥.
- The pointer stays put while you slide.
- **Always there:** starts by itself when you turn on your Mac, if you like
- **English or German:** switch the language in the settings.

![Introduction](docs/images/introduction.png)

![Overlays](docs/images/overlays.png)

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
- `Sources/Kanten`: sliders, overlay, menu bar, settings. `Direct/` talks to the hardware through private macOS frameworks, which is why no permission is needed.
- `helper/media.m`: since macOS 15.4 only Apple's own software can see what is playing, so this part runs inside `/usr/bin/perl`.

Found a bug or have an idea? Please open an [issue](https://github.com/HariHvc6090/kanten/issues). What Kanten reads and stores is described in the [privacy notes](docs/privacy.md).

## Thanks
Ideas came from [Kinara](https://github.com/0x1p0/kinara), [EdgePad](https://github.com/forkiron/EdgePad) and [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter). The code here is newly written.

License: [MIT](LICENSE)
