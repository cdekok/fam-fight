class_name LightningSlipperUltimate
extends Ultimate
## Philas: LIGHTNING SLIPPER. She pulls off a slipper and raises it overhead; a storm cloud rolls in and the
## slipper crackles while a glowing line shows where it's going. Then she hurls it. The first fighter it hits
## is struck by lightning from the sky, and the bolt jumps to anyone close by (see Slipper._strike).
## Counterplay: the aim line telegraphs the throw (jump or drop off it), platforms block it, and standing
## apart stops the chain. Afterwards she hops on one shoe for a moment, wide open.

const WINDUP := 1.4            # she aims this long (attack throws early)
const MIN_AIM := 0.15          # attack can't throw before the aim line has been up this long
const THROW_SPEED := 820.0
const AIM_LENGTH := 420.0
const AIM_UP := 0.55          # radians, holding up
const AIM_DOWN := -0.45       # holding down
const HOP_INTERVAL := 0.25
const HOP_SPEED := 150.0

var _aim := 0.0
var _slipper: Slipper
var _cloud: StormCloud
var _line: AimLine
var _hop_t := 0.0


func _init() -> void:
	title = "LIGHTNING SLIPPER"
	wind_down = 0.5
	invulnerable_while_active = true   # only the short wind-up; the opening is the hop afterwards


func _on_begin() -> void:
	_slipper = Slipper.new()
	_slipper.zap_owner = fighter
	_slipper.throw_speed = THROW_SPEED
	_slipper.position = _hand()
	arena().add_child(_slipper)
	if arena().has_method("_on_hit_landed"):
		_slipper.hit_landed.connect(Callable(arena(), "_on_hit_landed"))
	_slipper.pick_up(fighter)
	fighter.weapon = _slipper
	_slipper.electrify()
	_cloud = StormCloud.new()
	arena().add_child(_cloud)
	_cloud.global_position = torso_pos() + Vector2(0, -70)
	_line = AimLine.new()
	_line.color = Slipper.ZAP
	arena().add_child(_line)
	Audio.play_at("zap", torso_pos(), -8.0, 0.8)


func _active(_delta: float, move: float, vertical: float) -> bool:
	if absf(move) > 0.3:
		fighter.facing = 1 if move > 0.0 else -1
	var want := AIM_UP if vertical < -0.5 else (AIM_DOWN if vertical > 0.5 else 0.0)
	_aim = lerpf(_aim, want, 0.3)
	# Plant the feet: no sliding while winding up.
	var v := fighter.torso.linear_velocity
	if fighter.grounded:
		fighter.set_velocity(Vector2(0.0, v.y))
	if _cloud:
		_cloud.global_position = _cloud.global_position.lerp(torso_pos() + Vector2(0, -70), 0.2)
		_cloud.flash = 0.0
	var dir := _aim_dir()
	var from := _hand()
	_line.from = from
	_line.to = _ray(from, from + dir * AIM_LENGTH)
	_line.k = t / WINDUP
	if t >= WINDUP or (t >= MIN_AIM and Input.is_action_just_pressed(fighter._act("attack"))):
		_throw()
		return true
	return false


func _throw() -> void:
	if _slipper and is_instance_valid(_slipper) and fighter.weapon == _slipper:
		fighter._aim_angle = _aim
		fighter.throw_weapon()
		_slipper.electrify()
	if _cloud:
		_cloud.flash = 1.0
		_cloud.fade_out()
		_cloud = null
	if _line:
		_line.queue_free()
		_line = null
	Audio.play_at("whoosh_big", torso_pos(), 0.0, 1.2)


## The throw's direction, tilted up a little like Fighter.throw_weapon() does, so the line shows the real path.
func _aim_dir() -> Vector2:
	return Vector2(fighter.facing * cos(_aim), -sin(_aim)).rotated(-0.12 * fighter.facing).normalized()


func _hand() -> Vector2:
	return (fighter.parts["LowerArmR"] as RigidBody2D).to_global(fighter.hand_offset())


## Where a ray hits the level (or `to` if it hits nothing).
func _ray(from: Vector2, to: Vector2) -> Vector2:
	var query := PhysicsRayQueryParameters2D.create(from, to, Fighter.WORLD_LAYER)
	var hit := fighter.get_world_2d().direct_space_state.intersect_ray(query)
	return hit.position if hit else to


