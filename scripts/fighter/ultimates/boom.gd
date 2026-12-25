class_name BoomUltimate
extends Ultimate
## Kai: BOOM! He dives into a crate of explosives with a lit fuse on top. While the fuse burns he can make the
## crate hop around (stick left/right, or jump for a big hop) to chase people. Everyone else can punch or kick
## the crate to shove it away (or off the stage, with Kai inside). When the fuse is gone Kai bursts out of
## the top, and a moment later the crate explodes: everyone near it is launched.
## Counterplay: the fuse is a clear timer. Run, get onto another platform, or kick the crate away.

const FUSE_TIME := 3.0
const HOP := Vector2(170, -220)      # a sideways hop
const BIG_HOP := Vector2(60, -380)   # the jump button
const HOP_COOLDOWN := 0.45
const JUMP_OUT := 520.0              # Kai's leap out of the crate
const BLAST_DELAY := 0.18            # crate pops this long after Kai is out
const BLAST_RADIUS := 110.0
const BLAST_DAMAGE := 25.0
const BLAST_EDGE := 0.4              # damage and knockback at the edge of the blast, as a fraction
const BLAST_KNOCKBACK := 820.0
const BLAST_LIFT := 320.0
const SAFE_AFTER := 0.3              # Kai stays invulnerable this long after the blast

enum Step { FUSE, OUT, DONE }

var _step := Step.FUSE
var _step_t := 0.0
var _crate: BoomCrate
var _hop_cooldown := 0.0
var _tick_t := 0.0
var _layers := {}                    # part -> [collision_layer, collision_mask], while Kai is in the box


func _init() -> void:
	title = "BOOM!"
	wind_down = 0.6
	invulnerable_while_active = true


func _on_begin() -> void:
	_step = Step.FUSE
	_step_t = 0.0
	_hop_cooldown = 0.3
	_tick_t = 0.0
	_crate = BoomCrate.new()
	_crate.color = fighter.stats.vfx_color
	_crate.owner_fighter = fighter
	arena().add_child(_crate)
	_crate.global_position = fighter._feet() + Vector2(0, -BoomCrate.SIZE / 2.0 - 1.0)
	# Kai is inside: hidden, and his body no longer touches anything (the crate does that for him).
	fighter.visible = false
	_layers.clear()
	for part: RigidBody2D in fighter.parts.values():
		_layers[part] = [part.collision_layer, part.collision_mask]
		part.collision_layer = 0
		part.collision_mask = 0
		_crate.add_collision_exception_with(part)
	Vfx.smoke(arena(), _crate.global_position, 10)
	Vfx.dust(arena(), fighter._feet(), 8, 1.2)
	Vfx.comic_word(arena(), _crate.global_position + Vector2(0, -30), "TSSSS...", Color("ffcf4a"), true)
	Audio.play_at("clunk", _crate.global_position, 0.0, 0.8)
	Audio.play_at("fuse", _crate.global_position, -2.0, 1.0, 0.0)


func _active(delta: float, move: float, _vertical: float) -> bool:
	_step_t += delta
	match _step:
		Step.FUSE:
			if not is_instance_valid(_crate):
				return true
			_crate.fuse = 1.0 - _step_t / FUSE_TIME
			_follow_crate(delta)
			_hop(delta, move)
			_tick(delta)
			if _step_t >= FUSE_TIME:
				_jump_out()
		Step.OUT:
			if _step_t >= BLAST_DELAY:
				_explode()
				_step = Step.DONE
				_step_t = 0.0
		Step.DONE:
			return _step_t >= SAFE_AFTER
	return false


## Kai's (invisible) body rides along inside the crate.
func _follow_crate(delta: float) -> void:
	fighter.set_velocity((_crate.global_position - torso_pos()) / maxf(delta, 0.001))
	if absf(_crate.linear_velocity.x) > 20.0:
		fighter.facing = 1 if _crate.linear_velocity.x > 0.0 else -1


func _hop(delta: float, move: float) -> void:
	_hop_cooldown -= delta
	if _hop_cooldown > 0.0 or not _crate.on_ground():
		return
	var big := Input.is_action_just_pressed(fighter._act("jump"))
	if not big and absf(move) < 0.4:
		return
	var dir := signf(move) if absf(move) >= 0.4 else 0.0
	var v := Vector2(BIG_HOP.x * dir, BIG_HOP.y) if big else Vector2(HOP.x * dir, HOP.y)
	_crate.linear_velocity = v
	_hop_cooldown = HOP_COOLDOWN
	_crate.squash = 1.0
	Vfx.dust(arena(), _crate.global_position + Vector2(0, BoomCrate.SIZE / 2.0), 4, 0.8)
	Audio.play_at("clunk", _crate.global_position, -6.0, 1.3)


