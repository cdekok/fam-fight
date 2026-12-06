class_name SuburbStreet
extends Level
## Suburb Street (from concept_level): a bridge over the street, two house balconies and a tree-swing
## plank, in front of a sunny parallax suburb.

const BRIDGE := Rect2(-230, 100, 460, 24)
const PORCHES: Array[Rect2] = [Rect2(-300, 30, 110, 10), Rect2(190, 30, 110, 10)]   # single jump from the bridge
const SWING := Rect2(-70, -38, 140, 10)   # double jump from the bridge


func build() -> void:
	add_child(SuburbBackdrop.new())
	var scenery := SuburbStreetArt.new()
	scenery.z_index = -6
	scenery.bridge = BRIDGE
	scenery.porches = PORCHES
	scenery.swing = SWING
	add_child(scenery)
	var life := AmbientLife.new()
	life.z_index = -5
	add_child(life)
	add_deck(BRIDGE, 1)
	for i in PORCHES.size():
		add_deck(PORCHES[i], 2 + i)
	add_deck(SWING, 4)
	var light := SunLight.new()
	add_child(light)
