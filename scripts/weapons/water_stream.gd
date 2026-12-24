class_name WaterStream
extends Node2D
## The jet of water out of a SuperSoaker: a string of droplets, each flying its own arc, drawn joined up as one
## stream (so it bends when the gun sweeps). A droplet that reaches a fighter wets and pushes them (Fighter.spray);
## anywhere it lands it splashes. They aren't physics bodies: each droplet raycasts its own path.

const GRAVITY := 420.0
const MAX_AGE := 1.1
const JOIN := 26.0              # droplets further apart than this aren't drawn as one stream
const SPLASH_GRAVITY := 600.0
const SPLASH_TIME := 0.3
const MAX_SPLASHES := 60

const WATER := Color("5cc4f2")
const WATER_LIGHT := Color("d8f4ff")
const INK := Color("1f5f94")

## How hard the droplets push (1 = normal).
var push := 1.0

## The droplets, oldest first: {at, v, age, joined (to the one before it), by}.
var _drops: Array[Dictionary] = []
var _splashes: Array[Dictionary] = []   # {at, v, age}


func _ready() -> void:
	top_level = true
	z_as_relative = false
	z_index = 7


## Send a droplet off. `joined`: it follows straight on from the last one, so the stream runs through both.
## `behind`: where the gun is held. The first step checks from there, so it can't miss someone (or a wall) so close
## that the muzzle is already past them.
func add(at: Vector2, velocity: Vector2, joined: bool, by: Fighter, behind: Vector2) -> void:
	_drops.append({"at": at, "v": velocity, "age": 0.0, "joined": joined, "by": by, "from": behind})


func _physics_process(delta: float) -> void:
	if _drops.is_empty() and _splashes.is_empty():
		return
	var space := get_world_2d().direct_space_state
	var flying: Array[Dictionary] = []
	var gap := false   # the droplet before this one is gone
	for drop in _drops:
		drop.age += delta
		drop.v.y += GRAVITY * delta
		var to: Vector2 = drop.at + drop.v * delta
		var by: Fighter = drop.by if is_instance_valid(drop.by) else null
		var query := PhysicsRayQueryParameters2D.create(drop.from, to,
				Fighter.WORLD_LAYER | Fighter.FIGHTER_LAYER | Destructible.PROP_LAYER)
		if by:
			query.exclude = by.spared_rids()
		var hit := space.intersect_ray(query)
		if hit.is_empty() and drop.age < MAX_AGE:
			drop.at = to
			drop.from = to
			drop.joined = drop.joined and not gap
			flying.append(drop)
			gap = false
			continue
		gap = true
		if hit.is_empty():
			continue
		var body: Node = hit.collider
		if body.has_meta("fighter"):
			(body.get_meta("fighter") as Fighter).spray((drop.v as Vector2).normalized(), by, push)
		_splash(hit.position, hit.normal)
	_drops = flying
	var falling: Array[Dictionary] = []
	for s in _splashes:
		s.age += delta
		s.v.y += SPLASH_GRAVITY * delta
		s.at += s.v * delta
		if s.age < SPLASH_TIME:
			falling.append(s)
	_splashes = falling
	queue_redraw()


func _splash(at: Vector2, normal: Vector2) -> void:
	if _splashes.size() >= MAX_SPLASHES:
		return
	for i in 2:
		_splashes.append({"at": at, "v": normal.rotated(randf_range(-1.1, 1.1)) * randf_range(50.0, 130.0),
				"age": randf_range(0.0, 0.12)})


func _draw() -> void:
	for pass_index in 3:   # ink under everything, then the water, then the shine
		for i in _drops.size():
			var drop := _drops[i]
			var at: Vector2 = drop.at
			var spread := clampf(drop.age / 0.6, 0.0, 1.0)   # it thins out and breaks up on the way
			var width := lerpf(3.0, 1.8, spread) * sqrt(push)
			var col := [INK, WATER, WATER_LIGHT][pass_index] as Color
			var w: float = [width + 1.4, width, width * 0.35][pass_index]
			var shift := Vector2(0, -width * 0.25) if pass_index == 2 else Vector2.ZERO
			if drop.joined and i > 0 and at.distance_to(_drops[i - 1].at) < JOIN:
				draw_line(_drops[i - 1].at + shift, at + shift, col, w)
			if pass_index < 2:
				draw_circle(at, w * 0.5, col)
	for s in _splashes:
		var r: float = 1.3 * (1.0 - s.age / SPLASH_TIME * 0.6)
		draw_circle(s.at, r + 0.5, INK)
		draw_circle(s.at, r, WATER_LIGHT)
