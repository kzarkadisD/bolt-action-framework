extends RefCounted
# The game's rifles a rig can be built on, and what is different about them.
# - VSD: a pistol grip and magazines, but no bolt. The framework makes the whole stroke.
# - M28, M28 (MOD) and Mosin: a wooden stock and a bolt of their own, but no magazines. The framework keeps their stroke
#   and adds the magazine changes, made from the VSD's.
# times: seconds into the stroke. reach and back are when the hand gets hold of the bolt and lets go again.
# check: seconds into the ammo check when the hand has hold of the bolt. The VSD's is about the magazine instead.
# knob, lift_angle, pull_length: the rifle's own bolt, for the hand to be led from there to the new one.

const VSD := {
	"prefix": "SVD", "native": false,
	"times": {"reach": [0.12, 0.4], "lift": [0.42, 0.55], "pull": [0.62, 0.75], "hold": 0.78, "push": [0.81, 0.91], "lower": [1.0, 1.1], "back": [1.12, 1.45], "length": 1.55},
}
const M28_TIMES := {"reach": [0.2, 0.41], "lift": [0.41, 0.53], "pull": [0.65, 0.75], "hold": 0.78, "push": [0.82, 0.91], "lower": [1.0, 1.1], "back": [1.1, 1.35], "length": 1.63}
const NATIVE := [
	{"prefix": "M28_MOD", "native": true, "knob": Vector3(-0.0276, 0.0004, -0.0343), "lift_angle": 90.0, "pull_length": 0.081, "times": M28_TIMES, "check": [0.4, 1.8]},
	{"prefix": "M28", "native": true, "knob": Vector3(-0.0276, 0.0004, -0.0343), "lift_angle": 90.0, "pull_length": 0.081, "times": M28_TIMES, "check": [0.4, 1.8]},
	{"prefix": "Mosin", "native": true, "knob": Vector3(-0.0422, -0.0571, -0.0346), "lift_angle": 81.0, "pull_length": 0.103,
		"times": {"reach": [0.08, 0.24], "lift": [0.24, 0.37], "pull": [0.43, 0.55], "hold": 0.6, "push": [0.66, 0.76], "lower": [0.84, 0.94], "back": [0.94, 1.15], "length": 1.41}, "check": [0.5, 2.2]},
]
const MAGAZINE_BONE := "BoltAction_Magazine"


# The rifle a skeleton belongs to, or an empty dictionary
static func of(skeleton: Skeleton3D) -> Dictionary:
	if skeleton == null:
		return {}
	if skeleton.find_bone("SVD_Slide") == 3 and skeleton.find_bone("SVD_Magazine") == 6:
		return VSD
	for base in NATIVE:
		if skeleton.find_bone(base["prefix"] + "_Body") >= 0 and skeleton.find_bone(base["prefix"] + "_Bolt_Main") >= 0:
			return base
	return {}


static func body(base: Dictionary) -> String:
	return base["prefix"] + "_Body"


static func magazine_bone(base: Dictionary) -> String:
	return MAGAZINE_BONE if base["native"] else "SVD_Magazine"


# The M28 and Mosin have no bone for a magazine. This one is at rest where the rifle is, so a magazine below References
# is where its maker put it.
static func add_magazine_bone(skeleton: Skeleton3D, base: Dictionary) -> void:
	if not base["native"] or skeleton.find_bone(MAGAZINE_BONE) >= 0:
		return
	var parent := skeleton.find_bone(body(base))
	var rest := skeleton.get_bone_global_rest(parent).affine_inverse()
	var bone := skeleton.add_bone(MAGAZINE_BONE)
	skeleton.set_bone_parent(bone, parent)
	skeleton.set_bone_rest(bone, rest)
	skeleton.set_bone_pose(bone, rest)
