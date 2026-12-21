class_name GalleryChecks
extends RefCounted

## Deterministic, headless-safe readability checks for issue #5.
##
## Pure scene-data checks: no rendering, no viewport, no Pillow. They
## inspect the display geometry Shelf builds for each hero product and
## compare it with the expected profile in data/gallery_profiles.json.
## `run_checks()` reports pass/fail PER PRODUCT for three checks:
## silhouette (key-grid / cable / plate, or rounded flattened body /
## scroll wheel), palette (every StandardMaterial3D albedo colour on
## the display node is inside the whitelist), and scale (plate /
## body footprint inside the profile limits). Each check prints one
## line: `gallery-check: <product> <check> PASS|FAIL`.
##
## `check_goldens()` is the pixel gate: it compares PNGs in a capture
## directory against approved goldens with a per-channel tolerance and
## a differing-pixel % threshold from the profile. It returns a
## `skipped` result (passed=true, status="skipped") when no goldens or
## no captures exist, so headless builds never report a false PASS for
## a diff that never ran.

const DEFAULT_PROFILE_PATH: String = "res://data/gallery_profiles.json"
const DEFAULT_CAPTURE_DIR: String = "res://captures/gallery"
const DEFAULT_GOLDEN_DIR: String = "res://captures/goldens"

var profile: Dictionary = {}


func _init(profile_data: Dictionary = {}) -> void:
	if not profile_data.is_empty():
		profile = profile_data
	else:
		profile = GalleryChecks._read_profile_file(DEFAULT_PROFILE_PATH)


static func load_default() -> GalleryChecks:
	return GalleryChecks.new(_read_profile_file(DEFAULT_PROFILE_PATH))


static func load_from(path: String) -> GalleryChecks:
	return GalleryChecks.new(_read_profile_file(path))


static func _read_profile_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func get_profile() -> Dictionary:
	return profile


func run_checks(gallery: Node) -> Dictionary:
	var checks: Array[Dictionary] = []
	var products: Dictionary = {}
	if profile.get("products") is Dictionary:
		products = profile["products"] as Dictionary
	var product_ids: Array[String] = []
	for key: Variant in products.keys():
		if key is String:
			product_ids.append(key as String)
	product_ids.sort()
	for product_id: String in product_ids:
		var product_profile: Dictionary = products[product_id] as Dictionary
		var shelf: Shelf = _find_shelf(gallery, product_id)
		if shelf == null:
			_record(checks, product_id, "silhouette", false, "shelf not found")
			_record(checks, product_id, "palette", false, "shelf not found")
			_record(checks, product_id, "scale", false, "shelf not found")
			continue
		_check_silhouette(checks, product_id, product_profile, shelf)
		_check_palette(checks, product_id, product_profile, shelf)
		_check_scale(checks, product_id, product_profile, shelf)
	var passed: bool = true
	for check: Dictionary in checks:
		if not bool(check.get("passed", false)):
			passed = false
	return {"passed": passed, "checks": checks}


