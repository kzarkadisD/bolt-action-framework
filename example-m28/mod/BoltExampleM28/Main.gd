extends Node
# The Bolt Action Framework on rifles with a wooden stock: the game's own M28 (MOD) and Mosin with the VSD's magazine.

const DIR := "res://BoltExampleM28/"
const NEEDS := "1.1.0"      # the framework's version this was made with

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
		push_error("[BoltExampleM28] This rifle needs the Bolt Action Framework %s or newer" % NEEDS)
		return
	for id in ["Bolt_Example_M28", "Bolt_Example_Mosin"]:
		var result: Dictionary = _lib.register_weapon({id: {
			"item_path": DIR + id + ".tres",
			"scene_path": DIR + id + ".tscn",
			"rig_path": DIR + id + "_Rig.tscn",
			"loot_tables": ["LT_Master"],
		}})
		if not result["ok"]:
			push_error("[BoltExampleM28] Registration failed: %s" % result)
			continue
		load("res://BoltAction/Stroke.gd").warm_up(load(DIR + id + "_Rig.tscn"))
