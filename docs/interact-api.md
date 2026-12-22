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

## Till, customer and one-click payment (defined by issue #4; queue by issue #12)

- Till scene: `scenes/till.tscn`, root `Till`
  (`scripts/till.gd`, extends `Interactable`), instanced in
  `scenes/shop.tscn` at (2.5, 0, 2.7) along the south wall, facing
  north. It has a `CollisionShape3D`, a `FocusIndicator`, a counter
  mesh, and an `AudioStreamPlayer3D` child `DingPlayer`. The
  register ding is an `AudioStreamWAV` sine burst (1567.981 Hz,
  0.35 s, decaying envelope) generated in code in `_ready()`; there
  is no external audio asset. Initially `prompt_text` is empty, so
  the till is not focusable.
- Till shop wiring: `Till.shop: Shop` is resolved in `_ready()` from
  the parent when the parent is the `Shop` root (the shop.tscn
  layout) and re-resolved lazily in `interact()` if still unset;
  assigning `shop` by hand also works.
- Till queue (issue #12): the Till holds an ordered queue of
  `{customer, total, arrived}` entries. A customer reserves a spot
  when its pick succeeds via `reserve_queue_spot(customer, total)
  -> int` (0 = front; re-reserving returns the existing index) and
  registers on arrival via `register_arrival(customer)`. Only the
  front entry sets the prompt, and only once it has arrived:
  `prompt_text` is `"Accept payment - $<front total>"` (e.g.
  `"Accept payment - $149.99"`), or empty when no customer is
  waiting. `get_waiting_customer()` / `get_waiting_total()` read
  the front entry (null / 0.0 when the queue is empty or the front
  has not arrived). `get_queue_size()` counts every reserved or
  waiting entry; `get_queue_customers()` lists them front-first.
  `is_in_queue(customer)` / `get_queue_index(customer)` (-1 when
  absent) locate an entry. `get_queue_position_for_index(index)`
  is 0.8 m north of the till for index 0 (2.5, 0.1, 1.9) and 0.8 m
  further north per successive rear spot (1.1, 0.3, ...);
  `get_queue_position()` is index 0. `get_approach_position(
  distance = 1.4)` and `get_approach_yaw()` (PI, facing south)
  say where a player should stand and face to aim at the till.
  `set_waiting_customer(customer, total)` is a compatibility shim
  that enqueues the customer as arrived; `clear_waiting()` empties
  the whole queue and the prompt.
  `customer_gave_up(customer) -> bool` (issue #14) removes a
  WAITING customer whose patience ran out: it records one lost
  customer on the Shop, advances the next arrived customer
  physically to the front spot and refreshes the prompt when the
  front gave up, and closes the ranks (each remaining customer
  behind the removed spot moves to its new spot) when a rear
  customer gave up, leaving the front and prompt unchanged. It
  plays no ding and adds no money. It returns `false` and counts
  nothing when the customer is not queued, so a paid or already
  removed customer is never double-handled. `remove_from_queue()`
  is an alias with the same behaviour.
- `Till.interact()` pays the front customer only: plays the ding,
  `Shop.add_money(total)`, calls `customer.begin_leaving()`, pops
  the front, and advances the next already-waiting customer
  physically to the front spot (via `Customer.advance_to_front()`)
  before refreshing the prompt. With no arrived front customer:
  no ding, no money, still `super.interact()`. The only checkout
  path is `Player.try_interact() -> Till.interact()`: one click /
  E accepts payment. There is no scanning and no change
  calculation.
- Shop money: `scripts/shop.gd` holds `money: float`, readable via
  `Shop.get_money()` and changed via `Shop.add_money(amount)`.
  Lost customers (issue #14): `lost_customers: int`, readable via
  `Shop.get_lost_count()`, incremented only via
  `Shop.record_lost_customer()`, called by
  `Till.customer_gave_up()` when a queued customer is removed.
  The HUD (#15) should read `get_lost_count()`; no signal is
  emitted for a lost customer.
- Customer: `scenes/customer.tscn`, root `Customer`
  (`scripts/customer.gd`, extends `CharacterBody3D`, capsule
  collision shape and visible capsule body mesh). States
  (`StringName` constants, readable via `get_state()` and the
  public `state` var): `SPAWN -> TO_SHELF -> BROWSING` (0.6 s
  timer) `-> PICKING -> TO_TILL -> WAITING -> LEAVING`, then freed.
  It moves with `move_and_slide()` toward waypoints inside
  x in [-3.2, 3.2], z in [-2.4, 2.4]: the x=0 centre corridor,
  then the shelf approach (1.4 m toward the room centre from the
  shelf, at the shelf's z), then its own till queue spot.
  Customers live on collision layer 4 (mask 1) so they collide
  with floor/walls/player but not each other, and several can be
  spawned at the same position. Picking calls the real
  `Shelf.take_one_from_first_stocked()`; on success the customer
  reserves a queue spot from the Till and registers via
  `register_arrival()` on arrival, on failure it leaves without
  queueing. `get_queue_index()` / `get_queue_position()` report
  the reserved spot. When the front customer is paid, a WAITING
  rear customer is moved to the front spot by
  `advance_to_front()` (TO_TILL with an advancing flag, so
  arrival re-enters WAITING without re-registering). Customers
  still walking to a rear spot keep their reserved spot.
  `get_carried_product_id()` and `get_total()` (the catalog cost
  of the picked item) report the pick. `begin_leaving()` starts
  the exit walk to (0, 0.1, -2.4) and frees the customer on
  arrival.
  Patience (issue #14): `DEFAULT_PATIENCE` is 20.0 s. The public
  `patience` var holds the waiting limit; `set_patience(value)`
  sets it (clamped to >= 0, restarting the countdown when the
  customer is WAITING), and `get_patience()` /
  `get_patience_remaining()` read it. Patience counts only while
  WAITING - not while walking, browsing or picking - and is reset
  when the customer enters WAITING. On expiry the customer calls
  `Till.customer_gave_up()` and then `begin_leaving()`, leaving
  unpaid with no ding and no money, and is freed on arrival at
  the exit. A customer paid before expiry leaves through the
  normal payment path and is never counted as lost.
- `Shop.spawn_customer(product_id) -> Customer` instantiates
  `scenes/customer.tscn`, aims it at the shelf carrying
  `product_id` and at the `Till`, adds it at (0, 0.1, -2.4), and
  starts its journey. It returns null when the scene or a matching
  shelf is missing. The shop does **not** auto-spawn on `_ready()`;
  it spawns one customer deferred only when the user args contain
  `--spawn-customer` (`OS.get_cmdline_user_args()`), for manual
  testing.
## Seeded continuous arrivals (defined by issue #13)

- `ArrivalSchedule` (`scripts/arrival_schedule.gd`, `RefCounted`,
  pure): `generate(seed, stocked_product_ids, arrival_count = 10)`
  returns an `Array[Dictionary]` of `{"delay": float, "product_id":
  String}` arrivals, each delay (1.0–3.0 s) measured since the
  previous arrival. The stocked list is sorted before picking, so
  the same seed and stocked set always produce the identical
  sequence and a different seed a different one. No scene or stock
  state is touched.
- `Shop.start_day(seed = Shop.DEFAULT_SEED)` (12345) generates the
  schedule from `get_stocked_product_ids()` (shelves with total
  stock > 0, sorted) and arms firing in `_process()` (at most one
  arrival per frame). It returns the schedule. `stop_day()`,
  `is_day_active()`, `set_day_paused(bool)`, `get_schedule()`, and
  `get_arrival_index()` inspect/control the running day;
  `advance_arrivals(delta)` steps the timer directly and
  `spawn_next_arrival()` fast-forwards the next arrival (both
  needed by tests, which must not wait real seconds). The former
  `is_day_paused()`, `get_current_seed()`, and
  `get_remaining_arrival_count()` getters are internal helpers
  (`_is_day_paused()`, `_get_current_seed()`,
  `_get_remaining_arrival_count()`) after issue #15 pushed `Shop`
  past gdlint's 20-public-method cap; they remain callable in
  GDScript via those names but are not stable public API.
  `generate_schedule(seed, stocked_product_ids)` is the pure
  wrapper over `ArrivalSchedule.generate()` and does not disturb
  the running day.
- Generation-time stock choice: product picks come only from
  shelves stocked at `start_day()` time. When an arrival fires, its
  shelf is re-checked: if it has since emptied, the arrival is
  skipped (no customer spawned). A customer that still finds the
  shelf empty at pick time (a stock race) leaves without queueing,
  as in #4. Every firing goes through the unchanged
  `Shop.spawn_customer()`, so arrivals use the real journey and
  the #12 till queue (a new arrival reserves a rear spot behind
  existing customers).
- Auto-start: a windowed run starts a day on `Shop._ready()` with
  `DEFAULT_SEED`, or the `--seed=<int>` user arg
  (`Shop.parse_seed_argument()`; invalid/absent is -1). Passing
  `--spawn-customer` suppresses auto-start (manual spawn only).
  Headless runs do not auto-start unless `--seed=` is given, so
  headless tests and the verify smoke test stay deterministic;
  headless code drives `start_day()` explicitly.

- Sale oracle: `SaleBot` (`scripts/sale_bot.gd`, `RefCounted`).
  `run_sale(shop, player, stock_box) -> Dictionary` is async: it
  empties the target shelf, stocks one unit via `OracleBot`
  (real player path), `Shop.spawn_customer(stock_box.get_product_id())`,
  waits (frame-capped) for the customer to reach `WAITING`, aims
  the player at the till and verifies focus, then calls
  `player.try_interact()`. It returns
  `{"success": bool, "money_before": float, "money_after": float,
  "product_id": String, "log": Array[String]}`; `success` requires
  the money to rise by exactly the catalog cost and the customer
  to leave and be freed. Stock and pay go through real interact
  APIs; the pick is the customer's own shelf call.

## HUD, end-of-day summary and restart (defined by issue #15)

- HUD (`scripts/hud.gd`, `CanvasLayer` under `Player` in
  `scenes/player.tscn`) keeps the existing `Crosshair` and
  `Prompt` labels and API, and adds a `Status` label (top-left)
  and a hidden centred `Summary` label. `Shop._ready()` binds it
  with `hud.bind_shop(shop)` (`set_shop()` is an alias). The HUD
  polls the bound Shop every frame in `_process()` via
  `refresh()` (tests may call `refresh()` directly). The status
  reads `Shop.get_money()`, each `Shelf` child's
  `get_total_stock()` (named via `Catalog`, never hard-coded),
  and `Shop.get_served_count()` / `get_lost_count()`, e.g.:
  `Money: $149.99`, `Hero Mechanical Keyboard: 6`,
  `Hero Wireless Mouse: 9`, `Served: 1  Lost: 0`.
  `get_status_text()` / `get_summary_text()` /
  `is_summary_visible()` read the current labels.
- Served count: `served_customers: int`, readable via
  `Shop.get_served_count()`, incremented only via
  `Shop.record_served_customer()`, called by `Till.interact()`
  exactly once per payment (after popping the front and
  `add_money()`, guarded when `shop` is null) - the mirror of
  the lost counter.
- End-of-day summary: the `Summary` label shows only when
  `Shop.is_end_of_day_ready()` is true - a day has been started
  (`start_day()`/`restart_day()` sets the internal started flag,
  so a fresh shop with no day started never shows a summary),
  every scheduled arrival has fired (`is_day_active()` false and
  arrival index >= schedule size), the till queue is empty, and
  no `Customer` children remain (served/lost customers have
  walked out and been freed). `refresh()` builds the summary
  (`End of day`, `Money: $...`, `Served: ...`, `Lost: ...`,
  `Press R to start a new day`) from the same Shop state as the
  status in the same call, so the two always agree.
- Restart: `Shop.restart_day(seed = Shop.DEFAULT_SEED)` resets
  money, served and lost counts, clears the till queue, removes
  any remaining `Customer` children, resets every shelf to
  `Catalog.get_initial_stock_per_bay(product_id)` per bay, and
  then calls `start_day(seed)` (shelves first, so generation
  sees opening stock). It returns the new schedule. In-game,
  pressing `R` (`InputEventKey`, keycode or physical keycode,
  non-echo press) while the summary is showing calls
  `restart_day()` with the default seed - `Shop._unhandled_input`
  gates on `is_end_of_day_ready()` and ignores `R` otherwise.
  Headless tests drive a day deterministically with
  `start_day()` + `spawn_next_arrival()` (works while paused via
  `set_day_paused(true)`) and call `restart_day()` directly.

## Phase 1 gate (issue #16)

- `scripts/phase1_gate.gd` is a separate headless `SceneTree` proof
  (not part of `tests/run_tests.gd`), wired into `tools/verify.py`
  as a gate immediately after the headless tests. It loads
  `scenes/shop.tscn`, calls `shop.restart_day(12345)` then
  `shop.set_day_paused(true)`, stocks one keyboard and one mouse
  via `OracleBot`, spawns a keyboard then a mouse customer, pays
  both through the real player path at the till (including the
  queued second customer), and proves a lost outcome with a short
  patience. It asserts exact catalog money and served/lost counts,
  prints PASS/FAIL lines and a final summary, and exits 0 only
  when every check passes.