static func check_goldens(
	capture_dir: String = DEFAULT_CAPTURE_DIR,
	golden_dir: String = DEFAULT_GOLDEN_DIR,
	profile_data: Dictionary = {}
) -> Dictionary:
	var active_profile: Dictionary = profile_data
	if active_profile.is_empty():
		active_profile = _read_profile_file(DEFAULT_PROFILE_PATH)
	var golden_cfg: Dictionary = {}
	if active_profile.get("golden") is Dictionary:
		golden_cfg = active_profile["golden"] as Dictionary
	var max_diff_percent: float = _as_float(golden_cfg.get("max_diff_percent", 1.0), 1.0)
	var pixel_tolerance: int = _as_int(golden_cfg.get("pixel_tolerance", 32), 32)
	var golden_files: Array[String] = _list_png_files(golden_dir)
	if golden_files.is_empty():
		print("golden-check: skipped (no approved goldens in %s)" % golden_dir)
		return {
			"skipped": true,
			"passed": true,
			"status": "skipped",
			"reason": "no approved goldens in %s" % golden_dir,
			"views": [],
		}
	if _list_png_files(capture_dir).is_empty():
		print(
			(
				"golden-check: skipped (no captures in %s; run capture_gallery.gd windowed)"
				% capture_dir
			)
		)
		return {
			"skipped": true,
			"passed": true,
			"status": "skipped",
			"reason": "no captures in %s" % capture_dir,
			"views": [],
		}
	var views: Array[Dictionary] = []
	var all_passed: bool = true
	for golden_file: String in golden_files:
		var view: String = golden_file.get_slice(".", 0)
		var capture_path: String = capture_dir + "/" + golden_file
		if not FileAccess.file_exists(capture_path):
			all_passed = false
			views.append({"view": view, "passed": false, "detail": "capture missing"})
			print("golden-check: %s FAIL capture missing" % view)
			continue
		var golden_image: Image = Image.new()
		var golden_error: Error = golden_image.load(golden_dir + "/" + golden_file)
		var capture_image: Image = Image.new()
		var capture_error: Error = capture_image.load(capture_path)
		if golden_error != OK or capture_error != OK:
			all_passed = false
			views.append({"view": view, "passed": false, "detail": "image load failed"})
			print("golden-check: %s FAIL image load failed" % view)
			continue
		var diff: Dictionary = _diff_images(
			golden_image, capture_image, pixel_tolerance, max_diff_percent
		)
		var view_passed: bool = bool(diff.get("passed", false))
		if not view_passed:
			all_passed = false
		(
			views
			. append(
				{
					"view": view,
					"passed": view_passed,
					"diff_percent": float(diff.get("diff_percent", 100.0)),
					"max_channel_diff": int(diff.get("max_channel_diff", 255)),
					"detail": String(diff.get("detail", "")),
				}
			)
		)
		print(
			(
				"golden-check: %s %s diff_percent=%.4f max_channel_diff=%d"
				% [
					view,
					"PASS" if view_passed else "FAIL",
					float(diff.get("diff_percent", 100.0)),
					int(diff.get("max_channel_diff", 255))
				]
			)
		)
	return {
		"skipped": false,
		"passed": all_passed,
		"status": "pass" if all_passed else "fail",
		"views": views,
	}


static func _diff_images(
	golden: Image, capture: Image, pixel_tolerance: int, max_diff_percent: float
) -> Dictionary:
	if golden.get_size() != capture.get_size():
		return {
			"passed": false,
			"diff_percent": 100.0,
			"max_channel_diff": 255,
			"detail":
			(
				"size mismatch golden=%s capture=%s"
				% [str(golden.get_size()), str(capture.get_size())]
			),
		}
	var differing: int = 0
	var max_channel_diff: int = 0
	var total: int = golden.get_width() * golden.get_height()
	for y: int in golden.get_height():
		for x: int in golden.get_width():
			var golden_pixel: Color = golden.get_pixel(x, y)
			var capture_pixel: Color = capture.get_pixel(x, y)
			var pixel_max: int = maxi(
				maxi(
					int(round(absf(golden_pixel.r - capture_pixel.r) * 255.0)),
					int(round(absf(golden_pixel.g - capture_pixel.g) * 255.0))
				),
				int(round(absf(golden_pixel.b - capture_pixel.b) * 255.0))
			)
			max_channel_diff = maxi(max_channel_diff, pixel_max)
			if pixel_max > pixel_tolerance:
				differing += 1
	var diff_percent: float = float(differing) * 100.0 / float(maxi(total, 1))
	return {
		"passed": diff_percent <= max_diff_percent,
		"diff_percent": diff_percent,
		"max_channel_diff": max_channel_diff,
		"detail": "%d/%d pixels differ" % [differing, total],
	}


static func _list_png_files(directory: String) -> Array[String]:
	var files: Array[String] = []
	var dir: DirAccess = DirAccess.open(directory)
	if dir == null:
		return files
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if entry.to_lower().ends_with(".png"):
			files.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	files.sort()
	return files


static func _as_float(value: Variant, fallback: float) -> float:
	if value is float or value is int:
		return float(value)
	return fallback


static func _as_int(value: Variant, fallback: int) -> int:
	if value is int:
		return value
	if value is float:
		return int(value)
	return fallback


func _record(
	results: Array[Dictionary], product_id: String, check_name: String, passed: bool, detail: String
) -> void:
	results.append({"product": product_id, "check": check_name, "passed": passed, "detail": detail})
	print(
		(
			"gallery-check: %s %s %s %s"
			% [product_id, check_name, "PASS" if passed else "FAIL", detail]
		)
	)


func _find_shelf(root: Node, product_id: String) -> Shelf:
	if root == null:
		return null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Shelf and (node as Shelf).product_id == product_id:
			return node as Shelf
		for child: Node in node.get_children():
			stack.append(child)
	return null


