class_name Fighter
extends Node2D
## Active-ragdoll fighter. Every body part is a RigidBody2D held together by PinJoint2Ds.
## Limbs are driven toward a target pose by steering their angular velocity, scaled by
## `stiffness`. With stiffness 1 the fighter stands and fights, and with 0 it is a limp ragdoll.
## A spring under the torso holds the body at standing height so the legs only animate.

signal died(fighter: Fighter)
signal health_changed(fighter: Fighter)
signal hit_landed(strength: float, at: Vector2, color: Color)

const WORLD_LAYER := 1
const FIGHTER_LAYER := 2

const RIDE_HEIGHT := 27.0      # torso centre -> ground while standing, at body_scale 1
const GROUND_SNAP := 8.0       # extra ray length that still counts as grounded
const SPRING_K := 600.0
const SPRING_C := 45.0

# Unarmed moves. Phases are seconds since the button press: wind up, snap the limb out and hold it,
# then recover. A hit counts while the limb is out (`reach` = joint-to-tip distance that counts as extended).
const MOVES := {
	"punch": {"windup": 0.05, "hold_end": 0.17, "total": 0.26, "cooldown": 0.04, "reach": 13.0,
			"damage": 1.0, "knockback": 0.35, "lift": 20.0, "snap": 350.0},
	"kick": {"windup": 0.10, "hold_end": 0.26, "total": 0.40, "cooldown": 0.10, "reach": 16.0,
			"damage": 1.3, "knockback": 0.55, "lift": 30.0, "snap": 300.0},
}
# Every third hit of a quick combo is a big ragdoll launcher, and the other hits only make the target flinch.
const COMBO_WINDOW := 0.7
const COMBO_FINISHER := 3
const FLINCH_STIFFNESS := 0.45
# Fists only knock people down. Big launches are reserved for weapons.
const FINISHER_KNOCKBACK := 0.6
const FINISHER_LIFT := 90.0

const PICKUP_RANGE := 30.0
const PERSONAL_SPACE := 22.0   # stop walking into someone this close (about one arm's length)

const OUTLINE := Color("1e1820")
const BACK_SHADE := Color(0.72, 0.72, 0.8)   # limbs on the far side are a little darker
const FLASH_TIME := 0.07
const SPRITE_DENSITY := 2.0     # sprite texels per game unit (see tools/art/gen_fighter_sprites.py)
const SPRITE_FILES := {"Torso": "torso", "Head": "head_normal", "UpperArm": "upper_arm",
		"LowerArm": "lower_arm", "UpperLeg": "upper_leg", "LowerLeg": "lower_leg"}
const SPRITE_SHADER := preload("res://scripts/fighter/fighter_sprite.gdshader")
const STREAK_INTERVAL := 0.03
const STING_TIME := 1.0         # how long a fighter clutches the spot a towel snapped
const STING_STUN := 0.65        # how long a towel snap takes away control
const STING_HOP := 240.0        # upward speed of the yelp after a snap on the butt
const STING_STIFFNESS := 0.45   # the body stays half-tense during the snap, so the reaction reads
const WELT_TIME := 3.0          # how long the red welt on the bum stays visible

@export var player_index := 0
@export var stats: FighterStats
@export var color := Color(0.85, 0.3, 0.3)
@export var facing := 1

var hp := 100.0
var alive := true
var stiffness := 1.0
var stun_time := 0.0
var _stun_floor := 0.0         # stiffness held during a stun: 0 = full ragdoll, >0 = flinch
var grounded := false

var torso: RigidBody2D
var parts := {}

var _ground_dist := -1.0
var _coyote := 0.0
var _jump_lock := 0.0
var _jumps_used := 0
var _walk_phase := 0.0
var weapon: Weapon = null

var _move_name := ""            # "" = not attacking, else a key of MOVES
var _attack_elapsed := -1.0
var _attack_cooldown := 0.0
var _attack_limb := "ArmL"      # ArmL / ArmR / LegR
var _last_punch_arm := "L"
var _aim_angle := 0.0
var _hit_this_attack: Array[Fighter] = []
var _combo_count := 0
var _combo_timer := 0.0
var _hitboxes := {}             # limb name -> Area2D at the fist / foot
var _rids: Array[RID] = []
var _total_mass := 0.0
var _gravity := 980.0
var _visuals: Array[Node2D] = []   # one art node per body part; flipped to face the right way
var _drawn_facing := 0
var _flash := 0.0                 # > 0: the body is drawn white (just got hit)
var _was_grounded := false
var _fall_speed := 0.0
var _streak_timer := 0.0
var _marker: Node2D
var _shadow: Node2D
var _sting_time := 0.0            # > 0: clutching the butt or groin after a towel snap
var _sting_front := false         # true = groin, false = butt
var _welt_time := 0.0
var _trails := {}                 # limb name (ArmL / ArmR / LegR) -> SwingTrail
var _face := ""                   # what the head is showing: "", "blink", "hurt", "shout"
var _face_time := 0.0
var _blink_timer := 2.0
var _dizzy_time := 0.0            # > 0: stars circle the head after a knockdown
var _dizzy: Node2D
var _step_index := 0
var _skid_timer := 0.0
var _voice_cooldown := 0.0
var _s := 1.0                     # stats.body_scale: every body measurement is multiplied by it
var _hs := 1.0                    # stats.head_scale
var _ride_height := RIDE_HEIGHT
var _sprite_material: ShaderMaterial   # shared by this fighter's sprites, when stats.sprite_dir is set
var _sprite_faces := {}                 # face name ("normal", "blink", "hurt", ...) -> head texture


func _ready() -> void:
	if stats == null:
		stats = FighterStats.new()
	hp = stats.max_hp
	_s = stats.body_scale
	_hs = stats.head_scale
	_ride_height = RIDE_HEIGHT * _s
	add_to_group("fighters")
	_gravity = ProjectSettings.get_setting("physics/2d/default_gravity", 980.0)
	_build_body()


# --- Body construction -------------------------------------------------------

func _build_body() -> void:
	var s := _s
	torso = _add_part("Torso", _capsule(5.0 * s, 18.0 * s), 3.0, Vector2(0, 0), _paint_torso, 0)
	# The head sits on the neck joint; a kid's head is bigger for their body (head_scale > body_scale).
	var head := _add_part("Head", _circle(6.0 * _hs), 0.8, Vector2(0, -9.0 * s - 6.0 * _hs), _paint_head, 0,
			false, _hs)
	_join(torso, head, Vector2(0, -9) * s)

	for side: String in ["L", "R"]:
		var back := side == "L"
		var arm_z := -2 if back else 2
		var leg_z := -1 if back else 1

		var upper_arm := _add_part("UpperArm" + side, _capsule(2.0 * s, 10.0 * s), 0.35, Vector2(0, -2.5) * s,
				_paint_sleeve, arm_z, back)
		var lower_arm := _add_part("LowerArm" + side, _capsule(2.0 * s, 10.0 * s), 0.3, Vector2(0, 6.5) * s,
				_paint_forearm, arm_z, back)
		_join(torso, upper_arm, Vector2(0, -7) * s)
		_join(upper_arm, lower_arm, Vector2(0, 2) * s)

		var upper_leg := _add_part("UpperLeg" + side, _capsule(2.5 * s, 11.0 * s), 0.6, Vector2(0, 13) * s,
				_paint_thigh, leg_z, back)
		var lower_leg := _add_part("LowerLeg" + side, _capsule(2.5 * s, 11.0 * s), 0.5, Vector2(0, 23) * s,
				_paint_shin, leg_z, back)
		_join(torso, upper_leg, Vector2(0, 8) * s)
		_join(upper_leg, lower_leg, Vector2(0, 18) * s)

		_hitboxes["Arm" + side] = _add_hitbox(lower_arm, Vector2(0, 4) * s)
		_hitboxes["Leg" + side] = _add_hitbox(lower_leg, Vector2(0, 4.5) * s)

	# A fighter's own limbs never collide with each other.
	var bodies: Array = parts.values()
	for i in bodies.size():
		for j in range(i + 1, bodies.size()):
			bodies[i].add_collision_exception_with(bodies[j])

	_shadow = Node2D.new()
	_shadow.top_level = true
	_shadow.z_index = -3
	_shadow.draw.connect(_paint_shadow)
	add_child(_shadow)
	_marker = Node2D.new()
	_marker.top_level = true
	_marker.z_index = 40
	_marker.draw.connect(_paint_marker)
	add_child(_marker)
	_dizzy = Node2D.new()
	_dizzy.top_level = true
	_dizzy.z_index = 30
	_dizzy.visible = false
	_dizzy.draw.connect(_paint_dizzy)
	add_child(_dizzy)
	for limb: String in ["ArmL", "ArmR", "LegR"]:
		var trail := SwingTrail.new()
		var lower: RigidBody2D = parts["Lower" + limb]
		trail.target = func() -> Vector2: return lower.to_global(Vector2(0, 4) * _s)
		trail.color = stats.vfx_color
		trail.width = 5.0 if limb == "LegR" else 4.0
		add_child(trail)
		_trails[limb] = trail


