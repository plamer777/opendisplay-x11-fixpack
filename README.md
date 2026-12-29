# OpenDisplay X11 Fixpack — a Linux laptop as a proper second monitor

Use a second Linux laptop as a wireless external monitor for your main one,
built on top of [peetzweg/opendisplay](https://github.com/peetzweg/opendisplay).
This package fixes three upstream defects **without modifying any OpenDisplay
code** — everything is done by small external scripts, so upstream updates
keep working.

Tested on: both laptops running X11 + Cinnamon (Linux Mint 21.3 receiver).
Result: clean picture with your real wallpaper, a freely moving cursor,
~58 fps over Wi-Fi.

## The problems it solves

### 1. Cursor pinned to one spot, jittering ([upstream issue #284](https://github.com/peetzweg/opendisplay/issues/284))

The Linux receiver's gtk sink continuously reports **its own local pointer
position** back to the sender as touch input — even when nobody touches it
(a stationary pointer inside the fullscreen window gets re-reported as GTK
re-fires motion events). Every report warps the sender's cursor back to that
spot. In a debug log this looks like thousands of identical
`touch Moved 0.394,0.630` lines — and the flood also strangles the stream
down to ~3 fps.

**Fix:** a tiny TCP proxy sits in front of the receiver and drops only the
input frames (`touch`/`scroll`/`pencil`/`proximity`) from the control
protocol. Everything else — handshake, ping/pong, stats, video, cursor —
passes through untouched. Input types are identified by the JSON `"type"`
field of each length-prefixed protocol frame; framing is reassembled
correctly across arbitrary TCP segmentation.

Cost: you can't use the receiver laptop's own keyboard/touchpad as input.
You control everything from the main laptop anyway — that input path was
the bug, not a feature, for this use case.

### 2. Colored stripes instead of the desktop picture

Two independent causes, both fixed:

- **Zombie virtual displays.** Senders that died without cleanup leave
  `disconnected` outputs with live geometry in the X screen layout, which
  corrupts capture. Fixed by running `od-sender clean` before every connect
  (built into the launcher).
- **Cinnamon never paints the wallpaper there.** The virtual output is a
  force-enabled disconnected connector; Cinnamon's `nemo-desktop` doesn't
  consider it a real monitor, so the framebuffer region keeps uninitialized
  GPU memory — visible as horizontal colored stripes. Regular windows are
  unaffected (X11 paints them directly into the framebuffer — proven: apps
  render pixel-perfect there). Fixed by displaying the **same wallpaper
  image** in a borderless, always-below window covering exactly the virtual
  output. It reads your current wallpaper from Cinnamon settings on every
  connect, so changing wallpaper changes it on the second display too.

### 3. No cursor visible on the receiver

The receiver binds its cursor UDP side channel to the same address as
`--listen`. Fixed: UDP forwarding for the cursor port, with the `cursorPort`
field in the protocol handshake rewritten on the fly.

## Architecture

```
SENDER laptop (your main machine)            RECEIVER laptop (acts as monitor)

od-sender connect <ip>:9000 ────TCP────> input-filter proxy :9000 ──> od-receiver 127.0.0.1:9100
  (H.264 video + control in one TCP)      (drops input frames only)     (flatpak, fullscreen)
od-sender ────UDP :9001───────────────> cursor UDP forward :9001 ───> cursor chan 127.0.0.1:9101
```

Externally the receiver exposes only the original ports (9000/tcp,
9001/udp). The real receiver sockets sit on loopback.

## Installation

### Receiver laptop (the one used as a monitor)

```bash
# 1. Install the official receiver flatpak from
#    https://github.com/peetzweg/opendisplay/releases
flatpak install --user od-receiver-x86_64.flatpak

# 2. Clone this repo and run the installer:
bash install-receiver.sh

# 3. Firewall (if ufw is active):
sudo ufw allow 9000/tcp comment 'opendisplay control+video'
sudo ufw allow 9001/udp comment 'opendisplay cursor'
```

This installs the proxy, launcher scripts, and a **Second Display Receiver**
desktop icon.

### Sender laptop (your main machine)

```bash
# 1. Install the official od-sender binary from the releases page
#    into ~/.local/bin/od-sender (chmod +x)

# 2. Run:
bash install-sender.sh
```

Requires `python3-gi` (present by default on Mint/Ubuntu desktops).

This installs scripts into `~/bin` and a **Second Display** desktop icon.

## Usage

- On the **receiver** laptop: click **Second Display Receiver** once.
  Its screen goes fullscreen black — it's ready. (Click again to stop.)
- On the **sender** laptop: click **Second Display**. The second laptop
  becomes a monitor placed right of your main screen — drag windows onto it.
  Click the icon again to disconnect.
- Terminal equivalent on the sender: `~/bin/od-extend.sh` (Ctrl+C to stop).

## Known limitations (all upstream, none introduced here)

- **Popup menus may open at the right edge of the main screen** instead of
  on the second display (e.g. dropdowns in LibreOffice). Cinnamon's window
  manager doesn't treat the force-enabled output as a real monitor and
  clamps popup placement to the nearest known monitor. Regular windows are
  unaffected.
- **Latency note:** the receiver uses the software decoder (`avdec_h264`)
  because it measured 2x faster than the VA-API hardware decoder on the test
  hardware (decode median 8 ms vs 17 ms, p95 16 ms vs 25–32 ms) — the
  hardware pipeline's buffering costs more than its speed saves at
  1920x1200. Software decode costs some CPU on the receiver laptop.
  The network itself is only ~5 ms of the pipeline; a wired link would
  accelerate the smallest part.
- Wayland compositors are out of scope for this fixpack.
- X11/Cinnamon-specific: the wallpaper fix and the popup quirk are tied to
  how Cinnamon handles outputs. Other DEs may behave differently.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Cursor pinned/jittering, stream at ~3 fps | Receiver runs without the filter (e.g. started from the original flatpak icon, which also conflicts on port 9000) | Always use the **Second Display Receiver** icon or `~/od-receiver-noinput.sh` |
| Colored stripes after a sender crash | Zombie virtual displays | `od-sender clean` (the launcher already does this on every connect) |
| Cannot connect at all | Firewall on the receiver | Step 3 of the receiver install |
| Desktop icon does nothing on first click | Cinnamon launcher trust | Right-click icon → Allow Launching |

Logs: sender `~/.local/state/od-extend.log`; receiver `~/od-receiver.log`;
filter `~/od-input-filter.log` (its dropped-frame counter is proof the
filter is alive).

## Relationship to upstream

- No OpenDisplay code is modified; the fixpack works with stock upstream
  binaries. License of opendisplay itself: GPL-3.0.
- The proper upstream fix would be a `--no-input` receiver flag (~20 lines
  in `linux/crates/od-receiver/src/gtk_ui.rs`); this repo's approach is a
  compatible workaround until that lands.
