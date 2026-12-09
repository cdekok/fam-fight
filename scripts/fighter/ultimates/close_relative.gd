class_name CloseRelativeUltimate
extends Ultimate
## Snowball: CLOSE RELATIVE. A burst of snow, and out steps her big cousin: a snow tiger. For a while she is
## big, fast and hits hard, with her own HP pool on top of Snowball's (a temporary boost: Snowball's HP waits
## underneath, untouched). She plays normally (scratch, bite, jump). The tiger ends when the time runs out or
## her tiger HP is gone; then a dizzy little Snowball tumbles out with the HP she had before.
## Counterplay: gang up on the tiger HP, or knock her off the stage (a ring-out still counts).

const DURATION := 12.0
const TIGER_HP := 150.0
const BODY_SCALE := 1.7
## The tiger's stats (everything else stays Snowball's).
const TIGER := {"move_speed": 215.0, "ground_accel": 2000.0, "air_accel": 1000.0, "jump_speed": 450.0,
		"max_jumps": 2, "punch_damage": 10.0, "punch_knockback": 430.0, "weight": 1.4}
const FUR := Color("eef4fb")        # icy white
const STRIPES := Color("1e2438")    # deep navy
const INNER_EAR := Color("a9bcd6")
const TIGER_SPRITES := "res://assets/sprites/fighters/snowball_tiger"
const ICE := Color("8fd8ff")
const WARN_TIME := 2.0     # the timer flashes for the last seconds

var _snowball_stats: FighterStats
var _snowball_hp := 0.0
var _snowball_scale := 1.0
var _is_tiger := false
var _broken := false
var _timer: TigerTimer
var _frost_t := 0.0


func _init() -> void:
	title = "CLOSE RELATIVE"
	wind_down = 1.0
	keeps_control = true
	interruptible = false
	hp_bar_color = ICE


func _on_begin() -> void:
	_broken = false
	_poof()
	Vfx.comic_word(arena(), torso_pos() + Vector2(0, -34), "RAWR!", ICE, true)
	Audio.play_at("roar", torso_pos())
	_snowball_stats = fighter.stats
	_snowball_hp = fighter.hp
	_snowball_scale = fighter.stats.body_scale
	fighter.stats = tiger_stats(fighter.stats)
	fighter.hp = TIGER_HP
	fighter.rebuild_body(BODY_SCALE)
	fighter.health_changed.emit(fighter)
	_is_tiger = true
	_timer = TigerTimer.new()
	_timer.fighter = fighter
	arena().add_child(_timer)


func _active(delta: float, _move: float, _vertical: float) -> bool:
	var left := DURATION - t
	if _timer:
		_timer.k = clampf(left / DURATION, 0.0, 1.0)
		_timer.warn = left < WARN_TIME
	# A frosty trail while she runs.
	_frost_t -= delta
	if _frost_t <= 0.0 and fighter.torso.linear_velocity.length() > 120.0:
		_frost_t = 0.08
		Vfx.sparks(arena(), fighter._feet(), Color("e8f6ff"), 2, 60.0, Vector2.UP)
	return _broken or t >= DURATION


## Snowball's stats turned into the tiger's (also used by the model sheet, scripts/debug/puppet_sheet.gd).
static func tiger_stats(snowball: FighterStats) -> FighterStats:
	var tiger: FighterStats = snowball.duplicate()
	for key: String in TIGER:
		tiger.set(key, TIGER[key])
	tiger.max_hp = TIGER_HP
	tiger.body_scale = BODY_SCALE
	tiger.fur_pattern = "tiger"
	if tiger.sprite_dir != "":
		tiger.sprite_dir = TIGER_SPRITES
	tiger.skin_color = FUR
	tiger.hair_color = STRIPES
	tiger.top_accent = INNER_EAR
	tiger.eye_color = ICE
	tiger.shoe_accent = ICE      # her other eye
	tiger.vfx_color = ICE
	return tiger


## The tiger HP is gone: the tiger breaks instead of Snowball being knocked out.
func absorb_ko() -> bool:
	if phase != Phase.ACTIVE or not _is_tiger:
		return false
	if not _broken:
		_broken = true
		Vfx.comic_word(arena(), torso_pos() + Vector2(0, -30), "POOF!", ICE, true)
	return true


func _on_wind_down() -> void:
	_revert(true)
	fighter.daze(1.0)
	Vfx.comic_word(arena(), torso_pos() + Vector2(0, -16), "...mrrp?", Color("f6efe8"), false)


func _wind_down_step(_delta: float) -> void:
	fighter._set_face("dizzy", 0.1)


func _on_end() -> void:
	# Freed with the fighter at the end of a round: only put the stats back, no new body.
	_revert(fighter.is_inside_tree() and not fighter.is_queued_for_deletion())


## Back to plain Snowball, with the HP she had before.
func _revert(rebuild: bool) -> void:
	if _timer:
		_timer.queue_free()
		_timer = null
	if not _is_tiger:
		return
	_is_tiger = false
	fighter.stats = _snowball_stats
	fighter.hp = _snowball_hp
	if rebuild:
		_poof()
		Audio.play_at("frost_poof", torso_pos())
		fighter.rebuild_body(_snowball_scale)
	fighter.health_changed.emit(fighter)


## A burst of snow and frost that hides the size change.
func _poof() -> void:
	var at := torso_pos()
	Vfx.smoke(arena(), at, 18, Color("eef8ff"))
	Vfx.sparks(arena(), at, Color.WHITE, 16, 240.0)
	Vfx.sparks(arena(), at, ICE, 10, 180.0)
	Vfx.shockwave(arena(), fighter._feet(), 1.4)
	Audio.play_at("frost_poof", at, -2.0)


## How much tiger time is left: a frosty bar above her head that empties, flashing at the end.
class TigerTimer extends Node2D:
	var fighter: Fighter
	var k := 1.0
	var warn := false

	func _ready() -> void:
		z_index = 39

	func _process(_delta: float) -> void:
		if not is_instance_valid(fighter) or fighter.torso == null or not is_instance_valid(fighter.torso):
			return
		global_position = fighter.torso.global_position + fighter._marker_offset() + Vector2(0, -12)
		queue_redraw()

	func _draw() -> void:
		var w := 30.0
		var bar := Rect2(-w / 2.0, 0, w, 3)
		var col := CloseRelativeUltimate.ICE
		if warn and fmod(Time.get_ticks_msec() / 120.0, 2.0) < 1.0:
			col = Color.WHITE
		draw_rect(bar.grow(1), Color("1e1820"))
		draw_rect(bar, Color("2a2230"))
		draw_rect(Rect2(bar.position, Vector2(roundf(w * k), bar.size.y)), col)
