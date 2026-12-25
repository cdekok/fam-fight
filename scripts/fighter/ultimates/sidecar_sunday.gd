class_name SidecarSundayUltimate
extends Ultimate
## Jan: SIDECAR SUNDAY. Grandpa's old black boxer-twin motorbike with a sidecar (a big teddy bear riding in it)
## rolls in under him. He kick-starts it, honks the horn, pops a wheelie and goes for a Sunday ride straight
## through everyone. A fighter standing in the way is bowled over the handlebars; anyone ducking, lying down
## or already knocked flat gets driven right over (tyre tracks across the body, dazed for a long time). The
## stick turns the bike round (a skidding U-turn) or opens the throttle, jump hops it, Punch honks. He brakes
## by himself at the edge of the stage, and turns round at walls. When the ride is over he climbs off holding
## his back, and the bike putters off on its own.
## Counterplay: he isn't invulnerable on the bike. A heavy hit from behind or above (a jump-kick over the
## front) knocks him off and the bike crashes. Jump over it or get onto another platform; a guard halves the
## hit; the same fighter can only be hit twice (the second for half); and he's wide open afterwards.

const MOUNT_TIME := 0.5         # rolling in, kick-starting and revving before it goes
const RIDE_TIME := 3.2
const STOP_TIME := 0.35         # braking to a halt at the end
const SPEED := 330.0
const TURBO := 430.0            # the stick held forward
const ACCEL := 1100.0
const TURN_TIME := 0.34         # a skidding U-turn
const TURN_COOLDOWN := 0.25
const HOP_SPEED := 380.0
const HIT_SPEED := 90.0         # slower than this, the bike doesn't hurt
const BUMP_DAMAGE := 17.0
const BUMP_KNOCKBACK := Vector2(560.0, -480.0)
const RUN_OVER_DAMAGE := 15.0
const RUN_OVER_KNOCKBACK := Vector2(150.0, -300.0)
const RUN_OVER_DAZE := 2.2
const REHIT := 0.7              # seconds before the same fighter can be hit again
const MAX_HITS := 2             # per fighter per ride; the second one does half
const PROP_DAMAGE := 45.0
const HORN_COOLDOWN := 0.5
## Where Jan's torso sits on the bike, relative to its ground point (facing right, body scale 1).
const SEAT := Vector2(-7.0, -33.0)

enum Step { MOUNT, RIDE, STOP }

var _step := Step.MOUNT
var _step_t := 0.0
var _bike: Motorbike
var _turn_t := 0.0
var _turn_cooldown := 0.0
var _horn_t := 0.0
var _puff_t := 0.0
var _hits := {}                 # Fighter -> [count, time of the last hit]
var _props_hit := {}            # Destructible -> time it was last hit
var _masks := {}                # part -> collision_mask, while he rides


func _init() -> void:
	title = "SIDECAR SUNDAY"
	wind_down = 0.9


func _on_begin() -> void:
	_step = Step.MOUNT
	_step_t = 0.0
	_turn_t = 0.0
	_turn_cooldown = 0.0
	_horn_t = 0.0
	_hits.clear()
	_props_hit.clear()
	_bike = Motorbike.new()
	_bike.dir = fighter.facing
	_bike.size = fighter._s
	arena().add_child(_bike)
	_bike.global_position = fighter._feet()
	_bike.land()
	# He rides the bike: his body stops touching the level (the bike does that), and he passes through the
	# others (the bike hits them instead). He can still be hit, so someone can knock him off.
	_masks.clear()
	for part: RigidBody2D in fighter.parts.values():
		_masks[part] = part.collision_mask
		part.collision_mask = 0
	for e in enemies():
		fighter.ignore_collisions_with(e, MOUNT_TIME + RIDE_TIME + STOP_TIME + 0.4)
	Vfx.smoke(arena(), _bike.exhaust(), 6, Color("bfb8ae"))
	Vfx.dust(arena(), _bike.global_position, 6, 1.0)
	Vfx.comic_word(arena(), _bike.global_position + Vector2(0, -58), "VROOM!", fighter.stats.vfx_color, true)
	Audio.play_at("moto_start", _bike.global_position, 0.0, 1.0, 0.0)


