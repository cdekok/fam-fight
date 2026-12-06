class_name CannonballUltimate
extends Ultimate
## Chris: CANNONBALL! "Watch this!" He leaps straight up out of the frame. A target shadow shows where he'll
## come down, and he steers it for a moment. Then he crashes down tucked into a cannonball: a shockwave launches
## everyone standing on the same platform, and landing right on someone launches them hard.
## Counterplay: be in the air when he lands (the shockwave only hits fighters standing on that surface).

const RISE_SPEED := 950.0
const CEILING := -250.0       # out of the top of the frame
const HOVER_TIME := 1.2
const STEER_SPEED := 230.0
const X_LIMIT := 300.0        # stay over solid ground
const DROP_SPEED := 1000.0
const DIRECT_RADIUS := 38.0   # torso to torso: landing on someone
const DIRECT_DAMAGE := 22.0
const DIRECT_KNOCKBACK := Vector2(320, -760)
const SPLASH_DAMAGE := 12.0
const SPLASH_KNOCKBACK := Vector2(380, -560)
const SPLASH_RANGE := 300.0   # the shockwave weakens with distance along the platform

enum Step { RISE, HOVER, DROP }

var _step := Step.RISE
var _step_t := 0.0
var _marker: LandingMarker


func _init() -> void:
	title = "CANNONBALL!"
	wind_down = 0.8
	invulnerable_while_active = true


func _on_begin() -> void:
	_step = Step.RISE
	_step_t = 0.0
	Vfx.dust(arena(), fighter._feet(), 10, 1.6)
	Vfx.shockwave(arena(), fighter._feet(), 0.8)
	Audio.play_at("jump", fighter._feet(), 0.0, 0.7)
	Audio.play_at("whoosh_big", torso_pos(), 0.0, 0.7)


func _active(delta: float, move: float, _vertical: float) -> bool:
	_step_t += delta
	match _step:
		Step.RISE:
			fighter.set_velocity(Vector2(0, -RISE_SPEED))
			if torso_pos().y <= CEILING or _step_t > 0.7:
				_step = Step.HOVER
				_step_t = 0.0
				fighter.visible = false
				_marker = LandingMarker.new()
				_marker.color = fighter.stats.vfx_color
				arena().add_child(_marker)
		Step.HOVER:
			var vx := move * STEER_SPEED
			var x := torso_pos().x
			if (x <= -X_LIMIT and vx < 0.0) or (x >= X_LIMIT and vx > 0.0):
				vx = 0.0
			fighter.set_velocity(Vector2(vx, 0.0))
			if absf(move) > 0.2:
				fighter.facing = 1 if move > 0.0 else -1
			_marker.k = _step_t / HOVER_TIME
			_marker.global_position = _ground_below(x)
			if _step_t >= HOVER_TIME:
				_step = Step.DROP
				_step_t = 0.0
				fighter.visible = true
				fighter.set_velocity(Vector2(0, DROP_SPEED))
				Audio.play_at("weapon_fall", _marker.global_position, 0.0, 0.8, 0.0)
		Step.DROP:
			fighter.set_velocity(Vector2(0, DROP_SPEED))
			if _marker:
				_marker.k = 1.0
			# Landing on someone: hit before the bodies collide, or he'd crush them through the floor.
			for e in enemies():
				if e.torso.global_position.distance_to(torso_pos()) <= DIRECT_RADIUS:
					_impact()
					return true
			if fighter.grounded or (_step_t > 0.05 and fighter.torso.linear_velocity.y < DROP_SPEED * 0.3):
				_impact()
				return true
			if torso_pos().y > 300.0:   # missed everything: straight down out of the arena
				return true
	return false


func _ground_below(x: float) -> Vector2:
	var from := Vector2(x, CEILING)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, 600), Fighter.WORLD_LAYER)
	var hit := fighter.get_world_2d().direct_space_state.intersect_ray(query)
	return hit.position if hit else from + Vector2(0, 400)


