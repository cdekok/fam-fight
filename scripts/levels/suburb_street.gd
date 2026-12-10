class_name SuburbStreet
extends Level
## Suburb Street (from concept_level): a bridge over the street between two grassy embankments, two
## house balconies, a tree-swing plank and a parked car on each side, in front of a sunny parallax suburb.
## The stage is wider than one screen: the camera zooms out as the fighters spread.

const BRIDGE := Rect2(-230, 100, 460, 24)
const PORCHES: Array[Rect2] = [Rect2(-300, 30, 110, 10), Rect2(190, 30, 110, 10)]   # single jump from the bridge
const SWING := Rect2(-70, -38, 140, 10)   # double jump from the bridge
## The embankments the bridge rests on, flush with its deck so you walk straight across.
const BANKS: Array[Rect2] = [Rect2(-500, 100, 270, 100), Rect2(230, 100, 270, 100)]
## The parked cars on the embankments: hop over them, or stand on the roof.
const CARS: Array[Rect2] = [Rect2(-424, 66, 96, 34), Rect2(328, 66, 96, 34)]
const CAR_COLORS := [Color("3f8f9a"), Color("c8463a")]


func build() -> void:
	add_child(SuburbBackdrop.new())
	var scenery := SuburbStreetArt.new()
	scenery.z_index = -6
	scenery.bridge = BRIDGE
	scenery.porches = PORCHES
	scenery.swing = SWING
	add_child(scenery)
	var life := AmbientLife.new()
	life.z_index = -5
	add_child(life)
	# One collision floor from bank to bank (no seams to trip on); the bank and bridge art sit on it.
	var floor_rect := Rect2(BANKS[0].position.x, BRIDGE.position.y, BANKS[1].end.x - BANKS[0].position.x, BRIDGE.size.y)
	add_platform(floor_rect, func(_ci: CanvasItem, _r: Rect2) -> void: pass)
	add_art(func(ci: CanvasItem) -> void: SuburbArt.deck(ci, BRIDGE, 1), -4)
	for i in BANKS.size():
		var bank := BANKS[i]
		add_art(func(ci: CanvasItem) -> void: _paint_bank(ci, bank, i == 1), -4)
	for i in PORCHES.size():
		add_deck(PORCHES[i], 2 + i)
	add_deck(SWING, 4, false)
	for i in CARS.size():
		_add_car(CARS[i], CAR_COLORS[i], 1.0 if i == 0 else -1.0)
	_add_props()
	var light := SunLight.new()
	add_child(light)


## Smashable props: a crate in the middle of the bridge (where the spawns meet), a trash bin on each side of
## the bridge, and a picket fence at each outer edge of the banks that stops one ring-out before it gives way.
func _add_props() -> void:
	var deck_y := BRIDGE.position.y
	add_destructible(Destructible.Kind.CRATE, Vector2(0, deck_y))
	for side in [-1.0, 1.0]:
		add_destructible(Destructible.Kind.BIN, Vector2(side * 170.0, deck_y))
		var edge_x: float = BANKS[1].end.x * side
		var fence := add_destructible(Destructible.Kind.FENCE, Vector2(edge_x - side * 16.0, deck_y))
		fence.floor_span = Vector2(BANKS[0].position.x, BANKS[1].end.x)


## A parked car: a solid lower body and a cabin roof to stand on.
func _add_car(r: Rect2, paint: Color, facing: float) -> void:
	var nothing := func(_ci: CanvasItem, _r: Rect2) -> void: pass
	add_platform(Rect2(r.position.x, r.end.y - 22, r.size.x, 22), nothing)
	var cabin_l := r.position.x + (14.0 if facing > 0.0 else 26.0)
	var cabin_r := r.end.x - (26.0 if facing > 0.0 else 14.0)
	add_platform(Rect2(cabin_l, r.position.y, cabin_r - cabin_l, 12), nothing)
	add_art(func(ci: CanvasItem) -> void:
		ci.draw_rect(Rect2(r.position.x + 4, r.end.y - 1, r.size.x - 8, 3), Color(0.1, 0.08, 0.2, 0.25))   # shadow
		SuburbArt.car(ci, r, paint, facing), -3)


