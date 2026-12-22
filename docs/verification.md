# Verification

## Canonical command

```powershell
python tools/verify.py
```

(from the repository root; `pwsh` / PowerShell 7 on Windows, bash on
Linux/CI). It is non-mutating apart from the gitignored `.godot/`
import cache. Gates, in order: `gdformat --check`, `gdlint`,
`godot --headless --check-only --script` for every `.gd` file,
headless automated tests (`tests/run_tests.gd`), the Phase 1 gate
multi-customer sale proof (`scripts/phase1_gate.gd`), Readability Gallery
deterministic checks plus the golden-diff gate
(`scripts/gallery_verify.gd`; the golden diff skips cleanly with an
explicit message when no approved goldens or windowed captures are
available — see `docs/gallery.md`), Godot version pin
check against `tools/pins.json`, headless `--import`, and a 30-frame
headless run of the main scene. Any non-zero exit or any
`SCRIPT ERROR` / `ERROR:` / parse-error marker in output fails the run.
There are no suppressions or warning baselines.

## Pinned toolchain

- Godot **4.8.stable.official.6b1d9928d** (channel `4.8-stable`,
  official GitHub release; SHA-256 per asset in `tools/pins.json`).
  Download the Windows (`Godot_v4.8-stable_win64.exe.zip`) or Linux
  (`Godot_v4.8-stable_linux.x86_64.zip`) asset, verify its SHA-256,
  and point `GODOT_BIN` at the extracted `*_win64_console.exe` /
  `godot.x86_64`. Dev/beta builds are not used.
- gdtoolkit **4.8.0**: `python -m pip install "gdtoolkit==4.8.0"`.
- Local Windows install (this machine, verified
  `4.8.stable.official.6b1d9928d`):
  `GODOT_BIN=C:\Users\Bob\Downloads\godot-4.8\Godot_v4.8-stable_win64_console.exe`.

## Inapplicable / deferred gates

- **Export / packaging**: not validated by `verify.py`. A Windows
  export needs the separate ~1.3 GB export-templates download, which
  is not required to run or headless-verify the project. No export
  preset is committed in #1; adding one is a later ticket.
- **2560x1440 stability**: the project window is set to 2560x1440,
  but headless runs use the dummy rendering driver, so frame rate at
  that resolution is *not* proven by `verify.py`. It is proven only
  by the manual test below on a real GPU/display.

## Manual test (one command)

Double-click `run.bat` at the repository root (or run `run.bat` from a
terminal). It resolves Godot from `GODOT_BIN`, then `PATH`, then common
install/download locations, runs a headless `--import` first so the
`.godot/` global-class cache is created/refreshed, and forwards any
extra arguments (e.g. `run.bat -- --spawn-customer`). The equivalent
explicit command is (run the import first, or scripts using global
class names such as `Shop` -> `ArrivalSchedule` fail to parse):

```powershell
& $env:GODOT_BIN --headless --import --path .
& $env:GODOT_BIN --path . res://scenes/shop.tscn
```

Expected: pointer locks, crosshair centred, warm ceiling lights and
cool window light, WASD walks (walls block), aiming at the window
shows `[E] Window - cool daylight`, E does not crash, Esc releases
the pointer and a click re-locks it.

### Readability Gallery capture (issue #5, windowed only)

Headless capture is impossible (dummy rendering driver returns a
null viewport texture — see `docs/gallery.md`). From the repository
root, windowed:

```powershell
& $env:GODOT_BIN --path . -s scripts/capture_gallery.gd
```

Expected: five PNGs in `captures/gallery/` (`Front3m`, `Angle45`,
`OnShelf`, `Top`, `Crop1p5m`), each 2560x1440, showing both stocked
hero shelves (keyboard key grid + cable, mouse rounded body + scroll
wheel). Add `-- --update-goldens` only when the captures are
approved; they are copied to `captures/goldens/`. The deterministic
gallery checks themselves run headless in `python tools/verify.py`.

### Hero shelf identifiability (issue #2, manual/visual only)

Headless tests check geometry proxies (key-grid count, cable
segments, rounded SphereMesh body, scroll-wheel placement, catalog
tier/signature) but cannot prove a product reads at 3 m. Use the
same command above, then stand ~3 m from each wall shelf (west =
keyboard, east = mouse), look straight at it, and confirm without
reading the prompt: the keyboard reads as a flat plate covered in a
key grid with a cable trailing from the back; the mouse reads as a
small rounded body with a dark scroll wheel on top. Aiming at a
shelf shows `[E] <product name> - $<cost> (<tier> tier)`; E does not
crash and does not change the displayed stock.

