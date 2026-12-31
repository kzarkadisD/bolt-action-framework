extends RefCounted
# The bolt stroke: when each part of it happens, and the animations it is built into.
# The game has no rifle with both a bolt and a removable magazine, so this makes the animations out of the game's own,
# on a copy that only rifles with the same settings use:
# - Charge: the right hand goes to the bolt, stays there for the stroke and goes back the same way
# - Reload_Empty and Magazine_Attach_Empty: the VSD's calm version, followed by the stroke
# - Insert_Start, Insert_Idle, Insert and Insert_End: the bolt stays open for single rounds. The arm comes from the
#   M28, which loads from above, and is turned to where this rifle's opening is.
# - Insert_Reload and Insert_Attach: a magazine change with the bolt open, from Insert_Idle and back to it. The left hand
#   does the VSD's calm change while the right one holds the stock.
# - Open_Inspect_...: the rifle's own inspecting with the bolt open, from Insert_Idle and back to it
# Hands.gd then leads the hands. The times match the sounds of the M28.

const Base := preload("res://BoltAction/Base.gd")
const HELD := 0.45                    # the moment in the VSD's charge when the hand is at its handle
# State of the animator: seconds into it when the stroke starts
const STARTS := {&"Charge": 0.0, &"Reload_Empty": 4.15, &"Magazine_Attach_Empty": 2.75}
const OPEN_CHANGES := {&"Insert_Reload": &"SVD_Reload_Tactical", &"Insert_Attach": &"SVD_Magazine_Attach_Tactical"}   # with the bolt open
const INSPECTS := [&"Inspect_Front", &"Inspect_Back", &"Inspect_Back_Return", &"Inspect_Front_Idle", &"Inspect_Back_Idle"]   # the game's. The last two are the ways back
const OPEN := "Open_"                 # before the names of the ones with the bolt open
const STEP := 1.0 / 30.0

# Single rounds, in seconds into Insert_Start, Insert_End and Insert
const LEAVE := Vector2(1.0, 1.28)     # Insert_Start: the hand goes from the open bolt to the pouch
const COME := Vector2(0.0, 0.33)      # Insert_End: and back
const PUSHED := 0.55                  # Insert: the round is in
const SIDEWAYS := Vector2(0.32, 0.45) # Insert, with a round_seat: the round goes in from the side,
const CHAMBER := 0.085                # and this far forward until PUSHED
const M28 := "res://Items/Weapons/M28/M28_MOD_Rig.tscn"
const ARM_FROM := Vector3(0.0, 0.005, -0.015)       # the M28's opening

static var _made := {}      # settings: the animations, and where the round is during Insert, one place for each STEP
static var _machines := {}  # base rifle: the states of its animator
static var _clips := {}     # settings: the movements Mag Loader asks for, see BoltByHand.gd
static var rigs := {}       # scene of a rifle: its settings, from warm_up


static func lifted(times: Dictionary, t: float) -> float:
	return smoothstep(times["lift"][0], times["lift"][1], t) - smoothstep(times["lower"][0], times["lower"][1], t)


static func pulled(times: Dictionary, t: float) -> float:
	return smoothstep(times["pull"][0], times["pull"][1], t) - smoothstep(times["push"][0], times["push"][1], t)


static func held(times: Dictionary, t: float) -> float:
	return smoothstep(times["reach"][0], times["reach"][1], t) - smoothstep(times["back"][0], times["back"][1], t)


# The moment of the stroke that Insert_Start and Insert_End stand for. They follow the sounds of the M28.
static func opening(times: Dictionary, t: float) -> float:
	return _at([[0.0, 0.0], [0.48, times["lift"][0]], [0.65, times["lift"][1]], [0.85, times["pull"][0]], [1.0, times["pull"][1]], [1.3, times["hold"]]], t)


static func closing(times: Dictionary, t: float) -> float:
	return _at([[0.0, times["hold"]], [0.35, times["hold"]], [0.37, times["push"][0]], [0.48, times["push"][1]], [0.62, times["lower"][0]], [0.73, times["lower"][1]], [1.43, times["length"]]], t)


static func _at(table: Array, t: float) -> float:
	for i in range(1, table.size()):
		if t < table[i][0]:
			return lerpf(table[i - 1][1], table[i][1], (t - table[i - 1][0]) / (table[i][0] - table[i - 1][0]))
	return table[-1][1]


