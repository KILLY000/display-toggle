# display-toggle

Soft-disconnects an external display on macOS so the Mac behaves as if its cable were unplugged, and reconnects it later. Two front ends share one core:

- **Display Toggle.app** — menu bar icon; the menu has a switch per display.
- **`dispctl`** — the same actions from the command line.

Monitors like the HKC T2752Q keep their hot-plug signal high in standby, so pressing the monitor's power button leaves the display "connected" in macOS. The core removes it through SkyLight's private `CGSConfigureDisplayEnabled` (the same call BetterDisplay uses).

## Usage

Menu bar: click the display icon. Each display has a row with a switch, and the main display has a small star; click the row to disconnect or reconnect. The last connected display's switch is greyed out.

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
- The menu bar app runs each toggle on a serial background queue, one operation at a time, and leaves at least 150 ms between transactions. While an operation is in flight, its row shows "正在启用…" or "正在断开…" and the switches are disabled. The alert appears when the operation finally fails.

## Layout

| Path | Role |
|------|------|
| `Sources/Core.swift` | display listing, disconnect/reconnect, state file |
| `Sources/cli/main.swift` | `dispctl` |
| `Sources/app/main.swift` | menu bar app |
| `build.sh` | builds both into `build/` and installs them |

## Build and install

```sh
./build.sh
```

This links `~/.local/bin/dispctl` to `build/dispctl` and copies the app to `~/Applications/Display Toggle.app`. Relaunch the app after rebuilding.

`~/Applications/Display Toggle.app` is a login item (System Settings → General → Login Items), so the menu bar icon appears after login. `build.sh` reinstalls to the same path, so the login item keeps working after rebuilds.

## Recovery

If a display stays missing, run `dispctl on` or use the menu. Logging out reconnects every display, including ones missing from the state file.

The private API can change in a macOS update; rebuild and re-test after major upgrades.

## Requirements

macOS 13 or later and the Xcode Command Line Tools (`swiftc`). Tested on an M4 Mac mini with macOS 26.

## License

MIT
