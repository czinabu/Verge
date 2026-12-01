extends Node
# Project Ares workaround for Material Maker's command-line export crash
# (upstream issue RodZill4/material-maker#1506, still present in 1.8).
#
# mm_renderer creates its local RenderingDevice on a worker thread and does not wait for it.
# parse_args.gd (the main scene) starts a --export-material run in its _ready and compiles a
# compute shader on mm_renderer.rendering_device while it is still null -> access violation
# (exit code -1073741819 / 0xC0000005) right after "Output dir:".
#
# override.cfg registers this script as the last autoload, so its _ready runs after
# mm_renderer's and before the main scene's. It blocks until the device exists.

const TIMEOUT_MS : int = 30000

func _ready() -> void:
	var renderer : Node = get_node_or_null("/root/mm_renderer")
	if renderer == null:
		return
	var t0 : int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < TIMEOUT_MS:
		var mutex = renderer.get("rendering_mutex")
		if mutex == null:
			# Renderer not using a thread: device is created synchronously.
			if renderer.get("rendering_device") != null:
				break
		elif mutex.try_lock():
			var running : bool = renderer.get("rendering_thread_running")
			var device = renderer.get("rendering_device")
			mutex.unlock()
			if device != null and not running:
				break
		OS.delay_msec(5)
	print("mm_wait_device: rendering device ready after %d ms" % (Time.get_ticks_msec() - t0))
