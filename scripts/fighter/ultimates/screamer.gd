class_name ScreamerUltimate
extends Ultimate
## Ivar: SCREAMER. A football drops out of the sky onto his foot. He juggles it up once, plants his standing
## foot and swings his kicking leg way back (he can turn round, and aim with up/down while a dashed line shows
## the shot), then hits it on the volley as hard as he can: "BAM!" The ball rockets off with a fiery trail,
## nearly straight. The first fighter it hits takes the full blast (a big launch, "GOAL!"); the ball bounces off
## them and is spent. Before that it banks off a wall or the floor (twice at most), so he can bend it round.
## Crates and fences in its path are smashed and it flies on.
## Counterplay: the wind-up is slow and he isn't invulnerable (a heavy hit makes him fluff it), the aim line
## shows where it goes, it's a single shot that can miss (jump it, duck a high one, drop off a platform), and a
## guard halves it. Afterwards he celebrates (or holds his head after a miss), wide open.

const DROP_TIME := 0.3          # the ball falls onto his foot
const JUGGLE_TIME := 0.3        # one keepy-uppy, up to hip height
const WINDUP := 1.4             # he aims this long with the leg back (attack shoots early)
const SWING := 0.45             # the leg swings back while the ball drops, then holds
const MIN_AIM := 0.15           # attack can't shoot before the aim line has been up this long
const STRIKE_TIME := 0.12       # the leg whips through
const AIM_UP := 0.5             # radians, holding up
const AIM_DOWN := -0.3          # holding down: a low drive that skims off the floor
const AIM_LENGTH := 360.0
const CELEBRATE := 1.0

enum Step { DROP, JUGGLE, WINDUP, STRIKE }

var _step := Step.DROP
var _aim := 0.06
var _ball: PowerBall
var _line: LightningSlipperUltimate.AimLine
var _kicked := false
var _cheered := false
var _ground_y := 0.0


func _init() -> void:
	title = "SCREAMER"
	wind_down = CELEBRATE
	invulnerable_while_active = false   # the run-up can be punched: he fluffs the shot


func _on_begin() -> void:
	_step = Step.DROP
	_kicked = false
	_cheered = false
	_aim = 0.06
	_ground_y = _find_ground()
	_ball = PowerBall.new()
	_ball.shooter = fighter
	_ball.held = true
	arena().add_child(_ball)
	_ball.global_position = _ball_rest() + Vector2(0, -90)
	_line = LightningSlipperUltimate.AimLine.new()
	_line.color = fighter.stats.vfx_color
	arena().add_child(_line)
	_line.visible = false
	Audio.play_at("whoosh", _ball.global_position, -6.0, 0.7)


func _active(_delta: float, move: float, vertical: float) -> bool:
	if absf(move) > 0.3:
		fighter.facing = 1 if move > 0.0 else -1
	var want := AIM_UP if vertical < -0.5 else (AIM_DOWN if vertical > 0.5 else 0.06)
	_aim = lerpf(_aim, want, 0.25)
	if fighter.grounded:   # feet planted
		fighter.set_velocity(Vector2(0.0, fighter.torso.linear_velocity.y))
	var rest := _ball_rest()
	match _step:
		Step.DROP:
			# Falling out of the sky onto his foot.
			var k := clampf(t / DROP_TIME, 0.0, 1.0)
			_ball.global_position = rest + Vector2(0, -90.0 * (1.0 - k * k))
			_ball.spin += 0.2 * fighter.facing
			if t >= DROP_TIME:
				_next(Step.JUGGLE)
				Audio.play_at("boing", rest, -8.0, 1.6)
				fighter._set_face("shout", 0.2)
		Step.JUGGLE:
			# One keepy-uppy: a hop up to hip height, hanging there for the volley.
			var k := clampf(t / JUGGLE_TIME, 0.0, 1.0)
			_ball.global_position = rest + Vector2(fighter.facing * 2.0 * k, -_juggle_height() * sin(k * PI * 0.5))
			_ball.spin += 0.15 * fighter.facing
			if t >= JUGGLE_TIME:
				_next(Step.WINDUP)
				_line.visible = true
		Step.WINDUP:
			# The ball drops a little while the leg swings back; the line shows the shot.
			var k := clampf(t / SWING, 0.0, 1.0)
			_ball.global_position = rest + Vector2(fighter.facing * 2.0, -_juggle_height() * (1.0 - 0.35 * k * k))
			fighter._set_face("angry", 0.1)
			fighter._drive(fighter.torso, fighter.facing * -0.22 * k, 20.0, 0.45)   # leaning back for power
			_line.from = _ball.global_position
			_line.to = _ray(_line.from, _line.from + _aim_dir() * AIM_LENGTH)
			_line.k = t / WINDUP
			if t >= WINDUP or (t >= MIN_AIM and Input.is_action_just_pressed(fighter._act("attack"))):
				_next(Step.STRIKE)
		Step.STRIKE:
			fighter._drive(fighter.torso, fighter.facing * 0.15, 30.0, 0.6)
			if not _kicked:
				_kick()
			if t >= STRIKE_TIME:
				return true
	return false