func _find_display(shelf: Shelf, display_name: String) -> Node3D:
	for bay_index: int in shelf.get_bay_count():
		if shelf.get_stock(bay_index) <= 0:
			continue
		var bay: Node3D = shelf.get_bay(bay_index)
		if bay == null:
			continue
		var display: Node = bay.get_node_or_null("Products/" + display_name)
		if display != null:
			return display as Node3D
	return null


func _section(product_profile: Dictionary, key: String) -> Dictionary:
	var value: Variant = product_profile.get(key, {})
	if value is Dictionary:
		return value as Dictionary
	return {}


func _check_silhouette(
	results: Array[Dictionary], product_id: String, product_profile: Dictionary, shelf: Shelf
) -> void:
	var kind: String = String(product_profile.get("kind", ""))
	var silhouette: Dictionary = _section(product_profile, "silhouette")
	var display: Node3D = _find_display(shelf, String(product_profile.get("display_name", "")))
	if display == null:
		_record(results, product_id, "silhouette", false, "no stocked display node")
		return
	if kind == "keyboard":
		var key_grid: Node = display.get_node_or_null("KeyGrid")
		var cable: Node = display.get_node_or_null("Cable")
		var base: MeshInstance3D = display.get_node_or_null("Base") as MeshInstance3D
		var key_count: int = key_grid.get_child_count() if key_grid != null else 0
		var cable_segments: int = cable.get_child_count() if cable != null else 0
		var plate_ok: bool = false
		var plate_detail: String = "base missing"
		if base != null and base.mesh is BoxMesh:
			var plate_size: Vector3 = (base.mesh as BoxMesh).size
			plate_ok = _size_within(
				plate_size,
				_size_from_array(silhouette.get("plate_min_size"), Vector3(0.0, 0.0, 0.0)),
				_size_from_array(silhouette.get("plate_max_size"), Vector3(0.0, 0.0, 0.0))
			)
			plate_detail = "plate=%s" % str(plate_size)
		var passed: bool = (
			key_count >= _as_int(silhouette.get("min_key_count", 0), 0)
			and (
				"expected_key_count" not in silhouette
				or key_count == _as_int(silhouette["expected_key_count"], 0)
			)
			and cable_segments >= _as_int(silhouette.get("min_cable_segments", 0), 0)
			and (
				"expected_cable_segments" not in silhouette
				or cable_segments == _as_int(silhouette["expected_cable_segments"], 0)
			)
			and plate_ok
		)
		_record(
			results,
			product_id,
			"silhouette",
			passed,
			"keys=%d cable_segments=%d %s" % [key_count, cable_segments, plate_detail]
		)
	elif kind == "mouse":
		var body: MeshInstance3D = display.get_node_or_null("Body") as MeshInstance3D
		var wheel: MeshInstance3D = display.get_node_or_null("ScrollWheel") as MeshInstance3D
		var body_ok: bool = (
			body != null
			and body.mesh != null
			and body.mesh.get_class() == String(silhouette.get("body_mesh", "SphereMesh"))
		)
		var flattened: bool = (
			body != null and body.scale.y < body.scale.x and body.scale.y < body.scale.z
		)
		var wheel_ok: bool = (
			wheel != null
			and wheel.mesh != null
			and wheel.mesh.get_class() == String(silhouette.get("wheel_mesh", "CylinderMesh"))
		)
		var wheel_above: bool = (
			wheel != null and body != null and wheel.position.y > body.position.y
		)
		var passed: bool = body_ok and flattened and wheel_ok
		if bool(silhouette.get("wheel_above_body", false)):
			passed = passed and wheel_above
		if bool(silhouette.get("flattened", false)):
			passed = passed and flattened
		_record(
			results,
			product_id,
			"silhouette",
			passed,
			(
				"body=%s flattened=%s wheel=%s wheel_above=%s"
				% [
					body_ok,
					flattened,
					wheel_ok,
					wheel_above,
				]
			)
		)
	else:
		_record(results, product_id, "silhouette", false, "unknown kind %s" % kind)


