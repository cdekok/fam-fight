class_name Bot
extends Node
## A computer player. It drives its fighter the way a person does, by pressing that fighter's input actions (in an
## input slot of its own, see InputManager.BOT_SLOTS), so it can use everything a player can and nothing they can't.
## It looks around a few times a second, with a human sort of reaction time, and has moods: pushing forward, backing
## off, going for a weapon. Add it as a child of the fighter.

const REACT := Vector2(0.09, 0.22)     # seconds between decisions
const PUNCH_REACH := 25.0              # at body scale 1, centre to centre
const EDGE_LOOK := 34.0
const DROP_OK := 260.0                 # a fall this deep still ends on something
const STUCK_TIME := 0.35
const SPRAY_REACH := 170.0             # how far a water gun's stream carries, about
const NORMAL_SKILL := 0.6
const SLOWEST := 2.4                   # REACT is stretched this much at skill 0 ...
const QUICKEST := 0.55                 # ... and shrunk to this at skill 1

## Whether it may use its ultimate (the title screen's brawlers don't).
var use_ultimate := true
## 0..1: how quickly it reacts and how often it takes an opening, blocks and goes for weapons (Settings.CPU_SKILL).
var skill := NORMAL_SKILL

var fighter: Fighter
var _think := 0.4
var _walk := 0.0                       # -1, 0 or 1
var _held := {}                        # action -> seconds left to hold it
var _target: Fighter = null
var _retreat := 0.0
var _stuck := 0.0
var _drop_tap := -1.0                  # time until the second tap of a double-tap down


func _ready() -> void:
	fighter = get_parent() as Fighter


func _exit_tree() -> void:
	for action: String in InputManager.ACTIONS:
		Input.action_release(fighter._act(action))


func _physics_process(delta: float) -> void:
	for action: String in _held.keys():
		_held[action] -= delta
		if _held[action] <= 0.0:
			_held.erase(action)
			Input.action_release(fighter._act(action))
	if not fighter.alive or fighter.torso == null:
		_steer(0.0)
		return
	_retreat -= delta
	if _drop_tap > 0.0:
		_drop_tap -= delta
		if _drop_tap <= 0.0:
			_press("down", 0.05)
	if absf(_walk) > 0.0 and absf(fighter.torso.linear_velocity.x) < 12.0 and fighter.stun_time <= 0.0:
		_stuck += delta
	else:
		_stuck = 0.0
	_think -= delta
	if _think <= 0.0:
		_think = randf_range(REACT.x, REACT.y) * _reaction()
		_decide()


func _reaction() -> float:
	if skill < NORMAL_SKILL:
		return remap(skill, 0.0, NORMAL_SKILL, SLOWEST, 1.0)
	return remap(skill, NORMAL_SKILL, 1.0, 1.0, QUICKEST)


## A quick thinker decides more often: habits that don't win fights (hopping about, backing off, sitting behind a guard)
## are scaled by this, so they don't get more common with skill.
func _habit() -> float:
	return minf(_reaction(), 1.0) * lerpf(1.0, 0.4, _mastery())


func _decide() -> void:
	var me := fighter.torso.global_position
	if fighter.ride is Carry:   # put me down!
		if randf() < 0.35 + 0.6 * skill:
			_press(["jump", "attack", "left", "right"].pick_random(), 0.04)
		return
	if fighter.carrying:
		_throw_somebody(me)
		return
	if fighter.ride:
		_steer(signf(sin(Time.get_ticks_msec() / 900.0)))
		if randf() < 0.12:
			_press("jump")
		elif randf() < 0.25:
			_press("kick")
		return
	_target = _pick_target(me)
	if _target == null:
		_steer(0.0)
		if fighter.is_taunting():
			return
		if fighter.stats.taunt != "" and fighter.grounded and randf() < 0.2:
			_press("taunt")   # won: rub it in
		elif fighter.grounded and randf() < 0.12:
			_press("jump")   # won: hop for joy
		return
	var to := _target.torso.global_position - me
	var dist := to.length()
	var side := signf(to.x) if absf(to.x) > 1.0 else float(fighter.facing)

	if use_ultimate and fighter.meter_full() and dist < 230.0 and randf() < 0.25 + 0.3 * skill:
		_face(side)
		_press("special")
		return
	# Guard up when somebody is swinging at us from close by.
	if dist < 46.0 and _target.is_attacking() and randf() < _guard_chance():
		_face(side)
		# The better the player, the shorter the guard: up for the hit, then straight back to swinging.
		_press("block", randf_range(0.2, 0.45) * lerpf(1.0, 0.6, _mastery()))
		_steer(0.0)
		return
	var gift := _my_gift()
	if gift and dist > 40.0:
		_travel(gift.global_position - me, me)
		return
	var goal := to
	if fighter.weapon == null and fighter.grounded:
		var w := _weapon_nearby(me, dist)
		if w:
			goal = w.grab_point() - me
			if goal.length() < 26.0 or (absf(goal.x) < 12.0 and absf(goal.y) < 40.0):
				_steer(0.0)
				_press("pickup")
				return
	elif fighter.weapon and _use_weapon(to, side):
		return

	if fighter.weapon == null and dist < Carry.RANGE - 3.0 and not fighter.is_attacking() \
			and _target.can_be_grabbed(fighter) and randf() < 0.25 + 0.6 * skill:
		_steer(0.0)
		_press("pickup")
		return
	# Somebody knocked out lying here, and an opponent further off: something to throw.
	if fighter.weapon == null and dist > 60.0 and dist < 220.0 and randf() < 0.05 + 0.15 * skill:
		var body := fighter._grabbable(true)
		if body and not body.alive:
			_steer(0.0)
			_press("pickup")
			return
	if goal == to and _fight(to, side):
		return
	_travel(goal, me)


