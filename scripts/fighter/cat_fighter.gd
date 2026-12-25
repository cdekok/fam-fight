class_name CatFighter
extends Fighter
## Snowball: a kitten on four legs, built from the same active-ragdoll parts as the humans.
## The front legs use the arm names (UpperArmL/R, LowerArmL/R) and the hind legs the leg names, so weapons,
## hits, throws and towel snaps work unchanged. The torso lies flat, the head sits in front, a two-part tail behind.
## Attack = scratch: she rears up on her hind legs like a boxing kitten, shimmies the paw high, then swipes it down
## while the other paw bats away patty-cake style (the paws take turns). Kick = bite: the classic butt wiggle,
## crouched low with the rump shaking and the tail lashing, then a stretched-out pounce, jaws first.
## Turning around mirrors the whole rig about the torso (the head has to end up in front), see _mirror_rig().
##
## Colours from the .tres: skin_color = fur, hair_color = the grey head patch, top_accent = pink (ears, nose,
## toe beans), eye_color = her right eye (amber, seen facing right), shoe_accent = her left eye (blue, facing left).
##
## With stats.sprite_dir set she is drawn from pixel-art sprites (tools/art/gen_fighter_sprites.py): each part is
## a fill-only sprite plus a "<part>_ink" sprite, the silhouette grown by the outline, on the shared ink layer.
## The head has every face twice: head_<face> (amber eye, facing right) and head_<face>_blue (facing left).

const CAT_RIDE := 12.0          # torso centre -> ground while standing
const FRONT_X := 6.0            # shoulders, ahead of the torso centre (times facing)
const HIND_X := -6.0            # hips
const MOUTH := Vector2(5.5, 1.5)   # in the head's space, facing +x
const CAT_DUCK_RIDE := 0.7      # ducking: belly low, legs folded (a share of CAT_RIDE)
const CAT_LIE_RIDE := 0.42      # lying down: belly on the floor
const CAT_MOVES := {
	"scratch": {"windup": 0.08, "hold_end": 0.19, "total": 0.26, "cooldown": 0.02, "reach": 8.0,
			"damage": 1.0, "knockback": 0.3, "lift": 15.0, "snap": 260.0},
	# The wind-up is long enough to read the butt wiggle; the cooldown is shorter to keep the old rhythm.
	"bite": {"windup": 0.17, "hold_end": 0.31, "total": 0.42, "cooldown": 0.07, "reach": 0.0,
			"damage": 1.6, "knockback": 0.45, "lift": 25.0, "snap": 280.0},
}
## The snow tiger's bite (the CLOSE RELATIVE ultimate): the same pounce, but it hits much harder.
const TIGER_BITE := {"windup": 0.17, "hold_end": 0.31, "total": 0.42, "cooldown": 0.07, "reach": 0.0,
		"damage": 2.1, "knockback": 0.7, "lift": 60.0, "snap": 340.0}
## Holding the bite button as a tiger bite lands latches on: the maul. She hangs on and shakes the victim,
## a bite every MAUL_TICK, until the button is let go (or MAUL_MAX runs out), then flings them away.
const MAUL_MAX := 1.2
const MAUL_TICK := 0.2
const MAUL_TICK_DAMAGE := 1.8
const MAUL_TOSS_DAMAGE := 6.0
const MAUL_TOSS := Vector2(560.0, -300.0)
const MAUL_BREAK_DISTANCE := 70.0   # pulled this far apart (a wall, a ride...) and she lets go
const MAUL_WORDS := ["GRRR!", "RRRAWR!", "SHAKE!", "GNASH!"]
## Water! A few droplets soak her, and she shoots off hissing, away from the stream, puffed up like a toilet brush.
const WATER_DROPS := 5.0
const WATER_JUMP := 370.0
const WATER_FLEE := 190.0
const WATER_STUN := 0.45
const PUFF_TIME := 1.2
const WATER_WORDS := ["KSSSS!", "MRROWR!", "NEE! WATER!"]
const ICE := Color("8fd8ff")
const SCRATCH_WORDS := ["SCRATCH!", "SWIPE!", "MRROW!"]
const BITE_WORDS := ["CHOMP!", "NOM!", "CRUNCH!"]
const TIGER_WORDS := ["RAWR!", "MAUL!", "GRRR!"]
const WIGGLE_SPEED := 55.0      # the butt wiggle before a pounce (radians per second)

var _rig_facing := 1
var _joint_specs: Array = []   # [joint, body a, body b, anchor in a's local space]
var _tail_phase := 0.0
var _claws_out := false
var _puff_time := 0.0          # > 0: fur on end (water!)
var _inks: Array[Node2D] = []
var _blue_faces := {}   # face -> head texture with her blue eye (seen facing left); empty: same as _sprite_faces
var _maul_victim: Fighter = null   # latched on (the tiger's held bite)
var _maul_t := 0.0
var _maul_tick := 0.0
var _bite_target: Fighter = null    # the fighter the bite is landing on right now (for the maul)


# --- Body ---------------------------------------------------------------------

