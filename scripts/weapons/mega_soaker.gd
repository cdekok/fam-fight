class_name MegaSoaker
extends SuperSoaker
## From a ComebackGift: a Super Soaker with twice the push and twice the water.

func _init() -> void:
	super()
	weapon_name = "Mega Soaker"
	golden = true
	counts_as_drop = false
	push = 2.0
	tank_time = 6.0
	tank = Rect2(5.5, -6, 8, 16)
	body_color = GOLD_MID
	body_dark = GOLD_DARK
	accent = Color("8a3fd1")
