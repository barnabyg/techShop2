extends SceneTree

## Frame-time baseline at the project viewport size (2560x1440), issue #6.
## Run WINDOWED (not --headless: the dummy rendering driver reports no real
## frame times):
##
##     godot --path . -s scripts/frame_time_baseline.gd
##
## Instantiates the main scene, warms up, samples process frame times, and
## writes docs/frame-time-baseline.json. Stability only: this records frame
## times, it is not an fps gate. Headless runs are labelled as such and must
## not be cited as a GPU baseline.

const OUTPUT_PATH: String = "res://docs/frame-time-baseline.json"
const WARMUP_FRAMES: int = 60
const SAMPLE_FRAMES: int = 300


func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/shop.tscn") as PackedScene
	if packed == null:
		printerr("frame-time-baseline: shop.tscn failed to load")
		quit(1)
		return
	root.add_child(packed.instantiate())
	await process_frame
	await process_frame
	# Sizes set in _initialize are clamped before the window exists; apply
	# them once the window is up, then let the resize take effect.
	DisplayServer.window_set_size(Vector2i(2560, 1440))
	root.size = Vector2i(2560, 1440)
	await process_frame
	await process_frame
	for _i: int in WARMUP_FRAMES:
		await process_frame
	var samples: Array[float] = []
	for _i: int in SAMPLE_FRAMES:
		var frame_start: int = Time.get_ticks_msec()
		await process_frame
		samples.append(float(Time.get_ticks_msec() - frame_start) / 1000.0)
	var sorted: Array[float] = samples.duplicate()
	sorted.sort()
	var total: float = 0.0
	for sample: float in samples:
		total += sample
	var mean: float = total / float(samples.size()) if not samples.is_empty() else 0.0
	var window_size: Vector2i = DisplayServer.window_get_size()
	var viewport_size: Vector2i = root.size
	var result: Dictionary = {
		"headless": DisplayServer.get_name() == "headless",
		"viewport": [viewport_size.x, viewport_size.y],
		"window": [window_size.x, window_size.y],
		"warmup_frames": WARMUP_FRAMES,
		"sample_frames": samples.size(),
		"frame_time_ms":
		{
			"mean": _to_ms(mean),
			"p50": _to_ms(sorted[samples.size() / 2]) if not samples.is_empty() else 0.0,
			"p95":
			(
				_to_ms(sorted[int(float(samples.size() - 1) * 0.95)])
				if not samples.is_empty()
				else 0.0
			),
			"max": _to_ms(sorted[sorted.size() - 1]) if not sorted.is_empty() else 0.0,
		},
		"mean_fps": (1.0 / mean) if mean > 0.0 else 0.0,
		"stable": samples.size() == SAMPLE_FRAMES,
	}
	var file: FileAccess = FileAccess.open(OUTPUT_PATH, FileAccess.WRITE)
	if file == null:
		printerr("frame-time-baseline: could not write " + OUTPUT_PATH)
		quit(1)
		return
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print("frame-time-baseline: wrote " + OUTPUT_PATH)
	print(JSON.stringify(result, "\t"))
	quit(0)


func _to_ms(seconds: float) -> float:
	return roundf(seconds * 1000.0 * 100.0) / 100.0