func _build_body() -> void:
	var s := _s
	var f := float(facing)
	_rig_facing = facing
	torso = _add_part("Torso", _capsule(4.5 * s, 19.0 * s), 1.2, Vector2.ZERO, _paint_cat_body, 0)
	(torso.get_child(0) as CollisionShape2D).rotation = PI / 2.0   # lying flat
	var head := _add_part("Head", _circle(5.2 * s), 0.35, Vector2(f * 11.0, -4.0) * s, _paint_cat_head, 3)
	_cat_join(torso, head, Vector2(f * 8.0, -2.5) * s)

	for side: String in ["L", "R"]:
		var back := side == "L"   # the far legs are drawn darker, behind the body
		var z := -1 if back else 2
		var upper_front := _add_part("UpperArm" + side, _capsule(1.8 * s, 7.5 * s), 0.14, Vector2(f * FRONT_X, 4.75) * s,
				_paint_cat_leg, z, back)
		var lower_front := _add_part("LowerArm" + side, _capsule(1.7 * s, 7.0 * s), 0.12, Vector2(f * FRONT_X, 10.0) * s,
				_paint_cat_paw, z, back)
		_cat_join(torso, upper_front, Vector2(f * FRONT_X, 1.5) * s)
		_cat_join(upper_front, lower_front, Vector2(f * FRONT_X, 7.5) * s)
		var upper_hind := _add_part("UpperLeg" + side, _capsule(2.4 * s, 8.5 * s), 0.18, Vector2(f * HIND_X, 4.5) * s,
				_paint_cat_thigh, z if back else 1, back)
		var lower_hind := _add_part("LowerLeg" + side, _capsule(1.7 * s, 7.5 * s), 0.12, Vector2(f * HIND_X, 10.5) * s,
				_paint_cat_paw, z if back else 1, back)
		_cat_join(torso, upper_hind, Vector2(f * HIND_X, 1.0) * s)
		_cat_join(upper_hind, lower_hind, Vector2(f * HIND_X, 8.0) * s)
		_hitboxes["Arm" + side] = _add_hitbox(lower_front, Vector2(0, 3) * s, 4.0)

	# The tail starts pointing straight up (rotation PI: its +y runs from the base to the tip).
	var previous := torso
	var base := Vector2(f * -8.5, -2.0) * s
	for i in 2:
		var tail := _add_part("Tail%d" % (i + 1), _capsule(1.6 * s, 8.0 * s), 0.08, base + Vector2(0, -4.0) * s,
				_paint_cat_tail, -1)
		tail.rotation = PI
		tail.collision_layer = 0          # only the level: hits and other fighters pass through it
		tail.collision_mask = WORLD_LAYER
		_cat_join(previous, tail, base)
		previous = tail
		base += Vector2(0, -8.0) * s

	_hitboxes["Bite"] = _add_hitbox(head, Vector2(f * MOUTH.x, MOUTH.y) * s, 4.5)
	# One shared outline: every part but the head draws its silhouette in ink on a layer under all the fur,
	# so the body, legs and tail read as one furry shape instead of outlined sticks.
	for part_name: String in parts:
		if part_name == "Head":
			continue
		var art: Node2D = parts[part_name].get_node("Art")
		var kind := "tail"
		for prefix: String in ["Torso", "UpperArm", "UpperLeg", "LowerArm", "LowerLeg"]:
			if part_name.begins_with(prefix):
				kind = {"Torso": "body", "UpperArm": "leg", "UpperLeg": "thigh"}.get(prefix, "paw")
		art.set_meta("cat_part", kind)
		var ink := Node2D.new()
		ink.name = "Ink"
		ink.z_as_relative = false
		ink.z_index = -2   # above the level art (-4) and shadows (-3), below all the fur (>= -1)
		ink.draw.connect(_paint_ink.bind(ink, art))
		art.add_child(ink)
		_inks.append(ink)
		if art.has_meta("sprite"):
			var sprite := _ink_sprite(SPRITE_FILES[part_name.trim_suffix("L").trim_suffix("R")])
			ink.add_child(sprite)
			ink.set_meta("sprite", sprite)
	_load_blue_faces()
	_no_self_collisions()
	_build_overlays()
	for side: String in ["L", "R"]:
		var paw: RigidBody2D = parts["LowerArm" + side]
		_add_trail("Arm" + side, func() -> Vector2: return paw.to_global(Vector2(0, 3) * _s), 3.5)
	_add_trail("Bite", _mouth, 4.0)


func _standing_height(body_scale: float) -> float:
	return CAT_RIDE * body_scale


func _duck_ride() -> float:
	return CAT_DUCK_RIDE


func _lie_ride() -> float:
	return CAT_LIE_RIDE


func _reset_body() -> void:
	_maul_victim = null
	_joint_specs = []
	_inks = []
	_claws_out = false
	_sprite_faces = {}
	_blue_faces = {}


## The ink under a sprite part: its silhouette grown by the outline width, drawn with the fur's material
## (so it flashes and greys out with the rest of her).
func _ink_sprite(file: String) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = load(stats.sprite_dir.path_join(file + "_ink.png"))
	sprite.scale = Vector2.ONE / SPRITE_DENSITY
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.material = _sprite_material
	return sprite


func _load_blue_faces() -> void:
	if stats.sprite_dir == "":
		return
	for face: String in _sprite_faces:
		var path := stats.sprite_dir.path_join("head_%s_blue.png" % face)
		if ResourceLoader.exists(path):
			_blue_faces[face] = load(path)


func _cat_join(a: RigidBody2D, b: RigidBody2D, at: Vector2) -> void:
	var joint := _join(a, b, at)
	_joint_specs.append([joint, a, b, a.to_local(to_global(at))])


func _mouth() -> Vector2:
	return (parts["Head"] as RigidBody2D).to_global(Vector2(facing * MOUTH.x, MOUTH.y) * _s)


## Turn around: mirror every part about the vertical line through the torso, then pin the joints again
## (their anchors are stored in each body's own space, which the mirror flips). Velocities are kept,
## so a running cat that turns keeps its momentum.
func _mirror_rig() -> void:
	_rig_facing = facing
	var c := torso.global_position
	var world := Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2(2.0 * c.x, 0.0))
	var flip := Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2.ZERO)
	for part: RigidBody2D in parts.values():
		var t: Transform2D = world * part.global_transform * flip
		part.global_transform = t
		PhysicsServer2D.body_set_state(part.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, t)
		part.angular_velocity = -part.angular_velocity
		for child in part.get_children():
			if child is Area2D:
				for shape: Node2D in child.get_children():
					shape.position.x = -shape.position.x
	var specs := _joint_specs
	_joint_specs = []
	for spec: Array in specs:
		var old: PinJoint2D = spec[0]
		remove_child(old)
		old.free()
		var a: RigidBody2D = spec[1]
		var anchor: Vector2 = spec[3]
		_cat_join(a, spec[2], to_local(a.to_global(Vector2(-anchor.x, anchor.y))))
	(parts["Head"].get_node("Art") as Node2D).queue_redraw()   # the other eye colour


# --- Control --------------------------------------------------------------------

func _apply_balance() -> void:
	if facing != _rig_facing and alive:
		_mirror_rig()
	_hold_up()
	# Level while standing; nose up on the way up and down on the way down in the air.
	var tilt := 0.0 if grounded else facing * clampf(torso.linear_velocity.y / 1200.0, -0.35, 0.35)
	var gain := 0.35 * stiffness
	var t := _attack_elapsed
	if _move_name == "scratch":
		# Rear right up on the hind legs to wind up, then come down into the swipe.
		tilt = -facing * (0.6 if t < CAT_MOVES.scratch.windup else 0.2)
		gain = 0.6 * stiffness
	elif _move_name == "bite":
		if t < CAT_MOVES.bite.windup:
			tilt = facing * (0.18 + 0.14 * sin(t * WIGGLE_SPEED))   # nose down, rump up and wiggling
			gain = 0.7 * stiffness
		elif t < CAT_MOVES.bite.hold_end:
			tilt = -facing * 0.08   # flying flat out, nose first
		else:
			tilt = facing * 0.15
	if _maul_victim:
		tilt = facing * (0.25 + 0.12 * sin(_maul_t * 38.0 + 1.0))   # dug in, the whole body yanking
		gain = 0.7 * stiffness
	if _sting_time > 0.0 and alive:
		# Butt: the rump jumps up. Groin: hunched, the back arched.
		tilt = facing * 0.35 * (1.0 - _sting_k()) if not _sting_front else -facing * 0.2
		gain = 0.35
	_drive(torso, tilt, 18.0, gain)
	if _strum_time > 0.0 and alive:
		_drive(torso, _strum_sway(), 45.0, 0.85)


