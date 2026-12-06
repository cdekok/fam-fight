class_name SuburbStreetArt
extends Node2D
## The scenery right behind the platforms of Suburb Street: the two houses whose balconies are the
## side porches, the truss and posts under the bridge, and the tree swing that holds the top plank.
## Purely visual: the arena owns the collision shapes and tells this node where they are.

var bridge := Rect2()
var porches: Array[Rect2] = []
var swing := Rect2()


func _draw() -> void:
	# Soft shade the bridge and porches cast on what's behind them.
	for r: Rect2 in [bridge] + porches:
		if r.size != Vector2.ZERO:
			for k in 4:
				draw_rect(Rect2(r.position.x + 4, r.end.y + k * 5, r.size.x - 8, 5), Color(0.1, 0.08, 0.2, 0.16 - k * 0.035))
	_draw_canopy()
	for porch in porches:
		var mirrored := porch.get_center().x > 0.0
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0 if mirrored else 1.0, 1.0))
		var r := porch if not mirrored else Rect2(-porch.end.x, porch.position.y, porch.size.x, porch.size.y)
		_draw_house(r, 0 if not mirrored else 1)
	draw_set_transform(Vector2.ZERO)
	_draw_truss()
	_draw_swing_ropes()


## A tall house on the left (mirrored for the right). Its balcony is `porch`, which sticks out of the facade.
func _draw_house(porch: Rect2, palette: int) -> void:
	var wall: Color = [Color("8d9db3"), Color("e6dcc0")][palette]
	var roof: Color = [Color("5d6472"), Color("8a5038")][palette]
	var right := porch.position.x + 62.0     # the facade's right edge, under the balcony
	var left := right - 220.0
	var top := porch.position.y - 92.0
	var bottom := 320.0
	# Roof: a big gable seen from the side, eave at the right.
	SuburbArt.poly(self, PackedVector2Array([Vector2(left - 6, top + 1), Vector2(left + 100, top - 84),
			Vector2(right + 8, top + 1), Vector2(right + 8, top + 6), Vector2(left - 6, top + 6)]), roof)
	# Shingle rows, kept inside the two slopes.
	var y := top - 3.0
	while y > top - 80.0:
		var t := (top - y) / 85.0
		var x0 := lerpf(left - 6, left + 100, t) + 2.0
		var x1 := lerpf(right + 8, left + 100, t) - 2.0
		draw_rect(Rect2(x0, y, x1 - x0, 1), roof.darkened(0.2))
		y -= 5.0
	draw_rect(Rect2(left - 6, top + 4, right - left + 14, 2), SuburbArt.TRIM)   # fascia trim
	# Chimney
	SuburbArt.box(self, Rect2(right - 40, top - 52, 12, 30), Color("a24f3a"))
	draw_rect(Rect2(right - 42, top - 54, 16, 4), Color("7d3a2a"))
	# Walls with clapboard siding.
	draw_rect(Rect2(left, top + 6, right - left, bottom - top), wall)
	y = top + 9.0
	while y < bottom:
		draw_rect(Rect2(left, y, right - left, 1), wall.darkened(0.13))
		y += 4.0
	draw_rect(Rect2(right - 5, top + 6, 5, bottom - top), Color(0, 0, 0, 0.12))
	SuburbArt.box(self, Rect2(right - 3, top + 6, 3, bottom - top), SuburbArt.TRIM.darkened(0.1))
	# Upper window, the balcony door and a window under the balcony.
	SuburbArt.window(self, Rect2(right - 52, top + 22, 14, 18), SuburbArt.TRIM, Color("3a4a66"))
	var door := Rect2(right - 24, porch.position.y - 34, 14, 33)
	SuburbArt.box(self, door.grow(1), SuburbArt.TRIM)
	draw_rect(door.grow(-1), [Color("2f4f6f"), Color("8a3b30")][palette])
	SuburbArt.window(self, Rect2(door.position.x + 3, door.position.y + 4, 8, 10))
	draw_rect(Rect2(door.end.x - 3, door.position.y + 19, 1, 2), Color("f2c94c"))
	SuburbArt.window(self, Rect2(right - 52, porch.end.y + 50, 14, 18), SuburbArt.TRIM, Color("3a4a66"))
	SuburbArt.window(self, Rect2(right - 24, porch.end.y + 50, 14, 18), SuburbArt.TRIM, Color("3a4a66"))
	# A porch light by the door.
	SuburbArt.box(self, Rect2(door.position.x - 7, door.position.y + 8, 4, 5), Color("f7e08a"))
	# Balcony: posts down to the ground, a cross brace and a railing along the back.
	var outer := porch.end.x - 6.0
	SuburbArt.post(self, outer, porch.end.y, bottom, 5)
	SuburbArt.post(self, right + 6, porch.end.y, bottom, 5)
	SuburbArt.beam(self, Vector2(right + 8, porch.end.y + 4), Vector2(outer - 2, porch.end.y + 36), 2)
	SuburbArt.railing(self, right + 2, porch.end.x - 2, porch.position.y, 13)


