extends SceneTree

## Build gate for the Readability Gallery (issue #5), run headless by
## tools/verify.py after the automated tests:
##
##   godot --headless -s scripts/gallery_verify.gd
##
## Runs GalleryChecks.run_checks() against a fresh gallery instance
## (pure scene-data checks, headless-safe) and then
## GalleryChecks.check_goldens(). Exits 0 when the deterministic
## checks pass and the golden diff either passes or is explicitly
## skipped (no approved goldens / no windowed captures available);
## exits 1 on any deterministic failure or any golden-diff failure.
## It never reports a golden-diff PASS when no diff ran.

const GALLERY_SCENE: String = "res://scenes/gallery.tscn"


func _initialize() -> void:
	var packed: PackedScene = load(GALLERY_SCENE) as PackedScene
	if packed == null:
		printerr("gallery-verify: FAIL gallery scene failed to load: %s" % GALLERY_SCENE)
		quit(1)
		return
	var gallery: Gallery = packed.instantiate() as Gallery
	root.add_child(gallery)
	await process_frame
	await process_frame
	var results: Dictionary = GalleryChecks.load_default().run_checks(gallery)
	var deterministic_passed: bool = bool(results.get("passed", false))
	print("gallery-verify: deterministic checks %s" % ("PASS" if deterministic_passed else "FAIL"))
	var golden: Dictionary = GalleryChecks.check_goldens()
	if bool(golden.get("skipped", false)):
		print("gallery-verify: golden diff SKIPPED (%s)" % String(golden.get("reason", "")))
	elif bool(golden.get("passed", false)):
		print("gallery-verify: golden diff PASS")
	else:
		print("gallery-verify: golden diff FAIL")
	if deterministic_passed and bool(golden.get("passed", false)):
		quit(0)
	else:
		quit(1)
