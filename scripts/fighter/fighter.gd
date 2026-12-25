class_name Fighter
extends Node2D
## Active-ragdoll fighter. Every body part is a RigidBody2D held together by PinJoint2Ds.
## Limbs are driven toward a target pose by steering their angular velocity, scaled by
## `stiffness`. With stiffness 1 the fighter stands and fights, and with 0 it is a limp ragdoll.
## A spring under the torso holds the body at standing height so the legs only animate.

signal died(fighter: Fighter)
signal health_changed(fighter: Fighter)
signal hit_landed(strength: float, at: Vector2, color: Color)
signal meter_changed(fighter: Fighter)
signal ultimate_started(fighter: Fighter, title: String)
## Did something the silly awards count: "jumps", "taunts", "blocks" or "sushi" (see SillyAwards).
signal did(what: String)
## A hit got through the guard (`part` is the body part it struck), after the damage is taken.
signal took_hit(fighter: Fighter, damage: float, knockback: Vector2, part: RigidBody2D, heavy: bool)

const WORLD_LAYER := 1
const FIGHTER_LAYER := 2

const RIDE_HEIGHT := 27.0      # torso centre -> ground while standing, at body_scale 1
const GROUND_SNAP := 8.0       # extra ray length that still counts as grounded
const HANG_TIME := 0.25        # off the ground yet not moving this long: hung up on the scenery, the jumps come back
const LEDGE := 6.0             # a foot still on a ledge this far (at body_scale 1) past the torso counts as grounded
const SPRING_K := 600.0
const SPRING_C := 45.0
const WALK_LEG := 21.0         # hip -> foot, at body_scale 1 (sets the stride, so feet don't skate)
const WALK_HIP := 0.8          # radians the thighs swing to each side at full walking speed
const WALK_BOB := 1.6          # how far the body rises as each leg passes under it and dips as it lands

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
const ICE_GLIDE := 1.2          # on ice you build up to a bit more than your running speed ...
const SLIP_SPEED := 110.0       # ... and turning hard faster than this ...
const SLIP_CHANCE := 0.04       # ... has this chance per skid puff (every 0.07 s) to land you on your bum
const BIG_HEAD_HIT := 0.5      # the share of a silly round's bigger head that is solid
const PERSONAL_SPACE := 22.0   # stop walking into someone this close (about one arm's length)

const OUTLINE := Color("1e1820")
const BACK_SHADE := Color(0.72, 0.72, 0.8)   # limbs on the far side are a little darker
const FLASH_TIME := 0.07
const SPRITE_DENSITY := 2.0     # sprite texels per game unit (see tools/art/gen_fighter_sprites.py)
const SPRITE_FILES := {"Torso": "torso", "Head": "head_normal", "UpperArm": "upper_arm",
		"LowerArm": "lower_arm", "UpperLeg": "upper_leg", "LowerLeg": "lower_leg", "Tail1": "tail", "Tail2": "tail_tip"}
const SPRITE_SHADER := preload("res://scripts/fighter/fighter_sprite.gdshader")
const STREAK_INTERVAL := 0.03
const STING_TIME := 1.0         # how long a fighter clutches the spot a towel snapped
const STING_STUN := 0.65        # how long a towel snap takes away control
const STING_HOP := 330.0        # upward speed of the yelp after a snap on the butt
const STING_STIFFNESS := 0.45   # the body stays half-tense during the snap, so the reaction reads
const WELT_TIME := 3.0          # how long the red welt on the bum stays visible
# A kick or a nerf dart to the groin (from the front): DING!, eyes bulge, a falsetto squeal, knock-kneed
# bunny hops, the face goes green, then a slide whistle as the fighter keels over.
const NUT_TIME := 1.8           # the whole routine
const NUT_CRUMPLE := 0.6        # ... and how far into it they keel over
const NUT_HOP := 170.0          # the little hops while clutching
const NUT_IMMUNITY := 5.0       # seconds before it can happen to the same fighter again
const GROIN_RADIUS := 5.5       # how close to the groin a kick or dart must land (game units, body scale 1)
# Strummed by a guitar: stiff as a board, arms pinned to the sides, the whole body wobbling like a plucked
# string (fast at first, dying away) while music notes fly off. The smash leaves the broken guitar round the neck.
const STRUM_TIME := 1.25
const STRUM_HZ := 7.5           # wobbles per second
const STRUM_SWAY := 0.34        # radians the body sways each way at first
const STRUM_STIFFNESS := 0.75
const COLLAR_TIME := 3.5        # how long a smashed guitar hangs round the neck
# Paint in the eyes (Grandma's MASTERPIECE): blobs of colour cover the face and the fighter stumbles about
# blind. The stick wanders and sometimes works the wrong way round, and they can't find weapons to pick up.
# Every button press is a frantic wipe that clears the paint a bit sooner.
const PAINT_WIPE := 0.22        # seconds of blindness each button press wipes off
const PAINT_STEER := 0.55       # how much of the stick still gets through
const PAINT_FLIP := 0.35        # chance per stumble that left and right swap
# Sprayed with a water gun (SuperSoaker): each droplet pushes a bit more, like a floor that moves under you, so you can
# still walk into it, slowly. After about a second of it you're soaked: dripping, hair flat, and no grip in wet shoes.
const SPRAY_PUSH := 115.0       # the drift under a steady stream (px/s, at weight 1) ...
const SPRAY_MAX_PUSH := 175.0   # ... never more than this, however light
const SPRAY_BUILD := 14.0       # how much of it each droplet adds
const SPRAY_FADE := 320.0       # px/s² it wears off once the stream stops
const SPRAY_GUARD := 0.3        # share of the push that gets past a raised guard (and it keeps you dry)
const SPRAY_DROPS := 60.0       # droplets until you're soaked
const SPRAY_DROP_DAMAGE := 0.035   # about 2 HP a second, never a knockout
const SPRAY_TUMBLE := 7.0       # px/s each droplet adds to a body that isn't on its feet
const WET_TIME := 5.0
const WET_GRIP := 0.4
const WET_SLIP_CHANCE := 0.1    # like SLIP_CHANCE
# Soaked and standing on ice: frozen solid in a block that slides at a touch, until it cracks. Every button press chips a
# bit off, and a heavy hit smashes it at once.
const FREEZE_DELAY := 0.4       # soaked this long first
const FREEZE_TIME := 1.4
const FREEZE_CHIP := 0.07       # seconds each button press takes off
const FREEZE_IMMUNITY := 4.0
const FREEZE_GLIDE := 0.1       # how much of the usual braking a sliding block gets
const FREEZE_STIFFNESS := 0.95
const FREEZE_MAX_SLIDE := 160.0 # px/s: the stream can't push a block (or a tumbling body) faster than this
# Grandma's tomato soup (Soup): for a while you run faster and hit harder, with a hot glow around you and a ring that
# runs out as it wears off.
const SOUP_TIME := 9.0
const SOUP_SPEED := 1.4
const SOUP_DAMAGE := 1.4
const SOUP_KNOCKBACK := 1.35
# Oma's Irish coffee (IrishCoffee): for a while you run faster, jump higher and hardly get knocked back. It has its own
# glow and ring, and goes together with the soup (the fastest of the two counts).
const COFFEE_TIME := 9.0
const COFFEE_SPEED := 1.55
const COFFEE_JUMP := 1.2
const COFFEE_KNOCKBACK := 0.65   # the share of a knockback that still gets through
# Mom's UNOX soup: slower for a while, with a green burp now and then.
const SICK_TIME := 6.0
const SICK_SPEED := 0.6
const SOUP_WARNING := 2.0       # it blinks for the last seconds
# The FAM meter: a full meter + the Special button fires the fighter's ultimate.
const RECOIL_TIME := 0.3        # a light hit: the flinch pose (leaning away, hands up)
const LAUNCH_SPEED := 380.0     # a knockback this strong sends the fighter flailing through the air
const GETUP_TIME := 0.55        # back on their feet after a knockdown: shake it off
## Faces a fighter's sprites may not have yet, and what to show instead.
const FACE_FALLBACK := {"wince": "hurt", "launch": "hurt", "dizzy": "hurt", "angry": "shout", "nutshot": "hurt",
		"twang": "hurt", "taunt": "shout",
		"nap": "blink", "yawn": "shout", "teeth": "hurt"}

const METER_MAX := 100.0
const KO_METER := 15.0          # for knocking someone out (or off the screen) ...
const KO_CREDIT_TIME := 4.0     # ... if you hit them this recently
const XRAY_TIME := 0.3          # the lightning skeleton flash

# Block: hold the button to raise a guard. It stops hits from the front only, and you can't walk or attack.
const BLOCK_CHIP := 0.2         # a blocked hit still does this share of its damage (never enough to KO)
const BLOCK_KNOCKBACK := 0.5    # ... and pushes you back with this share of its knockback
const BLOCK_MAX_LIFT := 60.0    # a blocked hit can't pop you off your feet
const PARRY_WINDOW := 0.15      # a guard raised this soon before the hit is a parry: no damage, no push
const PARRY_COOLDOWN := 0.35    # dropping the guard and raising it again this soon doesn't count as a parry
const PARRY_RANGE := 70.0       # a parried attacker this close staggers
const PARRY_STAGGER := 0.6

# Duck / lie down: hold down on the ground to crouch (high hits sail over), keep holding to lie flat.
const DUCK_RIDE := 0.5          # share of the standing height the torso rides at while ducking ...
const LIE_RIDE := 0.2           # ... and while lying down
const DUCK_LEAN := 0.85         # ducking hunches the torso forward (radians), so the head drops under a punch
const LIE_DELAY := 0.8          # keep holding down this long and the duck becomes lying down
const POSTURE_SPEED := 10.0
const DROP_TAP := 0.3           # tap down twice this quickly, standing on a one-way platform, to drop through it
const DROP_MAX := 0.6           # the most time a drop-through ignores the platform (it ends once the torso is below)
const LOW_AIM := -0.3           # an attack aimed lower than this (down + attack, a diving kick) still hits a ducker
const DUCK_UNDER := 1.3         # ... and so does one from someone not this much taller than the ducker is now     # how fast the body sinks or rises (share of the standing height per second)

enum Posture { STAND, DUCK, LIE }

## How a hit treats a raised guard. NORMAL: blocked from the front. HALF: lands anyway, at half the knockback
## (ultimates). NONE: ignores the guard (lightning, the grill).
enum Guard { NORMAL, HALF, NONE }

@export var player_index := 0
@export var stats: FighterStats
@export var color := Color(0.85, 0.3, 0.3)
@export var facing := 1
## The team this fighter is on, or -1: everybody for themselves.
var team := -1

var hp := 100.0
var alive := true
## The FAM meter, 0..METER_MAX. The arena carries it over between rounds.
var meter := 0.0
## Hits and stings pass straight through (the ultimate freeze, Kai's dash...).
var invulnerable := false
## Every hit's knockback on this fighter is multiplied by this (sudden death turns it up).
var knockback_scale := 1.0
## What a silly round does to this fighter (see SillyRounds.dress). Set these before adding the fighter.
var head_boost := 1.0        # how much bigger the head is (and wobbly with it)
var arm_length := 1.0        # shrunk: come this much closer before punching
var gravity_factor := 1.0
var grip_limit := 1.0        # the most grip any floor gives
var bounce := 0.0            # the torso and head bounce off things
var voice_pitch := 1.0
## Set to false before adding the fighter for a match without ultimates.
var allow_ultimate := true
## This fighter's ultimate (from stats.ultimate), or null.
var ultimate: Ultimate = null
## What the fighter is standing on (the collider under the ground ray), or null.
var ground_body: Object = null
## What the fighter is riding (a level's sled, see Sled), or null. A ride gets the stick instead of the normal
## controls, carries the body along each frame (carry()) and poses it (pose_overrides()); a heavy hit or a KO
## knocks the rider off (unseat()). A ride is one of the level's "usables": Pick up next to it climbs on.
var ride: Node = null
## Who this fighter is holding overhead (see Carry), or null.
var carrying: Carry = null
var _grab_immune := 0.0        # > 0: was only just carried, so not again yet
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
var own_steps := false   # the 3D puppet walks at its own pace and makes the sound of its steps itself
var weapon: Weapon = null

var _move_name := ""            # "" = not attacking, else a key of MOVES
var _attack_elapsed := -1.0
var _attack_cooldown := 0.0
var _attack_limb := "ArmL"      # ArmL / ArmR / LegR
var _last_punch_arm := "L"
var _aim_angle := 0.0
var _hit_this_attack: Array[Fighter] = []
var _struck_props: Array[Node] = []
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
var _sting_dur := STING_TIME      # how long the current clutch lasts
var _nut_time := 0.0              # > 0: the hit-in-the-groin routine is running
var _nut_immune := 0.0
var _nut_hop := 0.0
var _nut_crumpled := false
var _strum_time := 0.0            # > 0: wobbling like a plucked string after a guitar hit
var _strum_dir := 1.0             # which way the first sway goes
var _note_timer := 0.0
var _collar_time := 0.0           # > 0: wearing a smashed guitar round the neck
var _collar: Node2D
var _paint_time := 0.0            # > 0: paint in the eyes, stumbling about blind
var _paint_full := 0.0            # how long the current blinding started at (the drips grow, then fade)
var _paint_blobs: Array = []      # [position, radius, colour] in the head's own space
var _paint_mask: Node2D
var _blind_timer := 0.0           # the next stumble
var _blind_wander := 0.0
var _blind_flip := false
var _spray_push := 0.0            # the drift from a water gun's stream, px/s
var _spray_since := 1.0           # seconds since the last droplet
var _spray_hurt := 0.0            # damage saved up, taken a whole HP at a time
var _soak := 0.0                  # 0..1: how wet; at 1 you're soaked
var _wet_time := 0.0              # > 0: soaked
var _drip_timer := 0.0
var _wet_since := 0.0             # seconds since getting soaked
var _spray_dir := 1.0             # which way the last droplet flew
var _frozen_time := 0.0           # > 0: frozen solid in a block of ice
var _freeze_immune := 0.0
var _frozen_pose := {}            # part name -> its rotation relative to the torso
var _ice: Node2D
var _soup_time := 0.0             # > 0: running on tomato soup
var _coffee_time := 0.0           # > 0: running on Irish coffee
var _hic := 0.0                   # the next hic
var _sick_time := 0.0             # > 0: slowed down by Mom's UNOX soup
var _burp := 0.0                  # the next green puff
var _soup_glow: Node2D
var _soup_ghost := 0.0            # the next afterimage
var _welt_time := 0.0
var _steam_timer := 0.0           # the next puff of steam off a freshly snapped butt
var _trails := {}                 # limb name (ArmL / ArmR / LegR) -> SwingTrail
var _face := ""                   # what the head is showing: "", "blink", "hurt", "shout"
var _face_time := 0.0
var _blink_timer := 2.0
var _dizzy_time := 0.0            # > 0: stars circle the head after a knockdown
var _dizzy: Node2D
var _step_index := 0
var _skid_timer := 0.0
var _slip_cooldown := 0.0               # > 0: just slipped on the ice, no second pratfall yet
var _voice_cooldown := 0.0
var _hang_time := 0.0             # seconds off the ground but not moving (see _check_ground)
var _passing := {}                # one-way platform -> true while the body passes through it (see _pass_platforms)
var _s := 1.0                     # stats.body_scale: every body measurement is multiplied by it
var _hs := 1.0                    # stats.head_scale
var _ride_height := RIDE_HEIGHT
var _sprite_material: ShaderMaterial   # shared by this fighter's sprites, when stats.sprite_dir is set
var _sprite_faces := {}                 # face name ("normal", "blink", "hurt", ...) -> head texture
## Who the hit that is landing now comes from (for `took_hit`): null = the stage itself.
var hit_by: Fighter = null
var _last_attacker: Fighter = null      # who hit us last, for the KO meter bonus
var _last_hit_time := -100.0
var _aura: Node2D                       # the glow around a fighter whose ultimate is ready
var _aura_spark := 0.0
var puppet: Puppet3D                    # the 3D look (null with the 2D sprites)
var _xray_time := 0.0                   # > 0: struck by lightning, the skeleton shows
var _xray: Node2D
var _scorch_time := 0.0                 # > 0: singed by the grill, smoking
var _scorch_puff := 0.0
var _squash_t := -1.0                   # >= 0: the head and body are squashing from a hit (seconds since)
var _squash_amp := 0.0
var _recoil_time := 0.0                 # > 0: flinching from a light hit
var _recoil_front := true               # the hit came from in front (lean back) or behind (lurch forward)
var _flail_time := 0.0                  # > 0: launched, arms and legs windmilling
var _getup_time := 0.0                  # > 0: just got back up, shaking it off
var _knocked_down := false              # a heavy hit's stun is running
var _anim_t := 0.0
var _launch_free := 0.0                 # > 0: bounced by the level, so letting go of jump doesn't cut it short
## True while the guard is up.
var blocking := false
var _block_time := 0.0                  # seconds since the guard went up (a parry needs it short)
var _parry_cooldown := 0.0
## Standing, ducking or lying down (hold down).
var posture := Posture.STAND
var _taunt_time := -1.0                 # >= 0: taunting (seconds since it began)
var _taunt_face := ""
var _down_time := 0.0                   # seconds down has been held on the ground
var _crouch := 1.0                      # the ride height right now, as a share of the standing height
var _down_tap := 0.0                    # > 0: down was just tapped, a second tap drops through the platform
var _drop_time := 0.0                   # > 0: dropping through _drop_platform (see _try_drop)
var _drop_platform: StaticBody2D


## The input slot that drives this fighter, if not their player's own (computer players: InputManager.BOT_SLOTS).
var input_slot := -1
## The "P1" tag over the head.
var show_marker := true:
	set(v):
		show_marker = v
		if _marker:
			_marker.visible = v and alive