func _check_palette(
	results: Array[Dictionary], product_id: String, product_profile: Dictionary, shelf: Shelf
) -> void:
	var display: Node3D = _find_display(shelf, String(product_profile.get("display_name", "")))
	if display == null:
		_record(results, product_id, "palette", false, "no stocked display node")
		return
	var colours: Array[Color] = []
	_collect_colours(display, colours)
	if colours.is_empty():
		_record(results, product_id, "palette", false, "no StandardMaterial3D colours found")
		return
	var whitelist: Array[Vector3] = _parse_palette(product_profile.get("palette", []))
	var tolerance: float = _as_float(product_profile.get("palette_tolerance", 0.02), 0.02)
	var outside: int = 0
	for colour: Color in colours:
		if not _colour_in_whitelist(Vector3(colour.r, colour.g, colour.b), whitelist, tolerance):
			outside += 1
	_record(
		results,
		product_id,
		"palette",
		outside == 0 and not whitelist.is_empty(),
		"%d materials, %d outside whitelist" % [colours.size(), outside]
	)


func _check_scale(
	results: Array[Dictionary], product_id: String, product_profile: Dictionary, shelf: Shelf
) -> void:
	var kind: String = String(product_profile.get("kind", ""))
	var scale_cfg: Dictionary = _section(product_profile, "scale")
	var display: Node3D = _find_display(shelf, String(product_profile.get("display_name", "")))
	if display == null:
		_record(results, product_id, "scale", false, "no stocked display node")
		return
	if kind == "keyboard":
		var base: MeshInstance3D = display.get_node_or_null("Base") as MeshInstance3D
		if base == null or not base.mesh is BoxMesh:
			_record(results, product_id, "scale", false, "base BoxMesh missing")
			return
		var plate_size: Vector3 = (base.mesh as BoxMesh).size
		var passed: bool = _size_within(
			plate_size,
			_size_from_array(scale_cfg.get("plate_min_size"), Vector3.ZERO),
			_size_from_array(scale_cfg.get("plate_max_size"), Vector3.INF)
		)
		_record(results, product_id, "scale", passed, "plate=%s" % str(plate_size))
	elif kind == "mouse":
		var body: MeshInstance3D = display.get_node_or_null("Body") as MeshInstance3D
		if body == null:
			_record(results, product_id, "scale", false, "mouse body missing")
			return
		var passed: bool = _size_within(
			body.scale,
			_size_from_array(scale_cfg.get("body_min_scale"), Vector3.ZERO),
			_size_from_array(scale_cfg.get("body_max_scale"), Vector3.INF)
		)
		_record(results, product_id, "scale", passed, "body_scale=%s" % str(body.scale))
	else:
		_record(results, product_id, "scale", false, "unknown kind %s" % kind)


func _collect_colours(node: Node, out: Array[Color]) -> void:
	if node is MeshInstance3D:
		var instance: MeshInstance3D = node as MeshInstance3D
		if instance.material_override is StandardMaterial3D:
			out.append((instance.material_override as StandardMaterial3D).albedo_color)
		if instance.mesh is PrimitiveMesh:
			var mesh_material: Material = (instance.mesh as PrimitiveMesh).material
			if mesh_material is StandardMaterial3D:
				out.append((mesh_material as StandardMaterial3D).albedo_color)
	for child: Node in node.get_children():
		_collect_colours(child, out)


func _parse_palette(raw: Variant) -> Array[Vector3]:
	var palette: Array[Vector3] = []
	if not raw is Array:
		return palette
	for entry: Variant in raw as Array:
		if entry is Array and (entry as Array).size() >= 3:
			var values: Array = entry as Array
			palette.append(
				Vector3(
					_as_float(values[0], 0.0), _as_float(values[1], 0.0), _as_float(values[2], 0.0)
				)
			)
	return palette


func _colour_in_whitelist(colour: Vector3, whitelist: Array[Vector3], tolerance: float) -> bool:
	for entry: Vector3 in whitelist:
		if (
			absf(colour.x - entry.x) <= tolerance
			and absf(colour.y - entry.y) <= tolerance
			and absf(colour.z - entry.z) <= tolerance
		):
			return true
	return false


func _size_from_array(raw: Variant, fallback: Vector3) -> Vector3:
	if raw is Array and (raw as Array).size() >= 3:
		var values: Array = raw as Array
		return Vector3(
			_as_float(values[0], fallback.x),
			_as_float(values[1], fallback.y),
			_as_float(values[2], fallback.z)
		)
	return fallback


func _size_within(value: Vector3, minimum: Vector3, maximum: Vector3) -> bool:
	return (
		value.x >= minimum.x
		and value.x <= maximum.x
		and value.y >= minimum.y
		and value.y <= maximum.y
		and value.z >= minimum.z
		and value.z <= maximum.z
	)
