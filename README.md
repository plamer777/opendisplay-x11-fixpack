# OpenDisplay X11 Fixpack — a Linux laptop as a proper second monitor

Use a second Linux laptop as a wireless external monitor for your main one,
built on top of [peetzweg/opendisplay](https://github.com/peetzweg/opendisplay).
This package fixes the upstream defects that make the stock setup unusable on
X11/Cinnamon — **without modifying any OpenDisplay code** — everything is done
by small external scripts, so upstream updates keep working.

Tested on: both laptops running X11 + Cinnamon (Linux Mint 21.3 receiver).
Result: clean picture with your real wallpaper, correct popup menus,
full maximized windows on the second display, a freely moving cursor,
~58 fps over Wi-Fi.

## The problems it solves

### 1. Cursor pinned to one spot, jittering ([upstream issue #284](https://github.com/peetzweg/opendisplay/issues/284))

The Linux receiver's gtk sink continuously reports **its own local pointer
position** back to the sender as touch input — even when nobody touches it.
Every report warps the sender's cursor back to that spot, and the flood also
strangles the stream down to ~3 fps.

**Fix:** a tiny TCP proxy sits in front of the receiver and drops only the
input frames (`touch`/`scroll`/`pencil`/`proximity`) from the control
protocol. Everything else — handshake, ping/pong, stats, video, cursor —
passes through untouched.

Cost: you can't use the receiver laptop's own keyboard/touchpad as input.
You control everything from the main laptop anyway.

### 2. Fake-monitor syndrome: striped background, clamped popups, zombie displays

Stock od-sender creates its streaming surface by force-enabling a
*disconnected* output connector through RandR. Everything downstream hated
that trick:

- **Cinnamon never painted the wallpaper** there — `nemo-desktop` doesn't
  consider a disconnected output a real monitor, so the region showed
  uninitialized GPU memory (colored stripes).
- **Popup menus opened at the right edge of the main screen** (e.g.
  LibreOffice dropdowns). GTK builds its monitor list only from *connected*
  outputs, so applications knew just one monitor and clamped popup
  positions into it — the X coordinate got clamped while Y survived.
- **Zombie virtual displays:** senders that died without cleanup left
  force-enabled outputs with live CRTCs, corrupting the framebuffer layout
  (the X screen grew wider than the real outputs — dead strips past the
  right edge, shifted wallpaper, garbage capture).

**Fix:** the HDMI connector is force-enabled **at kernel level**
(DRM debugfs `force` attribute, applied by a tiny sudoers-allowlisted
helper — no reboot, no GRUB edit, no permanent phantom monitor). The output
becomes genuinely *connected*, so Cinnamon paints wallpaper natively, GTK
sees both monitors, popups land exactly where they belong, and windows can
maximize on the second display properly. od-sender is then started with
`--output HDMI-A-0`, which makes it capture this existing output while
**creating nothing at all** (its own log: *"streaming existing output …
creates outputs no"*) — zombie displays are impossible by design. The
launcher's legacy zombie sweep stays as a safety net for sessions from
before this scheme.

The kernel force is re-applied on every connect (idempotently) and does not
survive reboot — the machine boots completely stock, no phantom monitor at
login. When you disconnect, the launcher switches the output off, so the
cursor and windows never wander into an invisible area.

### 3. No cursor visible on the receiver

The receiver binds its cursor UDP side channel to the same address as
`--listen`. Fixed: UDP forwarding for the cursor port, with the `cursorPort`
field in the protocol handshake rewritten on the fly.

## Architecture

```
SENDER laptop (main machine)                 RECEIVER laptop (acts as monitor)

kernel-forced connected HDMI output
od-sender --output HDMI-A-0 (capture only,
  creates nothing)
        │
        │ H.264 video + control, one TCP
        ▼
  input-filter proxy :9000 ──────> od-receiver 127.0.0.1:9100
  (drops input frames only)        (flatpak, fullscreen)
  cursor UDP forward :9001 ──────> cursor chan 127.0.0.1:9101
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

### Sender laptop (your main machine)

```bash
# 1. Install the official od-sender binary from the releases page
#    into ~/.local/bin/od-sender (chmod +x)

# 2. Run (asks your sudo password once, for the kernel-force helper):
bash install-sender.sh
```

Requires `python3-gi` (present by default on Mint/Ubuntu desktops) — only
used by the legacy wallpaper fallback now.

What the installer does: copies the scripts into `~/bin`, installs the
**Second Display** desktop icon, and sets up `/usr/local/bin/od-force-hdmi`
with a sudoers rule that allows exactly that one command without a
password. The helper does nothing but write `on` into the DRM debugfs
`force` attribute of the HDMI connector — inspect it before installing,
it's 5 lines.

Note: the scripts assume the connector names `HDMI-A-1` (kernel) /
`HDMI-A-0` (xrandr) and a 1920x1200 panel. Check with `xrandr` and
`ls /sys/class/drm/` — adjust the `OUTPUT`/`MODE` variables at the top of
`od-extend.sh` and the connector name in `od-force-hdmi` if yours differ.

## Usage

- On the **receiver** laptop: click **Second Display Receiver** once.
  Its screen goes fullscreen black — it's ready. (Click again to stop.)
- On the **sender** laptop: click **Second Display**. The second laptop
  becomes a real monitor placed right of your main screen — drag windows,
  maximize them, use dropdowns. Click the icon again to disconnect.
- Terminal equivalent on the sender: `~/bin/od-extend.sh` (Ctrl+C to stop).

## Known limitations

- **Latency note:** the receiver uses the software decoder (`avdec_h264`)
  because it measured 2x faster than the VA-API hardware decoder on the
  test hardware (decode median 8 ms vs 17 ms) — the hardware pipeline's
  buffering costs more than its speed saves at 1920x1200. The network
  itself is only ~5 ms of the pipeline. On a congested 2.4 GHz Wi-Fi,
  dragging windows (full-screen bitrate spikes) is the worst case;
  a cleaner band helps more than anything else.
- X11/Cinnamon-specific: output management is tied to Xorg + Cinnamon.
  Wayland compositors are out of scope for this fixpack.
- The kernel-force does not survive suspend/resume testing yet — if the
  output disappears after resume, reconnecting re-applies it.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Cursor pinned/jittering, stream at ~3 fps | Receiver runs without the filter (e.g. started from the original flatpak icon, which also conflicts on port 9000) | Always use the **Second Display Receiver** icon or `~/od-receiver-noinput.sh` |
| Second screen frozen / dead strips past the right edge | Zombie outputs from pre-fixpack sessions | Reconnect — the launcher sweeps them. Manual: `xrandr --output <zombie> --off` |
| Popups back on the main screen | Kernel force lost (reboot happened — it's not persistent) | Just reconnect: the launcher re-applies it |
| Cannot connect at all | Firewall on the receiver | Step 3 of the receiver install |
| Desktop icon does nothing on first click | Cinnamon launcher trust | Right-click icon → Allow Launching |

Logs: sender `~/.local/state/od-extend.log`; receiver `~/od-receiver.log`;
filter `~/od-input-filter.log` (its dropped-frame counter is proof the
filter is alive).

## Relationship to upstream

- No OpenDisplay code is modified; the fixpack works with stock upstream
  binaries. License of opendisplay itself: GPL-3.0.
- The proper upstream fix for the input bug would be a `--no-input`
  receiver flag (~20 lines in `linux/crates/od-receiver/src/gtk_ui.rs`);
  this repo's proxy is a compatible workaround until that lands.
- The `--output` capture mode this fixpack relies on is already upstream —
  no patches needed there.
