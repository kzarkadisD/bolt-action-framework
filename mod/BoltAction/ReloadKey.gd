extends Node
# Mag Loader by Joni puts a loose round into an empty semi-automatic when the reload key is pressed, and to the game these rifles are one.
# Here single rounds have their own key. Mag Loader leaves a rifle alone that is loaded with single rounds, so for its own step it looks like that.
# Two of these are added to each rifle, one just before Mag Loader's step and one just after it. Without that mod they change nothing.

const STEP := -100      # Mag Loader's process_physics_priority

var data: Resource       # the game's GameData
var first: Node          # the one before the step. Empty on that one itself
var _set := false


func _ready() -> void:
	process_physics_priority = STEP - 1 if first == null else STEP + 1


func _physics_process(_delta: float) -> void:
	if first != null:
		first.undo()
	elif Input.is_action_just_pressed("reload") and not data.isInserting:
		data.isInserting = true
		_set = true


func undo() -> void:
	if _set:
		data.isInserting = false
		_set = false


func _exit_tree() -> void:
	undo()