func _impact() -> void:
	var at := fighter._feet()
	var ground := fighter.ground_body
	fighter.set_velocity(Vector2(0, 60))
	# Landed on someone mid-air: the shockwave spreads over whatever they were standing on.
	if ground == null:
		for e in enemies():
			if e.torso.global_position.distance_to(torso_pos()) <= DIRECT_RADIUS and e.ground_body:
				ground = e.ground_body
				at = Vector2(torso_pos().x, e._feet().y)
	for e in enemies():
		var d := e.torso.global_position - at
		var away := signf(d.x) if absf(d.x) > 1.0 else (1.0 if randf() < 0.5 else -1.0)
		if e.torso.global_position.distance_to(torso_pos()) <= DIRECT_RADIUS:
			hit(e, DIRECT_DAMAGE, Vector2(away * DIRECT_KNOCKBACK.x, DIRECT_KNOCKBACK.y), 5.0, "SPLOOSH!")
		elif e.grounded and ground != null and e.ground_body == ground:
			var k := clampf(1.0 - absf(d.x) / SPLASH_RANGE, 0.45, 1.0)
			hit(e, SPLASH_DAMAGE, Vector2(away * SPLASH_KNOCKBACK.x * k, SPLASH_KNOCKBACK.y * k), 2.5)
	fighter.hit_landed.emit(5.0, at, fighter.stats.vfx_color)
	Vfx.shockwave(arena(), at, 4.0)
	Vfx.shockwave(arena(), at, 2.2)
	Vfx.dust(arena(), at, 18, 3.0)
	Vfx.smoke(arena(), at + Vector2(0, -4), 12)
	Vfx.sparks(arena(), at, Color("8fd3ff"), 22, 320.0, Vector2.UP)   # the "splash"
	Vfx.comic_word(arena(), at + Vector2(0, -26), "KER-SPLASH!", Color("8fd3ff"), true)
	Audio.play_at("cannonball", at)
	if _marker:
		_marker.queue_free()
		_marker = null


func _wind_down_step(delta: float) -> void:
	fighter._set_face("hurt", 0.1)
	# Stuck in the crater: no bouncing back up off the impact.
	for part: RigidBody2D in fighter.parts.values():
		part.linear_velocity = Vector2(part.linear_velocity.x * 0.8, maxf(part.linear_velocity.y, -40.0))
	if t - delta <= 0.25 and t > 0.25:
		Vfx.comic_word(arena(), torso_pos() + Vector2(0, -24), "MY BACK...", Color("c8c4d0"), false)


func pose_overrides() -> Dictionary:
	if phase == Phase.ACTIVE and _step != Step.RISE:
		# Tucked into a ball: knees up to the chest, arms hugging them.
		return {"UpperLegL": [1.9, 40.0], "LowerLegL": [-2.4, 40.0],
				"UpperLegR": [2.0, 40.0], "LowerLegR": [-2.4, 40.0],
				"UpperArmL": [1.3, 40.0], "LowerArmL": [1.6, 40.0],
				"UpperArmR": [1.2, 40.0], "LowerArmR": [1.7, 40.0]}
	if phase == Phase.ACTIVE:
		# Launching: arms thrown up.
		return {"UpperArmL": [3.0, 35.0], "LowerArmL": [0.0, 35.0],
				"UpperArmR": [2.9, 35.0], "LowerArmR": [0.0, 35.0]}
	if phase == Phase.WIND_DOWN:
		# Hunched over, a hand on the lower back.
		return {"UpperArmL": [-0.6, 30.0], "LowerArmL": [1.2, 30.0]}
	return {}


func _on_end() -> void:
	fighter.visible = true
	if _marker:
		_marker.queue_free()
		_marker = null


## The landing target: a dark shadow with a pulsing ring that tightens as the drop gets close.
class LandingMarker extends Node2D:
	var color := Color.WHITE
	var k := 0.0

	func _ready() -> void:
		z_index = 8

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * (10.0 + 20.0 * k))
		var r := lerpf(30.0, 16.0, clampf(k, 0.0, 1.0))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.3))
		draw_circle(Vector2.ZERO, r * 0.8, Color(0.08, 0.03, 0.1, 0.25 + 0.3 * k))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, Color(1, 0.25, 0.25, 0.6 + 0.4 * pulse), 3.0)
		draw_arc(Vector2.ZERO, r * 1.35, 0.0, TAU, 32, Color(color, 0.4 * pulse), 2.0)
		draw_set_transform(Vector2.ZERO)
		# A bouncing "!" above the spot.
		var font := SuburbArt.heading_font()
		var y := -18.0 - 4.0 * pulse
		draw_string_outline(font, Vector2(-3, y), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color("1e1820"))
		draw_string(font, Vector2(-3, y), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.3, 0.3))
