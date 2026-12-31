class_name GSMenuNetStatPainter
extends RefCounted

## Draws a [GSMenuNetStat]'s graphs and text. Split out so the overlay stays under the size cap; it only calls the host's draw methods, so it must run inside the host's `_draw`.

## What a part of the frame is drawn in: physics, script, render, unless the theme names `net_physics`, `net_script` or `net_render`.
## The wait is the bar's own colour, by the frame's total, so the bar's height still reads at a glance.
var ns: GSMenuNetStat


func _init(p_host: GSMenuNetStat) -> void:
	ns = p_host


func forget() -> void:
	ns._plate = null


func paint() -> void:
	ns.stock_paint()
