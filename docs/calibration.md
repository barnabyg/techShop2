# Agent-vision calibration and Phase 0 gate (issue #6)

Evidence for the Phase 0 gate. Signed off by the user on 2026-12-21
after the 20-minute gate session; see the gate table below.

## Blind calibration method

- The five committed goldens (`captures/goldens/`) are copied to neutral
  filenames `capture-1..capture-5` in a shuffled order and read in
  batches of two, with no view names, labels, or prompts.
- Guesses are recorded in `data/calibration/` (round 2 in
  `data/calibration/round-2/`) and committed **before** the mapping is
  opened (separate commits).
- Expected products and signature features per view come from the
  art-lead gold set in `data/gold_set.json`.
- Scored with `python tools/score_calibration.py --mapping data/calibration/mapping.json`
  (round 1, default guesses file) or
  `python tools/score_calibration.py --guesses data/calibration/round-2/blind-guesses.json --mapping data/calibration/round-2/mapping.json`
  (round 2).

## Round 1 (pre-fix, seed 6)

| View | Expected | Predicted | Accuracy |
| --- | --- | --- | --- |
| Front3m (3 m) | keyboard, mouse | keyboard, mouse | 1.00 |
| Angle45 (3 m) | keyboard, mouse | keyboard, mouse | 1.00 |
| OnShelf (1 m) | keyboard, mouse | keyboard only | 0.50 |
| Top (3 m) | keyboard, mouse | keyboard, mouse | 1.00 |
| Crop1p5m (1.5 m) | keyboard | keyboard | 1.00 |
| **Overall** | 9 products | 8 correct, 0 false positives | **0.89** |

Signature-feature recognition: keyboard 7/10, mouse 6/8. The single
`mouse -> keyboard` confusion-matrix cell was the OnShelf miss.

### Failure — camera problem, not a prompt problem

- **OnShelf (1 m):** the frame was almost entirely shelf boards; only
  a sliver of a keyed plate was visible at the left edge and the mouse
  was out of frame. At 1.0 m the 50° FOV at 2560×1440 frames only
  0.83 m either side of the centre, inside both shelf centres at
  ±1.0 m (keyboard plate edge ±1.22 m). Recorded as a failure, not
  auto-passed, and it blocked a clean gate sign-off.

## Fix and round 2 (seed 17)

`ON_SHELF_DISTANCE` in `scripts/gallery.gd` was moved from 1.0 m to
1.75 m (height unchanged at 0.9 m board height), so both shelf centres
and the keyboard plate edge fall inside the horizontal FOV. A headless
regression test in `tests/run_tests.gd` asserts each product extent's
angle from the camera forward stays inside the 2560×1440 horizontal
half-FOV. Only `captures/goldens/OnShelf.png` changed on recapture;
the other four captures were byte-identical to their goldens.

Round 2 blind results against the refreshed goldens:

| View | Expected | Predicted | Accuracy |
| --- | --- | --- | --- |
| Front3m (3 m) | keyboard, mouse | keyboard, mouse | 1.00 |
| Angle45 (3 m) | keyboard, mouse | keyboard, mouse | 1.00 |
| OnShelf (1.75 m) | keyboard, mouse | keyboard, mouse | 1.00 |
| Top (3 m) | keyboard, mouse | keyboard, mouse | 1.00 |
| Crop1p5m (1.5 m) | keyboard | keyboard | 1.00 |
| **Overall** | 9 products | 9 correct, 0 false positives | **1.00** |

Confusion matrix (actual -> predicted): keyboard 5/5, mouse 4/4,
no misses and no false positives. Signature-feature recognition:
keyboard 7/10, mouse 8/8. The remaining keyboard misses are the cable
from front/angle/shelf-height views: the cable runs back and up from
the plate, so it is not visible from straight front views by geometry
(it reads from Top and Crop1p5m). This is recorded, not treated as a
readability failure.

Front3m accuracy 1.00 and overall 1.00 both exceed the >=80%
thresholds in `data/gold_set.json`.

## Frame-time baseline (2560×1440)

`scripts/frame_time_baseline.gd` (windowed only — headless uses the dummy
rendering driver and reports no real frame times) instantiates the main
scene, warms up for 60 frames, and samples 300 process frames. Result
written to `docs/frame-time-baseline.json`:

- Viewport 2560×1440, NVIDIA GeForce RTX 3090, GL Compatibility
- Mean 8.33 ms, p50 8.0 ms, p95 9.0 ms, max 9.0 ms, mean 120 fps
- All 300 frames sampled, no crashes or hangs — **stable**

Frame times are display-refresh-bound (120 Hz), so this proves stability
at 2560×1440, not GPU headroom. The OnShelf fix touches only the
gallery scene, not the main scene, so this baseline is unaffected.
Re-run with:

```powershell
& $env:GODOT_BIN --path . -s scripts/frame_time_baseline.gd
```

## Phase 0 gate

| Criterion | Evidence | Status |
| --- | --- | --- |
| Oracle sale (stock, pick, pay) | #4 `SaleBot` automated check in `python tools/verify.py` | Pass (automated) |
| Readability at 3 m | Blind calibration round 2: Front3m 100%, overall 100% (9/9) | Pass |
| Stability at 2560×1440 | Frame-time baseline: 300/300 frames, no crash/hang | Pass |
| Movement feel | Manual test in `docs/verification.md` (WASD, walls, pointer lock) | Pass (user, 2026-12-21) |
| 20-minute gate session | User plays a full session and signs off | Pass (user, 2026-12-21) |

**Phase 0 gate signed off on 2026-12-21.** Any remaining findings from
the session are raised as separate issues. Launch the game with
`run.bat` (or `& $env:GODOT_BIN --path . res://scenes/shop.tscn`);
the scripted check is `python tools/verify.py`.
