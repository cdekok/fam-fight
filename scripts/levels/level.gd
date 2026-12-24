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
## Under the open sky: gets sky traffic and plants in the foreground.
var outdoors := true
## The colour grade: a key of Cinema.LOOKS.
var mood := "sunny"
## The arena that owns this level (set before it's added), for its fighters and screen effects.
var arena: Node
## The smashable props (crates, bins, fences, pots); they come back every round.
var props: Array[Destructible] = []
## Water you can fall into: a water gun fills up again in it.
var ponds: Array[Rect2] = []
## The one-way platforms. Standing fighters pass through them sideways (Fighter._pass_platforms).
var one_way_platforms: Array[StaticBody2D] = []


## Override: build the scenery, the platforms and the gimmicks.
func build() -> void:
	pass


func _ready() -> void:
	build()
	var air := Atmosphere.new()
	air.mood = mood
	air.outdoors = outdoors
	air.view_rect = view_rect
	add_child(air)
	if outdoors:
		if mood == "sunny":
			add_child(AmbientLife.new())
		var traffic := SkyTraffic.new()
		traffic.z_index = -29
		add_child(traffic)
		_build_foreground()


## Blurry-dark plants right in front of the camera along the bottom edge. They slide by faster than the stage,
## which gives the picture depth. One baked mesh.
func _build_foreground() -> void:
	var layer := Parallax2D.new()
	layer.scroll_scale = Vector2(1.35, 1.0)
	layer.z_index = 24
	add_child(layer)
	var canvas := Node2D.new()
	layer.add_child(canvas)
	BakedArt.connect_painter(canvas, _paint_foreground)


func _paint_foreground(ci) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var winter := mood == "winter"
	var dark := Color("1c4a2a")
	var bottom := view_rect.end.y + 6.0
	var x := -860.0
	while x < 860.0:
		var big := rng.randf() < 0.3
		var h := rng.randf_range(24, 34) if big else rng.randf_range(16, 27)
		if winter:   # soft snow drifts, and now and then some frosted reeds
			var r := h * 2.2
			if big:
				for k in 5:
					var root := Vector2(x + (k - 2) * 2.5, bottom)
					var tip := Vector2(x + (k - 2) * 5.0 + rng.randf_range(-3, 3), bottom - h * rng.randf_range(1.0, 1.5))
					ci.draw_line(root, tip, Color("8a7458"), 1.2)
					if k % 2 == 0:   # a bulrush head with a dab of snow on it
						var neck := tip.lerp(root, 0.24)
						ci.draw_line(tip, neck, Color("4a3228"), 3.4)
						ci.draw_circle(tip, 1.7, Color("4a3228"))
						ci.draw_circle(neck, 1.7, Color("4a3228"))
						ci.draw_circle(tip + Vector2(0, -1.0), 1.5, Color("f4f8ff"))
			ci.draw_circle(Vector2(x, bottom + r * 0.72), r, Color("ffffff"))
			ci.draw_circle(Vector2(x + 3, bottom + r * 0.72 + 4.0), r, Color("d4e0f4"))
		else:
			for k in 9:   # a tuft of grass blades
				var lean := (k - 4) * 2.6 + rng.randf_range(-3, 3)
				var bx := x + (k - 4) * 2.2
				var bh := h * rng.randf_range(0.6, 1.0)
				ci.draw_colored_polygon(PackedVector2Array([Vector2(bx - 2.2, bottom), Vector2(bx + 2.2, bottom),
						Vector2(bx + lean, bottom - bh)]), dark.lerp(Color("4a9a48"), rng.randf_range(0.0, 0.55)))
			if big:
				var col: Color = [Color("d8405a"), Color("eaa838"), Color("a05cb8")][rng.randi() % 3]
				var head := Vector2(x + rng.randf_range(-6, 6), bottom - h - 7.0)
				ci.draw_line(Vector2(x, bottom), head, Color("3f8a45"), 2.4)
				ci.draw_colored_polygon(PackedVector2Array([head + Vector2(-6, -5), head + Vector2(-3, -1),
						head + Vector2(0, -7), head + Vector2(3, -1), head + Vector2(6, -5), head + Vector2(5, 4),
						head + Vector2(0, 7), head + Vector2(-5, 4)]), col.darkened(0.2))
				ci.draw_colored_polygon(PackedVector2Array([head + Vector2(-3, 0), head + Vector2(0, -7), head + Vector2(3, 0),
						head + Vector2(2.5, 5), head + Vector2(0, 7), head + Vector2(-2.5, 5)]), col.lightened(0.12))
		x += rng.randf_range(26, 58)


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
	BakedArt.connect_painter(art, painter, [Rect2(-rect.size / 2.0, rect.size)])
	body.add_child(art)
	add_child(body)
	if one_way:
		one_way_platforms.append(body)
	return body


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
	BakedArt.connect_painter(art, painter)
	add_child(art)
	return art


## Hit-stop free screen effects from a hazard: shake + flash, through the arena.
func impact(strength: float, at: Vector2, col: Color) -> void:
	if arena and arena.has_method("_on_hit_landed"):
		arena._on_hit_landed(strength, at, col)


## Redraws slow, swaying scenery "on twos" like a hand-drawn cartoon: each canvas every other frame, taking turns, so
## the drawing cost is halved and spread out.
func redraw_ambient(arts: Array) -> void:
	for i in arts.size():
		if (Engine.get_process_frames() + i) % 2 == 0:
			arts[i].queue_redraw()