var _actions := {}   # action -> its input action name, looked up dozens of times a tick


func _ready() -> void:
	for action: String in InputManager.ACTIONS:
		_actions[action] = StringName(InputManager.action_for(input_slot if input_slot >= 0 else player_index, action))
	if stats == null:
		stats = FighterStats.new()
	hp = stats.max_hp
	_s = stats.body_scale
	_hs = stats.head_scale
	_ride_height = _standing_height(_s)
	add_to_group("fighters")
	_gravity = ProjectSettings.get_setting("physics/2d/default_gravity", 980.0) * gravity_factor
	_build_body()
	_sillify_body()
	_tint_to_level()
	if stats.ultimate and allow_ultimate:
		ultimate = stats.ultimate.new()
		ultimate.fighter = self
		add_child(ultimate)


# --- Body construction -------------------------------------------------------

## Code-drawn fighters (Snowball) take the stage's light tint too; sprites get it in their shader.
func _tint_to_level() -> void:
	var level: Level = get_parent().get("level") if get_parent() else null
	if level and _sprite_material == null:
		for visual in _visuals:
			visual.self_modulate = level.ambient


## Throw the body away and build it again at a new size (a transformation: Snowball's snow tiger).
## The feet stay where they were and the body keeps its speed. Call it while something hides the pop.
func rebuild_body(body_scale: float, head_scale := -1.0) -> void:
	var feet := _feet()
	var velocity := torso.linear_velocity
	for child in get_children():
		if child != ultimate and child is not Bot:
			remove_child(child)
			child.queue_free()
	parts = {}
	_hitboxes = {}
	_rids = []
	_passing = {}
	_trails = {}
	_visuals = []
	_total_mass = 0.0
	_drawn_facing = 0
	_move_name = ""
	_attack_elapsed = -1.0
	_s = body_scale
	_hs = head_scale if head_scale > 0.0 else body_scale
	_ride_height = _standing_height(_s)
	_reset_body()
	# The body is built around the fighter's origin (the torso): put it where the feet stay on the ground.
	global_position = feet - Vector2(0, _ride_height)
	_build_body()
	_sillify_body()
	for part: RigidBody2D in parts.values():
		part.linear_velocity = velocity
	_tint_to_level()
	pass_through_teammates()
	_redraw_all()


## Torso centre -> ground while standing, at a body scale.
func _standing_height(body_scale: float) -> float:
	return RIDE_HEIGHT * body_scale


## A silly round's big head and bouncy body. The head grows upward from the neck. What you can hit
## (and what bumps into things) grows only about half as much, or it would get stuck under every table.
func _sillify_body() -> void:
	if bounce > 0.0:
		for part_name: String in ["Torso", "Head"]:
			(parts[part_name] as RigidBody2D).physics_material_override.bounce = bounce
	if head_boost == 1.0:
		return
	var head: RigidBody2D = parts["Head"]
	var art := head.get_node("Art") as Node2D
	art.set_meta("art_scale", float(art.get_meta("art_scale")) * head_boost)
	art.scale *= head_boost
	art.position = _head_lift()
	var shape := head.get_child(0) as CollisionShape2D
	(shape.shape as CircleShape2D).radius *= lerpf(1.0, head_boost, BIG_HEAD_HIT)
	shape.position = _head_lift() * BIG_HEAD_HIT


## How far the middle of a boosted head is from the ragdoll's head, in the head's own space.
func _head_lift() -> Vector2:
	return Vector2(0, -(head_boost - 1.0) * 6.0 * _hs)


## Subclasses clear their own per-body bookkeeping here before a rebuild.
func _reset_body() -> void:
	pass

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

	_no_self_collisions()
	_build_overlays()
	for limb: String in ["ArmL", "ArmR", "LegR"]:
		var lower: RigidBody2D = parts["Lower" + limb]
		_add_trail(limb, func() -> Vector2: return lower.to_global(Vector2(0, 4) * _s), 5.0 if limb == "LegR" else 4.0)


## A fighter's own limbs never collide with each other.
func _no_self_collisions() -> void:
	var bodies: Array = parts.values()
	for i in bodies.size():
		for j in range(i + 1, bodies.size()):
			bodies[i].add_collision_exception_with(bodies[j])


## The shadow, the "P1" marker and the dizzy stars: drawn in world space, not on a body part.
func _build_overlays() -> void:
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
	_ice = Node2D.new()
	_ice.top_level = true
	_ice.z_index = 12
	_ice.visible = false
	_ice.draw.connect(_paint_ice)
	add_child(_ice)
	_collar = Node2D.new()
	_collar.top_level = true
	_collar.z_index = 2
	_collar.visible = false
	_collar.draw.connect(_paint_collar)
	add_child(_collar)
	_paint_mask = Node2D.new()
	_paint_mask.top_level = true
	_paint_mask.z_index = 31
	_paint_mask.visible = false
	_paint_mask.draw.connect(_paint_paint_mask)
	add_child(_paint_mask)
	_aura = Node2D.new()
	_aura.top_level = true
	_aura.z_index = -1
	_aura.visible = false
	_aura.draw.connect(_paint_aura)
	add_child(_aura)
	_soup_glow = Node2D.new()
	_soup_glow.top_level = true
	_soup_glow.z_index = -1
	_soup_glow.visible = false
	_soup_glow.draw.connect(_paint_soup_glow)
	add_child(_soup_glow)
	_xray = Node2D.new()
	_xray.top_level = true
	_xray.z_index = 36
	_xray.visible = false
	_xray.draw.connect(_paint_xray)
	add_child(_xray)
	# The 3D look: a toon-shaded 3D puppet follows the ragdoll and the 2D art is hidden.
	if Settings.fighters_3d:
		for visual in _visuals:
			visual.visible = false
		puppet = Puppet3D.new(self)
		add_child(puppet)


## A swing trail for an attacking limb (a key of _trails), following `target` (a global point).
func _add_trail(limb: String, target: Callable, width: float) -> void:
	var trail := SwingTrail.new()
	trail.target = target
	trail.color = stats.vfx_color
	trail.width = width
	add_child(trail)
	_trails[limb] = trail


func _add_hitbox(limb: RigidBody2D, at: Vector2, radius := 4.0) -> Area2D:
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = FIGHTER_LAYER
	area.monitorable = false
	var shape := CollisionShape2D.new()
	shape.shape = _circle(radius * _s)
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
		var level: Level = get_parent().get("level") if get_parent() else null
		if level:
			_sprite_material.set_shader_parameter("light_dir", level.light_dir)
			_sprite_material.set_shader_parameter("rim_color", level.rim_color)
			_sprite_material.set_shader_parameter("rim_strength", level.rim_strength)
			_sprite_material.set_shader_parameter("ambient", level.ambient)
	var sprite := Sprite2D.new()
	sprite.texture = load(path)
	sprite.scale = Vector2.ONE / SPRITE_DENSITY
	sprite.show_behind_parent = true
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # the shader keeps the texels crisp
	sprite.material = _sprite_material
	visual.add_child(sprite)
	visual.set_meta("sprite", sprite)
	if part_name == "Head":
		for face: String in ["normal", "blink", "hurt", "shout", "ko", "sting_back", "sting_front",
				"wince", "launch", "dizzy", "angry"]:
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


func _join(a: RigidBody2D, b: RigidBody2D, at: Vector2) -> PinJoint2D:
	var joint := PinJoint2D.new()
	joint.position = at
	joint.disable_collision = true
	add_child(joint)
	joint.node_a = joint.get_path_to(a)
	joint.node_b = joint.get_path_to(b)
	return joint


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
		if _paint_time > 0.0:
			move = _blind_steer(move, delta)

	_check_ground()

	var ult_running := ultimate != null and ultimate.is_running()
	var ult_blocks := ult_running and ultimate.blocks_input()
	var can_act := alive and stun_time <= 0.0 and stiffness > 0.6 and not ult_blocks
	if ride and not is_instance_valid(ride):
		ride = null
	if ride:
		if can_act:
			ride.steer(self, move, vertical, delta)
		can_act = false   # the ride has the controls (it gets off by itself for a special)
	if can_act and _ultimate_pressed() and ultimate and ultimate.can_start():
		_start_ultimate()
		can_act = false
		ult_running = true
		ult_blocks = true
	var hands_free := can_act and carrying == null   # (with somebody overhead you can only walk, jump and throw)
	_update_block(hands_free)
	if can_act and not ult_running and Input.is_action_just_pressed(_act("down")):
		_try_drop()
	_update_drop()
	_update_posture(hands_free and not ult_running, vertical, delta)
	_update_taunt(hands_free and not ult_running, move, delta)
	if can_act and blocking:
		_move(0.0, delta)   # planted: no walking or turning behind the guard
	elif can_act and posture == Posture.LIE:
		_move(0.0, delta)   # flat on the floor: only jumping gets you up
		if Input.is_action_just_pressed(_act("jump")):
			_try_jump()
	elif can_act:
		if absf(move) > 0.2 and not is_attacking():
			facing = 1 if move > 0.0 else -1
		_move(0.0 if posture == Posture.DUCK else move, delta)   # ducked: turn on the spot, attacks aim low
		if Input.is_action_just_pressed(_act("jump")):
			_try_jump()
		if carrying:
			for action: String in ["attack", "kick", "pickup"]:
				if carrying and Input.is_action_just_pressed(_act(action)):
					carrying.toss(vertical)
			hands_free = false   # (also right after the throw: that press is used up)
		var swing := hands_free and (Input.is_action_just_pressed(_act("attack")) or Input.is_action_just_pressed(_act("kick")))
		if swing and _paint_time > 0.0 and not is_attacking() and randf() < 0.4:
			facing = -facing   # swinging wildly at nothing
		if hands_free and Input.is_action_just_pressed(_act("attack")):
			if weapon:
				if not is_attacking():
					set_aim(vertical)
					weapon.try_attack()
			else:
				_start_move("punch", vertical)
		if hands_free and Input.is_action_just_pressed(_act("kick")):
			_start_move("kick", vertical)
		if hands_free and Input.is_action_just_pressed(_act("pickup")):
			if _paint_time > 0.0 and weapon == null:
				pass   # can't see where the weapons are: just a fumble
			else:
				_pickup_or_throw(vertical)

	# Flinching fighters stay on their feet, so brake them like friction would.
	if alive and grounded and stun_time > 0.0 and _stun_floor > 0.0:
		var velocity := torso.linear_velocity
		velocity.x = move_toward(velocity.x, floor_speed(), stats.ground_accel * 0.6 * traction() * delta
				* (FREEZE_GLIDE if _frozen_time > 0.0 else 1.0))
		torso.linear_velocity = velocity

	# Releasing jump early cuts the jump short.
	if alive and not grounded and torso.linear_velocity.y < 0.0 and not ult_blocks and _launch_free <= 0.0 \
			and not Input.is_action_pressed(_act("jump")):
		torso.apply_central_force(Vector2(0, _total_mass * _gravity * 1.2))

	_pass_platforms(grounded and alive and stiffness > 0.6 and posture == Posture.STAND)
	_apply_balance()
	_apply_pose(delta)
	_update_attack(delta)
	if ult_running:
		ultimate.physics(delta, move, vertical)
	if ride:
		ride.carry(self, delta)
	if weapon:
		weapon.follow_hand(parts["LowerArmR"])
		weapon.update_attack(delta)
	_update_visuals(delta)


## Hold block to raise the guard (not mid-attack). A guard raised fresh, right before a hit, is a parry.
func _update_block(can_act: bool) -> void:
	var want := can_act and Input.is_action_pressed(_act("block")) and not is_attacking()
	if want and not blocking:
		# Mashing block doesn't parry everything: a quick re-raise starts outside the parry window.
		_block_time = PARRY_WINDOW + 0.01 if _parry_cooldown > 0.0 else 0.0
	elif not want and blocking:
		_parry_cooldown = PARRY_COOLDOWN
	blocking = want


## Hold down on the ground to duck; keep holding to lie down. Letting go (or jumping, or a hit) stands you up.
## A duck that is mid-attack waits for the attack to finish before lying down.
func _update_posture(can_act: bool, vertical: float, delta: float) -> void:
	var want := can_act and grounded and vertical > 0.5 and not blocking
	_down_time = _down_time + delta if want else 0.0
	if not want:
		posture = Posture.STAND
	elif posture == Posture.LIE or (_down_time >= LIE_DELAY and not is_attacking()):
		posture = Posture.LIE
	else:
		posture = Posture.DUCK
	var goal := {Posture.STAND: 1.0, Posture.DUCK: _duck_ride(), Posture.LIE: _lie_ride()}[posture] as float
	_crouch = move_toward(_crouch, goal, POSTURE_SPEED * delta)


func is_taunting() -> bool:
	return _taunt_time >= 0.0


## The taunt button starts this fighter's taunt; holding it keeps the dance going. It is only for show (the puppet
## acts it out), and doing anything else, or getting hit, breaks it off.
func _update_taunt(can_act: bool, move: float, delta: float) -> void:
	if stats.taunt == "":
		return
	var free := can_act and grounded and posture == Posture.STAND and not blocking and not is_attacking() \
			and absf(move) <= 0.2 and _paint_time <= 0.0 and _collar_time <= 0.0
	for action: String in ["jump", "attack", "kick", "pickup"]:
		free = free and not Input.is_action_just_pressed(_act(action))
	if not free:
		_stop_taunt()
	elif not is_taunting():
		if Input.is_action_just_pressed(_act("taunt")):
			start_taunt()
	else:
		var beat := int(_taunt_time / Taunts.BEAT)
		_taunt_time += delta
		var now := int(_taunt_time / Taunts.BEAT)
		if now == beat:
			return
		if now % Taunts.beats(stats.taunt) == 0 and not Input.is_action_pressed(_act("taunt")):
			_stop_taunt()
		else:
			_taunt_beat(now)


func start_taunt() -> void:
	_taunt_time = 0.0
	_taunt_beat(0)
	did.emit("taunts")


func _taunt_beat(beat: int) -> void:
	_taunt_face = Taunts.on_beat(self, beat % Taunts.beats(stats.taunt))
	_set_face(_taunt_face, Taunts.BEAT * 2.0)


func _stop_taunt() -> void:
	if not is_taunting():
		return
	_taunt_time = -1.0
	if _face == _taunt_face:
		_face_time = 0.0


## True if this fighter is ducked or lying under the attacker's swing (a punch, kick or held weapon).
## Ragdoll heights alone don't settle it, since a ducked adult is as tall as a standing kid: a duck dodges
## anything not aimed low from someone clearly taller and standing (a ducked attacker's moves are all low).
## Thrown weapons, ultimates and the level still hit.
func dodges(attacker: Fighter) -> bool:
	if posture == Posture.STAND or attacker == null or attacker == self or attacker.posture != Posture.STAND:
		return false
	return attacker._aim_angle > LOW_AIM and attacker._ride_now() > _ride_now() * DUCK_UNDER


## The ride height ducking and lying down, as a share of the standing height (a cat is already low).
func _duck_ride() -> float:
	return DUCK_RIDE


func _lie_ride() -> float:
	return LIE_RIDE


## Torso centre -> ground right now (lower while ducking or lying down).
func _ride_now() -> float:
	return _ride_height * _crouch


func _act(action: String) -> String:
	return _actions[action]


## The Special button fires the ultimate (when the FAM meter is full).
func _ultimate_pressed() -> bool:
	return Input.is_action_just_pressed(_act("special"))


func _start_ultimate() -> void:
	if carrying:
		carrying.drop()
	_move_name = ""
	_attack_elapsed = -1.0
	for trail: SwingTrail in _trails.values():
		trail.emitting = false
	set_meter(0.0)
	ultimate.start()
	_set_face("shout", 0.8)
	Audio.play_at("ult_voice_" + fighter_id(), torso.global_position, -2.0, 1.0, 0.02)
	ultimate_started.emit(self, ultimate.title)


## Add to the FAM meter. Nothing is gained while your own ultimate runs, so ultimates can't chain.
func add_meter(amount: float) -> void:
	if amount <= 0.0 or not alive or (ultimate and ultimate.is_running()):
		return
	set_meter(meter + amount)


func set_meter(value: float) -> void:
	var was_full := meter >= METER_MAX
	meter = clampf(value, 0.0, METER_MAX)
	if meter >= METER_MAX and not was_full and ultimate:
		Audio.play_at("ult_ready", torso.global_position if torso else global_position, -4.0, 1.0, 0.0)
		if torso:
			Vfx.sparks(get_parent(), torso.global_position, stats.vfx_color.lightened(0.4), 10, 160.0)
	meter_changed.emit(self)


func meter_full() -> bool:
	return meter >= METER_MAX and ultimate != null


func is_ally(other: Fighter) -> bool:
	return team >= 0 and other != self and other.team == team


## True for a teammate this fighter can't hurt (friendly fire is off): attacks and bodies go straight through them.
func spares(other: Fighter) -> bool:
	return is_ally(other) and not Settings.friendly_fire


## Teammates who can't hurt each other don't get in each other's way either. Call it once both have a body.
func pass_through_teammates() -> void:
	for node in get_tree().get_nodes_in_group("fighters"):
		var other := node as Fighter
		if other.is_queued_for_deletion() or not spares(other):
			continue
		for a: RigidBody2D in parts.values():
			for b: RigidBody2D in other.parts.values():
				a.add_collision_exception_with(b)


