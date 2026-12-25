class_name Weapon
extends RigidBody2D
## Base class for anything a fighter can pick up. On the ground it is a normal physics body
## that only collides with the level. While held it is frozen and follows the holder's front hand,
## with the handle at the origin and the weapon extending along local +Y (the same direction as the forearm).
## Any weapon can be thrown, and a thrown weapon hits the first fighter it touches.

signal hit_landed(strength: float, at: Vector2, color: Color)

const WEAPON_LAYER := 4
const HOLD_POSE := Vector3(0.6, 1.4, 25.0)   # upper arm, forearm, drive gain
const OUTLINE_INK := Color("1e1820")
const GOLD_DARK := Color("b8791a")
const GOLD_MID := Color("ffcf3d")
const GOLD_LIGHT := Color("fff6c8")
const GLINT_PART := 0.18   # the twinkle takes the first 18% of each glint cycle

@export var weapon_name := "Weapon"
@export var throw_damage := 8.0
@export var throw_knockback := 320.0
@export var throw_lift := 100.0
@export var throw_speed := 520.0
@export var throw_spin := 14.0
## False for level ammo (the rink's snowballs): it doesn't count toward the arena's limit on sky drops.
@export var counts_as_drop := true
## From a ComebackGift: painted gold, with a glow around it.
@export var golden := false
@export_group("Sounds and effects")
## Sound names from the Audio autoload.
@export var swing_sound := "whoosh"
@export var hit_sound := "punch_heavy"
@export var throw_hit_sound := "slap"
@export var land_sound := "clunk"
## The comic word that pops up on a hit ("" = a random one).
@export var hit_word := ""
## Where the striking end is, in local space (the swing trail follows it).
@export var tip := Vector2(0, 12)

var holder: Fighter = null

var _attack_t := -1.0
var _hit_this_attack: Array[Fighter] = []
var _props_hit: Array[Destructible] = []
var _thrower: Fighter = null
var _thrown_time := 0.0
var _exceptions: Array[PhysicsBody2D] = []
var _spared: Array[Node] = []      # the thrower's teammates' body parts: it flies through them the whole way
var _flight_velocity := Vector2.ZERO   # velocity before this step's collisions, for judging impacts
var _land_cooldown := 0.0
var _trail: SwingTrail
var _glint: Node2D
var _glint_t := 0.0
var _halo: Node2D
var _glint_at := Vector2.ZERO
var _shadow: Node2D
var _shape_layers := {}   # z -> {canvas, shapes}: see _add_poly


func _ready() -> void:
	collision_layer = WEAPON_LAYER
	collision_mask = Fighter.WORLD_LAYER
	contact_monitor = true
	max_contacts_reported = 4
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	var material := PhysicsMaterial.new()
	material.friction = 0.8
	material.bounce = 0.2
	physics_material_override = material
	add_to_group("weapons")
	body_entered.connect(_on_body_entered)
	_build()
	if golden:
		_halo = Node2D.new()
		_halo.z_index = -1
		_halo.position = tip * 0.6
		_halo.draw.connect(_paint_halo)
		add_child(_halo)
	_trail = SwingTrail.new()
	_trail.target = trail_point
	_trail.width = 5.0
	add_child(_trail)
	_glint = Node2D.new()
	_glint.z_index = 10
	_glint.draw.connect(_paint_glint)
	add_child(_glint)
	_glint_t = randf_range(0.0, 1.0)
	_shadow = Node2D.new()
	_shadow.top_level = true
	_shadow.z_index = -3
	_shadow.draw.connect(_paint_shadow)
	add_child(_shadow)


## Subclasses add collision shapes and visuals here.
func _build() -> void:
	pass


# --- Holding ----------------------------------------------------------------

func can_pick_up() -> bool:
	return holder == null and _thrown_time <= 0.0


## The point the swing trail follows, in global coordinates.
func trail_point() -> Vector2:
	return to_global(tip)


## Where a fighter has to be to grab it: the middle of the weapon.
func grab_point() -> Vector2:
	return to_global(Vector2(0, 8))


func pick_up(fighter: Fighter) -> void:
	holder = fighter
	_attack_t = -1.0
	freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0
	_on_picked_up()


func follow_hand(forearm: RigidBody2D) -> void:
	global_position = forearm.to_global(holder.hand_offset() if holder else Vector2(0, 4.5))
	global_rotation = forearm.global_rotation


