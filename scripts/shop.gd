class_name Shop
extends Node3D

## Root of the empty shop. Room dimensions are the source of truth for
## issue #1; the geometry in scenes/shop.tscn is built to match them
## exactly (9 m along X, 6 m along Z, 3 m ceiling height).

const ROOM_WIDTH_X: float = 9.0
const ROOM_DEPTH_Z: float = 6.0
const ROOM_HEIGHT: float = 3.0
const WALL_THICKNESS: float = 0.2