## Pass through another fighter's body for a moment (an ultimate's launch would otherwise be absorbed by
## the caster's own body still pressing on the target).
func ignore_collisions_with(other: Fighter, time: float) -> void:
	if spares(other):
		return   # they always do
	var mine: Array = parts.values()
	var theirs: Array = other.parts.values()
	for a: RigidBody2D in mine:
		for b: RigidBody2D in theirs:
			a.add_collision_exception_with(b)
	await get_tree().create_timer(time, false).timeout
	if not is_instance_valid(other) or not is_inside_tree():
		return
	for a in mine:   # (untyped: a part may be freed by now, and a typed loop variable can't hold that)
		for b in theirs:
			if is_instance_valid(a) and is_instance_valid(b):
				a.remove_collision_exception_with(b)


## Set the velocity of every body part (ultimates fly the whole body around).
func set_velocity(v: Vector2) -> void:
	for part: RigidBody2D in parts.values():
		part.linear_velocity = v


func _update_timers(delta: float) -> void:
	if not alive:
		stiffness = 0.0
	elif stun_time > 0.0:
		stun_time -= delta
		stiffness = minf(stiffness, _stun_floor)
	else:
		stiffness = move_toward(stiffness, 1.0, delta * 2.0)
	_anim_t += delta
	_launch_free -= delta
	_recoil_time -= delta
	_flail_time -= delta
	_getup_time -= delta
	_grab_immune -= delta
	_slip_cooldown -= delta
	_spray_since += delta
	if _spray_since > 0.05:
		_spray_push = move_toward(_spray_push, 0.0, SPRAY_FADE * delta)
		_soak = maxf(0.0, _soak - 0.25 * delta)
	if _knocked_down and stun_time <= 0.0:
		_knocked_down = false
		_flail_time = 0.0
		if alive:
			_getup_time = GETUP_TIME   # back up: shake it off
	_coyote -= delta
	_jump_lock -= delta
	_down_tap -= delta
	_drop_time -= delta
	_attack_cooldown -= delta
	_parry_cooldown -= delta
	if blocking:
		_block_time += delta
	_combo_timer -= delta
	if _combo_timer <= 0.0:
		_combo_count = 0


func _check_ground() -> void:
	var from := torso.global_position
	var hit := _ground_ray(from)
	if not hit:
		# Standing just past a ledge, a foot is still on it: without these the leg resting on the corner would
		# perch the fighter there, off the ground with the ground ray missing it.
		for side: float in [-1.0, 1.0]:
			var edge := _ground_ray(from + Vector2(side * LEDGE * _s, 0))
			if edge and (not hit or edge.position.y < hit.position.y):
				hit = edge
	_ground_dist = (hit.position.y - from.y) if hit else -1.0
	ground_body = hit.collider if hit else null
	grounded = _ground_dist >= 0.0 and _jump_lock <= 0.0 and stiffness > 0.3
	if grounded:
		_coyote = 0.1
		_jumps_used = 0
		_hang_time = 0.0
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
		# Hung up on the scenery (a hand hooked over a ledge, wedged against a corner): off the ground but not
		# falling. After a moment the jumps come back, so you can always jump free.
		var hung := alive and stiffness > 0.6 and torso.linear_velocity.length() < 25.0 \
				and not (ultimate and ultimate.is_running())   # hovering in an ultimate isn't hung up
		_hang_time = _hang_time + get_physics_process_delta_time() if hung else 0.0
		if _hang_time > HANG_TIME:
			_jumps_used = 0
	_was_grounded = grounded


## The floor straight under `from`, within reach of the spring.
func _ground_ray(from: Vector2) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(
			from, from + Vector2(0, _ride_height + GROUND_SNAP), WORLD_LAYER, _rids)
	if _drop_time > 0.0 and is_instance_valid(_drop_platform):
		query.exclude = _rids + [_drop_platform.get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	# Walking along the floor past a one-way platform at hip height (a table), the torso bobs across its top:
	# don't hop up onto it, look past it to the floor. Jump to get onto it (in the air it still catches you).
	if hit and _was_grounded and hit.collider != ground_body and hit.position.y - from.y < _ride_height * 0.5:
		var level: Level = get_parent().get("level") if get_parent() else null
		if level and hit.collider in level.one_way_platforms:
			query.exclude = _rids + [hit.collider.get_rid()]
			hit = get_world_2d().direct_space_state.intersect_ray(query)
	return hit


func _apply_balance() -> void:
	_hold_up()
	var lean := clampf(torso.linear_velocity.x / 900.0, -0.25, 0.25)
	if posture == Posture.DUCK and alive:
		_drive(torso, facing * DUCK_LEAN, 24.0, 0.6 * stiffness)   # snap into the hunch: it has to beat a punch
	elif posture == Posture.LIE and alive:
		_drive(torso, facing * PI / 2.0, 10.0, 0.5 * stiffness)   # face down, head toward the facing side
	elif _move_name == "kick" and alive:
		_drive(torso, lean + facing * _kick_lean(), 22.0, 0.5 * stiffness)
	else:
		_drive(torso, lean, 18.0, 0.35 * stiffness)
	if _recoil_time > 0.0 and alive:
		# Flinch: rock back from a hit to the front, lurch forward from one in the back.
		var k := _recoil_time / RECOIL_TIME
		_drive(torso, facing * (-0.45 if _recoil_front else 0.35) * k, 18.0, 0.4)
	if _sting_time > 0.0 and alive:
		# Double over (trembling) after a snap to the groin; arch the back after one to the butt.
		var k := _sting_k()
		var bend := 0.6 * minf(k * 5.0, 1.0) + 0.06 * sin(k * 70.0) if _sting_front \
				else -0.4 * (1.0 - k) - 0.05
		_drive(torso, facing * bend, 16.0, 0.35)
	if _strum_time > 0.0 and alive:
		_drive(torso, _strum_sway(), 45.0, 0.85)


func _move(move: float, delta: float) -> void:
	var grip := traction()
	var boost := SICK_SPEED if _sick_time > 0.0 else 1.0
	if is_souped():
		boost = SOUP_SPEED
	if is_caffeinated():
		boost = maxf(boost, COFFEE_SPEED)
	if carrying:
		boost *= clampf(1.0 - 0.3 * carrying.victim.stats.weight / stats.weight, 0.5, 0.9)
	var accel := (stats.ground_accel * grip if grounded else stats.air_accel) * boost
	var icy := floor_grip() < 1.0
	var drift := floor_speed() + _spray_push
	var target := move * stats.move_speed * boost * (ICE_GLIDE if icy else 1.0) + drift
	if grounded and move != 0.0:
		# Stop at arm's length, starting to brake early enough to not slide into them.
		var braking := torso.linear_velocity.x * torso.linear_velocity.x / (2.0 * accel)
		if _someone_within_reach(signf(move), PERSONAL_SPACE * arm_length + braking):
			target = drift
	if not grounded and move != 0.0 and _wall_ahead(signf(move)):
		target = minf(target, 0.0) if move > 0.0 else maxf(target, 0.0)
	var velocity := torso.linear_velocity
	var own := velocity.x - drift
	_skid_timer -= delta
	if grounded and move != 0.0 and signf(move) != signf(own) and absf(own) > 90.0 \
			and _skid_timer <= 0.0:
		_skid_timer = 0.07
		if grip < 1.0:
			Vfx.sparks(get_parent(), _feet() + Vector2(signf(velocity.x) * 4.0, 0), Color("e8f6ff"), 2, 90.0,
					Vector2(signf(velocity.x), -0.5))
			# Turning hard at speed on the ice (or in wet shoes): sometimes the feet go and you land on your bum.
			if absf(own) > SLIP_SPEED and _slip_cooldown <= 0.0 and randf() < (SLIP_CHANCE if icy else WET_SLIP_CHANCE):
				slip(signf(own))
				return
		else:
			Vfx.dust(get_parent(), _feet() + Vector2(signf(velocity.x) * 4.0, 0), 2, 0.5)
	velocity.x = move_toward(velocity.x, target, accel * delta)
	torso.linear_velocity = velocity


## True if the torso is up against a solid wall on that side. In the air, steering into a wall stops: pressing
## into it, the friction alone would hold the fighter up against its side, hanging there off the ground.
func _wall_ahead(direction: float) -> bool:
	var from := torso.global_position
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(direction * 9.0 * _s, 0), WORLD_LAYER, _rids)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and absf(hit.normal.x) > 0.7


## How fast the floor you're standing on moves sideways: a conveyor belt (a level body with a "conveyor" meta,
## in px/s) carries you along with it.
func floor_speed() -> float:
	if grounded and is_instance_valid(ground_body) and ground_body.has_meta("conveyor"):
		return float(ground_body.get_meta("conveyor"))
	return 0.0


## How much grip you have: the floor's, or less in wet shoes. With little grip you speed up and slow down slowly, so
## you glide on after letting go, and being hit slides you a long way.
func traction() -> float:
	return minf(floor_grip(), WET_GRIP if _wet_time > 0.0 and grounded else 1.0)


## How much grip the floor gives: 1 normally, less on ice (a level body with a "traction" meta).
func floor_grip() -> float:
	if grounded and is_instance_valid(ground_body) and ground_body.has_meta("traction"):
		return minf(float(ground_body.get_meta("traction")), grip_limit)
	return grip_limit if grounded else 1.0


## Feet out from under you on the ice: a short pratfall (no damage), sliding on the way you were going.
func slip(dir: float) -> void:
	if not alive or invulnerable:
		return
	_slip_cooldown = 3.0
	drop_weapon()
	stun_time = maxf(stun_time, 0.7)
	_stun_floor = 0.0
	stiffness = 0.0
	_knocked_down = true
	_getup_time = 0.0
	# The legs shoot forward and the torso tips back.
	for leg in ["UpperLegL", "UpperLegR", "LowerLegL", "LowerLegR"]:
		if parts.has(leg):
			parts[leg].apply_central_impulse(Vector2(dir * 140.0, -90.0) * parts[leg].mass)
	torso.apply_central_impulse(Vector2(-dir * 40.0, -60.0) * torso.mass)
	torso.angular_velocity += -dir * 8.0
	_set_face("hurt", 0.6)
	Vfx.comic_word(get_parent(), torso.global_position + Vector2(0, -26), ["WHOA!", "OEPS!", "FLOEP!"].pick_random(),
			Color("bfe6ff"), false)
	Audio.play_at("slide_down", _feet(), -4.0)
	if _voice_cooldown <= 0.0:
		_voice_cooldown = 0.35
		Audio.voice(fighter_id(), torso.global_position, false, -4.0, voice_pitch)


## True if a standing opponent is within arm's length in the given direction.
## This stops fighters squashing into each other, so punches have room to extend.
func _someone_within_reach(direction: float, distance: float) -> bool:
	for node in get_tree().get_nodes_in_group("fighters"):
		var other := node as Fighter
		if other == self or not other.alive or other.torso == null or spares(other):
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
	did.emit("jumps")
	_jumps_used = 1 if from_ground else maxi(_jumps_used, 1) + 1
	_coyote = 0.0
	_jump_lock = 0.15
	grounded = false
	for part: RigidBody2D in parts.values():
		part.linear_velocity = Vector2(part.linear_velocity.x, -stats.jump_speed * (COFFEE_JUMP if is_caffeinated() else 1.0))


## Bounced straight up by the level (a trampoline): like a jump, but it works even while knocked down,
## and a double jump is still left afterwards.
func launch_up(speed: float) -> void:
	_jumps_used = 1
	_coyote = 0.0
	_jump_lock = 0.2
	_launch_free = speed / _gravity
	grounded = false
	_fall_speed = 0.0
	for part: RigidBody2D in parts.values():
		part.linear_velocity = Vector2(part.linear_velocity.x, -speed)


## HIC! A little hop, whether you want it or not (a silly round).
func hiccup(speed: float) -> void:
	if not alive or stun_time > 0.0 or is_frozen() or (ride and is_instance_valid(ride)) \
			or (ultimate and ultimate.is_running()):
		return
	launch_up(speed)
	_set_face("shout", 0.3)
	Vfx.comic_word(get_parent(), face_point() + Vector2(0, -14), ["HIC!", "HIK!", "HUP!"].pick_random(), stats.vfx_color, false)
	Audio.voice(fighter_id(), torso.global_position, false, -6.0, 1.45 * voice_pitch)


## Every jump is available again (paddling in water).
func refresh_jumps() -> void:
	_jumps_used = 0


## Seared by something hot: smoke trails off the body for a moment and it looks singed.
func scorch(time := 1.6) -> void:
	_scorch_time = maxf(_scorch_time, time)


## The spring under the torso that holds the body at standing height while grounded.
func _hold_up() -> void:
	if grounded and ride == null:   # (a ride holds the body up itself)
		var offset := clampf(_ride_now() + _walk_bob() - _ground_dist, -GROUND_SNAP, 10.0)
		var up := _total_mass * (_gravity + SPRING_K * offset + SPRING_C * torso.linear_velocity.y) * stiffness
		if up > 0.0:
			torso.apply_central_force(Vector2(0, -up))


## Walking, the body rides highest as a leg passes under it and lowest with both feet down.
func _walk_bob() -> float:
	if posture != Posture.STAND:
		return 0.0
	return WALK_BOB * _s * _gait_amount() * cos(2.0 * _walk_phase)


## Standing up, the spring under the torso holds the body and the legs only animate: they pass through the
## floor, or a planted foot would catch on it and drag the legs back behind the walk. Ducking, lying down
## and as a ragdoll they collide again. (A part with no mask at all is being hidden by an ultimate: left alone.)
func _legs_touch_floor(touch: bool) -> void:
	for side: String in ["L", "R"]:
		for part_name: String in ["UpperLeg" + side, "LowerLeg" + side]:
			var leg: RigidBody2D = parts[part_name]
			if leg.collision_mask != 0:
				leg.set_collision_mask_value(1, touch)   # layer 1 = WORLD_LAYER


## Standing up, the body also passes through one-way platforms (a table at hip height, a low sign): the spring
## and the ground ray hold it up, and a torso or a hand brushing a platform's edge would otherwise snag on it and
## pin the fighter there. Otherwise (in the air, ducking, lying down, as a ragdoll) a platform only catches the
## body once the torso is above it: one jumped into from below, or brushed past at its edge, lets the whole body
## through, instead of the arms hooking over it and hanging the fighter there with no ground under the torso.
func _pass_platforms(standing: bool) -> void:
	var level: Level = get_parent().get("level") if get_parent() else null
	if level == null:
		return
	var at := torso.global_position
	for platform in level.one_way_platforms:
		var pass_it := standing or not _above(platform, at) or (_drop_time > 0.0 and platform == _drop_platform)
		if pass_it == _passing.get(platform, false):
			continue
		_passing[platform] = pass_it
		for part: RigidBody2D in parts.values():
			if pass_it:
				part.add_collision_exception_with(platform)
			else:
				part.remove_collision_exception_with(platform)


## Down tapped: the second tap in quick succession, standing on a one-way platform, drops through it.
func _try_drop() -> void:
	if _down_tap <= 0.0:
		_down_tap = DROP_TAP
		return
	_down_tap = 0.0
	var level: Level = get_parent().get("level") if get_parent() else null
	if not grounded or level == null or ground_body not in level.one_way_platforms:
		return
	_drop_platform = ground_body as StaticBody2D
	_drop_time = DROP_MAX
	_coyote = 0.0   # no jumping back up off the platform you just left
	posture = Posture.STAND
	_down_time = 0.0
	_check_ground()   # the ground ray now looks past the platform: fall from this frame on


## A drop-through ends once the torso is below the platform's top (it can't catch the body from there anyway).
func _update_drop() -> void:
	if _drop_time <= 0.0:
		return
	if not is_instance_valid(_drop_platform):
		_drop_time = 0.0
		return
	var collision := _drop_platform.get_child(0) as CollisionShape2D
	var top := collision.global_position.y - (collision.shape as RectangleShape2D).size.y / 2.0
	if torso.global_position.y > top:
		_drop_time = 0.0


## True if `at` is over a platform's top surface, or no further past its ends than the ground check's ledge rays
## reach (further out, a leg caught on the corner would perch the fighter there with nothing under the rays).
func _above(platform: StaticBody2D, at: Vector2) -> bool:
	var collision := platform.get_child(0) as CollisionShape2D
	var half: Vector2 = (collision.shape as RectangleShape2D).size / 2.0
	var centre := collision.global_position
	return at.y < centre.y - half.y and absf(at.x - centre.x) < half.x + LEDGE * _s


## How much of the walk cycle shows: 0 standing still, 1 (a bit more when quick) at walking speed.
func _gait_amount() -> float:
	if not grounded:
		return 0.0
	return clampf(absf(torso.linear_velocity.x) / 120.0, 0.0, 1.2)