# Rifles with a wooden stock: how much the left hand belongs to the magazine during a magazine change
static func reaching(length: float, t: float) -> float:
	return smoothstep(0.2, 0.42, t) - smoothstep(length - 1.25, length - 0.95, t)   # not while the hand is on the VSD's own, longer handguard


static func round_at(config: Resource, t: float) -> Transform3D:
	var places: Array[Transform3D] = _made[config]["round"]
	var seat: Vector3 = config.round_seat
	var i := clampf((t if seat == Vector3.ZERO else minf(t, SIDEWAYS.x)) / STEP, 0.0, places.size() - 1.001)
	var place := places[int(i)].interpolate_with(places[int(i) + 1], i - int(i))
	if seat == Vector3.ZERO:
		return place
	var level := smoothstep(SIDEWAYS.x - 0.06, SIDEWAYS.x + 0.02, t)   # at the height of the opening first, then in
	var inside := smoothstep(SIDEWAYS.x, SIDEWAYS.y, t)
	var turned := place.interpolate_with(Transform3D.IDENTITY, level)
	var at := Vector3(lerpf(place.origin.x, seat.x, inside), lerpf(place.origin.y, seat.y, level), lerpf(place.origin.z, seat.z, level))
	at.z += CHAMBER * smoothstep(SIDEWAYS.y, PUSHED, t)
	return Transform3D(turned.basis, at)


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
		rigs[rig_scene.resource_path] = bolt.config
	else:
		push_error("[BoltAction] %s: %s" % [rig_scene.resource_path, "it has no node with BoltRifle.gd" if bolt == null else ", ".join(bolt.problems(rig))])
	rig.free()
	return fine


static func prepare(config: Resource, player: AnimationPlayer, tree: AnimationTree, skeleton: Skeleton3D) -> void:
	var base := Base.of(skeleton)
	Base.add_magazine_bone(skeleton, base)
	var original := player.get_animation_library(&"")
	if not _made.has(config):
		var library: AnimationLibrary = original.duplicate()
		var stroke: Animation
		if base["native"]:
			stroke = original.get_animation(base["prefix"] + "_Reload")
			_add_changes(library, base, skeleton, original.get_animation(base["prefix"] + "_Idle"), stroke)
		else:
			stroke = _stroke(base["times"], original.get_animation(&"SVD_Charge"))
			_replace(library, &"SVD_Charge", stroke)
			_replace(library, &"SVD_Reload_Empty", _join(original.get_animation(&"SVD_Reload_Tactical"), STARTS[&"Reload_Empty"], stroke))
			_replace(library, &"SVD_Magazine_Attach_Empty", _join(original.get_animation(&"SVD_Magazine_Attach_Tactical"), STARTS[&"Magazine_Attach_Empty"], stroke))
		var places := _add_loading(config, base, library, stroke, skeleton)
		_add_open_changes(library, base, skeleton)
		_add_open_inspects(library, base, skeleton)
		_made[config] = {"library": library, "round": places}
	if not _machines.has(base["prefix"]):
		_machines[base["prefix"]] = _add_states(tree.tree_root, base["native"])
	player.remove_animation_library(&"")
	player.add_animation_library(&"", _made[config]["library"])
	tree.tree_root = _machines[base["prefix"]]


# Only these, as Mag Loader goes by the ends of the names, and others have the same
static func clips(config: Resource) -> AnimationLibrary:
	if not _clips.has(config):
		var all: AnimationLibrary = _made[config]["library"]
		var library := AnimationLibrary.new()
		for name in all.get_animation_list():
			for wanted in ["SVD_", "Bolt_"]:
				if String(name).trim_prefix(wanted) in ["Magazine_Check", "Charge", "Magazine_Detach", "Magazine_Attach_Tactical", "Reload_Tactical"]:
					library.add_animation(name, all.get_animation(name))
			for base in Base.NATIVE + [Base.VSD]:
				if name == StringName(base["prefix"] + "_Idle"):
					library.add_animation(name, all.get_animation(name))
		_clips[config] = library
	return _clips[config]


static func _replace(library: AnimationLibrary, name: StringName, animation: Animation) -> void:
	library.remove_animation(name)
	library.add_animation(name, animation)


