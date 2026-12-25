class_name Kliko
extends Sled
## A green kliko (a Dutch wheelie bin) to ride, on Thuis. It is a Sled on two wheels: stand next to it and press
## Pick up (empty-handed) to climb in, so only your top half pokes out over the rim.
## Riding: the stick scoots it along (faster than a sled: up to a jog, enough to bowl someone over), down brakes, jump
## hops it, attack punches, Pick up climbs out, Special climbs out and fires the ultimate. It picks up speed rolling
## down the bridge. Faster than 130 px/s it rams whoever is in front and smashes props; the lid flaps open as it goes.
## An empty kliko can be punched or kicked into someone. Rolled into the pond it sinks ("PLONS!") and comes back by
## the kerb.

const GREEN := Color("2f7a3a")
const GREEN_LIT := Color("4a9a52")
const GREEN_DARK := Color("1f5428")
const TYRE := Color("26262c")
const HUB := Color("8a929c")
const SINK_TIME := 1.1

## The pond: rolling into it sinks the kliko.
var water := Rect2()
var _sinking := 0.0


func _init() -> void:
	push_accel = 300.0
	push_speed = 165.0
	roll_friction = 0.05
	seat_offset = Vector2(0.0, -31.0)
	spray = Color("b8b0a4")   # brick grit
	ram_words = ["KLIKO!", "BAM!", "BOINK!", "RAMMEN!"]
	ram_color = Color("8fe08a")


## In front of the rider, who sits inside it. Empty it stands behind everybody, or it would hide a small fighter's body.
func _process(_delta: float) -> void:
	z_index = 4 if rider else -2


func reset() -> void:
	super.reset()
	_sinking = 0.0


func replay_state() -> Array:
	return super() + [_sinking]


func show_replay(state: Array) -> void:
	super(state)
	_sinking = state[4]
	z_index = 4 if rider else -2


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if water.size.x <= 0.0:
		return
	if water.has_point(global_position + Vector2(0, -6)):
		if _sinking == 0.0:
			if rider:
				_get_off(Vector2(0, -260.0))
			Vfx.comic_word(level, global_position + Vector2(0, -30), "PLONS!", Color("8fe0ff"), true)
		_sinking += delta
		speed *= 0.9
		velocity *= 0.85
		if _sinking > SINK_TIME:
			reset()
			Vfx.sparks(level, global_position + Vector2(0, -14), GREEN_LIT, 8, 110.0, Vector2.UP)
	elif _sinking > 0.0 and rider == null:
		_sinking = 0.0


## Stood in the bin, hands on the rim. Going fast one arm goes up in the air.
func pose_overrides(f: Fighter) -> Dictionary:
	var pose := {"UpperLegL": [0.15, 40.0], "LowerLegL": [-0.2, 40.0],
			"UpperLegR": [0.05, 40.0], "LowerLegR": [-0.1, 40.0]}
	if not f.is_attacking():
		var fast := clampf(absf(speed) / 350.0, 0.0, 1.0)
		pose["UpperArmL"] = [1.2, 30.0]
		pose["LowerArmL"] = [0.9, 30.0]
		if f.weapon == null:
			pose["UpperArmR"] = [1.1 + fast * 1.9, 30.0]
			pose["LowerArmR"] = [0.8 - fast * 0.6, 30.0]
	return pose


## Drawn facing +x (the wheels at the back, the handle up there) and flipped with `dir`; the ground point is (0, 0).
func _paint() -> void:
	var ci := _art
	var shake := sin(Time.get_ticks_msec() * 0.08) * _rattle * 1.2
	var sink := _sinking / SINK_TIME * 26.0
	ci.draw_set_transform(Vector2(0, shake * 0.5 + sink), 0.0, Vector2(dir, 1))
	if grounded and sink == 0.0:
		ci.draw_rect(Rect2(-11, -1, 22, 2), Color(0.1, 0.1, 0.12, 0.3))
	# The body: a little narrower at the foot, a lip round the top.
	var body := PackedVector2Array([Vector2(-8, -3), Vector2(8, -3), Vector2(9.5, -26), Vector2(-9.5, -26)])
	SuburbArt.poly(ci, body, GREEN)
	ci.draw_rect(Rect2(-8, -25, 2, 21), GREEN_LIT)
	ci.draw_rect(Rect2(5, -25, 3, 21), GREEN_DARK)
	for y in [-20.0, -12.0]:   # moulded ribs
		ci.draw_rect(Rect2(-8, y, 16, 1), GREEN_DARK)
	SuburbArt.box(ci, Rect2(-11, -28, 22, 3), GREEN_DARK)   # the rim
	# The white house-number sticker, like on the bins in the photo.
	ci.draw_rect(Rect2(-3, -18, 6, 4), Color("f4f4f0"))
	ci.draw_rect(Rect2(-2, -17, 1, 2), Color("2a2a30"))
	ci.draw_rect(Rect2(0, -17, 2, 1), Color("2a2a30"))
	# The handle sticking out at the back, over the wheels.
	ci.draw_line(Vector2(-11, -27), Vector2(-14, -27), INK, 3.0)
	ci.draw_line(Vector2(-11, -27), Vector2(-14, -27), GREEN_DARK, 1.6)
	# The lid: shut on an empty bin, flung open behind the rider (flapping when it's going fast).
	if rider == null:
		SuburbArt.box(ci, Rect2(-12, -31, 23, 3), GREEN)
		ci.draw_rect(Rect2(-11, -31, 20, 1), GREEN_LIT)
	else:
		var flap := clampf(absf(speed) / 300.0, 0.0, 1.0) * sin(Time.get_ticks_msec() * 0.03) * 0.25
		var hinge := Vector2(-12, -28)
		var a := -PI / 2.0 - 0.35 - flap
		var tip := hinge + Vector2(cos(a), sin(a)).rotated(-0.9) * 22.0
		ci.draw_line(hinge, tip, INK, 4.4)
		ci.draw_line(hinge, tip, GREEN, 3.0)
	# The two wheels at the back.
	var wc := Vector2(-6, -4)
	ci.draw_circle(wc, 4.4, INK)
	ci.draw_circle(wc, 3.6, TYRE)
	ci.draw_circle(wc, 1.4, HUB)
	var spin := global_position.x * 0.25
	ci.draw_line(wc, wc + Vector2(cos(spin), sin(spin)) * 3.2, HUB, 1.0)
	ci.draw_set_transform(Vector2.ZERO)