func _add_hitbox(limb: RigidBody2D, at: Vector2) -> Area2D:
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = FIGHTER_LAYER
	area.monitorable = false
	var shape := CollisionShape2D.new()
	shape.shape = _circle(4.0 * _s)
	shape.position = at
	area.add_child(shape)
	limb.add_child(area)
	return area


## The art is drawn at body scale 1 and scaled with `art_scale` (default: the body scale) to fit the shape.
func _add_part(part_name: String, shape: Shape2D, mass: float, pos: Vector2, painter: Callable, z: int,
		back := false, art_scale := -1.0) -> RigidBody2D:
	var body := RigidBody2D.new()
	body.name = part_name
	body.mass = mass
	body.position = pos
	body.collision_layer = FIGHTER_LAYER
	body.collision_mask = WORLD_LAYER | FIGHTER_LAYER
	body.can_sleep = false
	body.continuous_cd = RigidBody2D.CCD_MODE_CAST_RAY
	body.z_index = z
	var material := PhysicsMaterial.new()
	material.friction = 0.5
	material.bounce = 0.0
	body.physics_material_override = material
	body.set_meta("fighter", self)

	var collision := CollisionShape2D.new()
	collision.shape = shape
	body.add_child(collision)

	var visual := Node2D.new()
	visual.name = "Art"
	var k := _s if art_scale < 0.0 else art_scale
	visual.set_meta("art_scale", k)
	visual.set_meta("art_shape", _unscaled(shape, k))
	visual.scale = Vector2.ONE * k
	visual.draw.connect(painter.bind(visual))
	if back:
		visual.modulate = BACK_SHADE
	_attach_sprite(visual, part_name)
	body.add_child(visual)
	_visuals.append(visual)

	add_child(body)
	parts[part_name] = body
	_total_mass += mass
	_rids.append(body.get_rid())
	return body


## With pixel-art sprites (stats.sprite_dir), each part's Art node gets a Sprite2D under its own drawing,
## centred on the body's origin. The painters then only update it (face, flash) and draw overlays.
func _attach_sprite(visual: Node2D, part_name: String) -> void:
	if stats.sprite_dir == "":
		return
	var file: String = SPRITE_FILES.get(part_name.trim_suffix("L").trim_suffix("R"), "")
	var path := stats.sprite_dir.path_join(file + ".png")
	if file == "" or not ResourceLoader.exists(path):
		return
	if _sprite_material == null:
		_sprite_material = ShaderMaterial.new()
		_sprite_material.shader = SPRITE_SHADER
	var sprite := Sprite2D.new()
	sprite.texture = load(path)
	sprite.scale = Vector2.ONE / SPRITE_DENSITY
	sprite.show_behind_parent = true
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # the shader keeps the texels crisp
	sprite.material = _sprite_material
	visual.add_child(sprite)
	visual.set_meta("sprite", sprite)
	if part_name == "Head":
		for face: String in ["normal", "blink", "hurt", "shout", "ko", "sting_back", "sting_front"]:
			var face_path := stats.sprite_dir.path_join("head_%s.png" % face)
			if ResourceLoader.exists(face_path):
				_sprite_faces[face] = load(face_path)


## For a part drawn with a sprite: update the flash/KO tint and return true, so the painter skips the shapes.
func _sprite_art(ci: Node2D) -> bool:
	if not ci.has_meta("sprite"):
		return false
	_sprite_material.set_shader_parameter("flash", 1.0 if _flash > 0.0 else 0.0)
	_sprite_material.set_shader_parameter("grey", 0.0 if alive else 1.0)
	return true


## A copy of `shape` at body scale 1, for the art (which is drawn unscaled and then scaled).
func _unscaled(shape: Shape2D, k: float) -> Shape2D:
	if is_equal_approx(k, 1.0):
		return shape
	var copy: Shape2D = shape.duplicate()
	if copy is CircleShape2D:
		copy.radius /= k
	elif copy is CapsuleShape2D:
		copy.radius /= k
		copy.height /= k
	return copy


func _join(a: RigidBody2D, b: RigidBody2D, at: Vector2) -> void:
	var joint := PinJoint2D.new()
	joint.position = at
	joint.disable_collision = true
	add_child(joint)
	joint.node_a = joint.get_path_to(a)
	joint.node_b = joint.get_path_to(b)


func _capsule(radius: float, height: float) -> CapsuleShape2D:
	var shape := CapsuleShape2D.new()
	shape.radius = radius
	shape.height = height
	return shape


func _circle(radius: float) -> CircleShape2D:
	var shape := CircleShape2D.new()
	shape.radius = radius
	return shape


func _shape_polygon(shape: Shape2D) -> PackedVector2Array:
	var points := PackedVector2Array()
	if shape is CircleShape2D:
		for i in 12:
			points.append(Vector2.from_angle(TAU * i / 12.0) * shape.radius)
	elif shape is CapsuleShape2D:
		var r: float = shape.radius
		var half: float = shape.height / 2.0 - r
		for i in 7:
			var a := PI + PI * i / 6.0
			points.append(Vector2(cos(a) * r, -half + sin(a) * r))
		for i in 7:
			var a := PI * i / 6.0
			points.append(Vector2(cos(a) * r, half + sin(a) * r))
	return points


# --- Per-frame control ------------------------------------------------------

func _physics_process(delta: float) -> void:
	_update_timers(delta)

	var move := 0.0
	var vertical := 0.0
	if alive:
		move = Input.get_axis(_act("left"), _act("right"))
		vertical = Input.get_axis(_act("up"), _act("down"))

	_check_ground()

	var can_act := alive and stun_time <= 0.0 and stiffness > 0.6
	if can_act:
		if absf(move) > 0.2 and not is_attacking():
			facing = 1 if move > 0.0 else -1
		_move(move, delta)
		if Input.is_action_just_pressed(_act("jump")):
			_try_jump()
		if Input.is_action_just_pressed(_act("attack")):
			if weapon:
				if not is_attacking():
					set_aim(vertical)
					weapon.try_attack()
			else:
				_start_move("punch", vertical)
		if Input.is_action_just_pressed(_act("kick")):
			_start_move("kick", vertical)
		if Input.is_action_just_pressed(_act("pickup")):
			_pickup_or_throw(vertical)

	# Flinching fighters stay on their feet, so brake them like friction would.
	if alive and grounded and stun_time > 0.0 and _stun_floor > 0.0:
		var velocity := torso.linear_velocity
		velocity.x = move_toward(velocity.x, 0.0, stats.ground_accel * 0.6 * delta)
		torso.linear_velocity = velocity

	# Releasing jump early cuts the jump short.
	if alive and not grounded and torso.linear_velocity.y < 0.0 and not Input.is_action_pressed(_act("jump")):
		torso.apply_central_force(Vector2(0, _total_mass * _gravity * 1.2))

	_apply_balance()
	_apply_pose(delta)
	_update_attack(delta)
	if weapon:
		weapon.follow_hand(parts["LowerArmR"])
		weapon.update_attack(delta)
	_update_visuals(delta)


func _act(action: String) -> String:
	return "p%d_%s" % [player_index + 1, action]


