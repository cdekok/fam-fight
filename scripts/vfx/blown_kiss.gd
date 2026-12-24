class_name BlownKiss
extends Node2D
## The heart Janna blows with her taunt: it flutters over to `target`'s head (or just ahead of her) and pops there.
## Only for show: it touches nobody. Frees itself.

const SPEED := 150.0
const REACH := 260.0      # a target further off than this isn't worth the trip
const PINK := Color("ff5c8a")

var target: Fighter = null
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _t := 0.0
var _time := 1.0


static func blow(from: Fighter, at: Vector2) -> void:
	var heart := BlownKiss.new()
	var best := REACH
	for node in from.get_tree().get_nodes_in_group("fighters"):
		var other := node as Fighter
		if other == null or other == from or not other.alive or other.torso == null:
			continue
		var gap := other.torso.global_position - at
		if gap.x * from.facing > 0.0 and gap.length() < best:
			best = gap.length()
			heart.target = other
	heart._from = at
	heart._to = at + Vector2(from.facing * 70.0, -14.0)
	heart.z_index = 22
	from.get_parent().add_child(heart)
	heart.global_position = at


func _process(delta: float) -> void:
	if is_instance_valid(target) and target.torso:
		_to = target.face_point()
	_time = clampf(_from.distance_to(_to) / SPEED, 0.35, 1.8)
	_t += delta
	var k := minf(_t / _time, 1.0)
	global_position = _from.lerp(_to, k) + Vector2(0, -sin(k * PI) * 16.0 + sin(_t * 9.0) * 3.0 * (1.0 - k))
	rotation = sin(_t * 9.0) * 0.2
	scale = Vector2.ONE * (lerpf(0.5, 1.2, smoothstep(0.0, 0.5, k)) + 0.1 * sin(_t * 16.0))
	if k >= 1.0:
		KittyAttackUltimate.Hearts.burst(get_parent(), global_position, 5)
		Audio.play_at("dart_hit", global_position, -8.0, 1.5)
		queue_free()


func _draw() -> void:
	_heart(6.6, Vfx.INK)
	_heart(5.2, PINK)
	draw_circle(Vector2(-2.3, -2.4), 1.0, Color(1, 1, 1, 0.85))


func _heart(r: float, col: Color) -> void:
	var points := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		points.append(Vector2(16.0 * pow(sin(a), 3.0), -(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a))) * r / 16.0)
	draw_colored_polygon(points, col)
