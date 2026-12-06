class_name DadSneezeUltimate
extends Ultimate
## Chris: DAD SNEEZE. The famous dad sneeze that rattles the windows three houses down. He plants his feet and
## winds up ("ah... ah... AHH...") with his head tipping back, then lets rip: "CHOO!" A sonic boom rolls out
## from his face and pushes EVERYONE away, in every direction. In front of him it's a huge launch; behind him
## it's a weaker shove. Loose weapons and props get blown away too.
## Counterplay: the wind-up is loud and slow, and a heavy hit on him during it chokes the sneeze back
## (the ultimate is lost). Behind him, or far away, the wave is much weaker; blocking halves it.
## Afterwards he sniffs and says "'scuse me", wide open.

const WINDUP := 1.05            # ah... ah... AHH...
const WAVE_SPEED := 1500.0      # how fast the boom rolls outward
const RANGE := 560.0            # past this the wave has died out
const MIN_POWER := 0.3          # what's left of the push at the edge of the range
const FRONT_DAMAGE := 18.0
const BACK_DAMAGE := 6.0
const FRONT_KNOCKBACK := 1000.0
const BACK_KNOCKBACK := 400.0
const LIFT := 0.45              # the push angles upward a bit, so people fly instead of sliding
const RECOIL := Vector2(-160, -100)   # Chris rocks back from his own sneeze (x is in facing direction)
const PROP_PUSH := 520.0
const PROP_DAMAGE := 60.0       # what the wave does to a crate or fence in front of him (less further out)

var _sneezed := false
var _origin := Vector2.ZERO
var _sneeze_facing := 1
var _radius := 0.0
var _done: Array[Node] = []
var _boom: SonicBoom
var _words_shown := 0


func _init() -> void:
	title = "DAD SNEEZE"
	wind_down = 0.9
	invulnerable_while_active = false   # the wind-up can be punched: the sneeze gets choked back


func _on_begin() -> void:
	_sneezed = false
	_radius = 0.0
	_done.clear()
	_words_shown = 0
	Audio.play_at("sneeze_build", torso_pos(), 0.0, 1.0, 0.03)


func _active(delta: float, move: float, _vertical: float) -> bool:
	if not _sneezed:
		return _windup_step(move)
	# The wave rolls outward; everyone it reaches gets pushed once.
	_radius += WAVE_SPEED * delta
	_sweep()
	return _radius >= RANGE


func _windup_step(move: float) -> bool:
	# He can still turn round to aim the big one.
	if absf(move) > 0.3:
		fighter.facing = 1 if move > 0.0 else -1
	var v := fighter.torso.linear_velocity
	if fighter.grounded:
		fighter.set_velocity(Vector2(0.0, v.y))   # feet planted
	var k := t / WINDUP
	fighter._set_face("blink" if fmod(t, 0.35) < 0.25 else "hurt", 0.1)   # squinting, nose twitching
	# The head tips further back with every "ah".
	var base := fighter.torso.global_rotation
	fighter._drive(fighter.parts["Head"], base - fighter.facing * (0.15 + 0.5 * k), 25.0, 0.5)
	var words := ["ah...", "ah...", "AHH..."]
	var due := int(k * 3.0 + 0.2)
	while _words_shown < mini(due, 3):
		Vfx.comic_word(arena(), _head() + Vector2(-fighter.facing * 6, -20 - 6 * _words_shown),
				words[_words_shown], Color("ffe9a8").lerp(Color("ff8a5c"), _words_shown / 2.0), _words_shown == 2)
		_words_shown += 1
	if t >= WINDUP:
		_sneeze()
	return false


func _sneeze() -> void:
	_sneezed = true
	_sneeze_facing = fighter.facing
	_origin = _head() + Vector2(fighter.facing * 8, 2)
	fighter._set_face("shout", 0.6)
	# Rocked back by his own sneeze: the head snaps forward.
	fighter.set_velocity(Vector2(RECOIL.x * fighter.facing, RECOIL.y))
	fighter._drive(fighter.parts["Head"], fighter.torso.global_rotation + fighter.facing * 0.6, 60.0, 1.0)
	_boom = SonicBoom.new()
	_boom.facing = _sneeze_facing
	_boom.reach = RANGE
	_boom.speed = WAVE_SPEED
	arena().add_child(_boom)
	_boom.global_position = _origin
	fighter.hit_landed.emit(5.0, _origin, Color("dff4ff"))   # the big screen shake and hit-stop
	Vfx.sparks(arena(), _origin, Color("dff4ff"), 26, 420.0, Vector2(fighter.facing, -0.1))   # the spray
	Vfx.comic_word(arena(), _origin + Vector2(fighter.facing * 30, -26), "CHOO!", Color("bfe8ff"), true)
	Audio.play_at("sneeze", _origin, 0.0, 1.0, 0.03)


