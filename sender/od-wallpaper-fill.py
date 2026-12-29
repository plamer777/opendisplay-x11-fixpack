#!/usr/bin/env python3
"""Paint the desktop wallpaper onto the OpenDisplay virtual output.

Cinnamon's nemo-desktop does not extend its desktop window onto the
force-enabled disconnected outputs that od-sender uses, so the framebuffer
region shows uninitialized memory. Windows render fine there (they paint
directly), so this script shows the same wallpaper in a borderless,
below-everything window covering exactly the virtual output.

Usage: od-wallpaper-fill.py   (run while the virtual display exists)
Exits when the virtual output disappears.
"""

import re
import subprocess
import sys
import urllib.parse

import gi
gi.require_version("Gtk", "3.0")
from gi.repository import Gtk, Gdk, GdkPixbuf, GLib


def find_virtual_output():
    """Geometry of the od-sender virtual output: a 'disconnected' connector
    that nevertheless carries a mode, e.g. '1920x1200+1920+0'."""
    out = subprocess.run(["xrandr"], capture_output=True, text=True).stdout
    for line in out.splitlines():
        if "disconnected" in line:
            m = re.search(r"(\d+)x(\d+)\+(\d+)\+(\d+)", line)
            if m:
                w, h, x, y = (int(v) for v in m.groups())
                return x, y, w, h
    return None


def wallpaper_path():
    out = subprocess.run(
        ["gsettings", "get", "org.cinnamon.desktop.background", "picture-uri"],
        capture_output=True, text=True,
    ).stdout.strip().strip("'\"")
    if out.startswith("file://"):
        return urllib.parse.unquote(out[7:])
    return urllib.parse.unquote(out) if out else None


def main():
    geo = find_virtual_output()
    if not geo:
        print("no virtual output found", flush=True)
        return 1
    x, y, w, h = geo
    path = wallpaper_path()
    print(f"virtual output {w}x{h}+{x}+{y}, wallpaper: {path}", flush=True)

    win = Gtk.Window(type=Gtk.WindowType.TOPLEVEL)
    win.set_decorated(False)
    win.set_skip_taskbar_hint(True)
    win.set_skip_pager_hint(True)
    win.set_keep_below(True)
    win.set_accept_focus(False)
    win.move(x, y)
    win.set_default_size(w, h)
    # Realize at the target position before painting; type hint DESKTOP keeps
    # it under normal windows even if focus policies change.
    win.set_type_hint(Gdk.WindowTypeHint.DESKTOP)

    if path:
        pixbuf = GdkPixbuf.Pixbuf.new_from_file_at_scale(
            path, w, h, False)
        # scale-to-fill preserving aspect: crop overflow instead of letterbox
        sw, sh = pixbuf.get_width(), pixbuf.get_height()
        img = Gtk.Image.new_from_pixbuf(pixbuf)
    else:
        img = Gtk.Image()  # black fallback

    win.add(img)
    win.connect("destroy", Gtk.main_quit)
    win.show_all()
    win.move(x, y)  # some WMs re-place on show; pin again
    win.resize(w, h)

    def watch():
        if not find_virtual_output():
            Gtk.main_quit()
            return False
        return True

    GLib.timeout_add(3000, watch)
    Gtk.main()
    return 0


if __name__ == "__main__":
    sys.exit(main())