func _update_timers(delta: float) -> void:
	if not alive:
		stiffness = 0.0
	elif stun_time > 0.0:
		stun_time -= delta
		stiffness = minf(stiffness, _stun_floor)
	else:
		stiffness = move_toward(stiffness, 1.0, delta * 2.0)
	_coyote -= delta
	_jump_lock -= delta
	_attack_cooldown -= delta
	_combo_timer -= delta
	if _combo_timer <= 0.0:
		_combo_count = 0


func _check_ground() -> void:
	var from := torso.global_position
	var query := PhysicsRayQueryParameters2D.create(
			from, from + Vector2(0, _ride_height + GROUND_SNAP), WORLD_LAYER, _rids)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	_ground_dist = (hit.position.y - from.y) if hit else -1.0
	grounded = _ground_dist >= 0.0 and _jump_lock <= 0.0 and stiffness > 0.3
	if grounded:
		_coyote = 0.1
		_jumps_used = 0
		if not _was_grounded and _fall_speed > 260.0:
			Vfx.dust(get_parent(), _feet(), 4 + int(_fall_speed / 150.0), _fall_speed / 400.0)
			if _fall_speed > 520.0:
				Vfx.shockwave(get_parent(), _feet(), _fall_speed / 600.0)
				Audio.play_at("land_heavy", _feet(), -2.0)
			else:
				Audio.play_at("land", _feet(), -6.0)
		elif not _was_grounded and _fall_speed > 120.0:
			Audio.play_at("land", _feet(), -12.0)
		_fall_speed = 0.0
	else:
		_fall_speed = maxf(_fall_speed, torso.linear_velocity.y)
	_was_grounded = grounded


func _apply_balance() -> void:
	if grounded:
		var offset := clampf(_ride_height - _ground_dist, -GROUND_SNAP, 10.0)
		var up := _total_mass * (_gravity + SPRING_K * offset + SPRING_C * torso.linear_velocity.y) * stiffness
		if up > 0.0:
			torso.apply_central_force(Vector2(0, -up))
	var lean := clampf(torso.linear_velocity.x / 900.0, -0.25, 0.25)
	_drive(torso, lean, 18.0, 0.35 * stiffness)
	if _sting_time > 0.0 and alive:
		# Double over (trembling) after a snap to the groin; arch the back after one to the butt.
		var k := _sting_k()
		var bend := 0.6 * minf(k * 5.0, 1.0) + 0.06 * sin(k * 70.0) if _sting_front \
				else -0.4 * (1.0 - k) - 0.05
		_drive(torso, facing * bend, 16.0, 0.35)


func _move(move: float, delta: float) -> void:
	var accel := stats.ground_accel if grounded else stats.air_accel
	var target := move * stats.move_speed
	if grounded and move != 0.0:
		# Stop at arm's length, starting to brake early enough to not slide into them.
		var braking := torso.linear_velocity.x * torso.linear_velocity.x / (2.0 * accel)
		if _someone_within_reach(signf(move), PERSONAL_SPACE + braking):
			target = 0.0
	var velocity := torso.linear_velocity
	_skid_timer -= delta
	if grounded and move != 0.0 and signf(move) != signf(velocity.x) and absf(velocity.x) > 90.0 \
			and _skid_timer <= 0.0:
		_skid_timer = 0.07
		Vfx.dust(get_parent(), _feet() + Vector2(signf(velocity.x) * 4.0, 0), 2, 0.5)
	velocity.x = move_toward(velocity.x, target, accel * delta)
	torso.linear_velocity = velocity


## True if a standing opponent is within arm's length in the given direction.
## This stops fighters squashing into each other, so punches have room to extend.
func _someone_within_reach(direction: float, distance: float) -> bool:
	for node in get_tree().get_nodes_in_group("fighters"):
		var other := node as Fighter
		if other == self or not other.alive or other.torso == null:
			continue
		var offset := other.torso.global_position - torso.global_position
		if absf(offset.y) < 24.0 and offset.x * direction > 0.0 and absf(offset.x) < distance:
			return true
	return false


func _try_jump() -> void:
	var from_ground := grounded or _coyote > 0.0
	if not from_ground and _jumps_used >= stats.max_jumps:
		return
	Vfx.dust(get_parent(), _feet(), 4 if from_ground else 2, 0.6)
	if from_ground:
		Audio.play_at("jump", _feet(), -6.0)
	else:
		Vfx.air_ring(get_parent(), _feet(), stats.vfx_color)
		Audio.play_at("double_jump", _feet(), -6.0, 1.0 + 0.1 * _jumps_used)
	_jumps_used = 1 if from_ground else maxi(_jumps_used, 1) + 1
	_coyote = 0.0
	_jump_lock = 0.15
	grounded = false
	for part: RigidBody2D in parts.values():
		part.linear_velocity = Vector2(part.linear_velocity.x, -stats.jump_speed)


## Pose angles are "forward-positive" radians relative to the parent part:
## 0 = hanging straight down, PI/2 = pointing straight ahead in the facing direction.
func _apply_pose(delta: float) -> void:
	var speed := absf(torso.linear_velocity.x)
	if grounded and speed > 15.0:
		_walk_phase += delta * speed * 0.09
		var step := int(_walk_phase / PI)
		if step != _step_index:
			_step_index = step
			if speed > 60.0:
				Audio.play_at("step", _feet(), -15.0, 1.0, 0.12)
	var pose := {}
	if grounded:
		var amount := clampf(speed / 100.0, 0.0, 1.0)
		var s := sin(_walk_phase) * amount
		var c := cos(_walk_phase) * amount
		pose["UpperLegL"] = 0.1 + 0.7 * s
		pose["LowerLegL"] = -0.1 - 0.8 * maxf(0.0, -c)
		pose["UpperLegR"] = -0.1 - 0.7 * s
		pose["LowerLegR"] = -0.1 - 0.8 * maxf(0.0, c)
		pose["UpperArmL"] = 0.35 - 0.2 * s
		pose["LowerArmL"] = 2.4
		pose["UpperArmR"] = 0.5 + 0.2 * s
		pose["LowerArmR"] = 2.3
	else:
		pose["UpperLegL"] = 0.6
		pose["LowerLegL"] = -1.0
		pose["UpperLegR"] = -0.2
		pose["LowerLegR"] = -0.6
		pose["UpperArmL"] = 2.3
		pose["LowerArmL"] = 0.4
		pose["UpperArmR"] = 2.6
		pose["LowerArmR"] = 0.3
	# Overrides from the current move or weapon. Each entry: part -> [angle, gain].
	var overrides := {}
	if _move_name != "":
		var move: Dictionary = MOVES[_move_name]
		var limb := _attack_limb
		var is_leg := limb.begins_with("Leg")
		if _attack_elapsed < move.windup:
			overrides["Upper" + limb] = [1.4 if is_leg else -0.2, 30.0]       # chamber the knee / cock the fist
			overrides["Lower" + limb] = [-2.0 if is_leg else 2.6, 30.0]
		elif _attack_elapsed < move.hold_end:
			overrides["Upper" + limb] = [PI / 2.0 + _aim_angle, 45.0]        # snap straight out
			overrides["Lower" + limb] = [0.0, 45.0]
	if weapon:
		var arm := weapon.arm_pose()   # (upper, lower, gain)
		overrides["UpperArmR"] = [arm.x, arm.z]
		overrides["LowerArmR"] = [arm.y, arm.z]
	for part_name: String in overrides:
		pose[part_name] = overrides[part_name][0]

	var base := torso.global_rotation
	for side: String in ["L", "R"]:
		for limb: String in ["Arm", "Leg"]:
			var upper_name := "Upper" + limb + side
			var lower_name := "Lower" + limb + side
			var default_blend := 0.5
			var gain := 25.0 if limb == "Arm" else 20.0
			var blend := default_blend * stiffness
			if overrides.has(upper_name):
				gain = overrides[upper_name][1]
				blend = stiffness
			var upper_target := base - facing * float(pose[upper_name])
			_drive(parts[upper_name], upper_target, gain, blend)
			_drive(parts[lower_name], upper_target - facing * float(pose[lower_name]), gain, blend)
	_drive(parts["Head"], base * 0.4, 15.0, 0.3 * stiffness)
	if _sting_time > 0.0 and alive:
		_apply_sting_pose(base)