func _next(s: Step) -> void:
	_step = s
	t = 0.0


func _kick() -> void:
	_kicked = true
	if _line:
		_line.queue_free()
		_line = null
	var at := _ball.global_position
	_ball.launch(_aim_dir() * PowerBall.SPEED)
	fighter._set_face("shout", 0.5)
	fighter.hit_landed.emit(2.5, at, fighter.stats.vfx_color)   # a little shake on the strike itself
	Vfx.sparks(arena(), at, Color("ffd24a"), 14, 300.0, _aim_dir())
	Vfx.air_ring(arena(), at, Color.WHITE)
	Vfx.comic_word(arena(), at + Vector2(fighter.facing * 18, -40), "BAM!", Color("ffd24a"), true)
	Audio.play_at("ball_kick", at, 2.0, 1.0, 0.03)
	Audio.play_at("whoosh_big", at, -2.0, 0.8)


func _on_wind_down() -> void:
	pass


func _wind_down_step(_delta: float) -> void:
	if fighter.grounded:
		var v := fighter.torso.linear_velocity
		fighter.set_velocity(Vector2(v.x * 0.85, v.y))
	if not _cheered and _ball and is_instance_valid(_ball) and _ball.scored:
		_cheered = true
		var head := (fighter.parts["Head"] as RigidBody2D).global_position
		Vfx.comic_word(arena(), head + Vector2(0, -26), "GOOOAL!", Color("8fe36a"), true)
		Audio.play_at("crowd_cheer", head, -4.0, 1.0, 0.02)
		for part: RigidBody2D in fighter.parts.values():   # a jump for joy
			part.linear_velocity.y = -170.0
	fighter._set_face("shout" if _cheered else ("hurt" if t > 0.4 else ""), 0.1)


func pose_overrides() -> Dictionary:
	var kick := "LegR"
	var other := "LegL"
	if phase == Phase.ACTIVE:
		match _step:
			Step.DROP, Step.JUGGLE:
				# Arms out for balance, the kicking foot lifted for the juggle.
				var lift := sin(clampf(t / JUGGLE_TIME, 0.0, 1.0) * PI) if _step == Step.JUGGLE else 0.0
				return {"Upper" + kick: [0.3 + 0.6 * lift, 34.0], "Lower" + kick: [-0.9 * lift, 34.0],
						"UpperArmL": [0.9, 26.0], "LowerArmL": [0.4, 26.0],
						"UpperArmR": [1.1, 26.0], "LowerArmR": [0.6, 26.0]}
			Step.WINDUP:
				# The kicking leg swung far back with the knee bent, the standing knee loaded, arms flung out.
				var k: float = ease(clampf(t / SWING, 0.0, 1.0), 0.6)
				return {"Upper" + kick: [lerpf(0.2, -1.35, k), 55.0], "Lower" + kick: [lerpf(-0.6, -2.2, k), 55.0],
						"Upper" + other: [0.25, 30.0], "Lower" + other: [-0.45, 30.0],
						"UpperArmL": [lerpf(0.9, 1.9, k), 30.0], "LowerArmL": [0.3, 30.0],
						"UpperArmR": [lerpf(1.1, -0.7, k), 30.0], "LowerArmR": [0.4, 30.0]}
			Step.STRIKE:
				# Snap: the leg whips straight through along the aim, the arms swap over.
				return {"Upper" + kick: [PI / 2.0 + _aim + 0.3, 60.0], "Lower" + kick: [0.0, 60.0],
						"Upper" + other: [-0.3, 34.0], "Lower" + other: [-0.1, 34.0],
						"UpperArmL": [-1.2, 34.0], "LowerArmL": [-0.2, 34.0],
						"UpperArmR": [1.6, 34.0], "LowerArmR": [0.5, 34.0]}
	if phase == Phase.WIND_DOWN:
		if _cheered:
			# Both arms flung up in a V.
			return {"UpperArmL": [-2.5, 40.0], "LowerArmL": [0.0, 40.0],
					"UpperArmR": [2.5, 40.0], "LowerArmR": [0.0, 40.0]}
		if t < 0.25:   # the follow-through
			return {"Upper" + kick: [1.6, 30.0], "Lower" + kick: [-0.2, 30.0]}
		if t > 0.4:
			# A miss: both hands on his head.
			return {"UpperArmL": [2.7, 30.0], "LowerArmL": [2.5, 30.0],
					"UpperArmR": [2.7, 30.0], "LowerArmR": [2.5, 30.0]}
	return {}


