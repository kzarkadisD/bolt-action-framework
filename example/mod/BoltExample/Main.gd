extends Node
# The smallest mod that uses the Bolt Action Framework: the game's own VSD as a bolt-action rifle.

const DIR := "res://BoltExample/"
const NEEDS := "1.0.0"      # the framework's version this was made with

var _lib = null


func _ready() -> void:
	if not Engine.has_meta("RTVModLib"):
		return
	_lib = Engine.get_meta("RTVModLib")
	if _lib._is_ready:
		_register()
	else:
		_lib.frameworks_ready.connect(_register, CONNECT_ONE_SHOT)


func _register() -> void:
	if not _lib.has_mod("bolt-action-framework", NEEDS):
		push_error("[BoltExample] This rifle needs the Bolt Action Framework %s or newer" % NEEDS)
		return
	var result: Dictionary = _lib.register_weapon({
		"Bolt_Example": {
			"item_path": DIR + "Bolt_Example.tres",
			"scene_path": DIR + "Bolt_Example.tscn",
			"rig_path": DIR + "Bolt_Example_Rig.tscn",
			"loot_tables": ["LT_Master"],
		},
	})
	if not result["ok"]:
		push_error("[BoltExample] Registration failed: %s" % result)
		return
	# Makes the animations now, or the game would stutter when the rifle is first drawn.
	# If the rifle is set up wrong, this also says what is wrong in the game's log.
	load("res://BoltAction/Stroke.gd").warm_up(load(DIR + "Bolt_Example_Rig.tscn"))