## How far into the towel-snap reaction we are: 0 at the snap, 1 when it wears off.
func _sting_k() -> float:
	return clampf(1.0 - _sting_time / STING_TIME, 0.0, 1.0)


## Both hands clutch the spot the towel hit, even mid-launch (this drive ignores stiffness).
## Groin: hands cupped in front of the crotch, knees knocked together and wobbling.
## Butt: hands behind on the cheeks, rubbing, while the legs pedal in the air like a cartoon.
func _apply_sting_pose(base: float) -> void:
	var k := _sting_k()
	var rub := sin(k * 40.0) * 0.12 if not _sting_front else 0.0
	var arm := Vector2(0.45, 0.35) if _sting_front else Vector2(-0.55 + rub, 0.5)   # (upper, lower)
	for side: String in ["L", "R"]:
		if side == "R" and weapon:
			continue
		var upper := base - facing * (arm.x + (0.08 if side == "L" else -0.04))
		_drive(parts["UpperArm" + side], upper, 32.0, 0.65)
		_drive(parts["LowerArm" + side], upper - facing * arm.y, 32.0, 0.65)
	if _sting_front:
		# Knock-kneed: thighs forward and in, shins splayed back, shaking.
		var shake := sin(k * 90.0) * 0.08 * (1.0 - k)
		for side: String in ["L", "R"]:
			var thigh := base - facing * (0.5 + shake * (1.0 if side == "L" else -1.0))
			_drive(parts["UpperLeg" + side], thigh, 22.0, 0.45)
			_drive(parts["LowerLeg" + side], thigh + facing * 0.95, 22.0, 0.45)
		_drive(parts["Head"], base + facing * 0.35, 18.0, 0.4)   # head hangs
	elif not grounded or k < 0.35:
		# Running on air: the legs cycle fast, knees high.
		var phase := k * 32.0
		for side: String in ["L", "R"]:
			var s := sin(phase + (0.0 if side == "L" else PI))
			var thigh := base - facing * (0.45 + 0.75 * s)
			_drive(parts["UpperLeg" + side], thigh, 30.0, 0.55)
			_drive(parts["LowerLeg" + side], thigh + facing * (0.5 + 0.6 * maxf(0.0, s)), 30.0, 0.55)
		_drive(parts["Head"], base - facing * 0.3, 18.0, 0.4)   # head thrown back


## Steer a body's angular velocity toward a target global rotation (a velocity-based PD controller).
func _drive(part: RigidBody2D, target: float, gain: float, blend: float) -> void:
	var error := wrapf(target - part.global_rotation, -PI, PI)
	part.angular_velocity = lerpf(part.angular_velocity, error * gain, clampf(blend, 0.0, 1.0))


# --- Combat -----------------------------------------------------------------

func aim_dir() -> Vector2:
	return Vector2(facing * cos(_aim_angle), -sin(_aim_angle))


## Up = aim high, down = aim low. A kick in the air with no direction becomes a diving kick.
func set_aim(vertical: float, move_name := "punch") -> void:
	if vertical < -0.5:
		_aim_angle = 0.8
	elif vertical > 0.5 or (move_name == "kick" and not grounded):
		_aim_angle = -0.6
	else:
		_aim_angle = 0.05 if move_name == "punch" else 0.5   # kicks go up to belly height


func is_attacking() -> bool:
	return _move_name != "" or (weapon != null and weapon.is_attacking())


func _start_move(move_name: String, vertical: float) -> void:
	if is_attacking() or _attack_cooldown > 0.0:
		return
	if move_name == "punch":
		_last_punch_arm = "R" if _last_punch_arm == "L" else "L"
		_attack_limb = "Arm" + _last_punch_arm
	else:
		_attack_limb = "LegR"
	set_aim(vertical, move_name)
	_move_name = move_name
	_attack_elapsed = 0.0
	_hit_this_attack.clear()
	Audio.play_at("whoosh_big" if move_name == "kick" else "whoosh", torso.global_position, -9.0)
	_set_face("shout")


func _update_attack(delta: float) -> void:
	if _move_name == "":
		return
	var move: Dictionary = MOVES[_move_name]
	var was := _attack_elapsed
	_attack_elapsed += delta
	# Snap: a kick to the limb tip the moment the strike starts.
	if was < move.windup and _attack_elapsed >= move.windup:
		var tip: RigidBody2D = parts["Lower" + _attack_limb]
		tip.apply_central_impulse(aim_dir() * tip.mass * float(move.snap))
		if _move_name == "kick" and not grounded:
			torso.apply_central_impulse(aim_dir() * _total_mass * 120.0)   # diving kick
	# A hit counts once the limb is extended, or a moment into the strike if it is jammed against someone.
	var striking: bool = _attack_elapsed >= move.windup and _attack_elapsed <= move.hold_end
	(_trails[_attack_limb] as SwingTrail).emitting = striking
	if alive and striking and (_limb_extended(move.reach) or _attack_elapsed >= move.windup + 0.03):
		for body in (_hitboxes[_attack_limb] as Area2D).get_overlapping_bodies():
			if not body.has_meta("fighter"):
				continue
			var other: Fighter = body.get_meta("fighter")
			if other == self or not other.alive or other in _hit_this_attack:
				continue
			_hit_this_attack.append(other)
			_land_hit(other, body, move)
	if _attack_elapsed >= move.total:
		(_trails[_attack_limb] as SwingTrail).emitting = false
		_move_name = ""
		_attack_elapsed = -1.0
		_attack_cooldown = move.cooldown


func _limb_extended(reach: float) -> bool:
	var joint_offset := Vector2(0, -5.0) if _attack_limb.begins_with("Leg") else Vector2(0, -4.5)
	var joint: Vector2 = (parts["Upper" + _attack_limb] as RigidBody2D).to_global(joint_offset * _s)
	return joint.distance_to(_limb_tip()) >= reach * _s


func _limb_tip() -> Vector2:
	return (parts["Lower" + _attack_limb] as RigidBody2D).to_global(Vector2(0, 4) * _s)


func _land_hit(other: Fighter, body: RigidBody2D, move: Dictionary) -> void:
	_combo_count += 1
	_combo_timer = COMBO_WINDOW
	var damage: float = stats.punch_damage * move.damage
	if _combo_count >= COMBO_FINISHER:
		_combo_count = 0
		var knockback := aim_dir() * stats.punch_knockback * FINISHER_KNOCKBACK + Vector2(0, -FINISHER_LIFT)
		other.take_hit(damage * 1.5, knockback, body, true)
		other.daze(0.9)
		hit_landed.emit(damage / 5.0, _limb_tip(), stats.vfx_color)
		Audio.play_at("punch_heavy", _limb_tip())
		Vfx.comic_word(get_parent(), _limb_tip(), "", stats.vfx_color, true)
	else:
		var knockback: Vector2 = aim_dir() * stats.punch_knockback * move.knockback + Vector2(0, -move.lift)
		other.take_hit(damage, knockback, body, false)
		hit_landed.emit(damage / 15.0, _limb_tip(), stats.vfx_color)
		Audio.play_at("kick" if _move_name == "kick" else "punch", _limb_tip(), -2.0)
		if _combo_count == COMBO_FINISHER - 1 and randf() < 0.5:
			Vfx.comic_word(get_parent(), _limb_tip(), "", stats.vfx_color.lightened(0.3), false)


# --- Weapons ----------------------------------------------------------------

func _pickup_or_throw(vertical: float) -> void:
	if is_attacking():
		return
	if weapon:
		set_aim(vertical)
		throw_weapon()
		return
	var best: Weapon = null
	var best_dist := PICKUP_RANGE
	var feet := torso.global_position + Vector2(0, 14)
	for node in get_tree().get_nodes_in_group("weapons"):
		var w := node as Weapon
		if not w.can_pick_up():
			continue
		var dist := feet.distance_to(w.grab_point())
		if dist < best_dist:
			best = w
			best_dist = dist
	if best:
		weapon = best
		best.pick_up(self)
		Audio.play_at("pickup", best.global_position, -4.0)