## Pose angles are "forward-positive" radians relative to the parent part:
## 0 = hanging straight down, PI/2 = pointing straight ahead in the facing direction.
func _apply_pose(delta: float) -> void:
	var speed := absf(torso.linear_velocity.x)
	var amount := _gait_amount()
	var upright := grounded and alive and stiffness > 0.6 and posture == Posture.STAND
	_legs_touch_floor(not upright)
	if grounded and speed > 15.0:
		# Advance the cycle by the ground covered, so the planted foot stays put instead of skating:
		# one step (PI of phase) moves the body one stride, which is about 2 * leg * sin(hip swing).
		var stride := 2.0 * WALK_LEG * _s * sin(WALK_HIP * maxf(amount, 0.35))
		_walk_phase += delta * speed * PI / stride
		# A footfall is when a leg reaches the front of its swing (phase PI/2 for the left, 3PI/2 for the right).
		var step := floori((_walk_phase - PI / 2.0) / PI)
		if step != _step_index:
			_step_index = step
			if speed > 60.0 and not own_steps:
				Audio.play_at("step", _feet(), -15.0, 1.0, 0.12)
	var pose := {}
	if grounded:
		# Each leg: the hip swings forward and back. While it swings forward (cos > 0) the foot is in the air:
		# the knee bends to pick it up, most just after toe-off, and straightens out before the heel lands.
		# While it sweeps back the foot is planted, and the knee is nearly straight, giving a little as it
		# takes the weight. The arms swing against the legs, fists kept up in a loose guard.
		for side: String in ["L", "R"]:
			var p := _walk_phase + (0.0 if side == "L" else PI)
			var hip := sin(p)
			var lift := maxf(0.0, cos(p + 0.45))
			var q := fposmod(p, TAU)
			var give := sin(2.0 * (q - PI / 2.0)) if q > PI / 2.0 and q < PI else 0.0   # just after heel-strike
			var stance := 0.1 if side == "L" else -0.1   # feet a little apart when standing still
			pose["UpperLeg" + side] = stance * maxf(0.0, 1.0 - amount) + WALK_HIP * amount * hip + 0.12 * amount * lift
			pose["LowerLeg" + side] = -0.1 - amount * (1.25 * lift * lift + 0.25 * give)
			pose["UpperArm" + side] = (0.35 if side == "L" else 0.5) - 0.38 * amount * hip
			pose["LowerArm" + side] = (2.4 if side == "L" else 2.3) - 0.25 * amount * maxf(0.0, hip)   # elbow opens as it swings back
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
	if _move_name == "kick":
		_kick_pose(overrides)
	elif _move_name != "":
		var move := _move_data(_move_name)
		var limb := _attack_limb
		if _attack_elapsed < move.windup:
			overrides["Upper" + limb] = [-0.2, 30.0]       # cock the fist
			overrides["Lower" + limb] = [2.6, 30.0]
		elif _attack_elapsed < move.hold_end:
			# Snap straight out (the aim is from the world's level, so undo a duck's hunch).
			var hunch := DUCK_LEAN if posture == Posture.DUCK else 0.0
			overrides["Upper" + limb] = [PI / 2.0 + _aim_angle + hunch, 45.0]
			overrides["Lower" + limb] = [0.0, 45.0]
	if weapon:
		var arm := weapon.arm_pose()   # (upper, lower, gain)
		overrides["UpperArmR"] = [arm.x, arm.z]
		overrides["LowerArmR"] = [arm.y, arm.z]
	if carrying:
		for side: String in ["L", "R"]:   # both hands up, under the load
			overrides["UpperArm" + side] = [2.95 if side == "L" else 2.75, 40.0]
			overrides["LowerArm" + side] = [0.2, 40.0]
	if _recoil_time > 0.0 and alive:
		# Hands fly up to cover the face (hit from the front) or out behind (hit in the back); a stagger step.
		var arm := Vector2(2.1, 2.0) if _recoil_front else Vector2(-0.9, 0.3)
		for side: String in ["L", "R"]:
			if side == "R" and weapon:
				continue
			overrides["UpperArm" + side] = [arm.x + (0.15 if side == "L" else 0.0), 28.0]
			overrides["LowerArm" + side] = [arm.y, 28.0]
		overrides["UpperLegL"] = [-0.45 if _recoil_front else 0.5, 24.0]
		overrides["LowerLegL"] = [-0.35, 24.0]
	if blocking:
		# Guard up: both forearms raised in front of the face, knees a little bent.
		for side: String in ["L", "R"]:
			if side == "R" and weapon:
				continue
			overrides["UpperArm" + side] = [1.55 + (0.2 if side == "L" else 0.0), 35.0]
			overrides["LowerArm" + side] = [1.9, 35.0]
			overrides["UpperLeg" + side] = [0.35 if side == "L" else -0.15, 22.0]
			overrides["LowerLeg" + side] = [-0.55, 22.0]
	if posture == Posture.DUCK:
		# Squatting: knees up to the chest, heels under the hips (the torso hunches forward, see _apply_balance).
		for side: String in ["L", "R"]:
			if _move_name != "" and _attack_limb == "Leg" + side:
				continue   # the kicking leg sweeps out
			overrides["UpperLeg" + side] = [2.0 + (0.15 if side == "L" else 0.0), 30.0]
			overrides["LowerLeg" + side] = [-2.5, 30.0]
	elif posture == Posture.LIE:
		# Flat on the belly: legs straight out behind, arms folded in front under the chin.
		for side: String in ["L", "R"]:
			overrides["UpperLeg" + side] = [0.05 if side == "L" else -0.05, 20.0]
			overrides["LowerLeg" + side] = [-0.15, 20.0]
			if side == "R" and weapon:
				continue
			overrides["UpperArm" + side] = [2.6 + (0.1 if side == "L" else 0.0), 25.0]
			overrides["LowerArm" + side] = [1.2, 25.0]
	if ultimate and ultimate.is_running():
		overrides.merge(ultimate.pose_overrides(), true)
	if ride and alive:
		overrides.merge(ride.pose_overrides(self), true)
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
	# The head stays upright, and lying down it lifts to look ahead.
	var head_target := base * 0.4 if posture != Posture.LIE else facing * 0.35
	_drive(parts["Head"], head_target, 15.0, 0.3 * stiffness)
	if _sting_time > 0.0 and alive:
		_apply_sting_pose(base)
	if _strum_time > 0.0 and alive:
		_apply_strum_pose(base)
	if _frozen_time > 0.0 and alive:
		_hold_frozen_pose()
	if _flail_time > 0.0 and alive and not grounded:
		_apply_flail_pose(base)
	if _getup_time > 0.0 and alive:
		# Shaking it off: a quick head shake that dies down.
		var k := _getup_time / GETUP_TIME
		_drive(parts["Head"], base + sin(_anim_t * 40.0) * 0.45 * k, 30.0, 0.6)


## The kick, in four beats. Chamber: the knee comes up high, the standing knee bends and the arms
## counterbalance. Snap: the leg whips out along the aim while the body rocks back over the standing leg
## and the back arm swings behind. Re-chamber: the knee folds back in before the foot goes down.
## Ducked, it's a low sweep; in the air, a flying kick with the other leg tucked.
func _kick_pose(overrides: Dictionary) -> void:
	var move := _move_data("kick")
	var t := _attack_elapsed
	var kick := _attack_limb                       # the kicking leg (LegR)
	var other := "LegL" if kick == "LegR" else "LegR"
	var ducked := posture == Posture.DUCK
	var air := not grounded and not ducked
	var arms := not weapon                         # a held weapon keeps its own arm pose
	if t < move.windup:
		# Chamber: lift the knee (ease in, so it reads as a quick hitch rather than a twitch).
		var k: float = ease(t / move.windup, 0.6)
		overrides["Upper" + kick] = [lerpf(0.6, 1.8 if not ducked else 0.9, k), 34.0]
		overrides["Lower" + kick] = [-2.3, 34.0]
		if air:
			overrides["Upper" + other] = [1.2, 26.0]
			overrides["Lower" + other] = [-2.2, 26.0]
		elif not ducked:
			overrides["Upper" + other] = [-0.15, 24.0]   # standing knee bends: load up
			overrides["Lower" + other] = [-0.45, 24.0]
		overrides["UpperArmL"] = [-0.5, 26.0]              # back arm swings behind
		overrides["LowerArmL"] = [0.9, 26.0]
		if arms:
			overrides["UpperArmR"] = [1.7, 28.0]           # front hand up to guard the chin
			overrides["LowerArmR"] = [2.1, 28.0]
	elif t < move.hold_end:
		# Snap: straight out along the aim. The aim is from the world's level, so undo the torso's own lean.
		var lean := clampf(wrapf(torso.global_rotation, -PI, PI) * facing, -1.2, 1.2)
		overrides["Upper" + kick] = [PI / 2.0 + _aim_angle + lean, 48.0]
		overrides["Lower" + kick] = [0.0, 48.0]
		if air:
			overrides["Upper" + other] = [1.4, 30.0]       # flying kick: the other leg tucked under
			overrides["Lower" + other] = [-2.4, 30.0]
			overrides["UpperArmL"] = [-1.4, 30.0]          # arms thrown back for the dive
			overrides["LowerArmL"] = [-0.3, 30.0]
			if arms:
				overrides["UpperArmR"] = [2.5, 30.0]
				overrides["LowerArmR"] = [0.4, 30.0]
		elif ducked:
			overrides["UpperArmL"] = [0.5, 30.0]           # sweep: hands brace on the floor
			overrides["LowerArmL"] = [0.2, 30.0]
			if arms:
				overrides["UpperArmR"] = [0.8, 30.0]
				overrides["LowerArmR"] = [0.1, 30.0]
		else:
			# Standing leg straightens and plants a little behind; arms fling out for balance.
			overrides["Upper" + other] = [-0.3 - 0.15 * maxf(_aim_angle, 0.0), 30.0]
			overrides["Lower" + other] = [-0.1, 30.0]
			overrides["UpperArmL"] = [-1.3, 32.0]
			overrides["LowerArmL"] = [-0.2, 32.0]
			if arms:
				overrides["UpperArmR"] = [1.3, 30.0]
				overrides["LowerArmR"] = [1.6, 30.0]
	else:
		# Re-chamber: fold the knee back in, then let the walk pose take the leg down.
		var k: float = (t - move.hold_end) / (move.total - move.hold_end)
		if k < 0.7:
			overrides["Upper" + kick] = [lerpf(1.5 if not ducked else 1.2, 0.6, k / 0.7), 30.0]
			overrides["Lower" + kick] = [-2.0, 30.0]
			if not ducked and not air:
				overrides["Upper" + other] = [-0.1, 22.0]
				overrides["Lower" + other] = [-0.35, 22.0]
			if arms:
				overrides["UpperArmR"] = [1.5, 24.0]
				overrides["LowerArmR"] = [2.0, 24.0]


## How far the torso rocks (forward-positive radians) at this point of a kick: back as the leg goes out,
## further back the higher the kick, and upright again as the leg comes in.
func _kick_lean() -> float:
	var move := _move_data("kick")
	var t := _attack_elapsed
	var lean := -0.2 - 0.4 * maxf(_aim_angle, 0.0)    # belly kick ~ -0.4, high kick ~ -0.52
	if not grounded:
		lean = -0.45                                    # flying kick: lean back behind the foot
	if t < move.windup:
		return lean * 0.4 * ease(t / move.windup, 0.6)
	if t < move.hold_end:
		return lean
	return lean * (1.0 - ease((t - move.hold_end) / (move.total - move.hold_end), 0.5))


## Launched: arms windmill and legs bicycle, cartoon style. Ignores stiffness, so it works mid-ragdoll,
## but gently enough that the body still tumbles.
func _apply_flail_pose(base: float) -> void:
	var phase := _anim_t * 17.0
	for side: String in ["L", "R"]:
		var off := 0.0 if side == "L" else PI
		var upper := base - facing * (phase + off)
		_drive(parts["UpperArm" + side], upper, 22.0, 0.4)
		_drive(parts["LowerArm" + side], upper - facing * 0.7, 22.0, 0.4)
		var s := sin(phase * 0.8 + off)
		var thigh := base - facing * (0.35 + 0.8 * s)
		_drive(parts["UpperLeg" + side], thigh, 20.0, 0.35)
		_drive(parts["LowerLeg" + side], thigh + facing * (0.4 + 0.7 * maxf(0.0, s)), 20.0, 0.35)
	_drive(parts["Head"], base - facing * 0.3, 14.0, 0.3)


## How far into the towel-snap reaction we are: 0 at the snap, 1 when it wears off.
func _sting_k() -> float:
	return clampf(1.0 - _sting_time / _sting_dur, 0.0, 1.0)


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


## How far the body leans right now while it wobbles from a strum: a decaying sway, like a plucked string.
func _strum_sway() -> float:
	var t := STRUM_TIME - _strum_time
	return _strum_dir * STRUM_SWAY * sin(t * TAU * STRUM_HZ) * exp(-t * 2.2)


## Stiff as a board: arms pinned straight down at the sides, legs straight and together, and the head
## whipping a beat behind the body's sway.
func _apply_strum_pose(base: float) -> void:
	for side: String in ["L", "R"]:
		var spread := 0.08 if side == "L" else -0.08
		if not (side == "R" and weapon):
			_drive(parts["UpperArm" + side], base - facing * spread, 40.0, 0.8)
			_drive(parts["LowerArm" + side], base - facing * spread, 40.0, 0.8)
		_drive(parts["UpperLeg" + side], base - facing * spread * 0.5, 40.0, 0.8)
		_drive(parts["LowerLeg" + side], base - facing * spread * 0.5, 40.0, 0.8)
	var t := STRUM_TIME - _strum_time
	var lag := _strum_dir * STRUM_SWAY * 0.9 * sin((t - 0.035) * TAU * STRUM_HZ) * exp(-t * 2.2)
	_drive(parts["Head"], base + lag, 40.0, 0.7)


## Steer a body's angular velocity toward a target global rotation (a velocity-based PD controller).
func _drive(part: RigidBody2D, target: float, gain: float, blend: float) -> void:
	var error := wrapf(target - part.global_rotation, -PI, PI)
	part.angular_velocity = lerpf(part.angular_velocity, error * gain, clampf(blend, 0.0, 1.0))


# --- Combat -----------------------------------------------------------------

func aim_dir() -> Vector2:
	return Vector2(facing * cos(_aim_angle), -sin(_aim_angle))


## Up = aim high, down = aim low. A kick in the air with no direction becomes a diving kick.
func set_aim(vertical: float, move_name := "punch") -> void:
	if posture == Posture.DUCK and move_name == "kick":
		_aim_angle = -0.1   # ducked, the hips are near the floor already: a leg sweep
	elif vertical < -0.5:
		_aim_angle = 0.8
	elif vertical > 0.5 or (move_name == "kick" and not grounded):
		_aim_angle = -0.6
	else:
		_aim_angle = 0.05 if move_name == "punch" else 0.5   # kicks go up to belly height


## Aim at this angle exactly (radians, up is positive): for a weapon that keeps aiming while it's in use.
func aim_at(angle: float) -> void:
	_aim_angle = angle


## The up (-1) / down (1) stick, and whether an action's button is down, for a weapon that is held on.
func stick_vertical() -> float:
	return Input.get_axis(_act("up"), _act("down"))


func holds(action: String) -> bool:
	return Input.is_action_pressed(_act(action))


## Every body part's RID, to leave this fighter out of a physics query.
func body_rids() -> Array[RID]:
	return _rids


## The bodies this fighter's shots fly through: their own, and those of a teammate they can't hurt.
func spared_rids() -> Array[RID]:
	var rids := _rids.duplicate()
	if team >= 0:
		for node in get_tree().get_nodes_in_group("fighters"):
			if spares(node as Fighter):
				rids.append_array((node as Fighter)._rids)
	return rids


func is_attacking() -> bool:
	return _move_name != "" or (weapon != null and weapon.is_attacking())


func _start_move(move_name: String, vertical: float) -> void:
	if is_attacking() or _attack_cooldown > 0.0:
		return
	_attack_limb = _pick_attack_limb(move_name)
	set_aim(vertical, move_name)
	_move_name = move_name
	_attack_elapsed = 0.0
	_hit_this_attack.clear()
	_struck_props.clear()
	Audio.play_at(_swing_sound(move_name), torso.global_position, -9.0)
	_set_face("shout")


## The stats of an unarmed move: a key of MOVES (a cat has its own moves).
func _move_data(move_name: String) -> Dictionary:
	return MOVES[move_name]


## Which limb throws the move: punches alternate fists, kicks use the front leg.
func _pick_attack_limb(move_name: String) -> String:
	if move_name == "punch":
		_last_punch_arm = "R" if _last_punch_arm == "L" else "L"
		return "Arm" + _last_punch_arm
	return "LegR"


## The moment the strike starts: snap the limb tip out (an air kick also dives).
func _on_strike(move: Dictionary) -> void:
	var tip: RigidBody2D = parts["Lower" + _attack_limb]
	tip.apply_central_impulse(aim_dir() * tip.mass * float(move.snap))
	if _move_name == "kick" and not grounded:
		torso.apply_central_impulse(aim_dir() * _total_mass * 120.0)   # diving kick
	elif _move_name == "kick" and posture == Posture.STAND:
		# A small step into the kick, with a scuff of dust from the planted foot.
		torso.apply_central_impulse(Vector2(facing * _total_mass * 25.0, 0))
		Vfx.dust(get_parent(), _feet() - Vector2(facing * 3.0, 0), 2, 0.4)


## The sound of an unarmed hit that doesn't finish a combo.
func _hit_sound() -> String:
	return "kick" if _move_name == "kick" else "punch"


## Extra effects for an unarmed hit at `at` (the cat leaves claw marks).
func _on_hit_fx(_at: Vector2, _finisher: bool) -> void:
	pass


## The comic word for an unarmed hit: "" = a random one.
func _hit_word(_finisher: bool) -> String:
	return ""


func _swing_sound(move_name: String) -> String:
	return "whoosh_big" if move_name == "kick" else "whoosh"


func _update_attack(delta: float) -> void:
	if _move_name == "":
		return
	var move := _move_data(_move_name)
	var was := _attack_elapsed
	_attack_elapsed += delta
	# Snap: a kick to the limb tip the moment the strike starts.
	if was < move.windup and _attack_elapsed >= move.windup:
		_on_strike(move)
	# A hit counts once the limb is extended, or a moment into the strike if it is jammed against someone.
	var striking: bool = _attack_elapsed >= move.windup and _attack_elapsed <= move.hold_end
	(_trails[_attack_limb] as SwingTrail).emitting = striking
	if alive and striking and (_limb_extended(move.reach) or _attack_elapsed >= move.windup + 0.03):
		for body in (_hitboxes[_attack_limb] as Area2D).get_overlapping_bodies():
			if not body.has_meta("fighter"):
				continue
			var other: Fighter = body.get_meta("fighter")
			if other == self or not other.alive or other in _hit_this_attack or spares(other) or other.dodges(self):
				continue
			_hit_this_attack.append(other)
			_land_hit(other, body, move)
		# Props that react to a punch or kick (Kai's BOOM crate, a level's crates and fences), once per attack.
		for body in (_hitboxes[_attack_limb] as Area2D).get_overlapping_bodies() + _props_at_fist():
			if body.has_method("struck") and not body in _struck_props:
				_struck_props.append(body)
				body.struck(self, aim_dir(), move)
	if _attack_elapsed >= move.total:
		(_trails[_attack_limb] as SwingTrail).emitting = false
		_move_name = ""
		_attack_elapsed = -1.0
		_attack_cooldown = move.cooldown