static func _stroke(times: Dictionary, charge: Animation) -> Animation:
	var result := Animation.new()
	result.length = times["length"]
	for track in charge.get_track_count():
		var type := charge.track_get_type(track)
		if type != Animation.TYPE_POSITION_3D and type != Animation.TYPE_ROTATION_3D:
			continue
		var to := result.add_track(type)
		result.track_set_path(to, charge.track_get_path(track))
		for i in int(result.length / STEP) + 1:
			var t := i * STEP
			var from := HELD * (clampf(t / times["reach"][1], 0.0, 1.0) if t < times["back"][0] else 1.0 - clampf((t - times["back"][0]) / (result.length - 0.05 - times["back"][0]), 0.0, 1.0))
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
	match from.track_get_type(track):
		Animation.TYPE_POSITION_3D:
			to.position_track_insert_key(to_track, time, from.position_track_interpolate(track, at))
		Animation.TYPE_ROTATION_3D:
			to.rotation_track_insert_key(to_track, time, from.rotation_track_interpolate(track, at))
		Animation.TYPE_SCALE_3D:   # the M28 has a few of these
			to.scale_track_insert_key(to_track, time, from.scale_track_interpolate(track, at))


static func _add_loading(config: Resource, base: Dictionary, library: AnimationLibrary, stroke: Animation, skeleton: Skeleton3D) -> Array[Transform3D]:
	var rig: Node = load(M28).instantiate()
	var from: Skeleton3D = rig.skeleton
	var body := StringName("M28_MOD_Body")
	var idle: Animation = rig.animations.get_animation(&"M28_MOD_Insert_Idle")
	var push: Animation = rig.animations.get_animation(&"M28_MOD_Insert")
	var turn := Transform3D(Basis(Vector3.BACK, deg_to_rad(config.opening_side)), config.opening) * Transform3D(Basis(), -ARM_FROM)
	# The rifle stays as it is while the bolt is held
	var times: Dictionary = base["times"]
	var place := _frame(stroke, skeleton, Base.body(base), times["hold"])
	var arm := func(animation: Animation, bone: String, t: float) -> Transform3D:
		var pose := _bone(animation, from, bone, t)
		if from.get_bone_parent(from.find_bone(bone)) >= 0:
			return pose
		var rifle := _bone(animation, from, body, t) * from.get_bone_global_rest(from.find_bone(body)).affine_inverse()
		return place * turn * rifle.affine_inverse() * pose
	var bones: Array[String] = []
	for i in from.get_bone_count():
		if from.get_bone_name(i).ends_with("_R") and not from.get_bone_name(i).begins_with("IK"):
			bones.append(from.get_bone_name(i))
	var made := {&"Insert_Start": 1.3, &"Insert_Idle": STEP, &"Insert": push.length, &"Insert_End": 1.43}
	for name in made:
		var result := Animation.new()
		result.length = made[name]
		var moment := func(t: float) -> float: return opening(times, t) if name == &"Insert_Start" else (closing(times, t) if name == &"Insert_End" else times["hold"])
		for track in stroke.get_track_count():
			if stroke.track_get_path(track).get_concatenated_subnames() in bones or not stroke.track_get_type(track) in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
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


# Where the rifle is during an animation: its body, relative to where it is at rest
static func _frame(animation: Animation, skeleton: Skeleton3D, body: String, t: float) -> Transform3D:
	return _bone(animation, skeleton, body, t) * skeleton.get_bone_global_rest(skeleton.find_bone(body)).affine_inverse()


# Magazine changes for the M28 and Mosin. The left arm, the magazine and the movement of the rifle come from the VSD.
# The right hand stays on the stock, and the left one starts and ends where it holds this rifle.
static func _add_changes(library: AnimationLibrary, base: Dictionary, skeleton: Skeleton3D, idle: Animation, stroke: Animation) -> void:
	var rig: Node = load("res://Items/Weapons/SVD/SVD_Rig.tscn").instantiate()
	var from: AnimationLibrary = rig.animations.get_animation_library(&"")
	library.add_animation(&"Bolt_Charge", stroke)
	for name in [&"Reload_Tactical", &"Magazine_Attach_Tactical", &"Magazine_Detach", &"Magazine_Check"]:
		library.add_animation("Bolt_" + name, _change(from.get_animation("SVD_" + name), rig.skeleton, base, skeleton, idle))
	library.add_animation(&"Bolt_Reload_Empty", _join(library.get_animation(&"Bolt_Reload_Tactical"), STARTS[&"Reload_Empty"], stroke))
	library.add_animation(&"Bolt_Magazine_Attach_Empty", _join(library.get_animation(&"Bolt_Magazine_Attach_Tactical"), STARTS[&"Magazine_Attach_Empty"], stroke))
	rig.free()