## Pose angles as in Fighter: 0 = hanging straight down, positive = toward the facing direction.
## Standing legs point at the ground (not along the tilted torso), so the cat can rear up and still stand.
## The cat trots on its own rhythm (see _apply_pose), so it keeps a level ride.
func _walk_bob() -> float:
	if not grounded or posture != Posture.STAND:
		return 0.0
	var t := _attack_elapsed
	if _move_name == "bite" and t < CAT_MOVES.bite.windup:
		# Sink into the crouch, the body bouncing a little with each wiggle.
		var sink := clampf(t / 0.05, 0.0, 1.0)
		return -CAT_RIDE * _s * (0.3 * sink + 0.04 * sin(t * WIGGLE_SPEED * 2.0))
	if _move_name == "scratch" and t < CAT_MOVES.scratch.hold_end:
		return 2.5 * _s   # up on tiptoes
	return 0.0


func _apply_pose(delta: float) -> void:
	var speed := absf(torso.linear_velocity.x)
	if grounded and speed > 15.0:
		_walk_phase += delta * speed * 0.16
		var step := int(_walk_phase / PI)
		if step != _step_index:
			_step_index = step
			if speed > 80.0:
				Audio.play_at("step", _feet(), -22.0, 1.5, 0.12)
	var pose := {}
	if grounded:
		var amount := clampf(speed / 120.0, 0.0, 1.0)
		for side: String in ["L", "R"]:
			# A diagonal gait: front left moves with hind right.
			var front_phase := _walk_phase + (0.0 if side == "L" else PI)
			var hind_phase := front_phase + PI
			pose["UpperArm" + side] = 0.05 + 0.55 * sin(front_phase) * amount
			pose["LowerArm" + side] = -0.8 * maxf(0.0, cos(front_phase)) * amount
			pose["UpperLeg" + side] = 0.35 + 0.5 * sin(hind_phase) * amount
			pose["LowerLeg" + side] = -0.75 - 0.4 * maxf(0.0, cos(hind_phase)) * amount
	elif torso.linear_velocity.y < 0.0:
		for side: String in ["L", "R"]:   # the leap: front paws reaching ahead, hind legs pushing off
			pose["UpperArm" + side] = 1.25 + (0.1 if side == "L" else 0.0)
			pose["LowerArm" + side] = -0.2
			pose["UpperLeg" + side] = -0.8 - (0.1 if side == "L" else 0.0)
			pose["LowerLeg" + side] = 0.1
	else:
		for side: String in ["L", "R"]:   # falling: all four paws reach down to land
			pose["UpperArm" + side] = 0.5
			pose["LowerArm" + side] = -0.2
			pose["UpperLeg" + side] = 0.1
			pose["LowerLeg" + side] = -0.5
	var overrides := {}
	if _move_name != "":
		_attack_pose(overrides)
	if _maul_victim:
		_maul_pose(overrides)
	if weapon:
		var arm := weapon.arm_pose()
		overrides["UpperArmR"] = [arm.x, arm.z]
		overrides["LowerArmR"] = [arm.y, arm.z]
	if blocking:
		# Guard up: front paws raised to bat hits away, hind legs crouched.
		for side: String in ["L", "R"]:
			if side == "R" and weapon:
				continue
			overrides["UpperArm" + side] = [2.2 + (0.15 if side == "L" else 0.0), 35.0]
			overrides["LowerArm" + side] = [0.7, 35.0]
	if posture == Posture.DUCK:
		# Crouched low like she's about to pounce: all four legs folded under.
		for side: String in ["L", "R"]:
			overrides["UpperArm" + side] = [0.9, 30.0]
			overrides["LowerArm" + side] = [-1.8, 30.0]
			overrides["UpperLeg" + side] = [1.2, 30.0]
			overrides["LowerLeg" + side] = [-2.4, 30.0]
	elif posture == Posture.LIE:
		# Loafing: front paws stretched out ahead, hind legs tucked in.
		for side: String in ["L", "R"]:
			if not (side == "R" and weapon):
				overrides["UpperArm" + side] = [1.45 + (0.05 if side == "L" else 0.0), 22.0]
				overrides["LowerArm" + side] = [0.0, 22.0]
			overrides["UpperLeg" + side] = [1.4, 22.0]
			overrides["LowerLeg" + side] = [-2.6, 22.0]
	if ultimate and ultimate.is_running():
		overrides.merge(ultimate.pose_overrides(), true)
	if ride and alive and not ride is Sled:   # (the sled's pose is a person's; the playground's rides fit a cat too)
		overrides.merge(ride.pose_overrides(self), true)
	for part_name: String in overrides:
		pose[part_name] = overrides[part_name][0]

	var base := torso.global_rotation
	var leg_base := base * 0.3 if grounded else base
	for side: String in ["L", "R"]:
		for limb: String in ["Arm", "Leg"]:
			var upper_name := "Upper" + limb + side
			var gain := 25.0
			var blend := 0.5 * stiffness
			if overrides.has(upper_name):
				gain = overrides[upper_name][1]
				blend = stiffness
			var upper_target := leg_base - facing * float(pose[upper_name])
			_drive(parts[upper_name], upper_target, gain, blend)
			_drive(parts["Lower" + limb + side], upper_target - facing * float(pose["Lower" + limb + side]), gain, blend)

	# The head: pulled back to wind up a bite, then snapped forward; a little bob while trotting.
	var nod := sin(_walk_phase * 2.0) * 0.06 * clampf(speed / 120.0, 0.0, 1.0)
	var head_gain := 18.0
	var head_blend := 0.4 * stiffness
	if _move_name == "bite":
		if _attack_elapsed < CAT_MOVES.bite.windup:
			nod = -0.35 + 0.1 * sin(_attack_elapsed * WIGGLE_SPEED)   # eyes locked on, head low and level
		else:
			nod = 0.35
		head_gain = 40.0
		head_blend = stiffness
	if _maul_victim:
		nod = 0.3 + 0.55 * sin(_maul_t * 38.0)   # jaws clamped, thrashing the head side to side
		head_gain = 60.0
		head_blend = stiffness
	elif _move_name == "scratch":
		nod = -0.25 if _attack_elapsed < CAT_MOVES.scratch.windup else 0.3   # leaning into the swipe
		head_gain = 30.0
		head_blend = 0.8 * stiffness
	_drive(parts["Head"], base * 0.5 + facing * nod, head_gain, head_blend)

	# The tail curls up behind with a lazy sway, streams back in the air and sticks straight up when startled.
	_tail_phase += delta * (2.0 + speed / 40.0)
	var sway := sin(_tail_phase)
	var up := -2.5 + 0.15 * sway
	var curl := 0.5 + 0.3 * sin(_tail_phase * 1.3)
	if not grounded:
		up = -1.9
		curl = 0.1
	if stun_time > 0.0 or _sting_time > 0.0:
		up = -3.0 + 0.1 * sway
		curl = 0.0
	var tail_gain := 12.0
	if _move_name == "bite" and _attack_elapsed < CAT_MOVES.bite.windup:
		up = -2.2 + 0.7 * sin(_attack_elapsed * WIGGLE_SPEED * 0.5)   # lashing side to side
		curl = 0.4
		tail_gain = 30.0
	elif _move_name == "bite":
		up = -1.6   # streaming out behind the pounce
		curl = 0.0
	elif _maul_victim:
		up = -2.0 + 0.6 * sin(_maul_t * 19.0)   # lashing hard
		curl = 0.3
		tail_gain = 35.0
	elif _move_name == "scratch":
		up = -3.0 + 0.12 * sin(_attack_elapsed * 70.0)   # bristling straight up, quivering
		curl = 0.0
		tail_gain = 30.0
	var tail_target := base - facing * up
	for tail_name: String in ["Tail1", "Tail2"]:
		(parts[tail_name] as RigidBody2D).gravity_scale = 1.0 - stiffness   # holds itself up, limp when knocked out
	_drive(parts["Tail1"], tail_target, tail_gain, 0.5 * stiffness)
	_drive(parts["Tail2"], tail_target + facing * curl, tail_gain * 0.85, 0.4 * stiffness)

	if _sting_time > 0.0 and alive:
		_apply_cat_sting(base)
	if _strum_time > 0.0 and alive:
		# All four legs locked straight and the tail sticking straight up, bristling.
		_apply_strum_pose(base)
		_drive(parts["Tail1"], base, 40.0, 0.8)
		_drive(parts["Tail2"], base, 40.0, 0.8)
	if _frozen_time > 0.0 and alive:
		_hold_frozen_pose()