## The level's smashable props under the attacking fist or foot. (A direct query: the limb's Area2D doesn't
## report static bodies.)
func _props_at_fist() -> Array:
	var hitbox := _hitboxes[_attack_limb] as Area2D
	var shape := hitbox.get_child(0) as CollisionShape2D
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape.shape
	query.transform = Transform2D(0.0, shape.global_position)
	query.collision_mask = Destructible.PROP_LAYER
	return get_world_2d().direct_space_state.intersect_shape(query, 4).map(func(hit: Dictionary) -> Object: return hit.collider)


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
		if other.take_hit(damage * 1.5, knockback, body, true, self):
			return
		other.daze(1.5)   # (the stars also say: pick me up)
		hit_landed.emit(damage / 5.0, _limb_tip(), stats.vfx_color)
		Audio.play_at("punch_heavy", _limb_tip())
		Vfx.comic_word(get_parent(), _limb_tip(), _hit_word(true), stats.vfx_color, true)
		_on_hit_fx(_limb_tip(), true)
	else:
		var knockback: Vector2 = aim_dir() * stats.punch_knockback * move.knockback + Vector2(0, -move.lift)
		if other.take_hit(damage, knockback, body, false, self):
			_combo_count = 0   # a blocked hit breaks the combo
			return
		hit_landed.emit(damage / 15.0, _limb_tip(), stats.vfx_color)
		Audio.play_at(_hit_sound(), _limb_tip(), -2.0)
		if _move_name == "kick" and other.groin_hit(_limb_tip(), torso.global_position.x):
			other.nutshot(float(facing))
			Achievements.unlock("kick_groin", self)
		if _combo_count == COMBO_FINISHER - 1 and randf() < 0.5:
			Vfx.comic_word(get_parent(), _limb_tip(), _hit_word(false), stats.vfx_color.lightened(0.3), false)
		_on_hit_fx(_limb_tip(), false)


# --- Weapons ----------------------------------------------------------------

func _pickup_or_throw(vertical: float) -> void:
	if is_attacking():
		return
	if weapon:
		set_aim(vertical)
		throw_weapon()
		return
	var somebody := _grabbable()
	if somebody:
		Carry.start(self, somebody)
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
		return
	# Nothing to pick up: use something of the level's within reach instead (get on a sled, pet the cat).
	# A "usables" node has can_use(fighter) and use(fighter).
	for node in get_tree().get_nodes_in_group("usables"):
		if node.can_use(self):
			node.use(self)
			return
	var mate := _grabbable(true)   # last of all: a teammate, who may only be standing there, or somebody knocked out
	if mate:
		Carry.start(self, mate)


## The nearest fighter within reach who can be picked up: an opponent seeing stars, or with `others` a teammate
## or anybody who is knocked out.
func _grabbable(others := false) -> Fighter:
	var best: Fighter = null
	var best_dist := Carry.RANGE
	for node in get_tree().get_nodes_in_group("fighters"):
		var other := node as Fighter
		if (is_ally(other) or not other.alive) != others or not other.can_be_grabbed(self):
			continue
		var dist := torso.global_position.distance_to(other.torso.global_position)
		if dist < best_dist:
			best = other
			best_dist = dist
	return best


## Whether `by` could pick this fighter up: knocked down, seeing stars or clutching something (a teammate: any time),
## or knocked out.
func can_be_grabbed(by: Fighter) -> bool:
	if by == self or torso == null or invulnerable or _grab_immune > 0.0 or _frozen_time > 0.0 \
			or carrying or by.carrying or (ride and is_instance_valid(ride)) or (ultimate and ultimate.is_running()) \
			or is_queued_for_deletion():
		return false
	if not alive:   # a body that is still on the stage
		var level: Level = get_parent().get("level") if get_parent() else null
		return level == null or level.kill_rect.has_point(torso.global_position)
	return by.is_ally(self) or _dizzy_time > 0.0 or _knocked_down or _nut_time > 0.0


## From the torso to where the hands hold somebody up.
func carry_offset() -> Vector2:
	return Vector2(facing * 2.0, -25.0 * _s - 12.0 * _hs * (head_boost - 1.0))


## How far a carried fighter is tipped back: flat on their back.
func carried_angle() -> float:
	return PI / 2.0


## Cut off a punch or kick halfway.
func break_off_attack() -> void:
	if _move_name == "":
		return
	(_trails[_attack_limb] as SwingTrail).emitting = false
	_move_name = ""
	_attack_elapsed = -1.0


## Whether its hands are free to take something right now (a held weapon it can let go of).
func can_take() -> bool:
	return alive and stun_time <= 0.0 and carrying == null and not is_attacking() and not (ride and is_instance_valid(ride)) \
			and not (ultimate and ultimate.is_running())


## Take `w` in hand, dropping whatever was in it.
func take(w: Weapon) -> void:
	drop_weapon()
	weapon = w
	w.pick_up(self)
	Audio.play_at("pickup", w.global_position, -4.0)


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
## `attacker` (if any) charges their FAM meter and gets the KO bonus if this hit leads to a knockout.
## `guard` says what a raised guard does against this hit. Returns true if the guard stopped it
## (the caller then skips its own follow-ups: daze, sting, lightning...), or if it came from a teammate who can't hurt us.
func take_hit(damage: float, knockback: Vector2, part: RigidBody2D, heavy := true, attacker: Fighter = null,
		guard := Guard.NORMAL) -> bool:
	if not alive or invulnerable:
		return false
	if attacker and attacker.spares(self):
		return true
	if attacker and attacker != self and guard == Guard.NORMAL and attacker.hits_harder():
		damage *= SOUP_DAMAGE
		knockback *= SOUP_KNOCKBACK
	knockback *= knockback_scale
	if is_caffeinated():
		knockback *= COFFEE_KNOCKBACK
	if blocking and guard != Guard.NONE and _faces_hit(knockback, attacker):
		if guard == Guard.NORMAL:
			_block_hit(damage, knockback, attacker)
			return true
		knockback *= BLOCK_KNOCKBACK
	# A heavy hit knocks a fighter out of their ultimate (the caster is invulnerable when it can't be) and off
	# their sled. A light one only shoves the sled along.
	if heavy and ultimate and ultimate.is_running() and ultimate.interruptible:
		ultimate.interrupt()
	if ride and is_instance_valid(ride):
		if heavy:
			ride.unseat(self)
		else:
			ride.shove(knockback.x / stats.weight)
			knockback = Vector2.ZERO
	add_meter(damage * stats.ult_gain_taken)
	if attacker and attacker != self:
		if not is_ally(attacker):   # no reward for hitting your own side
			attacker.add_meter(damage * attacker.stats.ult_gain_dealt)
		_last_attacker = attacker
		_last_hit_time = Time.get_ticks_msec() / 1000.0
	hp = maxf(0.0, hp - damage)
	health_changed.emit(self)
	_flash = FLASH_TIME
	_redraw_all()
	var kb := knockback / stats.weight
	# Pushed backwards = hit from the front: the head snaps back. From behind it whips forward.
	var from_front := signf(kb.x) != float(facing) if absf(kb.x) > 1.0 else true
	var launched := heavy and kb.length() > LAUNCH_SPEED
	if heavy:
		if _frozen_time > 0.0:
			_thaw()   # smashed out of the ice
		drop_weapon()
		stun_time = maxf(stun_time, 0.25 + kb.length() / 1400.0)
		_stun_floor = 0.0
		stiffness = 0.0
		_knocked_down = true
		_getup_time = 0.0
		if launched:
			_flail_time = stun_time
	else:
		if stun_time <= 0.0:
			_stun_floor = FLINCH_STIFFNESS
		stun_time = maxf(stun_time, 0.18)
		stiffness = minf(stiffness, _stun_floor)
		_recoil_time = RECOIL_TIME
		_recoil_front = from_front
	for p: RigidBody2D in parts.values():
		p.apply_central_impulse(kb * p.mass)
	part.apply_central_impulse(kb * part.mass * (1.0 if heavy else 0.5))
	var head: RigidBody2D = parts["Head"]
	head.angular_velocity += (-1.0 if from_front else 1.0) * facing * (16.0 if heavy else 10.0)
	_squash_t = 0.0
	_squash_amp = clampf(0.16 + damage * 0.012 + (0.1 if heavy else 0.0), 0.15, 0.4)
	# Sweat (and a little spit) flies off the face, away from the hit.
	if damage > 0.0:
		Vfx.sparks(get_parent(), face_point(), Color("d8f2ff"), 6 if heavy else 3, 140.0 + kb.length() * 0.2,
				kb.normalized())
	hit_by = attacker
	took_hit.emit(self, damage, kb, part, heavy)
	_set_face("launch" if launched else ("hurt" if heavy else "wince"), 0.5 if heavy else 0.3)
	if _voice_cooldown <= 0.0 and (heavy or randf() < 0.35):
		_voice_cooldown = 0.35
		Audio.voice(fighter_id(), torso.global_position, heavy and kb.length() > 380.0, -4.0, voice_pitch)
	if hp <= 0.0 and not (ultimate and ultimate.is_running() and ultimate.absorb_ko()):
		kill()
	return false


## Lose HP to hunger in sudden death: no flinch, no meter, and an ultimate that is running holds it off.
func starve(amount: float) -> void:
	if not alive or (ultimate and ultimate.is_running()):
		return
	hp = maxf(0.0, hp - amount)
	health_changed.emit(self)
	if hp <= 0.0:
		kill()


## Get some HP back (up to the maximum). Returns how much was actually healed.
func heal(amount: float) -> float:
	if not alive:
		return 0.0
	var before := hp
	hp = minf(stats.max_hp, hp + amount)
	health_changed.emit(self)
	return hp - before


## Something that went down the wrong way (Mom's UNOX soup): lose some HP, but never the last one, and be slower
## for a while. Any boost from Grandma's soup or coffee is gone.
func sicken(amount: float) -> void:
	if not alive:
		return
	hp = maxf(minf(hp, 1.0), hp - amount)
	_soup_time = 0.0
	_coffee_time = 0.0
	_sick_time = SICK_TIME
	_burp = 1.0
	health_changed.emit(self)
	_flash = FLASH_TIME
	_redraw_all()
	_set_face("queasy", 1.4)
	Audio.play_at("oof", torso.global_position, -2.0)
	Audio.play_at("dizzy", torso.global_position, -6.0)


## A pan of Grandma's soup: faster and stronger for a while. Another pan starts the time again.
func soup_up() -> void:
	if not alive:
		return
	_soup_time = SOUP_TIME
	_sick_time = 0.0   # Grandma's soup cures everything
	Audio.play_at("ult_ready", torso.global_position, -3.0, 1.2)
	_set_face("shout", 0.4)


## A glass of Oma's Irish coffee: faster, higher and hard to knock over for a while. Another glass starts the time again.
func coffee_up() -> void:
	if not alive:
		return
	_coffee_time = COFFEE_TIME
	_sick_time = 0.0   # so does her coffee
	_hic = randf_range(1.5, 2.5)
	Audio.play_at("ult_ready", torso.global_position, -3.0, 1.45)
	_set_face("shout", 0.4)


## How sick Mom's soup makes them look, 0 to 1 (the green face, the hunch and the queasy sway).
func sickness() -> float:
	return clampf((SICK_TIME - _sick_time) / 0.4, 0.0, 1.0) * clampf(_sick_time / 0.6, 0.0, 1.0)


## A heave going through them (0 to 1), right as they burp.
func heave() -> float:
	return clampf((_burp - 0.8) / 0.4, 0.0, 1.0) * sickness()


func is_souped() -> bool:
	return _soup_time > 0.0


func is_caffeinated() -> bool:
	return _coffee_time > 0.0


## The soup is in the fists, feet and weapons, not in an ultimate (those are strong enough).
func hits_harder() -> bool:
	return is_souped() and not (ultimate and ultimate.is_running())


## True if a hit with this knockback (or else from this attacker) comes from the side we face.
## Pushed backwards = hit from the front.
func _faces_hit(knockback: Vector2, attacker: Fighter) -> bool:
	if absf(knockback.x) > 1.0:
		return signf(knockback.x) != float(facing)
	if attacker and attacker != self and attacker.torso:
		return (attacker.torso.global_position.x - torso.global_position.x) * facing >= 0.0
	return true


## A hit stopped by the guard: a little chip damage and a shove back, or (a parry) nothing at all,
## and an attacker in reach staggers.
func _block_hit(damage: float, knockback: Vector2, attacker: Fighter) -> void:
	did.emit("blocks")
	var parry := _block_time <= PARRY_WINDOW
	_block_time = PARRY_WINDOW + 0.01   # one parry per raise
	var chip := 0.0 if parry else damage * BLOCK_CHIP
	add_meter(damage * stats.ult_gain_taken * (1.0 if parry else 0.5))
	if attacker and attacker != self:
		if not is_ally(attacker):
			attacker.add_meter(chip * attacker.stats.ult_gain_dealt)
		_last_attacker = attacker
		_last_hit_time = Time.get_ticks_msec() / 1000.0
	if chip > 0.0:
		hp = maxf(minf(hp, 1.0), hp - chip)   # chip damage never knocks anyone out
		health_changed.emit(self)
	var kb := knockback * (0.0 if parry else BLOCK_KNOCKBACK) / stats.weight
	kb.y = maxf(kb.y, -BLOCK_MAX_LIFT)
	for p: RigidBody2D in parts.values():
		p.apply_central_impulse(kb * p.mass)
	var at := torso.to_global(Vector2(facing * 9.0, -6.0) * _s)
	Vfx.sparks(get_parent(), at, Color.WHITE if parry else Color("cfe6ff"), 8 if parry else 4, 160.0,
			Vector2(-facing, -0.4).normalized())
	Audio.play_at("clunk", at, -2.0 if parry else -6.0, 1.4 if parry else 1.1)
	if not parry:
		return
	Audio.play_at("sparkle", at, -4.0)
	Vfx.comic_word(get_parent(), at + Vector2(0, -10), "PARRY!", stats.vfx_color.lightened(0.3), true)
	if attacker and attacker != self and attacker.alive and attacker.torso \
			and attacker.torso.global_position.distance_to(torso.global_position) <= PARRY_RANGE:
		var away := signf(attacker.torso.global_position.x - torso.global_position.x)
		attacker.stagger(PARRY_STAGGER, Vector2((away if away != 0.0 else float(facing)) * 160.0, -40.0))


## Knocked off balance (a parried attack): the move is cut off, a stumble back and a moment wide open.
func stagger(time: float, push: Vector2) -> void:
	if not alive or invulnerable:
		return
	if _move_name != "":
		(_trails[_attack_limb] as SwingTrail).emitting = false
		_move_name = ""
		_attack_elapsed = -1.0
	_attack_cooldown = maxf(_attack_cooldown, 0.2)
	_combo_count = 0
	if stun_time <= 0.0:
		_stun_floor = FLINCH_STIFFNESS
	stun_time = maxf(stun_time, time)
	stiffness = minf(stiffness, _stun_floor)
	_recoil_time = RECOIL_TIME
	_recoil_front = true
	for p: RigidBody2D in parts.values():
		p.apply_central_impulse(push / stats.weight * p.mass)
	_set_face("hurt", time)
	daze(time)


## The fighter's id for sounds and portraits: "kai", "chris", "philas".
## Where a held weapon sits, in the forearm's own coordinates.
func hand_offset() -> Vector2:
	return Vector2(0, 4.5) * _s


func fighter_id() -> String:
	return stats.id if stats.id != "" else stats.display_name.to_lower()


## Knocked silly: stars circle the head for a moment.
func daze(time: float) -> void:
	if not alive:
		return
	if _dizzy_time <= 0.0:
		Audio.play_at("dizzy", torso.global_position, -10.0)
	_dizzy_time = maxf(_dizzy_time, time)


## Struck by lightning: the body flashes white with a dark skeleton drawn over it for a moment.
func xray(time := XRAY_TIME) -> void:
	_xray_time = maxf(_xray_time, time)
	_flash = maxf(_flash, time)
	_redraw_all()


## A towel snap to the groin (front) or the butt: clutch the spot for a moment and, on the butt, leave a welt.
## The body stays half-tense (not a full ragdoll), so the clutch and the hop read clearly.
func sting(front: bool) -> void:
	if not alive or invulnerable:
		return
	_sting_time = STING_TIME
	_sting_dur = STING_TIME
	_sting_front = front
	drop_weapon()
	stun_time = maxf(stun_time, STING_STUN)
	_stun_floor = STING_STIFFNESS
	stiffness = minf(stiffness, STING_STIFFNESS)
	_set_face("sting_front" if front else "sting_back", STING_TIME * 0.8)
	if not front:
		_welt_time = WELT_TIME
		_steam_timer = 0.2
		# A yelping hop straight up, a boing as the bum swells, and a delayed yowl.
		for part: RigidBody2D in parts.values():
			part.linear_velocity.y = minf(part.linear_velocity.y, -STING_HOP)
		Audio.play_at("boing", pelvis_point(false), -8.0, randf_range(1.25, 1.45))
		get_tree().create_timer(0.3).timeout.connect(func() -> void:
			if is_instance_valid(self) and alive:
				Vfx.comic_word(get_parent(), face_point() + Vector2(0, -6) * _s,
						["OWW!", "YEOWCH!", "EEP!", "MY BUM!"].pick_random(), Color("ff8fa3")))
	_redraw_all()


