extends Node
# Bolt Action Framework. It adds nothing to the game by itself: other mods build their rifles on it.

const VERSION := "1.4.1"


func _ready() -> void:
	var by_hand: Node = load("res://BoltAction/BoltByHand.gd").new()
	by_hand.name = "ByHand"
	add_child(by_hand)
	print("[BoltAction] Framework %s ready" % VERSION)