## The legs during a scratch or a bite, as pose overrides (angle, gain).
func _attack_pose(overrides: Dictionary) -> void:
	var t := _attack_elapsed
	if _move_name == "scratch":
		var move: Dictionary = CAT_MOVES.scratch
		var other := "ArmL" if _attack_limb == "ArmR" else "ArmR"
		if t < move.windup:
			# Up like a boxing kitten: the striking paw high with a little shimmy, the other one up in guard.
			overrides["Upper" + _attack_limb] = [2.95 + 0.18 * sin(t * 90.0), 45.0]
			overrides["Lower" + _attack_limb] = [0.8, 45.0]
			overrides["Upper" + other] = [2.1, 35.0]
			overrides["Lower" + other] = [1.0, 35.0]
		elif t < move.hold_end:
			# The big swipe down and out, while the other paw bats away patty-cake style.
			var k := (t - float(move.windup)) / float(move.hold_end - move.windup)
			overrides["Upper" + _attack_limb] = [PI / 2.0 + _aim_angle - 0.35, 55.0]
			overrides["Lower" + _attack_limb] = [0.05, 55.0]
			overrides["Upper" + other] = [1.9 + 0.6 * sin(k * TAU * 2.0), 50.0]
			overrides["Lower" + other] = [0.6 + 0.4 * cos(k * TAU * 2.0), 50.0]
		if t < move.hold_end:
			for side: String in ["L", "R"]:   # standing tall on the hind legs
				overrides["UpperLeg" + side] = [0.6, 30.0]
				overrides["LowerLeg" + side] = [-0.5, 30.0]
	elif _move_name == "bite":
		var move: Dictionary = CAT_MOVES.bite
		if t < move.windup:
			# Pounce crouch: front legs folded flat, the hind feet treading in turn to shake the rump.
			var i := 0.0
			for side: String in ["L", "R"]:
				overrides["UpperArm" + side] = [1.0, 35.0]
				overrides["LowerArm" + side] = [-1.9, 35.0]
				var tread := sin(t * WIGGLE_SPEED + i * PI)
				overrides["UpperLeg" + side] = [0.7 + 0.25 * tread, 40.0]
				overrides["LowerLeg" + side] = [-1.3 - 0.3 * tread, 40.0]
				i += 1.0
		elif t < move.hold_end:
			# Superman pounce: front paws reaching for the face, hind legs stretched out behind.
			for side: String in ["L", "R"]:
				var spread := 0.15 if side == "L" else 0.0
				overrides["UpperArm" + side] = [1.75 + spread, 45.0]
				overrides["LowerArm" + side] = [0.2, 45.0]
				overrides["UpperLeg" + side] = [-1.25 - spread, 40.0]
				overrides["LowerLeg" + side] = [0.25, 40.0]


## After a towel snap all four legs scrabble at the air, cartoon style, and the head flies back (butt)
## or hangs (groin).
func _apply_cat_sting(base: float) -> void:
	var k := _sting_k()
	var phase := k * 34.0
	var i := 0
	for limb: String in ["ArmL", "ArmR", "LegL", "LegR"]:
		var s := sin(phase + i * PI / 2.0)
		var upper := base - facing * ((0.6 if limb.begins_with("Arm") else -0.2) + 0.7 * s)
		_drive(parts["Upper" + limb], upper, 30.0, 0.55)
		_drive(parts["Lower" + limb], upper - facing * 0.4 * maxf(0.0, s), 30.0, 0.55)
		i += 1
	_drive(parts["Head"], base - facing * (0.5 if not _sting_front else -0.4), 18.0, 0.45)


func _drops_to_soak() -> float:
	return WATER_DROPS


## (The snow tiger is far too grand to care, and she can't jump off a ride.)
func _get_soaked() -> void:
	super()
	if ride or (ultimate and ultimate.is_running()):
		return
	_puff_time = PUFF_TIME
	drop_weapon()
	_move_name = ""
	_attack_elapsed = -1.0
	stun_time = maxf(stun_time, WATER_STUN)
	_stun_floor = STING_STIFFNESS
	stiffness = minf(stiffness, STING_STIFFNESS)
	launch_up(WATER_JUMP)
	for part: RigidBody2D in parts.values():
		part.linear_velocity.x = _spray_dir * WATER_FLEE
	_set_face("hurt", PUFF_TIME)
	hush_voice(0.5)
	Audio.play_at("hiss", torso.global_position, 0.0, 1.15)
	Audio.play_at("boing", torso.global_position, -10.0, 1.4)
	Vfx.comic_word(get_parent(), face_point() + Vector2(0, -22), WATER_WORDS.pick_random(), stats.top_accent, true)


## How far her fur stands on end, 0..1 (Puppet3D): up at once, settling slowly.
func puff() -> float:
	return clampf(_puff_time / (PUFF_TIME * 0.6), 0.0, 1.0) if alive else 0.0


# --- Moves --------------------------------------------------------------------

func _start_move(move_name: String, vertical: float) -> void:
	if _maul_victim:
		return   # busy chewing
	var was := _move_name
	super({"punch": "scratch", "kick": "bite"}.get(move_name, move_name), vertical)
	if _move_name != "" and was == "":
		_set_face("angry", float(CAT_MOVES[_move_name].windup))   # narrowed hunter's eyes, then the open-mouthed strike