func _active(delta: float, move: float, _vertical: float) -> bool:
	if not is_instance_valid(_bike):
		return true
	_step_t += delta
	match _step:
		Step.MOUNT:
			_bike.rev = 1.0   # shakes while it warms up
			if absf(move) > 0.3:
				_set_dir(1 if move > 0.0 else -1)
			_bike.drive(delta, 0.0, ACCEL)
			_puffs(delta, 0.06)
			if _step_t >= MOUNT_TIME:
				_step = Step.RIDE
				_step_t = 0.0
				_bike.rev = 0.0
				_bike.wheelie = 1.0
				_horn()
				Audio.play_at("moto_engine", _bike.global_position, -1.0, 1.0, 0.0)
		Step.RIDE:
			_ride(delta, move)
			if _step_t >= RIDE_TIME:
				_step = Step.STOP
				_step_t = 0.0
				Audio.play_at("moto_skid", _bike.global_position, -4.0, 1.1)
		Step.STOP:
			_bike.drive(delta, 0.0, SPEED / STOP_TIME)
			_skid_dust()
			_run_over()
			if _step_t >= STOP_TIME:
				return true
	_follow_bike(delta)
	return false


func _ride(delta: float, move: float) -> void:
	_turn_cooldown -= delta
	_horn_t -= delta
	var dir := _bike.dir
	# Turn round: the stick pushed the other way, a wall ahead, or no ground ahead (the edge of the stage).
	if _turn_t <= 0.0 and _turn_cooldown <= 0.0 and _bike.grounded:
		var turn_back := absf(move) > 0.5 and signf(move) != float(dir)
		if turn_back or _bike.wall_ahead() or _bike.ledge_ahead():
			_turn_t = TURN_TIME
			_bike.turning = 0.0
			Vfx.comic_word(arena(), _bike.global_position + Vector2(0, -50), "SKRRT!", Color("e8e2d6"), false)
			Audio.play_at("moto_skid", _bike.global_position, -3.0)
	if _turn_t > 0.0:
		_turn_t -= delta
		var k := 1.0 - _turn_t / TURN_TIME
		_bike.turning = k
		_bike.drive(delta, 0.0, SPEED * 2.0 / TURN_TIME)
		if k >= 0.5 and _bike.dir == dir:
			_set_dir(-dir)
		_skid_dust()
		if _turn_t <= 0.0:
			_bike.turning = -1.0
			_turn_cooldown = TURN_COOLDOWN
	else:
		var throttle := TURBO if move * dir > 0.5 else SPEED
		_bike.drive(delta, dir * throttle, ACCEL)
	if Input.is_action_just_pressed(fighter._act("jump")) and _bike.grounded:
		_bike.hop(HOP_SPEED)
		Vfx.dust(arena(), _bike.global_position, 5, 1.0)
		Audio.play_at("moto_rev", _bike.global_position, -3.0)
	if Input.is_action_just_pressed(fighter._act("attack")) and _horn_t <= 0.0:
		_horn()
	_puffs(delta, 0.09)
	if absf(_bike.speed) > 250.0 and Engine.get_physics_frames() % 3 == 0:
		Vfx.dust(arena(), _bike.rear_ground(), 1, 0.6)
	_run_over()


func _set_dir(d: int) -> void:
	_bike.dir = d
	fighter.facing = d


func _horn() -> void:
	_horn_t = HORN_COOLDOWN
	Vfx.comic_word(arena(), _bike.to_global(Vector2(22, -36)), ["TOOT TOOT!", "HONK!", "OPZIJ!"].pick_random(),
			Color("ffe27a"), false)
	Audio.play_at("moto_horn", _bike.global_position, -2.0, 1.0, 0.03)


## Exhaust puffs out of the pipe at the back.
func _puffs(delta: float, every: float) -> void:
	_puff_t -= delta
	if _puff_t <= 0.0:
		_puff_t = every
		Vfx.smoke(arena(), _bike.exhaust(), 1, Color("bfb8ae"))


func _skid_dust() -> void:
	if _bike.grounded and absf(_bike.speed) > 40.0 and Engine.get_physics_frames() % 2 == 0:
		Vfx.dust(arena(), _bike.rear_ground(), 2, 0.9)


