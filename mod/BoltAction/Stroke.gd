extends RefCounted
# The bolt stroke: when each part of it happens, and the animations it is built into.
# The game has no rifle with both a bolt and a removable magazine, so this makes the animations out of the game's own,
# on a copy that only rifles with the same settings use:
# - Charge: the right hand goes to the bolt, stays there for the stroke and goes back the same way
# - Reload_Empty and Magazine_Attach_Empty: the VSD's calm version, followed by the stroke
# - Insert_Start, Insert_Idle, Insert and Insert_End: the bolt stays open for single rounds. The arm comes from the
#   M28, which loads from above, and is turned to where this rifle's opening is.
# Hands.gd then leads the hands. The times match the sounds of the M28.

const LENGTH := 1.55
const REACH := Vector2(0.12, 0.4)     # seconds: the hand leaves the grip, and holds the bolt
const LIFT := Vector2(0.42, 0.55)
const PULL := Vector2(0.62, 0.75)
const PUSH := Vector2(0.81, 0.91)
const LOWER := Vector2(1.0, 1.1)
const RETURN := Vector2(1.12, 1.45)
# State of the animator: seconds into it when the stroke starts
const STARTS := {&"Charge": 0.0, &"Reload_Empty": 4.15, &"Magazine_Attach_Empty": 2.75}

const HOLD := 0.78                    # the bolt is all the way back
const HELD := 0.45                    # the moment in the VSD's charge when the hand is at its handle
const STEP := 1.0 / 30.0

# Single rounds. OPEN and CLOSE: seconds into Insert_Start and Insert_End, and the moment of the stroke they stand for.
const OPEN := [[0.0, 0.0], [0.48, 0.42], [0.65, 0.55], [0.85, 0.62], [1.0, 0.75], [1.3, 0.78]]
const CLOSE := [[0.0, 0.78], [0.35, 0.78], [0.37, 0.81], [0.48, 0.91], [0.62, 1.0], [0.73, 1.1], [1.43, 1.55]]
const LEAVE := Vector2(1.0, 1.28)     # Insert_Start: the hand goes from the open bolt to the pouch
const COME := Vector2(0.0, 0.33)      # Insert_End: and back
const PUSHED := 0.55                  # Insert: the round is in
const M28 := "res://Items/Weapons/M28/M28_MOD_Rig.tscn"
const ARM_FROM := Vector3(0.0, 0.005, -0.015)       # the M28's opening

static var _made := {}      # settings: the animations, and where the round is during Insert, one place for each STEP
static var _machine: AnimationNodeStateMachine


static func lifted(t: float) -> float:
	return smoothstep(LIFT.x, LIFT.y, t) - smoothstep(LOWER.x, LOWER.y, t)


static func pulled(t: float) -> float:
	return smoothstep(PULL.x, PULL.y, t) - smoothstep(PUSH.x, PUSH.y, t)


static func held(t: float) -> float:
	return smoothstep(REACH.x, REACH.y, t) - smoothstep(RETURN.x, RETURN.y, t)


static func at(table: Array, t: float) -> float:
	for i in range(1, table.size()):
		if t < table[i][0]:
			return lerpf(table[i - 1][1], table[i][1], (t - table[i - 1][0]) / (table[i][0] - table[i - 1][0]))
	return table[-1][1]


static func round_at(config: Resource, t: float) -> Transform3D:
	var places: Array[Transform3D] = _made[config]["round"]
	var i := clampf(t / STEP, 0.0, places.size() - 1.001)
	return places[int(i)].interpolate_with(places[int(i) + 1], i - int(i))


# For a mod's own Main.gd: makes the animations when the game starts, or it would stutter when the rifle is first drawn.
static func warm_up(rig_scene: PackedScene) -> bool:
	var rig: Node = rig_scene.instantiate()
	var bolt: Node = null
	for node in rig.find_children("*", "", true, false):
		if node.get_script() == load("res://BoltAction/BoltRifle.gd"):
			bolt = node
	var fine: bool = bolt != null and bolt.problems(rig).is_empty()
	if fine:
		prepare(bolt.config, rig.animations, rig.animator, rig.skeleton)
	else:
		push_error("[BoltAction] %s: %s" % [rig_scene.resource_path, "it has no node with BoltRifle.gd" if bolt == null else ", ".join(bolt.problems(rig))])
	rig.free()
	return fine