# Magazine changes while the bolt is open: from Insert_Idle and back to it
static func _add_open_changes(library: AnimationLibrary, base: Dictionary, skeleton: Skeleton3D) -> void:
	var rig: Node = load("res://Items/Weapons/SVD/SVD_Rig.tscn").instantiate()
	var from: AnimationLibrary = rig.animations.get_animation_library(&"")
	var idle := library.get_animation(&"Bolt_Insert_Idle")
	var stock := library.get_animation(base["prefix"] + "_Idle")
	for name in OPEN_CHANGES:
		library.add_animation("Bolt_" + name, _change(from.get_animation(OPEN_CHANGES[name]), rig.skeleton, base, skeleton, idle, stock))
	rig.free()


# Inspecting while the bolt is open. The turns are the rifle's own. It starts and ends as in Insert_Idle, and what is neither
# an arm nor the rifle or its magazine, like the bolt of the M28 and Mosin, stays as it is there.
static func _add_open_inspects(library: AnimationLibrary, base: Dictionary, skeleton: Skeleton3D) -> void:
	var open := library.get_animation(&"Bolt_Insert_Idle")
	var body := Base.body(base)
	var open_body := _bone(open, skeleton, body, 0.0)
	for name in INSPECTS:
		var own := library.get_animation(base["prefix"] + "_" + name)
		var result := Animation.new()
		result.length = own.length
		for track in own.get_track_count():
			if not own.track_get_type(track) in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D]:
				own.copy_track(track, result)
		for i in skeleton.get_bone_count():
			var bone := skeleton.get_bone_name(i)
			if bone.begins_with("IK") or bone == "neutral_bone":
				continue
			var moves := bone == body or bone == Base.magazine_bone(base) or bone.ends_with("_L") or bone.ends_with("_R")
			var root := skeleton.get_bone_parent(i) < 0 and bone != body
			var still := _bone(open, skeleton, bone, 0.0)
			var path := NodePath("Armature/Skeleton3D:" + bone)
			var position := result.add_track(Animation.TYPE_POSITION_3D)
			var rotation := result.add_track(Animation.TYPE_ROTATION_3D)
			result.track_set_path(position, path)
			result.track_set_path(rotation, path)
			for k in ceili(result.length / STEP) + 1:
				var t := minf(k * STEP, result.length)
				var turned := 1.0      # how much of the rifle's own movement there is
				if name == &"Inspect_Front":
					turned = smoothstep(0.0, 0.35, t)
				elif name.ends_with("_Idle"):
					turned = 1.0 - smoothstep(result.length - 0.35, result.length, t)
				var pose := _bone(own, skeleton, bone, t)
				if root:      # arms and the like stay with the rifle while it moves
					var own_body := _bone(own, skeleton, body, t)
					var from := open_body.affine_inverse() * still
					pose = open_body.interpolate_with(own_body, turned) * from.interpolate_with(own_body.affine_inverse() * pose, turned if moves else 0.0)
				else:
					pose = still.interpolate_with(pose, turned if moves else 0.0)
				result.position_track_insert_key(position, t, pose.origin)
				result.rotation_track_insert_key(rotation, t, pose.basis.get_rotation_quaternion())
		library.add_animation("Bolt_" + OPEN + name, result)