## Keep the regular hurt grunt quiet for `time` seconds (a special yell is coming instead).
func hush_voice(time: float) -> void:
	_voice_cooldown = maxf(_voice_cooldown, time)


## The towel-snapped fighter's "AAAH!", a beat after the crack, pitched to suit who got hit.
func towel_yelp() -> void:
	var pitch: float = {"chris": 0.62, "kai": 1.12, "philas": 1.2, "grandma": 1.0, "jan": 0.7, "ivar": 1.18, "janna": 1.25, "johan": 0.75, "snowball": 1.55}.get(fighter_id(), 1.0)
	get_tree().create_timer(0.07).timeout.connect(func() -> void:
		if is_instance_valid(self) and alive:
			Audio.play_at("towel_aah", face_point(), -1.0, pitch, 0.05))


## True if a hit landing at `at`, coming from x = `from_x`, is one to the groin (from the front, near the
## crotch) and the full routine can play (not again too soon).
func groin_hit(at: Vector2, from_x: float) -> bool:
	if not alive or invulnerable or _nut_immune > 0.0:
		return false
	var front := (from_x - torso.global_position.x) * facing > 0.0
	return front and at.distance_to(pelvis_point(true)) <= GROIN_RADIUS * _s


## Hit in the groin (after the hit itself has landed): a cartoon DING!, pain stars, bulging crossed eyes and
## a falsetto squeal; then knock-kneed bunny hops while the face turns green, and finally a slide whistle as
## the fighter keels over (see _update_nutshot).
func nutshot(dir_x: float) -> void:
	if not alive or invulnerable:
		return
	sting(true)
	_sting_time = NUT_TIME
	_sting_dur = NUT_TIME
	stun_time = maxf(stun_time, NUT_TIME)
	_nut_time = NUT_TIME
	_nut_immune = NUT_IMMUNITY
	_nut_hop = 0.22
	_nut_crumpled = false
	_set_face("nutshot", NUT_TIME * NUT_CRUMPLE + 0.05)
	var at := pelvis_point(true)
	Audio.play_at("nut_ding", at, -1.0, 1.0, 0.03)
	Vfx.towel_snap(get_parent(), self, Vector2(signf(dir_x) if dir_x != 0.0 else -float(facing), 0.0), true)
	var pitch: float = {"chris": 0.8, "snowball": 1.35}.get(fighter_id(), 1.0)
	get_tree().create_timer(0.12).timeout.connect(func() -> void:
		if is_instance_valid(self) and alive:
			Audio.play_at("nut_squeal", torso.global_position, -2.0, pitch, 0.05))


func _update_nutshot(delta: float) -> void:
	_nut_time -= delta
	if not alive:
		_nut_time = 0.0
		return
	var k := 1.0 - _nut_time / NUT_TIME
	if k < NUT_CRUMPLE:
		_nut_hop -= delta
		if grounded and _nut_hop <= 0.0:
			_nut_hop = 0.3
			for part: RigidBody2D in parts.values():
				part.linear_velocity.y = minf(part.linear_velocity.y, -NUT_HOP)
	elif not _nut_crumpled:
		# Let go and keel over forward, dazed, to a slide whistle.
		_nut_crumpled = true
		_sting_time = 0.0
		stiffness = 0.0
		_stun_floor = 0.0
		_knocked_down = true
		_getup_time = 0.0
		stun_time = maxf(stun_time, _nut_time + 0.25)
		torso.angular_velocity += facing * 4.0
		Audio.play_at("slide_down", torso.global_position, -3.0, 1.0, 0.04)
		_set_face("dizzy", _nut_time + 0.6)
		daze(_nut_time + 0.6)


## Strummed by a guitar (after the hit itself has landed): the body goes rigid and wobbles like a plucked
## string, eyes wide and teeth chattering, with music notes flying off. Then they shake it off.
func strum(dir_x: float) -> void:
	if not alive or invulnerable:
		return
	drop_weapon()
	_strum_time = STRUM_TIME
	_strum_dir = signf(dir_x) if dir_x != 0.0 else -float(facing)
	_note_timer = 0.0
	stun_time = maxf(stun_time, STRUM_TIME)
	_stun_floor = STRUM_STIFFNESS
	stiffness = STRUM_STIFFNESS
	_recoil_time = 0.0
	_set_face("twang", STRUM_TIME)
	Vfx.notes(get_parent(), face_point(), 3)


func _update_strum(delta: float) -> void:
	_strum_time -= delta
	if not alive:
		_strum_time = 0.0
		return
	# Frozen in place while it rings (a strum only nudges you).
	if grounded:
		for part: RigidBody2D in parts.values():
			part.linear_velocity.x *= 1.0 - minf(1.0, 10.0 * delta)
	_note_timer -= delta
	if _note_timer <= 0.0 and _strum_time > 0.3:
		_note_timer = 0.22
		Vfx.notes(get_parent(), face_point() + Vector2(randf_range(-4, 4), -4) * _s, 1)
	if _strum_time <= 0.0:
		_getup_time = GETUP_TIME   # shake it off


## Paint in the eyes for `time` seconds (Grandma's MASTERPIECE), splattered in `colors`.
func paint_blind(time: float, colors: Array) -> void:
	if not alive or invulnerable:
		return
	var fresh := _paint_time <= 0.0
	_paint_time = maxf(_paint_time, time)
	_paint_full = _paint_time
	if fresh:
		_paint_blobs.clear()
		_blind_timer = 0.0
	# A few more blobs on every splat, mostly over the eyes at the front of the face.
	for i in 3 if fresh else 2:
		var at := Vector2(randf_range(0.5, 5.5), randf_range(-4.0, 1.5))
		_paint_blobs.append([at, randf_range(2.0, 3.4), colors.pick_random()])
	if _paint_blobs.size() > 9:
		_paint_blobs = _paint_blobs.slice(_paint_blobs.size() - 9)
	_paint_mask.visible = true
	_set_face("hurt", 0.4)


## A droplet from a water gun's stream, flying along `dir`: a push, a little wetter, next to no damage. It isn't a hit:
## no flinch, no combo, and a guard facing it keeps you dry. `strength` scales the push.
func spray(dir: Vector2, by: Fighter, strength := 1.0) -> void:
	if not alive or invulnerable or (by and by.spares(self)):
		return
	if by and by != self:
		_last_attacker = by
		_last_hit_time = Time.get_ticks_msec() / 1000.0
	_spray_since = 0.0
	_spray_dir = signf(dir.x) if dir.x != 0.0 else _spray_dir
	var guarded := blocking and _faces_hit(dir * 10.0, by)
	var push := minf(SPRAY_PUSH / stats.weight, SPRAY_MAX_PUSH) * strength * knockback_scale * (SPRAY_GUARD if guarded else 1.0)
	if ride and is_instance_valid(ride):
		ride.shove(dir.x * SPRAY_TUMBLE * strength / stats.weight)
	elif stun_time > 0.0:
		for part: RigidBody2D in parts.values():
			if part.linear_velocity.x * signf(dir.x) < FREEZE_MAX_SLIDE:
				part.linear_velocity.x += dir.x * SPRAY_TUMBLE * strength / stats.weight
	else:
		_spray_push = move_toward(_spray_push, dir.x * push, SPRAY_BUILD * strength)
	if guarded:
		return
	_spray_hurt += SPRAY_DROP_DAMAGE
	if _spray_hurt >= 1.0:
		_spray_hurt -= 1.0
		hp = maxf(minf(hp, 1.0), hp - 1.0)
		health_changed.emit(self)
		if by and by != self and not is_ally(by):
			by.add_meter(by.stats.ult_gain_dealt)
	if _wet_time > 0.0:
		_wet_time = WET_TIME
		return
	_soak += 1.0 / _drops_to_soak()
	if _soak >= 1.0:
		_get_soaked()


func _drops_to_soak() -> float:
	return SPRAY_DROPS


func _get_soaked() -> void:
	_soak = 1.0
	_wet_since = 0.0
	_wet_time = WET_TIME
	_drip_timer = 0.0
	_set_face("wince", 0.6)
	Audio.play_at("splash", torso.global_position, -9.0, 1.35)
	Vfx.sparks(get_parent(), face_point(), WaterStream.WATER_LIGHT, 10, 130.0)
	Vfx.comic_word(get_parent(), face_point() + Vector2(0, -10), ["KLETSNAT!", "SOAKED!", "DRUIP!"].pick_random(),
			WaterStream.WATER, true)


func is_soaked() -> bool:
	return _wet_time > 0.0


## How wet the fighter looks, 0..1 (Puppet3D): it comes on with the spray and dries off over the last second.
func wetness() -> float:
	return clampf(_wet_time, 0.0, 1.0) if _wet_time > 0.0 else _soak * 0.6


## Soaked on the ice: everything stops mid-movement in a block of ice.
func freeze_solid() -> void:
	if not alive or invulnerable or _frozen_time > 0.0:
		return
	if _move_name != "":
		(_trails[_attack_limb] as SwingTrail).emitting = false
		_move_name = ""
		_attack_elapsed = -1.0
	drop_weapon()
	_frozen_time = FREEZE_TIME
	stun_time = maxf(stun_time, FREEZE_TIME)
	_stun_floor = FREEZE_STIFFNESS
	stiffness = FREEZE_STIFFNESS
	_recoil_time = 0.0
	_frozen_pose.clear()
	for part_name: String in parts:
		_frozen_pose[part_name] = wrapf((parts[part_name] as RigidBody2D).global_rotation - torso.global_rotation, -PI, PI)
	_set_face("twang", FREEZE_TIME)
	_ice.visible = true
	Audio.play_at("freeze", torso.global_position, -3.0)
	Vfx.comic_word(get_parent(), face_point() + Vector2(0, -12), ["BEVROREN!", "BRRR!", "IJSKOUD!"].pick_random(),
			Color("bfe9ff"), true)


func is_frozen() -> bool:
	return _frozen_time > 0.0


func _hold_frozen_pose() -> void:
	for part_name: String in _frozen_pose:
		if part_name != "Torso":
			_drive(parts[part_name], torso.global_rotation + float(_frozen_pose[part_name]), 40.0, 0.8)


func _update_frozen(delta: float) -> void:
	_frozen_time -= delta
	for action in ["attack", "kick", "jump", "pickup", "block"]:
		if alive and Input.is_action_just_pressed(_act(action)):
			_frozen_time -= FREEZE_CHIP
			Vfx.shards(get_parent(), torso.global_position, 2)
	if _frozen_time <= 0.0 or not alive:
		_thaw()
		if alive:
			stun_time = minf(stun_time, 0.05)
			_getup_time = GETUP_TIME   # shake it off
		return
	_ice.global_position = torso.global_position
	_ice.queue_redraw()


## Out of the ice, one way or the other: the block bursts and the water goes with it.
func _thaw() -> void:
	_frozen_time = 0.0
	_freeze_immune = FREEZE_IMMUNITY
	_ice.visible = false
	_wet_time = 0.0
	_soak = 0.0
	_set_face("wince", 0.3)
	Vfx.shards(get_parent(), torso.global_position, 14)
	Audio.play_at("ice_break", torso.global_position, -3.0)


## The block: a chunky see-through slab round the whole body, shivering and cracking as it gives way.
func _paint_ice() -> void:
	var box := Rect2(Vector2.ZERO, Vector2.ZERO)
	for part: RigidBody2D in parts.values():
		box = box.expand(part.global_position - torso.global_position)
	box = box.grow_individual(9.0 * _s, 11.0 * _hs * (2.0 * head_boost - 1.0), 9.0 * _s, 0.0)
	box.end.y = _ride_now()   # standing on the floor
	var left := _frozen_time / FREEZE_TIME
	if left < 0.35:
		box.position.x += sin(_anim_t * 90.0) * 0.8
	var a := box.position
	var b := box.end
	var cut := 4.0 * _s
	var block := PackedVector2Array([Vector2(a.x + cut, a.y), Vector2(b.x - cut * 1.6, a.y + 1), Vector2(b.x, a.y + cut),
			Vector2(b.x + 1, b.y - cut), Vector2(b.x - 1, b.y), Vector2(a.x, b.y), Vector2(a.x - 1, b.y - cut * 2.0),
			Vector2(a.x, a.y + cut * 1.4)])
	_ice.draw_colored_polygon(block, Color(0.62, 0.87, 1.0, 0.5))
	var w := box.size.x
	_ice.draw_colored_polygon(PackedVector2Array([Vector2(a.x + w * 0.15, a.y + 3), Vector2(a.x + w * 0.34, a.y + 3),
			Vector2(a.x + w * 0.2, b.y - 5), Vector2(a.x + w * 0.06, b.y - 5)]), Color(1, 1, 1, 0.38))   # shine
	_ice.draw_line(Vector2(b.x - w * 0.16, a.y + cut * 1.5), Vector2(b.x - w * 0.22, a.y + box.size.y * 0.45), Color(1, 1, 1, 0.5), 1.5)
	block.append(block[0])
	_ice.draw_polyline(block, Color("2a5f8c"), 1.6)
	# Cracks spread from the middle of the right side as the time runs out.
	var from := Vector2(b.x, a.y + box.size.y * 0.55)
	for i in int((1.0 - left) * 5.0):
		var to := from + Vector2(-w * (0.35 + 0.1 * (i % 2)), box.size.y * [-0.3, 0.25, -0.12, 0.38, 0.06][i])
		var mid := from.lerp(to, 0.5) + Vector2(2, -3 + i)
		_ice.draw_polyline(PackedVector2Array([from, mid, to]), Color(0.95, 1.0, 1.0, 0.95), 1.0)


func _update_wet(delta: float) -> void:
	_freeze_immune -= delta
	if _frozen_time > 0.0:
		_update_frozen(delta)
		return
	if _wet_time <= 0.0:
		return
	_wet_since += delta
	if grounded and floor_grip() < 1.0 and _wet_since > FREEZE_DELAY and _freeze_immune <= 0.0 and stun_time <= 0.0 \
			and ride == null and not (ultimate and ultimate.is_running()):
		freeze_solid()
		return
	_wet_time -= delta
	if _wet_time <= 0.0:
		_wet_time = 0.0
		_soak = 0.0
		return
	_drip_timer -= delta
	if _drip_timer <= 0.0:
		_drip_timer = 0.14
		var at := torso.global_position + Vector2(randf_range(-7, 7), randf_range(-14, 8)) * _s
		Vfx.sparks(get_parent(), at, WaterStream.WATER, 1, 35.0, Vector2.DOWN)


func is_blinded() -> bool:
	return _paint_time > 0.0


## The stick while blind: only part of it gets through, the fighter lurches about on their own, and every so
## often left and right swap. Any button wipes some of the paint off.
func _blind_steer(move: float, delta: float) -> float:
	for action in ["attack", "kick", "jump", "pickup", "block"]:
		if Input.is_action_just_pressed(_act(action)):
			_paint_time -= PAINT_WIPE
	_blind_timer -= delta
	if _blind_timer <= 0.0:
		_blind_timer = randf_range(0.35, 0.8)
		_blind_wander = randf_range(-0.9, 0.9)
		_blind_flip = randf() < PAINT_FLIP
	var m := -move if _blind_flip else move
	return clampf(m * PAINT_STEER + _blind_wander * (0.5 + 0.5 * absf(m)), -1.0, 1.0)


func _update_paint(delta: float) -> void:
	_paint_time -= delta
	if _paint_time <= 0.0 or not alive:
		_paint_time = 0.0
		_paint_mask.visible = false
		if alive and not _paint_blobs.is_empty():
			# Wiped clean: a few drops of colour fly off the face.
			for blob: Array in _paint_blobs.slice(0, 3):
				Vfx.sparks(get_parent(), face_point(), blob[2], 3, 120.0, Vector2(randf_range(-1, 1), -0.6))
		_paint_blobs.clear()
		return
	_paint_mask.global_position = face_point().round()
	_paint_mask.global_rotation = (parts["Head"] as RigidBody2D).global_rotation
	_paint_mask.scale = Vector2(facing, 1.0) * face_radius() / 7.5
	_paint_mask.queue_redraw()


## Blobs of paint over the eyes, dripping down the face, and fading as the time runs out.
func _paint_paint_mask() -> void:
	var age := _paint_full - _paint_time
	var fade := clampf(_paint_time / 0.5, 0.0, 1.0)
	var drip := clampf(age / 1.6, 0.0, 1.0)
	var ink := Color(OUTLINE, 0.9 * fade)
	for blob: Array in _paint_blobs:   # dark edges first, so the colours merge into one splat
		_paint_mask.draw_circle(blob[0], blob[1] + 0.6, ink)
	for i in _paint_blobs.size():
		var blob: Array = _paint_blobs[i]
		var at: Vector2 = blob[0]
		var r: float = blob[1]
		var col := Color(blob[2], fade)
		var length := r * (0.6 + 1.4 * drip) * (0.6 + 0.4 * float(i % 3))
		_paint_mask.draw_rect(Rect2(at + Vector2(-0.6, 0), Vector2(1.2, length)), col)   # a drip
		_paint_mask.draw_circle(at + Vector2(0, length), 0.9, col)
		_paint_mask.draw_circle(at, r, col)
		_paint_mask.draw_circle(at + Vector2(-r * 0.35, -r * 0.35), r * 0.3, Color(1, 1, 1, 0.45 * fade))   # wet shine


## The guitar got smashed over this fighter's head: they wear the broken body round the neck for a while,
## strings dangling, and music notes circle instead of stars.
func guitar_collar() -> void:
	if not alive:
		return
	_strum_time = 0.0
	_collar_time = COLLAR_TIME
	_collar.visible = true