## Throw the held weapon along the aim direction (slightly upward so it arcs).
func throw_weapon() -> void:
	if weapon == null:
		return
	var w := weapon
	weapon = null
	var dir := aim_dir().rotated(-0.12 * facing).normalized()
	w.release(dir * w.throw_speed + torso.linear_velocity * 0.5, facing * w.throw_spin, self)
	Audio.play_at("throw", w.global_position, -3.0)
	_set_face("shout")


func drop_weapon() -> void:
	if weapon == null:
		return
	var w := weapon
	weapon = null
	w.release(torso.linear_velocity + Vector2(randf_range(-60, 60), -120), randf_range(-8, 8), null)


## heavy = full ragdoll launch. Otherwise the target only flinches: it is pushed back
## and loses control for a moment, but stays on its feet.
func take_hit(damage: float, knockback: Vector2, part: RigidBody2D, heavy := true) -> void:
	if not alive:
		return
	hp = maxf(0.0, hp - damage)
	health_changed.emit(self)
	_flash = FLASH_TIME
	_redraw_all()
	var kb := knockback / stats.weight
	if heavy:
		drop_weapon()
		stun_time = maxf(stun_time, 0.25 + kb.length() / 1400.0)
		_stun_floor = 0.0
		stiffness = 0.0
	else:
		if stun_time <= 0.0:
			_stun_floor = FLINCH_STIFFNESS
		stun_time = maxf(stun_time, 0.18)
		stiffness = minf(stiffness, _stun_floor)
	for p: RigidBody2D in parts.values():
		p.apply_central_impulse(kb * p.mass)
	part.apply_central_impulse(kb * part.mass * (1.0 if heavy else 0.5))
	_set_face("hurt", 0.5 if heavy else 0.3)
	if _voice_cooldown <= 0.0 and (heavy or randf() < 0.35):
		_voice_cooldown = 0.35
		Audio.voice(fighter_id(), torso.global_position, heavy and kb.length() > 380.0)
	if hp <= 0.0:
		kill()


## The fighter's id for sounds and portraits: "kai", "chris", "philas".
## Where a held weapon sits, in the forearm's own coordinates.
func hand_offset() -> Vector2:
	return Vector2(0, 4.5) * _s


func fighter_id() -> String:
	return stats.display_name.to_lower()


## Knocked silly: stars circle the head for a moment.
func daze(time: float) -> void:
	if not alive:
		return
	if _dizzy_time <= 0.0:
		Audio.play_at("dizzy", torso.global_position, -10.0)
	_dizzy_time = maxf(_dizzy_time, time)


## A towel snap to the groin (front) or the butt: clutch the spot for a moment and, on the butt, leave a welt.
## The body stays half-tense (not a full ragdoll), so the clutch and the hop read clearly.
func sting(front: bool) -> void:
	if not alive:
		return
	_sting_time = STING_TIME
	_sting_front = front
	drop_weapon()
	stun_time = maxf(stun_time, STING_STUN)
	_stun_floor = STING_STIFFNESS
	stiffness = minf(stiffness, STING_STIFFNESS)
	_set_face("sting_front" if front else "sting_back", STING_TIME * 0.8)
	if not front:
		_welt_time = WELT_TIME
		# A yelping hop straight up.
		for part: RigidBody2D in parts.values():
			part.linear_velocity.y = minf(part.linear_velocity.y, -STING_HOP)
	_redraw_all()


## Where the butt (or the groin) is, in global coordinates.
## The middle of the face, and how far it reaches (hair included), for keeping effects off it.
func face_point() -> Vector2:
	return (parts["Head"] as RigidBody2D).global_position


func face_radius() -> float:
	return 7.5 * _hs


func pelvis_point(front: bool) -> Vector2:
	return torso.to_global(Vector2(facing * (3.5 if front else -4.5), 7.0) * _s)


func kill() -> void:
	if not alive:
		return
	alive = false
	stiffness = 0.0
	drop_weapon()
	_marker.visible = false
	_dizzy_time = 0.0
	for trail: SwingTrail in _trails.values():
		trail.emitting = false
	_redraw_all()
	died.emit(self)


# --- Art --------------------------------------------------------------------
# Each body part has an "Art" node whose draw signal calls one of the _paint_* functions.
# The art is drawn facing +x and flipped with `facing`, so +x is always "forward".

func _update_visuals(delta: float) -> void:
	if _drawn_facing != facing:
		_drawn_facing = facing
		for visual in _visuals:
			var k: float = visual.get_meta("art_scale")
			visual.scale = Vector2(facing * k, k)
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			_redraw_all()
	_sting_time -= delta
	if _welt_time > 0.0:
		_welt_time -= delta
		(torso.get_node("Art") as Node2D).queue_redraw()
	# Streaks behind a launched fighter.
	_streak_timer -= delta
	var speed := torso.linear_velocity.length()
	if stun_time > 0.0 and _stun_floor == 0.0 and speed > 320.0 and _streak_timer <= 0.0:
		_streak_timer = STREAK_INTERVAL
		Vfx.streak(get_parent(), torso.global_position, torso.linear_velocity, stats.vfx_color)
	var head: RigidBody2D = parts["Head"]
	_marker.global_position = head.global_position.round() + Vector2(0, -17 if stats.hair_style == "messy" else -14) * _hs
	_update_face(delta)
	_voice_cooldown -= delta
	_dizzy_time -= delta
	_dizzy.visible = _dizzy_time > 0.0 and alive
	if _dizzy.visible:
		_dizzy.global_position = head.global_position.round() + Vector2(0, -9) * _hs
		_dizzy.queue_redraw()
	_update_shadow()


## Pick the face to draw: hurt and shouting faces last a moment, and the eyes blink now and then.
func _update_face(delta: float) -> void:
	_face_time -= delta
	_blink_timer -= delta
	var face := _face
	if _face_time <= 0.0:
		face = ""
		if stun_time > 0.0 or _sting_time > 0.0 or _dizzy_time > 0.0:
			face = "hurt"
		elif is_attacking():
			face = "shout"
		elif _blink_timer <= 0.0:
			face = "blink"
			if _blink_timer <= -0.1:
				_blink_timer = randf_range(1.8, 4.0)
	if face != _face:
		_face = face
		(parts["Head"].get_node("Art") as Node2D).queue_redraw()


func _set_face(face: String, time := 0.25) -> void:
	_face_time = time
	if _face != face:
		_face = face
		(parts["Head"].get_node("Art") as Node2D).queue_redraw()


## Little stars and a birdie circling over a dazed fighter's head.
func _paint_dizzy() -> void:
	var t := Time.get_ticks_msec() / 1000.0 * 5.0
	for i in 3:
		var a := t + TAU * i / 3.0
		var p := Vector2(cos(a) * 8.0, sin(a) * 2.5)
		var behind := sin(a) < 0.0
		Vfx.draw_star(_dizzy, p.round(), 2.2 if behind else 2.8, Color("ffe14d").darkened(0.25 if behind else 0.0), true)


func _update_shadow() -> void:
	var from := torso.global_position
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, 260), WORLD_LAYER, _rids)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	_shadow.visible = not hit.is_empty() and alive
	if _shadow.visible:
		_shadow.global_position = (hit.position as Vector2).round()
		var height: float = hit.position.y - from.y - _ride_height
		_shadow.scale = Vector2.ONE * clampf(1.0 - height / 220.0, 0.35, 1.0)


func _redraw_all() -> void:
	for visual in _visuals:
		visual.queue_redraw()


func _feet() -> Vector2:
	return torso.global_position + Vector2(0, _ride_height)


## The colour to draw with: white while the hit flash is on, dull grey once knocked out.
func _c(col: Color) -> Color:
	if _flash > 0.0:
		return Color.WHITE
	if not alive:
		return col.lerp(Color(0.55, 0.55, 0.6), 0.45)
	return col


func _fill(ci: Node2D, points: PackedVector2Array, col: Color) -> void:
	ci.draw_colored_polygon(points, _c(col))
	var closed := points.duplicate()
	closed.append(points[0])
	ci.draw_polyline(closed, _c(OUTLINE), 1.0)


