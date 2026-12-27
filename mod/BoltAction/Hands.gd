extends SkeletonModifier3D
# Fits the hands to the rifle after the animation, which is made for the VSD. BoltRifle.gd adds this by itself.
# Right hand: during the bolt stroke it holds the knob of the bolt handle and moves with it.
# Left hand: near the magazine the whole arm moves by the distance between the VSD's magazine and this one.
# Everywhere else the animation is left alone.

const Stroke := preload("res://BoltAction/Stroke.gd")
const Base := preload("res://BoltAction/Base.gd")
const FINGERS := Vector3(-0.078, 0.004, 0.067)         # where the fingers close, and
const WRIST_AT := Vector3(-0.056, -0.043, 0.028)       # where the wrist is, as the hand holds the VSD's handle
const GRIPS := [Vector3(0.0611, -0.1774, 0.1049), Vector3(0.0076, -0.1849, 0.1226)]   # the left wrist on the VSD's magazine: taking it out, putting it in
const NEAR := 0.07
const FAR := 0.15

var bolt: Node
var _body := -1
var _magazine := -1
var _arm_r := -1
var _wrist_r := -1
var _arm_l := -1
var _wrist_l := -1


func _process_modification() -> void:
	var skeleton: Skeleton3D = get_parent()
	if bolt == null:
		return
	if _body < 0:
		_body = skeleton.find_bone(Base.body(bolt.base))
		_magazine = skeleton.find_bone(Base.magazine_bone(bolt.base))
		_arm_r = skeleton.find_bone("Arm_Upper_R")
		_wrist_r = skeleton.find_bone("Wrist_R")
		_arm_l = skeleton.find_bone("Arm_Upper_L")
		_wrist_l = skeleton.find_bone("Wrist_L")
	_left(skeleton)
	if bolt.stroke >= 0.0:
		_right(skeleton, bolt.stroke)


func _left(skeleton: Skeleton3D) -> void:
	var magazine := skeleton.get_bone_global_pose(_magazine) * skeleton.get_bone_global_rest(_magazine).affine_inverse()
	var wrist := magazine.affine_inverse() * skeleton.get_bone_global_pose(_wrist_l).origin
	var distance := wrist.distance_to(Geometry3D.get_closest_point_to_segment(wrist, GRIPS[0], GRIPS[1]))
	if distance >= FAR:
		return
	var arm := skeleton.get_bone_global_pose(_arm_l)
	arm.origin += magazine.basis * bolt.config.magazine_shift * (1.0 - smoothstep(NEAR, FAR, distance)) * bolt.reaching
	skeleton.set_bone_global_pose(_arm_l, arm)


func _right(skeleton: Skeleton3D, t: float) -> void:
	var hold: float = Stroke.held(bolt.base["times"], t) * bolt.grip
	if hold <= 0.0:
		return
	var body := skeleton.get_bone_global_pose(_body) * skeleton.get_bone_global_rest(_body).affine_inverse()
	var knob: Vector3 = bolt.rest + (bolt.config.knob - bolt.rest).rotated(Vector3.BACK, -deg_to_rad(bolt.config.lift_angle) * Stroke.lifted(bolt.base["times"], t))
	knob.z -= bolt.config.pull_length * Stroke.pulled(bolt.base["times"], t)
	if bolt.base["native"]:   # the arm already works the rifle's own bolt: lead it from there to this one
		var own: Vector3 = (bolt.base["knob"] as Vector3).rotated(Vector3.BACK, -deg_to_rad(bolt.base["lift_angle"]) * Stroke.lifted(bolt.base["times"], t))
		own.z -= bolt.base["pull_length"] * Stroke.pulled(bolt.base["times"], t)
		var whole := skeleton.get_bone_global_pose(_arm_r)
		whole.origin += body.basis * (knob - own) * hold
		skeleton.set_bone_global_pose(_arm_r, whole)
		return
	var turn := Basis(Vector3.BACK, deg_to_rad(bolt.config.wrist_roll) * hold)
	var wrist := skeleton.get_bone_global_pose(_wrist_r)
	var now := body.affine_inverse() * wrist.origin
	var target := knob + Basis(Vector3.BACK, deg_to_rad(bolt.config.wrist_roll)) * (WRIST_AT - FINGERS)
	var arm := skeleton.get_bone_global_pose(_arm_r)
	arm.origin += body.basis * (target - now) * hold
	skeleton.set_bone_global_pose(_arm_r, arm)
	wrist = skeleton.get_bone_global_pose(_wrist_r)
	wrist.basis = body.basis * turn * body.basis.inverse() * wrist.basis
	skeleton.set_bone_global_pose(_wrist_r, wrist)