static func prepare(config: Resource, player: AnimationPlayer, tree: AnimationTree, skeleton: Skeleton3D) -> void:
	var original := player.get_animation_library(&"")
	if not _made.has(config):
		var library: AnimationLibrary = original.duplicate()
		var stroke := _stroke(original.get_animation(&"SVD_Charge"))
		_replace(library, &"SVD_Charge", stroke)
		_replace(library, &"SVD_Reload_Empty", _join(original.get_animation(&"SVD_Reload_Tactical"), STARTS[&"Reload_Empty"], stroke))
		_replace(library, &"SVD_Magazine_Attach_Empty", _join(original.get_animation(&"SVD_Magazine_Attach_Tactical"), STARTS[&"Magazine_Attach_Empty"], stroke))
		var places := _add_loading(config, library, stroke, original.get_animation(&"SVD_Charge"), skeleton.get_bone_global_rest(0))
		_made[config] = {"library": library, "round": places}
	if _machine == null:
		_machine = _add_states(tree.tree_root)
	player.remove_animation_library(&"")
	player.add_animation_library(&"", _made[config]["library"])
	tree.tree_root = _machine


static func _replace(library: AnimationLibrary, name: StringName, animation: Animation) -> void:
	library.remove_animation(name)
	library.add_animation(name, animation)


static func _stroke(charge: Animation) -> Animation:
	var result := Animation.new()
	result.length = LENGTH
	for track in charge.get_track_count():
		var type := charge.track_get_type(track)
		if type != Animation.TYPE_POSITION_3D and type != Animation.TYPE_ROTATION_3D:
			continue
		var to := result.add_track(type)
		result.track_set_path(to, charge.track_get_path(track))
		for i in int(LENGTH / STEP) + 1:
			var t := i * STEP
			var from := HELD * (clampf(t / REACH.y, 0.0, 1.0) if t < RETURN.x else 1.0 - clampf((t - RETURN.x) / (LENGTH - 0.05 - RETURN.x), 0.0, 1.0))
			_key(charge, track, from, result, to, t)
	return result


# The first animation up to a moment, then the stroke
static func _join(first: Animation, until: float, stroke: Animation) -> Animation:
	var result := Animation.new()
	result.length = until + stroke.length
	for track in first.get_track_count():
		var type := first.track_get_type(track)
		var to := result.add_track(type)
		result.track_set_path(to, first.track_get_path(track))
		if type != Animation.TYPE_POSITION_3D and type != Animation.TYPE_ROTATION_3D:
			for i in first.track_get_key_count(track):
				result.track_insert_key(to, first.track_get_key_time(track, i), first.track_get_key_value(track, i))
			continue
		for i in int(until / STEP) + 1:
			_key(first, track, i * STEP, result, to, i * STEP)
		var second := stroke.find_track(first.track_get_path(track), type)
		if second >= 0:
			for i in range(1, stroke.track_get_key_count(second)):
				_key(stroke, second, i * STEP, result, to, until + i * STEP)
	return result


static func _key(from: Animation, track: int, at: float, to: Animation, to_track: int, time: float) -> void:
	if from.track_get_type(track) == Animation.TYPE_POSITION_3D:
		to.position_track_insert_key(to_track, time, from.position_track_interpolate(track, at))
	else:
		to.rotation_track_insert_key(to_track, time, from.rotation_track_interpolate(track, at))


