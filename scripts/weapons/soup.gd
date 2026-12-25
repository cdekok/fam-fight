class_name Soup
extends Weapon
## A pan of Grandma's tomato soup that now and then drops from the sky. Two ways to use it:
##   attack button: drink it (a few gulps, then you're faster and stronger for a while: Fighter.soup_up). A big hit
##   while drinking knocks it out of your hands, and then anybody can have it.
##   pick-up button: throw it. Hot soup all over whoever it hits, but then it's gone.
## Now and then it's secretly Mom's UNOX soup from a tin: drinking it costs HP and makes you slower for a while
## (Fighter.sicken; it never knocks anyone out). Look closely before you drink: it's a duller orange, and there's no basil on top.
## Unlike the other weapons it always hangs upright, so its art is drawn the way it looks: -Y is up.

const DRINK_TIME := 0.8
const HOLD_OUT := 8.0        # the middle of the pan is this far in front of the fist
const LOB := 100.0           # extra upward speed of a throw: it breaks on the floor, so it has to get there in the air
const TILT := 1.1            # radians it tips toward the mouth by the last gulp
const ENAMEL := Color("e9edf2")
const ENAMEL_SHADE := Color("bcc6d4")
const RIM := Color("3d5a8c")
const SOUP := Color("e2432a")
const SOUP_LIGHT := Color("ff7a4a")
const BASIL := Color("4fa04a")
const MOMS_DAMAGE := 18.0
const MOMS_SOUP := Color("cf6a35")
const MOMS_LIGHT := Color("e39a5c")
const SICK := Color("9ccc4a")

## How often it's Mom's soup (the debug scripts set it to 0 or 1).
static var moms_chance := 0.25

var moms := randf() < moms_chance

var _gone := false
var _steam_t := 0.0


func _init() -> void:
	weapon_name = "Tomato Soup"
	counts_as_drop = false   # a snack on the side, like the sushi
	throw_damage = 10.0
	throw_knockback = 300.0
	throw_lift = 110.0
	throw_speed = 460.0
	throw_spin = 9.0
	mass = 0.8
	z_index = 3
	swing_sound = "slurp"
	throw_hit_sound = "bonk"
	land_sound = "clatter"
	hit_word = "SPLOSH!"
	tip = Vector2(0, -4)


func _ready() -> void:
	super()
	rotation = 0.0   # don't spill
	angular_velocity = 0.0
	lock_rotation = true


func _build() -> void:
	var box := RectangleShape2D.new()
	box.size = Vector2(16, 11)
	_add_shape(box, Vector2.ZERO)
	for side: float in [-1.0, 1.0]:
		_add_poly(rect_points(Vector2(side * 9.5 - 1.5, -3), Vector2(side * 9.5 + 1.5, 0)), RIM)   # the handles
	_add_poly(PackedVector2Array([Vector2(-6, -7), Vector2(-3, -8.5), Vector2(3, -8.5), Vector2(6, -7), Vector2(6, -5),
			Vector2(-6, -5)]), _soup_color())   # filled to the brim, and then some
	_add_poly(rect_points(Vector2(-3, -7.7), Vector2(0, -6.7)), MOMS_LIGHT if moms else SOUP_LIGHT, 0, false)
	if not moms:
		_add_poly(rect_points(Vector2(2, -8), Vector2(4, -7)), BASIL, 0, false)
	_add_poly(PackedVector2Array([Vector2(-8, -5), Vector2(8, -5), Vector2(8, 4), Vector2(6.5, 5.5), Vector2(-6.5, 5.5),
			Vector2(-8, 4)]), ENAMEL, 1)
	_add_poly(rect_points(Vector2(-7, 3), Vector2(7, 5)), ENAMEL_SHADE, 1, false)
	_add_poly(rect_points(Vector2(-8.5, -6), Vector2(8.5, -4)), RIM, 2)
	_add_poly(circle_points(Vector2(0, 0.5), 2.5), SOUP, 2, false)   # a tomato on the front
	_add_poly(rect_points(Vector2(-1, -2.8), Vector2(1, -1.6)), BASIL, 2, false)


func _soup_color() -> Color:
	return MOMS_SOUP if moms else SOUP


## The bits that fly when it breaks.
func _pot_color() -> Color:
	return ENAMEL


func grab_point() -> Vector2:
	return global_position


## Held out in front, and tipped toward the mouth gulp by gulp.
func follow_hand(forearm: RigidBody2D) -> void:
	super(forearm)
	if holder == null:
		return
	global_position.x += holder.facing * HOLD_OUT
	global_rotation = -holder.facing * TILT * clampf(_attack_t / DRINK_TIME, 0.0, 1.0)


func attack_time() -> float:
	return DRINK_TIME + 0.05


func arm_pose() -> Vector3:
	if _attack_t >= 0.0:
		return Vector3(1.0 + sin(_attack_t * 24.0) * 0.08, 2.1, 40.0)
	return HOLD_POSE


func _attack_step() -> void:
	if _gone or holder == null or _attack_t < DRINK_TIME:
		return
	_gone = true
	var eater := holder
	holder = null
	_attack_t = -1.0
	eater.weapon = null
	_drunk(eater, eater.face_point())
	remove_from_group("weapons")
	Replay.retire(self)


## It's down the hatch: what it does to them.
func _drunk(eater: Fighter, at: Vector2) -> void:
	if moms:
		eater.sicken(MOMS_DAMAGE)
		Vfx.sparks(get_parent(), at, MOMS_SOUP, 14, 150.0, Vector2(eater.facing, -0.3))   # spat right out
		Vfx.smoke(get_parent(), at, 4, SICK)
		Vfx.comic_word(get_parent(), at + Vector2(0, -12), "BLEH! MOM'S UNOX SOUP!", SICK, true)
		return
	eater.soup_up()
	Vfx.sparks(get_parent(), at, SOUP_LIGHT, 14, 170.0, Vector2.UP)
	Vfx.shockwave(get_parent(), eater.torso.global_position, 0.8)
	Vfx.comic_word(get_parent(), at + Vector2(0, -12), "SOUPER!", SOUP_LIGHT, true)


# --- Thrown: wherever it ends up, the soup is wasted --------------------------

func release(velocity: Vector2, spin: float, thrower: Fighter) -> void:
	super(velocity - Vector2(0, LOB if thrower else 0.0), spin if thrower else 0.0, thrower)


func _on_released() -> void:
	lock_rotation = _thrown_time <= 0.0   # knocked out of the hands it stays upright
	if lock_rotation:
		global_rotation = 0.0


func _on_throw_hit(other: Fighter) -> void:
	other.scorch(1.0)   # still hot


func _on_throw_landed() -> void:
	_spill()


func _end_throw() -> void:
	super()
	_spill()


func _spill() -> void:
	if _gone:
		return
	_gone = true
	remove_from_group("weapons")
	Vfx.sparks(get_parent(), global_position, _soup_color(), 16, 170.0, Vector2.UP)
	Vfx.sparks(get_parent(), global_position, _pot_color(), 4, 120.0)
	Vfx.smoke(get_parent(), global_position, 3)
	Audio.play_at("paint_splat", global_position, -3.0)
	Audio.play_at("clatter", global_position, -6.0)
	Replay.retire(self)


func _process(delta: float) -> void:
	super(delta)
	_steam_t -= delta
	if _steam_t <= 0.0 and _thrown_time <= 0.0:
		_steam_t = 0.45
		Vfx.steam(get_parent(), to_global(Vector2(randf_range(-4, 4), -10)), 0.0)