# stock: an animation in which the right hand holds the rifle. It goes there for the change, instead of staying as in idle.
static func _change(vsd: Animation, from: Skeleton3D, base: Dictionary, skeleton: Skeleton3D, idle: Animation, stock: Animation = null) -> Animation:
	var result := Animation.new()
	result.length = vsd.length
	var body := Base.body(base)
	var start := _frame(vsd, from, "SVD_Body", 0.0).affine_inverse()
	var here := _frame(idle, skeleton, body, 0.0)
	var there := _frame(stock, skeleton, body, 0.0) if stock != null else here
	var body_rest := skeleton.get_bone_global_rest(skeleton.find_bone(body))
	var magazine_rest := from.get_bone_global_rest(from.find_bone("SVD_Magazine")).affine_inverse()
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i)
		if bone.begins_with("IK") or bone == "neutral_bone":
			continue
		var left := bone.ends_with("_L")
		var root := skeleton.get_bone_parent(i) < 0
		var still := _bone(idle, skeleton, bone, 0.0)
		var path := NodePath("Armature/Skeleton3D:" + bone)
		var position := result.add_track(Animation.TYPE_POSITION_3D)
		var rotation := result.add_track(Animation.TYPE_ROTATION_3D)
		result.track_set_path(position, path)
		result.track_set_path(rotation, path)
		for k in ceili(result.length / STEP) + 1:
			var t := minf(k * STEP, result.length)
			var rifle := _frame(vsd, from, "SVD_Body", t)
			var pose := still
			# On the VSD itself the hand holds the same places all the time, so it only needs to leave and arrive softly
			var reach := reaching(result.length, t) if base["native"] else smoothstep(0.0, 0.2, t) - smoothstep(result.length - 0.2, result.length, t)
			if bone == "SVD_Magazine":
				pose = _bone(vsd, from, bone, t)
				if root:
					pose = rifle * start * here * rifle.affine_inverse() * pose
			elif bone == Base.MAGAZINE_BONE:
				pose = body_rest.affine_inverse() * rifle.affine_inverse() * _bone(vsd, from, "SVD_Magazine", t) * magazine_rest
			elif bone == body:
				pose = rifle * start * still
			elif left:
				var theirs := _bone(vsd, from, bone, t)
				if root:
					pose = rifle * start * here * (here.affine_inverse() * still).interpolate_with(rifle.affine_inverse() * theirs, reach)
				else:
					pose = still.interpolate_with(theirs, reach)
			elif stock != null and bone.ends_with("_R"):
				var held := smoothstep(0.0, 0.35, t) - smoothstep(result.length - 0.35, result.length, t)
				var on_stock := _bone(stock, skeleton, bone, 0.0)
				if root:
					pose = rifle * start * here * (here.affine_inverse() * still).interpolate_with(there.affine_inverse() * on_stock, held)
				else:
					pose = still.interpolate_with(on_stock, held)
			elif root:
				pose = rifle * start * still
			result.position_track_insert_key(position, t, pose.origin)
			result.rotation_track_insert_key(rotation, t, pose.basis.get_rotation_quaternion())
	for track in vsd.get_track_count():   # the moment the game shows or hides the rounds
		if vsd.track_get_type(track) == Animation.TYPE_METHOD:
			var to := result.add_track(Animation.TYPE_METHOD)
			result.track_set_path(to, vsd.track_get_path(track))
			for k in vsd.track_get_key_count(track):
				result.track_insert_key(to, vsd.track_get_key_time(track, k), vsd.track_get_key_value(track, k))
	return result


# Adds the states and conditions the game's code asks for, and leaves the ones the rifle has
static func _add_states(original: AnimationNodeStateMachine, native: bool) -> AnimationNodeStateMachine:
	var machine: AnimationNodeStateMachine = original.duplicate(true)
	var names := [&"Insert_Start", &"Insert_Idle", &"Insert", &"Insert_End"]
	var ways := [[&"Idle", &"Insert_Start", &"Insert_Start"], [&"Insert_Start", &"Insert_Idle", &""], [&"Insert_Idle", &"Insert", &"Insert"], [&"Insert", &"Insert_Idle", &""],
			[&"Insert_Idle", &"Insert_End", &"Insert_End"], [&"Insert_End", &"Idle", &""]]
	for name in OPEN_CHANGES:
		names.append(name)
		ways.append([&"Insert_Idle", name, name])
		ways.append([name, &"Insert_Idle", &""])
	if native:
		for name in [&"Charge", &"Reload_Tactical", &"Reload_Empty", &"Magazine_Attach_Tactical", &"Magazine_Attach_Empty", &"Magazine_Detach"]:
			names.append(name)
			ways.append([&"Idle", name, name])
			ways.append([name, &"Idle", &""])
	for i in original.get_transition_count():   # inspecting with the bolt open goes the same ways as the game's, but from and to Insert_Idle
		var from := original.get_transition_from(i)
		var to := original.get_transition_to(i)
		if INSPECTS.has(from) or INSPECTS.has(to):
			ways.append([_open_state(from), _open_state(to), &"", original.get_transition(i).duplicate()])
	for name in INSPECTS:
		names.append(_open_state(name))
	for name in names:
		if not machine.has_node(name):
			machine.add_node(name, AnimationNodeAnimation.new())
		machine.get_node(name).animation = "Bolt_" + name
	for way in ways:
		if machine.has_transition(way[0], way[1]):
			continue
		if way.size() > 3:
			machine.add_transition(way[0], way[1], way[3])
			continue
		var transition := AnimationNodeStateMachineTransition.new()
		transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
		transition.advance_condition = way[2]
		if way[2] == &"":
			transition.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
		machine.add_transition(way[0], way[1], transition)
	return machine


static func _open_state(state: StringName) -> StringName:
	return StringName(OPEN + state) if INSPECTS.has(state) else &"Insert_Idle"
