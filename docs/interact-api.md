# Interact API (stable for issue #2)

Defined by issue #1 so a follow-up worker can add the 3-bay hero shelf
and a data-driven catalog without changing #1 behaviour. GDScript only.

## Focusable object

A focusable object is a node that:

- extends `Interactable` (`scripts/interactable.gd`, an `Area3D`),
- sets `collision_layer = 2` ("interactable") and `collision_mask = 0`
  (enforced again in `Interactable._ready()`), joins group
  `interactable`, and has a `CollisionShape3D`,
- sets `prompt_text` (empty string = not focusable), and
- may add a child `MeshInstance3D` named `FocusIndicator` to highlight
  while focused; `Interactable.set_focused(bool)` toggles its visibility.

## Focus and prompt

`Player` (`scripts/player.gd`) raycasts every frame from the camera,
up to `interact_range` (default 3.0 m), hitting only areas on layer 2.
The hit becomes `get_focused_interactable()`, `focus_changed(old, new)`
is emitted, and the HUD prompt shows `[E] <prompt_text>` while focused
(hidden otherwise). The crosshair is always visible. Pressing `E`
(action `interact`, key E) calls `try_interact()`.

## Interacting

Override `interact()` in the subclass, do the work, and call
`super.interact()` so `Interactable.interacted(interactable)` is
emitted. `Player.try_interact()` returns `bool` and re-emits
`Player.interacted(interactable)`. The #1 default implementation only
emits the signal; the window is a no-op focus target proving the flow.

## Catalog and shelf (defined by issue #2)

- Catalog: `data/catalog.json`, keyed by a stable string `product_id`.
  Each entry has `product_id` (must equal its key), `name`, `cost`
  (float, > 0), `tier` (String), `signature_feature` (String), `kind`
  (`"keyboard"` or `"mouse"`), and optional `initial_stock_per_bay`
  (int, default 1). Product data lives only in this file; scenes and
  scripts must not hard-code cost, tier, or signature feature.
- Catalog loading: `scripts/catalog.gd` (`class_name Catalog`),
  loaded from `data/catalog.json` via `Catalog.load_default()`.
  `get_entry(product_id)`, `is_valid(product_id)`, `get_cost`,
  `get_tier`, `get_signature_feature`, `get_kind`, and
  `get_initial_stock_per_bay` are the accessors.
- Shelf scene: `scenes/shelf.tscn`, root `Shelf`
  (`scripts/shelf.gd`, extends `Interactable`), with exported
  `product_id: String` and exported per-bay `stock_counts: Array[int]`.
  It has 3 distinct bays (`Bay1`/`Bay2`/`Bay3`, each with a
  `Products` child). A stocked bay displays one hero unit built from
  the entry's `kind` (keyboard: key grid + cable; mouse: rounded
  SphereMesh body + scroll wheel); an empty bay displays nothing.
  The prompt is set from the catalog (`"<name> - $<cost> (<tier> tier)"`);
  an empty `product_id` makes the shelf non-focusable and an unknown
  one shows `"Unknown product"`.

### Shelf stock API

- `get_bay_count()` → 3. `get_bay(bay_index)` → the bay `Node3D`.
- `get_stock(bay_index)` → units in that bay (-1 if out of range);
  `get_total_stock()` → sum over bays.
- `set_stock(bay_index, count)` clamps to `[0, bay_capacity]`
  (default 3) and refreshes the bay display. When `stock_counts` is
  empty in the scene it is initialised from the entry's
  `initial_stock_per_bay` for every bay.
- `take_one(bay_index)` → `bool`: decrements one stocked bay,
  `false` when empty. `take_one_from_first_stocked()` does the same
  for the first stocked bay. `restock(bay_index, amount)` adds up to
  `bay_capacity` and returns the new count.
- `interact()` currently only emits the inherited `interacted`
  signal; it does **not** mutate stock. Purchase handling (payment,
  stock decrement via `take_one`) belongs to the follow-up ticket
  that owns buying; do not assume `interact()` changes stock.

Adding a shelf means instantiating `scenes/shelf.tscn` inside
`scenes/shop.tscn`. Do not change `Player`, `Interactable`, or `HUD`
semantics to do it.

## Stocking (defined by issue #3)

- Stock box scene: `scenes/stock_box.tscn`, root `StockBox`
  (`scripts/stock_box.gd`, extends `Interactable`), with a
  `CollisionShape3D`, a `FocusIndicator`, and a visible crate + box
  mesh. Exported `target_shelf: NodePath` points at exactly one
  `Shelf` (one stock box per hero shelf in `scenes/shop.tscn`:
  `KeyboardStockBox` at (-3.9, 0, 2.0) targeting `HeroKeyboardShelf`,
  `MouseStockBox` at (3.9, 0, 2.0) targeting `HeroMouseShelf`).
  Boxes sit beside the shelves so the interact ray is not occluded
  by the shelf. The prompt is set from the catalog
  (`"Stock <name>"`); a missing/invalid target makes it
  non-focusable.
- `get_target_shelf() -> Shelf` (null when unset/invalid),
  `get_product_id() -> String` (the target shelf's product, falling
  back to the exported `product_id`).
- `stock_one() -> bool`: adds one unit via `Shelf.restock()` to the
  first bay below `bay_capacity`; `false` when there is no valid
  target or every bay is full. `interact()` calls `stock_one()` and
  then `super.interact()`, so the player path is
  `Player.try_interact() -> StockBox.interact()`. The bay display
  refreshes through the shelf: stock > 0 shows one hero unit, 0
  shows nothing. `Shelf.interact()` remains read-only.
- `get_approach_position(distance = 1.4) -> Vector3` and
  `get_approach_yaw() -> float`: where a player should stand (1.4 m
  toward the room centre along X) and face to aim at the box.

### Oracle bot and scenario runner

- `OracleBot` (`scripts/oracle_bot.gd`, `RefCounted`, built with
  `OracleBot.new(player)`): `aim_at(stock_box) -> bool` positions
  and aims the player, waits a physics frame, calls
  `update_focus()`, and returns true only when the box is focused.
  `stock_one(stock_box) -> bool` then calls `try_interact()`, awaits
  a frame, and returns true only when the shelf total rose by one.
  `stock_shelf(stock_box, count) -> int` repeats that and returns
  how many stockings succeeded. It never calls `Shelf.restock()`
  directly - all stock changes go through the real interact path.
- `ScenarioRunner` (`scripts/scenario_runner.gd`, `RefCounted`,
  built with `ScenarioRunner.new(player, shop)`): `run(seed) ->
  Dictionary` is async. It empties every `Shelf`, then for each
  `StockBox` (sorted by name) performs `rng.randi_range(2, 5)`
  oracle stockings, the count drawn from a
  `RandomNumberGenerator` seeded with `seed`. It returns
  `{"seed": int, "log": Array[String], "final_stock": Dictionary}`
  where `final_stock` maps shelf name to its per-bay `Array[int]`.
  The same seed replays the identical log and final stock.
