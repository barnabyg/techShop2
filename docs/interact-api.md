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

## Where #2 data lives (do not create in #1)

- Catalog: `data/catalog.json` — one entry per product, keyed by a
  stable string `product_id` (e.g. `{"product_id": ..., "name": ...,
  "price": ...}` fields to be fixed by #2; no schema is promised here).
- Shelf scene: `scenes/shelf.tscn`, root extending `Interactable`,
  with an exported `product_id: String` referencing the catalog.
- Catalog loading: `scripts/catalog.gd` (`class_name Catalog`), loaded
  once from `data/catalog.json`. A shelf's `interact()` looks its
  `product_id` up there; it must not hard-code product data.

Adding a shelf means instantiating `scenes/shelf.tscn` inside
`scenes/shop.tscn`. Do not change `Player`, `Interactable`, or `HUD`
semantics to do it.