## The fuse ticks faster and faster as it burns down.
func _tick(delta: float) -> void:
	_tick_t -= delta
	if _tick_t > 0.0:
		return
	var k := clampf(_step_t / FUSE_TIME, 0.0, 1.0)
	_tick_t = lerpf(0.45, 0.07, k * k)
	Audio.play_at("fuse_tick", _crate.global_position, -4.0, 1.0 + 0.4 * k, 0.0)


func _jump_out() -> void:
	_step = Step.OUT
	_step_t = 0.0
	_crate.fuse = 0.0
	_crate.armed = true
	_restore_body()
	var top := _crate.global_position + Vector2(0, -BoomCrate.SIZE / 2.0 - fighter._ride_height)
	for part: RigidBody2D in fighter.parts.values():
		part.global_position += top - torso_pos()
	fighter.launch_up(JUMP_OUT)
	fighter._set_face("shout", 0.6)
	Vfx.sparks(arena(), top, Color("c8935a"), 10, 220.0, Vector2.UP)   # the lid splinters
	Vfx.comic_word(arena(), top + Vector2(0, -20), "BYE!", fighter.stats.vfx_color, false)
	Audio.play_at("jump", top, 0.0, 1.1)
	Audio.voice(fighter.fighter_id(), top, false, -2.0)


func _explode() -> void:
	if not is_instance_valid(_crate):
		return
	var at := _crate.global_position
	Replay.retire(_crate)
	_crate = null
	for e in enemies():
		var d := e.torso.global_position - at
		var dist := d.length()
		if dist > BLAST_RADIUS + 8.0 * e._s:
			continue
		var k := lerpf(1.0, BLAST_EDGE, clampf(dist / BLAST_RADIUS, 0.0, 1.0))
		var away := d.normalized() if dist > 1.0 else Vector2(1.0 if randf() < 0.5 else -1.0, -1.0).normalized()
		hit(e, BLAST_DAMAGE * k, away * BLAST_KNOCKBACK * k + Vector2(0, -BLAST_LIFT * k), 2.0)
		e.scorch(1.4)
	var level: Level = arena().get("level")
	if level:
		level.blast(at, BLAST_RADIUS, 200.0, fighter)   # every crate and fence nearby goes too
	fighter.hit_landed.emit(6.0, at, Color("ff9a3c"))
	Vfx.burst(arena(), at, Color("ff9a3c"), 4.0)
	Vfx.shockwave(arena(), at, 4.0)
	Vfx.shockwave(arena(), at, 2.2)
	Vfx.smoke(arena(), at, 22, Color("5a5058"))
	Vfx.sparks(arena(), at, Color("ffd34a"), 26, 380.0)
	Vfx.sparks(arena(), at, Color("c8935a"), 16, 300.0, Vector2.UP)   # flying planks
	Vfx.dust(arena(), at + Vector2(0, BoomCrate.SIZE / 2.0), 16, 2.6)
	Vfx.comic_word(arena(), at + Vector2(0, -24), "KA-BOOM!", Color("ff9a3c"), true)
	Audio.play_at("kaboom", at)


func _wind_down_step(_delta: float) -> void:
	fighter._set_face("dizzy", 0.1)


func _on_wind_down() -> void:
	fighter.scorch(1.4)   # a sooty, smoking Kai


func pose_overrides() -> Dictionary:
	if phase == Phase.ACTIVE and _step != Step.FUSE:
		# Bursting out: arms flung up, legs kicked wide.
		return {"UpperArmL": [2.8, 35.0], "LowerArmL": [0.2, 35.0], "UpperArmR": [-2.8, 35.0], "LowerArmR": [-0.2, 35.0],
				"UpperLegL": [0.6, 30.0], "UpperLegR": [-0.6, 30.0]}
	return {}


func _restore_body() -> void:
	fighter.visible = true
	for part: RigidBody2D in _layers:
		if is_instance_valid(part):
			part.collision_layer = _layers[part][0]
			part.collision_mask = _layers[part][1]
	_layers.clear()


func _on_end() -> void:
	_restore_body()
	if is_instance_valid(_crate):
		# Knocked out mid-fuse (a ring-out in the box): the crate fizzles out in a puff.
		if _crate.is_inside_tree() and not fighter.is_queued_for_deletion():
			Vfx.smoke(_crate.get_parent(), _crate.global_position, 6)
		_crate.queue_free()
	_crate = null


