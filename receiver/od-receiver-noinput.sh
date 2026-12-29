#!/bin/bash
# OpenDisplay receiver with the input backchannel stripped.
# Works around upstream issue peetzweg/opendisplay#284: the gtk sink keeps
# reporting the receiver laptop's own pointer position as touch input,
# which pins the sender's cursor (and floods the stream down to ~3 fps).
#
# Layout: sender -> proxy :9000 (input frames dropped) -> receiver 127.0.0.1:9100
#         sender -> UDP :9001 (cursor side channel)   -> receiver 127.0.0.1:9101
pkill -f "od_input_[f]ilter" 2>/dev/null
pkill -f "od-receiver --[l]isten" 2>/dev/null
sleep 0.5
nohup python3 "$HOME/od_input_filter_proxy.py" 9000 9100 > "$HOME/od-input-filter.log" 2>&1 &
exec flatpak run app.opendisplay.Receiver --listen 127.0.0.1:9100 --decoder avdec_h264 "$@"