func _paint_capsule(ci: Node2D, col: Color) -> void:
	var shape: Shape2D = ci.get_meta("art_shape")
	_fill(ci, _shape_polygon(shape), col)
	if shape is CapsuleShape2D:
		var r: float = shape.radius
		var half: float = shape.height / 2.0 - r
		ci.draw_rect(Rect2(-r + 0.5, -half, 1.0, half * 2.0), _c(col.darkened(0.22)))


func _paint_torso(ci: Node2D) -> void:
	if _sprite_art(ci):
		_paint_welt(ci)
		return
	var top := stats.top_color
	var accent := stats.top_accent
	# Belt and the top of the trousers.
	_fill(ci, PackedVector2Array([Vector2(-4.5, 4), Vector2(4.5, 4), Vector2(4.5, 9), Vector2(-4.5, 9)]),
			stats.pants_color)
	ci.draw_rect(Rect2(-4, 5, 8, 1), _c(stats.pants_color.darkened(0.4)))
	# The shirt: square shoulders tapering a little to the waist.
	var shirt := PackedVector2Array([Vector2(-5, -9), Vector2(5, -9), Vector2(6, -6), Vector2(5, 6),
			Vector2(-5, 6), Vector2(-6, -6)])
	match stats.outfit:
		"hoodie":
			# A pullover hoodie: the hood bunched behind the neck, a kangaroo pocket, drawstrings
			# and a glowing gamepad logo on the chest (`accent`).
			_paint_hood(ci, top)
			_fill(ci, shirt, top)
			ci.draw_rect(Rect2(-5, -6, 1, 10), _c(top.lightened(0.1)))         # light on the back
			ci.draw_rect(Rect2(-1, 0, 6, 4), _c(top.darkened(0.2)))            # kangaroo pocket
			ci.draw_rect(Rect2(-1, 0, 6, 1), _c(top.darkened(0.4)))
			ci.draw_rect(Rect2(3, -8, 1, 5), _c(Color("d8d8dc")))              # drawstring
			ci.draw_rect(Rect2(3, -3, 1, 1), _c(Color("9a9aa2")))
			# The logo: a little gamepad outline with a d-pad and buttons.
			var glow := _c(accent)
			ci.draw_rect(Rect2(-2, -6, 4, 2), _c(top.darkened(0.3)))
			ci.draw_rect(Rect2(-2, -6, 4, 2), glow, false, 0.6)
			ci.draw_rect(Rect2(-2.5, -4.5, 1, 1), glow)
			ci.draw_rect(Rect2(1.5, -4.5, 1, 1), glow)
			ci.draw_rect(Rect2(-1, -5.5, 1, 1), _c(Color("ffd84a")))
			ci.draw_rect(Rect2(1, -5.5, 1, 1), _c(Color("ff5a6e")))
			ci.draw_rect(Rect2(-5, 4, 10, 2), _c(top.darkened(0.3)))           # ribbed hem
		"sweater":
			# A cable-knit crew neck: twisted cables running down, ribbed collar and hem.
			_fill(ci, shirt, top)
			ci.draw_rect(Rect2(-5, -6, 1, 9), _c(top.lightened(0.12)))
			for x in [-3.0, 0.5, 3.5]:
				for y in range(-7, 3, 2):
					ci.draw_line(Vector2(x - 0.8, y), Vector2(x + 0.8, y + 1.4), _c(accent), 0.7)
					ci.draw_line(Vector2(x + 0.8, y), Vector2(x - 0.2, y + 0.9), _c(top.lightened(0.15)), 0.5)
			ci.draw_rect(Rect2(-4, -9, 8, 2), _c(top.darkened(0.06)))          # crew-neck collar
			ci.draw_rect(Rect2(-4, -8, 8, 1), _c(accent))
			ci.draw_rect(Rect2(-5, 3, 10, 3), _c(top.darkened(0.05)))          # ribbed hem
			for x in [-4, -2, 0, 2, 4]:
				ci.draw_rect(Rect2(x, 3, 1, 3), _c(accent))
		"zip_hoodie":
			# An open zip hoodie over a tee (`accent`): hood behind the neck, zip edge, ribbed hem.
			_paint_hood(ci, top)
			_fill(ci, shirt, top)
			ci.draw_rect(Rect2(2, -8, 3, 11), _c(accent))                      # the tee
			ci.draw_rect(Rect2(4, -8, 1, 11), _c(accent.darkened(0.12)))
			ci.draw_rect(Rect2(1, -8, 1, 12), _c(top.darkened(0.35)))          # zip edge
			ci.draw_rect(Rect2(3, -8, 1, 4), _c(top.lightened(0.25)))          # drawstring
			ci.draw_rect(Rect2(-3, 0, 3, 1), _c(top.darkened(0.25)))           # pocket seam
			ci.draw_rect(Rect2(-5, -6, 1, 9), _c(top.lightened(0.12)))         # light on the back
			ci.draw_rect(Rect2(-5, 3, 10, 3), _c(top.darkened(0.12)))          # ribbed hem
			for x in [-4, -2, 0]:
				ci.draw_rect(Rect2(x, 3, 1, 3), _c(top.darkened(0.25)))
		_:
			_fill(ci, shirt, top)
	_paint_welt(ci)


func _paint_welt(ci: Node2D) -> void:
	if _welt_time > 0.0:
		# A swollen red welt on the bum where the towel cracked.
		var a := clampf(_welt_time / 0.6, 0.0, 1.0)
		ci.draw_circle(Vector2(-4.2, 7.4), 2.6, Color(_c(OUTLINE), a))
		ci.draw_circle(Vector2(-4.2, 7.4), 2.0, Color(_c(Color("e8465a")), a))
		ci.draw_circle(Vector2(-4.8, 6.8), 0.7, Color(_c(Color("ffb3bd")), a))


## A hood bunched up behind the neck.
func _paint_hood(ci: Node2D, top: Color) -> void:
	_fill(ci, PackedVector2Array([Vector2(-1, -9), Vector2(-4, -12), Vector2(-7.5, -11), Vector2(-8, -7),
			Vector2(-6, -5)]), top.darkened(0.1))
	ci.draw_rect(Rect2(-6, -10, 2, 1), _c(top.lightened(0.12)))
	ci.draw_rect(Rect2(-4, -9, 2, 2), _c(top.darkened(0.35)))         # the inside of the hood