## Hopping on one shoe.
func _wind_down_step(delta: float) -> void:
	_hop_t -= delta
	if fighter.grounded and _hop_t <= 0.0:
		_hop_t = HOP_INTERVAL
		for part: RigidBody2D in fighter.parts.values():
			part.linear_velocity.y = -HOP_SPEED
	fighter._set_face("hurt", 0.1)


func pose_overrides() -> Dictionary:
	if phase == Phase.ACTIVE:
		# The slipper raised high behind the head, the other hand pointing the way.
		return {"UpperArmR": [3.0, 40.0], "LowerArmR": [0.5, 40.0],
				"UpperArmL": [PI / 2.0 + _aim, 30.0], "LowerArmL": [0.0, 30.0]}
	if phase == Phase.WIND_DOWN:
		# Standing on one foot, the bare one held up behind.
		return {"UpperLegL": [-0.5, 30.0], "LowerLegL": [-1.4, 30.0],
				"UpperArmL": [1.8, 25.0], "UpperArmR": [1.6, 25.0]}
	return {}


func _on_end() -> void:
	if _line:
		_line.queue_free()
		_line = null
	if _cloud:
		_cloud.fade_out()
		_cloud = null
	# Interrupted mid wind-up: the slipper just drops, uncharged.
	if _slipper and is_instance_valid(_slipper) and _slipper.holder == fighter:
		_slipper.electrified = false
		fighter.drop_weapon()
	_slipper = null


## A dark storm cloud with a flicker of lightning inside. It frees itself after fade_out().
class StormCloud extends Node2D:
	var flash := 0.0
	var _fade := 1.0
	var _fading := false

	func _ready() -> void:
		z_index = 31

	func fade_out() -> void:
		_fading = true

	func _process(delta: float) -> void:
		flash = maxf(flash - delta * 4.0, 0.0)
		if _fading:
			_fade -= delta * 1.5
			if _fade <= 0.0:
				queue_free()
		queue_redraw()

	func _draw() -> void:
		var a := clampf(_fade, 0.0, 1.0)
		var flicker := 0.6 if randf() < 0.08 else 0.0
		var body := Color("4a4e68").lerp(Color("fff27a"), maxf(flash, flicker * 0.4))
		var puffs := [Vector2(-18, 2), Vector2(-6, -5), Vector2(8, -6), Vector2(19, 1), Vector2(0, 5)]
		for p: Vector2 in puffs:
			draw_circle(p + Vector2(0, 2), 11.0, Color("1e1820", 0.6 * a))
		for p: Vector2 in puffs:
			draw_circle(p, 10.0, Color(body, 0.95 * a))
		for p: Vector2 in puffs:
			draw_circle(p + Vector2(-2, -3), 5.0, Color(1, 1, 1, 0.12 * a))
		# Rain streaks.
		var t := Time.get_ticks_msec() / 1000.0
		for i in 6:
			var x := -20.0 + i * 8.0
			var y := 10.0 + fmod(t * 120.0 + i * 13.0, 20.0)
			draw_line(Vector2(x, y), Vector2(x - 1.5, y + 4.0), Color(0.7, 0.8, 1.0, 0.6 * a), 1.0)


## A dashed, glowing line from Philas's hand to where the slipper will go.
class AimLine extends Node2D:
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var color := Color.WHITE
	var k := 0.0

	func _ready() -> void:
		z_index = 30

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var length := from.distance_to(to)
		if length < 1.0:
			return
		var dir := (to - from) / length
		var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 1000.0 * 30.0)
		var shift := fmod(Time.get_ticks_msec() / 1000.0 * 60.0, 12.0)
		var d := shift
		while d < length:
			var a := from + dir * d
			var b := from + dir * minf(d + 7.0, length)
			draw_line(a, b, Color(color, 0.35 * pulse), 4.0)
			draw_line(a, b, Color(1, 1, 1, 0.9 * pulse), 1.5)
			d += 12.0
		var r := lerpf(10.0, 4.0, clampf(k, 0.0, 1.0))
		draw_arc(to, r, 0.0, TAU, 16, Color(color, pulse), 1.5)
