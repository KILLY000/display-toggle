# display-toggle

English | [中文](README.zh-CN.md)

Soft-disconnects an external display on macOS so the Mac behaves as if its cable were unplugged, and reconnects it later. Two front ends share one core:

- **Display Toggle.app** — menu bar icon; the menu has a switch per display.
- **`dispctl`** — the same actions from the command line, carried inside the app bundle.

Monitors like the HKC T2752Q keep their hot-plug signal high in standby, so pressing the monitor's power button leaves the display "connected" in macOS. The core removes it through SkyLight's private `CGSConfigureDisplayEnabled` (the same call BetterDisplay uses).

![Display Toggle](docs/screenshot-en.png)

## Install

1. Download `Display-Toggle.zip` from the [latest release](https://github.com/KILLY000/display-toggle/releases/latest) and unzip it.
2. Move `Display Toggle.app` to `/Applications`.
3. macOS blocks the first launch: try to open it once, then click Open Anyway in System Settings → Privacy & Security (on macOS 14, right-click it and choose Open). The release build is self-signed and not notarized.
4. To start it at login, add `/Applications/Display Toggle.app` in System Settings → General → Login Items.

`dispctl` sits inside the app at `/Applications/Display Toggle.app/Contents/MacOS/dispctl`. To call it from a terminal, symlink it into a directory on `PATH`:

```sh
ln -sf "/Applications/Display Toggle.app/Contents/MacOS/dispctl" ~/.local/bin/dispctl
```

## Usage

Menu bar: click the display icon (`display.2`). Each display has a row with a switch, and the main display has a small star; click the row to disconnect or reconnect. The last connected display's switch is greyed out. The menu follows the system language: Simplified Chinese on a Chinese system, English otherwise.

```sh
dispctl list          # displays numbered left to right, connected or not
dispctl off 2         # disconnect display 2
dispctl on 2          # reconnect display 2; plain `dispctl on` reconnects all
```

- Displays are numbered 1, 2, 3, ... from left to right. A disconnected display keeps its number, and the connected ones fill the remaining numbers, so "screen 2" stays screen 2 while screen 1 is away.
- The last connected display stays connected.
- Disconnected displays are recorded in `~/.local/state/dispctl/disabled` as `<id> <number>`; the app and the CLI read the same file.
- The change lasts for the login session; logout or reboot reconnects everything.

## Transaction behavior

- When `CGCompleteDisplayConfiguration` returns an error, the core polls the display's real state (`CGDisplayIsActive`) every 0.5 seconds for up to 3 seconds, and treats the change as done when the display reaches the requested state.
- A failed enable polls the state, then retries the full transaction up to two more times, 0.5 seconds apart. Each attempt starts a fresh `CGBeginDisplayConfiguration` → `CGSConfigureDisplayEnabled` → `CGCompleteDisplayConfiguration` sequence. If the display is asleep, the core wakes it with `IOPMAssertionDeclareUserActivity` and waits for sleep to clear before the retry.
- A completion failure reports the `CGError` value and name together with the display's online, asleep and active flags.
- The menu bar app runs each toggle on a serial background queue, one operation at a time, and leaves at least 150 ms between transactions. While an operation is in flight, its row shows "Enabling…" or "Disconnecting…" and the switches are disabled. The alert appears when the operation finally fails.

## Layout

| Path | Role |
|------|------|
| `Sources/Core.swift` | display listing, disconnect/reconnect, state file |
| `Sources/cli/main.swift` | `dispctl` |
| `Sources/app/main.swift` | menu bar app |
| `scripts/bundle.sh` | builds a universal (arm64 + x86_64) signed app bundle with `dispctl` inside |
| `Resources/AppIcon.icns` | app icon resource |
| `Resources/*.lproj/Localizable.strings` | menu bar app strings (English, Simplified Chinese) |
| `design/icon/` | icon generator (`icon.py`), SVG masters and concept previews |
| `build.sh` | builds with `scripts/bundle.sh`, installs to `/Applications`, links `dispctl` and restarts the app |
| `.github/workflows/` | CI compilation and release builds |

## Build and install

```sh
./build.sh
```

This builds with `scripts/bundle.sh -` (universal, ad-hoc signed, `dispctl` inside the bundle), replaces `/Applications/Display Toggle.app` in place so a registered login item keeps its path, links `~/.local/bin/dispctl` to the `dispctl` inside the installed app, and restarts the app. The build uses version 1.1.0; `scripts/bundle.sh <identity|-> [version]` builds a signed app into `build/` at the given version without installing it.

`scripts/screenshot.sh` renders `docs/screenshot.png` (Chinese) and `docs/screenshot-en.png` (English) from `scripts/demo.swift`: the status item and its menu with made-up displays.

### Icon

`design/icon/icon.py` draws the icon: the two overlapping monitors of the menu bar symbol `display.2`, on the same dark tile as Window Strip, with the back screen white and the front screen dimmed to mid-gray. It writes the SVG masters in `design/icon/` and, with `--icns`, renders `Resources/AppIcon.icns` (needs `pip install cairosvg`). 16 and 32 px use a small cut with solid screens and a gap around the front one. `design/icon/concepts.png` compares three variants at full, actual and zoomed small sizes. The menu bar glyph is the same system symbol `display.2`, set in `Sources/app/main.swift`.

### CI and releases

- `.github/workflows/build.yml` compiles `Sources/Core.swift` with each of `Sources/cli/main.swift` and `Sources/app/main.swift` on macOS for every push and pull request.
- `.github/workflows/release.yml` runs on a pushed tag `vX.Y.Z`: it builds the universal app with `scripts/bundle.sh`, signed with the fixed self-signed certificate from the `MACOS_CERT_P12_BASE64` and `MACOS_CERT_P12_PASSWORD` secrets, and publishes `Display-Toggle.zip` as release `vX.Y.Z`. Run by hand, it builds the zip as a run artifact without a release.

## Recovery

If a display stays missing, run `dispctl on` or use the menu. Logging out reconnects every display, including ones missing from the state file.

The private API can change in a macOS update; rebuild and re-test after major upgrades.

## Requirements

macOS 13 or later and the Xcode Command Line Tools (`swiftc`). Tested on an M4 Mac mini with macOS 26.

## License

MIT
