extends SceneTree

## Windowed capture script for the Readability Gallery (issue #5).
##
##   godot --path . -s scripts/capture_gallery.gd
##   godot --path . -s scripts/capture_gallery.gd -- --update-goldens
##   godot --path . -s scripts/capture_gallery.gd -- --check-goldens
##
## Do NOT run with --headless: the dummy rendering driver returns a
## null viewport texture (measured on Godot 4.8 stable, see
## docs/gallery.md), so headless captures would be blank. This script
## refuses to run headless. It forces the viewport to 2560x1440,
## activates each of the five gallery cameras in order, waits frames,
## and saves res://captures/gallery/<view>.png. With
## --update-goldens (or GALLERY_UPDATE_GOLDENS=1) each capture is also
## copied to res://captures/goldens/<view>.png. --check-goldens runs
## only GalleryChecks.check_goldens() and exits 0 on pass/skip, 1 on
## failure. Generated captures are gitignored; only genuine goldens
## produced by a windowed run are committed.

const GALLERY_SCENE: String = "res://scenes/gallery.tscn"
const CAPTURE_DIR: String = "res://captures/gallery"
const GOLDEN_DIR: String = "res://captures/goldens"
const CAPTURE_SIZE: Vector2i = Vector2i(2560, 1440)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.has("--check-goldens"):
		var golden_result: Dictionary = GalleryChecks.check_goldens()
		quit(1 if not bool(golden_result.get("passed", false)) else 0)
		return
	if DisplayServer.get_name() == "headless":
		printerr(
			(
				"capture-gallery: refusing headless capture: dummy rendering "
				+ "driver returns a null viewport texture; run without --headless"
			)
		)
		quit(1)
		return
	var update_goldens: bool = args.has("--update-goldens") or _env_flag("GALLERY_UPDATE_GOLDENS")
	var packed: PackedScene = load(GALLERY_SCENE) as PackedScene
	if packed == null:
		printerr("capture-gallery: FAIL gallery scene failed to load: %s" % GALLERY_SCENE)
		quit(1)
		return
	var gallery: Gallery = packed.instantiate() as Gallery
	root.add_child(gallery)
	await process_frame
	await process_frame
	_ensure_capture_size()
	var all_ok: bool = true
	for view_name: String in gallery.get_view_names():
		var captured: bool = await _capture_view(gallery, view_name)
		if not captured:
			all_ok = false
		elif update_goldens:
			_update_golden(view_name)
	if all_ok:
		print("capture-gallery: all views captured to %s" % CAPTURE_DIR)
		quit(0)
	else:
		printerr("capture-gallery: FAIL one or more views failed to capture")
		quit(1)


func _env_flag(name: String) -> bool:
	var value: String = OS.get_environment(name).to_lower()
	return value == "1" or value == "true" or value == "yes"


func _ensure_capture_size() -> void:
	if root.get_viewport().size != CAPTURE_SIZE:
		root.size = CAPTURE_SIZE
	if DisplayServer.get_name() != "headless" and DisplayServer.window_get_size() != CAPTURE_SIZE:
		DisplayServer.window_set_size(CAPTURE_SIZE)


func _capture_view(gallery: Gallery, view_name: String) -> bool:
	var camera: Camera3D = gallery.get_camera(view_name)
	if camera == null:
		printerr("capture-gallery: FAIL camera not found: %s" % view_name)
		return false
	_ensure_capture_size()
	camera.current = true
	await process_frame
	await process_frame
	await process_frame
	_ensure_capture_size()
	var texture: Texture2D = root.get_viewport().get_texture()
	if texture == null:
		printerr("capture-gallery: FAIL viewport texture is null for %s" % view_name)
		return false
	var image: Image = texture.get_image()
	if image == null:
		printerr("capture-gallery: FAIL viewport image is null for %s" % view_name)
		return false
	if image.get_size() != CAPTURE_SIZE:
		print(
			(
				"capture-gallery: warning %s captured at %s, expected %s"
				% [view_name, str(image.get_size()), str(CAPTURE_SIZE)]
			)
		)
	var capture_path: String = CAPTURE_DIR + "/" + view_name + ".png"
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(CAPTURE_DIR)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CAPTURE_DIR))
	var error: Error = image.save_png(capture_path)
	if error != OK:
		printerr("capture-gallery: FAIL saving %s: error %d" % [capture_path, error])
		return false
	print("capture-gallery: %s -> %s (%s)" % [view_name, capture_path, str(image.get_size())])
	return true


func _update_golden(view_name: String) -> void:
	var source: String = CAPTURE_DIR + "/" + view_name + ".png"
	var destination: String = GOLDEN_DIR + "/" + view_name + ".png"
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(GOLDEN_DIR)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(GOLDEN_DIR))
	var error: Error = (
		DirAccess
		. copy_absolute(
			ProjectSettings.globalize_path(source),
			ProjectSettings.globalize_path(destination),
		)
	)
	if error != OK:
		printerr("capture-gallery: FAIL updating golden %s: error %d" % [destination, error])
	else:
		print("capture-gallery: golden updated -> %s" % destination)
