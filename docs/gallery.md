# Readability Gallery (issue #5)

The gallery proves the hero products read as themselves from
readability distances, independently of gameplay tickets. It shows
both hero shelves stocked on a neutral floor/back wall (no shop
clutter), with five fixed cameras. Deterministic (non-pixel) checks
run headless in every build; pixel captures and the golden diff run
windowed, because headless rendering cannot produce images (see
"Headless capture finding" below).

## Scene

`scenes/gallery.tscn`, root `Gallery` (`scripts/gallery.gd`,
`class_name Gallery`):

- `HeroKeyboardShelf` (`hero_keyboard`) at (-1.0, 0, 0) and
  `HeroMouseShelf` (`hero_mouse`) at (1.0, 0, 0), both facing +Z.
  Shelf positions and all camera transforms are set deterministically
  in `Gallery._ready()` from named constants, not hand-computed in
  the `.tscn`.
- Five `Camera3D` nodes, all `current = false` until the capture
  script activates one, FOV 50:

  | View | Target | Distance / placement |
  |---|---|---|
  | `Front3m` | shelf centre (0, 0.9, 0) | 3.0 m horizontal in front (+Z), at 1.6 m height |
  | `Angle45` | shelf centre | 3.0 m horizontal, 45 degrees azimuth from front, at 1.6 m height |
  | `OnShelf` | shelf centre | 1.75 m in front, at 0.9 m shelf height (1.0 m framed only 0.83 m either side at 50° FOV / 2560×1440, inside both shelf centres at ±1.0 m — issue #6) |
  | `Top` | shelf centre | 3.0 m directly above, looking straight down |
  | `Crop1p5m` | keyboard shelf centre (-1.0, 0.9, 0) | 1.5 m horizontal in front, at 1.3 m height |

  Distances above are horizontal (XZ) for all views except `Top`
  (vertical), as returned by `Gallery.get_view_distance()`; Front,
  Angle45 and Crop sit above target height so key grids and mouse
  tops read, while `OnShelf` stays at board height by definition.

  `Gallery.get_camera(name)`, `get_view_target(name)`,
  `get_view_distance(name)` and `get_view_names()` expose these for
  tests and the capture script.

## Capture

Windowed only (see below), from the repository root:

```powershell
& $env:GODOT_BIN --path . -s scripts/capture_gallery.gd
```

The script forces the viewport to 2560x1440, activates each camera
in `Gallery.VIEW_NAMES` order, waits frames, and saves
`captures/gallery/<view>.png` for all five views. `captures/gallery/`
is gitignored. To approve the current captures as the new goldens:

```powershell
& $env:GODOT_BIN --path . -s scripts/capture_gallery.gd -- --update-goldens
```

(or set `GALLERY_UPDATE_GOLDENS=1`). Goldens land in
`captures/goldens/<view>.png`, which is tracked. To compare existing
captures against goldens without recapturing:

```powershell
& $env:GODOT_BIN --path . -s scripts/capture_gallery.gd -- --check-goldens
```

## Deterministic checks (headless, every build)

`scripts/gallery_checks.gd` (`class_name GalleryChecks`,
`RefCounted`) compares built display geometry against
`data/gallery_profiles.json` — pure scene-data checks, no rendering,
no Pillow dependency. `GalleryChecks.load_default().run_checks(gallery)`
prints one line per check and returns
`{"passed": bool, "checks": [{product, check, passed, detail}, ...]}`:

- **silhouette** — keyboard: key-grid count (55), cable segments
  (6), plate footprint; mouse: rounded `SphereMesh` body,
  flattened ellipsoid, `CylinderMesh` scroll wheel above the body.
- **palette** — every `StandardMaterial3D` albedo colour collected
  from the display nodes must be within `palette_tolerance` of a
  whitelist entry in the profile.
- **scale** — keyboard plate size and mouse body scale inside the
  profile limits.

One line per check, e.g.:

```
gallery-check: hero_keyboard silhouette PASS keys=55 cable_segments=6 plate=(0.44, 0.025, 0.16)
gallery-check: hero_mouse scale PASS body_scale=(0.07, 0.022, 0.11)
```

`tools/verify.py` runs these through
`godot --headless -s scripts/gallery_verify.gd` after the headless
tests, before the pin check. `gallery_verify.gd` also runs the
golden diff (`GalleryChecks.check_goldens()`): it exits 0 only when
the deterministic checks pass and the golden diff passes **or is
explicitly skipped** (no approved goldens, or no windowed captures
present). A skip prints `golden-check: skipped (...)` and
`gallery-verify: golden diff SKIPPED (...)` — never a PASS for a
diff that did not run.

## Golden-screenshot diff

`GalleryChecks.check_goldens(capture_dir, golden_dir)` (defaults
`res://captures/gallery` and `res://captures/goldens`) loads golden
and capture PNGs with Godot's `Image`, compares pixels with a
per-channel tolerance and reports differing-pixel % and max channel
diff per view. A view fails when differing-pixel % exceeds
`golden.max_diff_percent` (1.0) in `data/gallery_profiles.json`.
Missing capture directories, missing goldens, missing individual
captures and load failures are handled explicitly; identical PNGs
pass and changed PNGs fail (covered by synthetic-PNG tests in
`tests/run_tests.gd`).

## Headless capture finding (measured)

Probed on Godot 4.8.stable.official.6b1d9928d, Windows, GL
Compatibility, before any gallery code was written (throwaway
`SceneTree` probe, since deleted):

- `godot --headless -s <probe>` loading `scenes/shop.tscn`: viewport
  size `(64, 64)`, `DisplayServer.get_name()` = `headless`,
  `root.get_viewport().get_texture().get_image()` returned `null`
  with `ERROR: Parameter "t" is null` from the dummy rendering
  driver's texture storage. No PNG could be produced.
- The same probe without `--headless` (NVIDIA RTX 3090, OpenGL 3.3
  Compatibility): viewport `(1924, 1061)` (the OS window, not the
  project's 2560x1440), image present, 793 distinct sampled colours,
  non-blank centre pixel, `save_png` succeeded (394,531 bytes).

Conclusions enforced in code: headless capture is impossible with
the dummy driver, so `scripts/capture_gallery.gd` refuses to run
with `--headless` and forces 2560x1440 itself; no blank/black
goldens were committed; the deterministic CV runs headless in
`verify.py` and the golden gate skips cleanly when no renderable
viewport or goldens are available. CI therefore needs no Xvfb or
display change: `verify.py` stays green on `ubuntu-latest` without
one, and `.github/workflows/verify.yml` was not changed.
