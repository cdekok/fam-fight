class_name GoldenPan
extends FryingPan
## From a ComebackGift: a frying pan that knocks people out of the park, but breaks after a few hits.

const HITS := 3

var _hits_left := HITS
var _counted := false   # one swing (or throw) counts once, however many it hits


func _init() -> void:
	super()
	weapon_name = "Golden Frying Pan"
	golden = true
	counts_as_drop = false
	damage = 22.0
	knockback = 850.0
	lift = 240.0
	throw_damage = 16.0
	throw_knockback = 600.0
	throw_lift = 200.0
	hit_word = "GOLDEN BONK!"


func _on_attack_start() -> void:
	_counted = false


func _on_released() -> void:
	_counted = false


func _on_swing_hit(_other: Fighter) -> void:
	_use_up()


func _on_throw_hit(_other: Fighter) -> void:
	_use_up()


func _use_up() -> void:
	if _counted:
		return
	_counted = true
	_hits_left -= 1
	if _hits_left <= 0:
		shatter.call_deferred()
