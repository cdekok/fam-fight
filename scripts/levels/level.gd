class_name Level
extends Node2D
## A stage: its scenery, platforms, spawn points and gimmicks. The arena (test_arena.gd) adds one,
## picked by Game.level_id, and runs the round loop, camera and HUD on top of it.
## World (0, 0) is the centre of the screen at zoom 1; the view is 640x360. A stage is wider than one
## screen: the camera follows the fighters and zooms out as they spread, down to showing all of view_rect.

## Where P1..P4 start.
var spawns: Array[Vector2] = [Vector2(-120, 60), Vector2(120, 60), Vector2(-245, -10), Vector2(245, -10)]
## A fighter whose torso leaves this rect is out (rung out).
var kill_rect := Rect2(-650, -440, 1300, 700)
## The camera never shows anything outside this rect. Keep it 16:9: zoomed all the way out it fills the screen
## (1024 wide = zoom 0.625).
var view_rect := Rect2(-512, -396, 1024, 576)
## Weapons drop from the sky at a random x in this range.
var drop_range := Vector2(-420, 420)
## How the stage lights the fighters: the direction toward the light (world space), the rim colour
## and a tint over the whole body.
var light_dir := Vector2(-0.55, -0.85)
var rim_color := Color(1.0, 0.96, 0.82)
var rim_strength := 0.35
var ambient := Color.WHITE
## The arena that owns this level (set before it's added), for its fighters and screen effects.
var arena: Node
## The smashable props (crates, bins, fences, pots); they come back every round.
var props: Array[Destructible] = []
## The one-way platforms. Standing fighters pass through them sideways (Fighter._pass_platforms).
var one_way_platforms: Array[StaticBody2D] = []


## Override: build the scenery, the platforms and the gimmicks.
func build() -> void:
	pass


func _ready() -> void:
	build()


## The fighters of the current round.
func fighters() -> Array:
	return arena.fighters if arena else []


## A solid platform; `painter(ci, local_rect)` draws it (centred on the body). A `one_way` platform only
## holds you up from above: you jump up through it from below instead of bonking your head on it.
func add_platform(rect: Rect2, painter: Callable, z := -4, one_way := false) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = rect.get_center()
	body.collision_layer = Fighter.WORLD_LAYER
	body.collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.one_way_collision = one_way
	collision.one_way_collision_margin = 6.0
	body.add_child(collision)
	var art := Node2D.new()
	art.z_index = z
	art.draw.connect(func() -> void: painter.call(art, Rect2(-rect.size / 2.0, rect.size)))
	body.add_child(art)
	add_child(body)
	if one_way:
		one_way_platforms.append(body)
	return body


## A wooden deck platform (the suburb's bridge, porches and planks).
func add_deck(rect: Rect2, seed_value: int, cast_shadow := true) -> StaticBody2D:
	return add_platform(rect, func(ci: CanvasItem, r: Rect2) -> void: SuburbArt.deck(ci, r, seed_value, cast_shadow))


## A smashable prop standing on the floor at `base` (the middle of its bottom edge).
func add_destructible(kind: Destructible.Kind, base: Vector2) -> Destructible:
	var prop := Destructible.make(kind, base, self)
	add_child(prop)
	props.append(prop)
	return prop


## A new round: smashed props are back in one piece.
func reset_round() -> void:
	for prop in props:
		prop.restore()


## An explosion (or a sneeze, or a lightning bolt) at `at`: props within `radius` take `amount` damage, less
## toward the edge.
func blast(at: Vector2, radius: float, amount: float, by: Node = null) -> void:
	for prop in props:
		if prop.broken:
			continue
		var r := prop.rect()
		var closest := at.clamp(r.position, r.end)
		var dist := at.distance_to(closest)
		if dist > radius:
			continue
		prop.damage(amount * lerpf(1.0, 0.5, dist / radius), r.get_center() - at, by)


## A node drawn by `painter(ci)` at the given z, for scenery.
func add_art(painter: Callable, z: int) -> Node2D:
	var art := Node2D.new()
	art.z_index = z
	art.draw.connect(func() -> void: painter.call(art))
	add_child(art)
	return art


## Hit-stop free screen effects from a hazard: shake + flash, through the arena.
func impact(strength: float, at: Vector2, col: Color) -> void:
	if arena and arena.has_method("_on_hit_landed"):
		arena._on_hit_landed(strength, at, col)
