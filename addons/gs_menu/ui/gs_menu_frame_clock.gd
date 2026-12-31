class_name GSMenuFrameClock
extends GSSimMenuFrameClock

## Wall-clock frame times split into physics, script, render and the wait before the next frame. Example: docs/examples.md.
## Not the process delta, which is smoothed and clamped; this reads the clock at the first physics_frame, process_frame, frame_pre_draw and frame_post_draw of each iteration, and `wait` is what is left (frame cap, vsync, a browser's wait).
## Engine.get_monitor's TIME_PROCESS is the slowest frame of the last second, not a per-frame figure. Headless there is no draw, so render is 0.

## Frames kept, at the frame rate: four seconds at 240 fps, sixteen at 60.
const KEPT := 960

## A frame this long is a hitch: three frames at 60 fps, a visible stall.
const HITCH_MS := 50.0

## Seconds a hitch is remembered for [method summary]'s count.
const HITCH_WINDOW_SEC := 60.0