## Let go of the weapon. With a thrower it becomes a projectile that can hit fighters.
func release(velocity: Vector2, spin: float, thrower: Fighter) -> void:
	holder = null
	_attack_t = -1.0
	for part in _spared:   # from the last throw
		if is_instance_valid(part):
			remove_collision_exception_with(part)
	_spared.clear()
	_unfreeze.call_deferred(velocity, spin)   # often called from a collision, when bodies can't change mode
	collision_layer = WEAPON_LAYER
	collision_mask = Fighter.WORLD_LAYER
	linear_velocity = velocity
	angular_velocity = spin
	if thrower:
		_thrower = thrower
		_thrown_time = 1.0
		collision_mask = Fighter.WORLD_LAYER | Fighter.FIGHTER_LAYER
		for part: RigidBody2D in thrower.parts.values():
			add_collision_exception_with(part)
			_exceptions.append(part)
		for node in get_tree().get_nodes_in_group("fighters"):
			if thrower.spares(node as Fighter):
				for part: RigidBody2D in (node as Fighter).parts.values():
					add_collision_exception_with(part)
					_spared.append(part)
	_on_released()


func _unfreeze(velocity: Vector2, spin: float) -> void:
	if holder:
		return   # caught again right away
	freeze = false
	linear_velocity = velocity
	angular_velocity = spin


func _on_picked_up() -> void:
	pass


## A swing hit a fighter (after the damage; not if it was blocked).
func _on_swing_hit(_other: Fighter) -> void:
	pass


## A thrown weapon hit a fighter (after the damage).
func _on_throw_hit(_other: Fighter) -> void:
	pass


## A thrown weapon was blocked by `_other`'s guard.
func _on_throw_blocked(_other: Fighter) -> void:
	pass


## A thrown weapon hit the level while still in flight.
func _on_throw_landed() -> void:
	pass


func _on_released() -> void:
	pass


# --- Attacking --------------------------------------------------------------

func is_attacking() -> bool:
	return _attack_t >= 0.0


func try_attack() -> void:
	if _attack_t >= 0.0:
		return
	_attack_t = 0.0
	_hit_this_attack.clear()
	_props_hit.clear()
	if holder:
		Audio.play_at(swing_sound, global_position, -6.0)
	_on_attack_start()


func update_attack(delta: float) -> void:
	if _attack_t < 0.0:
		return
	_attack_t += delta
	_attack_step()
	if holder and _attack_t >= attack_time():
		_attack_t = -1.0


## The holder's front-arm pose as (upper arm, forearm, drive gain), in the fighter's pose convention.
func arm_pose() -> Vector3:
	return HOLD_POSE


func attack_time() -> float:
	return 0.4


func _on_attack_start() -> void:
	pass


func _attack_step() -> void:
	pass


## Hit every fighter (except the holder) and smashable prop touching a circle, at most once per attack.
## (A direct physics query: Area2Ds on a held, frozen weapon don't report overlaps reliably.)
func _hit_circle(center: Vector2, radius: float, damage: float, knockback: float, lift: float) -> void:
	var circle := CircleShape2D.new()
	circle.radius = radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, center)
	query.collision_mask = Fighter.FIGHTER_LAYER | Destructible.PROP_LAYER
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 16):
		var hurtbox := hit.collider as Destructible.Hurtbox
		if hurtbox:
			var prop := hurtbox.prop
			if holder and not prop in _props_hit:
				_props_hit.append(prop)
				prop.damage(damage, Vector2(holder.aim_dir().x, -0.3), holder)
			continue
		_try_hit(hit.collider, damage, knockback, lift)


func _try_hit(body: Node, damage: float, knockback: float, lift: float) -> void:
	if holder == null or not body.has_meta("fighter"):
		return
	var other: Fighter = body.get_meta("fighter")
	if other == holder or not other.alive or other in _hit_this_attack or holder.spares(other) or other.dodges(holder):
		return
	_hit_this_attack.append(other)
	var dir := Vector2(holder.aim_dir().x, minf(holder.aim_dir().y, 0.0)).normalized()
	if other.take_hit(damage, dir * knockback + Vector2(0, -lift), body, true, holder):
		return   # blocked
	other.daze(1.0)
	var at := (body as Node2D).global_position
	hit_landed.emit(damage / 5.0, at, holder.stats.vfx_color)
	Audio.play_at(hit_sound, at)
	Vfx.comic_word(get_parent(), at, hit_word, holder.stats.vfx_color, true)
	_on_swing_hit(other)