func _on_end() -> void:
	if _line:
		_line.queue_free()
		_line = null
	# Knocked out of the run-up: the ball just rolls away.
	if _ball and is_instance_valid(_ball) and _ball.held:
		_ball.launch(Vector2(fighter.facing * 90.0, -120.0), false)
		if fighter.alive and fighter.is_inside_tree() and not fighter.is_queued_for_deletion():
			Vfx.comic_word(arena(), _ball.global_position + Vector2(0, -18), "whoops", Color("c8c4d0"), false)
	_ball = null


## The ground under him (for where the ball lands at his feet).
func _find_ground() -> float:
	var from := torso_pos()
	var hit := _ray_hit(from, from + Vector2(0, 120))
	return hit.position.y if hit else from.y + 30.0 * fighter._s


## Where the ball sits: on the ground just in front of his kicking foot.
func _ball_rest() -> Vector2:
	if fighter.grounded:
		_ground_y = _find_ground()
	return Vector2(torso_pos().x + fighter.facing * 17.0 * fighter._s, _ground_y - PowerBall.RADIUS)


func _juggle_height() -> float:
	return 8.0 * fighter._s


func _aim_dir() -> Vector2:
	return Vector2(fighter.facing * cos(_aim), -sin(_aim)).normalized()


func _ray_hit(from: Vector2, to: Vector2) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(from, to, Fighter.WORLD_LAYER)
	return fighter.get_world_2d().direct_space_state.intersect_ray(query)


func _ray(from: Vector2, to: Vector2) -> Vector2:
	var hit := _ray_hit(from, to)
	return hit.position if hit else to