## Somebody overhead: off the edge with them if there is one near, else at the next opponent, else just away.
func _throw_somebody(me: Vector2) -> void:
	var side := float(fighter.facing)
	var sure := false
	for dir: float in [side, -side]:
		if not _floor_ahead(me + Vector2(dir * 90.0, 0.0), dir):
			side = dir
			sure = true
			break
	if not sure:
		for node in get_tree().get_nodes_in_group("fighters"):
			var f := node as Fighter
			if f != fighter and f != fighter.carrying.victim and f.alive and f.torso and not fighter.is_ally(f) \
					and absf(f.torso.global_position.y - me.y) < 50.0:
				side = signf(f.torso.global_position.x - me.x)
				sure = true
	if side != float(fighter.facing):
		_face(side)
	elif randf() < (0.3 + 0.5 * skill if sure else 0.25):
		_press("attack")


## A punch lands before anybody can react, so a sharp player keeps swinging through those and saves the guard for what
## can be read: kicks and weapons.
func _guard_chance() -> float:
	if skill <= NORMAL_SKILL:
		return 0.45 * skill
	var slow := _target.weapon != null or _target._move_name == "kick"
	return lerpf(0.27, 0.7 if slow else 0.05, _mastery())


## 0 up to a normal player, 1 for the best.
func _mastery() -> float:
	return clampf(remap(skill, NORMAL_SKILL, 1.0, 0.0, 1.0), 0.0, 1.0)


## In reach: swing, and now and then back off afterwards. True if it did something about it.
func _fight(to: Vector2, side: float) -> bool:
	var reach := PUNCH_REACH * maxf(fighter.stats.body_scale, 0.7) + 7.0
	if absf(to.x) > reach or absf(to.y) > 42.0 or _retreat > 0.0:
		return false
	_steer(0.0)
	if signf(to.x) != float(fighter.facing) and absf(to.x) > 5.0:
		_face(side)
		return true
	if _mate_in_the_way(to):
		return false
	if randf() < 0.35 + 0.5 * skill:
		if to.y < -16.0:
			_press("up", 0.12)
		elif to.y > 16.0 or _target.posture != Fighter.Posture.STAND:
			_press("down", 0.12)
		_press("kick" if randf() < lerpf(0.35, 0.08, _mastery()) else "attack")
		if randf() < 0.12 * _habit():
			_retreat = randf_range(0.3, 0.8)
	return true


## With friendly fire on: a teammate stands between us and the target, so don't swing.
func _mate_in_the_way(to: Vector2) -> bool:
	if not Settings.friendly_fire:
		return false
	return get_tree().get_nodes_in_group("fighters").any(func(f: Fighter) -> bool:
		if not fighter.is_ally(f) or not f.alive or f.torso == null:
			return false
		var mate := f.torso.global_position - fighter.torso.global_position
		return mate.x * to.x > 0.0 and absf(mate.x) < absf(to.x) and absf(mate.y) < 30.0)


func _use_weapon(to: Vector2, side: float) -> bool:
	var level_with := absf(to.y) < 26.0
	if fighter.weapon is Sushi or fighter.weapon is Soup:
		_press("attack")   # hungry
		return true
	if fighter.weapon is NerfGun:
		if level_with and absf(to.x) < 260.0 and absf(to.x) > 20.0:
			_face(side)
			if randf() < 0.55:
				_press("attack")
			return true
		return false
	if fighter.weapon is SuperSoaker:
		return _use_soaker(fighter.weapon, to, side)
	var throws := fighter.weapon is Slipper or fighter.weapon is SnowballWeapon
	if level_with and absf(to.x) > 60.0 and absf(to.x) < 220.0 and randf() < (0.3 if throws else (0.0 if fighter.weapon.golden else 0.02)):
		_face(side)
		_press("pickup")
		return true
	return false