## Jan's body rides along on the saddle.
func _follow_bike(delta: float) -> void:
	var seat := _bike.to_global(SEAT)   # swings round with the bike in a U-turn, tips back in a wheelie
	fighter.set_velocity((seat - torso_pos()) / maxf(delta, 0.001))


## Everyone the bike drives into: bowled over the front if standing, driven over if down low.
func _run_over() -> void:
	if absf(_bike.speed) < HIT_SPEED:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var dir := float(signf(_bike.speed))
	for e in enemies():
		var d := e.torso.global_position - _bike.global_position
		var along := d.x * dir
		if along < -30.0 * _bike.size or along > 34.0 * _bike.size or d.y < -62.0 * _bike.size or d.y > 8.0:
			continue
		var record: Array = _hits.get(e, [0, -10.0])
		if record[0] >= MAX_HITS or now - record[1] < REHIT:
			continue
		_hits[e] = [record[0] + 1, now]
		var k := 1.0 if record[0] == 0 else 0.5
		var low: bool = e.posture != Fighter.Posture.STAND or d.y > -18.0 * e._s
		if low:
			hit(e, RUN_OVER_DAMAGE * k, Vector2(RUN_OVER_KNOCKBACK.x * dir, RUN_OVER_KNOCKBACK.y), 2.5,
					["SQUASH!", "FLAT!", "KA-THUMP!"].pick_random())
			e.daze(RUN_OVER_DAZE)
			var tracks := TyreTracks.new()
			tracks.victim = e
			arena().add_child(tracks)
			_bike.hop(170.0)   # bumping up over the body
			Audio.play_at("bonk", e.torso.global_position, 0.0, 0.8)
		else:
			hit(e, BUMP_DAMAGE * k, Vector2(BUMP_KNOCKBACK.x * dir, BUMP_KNOCKBACK.y) * lerpf(0.7, 1.0, k), 3.0,
					["BONK!", "WHAM!", "HONK!"].pick_random())
			_bike.shake = 1.0
			Audio.play_at("punch_heavy", e.torso.global_position, 0.0, 0.85)
		Audio.voice(e.fighter_id(), e.torso.global_position, not low)
	_smash_props(now, dir)


func _smash_props(now: float, dir: float) -> void:
	var level: Level = arena().get("level")
	if level == null:
		return
	var body := Rect2(_bike.global_position + Vector2(-30.0 * _bike.size, -34.0 * _bike.size),
			Vector2(64.0, 34.0) * _bike.size)
	for prop in level.props:
		if prop.broken or now - float(_props_hit.get(prop, -10.0)) < REHIT:
			continue
		if body.intersects(prop.rect()):
			_props_hit[prop] = now
			prop.damage(PROP_DAMAGE, Vector2(dir, -0.3), fighter)
			_bike.shake = 1.0


func _on_wind_down() -> void:
	_dismount()
	if is_instance_valid(_bike):
		_bike.leave()
	_bike = null
	fighter._set_face("wince", 0.9)
	Vfx.comic_word(arena(), _head() + Vector2(0, -22), ["Oof, my back...", "Ach, mijn rug!", "Lovely ride."].pick_random(),
			Color("ffe9b0"), false)


func _wind_down_step(_delta: float) -> void:
	fighter._set_face("wince" if t < 0.6 else "", 0.1)
	if fighter.grounded:
		var v := fighter.torso.linear_velocity
		fighter.set_velocity(Vector2(v.x * 0.8, v.y))


## Off the bike, standing next to it.
func _dismount() -> void:
	if _masks.is_empty():
		return
	var ground := _bike.global_position if is_instance_valid(_bike) else fighter._feet()
	var stand := Vector2(torso_pos().x, ground.y - fighter._ride_height)
	for part: RigidBody2D in fighter.parts.values():
		part.global_position += stand - torso_pos()
	fighter.set_velocity(Vector2.ZERO)
	_restore_body()


func _restore_body() -> void:
	for part: RigidBody2D in _masks:
		if is_instance_valid(part):
			part.collision_mask = _masks[part]
	_masks.clear()


