class_name AmbientLife
extends Node2D
## Little things that keep the suburb alive between hits: a flock of birds flapping across the sky
## now and then, leaves drifting down from the trees and a couple of butterflies near the bushes.
## Purely decorative; drawn in world space around the arena centre (the view is 640x360).

const AREA := Rect2(-340, -190, 680, 380)
const LEAF_COLORS := [Color("5f9e3e"), Color("7cb84a"), Color("e0a33a"), Color("c8642c")]
const MAX_LEAVES := 14

var _birds: Array[Dictionary] = []
var _leaves: Array[Dictionary] = []
var _butterflies: Array[Dictionary] = []
var _flock_timer := 3.0
var _leaf_timer := 0.0
var _t := 0.0


func _ready() -> void:
	for i in 2:
		_butterflies.append({"home": Vector2(randf_range(-250, 250), randf_range(40, 80)),
				"phase": randf() * TAU, "col": [Color("ffd23f"), Color("ff8fb1")][i]})


func _process(delta: float) -> void:
	_t += delta
	_flock_timer -= delta
	if _flock_timer <= 0.0:
		_flock_timer = randf_range(9.0, 16.0)
		_spawn_flock()
	_leaf_timer -= delta
	if _leaf_timer <= 0.0 and _leaves.size() < MAX_LEAVES:
		_leaf_timer = randf_range(0.5, 1.4)
		_leaves.append({"p": Vector2(randf_range(AREA.position.x, AREA.end.x), AREA.position.y - 4),
				"sway": randf() * TAU, "speed": randf_range(14, 26), "col": LEAF_COLORS.pick_random(),
				"spin": randf_range(2, 5)})
	for b in _birds:
		b.p = (b.p as Vector2) + Vector2(b.vx, sin(_t * 1.5 + b.off) * 4.0) * delta
	_birds = _birds.filter(func(b: Dictionary) -> bool: return AREA.grow(40).has_point(b.p))
	for l in _leaves:
		l.sway = float(l.sway) + delta * 1.8
		l.p = (l.p as Vector2) + Vector2(sin(l.sway) * 22.0 + 6.0, l.speed) * delta
	_leaves = _leaves.filter(func(l: Dictionary) -> bool: return (l.p as Vector2).y < AREA.end.y)
	queue_redraw()


func _spawn_flock() -> void:
	var left := randf() < 0.5
	var y := randf_range(-165, -105)
	var vx := randf_range(38, 55) * (1.0 if left else -1.0)
	var x := AREA.position.x - 10 if left else AREA.end.x + 10
	for i in randi_range(3, 5):
		# A loose V: each bird trails a little behind and above/below the leader.
		var row := (i + 1) / 2
		var side := 1.0 if i % 2 == 0 else -1.0
		_birds.append({"p": Vector2(x - signf(vx) * row * 10.0, y + side * row * 5.0),
				"vx": vx, "off": randf() * TAU, "flap": randf() * TAU})


func _draw() -> void:
	var ink := Color("2b1f1d")
	for b in _birds:
		var p: Vector2 = (b.p as Vector2).round()
		var wing := sin(_t * 9.0 + b.flap)
		var tip := -2.0 * wing
		var dir := signf(b.vx)
		draw_line(p + Vector2(-3, tip), p, ink, 1.0)
		draw_line(p, p + Vector2(3, tip), ink, 1.0)
		draw_rect(Rect2(p + Vector2(dir * 0.5 - 0.5, 0), Vector2(1, 1)), ink)
	for l in _leaves:
		var p: Vector2 = l.p
		var flip := absf(sin(float(l.sway) * float(l.spin) * 0.5))
		draw_set_transform(p.round(), sin(float(l.sway)) * 0.8, Vector2(1.0, maxf(flip, 0.3)))
		draw_colored_polygon(PackedVector2Array([Vector2(-2.5, 0), Vector2(0, -1.5), Vector2(2.5, 0), Vector2(0, 1.5)]),
				l.col)
		draw_line(Vector2(-2.5, 0), Vector2(2.5, 0), (l.col as Color).darkened(0.35), 1.0)
	draw_set_transform(Vector2.ZERO)
	for bf in _butterflies:
		var home: Vector2 = bf.home
		var ph: float = bf.phase
		var p := home + Vector2(sin(_t * 0.7 + ph) * 30.0, sin(_t * 1.3 + ph * 2.0) * 10.0)
		var w := absf(sin(_t * 14.0 + ph)) * 2.0 + 0.5
		var col: Color = bf.col
		p = p.round()
		draw_rect(Rect2(p + Vector2(-w - 0.5, -1.5), Vector2(w, 2)), col)
		draw_rect(Rect2(p + Vector2(0.5, -1.5), Vector2(w, 2)), col)
		draw_rect(Rect2(p + Vector2(-0.5, -1.5), Vector2(1, 3)), ink)