func _paint_head(ci: Node2D) -> void:
	if _sprite_art(ci):
		var face := (_face if _face != "" else "normal") if alive else "ko"
		(ci.get_meta("sprite") as Sprite2D).texture = _sprite_faces.get(face, _sprite_faces.get("normal"))
		return
	var skin := stats.skin_color
	var hair := stats.hair_color
	if stats.hair_style == "long":
		# Long hair falling down the back, drawn behind the head.
		_fill(ci, PackedVector2Array([Vector2(2, -6), Vector2(-4, -7), Vector2(-7, -3), Vector2(-8, 5),
				Vector2(-9, 13), Vector2(-5, 15), Vector2(-3, 11), Vector2(-2, 5), Vector2(1, 1)]), hair)
		ci.draw_rect(Rect2(-7, 2, 1, 9), _c(hair.lightened(0.18)))
	ci.draw_circle(Vector2.ZERO, 6.6, _c(OUTLINE))
	ci.draw_circle(Vector2.ZERO, 6.0, _c(skin))
	ci.draw_rect(Rect2(-4, 1, 3, 4), _c(skin.darkened(0.08)))     # shading on the back of the jaw
	ci.draw_rect(Rect2(6, -1, 1, 2), _c(skin))                     # nose
	ci.draw_rect(Rect2(6, 1, 1, 1), _c(skin.darkened(0.3)))
	ci.draw_rect(Rect2(-2, -2, 2, 3), _c(skin.darkened(0.15)))    # ear
	ci.draw_rect(Rect2(-1, -1, 1, 1), _c(skin.darkened(0.35)))
	ci.draw_circle(Vector2(1.2, 1.6), 1.2, _c(Color(1.0, 0.45, 0.45, 0.35)))   # rosy cheek
	if stats.hair_style == "bald":
		ci.draw_colored_polygon(PackedVector2Array([Vector2(0.5, 1.5), Vector2(6.2, 1.2), Vector2(5.6, 4.8),
				Vector2(2.5, 5.6), Vector2(0.5, 4.0)]), _c(skin.darkened(0.06)))   # light stubble along the jaw
	_paint_face(ci, skin)
	match stats.hair_style:
		"messy":
			# A shaggy, messy mop: strands sticking up and out, bangs falling over the forehead
			# down to the brow, and the back covering the nape.
			_fill(ci, PackedVector2Array([Vector2(6.8, -2.4), Vector2(7.6, -4.6), Vector2(6.6, -5.6),
					Vector2(7.6, -7.4), Vector2(5.2, -7.6), Vector2(5.4, -9.8), Vector2(3.0, -8.8),
					Vector2(2.2, -10.8), Vector2(0.2, -9.4), Vector2(-1.6, -10.6), Vector2(-2.6, -9.0),
					Vector2(-5.2, -9.4), Vector2(-5.4, -7.8), Vector2(-8.0, -7.2), Vector2(-7.2, -5.4),
					Vector2(-9.0, -3.6), Vector2(-7.4, -2.6), Vector2(-8.4, -0.2), Vector2(-6.6, 0.0),
					Vector2(-6.8, 2.6), Vector2(-4.8, 1.2), Vector2(-4.2, 3.2), Vector2(-3.2, -0.2),
					Vector2(-2.8, -3.2), Vector2(-0.8, -3.8), Vector2(0.2, -1.8), Vector2(1.6, -3.8),
					Vector2(2.6, -2.0), Vector2(3.8, -3.8), Vector2(5.0, -2.2)]), hair)
			var lit := _c(hair.lightened(0.28))
			ci.draw_polyline(PackedVector2Array([Vector2(-5.6, -6.0), Vector2(-3.4, -7.6), Vector2(-0.4, -8.4),
					Vector2(2.6, -7.8)]), lit, 1.0, true)
			ci.draw_rect(Rect2(-6.5, -3.5, 1, 2), lit)
			ci.draw_rect(Rect2(4.6, -6.6, 1, 1), lit)
			ci.draw_line(Vector2(-1.0, -6.0), Vector2(0.4, -3.4), _c(hair.darkened(0.3)), 0.6)   # strand partings
			ci.draw_line(Vector2(2.6, -6.4), Vector2(3.6, -3.6), _c(hair.darkened(0.3)), 0.6)
			ci.draw_rect(Rect2(2, -3, 3, 1), _c(hair.darkened(0.2)))    # eyebrow, half under the bangs
		"spiky":
			_fill(ci, PackedVector2Array([Vector2(6, -3), Vector2(5, -6), Vector2(7, -9), Vector2(2, -7),
					Vector2(1, -11), Vector2(-1, -7), Vector2(-4, -11), Vector2(-4, -7), Vector2(-9, -8),
					Vector2(-6, -4), Vector2(-10, -2), Vector2(-6, 0), Vector2(-7, 3), Vector2(-4, 2),
					Vector2(-3, -3), Vector2(1, -4), Vector2(3, -3)]), hair)
			ci.draw_rect(Rect2(-2, -8, 2, 1), _c(hair.lightened(0.3)))
			ci.draw_rect(Rect2(2, -4, 3, 1), _c(hair))                  # eyebrow
		"bald":
			ci.draw_rect(Rect2(2, -4, 3, 1), _c(hair.darkened(0.2)))    # eyebrow
			ci.draw_rect(Rect2(-5, -3, 2, 1), _c(skin.lightened(0.12)))  # light on the back of the head
			ci.draw_rect(Rect2(-1, -5, 3, 1), _c(Color(1, 1, 1, 0.85)))  # the famous shine
			ci.draw_rect(Rect2(0, -4, 1, 1), _c(Color(1, 1, 1, 0.6)))
		"long":
			_fill(ci, PackedVector2Array([Vector2(6, -2), Vector2(5, -5), Vector2(1, -7), Vector2(-4, -6),
					Vector2(-7, -2), Vector2(-6, 3), Vector2(-3, -1), Vector2(0, -3), Vector2(3, -4)]), hair)
			ci.draw_rect(Rect2(-1, -6, 3, 1), _c(hair.lightened(0.25)))
			ci.draw_rect(Rect2(2, -4, 3, 1), _c(hair))                  # eyebrow


## Eyes and mouth by mood: normal, blinking, hurt (squeezed eye, open mouth, sweat drop),
## shouting (angry brow, open mouth) and knocked out (x_x).
## The face is seen from the side, so the mouth sits towards the front of the head (+x).
func _paint_face(ci: Node2D, skin: Color) -> void:
	var ink := _c(Color("18141c"))
	var face := _face if alive else "ko"
	match face:
		"ko":
			ci.draw_rect(Rect2(2, -2, 1, 1), ink)      # x_x
			ci.draw_rect(Rect2(4, -2, 1, 1), ink)
			ci.draw_rect(Rect2(3, -1, 1, 1), ink)
			ci.draw_rect(Rect2(2, 0, 1, 1), ink)
			ci.draw_rect(Rect2(4, 0, 1, 1), ink)
		"blink":
			ci.draw_rect(Rect2(2, -1, 3, 1), ink)
		"hurt":
			ci.draw_line(Vector2(2, -3), Vector2(4, -1.5), ink, 1.0)   # >_<
			ci.draw_line(Vector2(4, -1.5), Vector2(2, 0), ink, 1.0)
			ci.draw_rect(Rect2(-3, -7, 2, 3), _c(Color("8fd3ff")))   # sweat drop
			ci.draw_rect(Rect2(-3, -6, 1, 1), _c(Color.WHITE))
		"shout":
			ci.draw_rect(Rect2(2, -2, 2, 2), _c(Color.WHITE))
			ci.draw_rect(Rect2(3, -2, 1, 2), ink)
			ci.draw_line(Vector2(1.5, -4.5), Vector2(5, -2.5), ink, 1.0)  # angry brow
		"sting_back":
			# Eyes popping out of the head: a big white eye with a pinprick pupil, brow shot up.
			ci.draw_circle(Vector2(3.4, -1.8), 2.3, ink)
			ci.draw_circle(Vector2(3.4, -1.8), 1.7, _c(Color.WHITE))
			ci.draw_rect(Rect2(3.6, -2.2, 0.8, 0.8), ink)
			ci.draw_line(Vector2(1.8, -5.6), Vector2(5.2, -5.0), ink, 0.8)
		"sting_front":
			# Eyes squeezed shut and watering, brows crumpled.
			ci.draw_line(Vector2(1.8, -2.6), Vector2(4.6, -1.4), ink, 1.0)
			ci.draw_line(Vector2(1.8, -0.4), Vector2(4.6, -1.4), ink, 1.0)
			ci.draw_line(Vector2(1.6, -4.0), Vector2(4.6, -3.0), ink, 0.8)
			ci.draw_rect(Rect2(3, 0, 1, 2), _c(Color("8fd3ff")))     # a tear
			ci.draw_rect(Rect2(-3, -7, 2, 3), _c(Color("8fd3ff")))   # sweat drop
			ci.draw_rect(Rect2(-3, -6, 1, 1), _c(Color.WHITE))
		_:
			ci.draw_rect(Rect2(2, -2, 2, 2), _c(Color.WHITE))
			ci.draw_rect(Rect2(3, -2, 1, 2), ink)
			ci.draw_rect(Rect2(3, -2, 1, 1), _c(stats.eye_color.lightened(0.15)))   # iris
	_paint_mouth(ci, skin, face)