func pose_overrides() -> Dictionary:
	# Pose angles: 0 = hanging down, PI/2 = straight ahead, PI = straight up; a forearm's is relative to its upper arm.
	if phase == Phase.ACTIVE:
		# On the saddle: thighs forward, shins down to the footpegs, both hands on the handlebars.
		return {"UpperLegL": [1.45, 40.0], "LowerLegL": [-1.35, 40.0],
				"UpperLegR": [1.3, 40.0], "LowerLegR": [-1.25, 40.0],
				"UpperArmL": [1.2, 40.0], "LowerArmL": [0.35, 40.0],
				"UpperArmR": [1.05, 40.0], "LowerArmR": [0.45, 40.0]}
	if phase == Phase.WIND_DOWN:
		# Climbed off, one hand pressed to the small of his back, the other waving the bike goodbye.
		return {"UpperArmL": [-0.7, 30.0], "LowerArmL": [1.7, 30.0],
				"UpperArmR": [2.4, 25.0], "LowerArmR": [0.5 + 0.4 * sin(t * 14.0), 25.0],
				"UpperLegL": [0.15, 25.0], "LowerLegL": [-0.25, 25.0]}
	return {}


func _on_end() -> void:
	_restore_body()
	if is_instance_valid(_bike):
		# Knocked off mid-ride: the bike tips over and skids away in a cloud of smoke.
		_bike.crash()
	_bike = null


func _head() -> Vector2:
	return (fighter.parts["Head"] as RigidBody2D).global_position