# --- Thrown -----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_flight_velocity = linear_velocity
	_land_cooldown -= delta
	if _trail:
		_trail.color = holder.stats.vfx_color if holder else (_thrower.stats.vfx_color if _thrower else Color.WHITE)
		_trail.emitting = (holder != null and is_attacking()) or _thrown_time > 0.0
	if _thrown_time > 0.0:
		_thrown_time -= delta
		# Stop ignoring the thrower once it is clear of them, so a boomerang can still hit.
		if _thrown_time < 0.85 and not _exceptions.is_empty():
			for body in _exceptions:
				if is_instance_valid(body):
					remove_collision_exception_with(body)
			_exceptions.clear()
		if _thrown_time <= 0.0 or (_thrown_time < 0.9 and linear_velocity.length() < 90.0):
			_end_throw()


func _end_throw() -> void:
	_thrown_time = 0.0
	_thrower = null
	collision_mask = Fighter.WORLD_LAYER


func _on_body_entered(body: Node) -> void:
	if not body.has_meta("fighter"):
		# Clattering onto the ground or a wall, or smashing into a prop.
		var speed := _flight_velocity.length()
		if _thrown_time > 0.0 and body is Destructible and speed > 200.0:
			(body as Destructible).damage(throw_damage * Destructible.THROW_DAMAGE, _flight_velocity, _thrower)
		if _thrown_time > 0.0:
			_on_throw_landed()
		if speed > 140.0 and _land_cooldown <= 0.0:
			_land_cooldown = 0.15
			Audio.play_at(land_sound, global_position, linear_to_db(clampf(speed / 600.0, 0.15, 1.0)) - 2.0)
			if speed > 300.0:
				Vfx.dust(get_parent(), global_position, 3, 0.5)
		return
	if _thrown_time <= 0.0:
		return
	var other: Fighter = body.get_meta("fighter")
	# The collision has already slowed us down by the time this fires, so judge the impact on the flight speed.
	var impact := _flight_velocity if _flight_velocity.length() > linear_velocity.length() else linear_velocity
	if not other.alive or impact.length() < 120.0:
		return
	var dir := impact.normalized()
	if other.take_hit(throw_damage, Vector2(dir.x, 0).normalized() * throw_knockback + Vector2(0, -throw_lift), body,
			true, _thrower):
		_on_throw_blocked(other)
		linear_velocity = Vector2(-dir.x * 120.0, -180.0)   # swatted away
		_end_throw()
		return
	_on_throw_hit(other)
	var col: Color = _thrower.stats.vfx_color if _thrower else Color.WHITE
	hit_landed.emit(throw_damage / 4.0, global_position, col)
	Audio.play_at(throw_hit_sound, global_position)
	Vfx.comic_word(get_parent(), global_position, hit_word, col, true)
	other.daze(0.8)
	linear_velocity = Vector2(-dir.x * 80.0, -150.0)
	_end_throw()


# --- Glint ------------------------------------------------------------------

## Weapons lying around twinkle now and then, so players notice them.
func _process(delta: float) -> void:
	_update_shadow()
	if _halo:
		_halo.modulate.a = 0.75 + 0.25 * sin(Time.get_ticks_msec() / 160.0)
	if _glint == null:
		return
	var lying := holder == null and _thrown_time <= 0.0
	_glint.visible = lying
	if not lying:
		return
	var was_twinkling := _glint_t < GLINT_PART
	_glint_t += delta / 1.6
	if _glint_t >= 1.0:
		_glint_t = 0.0
		_glint_at = tip * randf_range(0.3, 1.0) + Vector2(randf_range(-2, 2), 0)
	if was_twinkling or _glint_t < GLINT_PART:   # between twinkles there's nothing to redraw
		_glint.queue_redraw()


