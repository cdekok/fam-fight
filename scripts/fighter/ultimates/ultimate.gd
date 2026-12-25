class_name Ultimate
extends Node
## A fighter's ultimate: a big, rare move powered by the FAM meter (the Special button with a full meter).
## Every ultimate runs the same phases:
##   FREEZE    - the super-freeze: the arena slows time, darkens the screen and shows the cut-in banner.
##               The caster can't be hit. Counted in real time, because the game is nearly paused.
##   ACTIVE    - the move itself (_active() returns true when it's over).
##   WIND_DOWN - the caster recovers and can't act: the opening the other players get.
## While an ultimate runs, the fighter's normal input is off; the ultimate gets the stick instead.
## Subclasses set `title` and `wind_down`, and override the _on_* / _active hooks.

signal finished

enum Phase { IDLE, FREEZE, ACTIVE, WIND_DOWN }

## How long the super-freeze lasts, in real seconds.
const FREEZE_TIME := 0.6

## Shown on the cut-in banner.
var title := "ULTIMATE"
## Seconds the caster stays helpless after the move.
var wind_down := 0.5
## Can't be hit while the move is active (the freeze is always safe).
var invulnerable_while_active := false
## A heavy hit knocks the fighter out of the move (off for a transformation that has its own HP).
var interruptible := true
## The player keeps the normal controls during the active phase (a transformation, not a scripted move).
var keeps_control := false
## While running, the HUD shows the HP bar in this colour (transparent = the player's colour).
var hp_bar_color := Color.TRANSPARENT

var fighter: Fighter
## The fighter is being freed, or the whole match is (on to the next stage): _on_end() may only put values back and free
## things. Nothing can be added to the arena then, and rebuilding the body would wreck the scene that is being taken down.
var leaving := false
var phase := Phase.IDLE
## Seconds since the current phase started (game time; the freeze uses real time instead).
var t := 0.0
var _freeze_start_ms := 0


func is_running() -> bool:
	return phase != Phase.IDLE


## The ultimate drives the fighter right now, so their normal input is off.
func blocks_input() -> bool:
	return is_running() and not (keeps_control and phase == Phase.ACTIVE)


## The fighter's HP just ran out while the move runs. Return true if the move takes the KO instead
## (a transformation's own HP pool breaking): the fighter then survives.
func absorb_ko() -> bool:
	return false


func can_start() -> bool:
	return phase == Phase.IDLE and fighter.alive and fighter.meter >= Fighter.METER_MAX


func start() -> void:
	phase = Phase.FREEZE
	t = 0.0
	_freeze_start_ms = Time.get_ticks_msec()
	fighter.drop_weapon()
	fighter.invulnerable = true
	_on_freeze()


## Called by the fighter every physics frame while the ultimate runs, after balance and pose,
## so drives and velocities set here win. `move` and `vertical` are the stick (-1..1).
func physics(delta: float, move: float, vertical: float) -> void:
	t += delta
	match phase:
		Phase.FREEZE:
			_freeze_step(delta)
			if Time.get_ticks_msec() - _freeze_start_ms >= FREEZE_TIME * 1000.0:
				_enter(Phase.ACTIVE)
				fighter.invulnerable = invulnerable_while_active
				_on_begin()
		Phase.ACTIVE:
			if _active(delta, move, vertical):
				fighter.invulnerable = false
				_enter(Phase.WIND_DOWN)
				_on_wind_down()
		Phase.WIND_DOWN:
			_wind_down_step(delta)
			if t >= wind_down:
				_stop()


## Knocked out of it (a heavy hit, or the fighter died). Cleans up without the wind-down.
func interrupt() -> void:
	if phase == Phase.IDLE:
		return
	_stop()


## The fighter is being freed mid-move (a new round): still clean up the helper nodes in the arena.
func _exit_tree() -> void:
	leaving = true
	if phase != Phase.IDLE:
		phase = Phase.IDLE
		_on_end()


## Pose overrides while running: part name -> [angle, gain], in Fighter's pose convention.
func pose_overrides() -> Dictionary:
	return {}


func _enter(p: Phase) -> void:
	phase = p
	t = 0.0


func _stop() -> void:
	phase = Phase.IDLE
	t = 0.0
	fighter.invulnerable = false
	_on_end()
	finished.emit()


# --- Hooks for subclasses ---------------------------------------------------------

## The freeze starts (meter spent, banner showing).
func _on_freeze() -> void:
	pass


## Every frame of the freeze. By default the caster hangs still in the air.
func _freeze_step(_delta: float) -> void:
	fighter.set_velocity(Vector2.ZERO)


## The move starts, right after the freeze.
func _on_begin() -> void:
	pass


## One frame of the move. Return true when it's over.
func _active(_delta: float, _move: float, _vertical: float) -> bool:
	return true


func _on_wind_down() -> void:
	pass


func _wind_down_step(_delta: float) -> void:
	pass


## Always called once at the end (finished or interrupted): free helper nodes, restore the fighter.
func _on_end() -> void:
	pass


# --- Helpers ----------------------------------------------------------------------

## Everybody alive that this fighter can hurt (with friendly fire on that includes a teammate).
func enemies() -> Array[Fighter]:
	var out: Array[Fighter] = []
	for node in fighter.get_tree().get_nodes_in_group("fighters"):
		var f := node as Fighter
		if f and f != fighter and f.alive and f.torso and not fighter.spares(f):
			out.append(f)
	return out


## Hit `other` with the ultimate: damage, a full ragdoll launch, dazed, plus the shared hit effects
## (burst, hit-stop and shake through the fighter's hit_landed signal). A guard facing it halves the knockback.
func hit(other: Fighter, damage: float, knockback: Vector2, strength := 3.0, word := "") -> void:
	if not other.alive or other.invulnerable:
		return
	fighter.ignore_collisions_with(other, 0.4)
	other.take_hit(damage, knockback, other.torso, true, fighter, Fighter.Guard.HALF)
	other.daze(1.2)
	var at := other.torso.global_position
	fighter.hit_landed.emit(strength, at, fighter.stats.vfx_color)
	if word != "":
		Vfx.comic_word(arena(), at, word, fighter.stats.vfx_color, true)


## The node fighters and effects live in.
func arena() -> Node:
	return fighter.get_parent()


func torso_pos() -> Vector2:
	return fighter.torso.global_position