func _neck_point() -> Vector2:
	return (parts["Head"] as RigidBody2D).global_position.lerp(torso.global_position, 0.55)


## The broken guitar body round the neck: the head has gone through the top, leaving a jagged hole, and the
## snapped neck hangs off it by its strings.
func _paint_collar() -> void:
	var wood := Color("d0782e")
	var light := Color("f2b552")
	var ink := OUTLINE
	var fade := clampf(_collar_time / 0.4, 0.0, 1.0)
	_collar.modulate.a = fade
	var body := PackedVector2Array()
	for i in 13:
		var a := PI * 0.8 + PI * 1.4 * i / 12.0
		body.append(Vector2(0, -3.5) + Vector2.from_angle(a) * 5.0)
	for i in 15:
		var a := -PI * 0.3 + PI * 1.6 * i / 14.0
		body.append(Vector2(0, 4) + Vector2.from_angle(a) * 6.5)
	_collar.draw_colored_polygon(body, wood)
	_collar.draw_polyline(body + PackedVector2Array([body[0]]), ink, 1.0)
	_collar.draw_circle(Vector2(0, 3.5), 4.0, light)
	# The jagged hole the head went through, with splintered edges.
	var hole := PackedVector2Array()
	for i in 12:
		var a := TAU * i / 12.0
		hole.append(Vector2(0, -2.5) + Vector2.from_angle(a) * (3.4 if i % 2 == 0 else 2.4) * Vector2(1.1, 0.9))
	_collar.draw_colored_polygon(hole, Color("2a1a12"))
	_collar.draw_polyline(hole + PackedVector2Array([hole[0]]), ink, 0.8)
	# The snapped neck dangling by its strings, swinging.
	var swing := sin(_anim_t * 4.0) * 0.4
	var from := Vector2(2.5, -6.0)
	var end := from + Vector2(5.0, 9.0).rotated(swing)
	_collar.draw_line(from, end, Color("e8e4dc"), 0.4)
	_collar.draw_line(from + Vector2(-0.8, 0), end + Vector2(-0.8, 0), Color("e8e4dc"), 0.4)
	var dir := Vector2(0.3, 1.0).rotated(swing).normalized()
	var neck_end := end + dir * 9.0
	_collar.draw_line(end, neck_end, ink, 3.2)
	_collar.draw_line(end, neck_end, Color("5a3a22"), 2.0)
	_collar.draw_line(neck_end, neck_end + dir * 3.0, ink, 4.2)
	_collar.draw_line(neck_end, neck_end + dir * 3.0, Color("3f281a"), 3.0)


## Where the butt (or the groin) is, in global coordinates.
## The middle of the face, and how far it reaches (hair included), for keeping effects off it.
## Whoever hit this fighter in the last few seconds, or null.
func last_attacker() -> Fighter:
	if _last_attacker and is_instance_valid(_last_attacker) \
			and Time.get_ticks_msec() / 1000.0 - _last_hit_time <= KO_CREDIT_TIME:
		return _last_attacker
	return null


func face_point() -> Vector2:
	return (parts["Head"] as RigidBody2D).to_global(_head_lift())


func face_radius() -> float:
	return 7.5 * _hs * head_boost


func pelvis_point(front: bool) -> Vector2:
	return torso.to_global(Vector2(facing * (3.5 if front else -4.5), 7.0) * _s)


func kill() -> void:
	if not alive:
		return
	if ultimate:
		ultimate.interrupt()
	if ride and is_instance_valid(ride):
		ride.unseat(self)
	if carrying:
		carrying.drop()
	invulnerable = false
	if _last_attacker and is_instance_valid(_last_attacker) and _last_attacker.alive and not is_ally(_last_attacker) \
			and Time.get_ticks_msec() / 1000.0 - _last_hit_time <= KO_CREDIT_TIME:
		_last_attacker.add_meter(KO_METER)
	alive = false
	_soup_time = 0.0
	_coffee_time = 0.0
	_sick_time = 0.0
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
	_nut_immune -= delta
	if _nut_time > 0.0:
		_update_nutshot(delta)
	if _strum_time > 0.0:
		_update_strum(delta)
	if _paint_time > 0.0 or _paint_mask.visible:
		_update_paint(delta)
	if _collar_time > 0.0:
		_collar_time -= delta
		_collar.visible = _collar_time > 0.0 and alive
		if _collar.visible:
			_collar.global_position = _neck_point().round()
			_collar.global_rotation = torso.global_rotation
			_collar.scale = Vector2(facing * _s, _s)
			_collar.queue_redraw()
	_update_squash(delta)
	_update_scorch(delta)
	_update_wet(delta)
	if _welt_time > 0.0:
		_welt_time -= delta
		(torso.get_node("Art") as Node2D).queue_redraw()
		# Steam rising off the stinging bum for the first second and a half.
		_steam_timer -= delta
		if alive and WELT_TIME - _welt_time < 1.6 and _steam_timer <= 0.0:
			_steam_timer = 0.2
			Vfx.steam(get_parent(), pelvis_point(false) + Vector2(-facing * 3.0, randf_range(-1.5, 1.5)) * _s, -facing)
	# Streaks behind a launched fighter.
	_streak_timer -= delta
	var speed := torso.linear_velocity.length()
	if stun_time > 0.0 and _stun_floor == 0.0 and speed > 320.0 and _streak_timer <= 0.0:
		_streak_timer = STREAK_INTERVAL
		Vfx.streak(get_parent(), torso.global_position, torso.linear_velocity, stats.vfx_color)
	var head: RigidBody2D = parts["Head"]
	_marker.global_position = head.global_position.round() + _marker_offset() * (1.6 * head_boost - 0.6)
	_update_face(delta)
	_voice_cooldown -= delta
	_dizzy_time -= delta
	_dizzy.visible = _dizzy_time > 0.0 and alive
	if _dizzy.visible:
		_dizzy.global_position = head.global_position.round() + Vector2(0, -9) * _hs * (2.0 * head_boost - 1.0)
		_dizzy.queue_redraw()
	_update_shadow()
	_update_aura(delta)
	_update_soup(delta)
	if _xray_time > 0.0:
		_xray_time -= delta
	_xray.visible = _xray_time > 0.0 and fmod(_xray_time, 0.1) > 0.04
	if _xray.visible:
		_xray.queue_redraw()


## Squash and stretch after a hit: the head and body squish flat, then wobble back like jelly.
func _update_squash(delta: float) -> void:
	if _squash_t < 0.0:
		return
	_squash_t += delta
	var a := _squash_amp * exp(-_squash_t * 11.0) * cos(_squash_t * 38.0)
	if _squash_t > 0.45:
		a = 0.0
		_squash_t = -1.0
	for part_name: String in ["Head", "Torso"]:
		var visual := parts[part_name].get_node("Art") as Node2D
		var k: float = visual.get_meta("art_scale")
		var m := a * (1.3 if part_name == "Head" else 0.8)
		visual.scale = Vector2(facing * k * (1.0 + m), k * (1.0 - m))


## Singed by the grill: smoke puffs off the body and it's darkened for a moment.
func _update_scorch(delta: float) -> void:
	if _scorch_time <= 0.0:
		return
	_scorch_time -= delta
	_scorch_puff -= delta
	if _scorch_puff <= 0.0 and alive:
		_scorch_puff = 0.08
		var at := torso.global_position + Vector2(randf_range(-6, 6), randf_range(-16, 6)) * _s
		Vfx.smoke(get_parent(), at, 1, Color(0.3, 0.28, 0.3, 0.75))
	if _sprite_material:
		_sprite_material.set_shader_parameter("scorch", clampf(_scorch_time, 0.0, 1.0) * 0.7)
	_redraw_all()


## A pulsing glow and rising sparkles in the fighter's colour while the ultimate is ready.
func _update_aura(delta: float) -> void:
	_aura.visible = alive and meter_full() and not ultimate.is_running()
	if not _aura.visible:
		return
	_aura.global_position = torso.global_position.round()
	_aura.queue_redraw()
	_aura_spark -= delta
	if _aura_spark <= 0.0:
		_aura_spark = 0.25
		var at := torso.global_position + Vector2(randf_range(-10, 10), randf_range(-8, 14)) * _s
		Vfx.sparks(get_parent(), at, stats.vfx_color.lightened(0.5), 1, 50.0, Vector2.UP)


func _paint_aura() -> void:
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 6.0)
	var r := (20.0 + 3.0 * pulse) * _s
	_aura.draw_circle(Vector2.ZERO, r, Color(stats.vfx_color, 0.10 + 0.08 * pulse))
	_aura.draw_circle(Vector2.ZERO, r * 0.7, Color(stats.vfx_color.lightened(0.4), 0.10 + 0.06 * pulse))
	_aura.draw_arc(Vector2.ZERO, r, 0.0, TAU, 28, Color(stats.vfx_color.lightened(0.3), 0.35 + 0.3 * pulse), 1.0)


## Running on soup or coffee: a glow, afterimages at speed, and a blink and a puff as it wears off.
func _update_soup(delta: float) -> void:
	if _sick_time > 0.0:
		_sick_time -= delta
		_burp -= delta
		if _burp <= 0.0:
			_burp = 1.2
			Vfx.smoke(get_parent(), face_point(), 2, Soup.SICK)
	if _soup_time > 0.0:
		_soup_time -= delta
		if _soup_time <= 0.0:
			Vfx.smoke(get_parent(), torso.global_position, 4)
			Audio.play_at("soaker_empty", torso.global_position, -6.0)
	if _coffee_time > 0.0:
		_coffee_time -= delta
		_hic -= delta
		if _hic <= 0.0:   # only the sound of it: no hop, like in a hiccup round
			_hic = randf_range(2.0, 3.5)
			Vfx.comic_word(get_parent(), face_point() + Vector2(0, -14), "HIC!", IrishCoffee.COFFEE_LIGHT)
			Audio.voice(fighter_id(), torso.global_position, false, -8.0, 1.45 * voice_pitch)
		if _coffee_time <= 0.0:
			Vfx.smoke(get_parent(), torso.global_position, 4)
			Audio.play_at("soaker_empty", torso.global_position, -6.0)
	_soup_glow.visible = _boost_shows(_soup_time) or _boost_shows(_coffee_time)
	if not is_souped() and not is_caffeinated():
		return
	_soup_glow.global_position = torso.global_position.round()
	_soup_glow.queue_redraw()
	_soup_ghost -= delta
	if _soup_ghost <= 0.0 and absf(torso.linear_velocity.x) > 90.0:
		_soup_ghost = 0.07
		Vfx.afterimage(get_parent(), self, Soup.SOUP_LIGHT if is_souped() else IrishCoffee.COFFEE_LIGHT)


## A boost with this many seconds left: it blinks at the end.
func _boost_shows(left: float) -> bool:
	return left > SOUP_WARNING or (left > 0.0 and fmod(left, 0.24) > 0.09)


func _paint_soup_glow() -> void:
	if _boost_shows(_soup_time):
		_paint_boost(25.0 * _s, Soup.SOUP, Soup.SOUP_LIGHT, _soup_time / SOUP_TIME)
	if _boost_shows(_coffee_time):   # outside the soup's ring, for whoever had both
		_paint_boost((29.0 if is_souped() else 25.0) * _s, IrishCoffee.COFFEE_LIGHT, IrishCoffee.CREAM, _coffee_time / COFFEE_TIME)


func _paint_boost(r: float, col: Color, light: Color, left: float) -> void:
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 90.0)
	_soup_glow.draw_circle(Vector2.ZERO, r, Color(col, 0.16 + 0.08 * pulse))
	_soup_glow.draw_circle(Vector2.ZERO, r * 0.7, Color(light, 0.16 + 0.08 * pulse))
	_soup_glow.draw_arc(Vector2.ZERO, r, -PI / 2.0, -PI / 2.0 + TAU * left, 32, light, 2.0)


## The lightning skeleton: dark bones along every body part, a skull with hollow eyes.
func _paint_xray() -> void:
	var ink := Color("1e1830")
	for part_name: String in parts:
		var part: RigidBody2D = parts[part_name]
		var shape: Shape2D = (part.get_child(0) as CollisionShape2D).shape
		var local_rot: float = (part.get_child(0) as CollisionShape2D).rotation
		if shape is CircleShape2D:   # the skull
			var c: Vector2 = part.global_position
			var r: float = shape.radius
			_xray.draw_circle(c, r * 0.85, ink)
			_xray.draw_circle(c, r * 0.6, Color.WHITE)
			var ahead := Vector2(facing * r * 0.3, 0)
			_xray.draw_circle(c + ahead + Vector2(-1.2, -0.5), 1.0, ink)
			_xray.draw_circle(c + ahead + Vector2(1.6, -0.5), 1.0, ink)
		elif shape is CapsuleShape2D:
			var half: float = shape.height / 2.0 - shape.radius * 0.5
			var axis := Vector2(0, half).rotated(part.global_rotation + local_rot)
			var a: Vector2 = part.global_position - axis
			var b: Vector2 = part.global_position + axis
			if part == torso:   # a spine and a couple of ribs
				_xray.draw_line(a, b, ink, 1.5)
				var across: Vector2 = axis.orthogonal().normalized() * shape.radius * 0.8
				for k: float in [0.25, 0.45, 0.65]:
					var p := a.lerp(b, k)
					_xray.draw_line(p - across, p + across, ink, 1.0)
			else:
				_xray.draw_line(a, b, ink, 1.5)
				_xray.draw_circle(a, 1.2, ink)
				_xray.draw_circle(b, 1.2, ink)


## Where the "P1" tag floats, relative to the head.
func _marker_offset() -> Vector2:
	return Vector2(0, -17 if stats.hair_style == "messy" else -14) * _hs


## Pick the face to draw: hurt and shouting faces last a moment, and the eyes blink now and then.
func _update_face(delta: float) -> void:
	_face_time -= delta
	_blink_timer -= delta
	var face := _face
	if _face_time <= 0.0:
		face = ""
		if _flail_time > 0.0 and not grounded:
			face = "launch"
		elif _dizzy_time > 0.0:
			face = "dizzy"
		elif stun_time > 0.0 or _sting_time > 0.0:
			face = "hurt"
		elif _getup_time > 0.0:
			face = "angry"
		elif is_attacking():
			face = "shout"
		elif _sick_time > 0.0:
			face = "queasy"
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
		if _collar_time > 0.0:   # a smashed guitar: notes go round instead of stars
			Vfx.draw_note(_dizzy, p.round() + Vector2(0, 2), 1 + i % 2,
					Vfx.NOTE_COLORS[i].darkened(0.25 if behind else 0.0), 0.6 if behind else 0.75)
			continue
		Vfx.draw_star(_dizzy, p.round(), 2.2 if behind else 2.8, Color("ffe14d").darkened(0.25 if behind else 0.0), true)


func _update_shadow() -> void:
	var from := torso.global_position
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, 260), WORLD_LAYER, _rids)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	_shadow.visible = not hit.is_empty() and alive
	if _shadow.visible:
		_shadow.global_position = (hit.position as Vector2).round()
		var height: float = maxf(0.0, hit.position.y - from.y - _ride_now())
		# Smaller and fainter the higher you are, so the shadow reads as distance to the floor.
		_shadow.scale = Vector2.ONE * _s * clampf(1.0 - height / 220.0, 0.4, 1.0)
		_shadow.modulate.a = clampf(1.0 - height / 180.0, 0.3, 1.0)


func _redraw_all() -> void:
	for visual in _visuals:
		visual.queue_redraw()


func _feet() -> Vector2:
	return torso.global_position + Vector2(0, _ride_now())