## The motorbike: an old black boxer twin with chrome, a sprung leather saddle and, on the near side, a
## bullet-shaped sidecar with a big teddy bear in it. Not a physics body: it rolls along the ground with rays,
## falls with gravity and hops. Its origin is the ground point under the middle of the bike. Drawn in two
## layers: the bike behind the rider, the sidecar in front of him.
class Motorbike extends Node2D:
	const WHEEL := 8.5
	const GRAVITY := 980.0
	const INK := Color("1e1820")

	var dir := 1
	var size := 1.0
	var speed := 0.0            # along x, px/s
	var vel_y := 0.0
	var grounded := false
	var rev := 0.0              # > 0: revving on the spot (shakes)
	var wheelie := 0.0          # 1 -> 0: the front wheel up after pulling away
	var shake := 0.0            # a jolt from hitting something
	var turning := -1.0         # 0..1 through a U-turn (the bike swings round), -1 = not turning
	var _roll := 0.0            # wheel spin
	var _leaving := -1.0        # >= 0: riderless, puttering off
	var _crashed := -1.0        # >= 0: crashed, tumbling away
	var _spin := 0.0
	var _sidecar: Node2D

	func _ready() -> void:
		z_index = -1
		_sidecar = Node2D.new()
		_sidecar.z_index = 4
		_sidecar.z_as_relative = false
		_sidecar.draw.connect(_draw_sidecar)
		add_child(_sidecar)
		_update_look()

	func exhaust() -> Vector2:
		return to_global(Vector2(-32, -7))

	func rear_ground() -> Vector2:
		return to_global(Vector2(-20, 0))

	## Snap down onto the ground below.
	func land() -> void:
		var hit := _ray(global_position + Vector2(0, -30), global_position + Vector2(0, 60))
		if not hit.is_empty():
			global_position.y = hit.position.y
			grounded = true

	func hop(v: float) -> void:
		vel_y = -v
		grounded = false

	## Speed up (or brake) toward `want` px/s at `accel`, then roll along: fall, land, follow the ground.
	func drive(delta: float, want: float, accel: float) -> void:
		speed = move_toward(speed, want, accel * delta)
		_move(delta)

	func wall_ahead() -> bool:
		var from := global_position + Vector2(0, -12) * size
		var hit := _ray(from, from + Vector2(dir * (34.0 * size + absf(speed) * 0.05), 0))
		# A crate or a bin isn't a wall: the bike smashes straight through it.
		return not hit.is_empty() and not hit.collider is Destructible and absf((hit.normal as Vector2).x) > 0.7

	## Nothing to land on ahead: the edge of the stage.
	func ledge_ahead() -> bool:
		var from := global_position + Vector2(dir * (40.0 * size + absf(speed) * 0.08), -10)
		return _ray(from, from + Vector2(0, 600)).is_empty()

	## The ride is over: it putters off on its own and fades away.
	func leave() -> void:
		_leaving = 0.0
		turning = -1.0

	## The rider got knocked off: it tips over, skids and smokes, then fades.
	func crash() -> void:
		_crashed = 0.0
		turning = -1.0
		if grounded:
			hop(200.0)
		_crash_fx.call_deferred()   # deferred: this can happen while the arena is being torn down

	func _crash_fx() -> void:
		if not is_inside_tree() or get_parent().is_queued_for_deletion():
			return
		Vfx.smoke(get_parent(), global_position + Vector2(0, -14), 8, Color("6a6470"))
		Vfx.comic_word(get_parent(), global_position + Vector2(0, -40), "CRASH!", Color("ff9a3c"), true)
		Audio.play_at("clatter", global_position, 0.0, 0.8)

	func _physics_process(delta: float) -> void:
		if _leaving >= 0.0:
			_leaving += delta
			drive(delta, dir * 140.0, 300.0)
			modulate.a = clampf(1.0 - (_leaving - 0.6) / 0.6, 0.0, 1.0)
			if fmod(_leaving, 0.15) < delta:
				Vfx.smoke(get_parent(), exhaust(), 1, Color("bfb8ae"))
			if _leaving >= 1.2:
				queue_free()
		elif _crashed >= 0.0:
			_crashed += delta
			drive(delta, 0.0, 500.0)
			_spin = move_toward(_spin, PI / 2.0 * 0.9, delta * 6.0)   # tipping over onto its side
			modulate.a = clampf(1.0 - (_crashed - 0.8) / 0.5, 0.0, 1.0)
			if _crashed >= 1.3:
				queue_free()
		_roll += speed * delta / (WHEEL * size)
		rev = move_toward(rev, 0.0, delta * 0.5)
		wheelie = move_toward(wheelie, 0.0, delta * 1.8)
		shake = move_toward(shake, 0.0, delta * 5.0)
		_update_look()
		queue_redraw()
		_sidecar.queue_redraw()

	func _move(delta: float) -> void:
		if global_position.y > 2000.0:
			return   # fell off the world
		vel_y += GRAVITY * delta
		var next := global_position + Vector2(speed, vel_y) * delta
		if vel_y >= 0.0:
			# Look for the ground from a little above the wheels (that rides up small steps) to where it ends
			# up, plus a little extra while grounded so it hugs the floor instead of hopping off every bump.
			var reach := next.y + (4.0 if grounded else 1.0)
			var hit := _ray(Vector2(next.x, global_position.y - 20.0 * size), Vector2(next.x, reach))
			if not hit.is_empty():
				if not grounded and vel_y > 300.0:
					Vfx.dust(get_parent(), hit.position, 4, 1.0)
					Audio.play_at("land", hit.position, -6.0, 0.8)
				next.y = hit.position.y
				vel_y = 0.0
				grounded = true
			else:
				grounded = false
		else:
			grounded = false
		global_position = next

	func _ray(from: Vector2, to: Vector2) -> Dictionary:
		var query := PhysicsRayQueryParameters2D.create(from, to, Fighter.WORLD_LAYER)
		return get_world_2d().direct_space_state.intersect_ray(query)

	## Facing, the swing round during a U-turn, the wheelie, the shake and tipping over in a crash.
	func _update_look() -> void:
		var sx := float(dir)
		if turning >= 0.0:
			# Swings round through side-on: shrinks to nothing at the halfway point, then grows facing the new way.
			sx = float(dir) * maxf(absf(cos(turning * PI)), 0.12)
		scale = Vector2(sx, 1.0) * size
		var lean := -0.22 * sin(wheelie * PI * 0.5) if wheelie > 0.0 else 0.0
		if not grounded and _crashed < 0.0:
			lean += clampf(vel_y / 2000.0, -0.15, 0.15)
		rotation = (lean + _spin * 0.3) * float(dir) + randf_range(-1, 1) * 0.03 * (rev + shake)

	# --- Drawing (facing right, origin on the ground in the middle) ---------------------------

	func _wheel(c: Vector2, r: float) -> void:
		draw_circle(c, r + 0.8, INK)
		draw_circle(c, r, Color("2a2a30"))                        # tyre
		draw_circle(c, r - 2.0, Color("3c3c44"))
		draw_arc(c, r - 2.0, 0.0, TAU, 20, Color("c9ccd4"), 1.0)  # chrome rim
		for i in 8:                                               # spokes, turning with the wheel
			var a := _roll + TAU * i / 8.0
			draw_line(c, c + Vector2.from_angle(a) * (r - 2.2), Color("a9acb4"), 0.5)
		draw_circle(c, 1.6, Color("d8dae0"))
		draw_circle(c, 0.7, INK)

	func _draw() -> void:
		var black := Color("202026")
		var gloss := Color("4a4a58")
		var chrome := Color("d0d3da")
		var rear := Vector2(-20, -WHEEL)
		var front := Vector2(21, -WHEEL)
		# The exhaust and fishtail silencer, low along the back.
		draw_line(Vector2(3, -8), Vector2(-26, -7), INK, 3.6)
		draw_line(Vector2(3, -8), Vector2(-26, -7), chrome, 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(-20, -9.5), Vector2(-33, -9), Vector2(-34, -4.5),
				Vector2(-20, -5)]), INK)
		draw_colored_polygon(PackedVector2Array([Vector2(-20.5, -8.8), Vector2(-32.5, -8.3), Vector2(-33.2, -5.2),
				Vector2(-20.5, -5.7)]), chrome)
		draw_line(Vector2(-31, -7.8), Vector2(-22, -8.2), Color.WHITE, 0.6)
		_wheel(rear, WHEEL)
		_wheel(front, WHEEL)
		# Mudguards over both wheels.
		draw_arc(rear, WHEEL + 2.0, PI * 1.02, PI * 1.85, 12, INK, 3.4)
		draw_arc(rear, WHEEL + 2.0, PI * 1.05, PI * 1.82, 12, black, 2.0)
		draw_arc(front, WHEEL + 2.0, PI * 1.15, PI * 1.95, 12, INK, 3.4)
		draw_arc(front, WHEEL + 2.0, PI * 1.18, PI * 1.92, 12, black, 2.0)
		# The frame.
		for seg: Array in [[rear, Vector2(-8, -19)], [Vector2(-8, -19), Vector2(13, -21)], [Vector2(-8, -19), Vector2(-3, -9)],
				[Vector2(-3, -9), Vector2(9, -9)], [Vector2(9, -9), Vector2(13, -21)], [rear, Vector2(-3, -9)]]:
			draw_line(seg[0], seg[1], INK, 3.0)
			draw_line(seg[0], seg[1], black, 1.6)
		# The engine: a block with the boxer cylinder sticking out sideways, finned and polished.
		draw_rect(Rect2(-4, -16, 13, 9), INK)
		draw_rect(Rect2(-3.3, -15.3, 11.6, 7.6), Color("6a6c74"))
		draw_circle(Vector2(3, -11.5), 5.2, INK)
		draw_circle(Vector2(3, -11.5), 4.5, Color("b8bcc6"))
		for y in [-14.5, -12.5, -10.5, -8.5]:
			draw_line(Vector2(-0.8, y), Vector2(6.8, y), Color("7e828c"), 0.6)
		draw_circle(Vector2(3, -11.5), 1.6, chrome)
		# The fuel tank: glossy black with white pinstripes and the blue-and-white roundel badge.
		var tank := PackedVector2Array([Vector2(-5, -20), Vector2(0, -26.5), Vector2(11, -27), Vector2(15.5, -22),
				Vector2(12, -18.5), Vector2(-4, -18.5)])
		var ring := tank.duplicate()
		ring.append(tank[0])
		draw_colored_polygon(tank, black)
		draw_polyline(ring, INK, 1.2)
		draw_line(Vector2(1, -25.2), Vector2(10.5, -25.6), gloss, 1.2)
		draw_line(Vector2(-3, -20.2), Vector2(13, -20.4), Color("f2f0ea"), 0.5)
		draw_line(Vector2(0.5, -24.2), Vector2(12.5, -24.4), Color("f2f0ea"), 0.5)
		var badge := Vector2(6.5, -22.3)
		draw_circle(badge, 2.4, INK)
		draw_circle(badge, 1.7, Color("f4f4f4"))
		for q in 4:
			if q % 2 == 0:
				draw_colored_polygon(PackedVector2Array([badge, badge + Vector2.from_angle(q * PI / 2.0) * 1.7,
						badge + Vector2.from_angle((q + 0.5) * PI / 2.0) * 1.7,
						badge + Vector2.from_angle((q + 1) * PI / 2.0) * 1.7]), Color("2f7fd8"))
		# The sprung leather saddle and the rear rack with a red tail lamp.
		draw_line(Vector2(-14, -20), Vector2(-14, -17), chrome, 1.0)   # springs
		draw_line(Vector2(-9, -20), Vector2(-9, -17), chrome, 1.0)
		draw_colored_polygon(PackedVector2Array([Vector2(-18, -22), Vector2(-15, -24.5), Vector2(-6, -24),
				Vector2(-2.5, -21.5), Vector2(-6, -20), Vector2(-17, -20)]), Color("6b3d22"))
		draw_polyline(PackedVector2Array([Vector2(-18, -22), Vector2(-15, -24.5), Vector2(-6, -24),
				Vector2(-2.5, -21.5), Vector2(-6, -20), Vector2(-17, -20), Vector2(-18, -22)]), INK, 1.0)
		draw_line(Vector2(-15, -23.6), Vector2(-7, -23.2), Color("94603a"), 0.8)
		draw_line(Vector2(-19, -18), Vector2(-29, -17), INK, 1.6)
		draw_circle(Vector2(-29.5, -17), 1.6, INK)
		draw_circle(Vector2(-29.5, -17), 1.0, Color("ff4a3a"))
		# The front fork, the round headlamp and the handlebars.
		draw_line(front, Vector2(14, -30), INK, 3.2)
		draw_line(front, Vector2(14, -30), chrome, 1.8)
		draw_circle(Vector2(18.5, -25), 3.8, INK)
		draw_circle(Vector2(18.5, -25), 3.1, chrome)
		draw_circle(Vector2(19.2, -25), 2.1, Color("fff4c0"))
		draw_line(Vector2(14, -30), Vector2(9, -33), INK, 2.4)
		draw_line(Vector2(14, -30), Vector2(9, -33), chrome, 1.2)
		draw_line(Vector2(9.5, -32.7), Vector2(7, -34), INK, 2.4)        # the grip

	## The sidecar, on the near side: a bullet-shaped black tub on its own little wheel, with a windscreen and
	## a big teddy bear riding in it.
	func _draw_sidecar() -> void:
		var ci := _sidecar
		var black := Color("1c1c22")
		var chrome := Color("d0d3da")
		var wheel := Vector2(3, -6.5)
		ci.draw_circle(wheel, 7.3, INK)
		ci.draw_circle(wheel, 6.5, Color("2a2a30"))
		ci.draw_arc(wheel, 4.6, 0.0, TAU, 16, chrome, 0.9)
		for i in 6:
			var a := _roll * 1.3 + TAU * i / 6.0
			ci.draw_line(wheel, wheel + Vector2.from_angle(a) * 4.4, Color("a9acb4"), 0.5)
		# What rides in it: a big teddy bear, sitting up with its head and shoulders over the rim. It bobs
		# along with the bumps of the road.
		var bob := sin(_roll * 0.9) * 0.8 + (rev + shake) * randf_range(-0.6, 0.6)
		var fur := Color("a8743f")
		var light := Color("d9a86a")
		var head := Vector2(6, -34 + bob)
		ci.draw_circle(Vector2(6, -24 + bob * 0.5), 8.6, INK)                    # the body
		ci.draw_circle(Vector2(6, -24 + bob * 0.5), 7.8, fur)
		for side in [-1.0, 1.0]:                                                  # ears
			var ear := head + Vector2(side * 5.4, -5.0)
			ci.draw_circle(ear, 3.1, INK)
			ci.draw_circle(ear, 2.4, fur)
			ci.draw_circle(ear, 1.3, light)
		ci.draw_circle(head, 7.2, INK)                                            # the head
		ci.draw_circle(head, 6.5, fur)
		ci.draw_circle(head + Vector2(-1.8, -2.4), 2.0, fur.lightened(0.12))     # a soft highlight
		ci.draw_circle(head + Vector2(2.2, 2.0), 3.1, INK)                        # snout, looking ahead
		ci.draw_circle(head + Vector2(2.2, 2.0), 2.5, light)
		ci.draw_circle(head + Vector2(3.4, 1.2), 1.1, INK)                        # nose
		ci.draw_line(head + Vector2(3.0, 2.2), head + Vector2(2.6, 3.6), INK, 0.6)
		ci.draw_arc(head + Vector2(2.0, 3.4), 1.0, 0.2, PI - 0.4, 6, INK, 0.6)   # a little smile
		for x in [-1.0, 3.6]:                                                     # button eyes with a shine
			ci.draw_circle(head + Vector2(x, -1.6), 1.1, INK)
			ci.draw_rect(Rect2(head + Vector2(x - 0.6, -2.3), Vector2(0.5, 0.5)), Color(1, 1, 1, 0.9))
		# A red bow tie under the chin.
		var tie := head + Vector2(0.5, 7.2)
		ci.draw_colored_polygon(PackedVector2Array([tie, tie + Vector2(-3.2, -1.8), tie + Vector2(-3.2, 1.8)]), Color("e8463a"))
		ci.draw_colored_polygon(PackedVector2Array([tie, tie + Vector2(3.2, -1.8), tie + Vector2(3.2, 1.8)]), Color("e8463a"))
		ci.draw_circle(tie, 1.0, Color("b8302a"))
		# The tub.
		var tub := PackedVector2Array([Vector2(-17, -10), Vector2(-17.5, -19), Vector2(-12, -22.5), Vector2(8, -23),
				Vector2(17, -20), Vector2(23, -15), Vector2(18.5, -9.5), Vector2(-12, -8)])
		var ring := tub.duplicate()
		ring.append(tub[0])
		ci.draw_colored_polygon(tub, black)
		ci.draw_polyline(ring, INK, 1.3)
		ci.draw_line(Vector2(-15, -20.2), Vector2(13, -20.6), Color("4a4a58"), 1.4)   # gloss
		ci.draw_line(Vector2(-16, -14), Vector2(21, -14), Color("f2f0ea"), 0.5)       # pinstripe
		ci.draw_line(Vector2(-12, -22.6), Vector2(8, -23.1), chrome, 1.0)             # the chrome rim of the seat
		ci.draw_circle(Vector2(20, -15), 1.2, chrome)                                 # nose cap
		for x in [0.0, 12.5]:                                                    # its paws over the rim
			ci.draw_circle(Vector2(x, -23 + bob * 0.3), 2.6, INK)
			ci.draw_circle(Vector2(x, -23 + bob * 0.3), 2.0, fur)
			ci.draw_circle(Vector2(x, -22.6 + bob * 0.3), 1.0, light)
		# A little windscreen over the front.
		var screen := PackedVector2Array([Vector2(7, -23), Vector2(10, -31), Vector2(13.5, -30.5), Vector2(13, -22)])
		ci.draw_colored_polygon(screen, Color(0.75, 0.9, 1.0, 0.45))
		var edge := screen.duplicate()
		edge.append(screen[0])
		ci.draw_polyline(edge, Color(INK, 0.8), 0.8)
		ci.draw_line(Vector2(10.5, -29.5), Vector2(11.5, -24), Color(1, 1, 1, 0.7), 0.6)


