#!/bin/sh
# Run only in a private X server/session bus or headless Wayland compositor.
set -eu
cd "$(dirname "$0")/../.."
exe=$(realpath "$1")
tmp=$(mktemp -d)
export GSK_RENDERER=cairo GTK_A11Y=none XDG_RUNTIME_DIR="$tmp"
cleanup() {
    if [ -n "$weston_pid" ]; then
        kill "$weston_pid" 2>/dev/null || :
        wait "$weston_pid" || :
    fi
    rm -rf "$tmp"
}
weston_pid=
trap cleanup EXIT
export GDK_BACKEND=x11 PEAKMON_DATA_DIR="$tmp/x11"
DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent xvfb-run -a timeout 40s "$exe" --smoke
echo "X11 without session bus passed"
dbus-run-session -- xvfb-run -a timeout 60s /usr/bin/python3 tests/desktop/watcher.py "$exe"

export PEAKMON_DATA_DIR="$tmp/wayland" GDK_BACKEND=wayland WAYLAND_DISPLAY=peakmon-test GDK_SCALE=2
weston --backend=headless --width=2560 --height=1600 --idle-time=0 --socket="$WAYLAND_DISPLAY" >"$tmp/weston.log" 2>&1 &
weston_pid=$!
for _ in $(seq 1 80); do
    if [ -S "$tmp/$WAYLAND_DISPLAY" ]; then break; fi
    sleep .1
done
if ! [ -S "$tmp/$WAYLAND_DISPLAY" ]; then cat "$tmp/weston.log"; exit 1; fi
dbus-run-session -- timeout 40s "$exe" --smoke --zh --dark --theme tests/contract/paper.peaktheme.json
echo "Wayland 2x passed"