func _draw_truss() -> void:
	if bridge.size == Vector2.ZERO:
		return
	var top := bridge.end.y
	var chord := top + 22.0
	var x0 := bridge.position.x + 8.0
	var x1 := bridge.end.x - 8.0
	# big posts at both ends and two in the middle
	for x in [x0, x1, -90.0, 90.0]:
		SuburbArt.post(self, x, top - 2, 320, 8 if x == x0 or x == x1 else 6)
	# X braces between the deck and the bottom chord
	var bays := 8
	var bay := (x1 - x0) / bays
	for i in bays:
		var a := x0 + i * bay
		var b := a + bay
		SuburbArt.beam(self, Vector2(a, top + 1), Vector2(b, chord), 2, SuburbArt.WOOD_DARK.darkened(0.15))
		SuburbArt.beam(self, Vector2(b, top + 1), Vector2(a, chord), 2, SuburbArt.WOOD_DARK.darkened(0.15))
		SuburbArt.post(self, b, top, chord + 3, 3, SuburbArt.WOOD_DARK.darkened(0.1))
	SuburbArt.box(self, Rect2(x0, chord, x1 - x0, 5), SuburbArt.WOOD_DARK)
	draw_rect(Rect2(x0 + 1, chord + 1, x1 - x0 - 2, 1), SuburbArt.WOOD)
	# chain-link panels between the outer posts and the ground, like the concept
	for x in [x0, x1 - 40.0]:
		var r := Rect2(x + (4 if x == x0 else 0), chord + 6, 36, 120)
		draw_rect(r, Color(0.2, 0.22, 0.25, 0.25))
		var k := 0.0
		while k < r.size.x + r.size.y:
			draw_line(r.position + Vector2(k, 0), r.position + Vector2(k - r.size.y, r.size.y), Color("7d838c"), 1.0)
			draw_line(r.position + Vector2(k - r.size.y, 0), r.position + Vector2(k, r.size.y), Color("7d838c"), 1.0)
			k += 6.0
		SuburbArt.frame(self, r, Color("5d636c"))


## Two ropes from the plank up into the canopy, like a tree swing.
func _draw_swing_ropes() -> void:
	if swing.size == Vector2.ZERO:
		return
	for x in [swing.position.x + 8.0, swing.end.x - 8.0]:
		draw_rect(Rect2(x - 1, -230, 2, swing.position.y + 230), Color("c9a56b"))
		draw_rect(Rect2(x - 1, -230, 1, swing.position.y + 230), Color("e0c48c"))
		var knot := Vector2(x, swing.position.y - 2)
		draw_circle(knot, 2.5, Color("8a6a3a"))
		draw_circle(knot, 1.5, Color("c9a56b"))


## A big oak branch across the top of the screen that the swing hangs from.
func _draw_canopy() -> void:
	SuburbArt.beam(self, Vector2(-260, -150), Vector2(260, -196), 9, SuburbArt.BARK)
	for i in 9:
		var x := -240.0 + i * 60.0
		SuburbArt.tree(self, x, -150.0 - i * 3.0, 26.0, Color("5a9a3c"), 900 + i)
