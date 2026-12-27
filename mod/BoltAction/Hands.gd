extends SkeletonModifier3D
# Fits the hands to the rifle after the animation, which is made for the VSD. BoltRifle.gd adds this by itself.
# Right hand: during the bolt stroke it holds the knob of the bolt handle and moves with it.
# Left hand: near the magazine the whole arm moves by the distance between the VSD's magazine and this one.
# Everywhere else the animation is left alone.

const Stroke := preload("res://BoltAction/Stroke.gd")
const BODY := 0
const MAGAZINE := 6
const ARM_R := 7
const WRIST_R := 9
const ARM_L := 30
const WRIST_L := 32
const FINGERS := Vector3(-0.078, 0.004, 0.067)         # where the fingers close, and
const WRIST_AT := Vector3(-0.056, -0.043, 0.028)       # where the wrist is, as the hand holds the VSD's handle
const GRIPS := [Vector3(0.0611, -0.1774, 0.1049), Vector3(0.0076, -0.1849, 0.1226)]   # the left wrist on the VSD's magazine: taking it out, putting it in
const NEAR := 0.07
const FAR := 0.15

var bolt: Node


func _process_modification() -> void:
	var skeleton: Skeleton3D = get_parent()
	if bolt == null:
		return
	_left(skeleton)
	if bolt.stroke >= 0.0:
		_right(skeleton, bolt.stroke)


func _left(skeleton: Skeleton3D) -> void:
	var magazine := skeleton.get_bone_global_pose(MAGAZINE) * skeleton.get_bone_global_rest(MAGAZINE).affine_inverse()
	var wrist := magazine.affine_inverse() * skeleton.get_bone_global_pose(WRIST_L).origin
	var distance := wrist.distance_to(Geometry3D.get_closest_point_to_segment(wrist, GRIPS[0], GRIPS[1]))
	if distance >= FAR:
		return
	var arm := skeleton.get_bone_global_pose(ARM_L)
	arm.origin += magazine.basis * bolt.config.magazine_shift * (1.0 - smoothstep(NEAR, FAR, distance))
	skeleton.set_bone_global_pose(ARM_L, arm)


func _right(skeleton: Skeleton3D, t: float) -> void:
	var hold: float = Stroke.held(t) * bolt.grip
	if hold <= 0.0:
		return
	var body := skeleton.get_bone_global_pose(BODY) * skeleton.get_bone_global_rest(BODY).affine_inverse()
	var knob: Vector3 = bolt.rest + (bolt.config.knob - bolt.rest).rotated(Vector3.BACK, -deg_to_rad(bolt.config.lift_angle) * Stroke.lifted(t))
	knob.z -= bolt.config.pull_length * Stroke.pulled(t)
	var turn := Basis(Vector3.BACK, deg_to_rad(bolt.config.wrist_roll) * hold)
	var wrist := skeleton.get_bone_global_pose(WRIST_R)
	var now := body.affine_inverse() * wrist.origin
	var target := knob + Basis(Vector3.BACK, deg_to_rad(bolt.config.wrist_roll)) * (WRIST_AT - FINGERS)
	var arm := skeleton.get_bone_global_pose(ARM_R)
	arm.origin += body.basis * (target - now) * hold
	skeleton.set_bone_global_pose(ARM_R, arm)
	wrist = skeleton.get_bone_global_pose(WRIST_R)
	wrist.basis = body.basis * turn * body.basis.inverse() * wrist.basis
	skeleton.set_bone_global_pose(WRIST_R, wrist)