## A small contact shadow on the floor below while it isn't held, so a falling weapon shows where it'll land.
func _update_shadow() -> void:
	if _shadow == null:
		return
	_shadow.visible = holder == null and is_inside_tree()
	if not _shadow.visible:
		return
	var query := PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0, 400),
			Fighter.WORLD_LAYER, [get_rid()])
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	_shadow.visible = not hit.is_empty()
	if _shadow.visible:
		_shadow.global_position = (hit.position as Vector2).round()
		var height: float = hit.position.y - global_position.y
		_shadow.scale = Vector2.ONE * clampf(1.0 - height / 300.0, 0.35, 1.0)
		_shadow.modulate.a = clampf(1.0 - height / 260.0, 0.25, 1.0)


func _paint_shadow() -> void:
	_shadow.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.3))
	var col := Color(0.12, 0.06, 0.16)
	_shadow.draw_circle(Vector2.ZERO, 10.0, Color(col, 0.14))
	_shadow.draw_circle(Vector2.ZERO, 6.0, Color(col, 0.22))
	_shadow.draw_set_transform(Vector2.ZERO)


func _paint_glint() -> void:
	var k := _glint_t / GLINT_PART
	if k >= 1.0:
		return
	var s := sin(k * PI) * 5.0
	_glint.draw_set_transform(_glint_at, -rotation, Vector2.ONE)   # keep the twinkle upright
	_glint.draw_line(Vector2(-s, 0), Vector2(s, 0), Color(1, 1, 0.85), 1.0)
	_glint.draw_line(Vector2(0, -s), Vector2(0, s), Color(1, 1, 0.85), 1.0)
	_glint.draw_rect(Rect2(-1, -1, 2, 2), Color.WHITE)


func _paint_halo() -> void:
	for i in 4:
		_halo.draw_circle(Vector2.ZERO, 16.0 - i * 3.0, Color(GOLD_MID, 0.13))


# --- Helpers for subclasses -------------------------------------------------

## Used up: it falls to pieces, in the holder's hand or wherever it is. Call it deferred from an attack or a collision.
func shatter() -> void:
	if is_queued_for_deletion() or has_meta("retired"):
		return
	if is_instance_valid(holder) and holder.weapon == self:
		holder.weapon = null
	holder = null
	remove_from_group("weapons")
	var at := trail_point()
	Vfx.sparks(get_parent(), at, GOLD_MID, 16, 200.0)
	Vfx.smoke(get_parent(), at, 4)
	Vfx.comic_word(get_parent(), at + Vector2(0, -14), "KRAK!", GOLD_MID)
	Audio.play_at("clatter", at)
	Audio.play_at("ting", at, -4.0)
	Replay.retire(self)


## `col` in shades of gold, as light or dark as it was.
static func gilded(col: Color) -> Color:
	var light := col.get_luminance()
	return GOLD_DARK.lerp(GOLD_MID, light * 2.0) if light < 0.5 else GOLD_MID.lerp(GOLD_LIGHT, light * 2.0 - 1.0)



func _add_shape(shape: Shape2D, at: Vector2) -> void:
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.position = at
	add_child(collision)


## A flat shape with a 1 px ink outline. All of a weapon's shapes at one z are drawn together, baked into
## one mesh (BakedArt): a Polygon2D and a Line2D per shape cost two draw calls each, dozens per weapon.
func _add_poly(points: PackedVector2Array, col: Color, z := 0, outlined := true) -> void:
	var layer: Dictionary = _shape_layers.get(z, {})
	if layer.is_empty():
		var canvas := Node2D.new()
		canvas.z_index = z
		add_child(canvas)
		layer = {"canvas": canvas, "shapes": []}
		_shape_layers[z] = layer
		BakedArt.connect_painter(canvas, _paint_shapes, [layer.shapes])
	layer.shapes.append([points, gilded(col) if golden else col, outlined])
	(layer.canvas as Node2D).queue_redraw()


func _paint_shapes(ci, shapes: Array) -> void:
	for shape: Array in shapes:
		var points: PackedVector2Array = shape[0]
		ci.draw_colored_polygon(points, shape[1])
		if shape[2]:
			var closed := points.duplicate()
			closed.append(points[0])
			ci.draw_polyline(closed, OUTLINE_INK, 1.0)   # the same strip as a closed 1 px Line2D


static func rect_points(from: Vector2, to: Vector2) -> PackedVector2Array:
	return PackedVector2Array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)])


static func circle_points(center: Vector2, radius: float, count := 12) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in count:
		points.append(center + Vector2.from_angle(TAU * i / count) * radius)
	return points