### Stocking from a stock box (issue #3, manual/visual only)

Use the same command above, then stand ~1.4 m from a stock box
(keyboard: west side, z = 2.0; mouse: east side, z = 2.0), look
straight at the crate/box, and confirm the prompt shows
`[E] Stock <product name>`. Pressing E stocks one unit into the
first bay below capacity of its shelf: an empty bay gains a hero
product display. The automated stocking, oracle-bot and seeded
scenario checks live in `tests/run_tests.gd` (issue #3 section).

### Customer and one-click till payment (issue #4, manual/visual only)

```powershell
& $env:GODOT_BIN --path . res://scenes/shop.tscn -- --spawn-customer
```

Expected: a customer spawns at the north centre, walks the centre
corridor to the first stocked shelf (keyboard, west wall), browses
briefly, picks one unit, then queues at (2.5, 0, 1.9) in front of
the till on the south wall. Stock via a stock box first if the
shelf is empty (the customer leaves without queueing if the pick
fails). Stand ~1.4 m north of the till (z = 1.3) facing south:
the prompt shows `[E] Accept payment - $<total>`. Pressing E once
plays the register ding, adds the total to the shop money, clears
the prompt, and the customer walks back to the north exit and
disappears. Aiming at the till with no customer waiting shows no
prompt. The automated customer, till and `SaleBot` full-sale checks
live in `tests/run_tests.gd` (issue #4 section).

### Seeded customer arrivals (issue #13, manual/visual only)

```powershell
& $env:GODOT_BIN --headless --import --path .
& $env:GODOT_BIN --path . res://scenes/shop.tscn
```

Expected: with no `--spawn-customer`, customers arrive automatically
on a seeded schedule (default seed 12345; append `-- --seed=<int>`
to change it), targeting only stocked shelves and queuing behind
each other at the till. Re-running with the same seed replays the
same arrival order. The automated schedule/queue checks live in
`tests/run_tests.gd` (issue #13 section).

### HUD, end-of-day summary and restart (issue #15, manual/visual only)

Use the same command above (a playable day):

```powershell
& $env:GODOT_BIN --headless --import --path .
& $env:GODOT_BIN --path . res://scenes/shop.tscn
```

Expected: the top-left HUD status shows `Money: $0.00`, both
shelves' opening stock totals (`Hero Mechanical Keyboard: 6`,
`Hero Wireless Mouse: 9`), and `Served: 0  Lost: 0`. Stocking
from a stock box raises that shelf's total by one, paying at the
till raises the money by the catalog cost and `Served`, and a
customer who waits out patience (20 s) raises `Lost` with no
money change. No summary appears while arrivals remain or any
customer is still in the shop. Once all 10 arrivals have fired
and the last customer has been served or lost and walked out,
a centred `End of day` summary shows the final money and
served/lost counts, matching the HUD. Pressing `R` then resets
money, stock, queue and counts to opening state and starts a
fresh day (default seed 12345). The automated HUD/summary/
restart checks live in `tests/run_tests.gd` (issue #15 section).

### Phase 1 gate / playable day (issue #16)

Run the one entry-point command from the repository root:

```powershell
.\run.bat
```

`run.bat` resolves Godot (from `GODOT_BIN`, then `PATH`, then common
install/download locations) and launches `res://scenes/shop.tscn`;
a windowed run auto-starts a seeded day on opening stock. Optionally
pass `-- --seed=<int>` after `run.bat` to change the seed.

Expected: the HUD shows `Money`, per-shelf stock, and
`Served`/`Lost`, and updates on stocking, sales and lost customers.
Customers browse, pick, and queue at the till (only the front shows
`Accept payment`); waiting customers who run out of patience leave
unpaid (`Lost` rises, money unchanged). Paying the front customer
advances the next customer to the front. When all arrivals have
fired and the last customers have left, the end-of-day summary
appears with final money and `Served`/`Lost` matching the HUD;
pressing `R` starts a fresh day. The automated multi-customer sale
proof lives in `scripts/phase1_gate.gd`, run by `python
tools/verify.py` after the headless tests.