func _move_data(move_name: String) -> Dictionary:
	if move_name == "bite" and _tiger():
		return TIGER_BITE
	return CAT_MOVES[move_name]


func _pick_attack_limb(move_name: String) -> String:
	if move_name == "bite":
		return "Bite"
	_last_punch_arm = "R" if _last_punch_arm == "L" else "L"
	return "Arm" + _last_punch_arm


## Scratches and bites go straight ahead (or up/down with the stick); no belly-high kick aim.
func set_aim(vertical: float, _move_name_unused := "punch") -> void:
	super(vertical, "punch")


func _on_strike(move: Dictionary) -> void:
	_set_face("shout", 0.2)
	if _move_name != "bite":
		super(move)
		return
	# Pounce: the head snaps out and the body throws itself after it in a little hop, kicking up dust.
	var head: RigidBody2D = parts["Head"]
	head.apply_central_impulse(aim_dir() * head.mass * float(move.snap))
	if _tiger():
		# The tiger's lunge: longer and lower, with a gust of snow off the back paws and an afterimage.
		Vfx.afterimage(get_parent(), self, Color(ICE, 0.7))
		Vfx.sparks(get_parent(), _feet(), Color("e8f6ff"), 6, 120.0, Vector2(-facing, -0.5))
		Audio.play_at("roar", torso.global_position, -14.0, 1.5, 0.1)
	if grounded:
		var lunge := 165.0 if _tiger() else 125.0
		torso.apply_central_impulse((aim_dir() * lunge + Vector2(0, -55.0)) * _total_mass)
		Vfx.dust(get_parent(), _feet() - Vector2(facing * 8.0, 0) * _s, 3, 0.6)
		Audio.play_at("boing", torso.global_position, -16.0, 1.6, 0.1)
	else:
		torso.apply_central_impulse(aim_dir() * _total_mass * 70.0)


func _limb_tip() -> Vector2:
	if _attack_limb == "Bite":
		return _mouth()
	return (parts["Lower" + _attack_limb] as RigidBody2D).to_global(Vector2(0, 3) * _s)


func _limb_extended(reach: float) -> bool:
	if _attack_limb == "Bite":
		return true   # the bite counts for its whole strike window
	var joint: Vector2 = (parts["Upper" + _attack_limb] as RigidBody2D).to_global(Vector2(0, -3.75) * _s)
	return joint.distance_to(_limb_tip()) >= reach * _s


func _swing_sound(move_name: String) -> String:
	return "hiss" if move_name == "bite" else "swipe"


## Remember who the bite is landing on: the hit effects start the maul on them.
func _land_hit(other: Fighter, body: RigidBody2D, move: Dictionary) -> void:
	_bite_target = other if _move_name == "bite" else null
	super(other, body, move)
	_bite_target = null


func _hit_sound() -> String:
	return "bite" if _move_name == "bite" else "scratch"


func _hit_word(finisher: bool) -> String:
	if _tiger() and finisher:
		return TIGER_WORDS.pick_random()
	return (BITE_WORDS if _move_name == "bite" else SCRATCH_WORDS).pick_random()


func _on_hit_fx(at: Vector2, finisher: bool) -> void:
	var parent := get_parent()
	if _move_name == "bite" and _tiger():
		# The tiger's bite: big icy fangs, a frost burst and a proper jolt.
		Vfx.fangs(parent, at, ICE, aim_dir(), 1.6 if finisher else 1.25)
		Vfx.smoke(parent, at, 5, Color("eef8ff"))
		Vfx.fur(parent, at, aim_dir(), 4)
		hit_landed.emit(1.6 if finisher else 1.0, at, ICE)
		Audio.play_at("crack", at, -8.0, 1.3)
		if _bite_target and _bite_target.alive and Input.is_action_pressed(_act("kick")):
			_start_maul(_bite_target)
		elif not finisher:
			Vfx.comic_word(parent, at + Vector2(0, -8), "CHOMP!", ICE, true)
	elif _move_name == "bite":
		Vfx.chomp(parent, at, stats.vfx_color, aim_dir(), 1.4 if finisher else 1.0)
		Vfx.sparks(parent, at, Color.WHITE, 3 if not finisher else 7, 110.0, aim_dir())
	else:
		Vfx.claws(parent, at, stats.vfx_color, aim_dir())
		if finisher:   # a crossed second rake: a proper cartoon scratch mark
			Vfx.claws(parent, at + Vector2(facing * 4.0, -3.0), stats.vfx_color.lightened(0.3), -aim_dir())
		Vfx.fur(parent, at, aim_dir(), 3 if not finisher else 6)


# --- The maul (the tiger's held bite) ---------------------------------------------

func _update_attack(delta: float) -> void:
	super(delta)
	if _maul_victim:
		_update_maul(delta)


func _start_maul(victim: Fighter) -> void:
	_maul_victim = victim
	_maul_t = 0.0
	_maul_tick = MAUL_TICK
	_combo_count = 0
	ignore_collisions_with(victim, MAUL_MAX + 0.4)   # her body overlaps theirs while she hangs on
	if victim.ride and is_instance_valid(victim.ride):
		victim.ride.unseat(victim)
	for p: RigidBody2D in victim.parts.values():
		p.linear_velocity *= 0.2   # caught: the bite's knockback doesn't carry them off
	victim.daze(MAUL_MAX)
	Vfx.comic_word(get_parent(), _mouth() + Vector2(0, -14), "MAUL!", ICE, true)
	Audio.play_at("roar", torso.global_position, -4.0, 1.1)


func _update_maul(delta: float) -> void:
	var v := _maul_victim
	_maul_t += delta
	var holding := Input.is_action_pressed(_act("kick"))
	var lost := not is_instance_valid(v) or not v.alive or v.invulnerable or v.torso == null \
			or not alive or not _tiger() or stun_time > 0.0 or stiffness < 0.5 \
			or _mouth().distance_to(v.torso.global_position) > MAUL_BREAK_DISTANCE * _s
	if lost:
		_end_maul(false)
		return
	if not holding or _maul_t >= MAUL_MAX:
		_end_maul(true)
		return
	if _move_name != "":     # the pounce is over: the maul has the body now
		(_trails[_attack_limb] as SwingTrail).emitting = false
	_move_name = ""
	_attack_elapsed = -1.0
	_attack_cooldown = maxf(_attack_cooldown, 0.1)
	# Keep facing them and hang on: her mouth is pulled onto their torso, riding along with them.
	var dx := v.torso.global_position.x - torso.global_position.x
	if absf(dx) > 2.0:
		facing = 1 if dx > 0.0 else -1
	var grip := v.torso.global_position + Vector2(0, -2.0 * _s)
	var pull := (grip - _mouth()) * 16.0
	torso.linear_velocity = v.torso.linear_velocity + pull.limit_length(400.0)
	(parts["Head"] as RigidBody2D).linear_velocity += pull.limit_length(300.0) * 0.3
	# They're held helpless and limp-ish while she shakes them.
	v.stun_time = maxf(v.stun_time, 0.3)
	v._stun_floor = minf(v._stun_floor, 0.3)
	v.stiffness = minf(v.stiffness, 0.3)
	for p: RigidBody2D in v.parts.values():
		p.linear_velocity *= 0.9
	# A bite and a yank every tick.
	_maul_tick -= delta
	if _maul_tick <= 0.0:
		_maul_tick = MAUL_TICK
		_maul_bite(v)


