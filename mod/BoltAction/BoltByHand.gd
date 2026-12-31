extends "res://BoltAction/ByHand.gd"
# The same for rifles built on this framework: Mag Loader also gets their own movements, and the bolt moves with them.
# The M28 and Mosin have no magazine that it could find, so they get one it knows.

const Base := preload("res://BoltAction/Base.gd")
const Stroke := preload("res://BoltAction/Stroke.gd")
const CopiedBolt := preload("res://BoltAction/CopiedBolt.gd")

var _bolt: Node


func _on_node_added(node: Node) -> void:
	if node.scene_file_path != "" and Stroke.rigs.has(node.scene_file_path):
		rigs[node.scene_file_path] = {}
		super(node)


func _restore(gun: Node, rig: Node) -> void:
	var bones := skeleton_of(gun)
	var config: Resource = Stroke.rigs[gun.scene_file_path]
	var player: AnimationPlayer = gun.find_children("*", "AnimationPlayer", true, false)[0]
	_bolt = CopiedBolt.new()
	_bolt.name = "CopiedBolt"
	_bolt.rig = rig
	_bolt.config = config
	_bolt.base = Base.of(bones)
	_bolt.player = player
	_bolt.skeleton = bones
	Base.add_magazine_bone(bones, _bolt.base)
	player.remove_animation_library(&"")
	player.add_animation_library(&"", Stroke.clips(config))
	var magazine: MeshInstance3D = null
	if _bolt.base["native"]:
		magazine = bones.get_node("References/Magazine")
		magazine.get_parent().remove_child(magazine)
		for own in ["Bullet", "Ammo_Magazine", "Magazine"]:      # the game's rifle's
			if bones.has_node(own):
				bones.get_node(own).free()
	super(gun, rig)
	if magazine != null:
		_add_magazine(bones, magazine)
	_bolt.bolt = bones.get_node(PARTS + "/Bolt")
	gun.add_child(_bolt)


func _more_hands(bones: Skeleton3D, _rig: Node) -> void:
	var hands := SkeletonModifier3D.new()
	hands.name = "BoltHands"
	hands.set_script(load("res://BoltAction/Hands.gd"))
	hands.bolt = _bolt
	bones.add_child(hands)


# Below the skeleton under the names of the game's other rifles. The rounds hang on the magazine's bone, the top one first.
func _add_magazine(bones: Skeleton3D, magazine: MeshInstance3D) -> void:
	var place := magazine.transform
	var rounds := BoneAttachment3D.new()
	rounds.name = "Ammo_Magazine"
	rounds.bone_name = Base.MAGAZINE_BONE
	var bullets := Node3D.new()
	bullets.name = "Bullets"
	rounds.add_child(bullets)
	var own := magazine.get_node_or_null("Bullets")
	if own != null:
		bullets.transform = place * own.transform
		var meshes := own.get_children().filter(func(part): return part is Node3D and (part is MeshInstance3D or not part.find_children("*", "MeshInstance3D", true, false).is_empty()))
		meshes.sort_custom(func(a, b): return a.position.y > b.position.y)
		for part in meshes:
			own.remove_child(part)
			part.owner = null
			bullets.add_child(part)
		own.free()
	if bullets.get_child_count() == 0:      # none in the magazine: the game's own cartridge
		var one: Node3D = load("res://Items/Ammo/Cartridges/Cartridge_Rifle.tscn").instantiate()
		one.position = magazine.mesh.get_aabb().get_center() * Vector3(1, 0, 1) + Vector3(0, magazine.mesh.get_aabb().end.y, 0)
		bullets.transform = place
		for mesh in one.find_children("*", "MeshInstance3D", true, false):
			mesh.layers = 2
		bullets.add_child(one)
	bones.add_child(rounds)
	magazine.name = "Magazine"
	magazine.visible = true
	bones.add_child(magazine)
	_bolt.magazine = magazine
	_bolt.magazine_rest = place