func _paint_mouth(ci: Node2D, skin: Color, face: String) -> void:
	var lip := Color("b8485a") if stats.hair_style == "long" else skin.darkened(0.5)
	var line := _c(lip)
	var inside := _c(Color("5a1e24"))
	match face:
		"ko":
			# A wobbly line with the tongue lolling out.
			ci.draw_polyline(PackedVector2Array([Vector2(2.4, 3.6), Vector2(3.3, 3.0), Vector2(4.2, 3.6),
					Vector2(5.1, 3.0), Vector2(5.8, 3.4)]), line, 0.8, true)
			ci.draw_circle(Vector2(4.4, 4.3), 0.9, _c(Color("ff7a8a")))
		"hurt":
			# A round "OW!"
			ci.draw_colored_polygon(_oval(Vector2(4.3, 3.6), 1.3, 1.6), inside)
			ci.draw_polyline(_oval(Vector2(4.3, 3.6), 1.3, 1.6, true), line, 0.6, true)
			ci.draw_circle(Vector2(4.3, 4.5), 0.6, _c(Color("e0606e")))   # tongue
		"sting_back":
			# A tall "YEOW!" with the tongue rattling.
			ci.draw_colored_polygon(_oval(Vector2(4.3, 3.9), 1.4, 2.3), inside)
			ci.draw_polyline(_oval(Vector2(4.3, 3.9), 1.4, 2.3, true), line, 0.6, true)
			ci.draw_circle(Vector2(4.3, 5.2), 0.7, _c(Color("e0606e")))
		"sting_front":
			# Teeth clenched in a wobbly grimace.
			ci.draw_rect(Rect2(2.2, 2.6, 4.0, 1.8), _c(Color.WHITE))
			ci.draw_polyline(PackedVector2Array([Vector2(2.2, 3.5), Vector2(3.2, 3.0), Vector2(4.2, 3.9),
					Vector2(5.2, 3.0), Vector2(6.2, 3.5)]), _c(Color("18141c")), 0.5, true)
			ci.draw_rect(Rect2(2.2, 2.6, 4.0, 1.8), line, false, 0.6)
		"shout":
			# A wide open yell, top teeth showing.
			var mouth := PackedVector2Array([Vector2(2.4, 2.0), Vector2(6.2, 1.6), Vector2(5.6, 4.4),
					Vector2(4.2, 5.0), Vector2(3.0, 4.4)])
			ci.draw_colored_polygon(mouth, inside)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(2.6, 2.0), Vector2(6.0, 1.7), Vector2(5.9, 2.6),
					Vector2(2.8, 2.8)]), _c(Color.WHITE))
			mouth.append(mouth[0])
			ci.draw_polyline(mouth, line, 0.6, true)
		_:
			# A friendly smile that curls up at the front.
			ci.draw_polyline(PackedVector2Array([Vector2(2.4, 2.9), Vector2(3.4, 3.6), Vector2(4.6, 3.6),
					Vector2(5.6, 2.8)]), line, 0.9, true)


## Points around an oval, closed (first point repeated) if `closed`.
func _oval(center: Vector2, rx: float, ry: float, closed := false) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 14:
		var a := TAU * i / 14.0
		points.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	if closed:
		points.append(points[0])
	return points


func _paint_sleeve(ci: Node2D) -> void:
	if _sprite_art(ci):
		return
	_paint_capsule(ci, stats.top_color)
	ci.draw_rect(Rect2(-1, -3, 1, 6), _c(stats.top_color.lightened(0.12)))
	if stats.outfit == "sweater":
		_paint_cable(ci, 0.5, -4, 4)


func _paint_forearm(ci: Node2D) -> void:
	if _sprite_art(ci):
		return
	var top := stats.top_color
	_fill(ci, PackedVector2Array([Vector2(-2, -5), Vector2(2, -5), Vector2(2, 2), Vector2(-2, 2)]), top)
	if stats.outfit == "sweater":
		_paint_cable(ci, 0.5, -4, 0)
	# A ribbed cuff at the wrist.
	ci.draw_rect(Rect2(-2, 1, 4, 2), _c(top.darkened(0.12)))
	ci.draw_rect(Rect2(-1, 1, 1, 2), _c(top.darkened(0.28)))
	ci.draw_rect(Rect2(1, 1, 1, 2), _c(top.darkened(0.28)))
	ci.draw_circle(Vector2(0, 4.5), 2.9, _c(OUTLINE))   # fist
	ci.draw_circle(Vector2(0, 4.5), 2.2, _c(stats.skin_color))
	ci.draw_rect(Rect2(1, 3, 1, 2), _c(stats.skin_color.darkened(0.2)))


## A twisted knit cable running down a sweater sleeve, from y `from` to `to`.
func _paint_cable(ci: Node2D, x: float, from: int, to: int) -> void:
	for y in range(from, to, 2):
		ci.draw_line(Vector2(x - 0.8, y), Vector2(x + 0.8, y + 1.4), _c(stats.top_accent), 0.7)


func _paint_thigh(ci: Node2D) -> void:
	if _sprite_art(ci):
		return
	_paint_capsule(ci, stats.pants_color)
	ci.draw_rect(Rect2(1, -3, 1, 6), _c(stats.pants_color.lightened(0.15)))


func _paint_shin(ci: Node2D) -> void:
	if _sprite_art(ci):
		return
	var pants := stats.pants_color
	var shoe := stats.shoe_color
	var accent := stats.shoe_accent
	_paint_capsule(ci, pants)
	ci.draw_rect(Rect2(1, -4, 1, 5), _c(pants.lightened(0.15)))
	if stats.outfit == "hoodie":
		ci.draw_rect(Rect2(-2, 0, 4, 2), _c(pants.darkened(0.22)))   # jogger cuff, gathered at the ankle
	match stats.shoe_style:
		"slip_on":
			# A low slip-on with a white sole.
			_fill(ci, PackedVector2Array([Vector2(-3, 3), Vector2(2, 3), Vector2(5, 5), Vector2(5, 7), Vector2(-3, 7)]),
					shoe)
			ci.draw_rect(Rect2(-2, 4, 3, 1), _c(shoe.lightened(0.18)))
			ci.draw_rect(Rect2(-2, 6, 7, 1), _c(accent))
		"light_up":
			# A chunky sneaker with glowing dots along the sole.
			_fill(ci, PackedVector2Array([Vector2(-3, 1), Vector2(2, 1), Vector2(5, 3), Vector2(6, 7), Vector2(-3, 7)]),
					shoe)
			ci.draw_rect(Rect2(0, 2, 2, 1), _c(shoe.lightened(0.45)))      # laces
			ci.draw_rect(Rect2(-2, 6, 8, 1), _c(shoe.darkened(0.3)))
			for x in [-2, 1, 4]:
				ci.draw_rect(Rect2(x, 5, 1, 1), _c(accent))
			ci.draw_rect(Rect2(-1, 3, 1, 1), _c(accent))
		_:
			# A sneaker with a light sole and a coloured patch on the side.
			_fill(ci, PackedVector2Array([Vector2(-3, 2), Vector2(2, 2), Vector2(5, 4), Vector2(5, 7), Vector2(-3, 7)]),
					shoe)
			ci.draw_rect(Rect2(0, 3, 2, 1), _c(shoe.lightened(0.5)))       # laces
			ci.draw_rect(Rect2(-2, 4, 2, 2), _c(accent))
			ci.draw_rect(Rect2(0, 5, 2, 1), _c(Color("3f7fe0")))
			ci.draw_rect(Rect2(-2, 6, 7, 1), _c(Color("ececf0")))


func _paint_shadow() -> void:
	_shadow.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.3))
	_shadow.draw_circle(Vector2.ZERO, 11.0, Color(0.1, 0.05, 0.1, 0.35))
	_shadow.draw_set_transform(Vector2.ZERO)


## A "P1" tag with a little arrow above the head, in the player's colour.
func _paint_marker() -> void:
	var font := SuburbArt.heading_font()
	var text := "P%d" % (player_index + 1)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	var at := Vector2(-width / 2.0, -5)
	_marker.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 3, OUTLINE)
	_marker.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, color)
	var arrow := PackedVector2Array([Vector2(-3, -2), Vector2(3, -2), Vector2(0, 1)])
	_marker.draw_colored_polygon(PackedVector2Array([Vector2(-4, -3), Vector2(4, -3), Vector2(0, 2)]), OUTLINE)
	_marker.draw_colored_polygon(arrow, color)