static func _add_loading(config: Resource, library: AnimationLibrary, stroke: Animation, charge: Animation, body_rest: Transform3D) -> Array[Transform3D]:
	var rig: Node = load(M28).instantiate()
	var from: Skeleton3D = rig.skeleton
	var body := StringName("M28_MOD_Body")
	var idle: Animation = rig.animations.get_animation(&"M28_MOD_Insert_Idle")
	var push: Animation = rig.animations.get_animation(&"M28_MOD_Insert")
	var turn := Transform3D(Basis(Vector3.BACK, deg_to_rad(config.opening_side)), config.opening) * Transform3D(Basis(), -ARM_FROM)
	# The rifle stays as it is while the bolt is held
	var base := _pose(charge, "SVD_Body", HELD) * body_rest.affine_inverse()
	var arm := func(animation: Animation, bone: String, t: float) -> Transform3D:
		var pose := _bone(animation, from, bone, t)
		if from.get_bone_parent(from.find_bone(bone)) >= 0:
			return pose
		var rifle := _bone(animation, from, body, t) * from.get_bone_global_rest(from.find_bone(body)).affine_inverse()
		return base * turn * rifle.affine_inverse() * pose
	var bones: Array[String] = []
	for i in from.get_bone_count():
		if from.get_bone_name(i).ends_with("_R") and not from.get_bone_name(i).begins_with("IK"):
			bones.append(from.get_bone_name(i))
	var made := {&"Insert_Start": OPEN[-1][0], &"Insert_Idle": STEP, &"Insert": push.length, &"Insert_End": CLOSE[-1][0]}
	for name in made:
		var result := Animation.new()
		result.length = made[name]
		var moment := func(t: float) -> float: return at(OPEN, t) if name == &"Insert_Start" else (at(CLOSE, t) if name == &"Insert_End" else HOLD)
		for track in stroke.get_track_count():
			if stroke.track_get_path(track).get_concatenated_subnames() in bones:
				continue
			var to := result.add_track(stroke.track_get_type(track))
			result.track_set_path(to, stroke.track_get_path(track))
			for i in ceili(result.length / STEP) + 1:
				var t := minf(i * STEP, result.length)
				_key(stroke, track, moment.call(t), result, to, t)
		for bone in bones:
			var path := NodePath("Armature/Skeleton3D:" + bone)
			var position := result.add_track(Animation.TYPE_POSITION_3D)
			var rotation := result.add_track(Animation.TYPE_ROTATION_3D)
			result.track_set_path(position, path)
			result.track_set_path(rotation, path)
			for i in ceili(result.length / STEP) + 1:
				var t := minf(i * STEP, result.length)
				var away := 1.0
				if name == &"Insert_Start":
					away = smoothstep(LEAVE.x, LEAVE.y, t)
				elif name == &"Insert_End":
					away = 1.0 - smoothstep(COME.x, COME.y, t)
				var pose: Transform3D = arm.call(push if name == &"Insert" else idle, bone, t if name == &"Insert" else 0.0)
				if away < 1.0:
					pose = _bone(stroke, from, bone, moment.call(t)).interpolate_with(pose, away)
				result.position_track_insert_key(position, t, pose.origin)
				result.rotation_track_insert_key(rotation, t, pose.basis.get_rotation_quaternion())
		library.add_animation("Bolt_" + name, result)
	var places: Array[Transform3D] = []
	for i in ceili(push.length / STEP) + 1:
		var t := minf(i * STEP, push.length)
		var rifle := _bone(push, from, body, t) * from.get_bone_global_rest(from.find_bone(body)).affine_inverse()
		places.append(turn * rifle.affine_inverse() * _bone(push, from, "M28_MOD_Bullet", t))
	rig.free()
	return places


# A bone relative to its parent at a moment of an animation. Bones the animation leaves alone are at rest.
static func _bone(animation: Animation, skeleton: Skeleton3D, bone: String, t: float) -> Transform3D:
	var rest := skeleton.get_bone_rest(skeleton.find_bone(bone))
	return _pose(animation, bone, t, rest.origin, rest.basis.get_rotation_quaternion())


static func _pose(animation: Animation, bone: String, t: float, origin := Vector3.ZERO, turn := Quaternion.IDENTITY) -> Transform3D:
	var path := NodePath("Armature/Skeleton3D:" + bone)
	var track := animation.find_track(path, Animation.TYPE_POSITION_3D)
	if track >= 0:
		origin = animation.position_track_interpolate(track, t)
	track = animation.find_track(path, Animation.TYPE_ROTATION_3D)
	if track >= 0:
		turn = animation.rotation_track_interpolate(track, t)
	return Transform3D(Basis(turn), origin)


# The same states and conditions as the M28 has, next to the VSD's
static func _add_states(original: AnimationNodeStateMachine) -> AnimationNodeStateMachine:
	var machine: AnimationNodeStateMachine = original.duplicate(true)
	for name in [&"Insert_Start", &"Insert_Idle", &"Insert", &"Insert_End"]:
		var node := AnimationNodeAnimation.new()
		node.animation = "Bolt_" + name
		machine.add_node(name, node)
	for way in [[&"Idle", &"Insert_Start", &"Insert_Start"], [&"Insert_Start", &"Insert_Idle", &""], [&"Insert_Idle", &"Insert", &"Insert"], [&"Insert", &"Insert_Idle", &""],
			[&"Insert_Idle", &"Insert_End", &"Insert_End"], [&"Insert_End", &"Idle", &""]]:
		var transition := AnimationNodeStateMachineTransition.new()
		transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
		transition.advance_condition = way[2]
		if way[2] == &"":
			transition.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
		machine.add_transition(way[0], way[1], transition)
	return machine