## Tyre tracks across someone the bike drove over: a dark tread band over the body for a few seconds.
class TyreTracks extends Node2D:
	const LIFE := 3.0
	var victim: Fighter
	var _t := 0.0

	func _ready() -> void:
		top_level = true
		z_index = 32
		_follow()

	func _process(delta: float) -> void:
		_t += delta
		if _t >= LIFE or victim == null or not is_instance_valid(victim) or victim.torso == null:
			queue_free()
			return
		modulate.a = clampf((LIFE - _t) / 0.6, 0.0, 1.0)
		_follow()

	func _follow() -> void:
		global_position = victim.torso.global_position.round()
		global_rotation = victim.torso.global_rotation
		scale = Vector2.ONE * victim._s

	func _draw() -> void:
		# A band across the body from shoulder to hip, with chevron tread marks.
		draw_set_transform(Vector2.ZERO, -0.45, Vector2.ONE)
		var band := Color(0.12, 0.1, 0.12, 0.8)
		draw_rect(Rect2(-12, -3, 24, 6), band)
		for i in 7:
			var x := -11.0 + i * 3.6
			draw_polyline(PackedVector2Array([Vector2(x, -2.2), Vector2(x + 1.6, 0), Vector2(x, 2.2)]),
					Color(0.36, 0.33, 0.36, 0.9), 0.9)
		draw_set_transform(Vector2.ZERO)