func _sweep() -> void:
	for e in enemies():
		if e in _done:
			continue
		var d := e.torso.global_position - _origin
		if d.length() > _radius:
			continue
		_done.append(e)
		var in_front := signf(d.x) == float(_sneeze_facing) or absf(d.x) < 6.0
		var fall := clampf(1.0 - d.length() / RANGE, MIN_POWER, 1.0)
		var dir := Vector2(d.x if absf(d.x) > 1.0 else float(_sneeze_facing), 0.0).normalized()
		dir = (dir + Vector2(0, -LIFT) + Vector2(0, d.normalized().y * 0.4)).normalized()
		if in_front:
			hit(e, FRONT_DAMAGE * fall, dir * FRONT_KNOCKBACK * fall, 2.0 + 2.0 * fall,
					"WHOOSH!" if fall > 0.7 else "")
		else:
			hit(e, BACK_DAMAGE * fall, dir * BACK_KNOCKBACK * fall, 1.5)
	# Loose weapons and props (Kai's crate) get blown away too.
	for node in arena().get_children():
		var body := node as RigidBody2D
		if body == null or body in _done:
			continue
		if not (body.is_in_group("weapons") or body.has_method("struck")):
			continue
		if body.is_in_group("weapons") and body.get("holder") != null:
			continue
		var d := body.global_position - _origin
		if d.length() > _radius:
			continue
		_done.append(body)
		var fall := clampf(1.0 - d.length() / RANGE, MIN_POWER, 1.0)
		var away := Vector2(signf(d.x) if absf(d.x) > 1.0 else float(_sneeze_facing), -LIFT).normalized()
		body.linear_velocity += away * PROP_PUSH * fall
	# The level's crates, bins and fences in front of him get blown to bits.
	var level: Level = arena().get("level")
	if level == null:
		return
	for prop in level.props:
		if prop.broken or prop in _done:
			continue
		var d := prop.global_position - _origin
		if d.length() > _radius or (signf(d.x) != float(_sneeze_facing) and absf(d.x) > 6.0):
			continue
		_done.append(prop)
		prop.damage(PROP_DAMAGE * clampf(1.0 - d.length() / RANGE, MIN_POWER, 1.0), d, fighter)


func _on_wind_down() -> void:
	Vfx.comic_word(arena(), _head() + Vector2(0, -22), "'scuse me", Color("c8c4d0"), false)
	Audio.play_at("sniff", _head(), -2.0)


func _wind_down_step(_delta: float) -> void:
	fighter._set_face("blink" if t < 0.5 else "", 0.1)
	if fighter.grounded:
		var v := fighter.torso.linear_velocity
		fighter.set_velocity(Vector2(v.x * 0.85, v.y))


func pose_overrides() -> Dictionary:
	if phase == Phase.FREEZE or (phase == Phase.ACTIVE and not _sneezed):
		# Winding up: leaning back, arms lifting out to the sides, one hand rising to the face.
		var k := clampf(t / WINDUP, 0.0, 1.0) if phase == Phase.ACTIVE else 0.0
		return {"UpperArmL": [-0.5 - 0.6 * k, 30.0], "LowerArmL": [0.6, 30.0],
				"UpperArmR": [0.9 + 0.8 * k, 30.0], "LowerArmR": [1.4 + 0.6 * k, 30.0],
				"UpperLegL": [0.35, 30.0], "LowerLegL": [-0.2, 30.0],
				"UpperLegR": [-0.3, 30.0], "LowerLegR": [-0.1, 30.0]}
	if phase == Phase.ACTIVE:
		# CHOO: doubled forward, arms flung back, legs braced wide.
		return {"UpperArmL": [-1.6, 45.0], "LowerArmL": [-0.3, 45.0],
				"UpperArmR": [-1.4, 45.0], "LowerArmR": [-0.3, 45.0],
				"UpperLegL": [0.55, 40.0], "LowerLegL": [-0.15, 40.0],
				"UpperLegR": [-0.5, 40.0], "LowerLegR": [-0.1, 40.0]}
	if phase == Phase.WIND_DOWN:
		# Wiping his nose with the back of his hand.
		return {"UpperArmR": [1.1, 30.0], "LowerArmR": [2.0, 30.0]}
	return {}


func _on_end() -> void:
	_done.clear()
	# Punched during the wind-up: the sneeze is lost.
	if not _sneezed and fighter.alive and fighter.is_inside_tree() and not fighter.is_queued_for_deletion():
		Vfx.comic_word(arena(), _head() + Vector2(0, -22), "...nope", Color("c8c4d0"), false)
	_sneezed = true


func _head() -> Vector2:
	return (fighter.parts["Head"] as RigidBody2D).global_position


## The sonic boom: rings rolling out from his face, bright and thick in front of him, thin behind, with
## streaks of wind and a few droplets. Frees itself when the last ring has faded.
class SonicBoom extends Node2D:
	var facing := 1
	var reach := 560.0
	var speed := 1500.0
	var _t := 0.0

	func _ready() -> void:
		z_index = 18

	func _process(delta: float) -> void:
		_t += delta
		if _t > reach / speed + 0.35:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var front_from := -PI / 2.0 if facing > 0 else PI / 2.0
		for i in 3:
			var r := speed * (_t - i * 0.07)
			if r <= 0.0:
				continue
			var a := clampf(1.0 - r / reach, 0.0, 1.0)
			if a <= 0.0:
				continue
			var col := Color("e6f6ff")
			# Behind: a thin full circle.
			draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, Color(col, 0.35 * a), 1.5 + 1.5 * a)
			# In front: a thick bright half-ring with an icy edge.
			draw_arc(Vector2.ZERO, r, front_from, front_from + PI, 48, Color(col, 0.9 * a), 3.0 + 9.0 * a)
			draw_arc(Vector2.ZERO, r - 6.0 - 4.0 * a, front_from, front_from + PI, 48,
					Color("8fd3ff", 0.6 * a), 2.0 + 3.0 * a)
		# Wind streaks blasting forward.
		var k := clampf(_t / 0.4, 0.0, 1.0)
		if k < 1.0:
			for j in 7:
				var y := (j - 3) * 9.0
				var start := 20.0 + 260.0 * k + (j % 3) * 18.0
				var length := 50.0 + 30.0 * float(j % 2)
				draw_line(Vector2(facing * start, y * (1.0 + k)), Vector2(facing * (start + length), y * (1.0 + 1.5 * k)),
						Color(1, 1, 1, 0.8 * (1.0 - k)), 2.0)