func _maul_bite(v: Fighter) -> void:
	var parent := get_parent()
	var at := v.torso.global_position
	var side := 1.0 if int(_maul_t / MAUL_TICK) % 2 == 0 else -1.0
	v.take_hit(MAUL_TICK_DAMAGE, Vector2(side * 90.0, -60.0), v.torso, false, self, Guard.NONE)
	_set_face("shout", 0.2)
	Vfx.chomp(parent, at + Vector2(randf_range(-4, 4), randf_range(-4, 4)), ICE, Vector2(facing, 0), 0.8)
	Vfx.sparks(parent, at, Color("e8f6ff"), 4, 140.0, Vector2(side, -0.6))
	Vfx.fur(parent, at, Vector2(side, 0), 2)
	hit_landed.emit(0.35, at, ICE)
	Audio.play_at("bite", at, -6.0, randf_range(0.8, 1.05))
	if randf() < 0.3:
		Vfx.comic_word(parent, at + Vector2(randf_range(-10, 10), -16), MAUL_WORDS.pick_random(),
				ICE.lightened(0.3), false)


## Let go. Released on purpose (the button, or the time ran out): a big shake-and-fling to finish it.
func _end_maul(toss: bool) -> void:
	var v := _maul_victim
	_maul_victim = null
	_attack_cooldown = maxf(_attack_cooldown, 0.3)
	if not toss or not is_instance_valid(v) or not v.alive or v.torso == null:
		return
	var at := v.torso.global_position
	var kb := Vector2(MAUL_TOSS.x * facing, MAUL_TOSS.y)
	if v.take_hit(MAUL_TOSS_DAMAGE, kb, v.torso, true, self, Guard.NONE):
		return
	v.daze(1.0)
	var parent := get_parent()
	Vfx.fangs(parent, at, ICE, Vector2(facing, 0), 1.9)
	Vfx.smoke(parent, at, 10, Color("eef8ff"))
	Vfx.shockwave(parent, at, 1.2)
	Vfx.comic_word(parent, at + Vector2(0, -10), TIGER_WORDS.pick_random(), ICE, true)
	hit_landed.emit(3.0, at, ICE)
	Audio.play_at("punch_heavy", at)
	Audio.play_at("roar", torso.global_position, -2.0, 0.9)
	_set_face("shout", 0.5)
	var head: RigidBody2D = parts["Head"]
	head.apply_central_impulse(Vector2(facing * 200.0, -120.0) * head.mass)


## While mauling: front paws wrapped around the victim, hind legs dug in and kicking.
func _maul_pose(overrides: Dictionary) -> void:
	var kick := sin(_maul_t * 30.0)
	for side: String in ["L", "R"]:
		var sgn := 1.0 if side == "L" else -1.0
		overrides["UpperArm" + side] = [1.9 + 0.25 * sgn * kick, 50.0]
		overrides["LowerArm" + side] = [-0.9, 50.0]
		overrides["UpperLeg" + side] = [0.5 + 0.35 * sgn * kick, 40.0]
		overrides["LowerLeg" + side] = [-1.1, 40.0]


func hand_offset() -> Vector2:
	return Vector2(0, 3) * _s


## On her back, whoever it is.
func carry_offset() -> Vector2:
	return Vector2(facing * 3.0, -11.0 * _s - 8.0 * _s * (head_boost - 1.0))


## Belly up, paws in the air.
func carried_angle() -> float:
	return PI


func face_radius() -> float:
	return 8.0 * _s * head_boost


func _head_lift() -> Vector2:
	return Vector2(facing * 0.4, -0.8) * (head_boost - 1.0) * 5.2 * _s


## The groin is under the belly, between the hind legs; the butt is the rump at the back.
func pelvis_point(front: bool) -> Vector2:
	return torso.to_global((Vector2(-facing * 4.0, 4.0) if front else Vector2(-facing * 9.0, -0.5)) * _s)


func _marker_offset() -> Vector2:
	return Vector2(0, -16) * _s


func _update_visuals(delta: float) -> void:
	super(delta)
	_puff_time -= delta
	var claws := _move_name == "scratch"
	if claws != _claws_out:
		_claws_out = claws
		for side: String in ["L", "R"]:
			(parts["LowerArm" + side].get_node("Art") as Node2D).queue_redraw()


# --- Art ------------------------------------------------------------------------
# Drawn facing +x, like the humans; Fighter flips the Art nodes with `facing`.

## The fur silhouette of a body part, in its art space: a list of polygons (the ink layer draws them fattened).
## Limbs and tail segments are drawn a little longer than their physics shape, so they overlap at the joints.
func _silhouette(art: Node2D) -> Array[PackedVector2Array]:
	var kind: String = art.get_meta("cat_part", "")
	var shape: Shape2D = art.get_meta("art_shape")
	var polys: Array[PackedVector2Array] = []
	match kind:
		"body":
			# A flat capsule, a bit fuller at the chest and the rump.
			var body := PackedVector2Array()
			for p in _shape_polygon(_capsule(5.0, 20.0)):
				body.append(Vector2(-p.y, p.x * (1.0 + 0.1 * clampf(-p.y / 10.0, 0.0, 1.0))))
			polys.append(body)
		"paw":
			polys.append(_segment(shape, 0.2, 1.0))
			polys.append(_oval(Vector2(0.8, shape.height / 2.0 - 0.6), 2.6, 1.7))
		"thigh":
			polys.append(_segment(shape, 0.5, 1.5))
		_:
			polys.append(_segment(shape, 0.3, 1.5))
	return polys


## A capsule shape as a polygon, `grow` wider and `extend` longer at each end.
func _segment(shape: CapsuleShape2D, grow: float, extend: float) -> PackedVector2Array:
	return _shape_polygon(_capsule(shape.radius + grow, shape.height + 2.0 * (extend + grow)))


func _paint_ink(ink: Node2D, art: Node2D) -> void:
	if ink.has_meta("sprite"):
		return
	var col := _c(OUTLINE)
	for poly in _silhouette(art):
		ink.draw_colored_polygon(poly, col)
		var closed := poly.duplicate()
		closed.append(poly[0])
		ink.draw_polyline(closed, col, 1.5)


func _paint_fur(ci: Node2D) -> void:
	for poly in _silhouette(ci):
		ci.draw_colored_polygon(poly, _c(stats.skin_color))


