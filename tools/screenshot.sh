#!/usr/bin/env bash
# Renders the demo's every screen, in several themes, to screenshots/.
#
#   tools/screenshot.sh
#   tools/screenshot.sh start [WxH ...] [-- options]   the start menu instead (tools/start_menu_shot.sh)
#
# xvfb-run because this needs a rendering context; `--headless` gives a null renderer and
# every frame it saves is empty.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ "${1:-}" = start ]; then shift; exec bash tools/start_menu_shot.sh "$@"; fi
mkdir -p screenshots
exec timeout 180 xvfb-run -a godot --path . --resolution 1600x900 --script tools/screenshot.gd