## The football. Held: the ultimate places it. Powered: it flies fast and nearly straight with a fiery trail,
## banks off walls and the floor, smashes props, and blasts the first fighter it touches. Spent: an ordinary
## ball that bounces about and fades away. It isn't a physics body: it raycasts its own path.
class PowerBall extends Node2D:
	const RADIUS := 5.0
	const SPEED := 980.0
	const GRAVITY := 160.0           # a slight dip on the shot
	const SPENT_GRAVITY := 900.0
	const MAX_POWER_TIME := 1.3
	const MAX_BANKS := 2
	const DAMAGE := 20.0
	const HEAD_DAMAGE := 23.0
	const KNOCKBACK := 1050.0
	const LIFT := 0.35
	const PROP_DAMAGE := 45.0
	const SPENT_TIME := 2.2
	const FADE := 0.5
	const TRAIL := 9

	var shooter: Fighter = null
	var held := false
	var powered := false
	## The shot hit a fighter (Ivar celebrates).
	var scored := false
	var velocity := Vector2.ZERO
	var spin := 0.0

	var _timer := 0.0
	var _banks := 0
	var _trail: Array[Vector2] = []
	var _props_hit: Array = []

	func _ready() -> void:
		z_index = 7

	## Off the foot: `powered` for the real shot, false when it just dribbles away.
	func launch(v: Vector2, power := true) -> void:
		held = false
		powered = power
		velocity = v
		_timer = 0.0

	func _physics_process(delta: float) -> void:
		if held:
			queue_redraw()
			return
		_timer += delta
		if powered:
			_fly_powered(delta)
		else:
			_fly_spent(delta)
		spin += velocity.x * delta / RADIUS
		_trail.push_front(global_position)
		if _trail.size() > TRAIL:
			_trail.pop_back()
		queue_redraw()

	func _fly_powered(delta: float) -> void:
		velocity.y += GRAVITY * delta
		var from := global_position
		var to := from + velocity * delta
		# Fighters: anything within the ball's radius along the step (checked in small sub-steps).
		var steps := maxi(1, ceili(from.distance_to(to) / 6.0))
		for i in steps:
			var p := from.lerp(to, float(i + 1) / steps)
			if _touch_fighter(p):
				return
		# The level and props: a ray along the step.
		var query := PhysicsRayQueryParameters2D.create(from, to + velocity.normalized() * RADIUS,
				Fighter.WORLD_LAYER | Destructible.PROP_LAYER)
		var hit := get_world_2d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			global_position = to
		elif hit.collider is Destructible.Hurtbox:
			var box := hit.collider as Destructible.Hurtbox
			global_position = to
			if not box in _props_hit:   # it smashes through and flies on
				_props_hit.append(box)
				box.damage(PROP_DAMAGE, velocity.normalized(), _by())
				velocity *= 0.85
				Audio.play_at("bonk", hit.position, -2.0, 0.8)
		else:
			_bank(hit.position, hit.normal)
		if _timer > MAX_POWER_TIME or velocity.length() < 350.0:
			powered = false

	## Off a wall or the floor: bounce and keep going (it loses some pace), up to MAX_BANKS times.
	func _bank(at: Vector2, normal: Vector2) -> void:
		global_position = at + normal * (RADIUS + 0.5)
		velocity = velocity.bounce(normal) * 0.82
		_banks += 1
		Audio.play_at("boing", at, -4.0, 1.2)
		Vfx.dust(get_parent(), at, 3, 0.8)
		if _banks > MAX_BANKS:
			powered = false
			velocity *= 0.5

	func _touch_fighter(p: Vector2) -> bool:
		var by := _by()
		for node in get_tree().get_nodes_in_group("fighters"):
			var f := node as Fighter
			if f == null or f == shooter or not f.alive or f.torso == null or (by and by.spares(f)):
				continue
			for part: RigidBody2D in f.parts.values():
				if part.global_position.distance_to(p) > RADIUS + 8.0 * f._s:
					continue
				global_position = p
				_hit(f, part)
				return true
		return false

	func _hit(other: Fighter, part: RigidBody2D) -> void:
		var dir := velocity.normalized()
		var at := global_position
		powered = false
		# It bounces back off them.
		velocity = Vector2(-dir.x * 160.0, -240.0)
		if other.invulnerable:
			return
		var by := _by()
		var head: bool = part == other.parts.get("Head")
		var kb := (Vector2(signf(dir.x) if absf(dir.x) > 0.2 else 0.0, 0.0) + dir * 0.6 + Vector2(0, -LIFT))
		kb = kb.normalized() * KNOCKBACK
		if by:
			by.ignore_collisions_with(other, 0.4)
		if other.take_hit(HEAD_DAMAGE if head else DAMAGE, kb, part, true, by, Fighter.Guard.HALF):
			return
		other.daze(1.2)
		scored = true
		var col: Color = by.stats.vfx_color if by else Color("ffd24a")
		var arena := get_parent()
		if arena and arena.has_method("_on_hit_landed"):
			arena._on_hit_landed(4.0, at, col)
		Vfx.burst(arena, at, Color("ffd24a"), 1.6)
		Vfx.comic_word(arena, at + Vector2(0, -16), "HEADER!" if head else "GOAL!", Color("ffd24a"), true)
		Audio.play_at("bonk", at, 2.0, 0.7)

	func _fly_spent(delta: float) -> void:
		velocity.y += SPENT_GRAVITY * delta
		var from := global_position
		var to := from + velocity * delta
		var query := PhysicsRayQueryParameters2D.create(from, to + velocity.normalized() * RADIUS, Fighter.WORLD_LAYER)
		var hit := get_world_2d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			global_position = to
		else:
			global_position = hit.position + hit.normal * (RADIUS + 0.5)
			velocity = velocity.bounce(hit.normal) * 0.6
			velocity.x *= 0.9
			if velocity.length() > 80.0:
				Audio.play_at("boing", hit.position, -12.0, 1.5)
		if _timer > SPENT_TIME:
			modulate.a = clampf(1.0 - (_timer - SPENT_TIME) / FADE, 0.0, 1.0)
			if _timer > SPENT_TIME + FADE:
				queue_free()

	func _by() -> Fighter:
		return shooter if is_instance_valid(shooter) else null

	func _draw() -> void:
		var ink := Color("1e1820")
		if powered:
			# A fiery comet tail behind it.
			for i in range(_trail.size() - 1, 0, -1):
				var k := 1.0 - float(i) / TRAIL
				var p := to_local(_trail[i])
				draw_circle(p, RADIUS * (0.4 + 0.9 * k), Color(Color("ff6a2a"), 0.5 * k))
				draw_circle(p, RADIUS * (0.2 + 0.6 * k), Color(Color("ffd24a"), 0.7 * k))
			var back := -velocity.normalized()
			for j in 3:   # speed lines
				var side := back.orthogonal() * (j - 1) * 4.0
				draw_line(back * 8.0 + side, back * (22.0 + 6.0 * (j % 2)) + side, Color(1, 1, 1, 0.7), 1.0)
		draw_circle(Vector2.ZERO, RADIUS + 1.0, ink)
		draw_circle(Vector2.ZERO, RADIUS, Color("f4f1e6"))
		draw_circle(Vector2(-1.2, -1.4), RADIUS * 0.45, Color(1, 1, 1, 0.6))
		for k in 5:   # the black patches, spinning
			var p := Vector2.from_angle(spin + k * TAU / 5.0) * RADIUS * 0.62
			draw_circle(p, 1.3, ink)
		draw_circle(Vector2.ZERO, 1.6, ink)
		if powered:
			draw_arc(Vector2.ZERO, RADIUS + 1.5, 0.0, TAU, 16, Color("ffd24a", 0.8), 1.0)