func _redraw_all() -> void:
	super()
	for ink in _inks:
		ink.queue_redraw()


func _paint_cat_body(ci: Node2D) -> void:
	if _sprite_art(ci):
		_paint_cat_welt(ci)
		return
	var fur := stats.skin_color
	_paint_fur(ci)
	ci.draw_rect(Rect2(-6, 3, 13, 1.5), _c(fur.darkened(0.07)))     # belly shade
	ci.draw_rect(Rect2(-7, -4, 12, 1), _c(Color.WHITE))              # light along the back
	ci.draw_line(Vector2(-4.5, 0.5), Vector2(-8.0, -1.2), _c(fur.darkened(0.1)), 0.7)   # haunch
	for x in [7.0, 8.6]:                                              # chest fluff
		ci.draw_line(Vector2(x, 3.0), Vector2(x + 0.8, 4.6), _c(fur.darkened(0.12)), 0.6)
	if _tiger():
		# Tiger stripes: dark wedges down from the back, thinning toward the belly.
		for x in [-8.5, -5.5, -2.5, 0.5, 3.5]:
			_stripe(ci, [Vector2(x, -5.2), Vector2(x + 1.4, -2.0), Vector2(x + 0.4, 1.4)], 1.3)
	_paint_cat_welt(ci)


## A towel-snap welt on her rump.
func _paint_cat_welt(ci: Node2D) -> void:
	if _welt_time > 0.0:
		_draw_welt(ci, Vector2(-8.8, -0.8), 0.85)


func _tiger() -> bool:
	return stats.fur_pattern == "tiger"


## A tapering stripe along `points`, `width` at its start.
func _stripe(ci: Node2D, points: Array, width: float) -> void:
	var col := _c(stats.hair_color)
	for i in points.size() - 1:
		var w := width * (1.0 - 0.45 * float(i) / maxf(points.size() - 1.0, 1.0))
		ci.draw_line(points[i], points[i + 1], col, w)
		ci.draw_circle(points[i + 1], w * 0.45, col)


func _paint_cat_head(ci: Node2D) -> void:
	if _sprite_art(ci):
		var sprite_face := (_face if _face != "" else "normal") if alive else "ko"
		var faces := _blue_faces if facing < 0 and not _blue_faces.is_empty() else _sprite_faces
		(ci.get_meta("sprite") as Sprite2D).texture = faces.get(sprite_face, faces.get("normal"))
		return
	var fur := stats.skin_color
	var pink := stats.top_accent
	var face := (_face if _face != "" else "normal") if alive else "ko"
	var flat := face in ["hurt", "ko", "sting_back", "sting_front", "wince", "launch", "dizzy", "angry"]   # ears pinned back
	var far_ear := [Vector2(-3.5, -3), Vector2(-5.5, -7), Vector2(-0.5, -4.5)] if flat \
			else [Vector2(-3.5, -3), Vector2(-1.8, -9.5), Vector2(0.5, -4)]
	_fill(ci, PackedVector2Array(far_ear), fur.darkened(0.15))
	# Head and muzzle as one silhouette: both outlines first, then both fills.
	ci.draw_circle(Vector2.ZERO, 5.8, _c(OUTLINE))
	ci.draw_circle(Vector2(4.3, 1.6), 2.9, _c(OUTLINE))
	ci.draw_circle(Vector2.ZERO, 5.2, _c(fur))
	ci.draw_circle(Vector2(4.3, 1.6), 2.3, _c(fur))
	ci.draw_rect(Rect2(-4, 2, 3, 2), _c(fur.darkened(0.07)))           # jaw shading
	_fill(ci, PackedVector2Array([Vector2(-5.2, 0.5), Vector2(-7.2, 2.2), Vector2(-5.0, 3.4)]), fur)   # cheek fluff
	if _tiger():
		# Forehead and cheek stripes instead of her grey patch, and a fluffy ruff.
		_fill(ci, PackedVector2Array([Vector2(-5.0, 1.0), Vector2(-8.0, 3.6), Vector2(-4.6, 4.4)]), fur)
		for x in [-1.6, 0.4, 2.2]:
			_stripe(ci, [Vector2(x, -5.0), Vector2(x + 0.2, -3.2)], 0.9)
		_stripe(ci, [Vector2(-4.8, 0.4), Vector2(-2.4, 1.0)], 0.8)
		_stripe(ci, [Vector2(-4.6, 2.2), Vector2(-2.6, 2.4)], 0.7)
	else:
		# The grey patch on top of her head.
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-2.0, -4.6), Vector2(1.0, -5.2), Vector2(2.6, -4.2),
				Vector2(0.8, -2.8), Vector2(-1.6, -3.2)]), _c(stats.hair_color))
	var near_ear := [Vector2(-0.5, -4.5), Vector2(-3.5, -8.5), Vector2(3.0, -4.6)] if flat \
			else [Vector2(0.0, -4.2), Vector2(2.2, -10.0), Vector2(4.6, -3.4)]
	_fill(ci, PackedVector2Array(near_ear), fur)
	var inner := PackedVector2Array([near_ear[0].lerp(near_ear[2], 0.25) + Vector2(0, -0.3),
			near_ear[1].lerp(near_ear[0].lerp(near_ear[2], 0.5), 0.3), near_ear[2].lerp(near_ear[0], 0.25) + Vector2(0, -0.3)])
	ci.draw_colored_polygon(inner, _c(pink))
	ci.draw_rect(Rect2(6.2, 0.0, 1.2, 1.0), _c(pink.darkened(0.1)))   # nose
	_paint_cat_eye(ci, face)
	_paint_cat_mouth(ci, face)
	var whisker := _c(Color(0.62, 0.6, 0.7))
	ci.draw_line(Vector2(5.0, 1.8), Vector2(10.5, 0.8), whisker, 0.5)
	ci.draw_line(Vector2(5.0, 2.6), Vector2(10.2, 3.6), whisker, 0.5)


