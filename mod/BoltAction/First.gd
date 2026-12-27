extends Node
# Runs just before the rifle's own step, so that BoltRifle.gd sees the keys first. BoltRifle.gd adds it by itself.


func _ready() -> void:
	process_physics_priority = -1


func _physics_process(_delta: float) -> void:
	get_parent().before()