## An embankment: a sidewalk on top, a stone retaining wall where it meets the bridge, and a grassy
## slope with a hedge and a "DEAD END" sign toward the outer edge.
func _paint_bank(ci: CanvasItem, r: Rect2, right: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + int(right)
	var inner_x := r.position.x if right else r.end.x
	var outer_x := r.end.x if right else r.position.x
	var dir := 1.0 if right else -1.0    # pointing outward
	# Earth and grass under the sidewalk.
	# Earth under the sidewalk, with a band of turf just under the slabs.
	SuburbArt.soil(ci, Rect2(r.position.x, r.position.y + 6, r.size.x, r.size.y - 6), 40 + int(right), Color("7a5a3e"))
	SuburbArt.gradient(ci, Rect2(r.position.x, r.position.y + 6, r.size.x, 8), [[0.0, Color("6aae5a")], [1.0, Color("4a7a3a")]])
	for i in int(r.size.x / 3.0):   # grass roots reaching into the earth
		var gx := r.position.x + i * 3.0 + rng.randf_range(0, 2)
		ci.draw_rect(Rect2(floorf(gx), r.position.y + 14, 1, rng.randi_range(1, 3)), Color("4a6a32"))
	# The concrete abutment the bridge rests on.
	var wall := Rect2(inner_x - (0.0 if right else 22.0), r.position.y + 6, 22, r.size.y - 6)
	ci.draw_rect(wall, Color("b4afa5"))
	var y := wall.position.y + 2
	var row := 0
	while y < wall.end.y:
		ci.draw_rect(Rect2(wall.position.x, y, wall.size.x, 1), Color("8a867e"))
		ci.draw_rect(Rect2(wall.position.x + (6 if row % 2 else 14), y, 1, 8), Color("8a867e"))
		ci.draw_rect(Rect2(wall.position.x, y + 1, wall.size.x, 1), Color("cfcac0"))
		y += 8.0
		row += 1
	SuburbArt.frame(ci, wall, SuburbArt.OUTLINE)
	# Sidewalk slabs with joints and a curb.
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 6), Color("cfcac0"))
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), Color("e4e0d8"))
	ci.draw_rect(Rect2(r.position.x, r.position.y + 5, r.size.x, 1), Color("8a867e"))
	var x := r.position.x + 8
	while x < r.end.x:
		ci.draw_rect(Rect2(x, r.position.y + 1, 1, 4), Color("a39e95"))
		x += 16.0
	# A rounded grassy shoulder at the outer edge, so the ground doesn't end in a hard cut.
	var edge := Rect2(outer_x - (6.0 if right else 0.0), r.position.y, 6, r.size.y)
	ci.draw_rect(edge, Color("5a9a4c"))
	ci.draw_rect(Rect2(edge.position.x, edge.position.y, 6, 6), Color("7cc36a"))
	ci.draw_rect(Rect2(outer_x - (1.0 if right else 0.0), r.position.y, 1, r.size.y), SuburbArt.OUTLINE)
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), SuburbArt.OUTLINE)
	# A hedge and a sign standing on the sidewalk (behind the fighters).
	for k in 3:
		SuburbArt.bush(ci, Vector2(outer_x - dir * (20.0 + k * 16.0), r.position.y + 1), 18.0 + k * 2.0)
	# A yellow diamond road sign on a post.
	var sign_x := outer_x - dir * 34.0
	SuburbArt.box(ci, Rect2(sign_x - 1, r.position.y - 34, 3, 34), Color("8a8f99"))
	var c := Vector2(sign_x + 0.5, r.position.y - 46)
	var d := 15.0
	SuburbArt.poly(ci, PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)]),
			Color("f2c94c"))
	d -= 2.5
	var inner := PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0), c + Vector2(0, -d)])
	ci.draw_polyline(inner, SuburbArt.OUTLINE, 1.0)
	SuburbArt.sign_text(ci, Rect2(c.x - 9, c.y - 7, 18, 14), PackedStringArray(["DEAD", "END"]), SuburbArt.OUTLINE, 6)
