# Agent-vision calibration and Phase 0 gate (issue #6)

Evidence for the Phase 0 gate. The user 20-minute gate session is
**pending** — this document does not sign off the gate.

## Blind calibration method

- The five committed goldens (`captures/goldens/`) were copied to neutral
  filenames `capture-1..capture-5` in a shuffled order (seed 6) and read in
  batches of two, with no view names, labels, or prompts.
- Guesses were recorded in `data/calibration/blind-guesses.json` and
  committed **before** the mapping (`data/calibration/mapping.json`) was
  opened.
- Expected products and signature features per view come from the
  art-lead gold set in `data/gold_set.json`.
- Scored with `python tools/score_calibration.py --mapping data/calibration/mapping.json`.

## Results

| View | Expected | Predicted | Accuracy |
| --- | --- | --- | --- |
| Front3m (3 m) | keyboard, mouse | keyboard, mouse | 1.00 |
| Angle45 (3 m) | keyboard, mouse | keyboard, mouse | 1.00 |
| OnShelf (1 m) | keyboard, mouse | keyboard only | 0.50 |
| Top (3 m) | keyboard, mouse | keyboard, mouse | 1.00 |
| Crop1p5m (1.5 m) | keyboard | keyboard | 1.00 |
| **Overall** | 9 products | 8 correct, 0 false positives | **0.89** |

Front3m accuracy 1.00 and overall 0.89 both meet the ≥80% thresholds in
`data/gold_set.json`. Signature-feature recognition: keyboard 7/10,
mouse 6/8 (cable is not visible from straight front views, by geometry).

Confusion matrix (actual → predicted):

| Actual | keyboard | mouse | missed |
| --- | --- | --- | --- |
| keyboard | 5 | 0 | 0 |
| mouse | 1 | 3 | 0 |

The single `mouse → keyboard` cell is the OnShelf miss (predicted only a
keyboard sliver), not a true kind confusion.

## Failures — asset/camera problems, not prompt problems

- **OnShelf (1 m):** the frame is almost entirely shelf boards; only a
  sliver of a keyed plate is visible at the left edge and the mouse is
  out of frame. The camera sits between the two shelves at board height
  and is too close to frame either product. This is a camera-placement
  defect in `scripts/gallery.gd` (OnShelf position), not a product
  readability defect — the same products read clearly from the other
  four views. It is recorded as a failure and blocks a clean gate
  sign-off until the OnShelf camera is repositioned and re-calibrated
  or the user explicitly accepts the view as-is.

## Frame-time baseline (2560×1440)

`scripts/frame_time_baseline.gd` (windowed only — headless uses the dummy
rendering driver and reports no real frame times) instantiates the main
scene, warms up for 60 frames, and samples 300 process frames. Result
written to `docs/frame-time-baseline.json`:

- Viewport 2560×1440, NVIDIA GeForce RTX 3090, GL Compatibility
- Mean 8.33 ms, p50 8.0 ms, p95 9.0 ms, max 9.0 ms, mean 120 fps
- All 300 frames sampled, no crashes or hangs — **stable**

Frame times are display-refresh-bound (120 Hz), so this proves stability
at 2560×1440, not GPU headroom. Re-run with:

```powershell
& $env:GODOT_BIN --path . -s scripts/frame_time_baseline.gd
```

## Phase 0 gate

| Criterion | Evidence | Status |
| --- | --- | --- |
| Oracle sale (stock, pick, pay) | #4 `SaleBot` automated check in `python tools/verify.py` | Pass (automated) |
| Readability at 3 m | Blind calibration: Front3m 100%, overall 89% | Pass, with OnShelf defect recorded above |
| Stability at 2560×1440 | Frame-time baseline: 300/300 frames, no crash/hang | Pass |
| Movement feel | Manual test in `docs/verification.md` (WASD, walls, pointer lock) | **Pending user** |
| 20-minute gate session | User plays a full session and signs off | **Pending user** |

The gate is not signed off until the user runs the 20-minute session and
the OnShelf defect is fixed or explicitly accepted.
