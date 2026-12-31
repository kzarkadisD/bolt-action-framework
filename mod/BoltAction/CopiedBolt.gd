extends Node
# Moves the bolt of a rifle that Mag Loader shows, and tells Hands.gd about it, as BoltRifle.gd does on the real one.
# While a single round is put in by hand, the bolt is open, and closes behind it.

const Base := preload("res://BoltAction/Base.gd")
const Stroke := preload("res://BoltAction/Stroke.gd")
const CLOSING := 0.25      # seconds
const CASE := "res://Effects/Casing_Rifle.tscn"

var rig: Node            # Mag Loader's
var config: Resource
var base := {}
var player: AnimationPlayer
var skeleton: Skeleton3D
var bolt: Node3D
var magazine: MeshInstance3D      # on the M28 and Mosin only
var magazine_rest: Transform3D
var rest: Vector3
var reaching := 1.0
var stroke := -1.0
var _open := 1.0         # with a single round
var _seated := false


func _ready() -> void:
	rest = bolt.position
	rig.round_seated.connect(func(): _seated = true)
	if magazine != null:
		skeleton.skeleton_updated.connect(_follow)
		_follow()


func _process(delta: float) -> void:
	var clip := String(player.current_animation)
	var at := player.current_animation_position if clip != "" else 0.0
	var last := stroke
	stroke = at if rig.clip_mode and clip.ends_with("_Charge") else -1.0
	if base["native"]:
		reaching = 0.0
		if not rig.clip_mode:
			reaching = 0.0 if single() else 1.0
		elif clip != "" and not clip.ends_with("_Charge"):
			reaching = Stroke.reaching(player.current_animation_length, at)
	if single() and _seated:
		_open = move_toward(_open, 0.0, delta / CLOSING)
	if last <= 0.0 and stroke > 0.0:
		_play_stroke()
	if last < base["times"]["pull"][1] and stroke >= base["times"]["pull"][1]:
		_throw_out()
	bolt.position = rest + Vector3(0, 0, -config.pull_length * pulled())
	bolt.get_node("Handle").rotation_degrees.z = -config.lift_angle * lifted()


# A single round goes into the rifle. Without that, Mag Loader shows the magazine alone.
func single() -> bool:
	return not rig.clip_mode and rig.get("_ik") == true


func lifted() -> float:
	return smoothstep(0.0, 0.3, _open) if single() else Stroke.lifted(base["times"], stroke)


func pulled() -> float:
	return smoothstep(0.3, 1.0, _open) if single() else Stroke.pulled(base["times"], stroke)


func held() -> float:
	return 0.0 if single() else Stroke.held(base["times"], stroke)


func _follow() -> void:
	magazine.transform = skeleton.get_bone_global_pose(skeleton.find_bone(Base.MAGAZINE_BONE)) * magazine_rest


# The sound of the stroke is the rifle's reload. Mag Loader looks for that of the charge, which these rifles don't have.
func _play_stroke() -> void:
	var gun: Node = load(get_parent().scene_file_path).instantiate()
	var event: Resource = gun.data.reload if gun.data.get("charge") == null else null
	gun.free()
	if event != null:
		rig.clip_started.emit(event)


# The round that was in the chamber
func _throw_out() -> void:
	var ejector := skeleton.get_node_or_null("References/Ejector")
	var rounds := skeleton.get_node_or_null("Ammo_Magazine/Bullets")
	if ejector == null or rounds == null:
		return
	var meshes := rounds.find_children("*", "MeshInstance3D", true, false)
	var case: Node = load(CASE).instantiate()
	if not meshes.is_empty() and case is GPUParticles3D:
		case.draw_pass_1 = meshes[0].mesh
		var paint: Material = meshes[0].get_active_material(0)
		if paint != null:
			case.material_override = paint
	ejector.add_child(case)
	case.Emit(false, 1.0)