## The crate: a wooden box of explosives with "TNT" on it and a burning fuse on top. A physics body that
## bumps into fighters and the level, and that punches and kicks shove around.
class BoomCrate extends RigidBody2D:
	const SIZE := 26.0
	const SHOVE := 300.0

	var color := Color.WHITE
	var owner_fighter: Fighter
	var fuse := 1.0       # 1 = a fresh fuse, 0 = burnt down
	var armed := false    # Kai is out: about to blow
	var squash := 0.0
	var _spark_t := 0.0

	func _ready() -> void:
		collision_layer = Fighter.FIGHTER_LAYER
		collision_mask = Fighter.WORLD_LAYER | Fighter.FIGHTER_LAYER
		mass = 3.0
		lock_rotation = true   # stays upright (the TNT readable); it only leans while moving
		continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
		var material := PhysicsMaterial.new()
		material.friction = 0.9
		material.bounce = 0.1
		physics_material_override = material
		var shape := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = Vector2(SIZE, SIZE)
		shape.shape = box
		add_child(shape)
		z_index = 2

	## Standing on something (the level or a fighter), so it can hop.
	func on_ground() -> bool:
		var from := global_position
		var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, SIZE / 2.0 + 4.0),
				Fighter.WORLD_LAYER | Fighter.FIGHTER_LAYER, [get_rid()])
		return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()

	## A fighter's punch or kick landed on the crate: shove it along the aim.
	func struck(by: Fighter, dir: Vector2, move: Dictionary) -> void:
		if by == owner_fighter:
			return
		var power := SHOVE * float(move.get("knockback", 0.4)) / 0.4 * by.stats.punch_knockback / 340.0
		linear_velocity += (dir + Vector2(0, -0.6)).normalized() * power
		squash = 0.8
		Vfx.dust(get_parent(), global_position, 4, 0.8)
		Vfx.comic_word(get_parent(), global_position + Vector2(0, -18), "THUNK!", Color("c8935a"), false)
		Audio.play_at("clunk", global_position, -2.0, 0.9)

	func _process(delta: float) -> void:
		squash = move_toward(squash, 0.0, delta * 5.0)
		_spark_t -= delta
		if _spark_t <= 0.0 and fuse > 0.0 and not armed:
			_spark_t = 0.05
			Vfx.sparks(get_parent(), to_global(_fuse_tip()), Color("ffd34a"), 1, 90.0, Vector2.UP)
		queue_redraw()

	## Where the fuse burns, in local space: it shortens from a long curl down to the lid.
	func _fuse_tip() -> Vector2:
		return _fuse_point(fuse)

	func _fuse_point(k: float) -> Vector2:
		var a := k * 2.2
		return Vector2(3.0 + sin(a) * 6.0 * k, -SIZE / 2.0 - 2.0 - 16.0 * k)

	func _draw() -> void:
		var ink := Color("1e1820")
		var wood := Color("b5793f")
		var k := 1.0 - fuse
		# Shakes harder as the fuse runs out; flashes red at the end.
		var shake := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * (k * k * 2.0 if not armed else 2.5)
		var flash := (fuse < 0.2 or armed) and fmod(Time.get_ticks_msec() / 90.0, 2.0) < 1.0
		var sq := 1.0 - 0.15 * squash
		var lean := clampf(linear_velocity.x / 900.0, -0.25, 0.25)
		draw_set_transform(shake, lean, Vector2(1.0 / sq, sq))
		var h := SIZE / 2.0
		var box := Rect2(-h, -h, SIZE, SIZE)
		draw_rect(box.grow(1.5), ink)
		draw_rect(box, wood if not flash else Color("ff5a4a"))
		for y in [-h + 8.5, -h + 17.5]:                              # planks
			draw_line(Vector2(-h, y), Vector2(h, y), wood.darkened(0.35), 1.0)
		draw_rect(Rect2(-h, -h, SIZE, 2.5), wood.lightened(0.2))
		draw_rect(Rect2(-h, -h, 3.0, SIZE), wood.darkened(0.2))     # corner posts
		draw_rect(Rect2(h - 3.0, -h, 3.0, SIZE), wood.darkened(0.2))
		var font := SuburbArt.heading_font()
		draw_string_outline(font, Vector2(-h, 4), "TNT", HORIZONTAL_ALIGNMENT_CENTER, SIZE, 9, 3, ink)
		draw_string(font, Vector2(-h, 4), "TNT", HORIZONTAL_ALIGNMENT_CENTER, SIZE, 9, Color("e8463a"))
		if not armed:
			# Kai peeking out through a gap in the planks.
			draw_rect(Rect2(-6, -h + 3.5, 12, 3.5), ink)
			var look := 1.5 if is_instance_valid(owner_fighter) and owner_fighter.facing > 0 else -1.5
			for x in [-3.0, 2.0]:
				draw_rect(Rect2(x + look - 0.5, -h + 4.2, 2, 2), Color.WHITE)
			# The fuse: a curl of cord from the lid up to the burning tip.
			var points := PackedVector2Array()
			for i in 9:
				points.append(_fuse_point(fuse * i / 8.0))
			if fuse > 0.0:
				draw_polyline(points, ink, 2.6)
				draw_polyline(points, Color("6a5a48"), 1.4)
				var tip := _fuse_tip()
				var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 40.0)
				draw_circle(tip, 3.0 + pulse, Color(1.0, 0.55, 0.1, 0.5))
				draw_circle(tip, 1.6, Color("fff2a8"))
		draw_set_transform(Vector2.ZERO)