## The eye we see: amber facing right (her right eye), blue facing left (her left eye).
func _paint_cat_eye(ci: Node2D, face: String) -> void:
	var ink := _c(Color("18141c"))
	var iris := _c(stats.eye_color if facing > 0 else stats.shoe_accent)
	var e := Vector2(2.4, -1.2)
	match face:
		"ko":
			ci.draw_line(e + Vector2(-1, -1), e + Vector2(1, 1), ink, 0.8)
			ci.draw_line(e + Vector2(-1, 1), e + Vector2(1, -1), ink, 0.8)
		"blink":
			ci.draw_line(e + Vector2(-1.2, 0.3), e + Vector2(1.2, 0.3), ink, 0.8)
		"launch":
			# Huge black pupils: pure panic.
			ci.draw_circle(e, 2.3, ink)
			ci.draw_circle(e, 1.9, iris)
			ci.draw_circle(e + Vector2(0.2, 0), 1.5, ink)
			ci.draw_rect(Rect2(e + Vector2(-0.6, -1.0), Vector2(0.7, 0.7)), _c(Color.WHITE))
		"dizzy":
			ci.draw_arc(e, 1.6, 0.0, TAU * 0.85, 10, ink, 0.6)
			ci.draw_arc(e, 0.8, PI, TAU * 1.3, 8, ink, 0.6)
		"angry":
			ci.draw_rect(Rect2(e + Vector2(-1.2, -0.3), Vector2(2.6, 1.4)), iris)
			ci.draw_rect(Rect2(e + Vector2(0.2, -0.3), Vector2(0.6, 1.4)), ink)
			ci.draw_line(e + Vector2(-1.6, -1.6), e + Vector2(1.8, -0.4), ink, 0.8)
		"hurt", "sting_front", "wince":
			ci.draw_line(e + Vector2(-1, -1), e + Vector2(1, 0), ink, 0.8)     # >_<
			ci.draw_line(e + Vector2(1, 0), e + Vector2(-1, 1), ink, 0.8)
		"sting_back":
			ci.draw_circle(e, 2.2, ink)
			ci.draw_circle(e, 1.7, _c(Color.WHITE))
			ci.draw_rect(Rect2(e + Vector2(0.2, -0.4), Vector2(0.7, 0.7)), ink)
		"shout":
			# Narrowed and fierce: a half-closed eye under an angry brow.
			ci.draw_rect(Rect2(e + Vector2(-1.2, -0.3), Vector2(2.6, 1.4)), iris)
			ci.draw_rect(Rect2(e + Vector2(0.2, -0.3), Vector2(0.6, 1.4)), ink)
			ci.draw_line(e + Vector2(-1.6, -1.6), e + Vector2(1.8, -0.4), ink, 0.8)
		_:
			ci.draw_circle(e, 1.7, ink)
			ci.draw_circle(e, 1.25, iris)
			ci.draw_rect(Rect2(e + Vector2(0.1, -1.1), Vector2(0.6, 2.2)), ink)       # slit pupil
			ci.draw_rect(Rect2(e + Vector2(-0.9, -0.9), Vector2(0.6, 0.6)), _c(Color.WHITE))


func _paint_cat_mouth(ci: Node2D, face: String) -> void:
	var line := _c(Color("6a5a66"))
	var inside := _c(Color("5a1e24"))
	match face:
		"shout", "hurt", "sting_back", "launch", "angry":
			# Wide open: a hiss (or a bite) with the fangs showing.
			var mouth := PackedVector2Array([Vector2(3.6, 2.4), Vector2(7.0, 1.7), Vector2(6.0, 4.8), Vector2(4.2, 4.4)])
			ci.draw_colored_polygon(mouth, inside)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(5.2, 2.1), Vector2(6.0, 2.0), Vector2(5.6, 3.3)]),
					_c(Color.WHITE))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(4.4, 4.4), Vector2(5.1, 4.5), Vector2(4.8, 3.5)]),
					_c(Color.WHITE))
			ci.draw_circle(Vector2(5.0, 4.0), 0.6, _c(Color("e0606e")))
		"ko", "dizzy":
			ci.draw_line(Vector2(5.2, 2.6), Vector2(6.6, 2.4), line, 0.6)
			ci.draw_circle(Vector2(6.0, 3.4), 0.8, _c(Color("ff7a8a")))   # tongue out
		"sting_front", "wince":
			ci.draw_rect(Rect2(4.4, 2.4, 2.6, 1.2), _c(Color.WHITE))
			ci.draw_rect(Rect2(4.4, 2.4, 2.6, 1.2), line, false, 0.5)
		_:
			# The little "w" under the nose.
			ci.draw_polyline(PackedVector2Array([Vector2(5.2, 2.6), Vector2(5.8, 3.1), Vector2(6.4, 2.2),
					Vector2(6.9, 2.9)]), line, 0.6, true)


func _paint_cat_leg(ci: Node2D) -> void:
	if _sprite_art(ci):
		return
	_paint_fur(ci)
	ci.draw_rect(Rect2(-0.5, -3, 1, 5), _c(Color.WHITE))
	_limb_stripes(ci, [-1.5, 1.5])


## Bands across a leg or tail segment (the tiger only).
func _limb_stripes(ci: Node2D, ys: Array) -> void:
	if not _tiger():
		return
	var shape: CapsuleShape2D = ci.get_meta("art_shape")
	var r := shape.radius + 0.3
	for y: float in ys:
		_stripe(ci, [Vector2(-r, y - 0.4), Vector2(r * 0.5, y + 0.3)], 1.0)


func _paint_cat_thigh(ci: Node2D) -> void:
	if _sprite_art(ci):
		return
	_paint_fur(ci)
	ci.draw_rect(Rect2(0.5, -3, 1, 5), _c(Color.WHITE))
	ci.draw_arc(Vector2(-0.5, 1.5), 2.0, 0.3, 2.2, 6, _c(stats.skin_color.darkened(0.1)), 0.6)
	_limb_stripes(ci, [-2.5, 0.5, 3.0])


func _paint_cat_paw(ci: Node2D) -> void:
	if _sprite_art(ci):
		# Front paws show their claws while scratching: swap in the clawed sprite (and its ink).
		var file := "lower_arm" if ci.get_parent().name.begins_with("LowerArm") else "lower_leg"
		if _claws_out and file == "lower_arm":
			file = "lower_arm_claws"
		(ci.get_meta("sprite") as Sprite2D).texture = load(stats.sprite_dir.path_join(file + ".png"))
		var ink: Node2D = ci.get_node_or_null("Ink")
		if ink and ink.has_meta("sprite"):
			(ink.get_meta("sprite") as Sprite2D).texture = load(stats.sprite_dir.path_join(file + "_ink.png"))
		return
	var fur := stats.skin_color
	_paint_fur(ci)
	var shape: CapsuleShape2D = ci.get_meta("art_shape")
	var y := shape.height / 2.0 - 0.6
	for x in [0.9, 2.3]:                                                # toes
		ci.draw_line(Vector2(x, y - 0.6), Vector2(x, y + 1.0), _c(fur.darkened(0.2)), 0.5)
	ci.draw_rect(Rect2(-1.2, y + 1.0, 1.6, 0.7), _c(stats.top_accent))    # a toe bean peeking out
	if _claws_out:
		for dy in [-1.2, 0.0, 1.2]:
			ci.draw_line(Vector2(3.0, y + dy), Vector2(4.8, y + dy + 0.7), _c(OUTLINE), 1.0)
			ci.draw_line(Vector2(3.0, y + dy), Vector2(4.6, y + dy + 0.6), _c(Color.WHITE), 0.5)


func _paint_cat_tail(ci: Node2D) -> void:
	if _sprite_art(ci):
		return
	_paint_fur(ci)
	ci.draw_rect(Rect2(0, -3, 1, 6), _c(Color.WHITE))
	_limb_stripes(ci, [-2.5, 1.0, 4.0])
