extends Node
# Works together with Mag Loader by Joni, which shows the gun or its magazine in the hands on a copy without any scripts. Nothing of that mod is changed or included.
# This gives the copies of our own guns back what their scripts do: the parts below References are shown, the parts that are hidden stay hidden,
# and the left hand fits the magazine. The right hand is Mag Loader's while it holds a round.
# The same file is in the mods of the AN-94, the Barrett and the Bolt Action Framework: each has to work without the others.

const COPY := "MagLoadRig.gd"
const PARTS := "OwnParts"

var rigs := {}      # scene of a held gun -> what depends on the attachments: {"hide" or "show": {name of a part: subtype of the attachment}}
var _scripts := {}      # scene -> its hand scripts and their settings


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


# The copy itself comes before its parts, and before Mag Loader looks at them
func _on_node_added(node: Node) -> void:
	if node.scene_file_path == "" or not rigs.has(node.scene_file_path) or node.has_meta(&"by_hand"):      # Mag Loader moves it once
		return
	var by = node.get_parent().get_script()
	if by != null and by.resource_path.get_file() == COPY:
		node.set_meta(&"by_hand", true)
		_restore(node, node.get_parent())


func _restore(gun: Node, rig: Node) -> void:
	var bones := skeleton_of(gun)
	if bones == null or not bones.has_node("References"):
		return
	for part in bones.get_children():
		if part is MeshInstance3D and not part.visible:
			part.free()
	# Mag Loader hides References, but still needs the places in it
	var references := bones.get_node("References")
	var parts := references.duplicate()
	parts.name = PARTS
	for part in parts.get_children():
		if not part is MeshInstance3D:
			part.free()
	for part in references.get_children():
		if part is MeshInstance3D:
			part.free()
	bones.add_child(parts)
	_restore_hands(gun.scene_file_path, bones, rig)
	_fit.call_deferred(bones, rigs[gun.scene_file_path], load(gun.scene_file_path))


func _restore_hands(path: String, bones: Skeleton3D, rig: Node) -> void:
	if not _scripts.has(path):
		_scripts[path] = {}
		var whole: Node = load(path).instantiate()
		for hand in whole.find_children("*", "SkeletonModifier3D", true, false):
			if hand.get_script() != null and hand.get_parent().name == bones.name:
				var values := {}
				for property in hand.get_script().get_script_property_list():
					if property.usage & PROPERTY_USAGE_STORAGE:
						values[property.name] = hand.get(property.name)
				_scripts[path][NodePath(hand.name)] = [hand.get_script(), values]
		whole.free()
	var before := RightHand.new()
	before.rig = rig
	bones.add_child(before)
	bones.move_child(before, 0)
	for name in _scripts[path]:
		var hand := bones.get_node_or_null(name)
		if hand != null:
			hand.set_script(_scripts[path][name][0])
			for value in _scripts[path][name][1]:
				hand.set(value, _scripts[path][name][1][value])
	_more_hands(bones, rig)
	var after := RightHand.new()
	after.rig = rig
	after.from = before
	bones.add_child(after)


func _more_hands(_bones: Skeleton3D, _rig: Node) -> void:
	pass


# Mag Loader has shown the attachments by now
func _fit(bones: Skeleton3D, wanted: Dictionary, scene: PackedScene) -> void:
	if wanted.is_empty() or not is_instance_valid(bones) or not bones.has_node("Attachments"):
		return
	var gun: Node = scene.instantiate()
	var kinds := {}
	for item in gun.data.compatible:
		if item != null:
			kinds[StringName(item.file)] = item.subtype
	gun.free()
	var fitted := []
	for part in bones.get_node("Attachments").get_children():
		if part is Node3D and part.visible:
			fitted.append(kinds.get(part.name, ""))
	for way in wanted:
		for name in wanted[way]:
			var part := bones.get_node_or_null(PARTS + "/" + name)
			if part == null:
				part = bones.get_node_or_null("Attachments/" + name)
			if part != null:
				part.visible = fitted.has(wanted[way][name]) == (way == "show")


static func skeleton_of(gun: Node) -> Skeleton3D:
	var found := gun.find_children("*", "Skeleton3D", true, false)
	return found[0] if not found.is_empty() else null


# One before the scripts of the hands and one after them. Together they leave the right arm where Mag Loader has it.
class RightHand extends SkeletonModifier3D:
	var rig: Node
	var from: RightHand
	var _poses := {}

	func _process_modification() -> void:
		if rig.clip_mode:      # the gun's own movements: both hands are ours
			return
		var skeleton := get_skeleton()
		if from != null:
			for i in from._poses:
				skeleton.set_bone_pose(i, from._poses[i])
			return
		for i in skeleton.get_bone_count():
			if skeleton.get_bone_name(i).ends_with("_R"):
				_poses[i] = skeleton.get_bone_pose(i)