## The colour to draw with: white while the hit flash is on, dull grey once knocked out.
func _c(col: Color) -> Color:
	if _flash > 0.0:
		return Color.WHITE
	if not alive:
		return col.lerp(Color(0.55, 0.55, 0.6), 0.45)
	if _scorch_time > 0.0:
		return col.lerp(Color(col.r * 0.45, col.g * 0.38, col.b * 0.36, col.a), clampf(_scorch_time, 0.0, 1.0) * 0.7)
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
		"jacket":
			# A short zip jacket open over a tee (`accent`): a turn-down collar, the zip edge, a slanted pocket
			# and a ribbed waistband.
			_fill(ci, shirt, top)
			ci.draw_rect(Rect2(2, -8, 3, 11), _c(accent))                      # the tee
			ci.draw_rect(Rect2(4, -8, 1, 11), _c(accent.darkened(0.12)))
			ci.draw_rect(Rect2(1, -8, 1, 12), _c(top.darkened(0.35)))          # zip edge
			ci.draw_line(Vector2(-3, -1), Vector2(-1, 2), _c(top.darkened(0.35)), 0.8)   # slanted pocket
			ci.draw_rect(Rect2(-5, -6, 1, 9), _c(top.lightened(0.12)))         # light on the back
			_fill(ci, PackedVector2Array([Vector2(-5, -10), Vector2(1, -10), Vector2(3, -7), Vector2(0, -7),
					Vector2(-5, -8)]), top.lightened(0.06))                    # the collar
			ci.draw_rect(Rect2(-5, 3, 10, 3), _c(top.darkened(0.2)))           # ribbed waistband
			for x in [-4, -2, 0, 2]:
				ci.draw_rect(Rect2(x, 3, 1, 3), _c(top.darkened(0.32)))
		"jumper", "crewneck":
			# A plain knit crew neck: a soft rounded body, ribbed collar and hem (`accent`).
			_fill(ci, PackedVector2Array([Vector2(-5, -9), Vector2(5, -9), Vector2(6.5, -6), Vector2(6.5, 3),
					Vector2(5.5, 6), Vector2(-5.5, 6), Vector2(-6.5, 3), Vector2(-6.5, -6)]), top)
			ci.draw_rect(Rect2(-5.5, -6, 1, 9), _c(top.lightened(0.12)))
			ci.draw_rect(Rect2(2, -4, 3, 5), _c(top.darkened(0.05)))           # soft fold over the tummy
			ci.draw_rect(Rect2(-4, -9, 8, 2), _c(accent))                      # crew-neck collar
			ci.draw_rect(Rect2(-5.5, 3, 11, 3), _c(accent))                    # ribbed hem
			for x in [-5, -3, -1, 1, 3]:
				ci.draw_rect(Rect2(x, 3, 1, 3), _c(accent.darkened(0.15)))
		"raglan_tee":
			# A tee with raglan sleeves (`sleeve_color`) running up to the collar and a stripe across the chest.
			var sleeve := stats.sleeve_color
			_fill(ci, shirt, top)
			_fill(ci, PackedVector2Array([Vector2(-5, -9), Vector2(5, -9), Vector2(6, -6), Vector2(3, -5),
					Vector2(0, -7), Vector2(-3, -5), Vector2(-6, -6)]), sleeve)
			ci.draw_rect(Rect2(-5, -5, 1, 9), _c(top.lightened(0.12)))
			ci.draw_rect(Rect2(-5, -2, 11, 2), _c(accent))                     # the chest stripe
			ci.draw_rect(Rect2(-5, 0, 11, 1), _c(accent.darkened(0.2)))
			ci.draw_rect(Rect2(-3, -9, 6, 1), _c(sleeve.darkened(0.2)))        # collar
		"dress":
			# A skater dress: a fitted bodice, a sash at the waist (`accent`), a round collar and a skirt that
			# flares out over the top of the leggings.
			_fill(ci, PackedVector2Array([Vector2(-5, -9), Vector2(5, -9), Vector2(5.5, -6), Vector2(4.5, 2),
					Vector2(7.5, 11), Vector2(-7.5, 11), Vector2(-4.5, 2), Vector2(-5.5, -6)]), top)
			ci.draw_rect(Rect2(-4.5, -6, 1, 7), _c(top.lightened(0.12)))      # light on the back
			for x in [-4.5, -1.5, 1.5, 4.5]:                                   # pleats in the skirt
				ci.draw_line(Vector2(x * 0.7, 4), Vector2(x * 1.25, 10.5), _c(top.darkened(0.18)), 0.7)
			ci.draw_rect(Rect2(-7, 10, 14, 1), _c(top.darkened(0.25)))         # the hem
			ci.draw_rect(Rect2(-4.5, 0, 9, 2), _c(accent))                     # the sash
			ci.draw_rect(Rect2(-4.5, 1, 9, 1), _c(accent.darkened(0.15)))
			ci.draw_circle(Vector2(-4.5, 1), 1.3, _c(accent))                  # its bow at the back
			ci.draw_rect(Rect2(-3, -9, 7, 2), _c(accent))                      # round collar
			ci.draw_rect(Rect2(0, -8, 1, 1), _c(accent.darkened(0.2)))
		_:
			_fill(ci, shirt, top)
	_paint_welt(ci)


func _paint_welt(ci: Node2D) -> void:
	if _welt_time > 0.0:
		_draw_welt(ci, Vector2(-4.6, 7.4), 1.0)


## A swollen, throbbing red bum where the towel cracked: two shiny cheeks that pop out with an elastic
## overshoot and pulse like a heartbeat, shrinking away as the welt wears off.
func _draw_welt(ci: Node2D, at: Vector2, size: float) -> void:
	var age := WELT_TIME - _welt_time
	var pop := 1.0 - exp(-age * 8.0) * cos(age * 24.0)
	var beat := pow(absf(sin(age * 5.5)), 8.0)
	var k := maxf(pop * (1.0 + 0.2 * beat) * clampf(_welt_time / 0.5, 0.0, 1.0), 0.0) * size
	if k < 0.05:
		return
	var red := Color("f0384e").lerp(Color("ff7a8a"), beat * 0.6)
	for dy in [-1.4, 1.4]:
		var c := at + Vector2(0.0, dy) * k
		ci.draw_circle(c, 2.6 * k, _c(OUTLINE))
		ci.draw_circle(c, 2.0 * k, _c(red))
		ci.draw_circle(c + Vector2(-0.8, -0.7) * k, 0.6 * k, _c(Color("ffd0d8")))


## A hood bunched up behind the neck.
func _paint_hood(ci: Node2D, top: Color) -> void:
	_fill(ci, PackedVector2Array([Vector2(-1, -9), Vector2(-4, -12), Vector2(-7.5, -11), Vector2(-8, -7),
			Vector2(-6, -5)]), top.darkened(0.1))
	ci.draw_rect(Rect2(-6, -10, 2, 1), _c(top.lightened(0.12)))
	ci.draw_rect(Rect2(-4, -9, 2, 2), _c(top.darkened(0.35)))         # the inside of the hood


func _paint_head(ci: Node2D) -> void:
	if _sprite_art(ci):
		var face := (_face if _face != "" else "normal") if alive else "ko"
		if not _sprite_faces.has(face):
			face = FACE_FALLBACK.get(face, "normal")
		(ci.get_meta("sprite") as Sprite2D).texture = _sprite_faces.get(face, _sprite_faces.get("normal"))
		return
	var skin := stats.skin_color
	var hair := stats.hair_color
	if stats.hair_style == "long":
		# Long hair falling down the back, drawn behind the head.
		_fill(ci, PackedVector2Array([Vector2(2, -6), Vector2(-4, -7), Vector2(-7, -3), Vector2(-8, 5),
				Vector2(-9, 13), Vector2(-5, 15), Vector2(-3, 11), Vector2(-2, 5), Vector2(1, 1)]), hair)
		ci.draw_rect(Rect2(-7, 2, 1, 9), _c(hair.lightened(0.18)))
	elif stats.hair_style == "ponytail":
		# A high ponytail swinging out behind the head, drawn behind it.
		_fill(ci, PackedVector2Array([Vector2(-5, -7), Vector2(-8.5, -7.5), Vector2(-11, -5), Vector2(-12, 0),
				Vector2(-11, 6), Vector2(-9, 9), Vector2(-9.5, 4), Vector2(-8.5, -1), Vector2(-6, -3)]), hair)
		ci.draw_line(Vector2(-9.5, -5), Vector2(-10.5, 3), _c(hair.lightened(0.22)), 0.8)
		ci.draw_line(Vector2(-8, -4), Vector2(-9.5, 5), _c(hair.darkened(0.2)), 0.6)
	ci.draw_circle(Vector2.ZERO, 6.6, _c(OUTLINE))
	ci.draw_circle(Vector2.ZERO, 6.0, _c(skin))
	ci.draw_rect(Rect2(-4, 1, 3, 4), _c(skin.darkened(0.08)))     # shading on the back of the jaw
	ci.draw_rect(Rect2(6, -1, 1, 2), _c(skin))                     # nose
	ci.draw_rect(Rect2(6, 1, 1, 1), _c(skin.darkened(0.3)))
	ci.draw_rect(Rect2(-2, -2, 2, 3), _c(skin.darkened(0.15)))    # ear
	ci.draw_rect(Rect2(-1, -1, 1, 1), _c(skin.darkened(0.35)))
	ci.draw_circle(Vector2(1.2, 1.6), 1.2, _c(Color(1.0, 0.45, 0.45, 0.35)))   # rosy cheek
	if stats.hair_style in ["bald", "fringe"] and not stats.beard:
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
		"bun":
			# Swept back from the face into a twisted bun with a hairpin through it.
			ci.draw_line(Vector2(-7.0, -8.5), Vector2(-4.0, -11.5), _c(OUTLINE), 1.4)   # the hairpin
			ci.draw_line(Vector2(-7.0, -8.5), Vector2(-4.0, -11.5), _c(Color("a8a6b0")), 0.7)
			ci.draw_circle(Vector2(-3.8, -11.7), 0.9, _c(Color("8c8a94")))
			ci.draw_circle(Vector2(-6.5, -6.5), 4.0, _c(OUTLINE))
			ci.draw_circle(Vector2(-6.5, -6.5), 3.4, _c(hair))
			ci.draw_arc(Vector2(-6.5, -6.5), 1.8, 0.5, 4.5, 8, _c(hair.lightened(0.25)), 0.8)   # the twist
			_fill(ci, PackedVector2Array([Vector2(5.5, -3), Vector2(4.5, -5.5), Vector2(1, -7), Vector2(-4, -6.5),
					Vector2(-6.8, -3), Vector2(-6, 1.5), Vector2(-3.5, 0), Vector2(-2.5, -3.5), Vector2(1, -4.5),
					Vector2(3.5, -4)]), hair)
			ci.draw_rect(Rect2(-2, -6, 4, 1), _c(hair.lightened(0.25)))
			ci.draw_rect(Rect2(-3.5, -1, 1, 3), _c(hair))               # a wisp behind the ear
			ci.draw_rect(Rect2(2, -4, 3, 1), _c(hair.darkened(0.1)))    # eyebrow
		"buzz":
			# Clipped short all over, close to the head.
			_fill(ci, PackedVector2Array([Vector2(5.5, -3), Vector2(5, -5.5), Vector2(2, -7), Vector2(-3, -6.8),
					Vector2(-6.4, -3.5), Vector2(-6.6, 1), Vector2(-4.5, 2.5), Vector2(-3, -1), Vector2(0, -2.5),
					Vector2(3, -3.2)]), hair)
			ci.draw_rect(Rect2(-2, -6, 4, 1), _c(hair.lightened(0.25)))
			ci.draw_rect(Rect2(2, -4, 3, 1), _c(hair.darkened(0.15)))   # eyebrow
		"short":
			# Short and combed over, the hairline pulled back at the temple and thin on the crown.
			_fill(ci, PackedVector2Array([Vector2(4.5, -4.5), Vector2(4, -6.5), Vector2(1, -7.2), Vector2(-3, -6.8),
					Vector2(-6.4, -3.5), Vector2(-6.6, 1), Vector2(-4.5, 2.5), Vector2(-3, -1), Vector2(-0.5, -3),
					Vector2(2, -4)]), hair)
			ci.draw_rect(Rect2(-1, -6.5, 4, 1), _c(hair.lightened(0.25)))
			ci.draw_rect(Rect2(-4.5, -6, 2, 1), _c(skin.lightened(0.1)))   # the thin crown
			ci.draw_rect(Rect2(2, -4, 3, 1), _c(hair.darkened(0.15)))   # eyebrow
		"ponytail":
			# Swept back from a side-parted fringe, tied up high at the back with a red scrunchie.
			_fill(ci, PackedVector2Array([Vector2(6, -2.5), Vector2(5.5, -5.5), Vector2(1.5, -7.2), Vector2(-4, -6.8),
					Vector2(-6.8, -3), Vector2(-6.2, 1.5), Vector2(-4, 0.5), Vector2(-3, -3), Vector2(1, -4),
					Vector2(3.5, -3.6)]), hair)
			ci.draw_rect(Rect2(-2, -6, 4, 1), _c(hair.lightened(0.25)))
			ci.draw_circle(Vector2(-6, -5.6), 1.9, _c(OUTLINE))                # the scrunchie
			ci.draw_circle(Vector2(-6, -5.6), 1.3, _c(Color("e0344a")))
			ci.draw_rect(Rect2(2, -4, 3, 1), _c(hair.darkened(0.1)))    # eyebrow
		"fringe":
			# Bald on top, a grey horseshoe of hair round the back of the head and over the ear.
			_fill(ci, PackedVector2Array([Vector2(1, -3.5), Vector2(-3, -4.5), Vector2(-6.4, -2.5), Vector2(-6.6, 1.5),
					Vector2(-4.5, 3.5), Vector2(-3, 1), Vector2(-1, 0.5), Vector2(1.5, -1.5)]), hair)
			ci.draw_rect(Rect2(-5, -3, 2, 1), _c(hair.lightened(0.25)))
			ci.draw_rect(Rect2(2, -4, 3, 1), _c(hair.darkened(0.1)))    # bushy eyebrow
			ci.draw_rect(Rect2(-2, -5.5, 3, 1), _c(Color(1, 1, 1, 0.7)))   # the shine
	if stats.beard:
		# A short beard along the jaw and a moustache under the nose.
		_fill(ci, PackedVector2Array([Vector2(-1.5, 1), Vector2(1, 2.5), Vector2(4, 2.2), Vector2(6.5, 3),
				Vector2(5.5, 6), Vector2(2, 7), Vector2(-1, 5.5), Vector2(-2.5, 3)]), hair)
		ci.draw_rect(Rect2(4, 1.5, 3, 1), _c(hair.darkened(0.1)))
		ci.draw_rect(Rect2(5, 3, 1.5, 0.8), _c(skin.darkened(0.45)))   # the mouth in the beard
	if stats.glasses:
		# Round wire rims over the eye, with the arm running back to the ear.
		var wire := _c(Color("6e6a76"))
		ci.draw_arc(Vector2(3.4, -1.2), 2.1, 0.0, TAU, 14, wire, 0.6)
		ci.draw_line(Vector2(1.3, -1.4), Vector2(-1.0, -1.2), wire, 0.6)
		ci.draw_rect(Rect2(4.2, -2.6, 0.7, 0.7), _c(Color(1, 1, 1, 0.8)))


## Eyes and mouth by mood: normal, blinking, hurt (squeezed eye, open mouth, sweat drop),
## shouting (angry brow, open mouth) and knocked out (x_x).
## The face is seen from the side, so the mouth sits towards the front of the head (+x).
func _paint_face(ci: Node2D, skin: Color) -> void:
	var ink := _c(Color("18141c"))
	var face := _face if alive else "ko"
	face = FACE_FALLBACK.get(face, face)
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
	face = FACE_FALLBACK.get(face, face)
	var lip := Color("b8485a") if stats.hair_style in ["long", "ponytail"] else skin.darkened(0.5)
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
	if stats.outfit in ["raglan_tee", "dress"]:   # a short sleeve over a bare arm
		_paint_capsule(ci, stats.skin_color)
		_fill(ci, PackedVector2Array([Vector2(-2.6, -6), Vector2(2.6, -6), Vector2(2.6, 0), Vector2(-2.6, 0)]),
				stats.sleeve_color)
		return
	_paint_capsule(ci, stats.top_color)
	ci.draw_rect(Rect2(-1, -3, 1, 6), _c(stats.top_color.lightened(0.12)))
	if stats.outfit == "sweater":
		_paint_cable(ci, 0.5, -4, 4)


func _paint_forearm(ci: Node2D) -> void:
	if _sprite_art(ci):
		return
	var top := stats.top_color
	if stats.outfit in ["raglan_tee", "dress"]:   # a bare forearm
		_fill(ci, PackedVector2Array([Vector2(-1.8, -5), Vector2(1.8, -5), Vector2(1.8, 3), Vector2(-1.8, 3)]),
				stats.skin_color)
		if stats.watch:
			ci.draw_rect(Rect2(-1.8, 1, 3.6, 1.2), _c(Color("5a3e2c")))
	else:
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
	elif stats.outfit in ["jumper", "raglan_tee"]:
		ci.draw_rect(Rect2(-2.5, 0, 5, 2), _c(pants.lightened(0.1)))  # rolled-up trouser cuff
		ci.draw_rect(Rect2(-2.5, 1, 5, 1), _c(pants.darkened(0.1)))
	match stats.shoe_style:
		"slip_on":
			# A low slip-on with a white sole.
			_fill(ci, PackedVector2Array([Vector2(-3, 3), Vector2(2, 3), Vector2(5, 5), Vector2(5, 7), Vector2(-3, 7)]),
					shoe)
			ci.draw_rect(Rect2(-2, 4, 3, 1), _c(shoe.lightened(0.18)))
			ci.draw_rect(Rect2(-2, 6, 7, 1), _c(accent))
		"oxford":
			# A rounded leather lace-up with a dark sole and a little heel.
			_fill(ci, PackedVector2Array([Vector2(-3, 2), Vector2(2, 2), Vector2(5, 4), Vector2(5.5, 6), Vector2(-3, 6)]),
					shoe)
			ci.draw_rect(Rect2(0, 2.5, 2, 1), _c(shoe.lightened(0.3)))      # laces
			ci.draw_rect(Rect2(3.5, 4, 1, 1), _c(shoe.lightened(0.25)))     # toe shine
			ci.draw_rect(Rect2(-3, 6, 9, 1), _c(accent))                    # sole
			ci.draw_rect(Rect2(-3, 6, 2, 1.5), _c(accent))                  # heel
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


## A soft contact shadow: a wide, faint penumbra around a darker core right under the feet.
func _paint_shadow() -> void:
	_shadow.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.28))
	var col := Color(0.12, 0.06, 0.16)
	for ring in [[17.0, 0.12], [14.0, 0.14], [11.0, 0.16], [7.5, 0.2]]:
		_shadow.draw_circle(Vector2.ZERO, ring[0], Color(col, ring[1]))
	_shadow.draw_set_transform(Vector2.ZERO)


## A "P1" tag with a little arrow above the head, in the player's colour.
func _paint_marker() -> void:
	var font := SuburbArt.heading_font()
	var text := "CPU" if input_slot >= 0 else "P%d" % (player_index + 1)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	var at := Vector2(-width / 2.0, -5)
	_marker.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 3, OUTLINE)
	_marker.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, color)
	var arrow := PackedVector2Array([Vector2(-3, -2), Vector2(3, -2), Vector2(0, 1)])
	_marker.draw_colored_polygon(PackedVector2Array([Vector2(-4, -3), Vector2(4, -3), Vector2(0, 2)]), OUTLINE)
	_marker.draw_colored_polygon(arrow, color)