## Hold the stream on them from a few steps away, all the more when it can wash them off an edge, aiming up or down at
## someone higher or lower. Not through a wall, or further up or down than it can aim. An empty one gets thrown.
func _use_soaker(soaker: SuperSoaker, to: Vector2, side: float) -> bool:
	var slope := to.y / maxf(absf(to.x), 1.0)
	var in_reach := absf(to.x) > 24.0 and absf(to.x) < SPRAY_REACH and slope > -1.2 and slope < 0.35 and _clear_line()
	if soaker.is_attacking():
		_steer(0.0)
		if not in_reach or side != float(fighter.facing):
			_let_go("attack")   # (it can't turn while it sprays)
		elif soaker.water > 0.0:
			_press("attack", 0.4)
			if to.y > 6.0:   # a cat, or somebody lying down: duck and spray along the floor
				_press("down", 0.25)
			elif slope < -0.4:
				_press("up", 0.25)
		return true
	if not in_reach:
		return false
	_face(side)
	if side != float(fighter.facing):
		return true
	var edge := not _floor_ahead(_target.torso.global_position, side * 3.0)
	if randf() < (0.9 if edge else 0.3 + 0.4 * skill):
		_press("attack", 0.4 if soaker.water > 0.0 else 0.05)
	return true


## Walk (or jump, or drop) toward `goal`, minding the edges.
func _travel(goal: Vector2, me: Vector2) -> void:
	var dir := 0.0
	if absf(goal.x) > 10.0:
		dir = signf(goal.x)
	elif absf(goal.y) > 50.0:
		dir = _walk if _walk != 0.0 else (1.0 if randf() < 0.5 else -1.0)   # right above or below: go around
	if _retreat > 0.0:
		dir = -dir
	if fighter.grounded and dir != 0.0 and not _floor_ahead(me, dir):
		if _retreat <= 0.0 and randf() < 0.6:
			_press("jump", 0.35)   # over the gap
		else:
			dir = 0.0
	_steer(dir)
	if _stuck > STUCK_TIME:
		_stuck = 0.0
		_press("kick" if randf() < 0.4 else "jump", 0.3)   # a crate in the way, or a step up
	elif goal.y < -45.0 and absf(goal.x) < 130.0 and randf() < 0.4:
		_press("jump", 0.35)
	elif goal.y > 50.0 and fighter.grounded and absf(goal.x) < 90.0 and randf() < 0.3:
		_press("down", 0.05)
		_drop_tap = 0.12
	elif randf() < 0.03 * _habit():
		_press("jump", 0.2)


func _floor_ahead(me: Vector2, dir: float) -> bool:
	var from := me + Vector2(dir * EDGE_LOOK, -4.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, DROP_OK), Fighter.WORLD_LAYER)
	return not fighter.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _pick_target(me: Vector2) -> Fighter:
	var best: Fighter = null
	var best_score := INF
	for node in get_tree().get_nodes_in_group("fighters"):
		var f := node as Fighter
		if f == null or f == fighter or not f.alive or f.torso == null or fighter.is_ally(f):
			continue
		var score := me.distance_to(f.torso.global_position)
		if f == _target:
			score *= 0.75   # don't dither between two
		if f == fighter.last_attacker():
			score *= 0.7    # grudges
		if score < best_score:
			best = f
			best_score = score
	return best


func _my_gift() -> ComebackGift:
	for node in get_tree().get_nodes_in_group("gifts"):
		var gift := node as ComebackGift
		if gift and gift.fighter == fighter and not gift.is_queued_for_deletion():
			return gift
	return null


func _weapon_nearby(me: Vector2, enemy_distance: float) -> Weapon:
	if enemy_distance < 45.0:
		return null
	for node in get_tree().get_nodes_in_group("weapons"):
		var w := node as Weapon
		if w == null or not w.can_pick_up():
			continue
		var at := w.grab_point()
		if absf(at.y - me.y) < 60.0 and at.distance_to(me) < minf(enemy_distance * 1.3, 220.0):
			return w
	return null


func _steer(dir: float) -> void:
	if dir == _walk:
		return
	_walk = dir
	for side: String in ["left", "right"]:
		var on := (side == "left" and dir < 0.0) or (side == "right" and dir > 0.0)
		if on:
			Input.action_press(fighter._act(side))
		else:
			Input.action_release(fighter._act(side))


func _face(side: float) -> void:
	_steer(0.0)
	_press("right" if side > 0.0 else "left", 0.04)


## Nothing solid between us and the target.
func _clear_line() -> bool:
	var query := PhysicsRayQueryParameters2D.create(fighter.torso.global_position, _target.torso.global_position,
			Fighter.WORLD_LAYER | Destructible.PROP_LAYER)
	return fighter.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _let_go(action: String) -> void:
	if _held.erase(action):
		Input.action_release(fighter._act(action))


func _press(action: String, time := 0.05) -> void:
	if not _held.has(action):
		Input.action_press(fighter._act(action))
	_held[action] = time
