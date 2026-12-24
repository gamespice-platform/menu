#!/usr/bin/env bash
# Opens the start menu in a native window that is never resized and saves every page to screenshots/start/;
# fails when a page opens scrolled away from its top. Run it on a GPU box: gpu.sh shot.
#
#   tools/start_menu_shot.sh [WxH ...] [-- --shell --signed --sample --pages=home,store --tag=after]
set -uo pipefail
cd "$(dirname "$0")/.."
sizes=()
while [ $# -gt 0 ] && [ "$1" != -- ]; do sizes+=("$1"); shift; done
[ $# -gt 0 ] && shift
[ ${#sizes[@]} -gt 0 ] || sizes=(1152x648 1920x1080)
out=screenshots/start
mkdir -p "$out"
rc=0
for size in "${sizes[@]}"; do
	timeout 120 xvfb-run -a -s "-screen 0 ${size}x24" godot --path . --resolution "$size" \
		res://examples/start_menu_shot.tscn -- --out="$out" "$@" || rc=1
done
exit $rc
