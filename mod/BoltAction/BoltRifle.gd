extends Node3D
# Makes a held rifle a bolt-action rifle that takes magazines. Put it on the bolt, below References in a rig that is
# built on the game's SVD, M28, M28 (MOD) or Mosin, with a child called Handle, and give it a BoltConfig. On the M28 and
# Mosin the rig also needs a mesh called Magazine below References. The rest is added by itself.
# - A shot leaves the chamber empty. The reload key then works the bolt, as on the game's M28.
# - With the magazine empty or missing, the reload key is the game's own magazine change, which ends with the stroke.
# - The key for loading single rounds opens the bolt, which stays back. The fire key then puts in one loose round after
#   the other, and the first key closes the bolt again. A magazine in the rifle is filled up first. Without one, or with
#   a full one, a single round goes into the empty chamber.
# - While the bolt is open, the reload key changes the magazine, or puts one in. The bolt stays back, and loads the first
#   round when it is closed.
# - While the bolt is open, the rifle can be inspected with the game's own keys. The bolt stays back.
# - Pulling the trigger on an empty chamber clicks.
# The game itself handles the rifle as a semi-automatic, which is what gives it magazines.

signal shot                 # a round was fired, and the chamber is empty now
signal case_thrown          # the bolt has pulled the empty case out
signal closed               # the bolt is closed again
signal round_loaded         # a single round was put in by hand

const Stroke := preload("res://BoltAction/Stroke.gd")
const Base := preload("res://BoltAction/Base.gd")
const CHANGES := [&"Reload_Tactical", &"Reload_Empty", &"Magazine_Attach_Tactical", &"Magazine_Attach_Empty", &"Magazine_Detach", &"Insert_Reload", &"Insert_Attach"]
const STEADY := [&"Insert_Start", &"Insert_Idle", &"Insert", &"Insert_End", &"Charge"]   # a sight stays in front of the eye
const CARTRIDGE := "res://Items/Ammo/Cartridges/Cartridge_Rifle.tscn"

@export var config: Resource

var stroke := -1.0        # seconds into the stroke, below 0 when the bolt is at rest
var grip := 1.0           # how firmly the right hand holds the bolt, for Hands.gd
var reaching := 1.0       # how much the left hand is led to the magazine, for Hands.gd
var base := {}            # the game's rifle this one is built on, see Base.gd
var _check := Vector3.ZERO   # the ammo check of the M28 and Mosin: how far the bolt is lifted and pulled, and how firmly it is held
var rest: Vector3         # where the bolt is when it is closed
var _view := 18.0
var _muzzle := 0.0
var _working := false     # this stroke was started with the reload key
var _stopped := false     # the game's own step is skipped once
var _closing := false
var _passing := 0         # changes of state the animator has been asked for just now
var _changing := false    # a magazine change is playing
var _had_round := false   # before the game's own step
var _had_amount := 0
var _had_timer := 0.0
var _sighted_data: Resource   # copies of the rifle's data for the recoil only: with a red dot
var _scoped_data: Resource    # and with a magnifying scope

var _handle: Node3D
var _magazine: MeshInstance3D       # on the M28 and Mosin, which have none of their own
var _magazine_rest: Transform3D
var _round: Node3D
var _holder: Transform3D    # where the skeleton is by itself
var _aimed_pose: Transform3D   # the rifle in the hands while nothing plays
var _resting := 0.0         # for how long nothing has been playing
var _held := 0.0            # how much the rifle is kept in front of the eye, from 0 to 1


func _ready() -> void:
	var wrong := problems(owner)
	if not wrong.is_empty():
		push_error("[BoltAction] %s stays a semi-automatic: %s" % [owner.name, ", ".join(wrong)])
		set_process(false)
		set_physics_process(false)
		return
	base = Base.of(owner.skeleton)
	rest = position
	_holder = owner.skeleton.transform
	_handle = get_node("Handle")
	_muzzle = owner.muzzle.position.z
	Stroke.prepare(config, owner.animations, owner.animator, owner.skeleton)
	owner.fireTimer = 1.0
	if base["native"]:
		_take_over()
	prepare_recoil()
	var first := Node.new()
	first.name = "First"
	first.set_script(load("res://BoltAction/First.gd"))
	add_child(first)
	var before_loader := Node.new()
	var after_loader := Node.new()
	for node in [before_loader, after_loader]:
		node.set_script(load("res://BoltAction/ReloadKey.gd"))
		node.data = owner.gameData
	after_loader.first = before_loader
	add_child(before_loader)
	add_child(after_loader)
	_round = load(CARTRIDGE).instantiate()
	_round.name = "Round"
	_round.visible = false
	for mesh in _round.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = 2      # what the player holds
	get_parent().add_child.call_deferred(_round)
	var hands := SkeletonModifier3D.new()
	hands.name = "Hands"
	hands.set_script(load("res://BoltAction/Hands.gd"))
	hands.bolt = self
	owner.skeleton.add_child.call_deferred(hands)


# The M28 and Mosin know nothing of magazines. This runs before the rig's own _ready.
func _take_over() -> void:
	_magazine = get_parent().get_node("Magazine")
	_magazine_rest = _magazine.transform
	owner.magazine = _magazine
	if _magazine.has_node("Bullets") and _magazine.get_node("Bullets").get_child_count() >= 2:
		owner.bullets = _magazine.get_node("Bullets")
	var round_in_hand: Node = owner.skeleton.get_node_or_null("Bullet")
	if round_in_hand != null:
		round_in_hand.visible = false      # Round is used instead, at the place and size of the settings
	reaching = 0.0


# What is wrong with how the rifle is set up, in words for its maker. Empty if it is fine.
func problems(rig: Node) -> PackedStringArray:
	var wrong := PackedStringArray()
	if config == null or config.get_script() != load("res://BoltAction/BoltConfig.gd"):
		wrong.append("the bolt has no BoltConfig")
	if not has_node("Handle"):
		wrong.append("the bolt has no child called Handle")
	var built_on: Dictionary = Base.of(rig.skeleton) if rig != null and "skeleton" in rig else {}
	if built_on.is_empty():
		wrong.append("the rig is not built on the game's SVD_Rig, M28_Rig, M28_MOD_Rig or Mosin_Rig")
	elif get_parent() != rig.skeleton.get_node_or_null("References"):
		wrong.append("the bolt is not directly below References")
	elif built_on["native"] and not rig.skeleton.get_node("References").get_node_or_null("Magazine") is MeshInstance3D:
		wrong.append("the rig has no mesh called Magazine below References")
	var data: Resource = rig.data if rig != null and "data" in rig else null
	if data == null:
		wrong.append("the rig has no weapon data")
		return wrong
	if data.weaponAction != "Semi":
		wrong.append("weaponAction must be Semi")
	if not data.slideLock:
		wrong.append("slideLock must be true")
	if data.casing != 0:
		wrong.append("casing must be 0, the bolt throws the case out")
	if data.magazineSize < 1:
		wrong.append("magazineSize is missing")
	if data.ammo == null:
		wrong.append("ammo is missing")
	for sound in ["reload", "insertStart", "insert", "insertEnd"]:
		if data.get(sound) == null:
			wrong.append("the sound %s is missing" % sound)
	return wrong


func _process(delta: float) -> void:
	var optic: Node3D = owner.activeOptic
	owner.raycast.position.y = config.iron_height if optic == null else optic.position.y
	if config.suppressed_muzzle != 0.0:
		owner.muzzle.position.z = _muzzle if owner.activeMuzzle == null else config.suppressed_muzzle
	_follow_check()
	position = rest + Vector3(0, 0, -config.pull_length * pulled())
	_handle.rotation_degrees.z = -config.lift_angle * lifted()
	if _magazine != null:
		var body: int = owner.skeleton.find_bone(Base.body(base))
		var frame: Transform3D = owner.skeleton.get_bone_global_pose(body) * owner.skeleton.get_bone_global_rest(body).affine_inverse()
		_magazine.transform = frame.affine_inverse() * owner.skeleton.get_bone_global_pose(owner.skeleton.find_bone(Base.MAGAZINE_BONE)) * _magazine_rest
	_hold_sight(delta)
	_zoom(delta)


# The animations for the bolt and for single rounds move the rifle a little away from the eye. That turns a scope black, so while the player
# looks through a sight, arms and rifle are moved back by as much. Canted or from the hip it moves as always.
func _hold_sight(delta: float) -> void:
	var state := _state()
	_resting = _resting + delta if state == &"Idle" else 0.0
	if _resting > 0.5 or _aimed_pose == Transform3D():
		_aimed_pose = _pose()
	var settling := state == &"Idle" and _held > 0.0 and _resting <= 0.5   # the animator still blends into the pose at rest
	var steady: bool = (STEADY.has(state) or settling) and owner.gameData.isAiming and owner.activeOptic != null
	_held = move_toward(_held, 1.0 if steady else 0.0, delta * (20.0 if steady else 6.0))   # quickly, before the rifle has moved
	if _held == 0.0:
		owner.skeleton.transform = _holder
	else:   # the animations ran in the physics step before this, so this is what the player sees
		owner.skeleton.transform = _holder * Transform3D().interpolate_with(_aimed_pose * _pose().affine_inverse(), smoothstep(0.0, 1.0, _held))


# Where the animations have the rifle, on the skeleton
func _pose() -> Transform3D:
	var body: int = owner.skeleton.find_bone(Base.body(base))
	return owner.skeleton.get_bone_global_pose(body) * owner.skeleton.get_bone_global_rest(body).affine_inverse()


# How far the bolt is lifted and pulled, and how much the right hand belongs to it, all from 0 to 1
func lifted() -> float:
	return Stroke.lifted(base["times"], stroke) + _check.x


func pulled() -> float:
	return Stroke.pulled(base["times"], stroke) + _check.y


func held() -> float:
	return Stroke.held(base["times"], stroke) * grip + _check.z


# In the ammo check of the M28 and Mosin the bolt is opened a little. This one does what the rifle's own does.
func _follow_check() -> void:
	_check = Vector3.ZERO
	if not base["native"] or _state() != &"Ammo_Check":
		return
	var skeleton: Skeleton3D = owner.skeleton
	var main := skeleton.find_bone(base["prefix"] + "_Bolt_Main")
	var handle := skeleton.find_bone(base["prefix"] + "_Bolt_Handle")
	var turned := skeleton.get_bone_rest(handle).basis.get_rotation_quaternion().angle_to(skeleton.get_bone_pose_rotation(handle))
	var moved := skeleton.get_bone_pose_position(main).distance_to(skeleton.get_bone_rest(main).origin)
	var at: float = owner.animator.get("parameters/playback").get_current_play_position()
	var hand: Array = base["check"]
	_check = Vector3(clampf(rad_to_deg(turned) / base["lift_angle"], 0.0, 1.0), clampf(moved / base["pull_length"], 0.0, 1.0),
			smoothstep(hand[0] - 0.2, hand[0], at) - smoothstep(hand[1], hand[1] + 0.25, at))


# The game has just set its own zoom in this same step, so ours replaces it. Done in the physics step instead,
# the camera would get the two in turn and the screen would shake.
func _zoom(delta: float) -> void:
	var optic: Node3D = owner.activeOptic
	if optic == null or config.scope == &"" or optic.name != config.scope:
		return
	var step: int = clampi(owner.slotData.zoom, 1, 3) - 1
	_view = lerpf(_view, config.scope_view[step], minf(delta * 10.0, 1.0))
	optic.camera.fov = _view
	if owner.gameData.isAiming and not owner.gameData.isColliding and not owner.gameData.PIP:
		owner.gameData.aimFOV = config.screen_view[step]


func prepare_recoil() -> void:
	_sighted_data = owner.data.duplicate()
	_sighted_data.kick = minf(owner.data.kick, config.sighted_kick)
	_scoped_data = _sighted_data.duplicate()
	_scoped_data.verticalRecoil = config.scoped_climb
	_scoped_data.horizontalRecoil = config.scoped_drift


func recoil_data() -> Resource:
	var optic: Node3D = owner.activeOptic
	if optic == null or not owner.gameData.isAiming:
		return owner.data
	return _scoped_data if optic.get("camera") != null else _sighted_data   # only magnifying scopes have a camera


# Called by First just before the game's own step
func before() -> void:
	var slot = owner.slotData
	if slot == null:
		return
	_had_round = slot.chamber
	_had_amount = slot.amount
	_had_timer = owner.fireTimer
	owner.recoil.data = recoil_data()
	if Input.is_action_just_pressed("reload") and _can_work_bolt():
		owner.set_physics_process(false)   # or this same key press would also change the magazine
		_stopped = true
		_working = true
		owner.gameData.isFiring = false
		owner.gameData.isReloading = true
		owner.PlayReload()
		owner.animator["parameters/conditions/Charge"] = true
	var handling: Node = owner.get_node_or_null("Handling")
	if handling != null:
		handling.set_physics_process(not _working)   # _keep_aim does its step meanwhile
	owner.gameData.weaponAction = "Manual" if _working else owner.data.weaponAction   # the camera's zoom goes by this
	_load_rounds(slot)


# Runs right after the game's own step
func _physics_process(delta: float) -> void:
	if _working:
		_keep_aim(delta)
	if _stopped:
		_stopped = false
		owner.set_physics_process(true)
	var slot = owner.slotData
	if slot == null:
		return
	# A shot starts the game's timer again and takes a round. A changed magazine or ImmersiveXP's raising of the rifle does only one of them.
	if _had_round and (not slot.chamber or (owner.fireTimer < _had_timer and slot.amount == _had_amount - 1)):
		_shot(slot)
	elif not _had_round and Input.is_action_just_pressed("fire") and _can_fire(slot):
		_click()
	_follow(slot)


# The game lowers a semi-automatic while it reloads, but not a bolt-action rifle. ImmersiveXP lowers both. While the
# reload key works the bolt, the rifle's position is therefore set as if nothing was being reloaded, and it stays aimed.
# A magazine change still lowers it.
func _keep_aim(delta: float) -> void:
	var handling: Node = owner.get_node_or_null("Handling")
	if handling == null or handling.is_physics_processing():
		return
	var reloading: bool = owner.gameData.isReloading
	owner.gameData.isReloading = false
	handling._physics_process(delta)
	owner.gameData.isReloading = reloading


# The game has just loaded the next round by itself. Put it back: that takes the bolt.
func _shot(slot) -> void:
	slot.amount = _had_amount
	slot.chamber = false
	slot.casing = true         # the empty case stays in until the bolt is pulled
	owner.slideLocked = true   # the game's sign that a new magazine needs the bolt as well
	owner.UpdateBullets()
	shot.emit()


# The game's own selector click, a little higher so the two are easy to tell apart. ImmersiveXP has a click of its own.
func _click() -> void:
	if owner.has_method("PlayTriggerClick"):
		return
	var audio = owner.audioInstance2D.instantiate()
	owner.add_child(audio)
	audio.PlayInstance(owner.audioLibrary.semi)
	audio.pitch_scale *= 1.25


# The same conditions as the game's own firing step
func _can_fire(slot) -> bool:
	var g = owner.gameData
	if g.freeze or g.isCaching or g.isPlacing or g.isDrawing or _state() != &"Idle" or slot.state == "Jammed":
		return false
	return g.weaponPosition == 2 or g.isAiming or g.isCanted


func _can_work_bolt() -> bool:
	var g = owner.gameData
	if g.freeze or g.isCaching or g.isPlacing or g.isDrawing or g.isOccupied or g.isInspecting or g.isChecking or g.isReloading or _working:
		return false
	var slot = owner.slotData
	return _state() == &"Idle" and slot.state != "Jammed" and not slot.chamber and slot.amount > 0 and owner.magazine.visible


func _load_rounds(slot) -> void:
	var g = owner.gameData
	if g.freeze or g.isCaching or g.isPlacing or g.isDrawing:
		return
	var state := _state()
	if _inspect(state):
		return
	if Input.is_action_just_pressed("prepare"):
		if state == &"Idle" and not (g.isOccupied or g.isInspecting or g.isChecking or g.isReloading or g.isFiring or g.isClearing or g.isInserting or _working) and slot.state != "Jammed":
			owner.PlayInsertStart()
			_pass("Insert_Start")
			g.isInserting = true
		elif state == &"Insert_Idle" and g.isInserting:
			owner.PlayInsertEnd()
			_pass("Insert_End")
			_closing = true
	elif Input.is_action_just_pressed("insert") and state == &"Insert_Idle" and not _closing and _room(slot) and owner.interface.GetAmmo(owner.data):
		owner.PlayInsert()
		_pass("Insert")
		if _magazine_has_room(slot):
			slot.amount += 1
		else:
			slot.chamber = true
		round_loaded.emit()
	elif Input.is_action_just_pressed("reload") and state == &"Insert_Idle" and not _closing:
		_change_open(slot)


# Inspecting with the bolt open. The game's own keys for it do nothing while isInserting is on, so this does the same as its
# _input. isInserting stays on: it keeps the rifle from firing, from being put away and from being closed. True while inspecting.
func _inspect(state: StringName) -> bool:
	var g = owner.gameData
	if not g.isInserting:
		return false
	var open: bool = String(state).begins_with(Stroke.OPEN)
	if Input.is_action_pressed("rail_movement"):
		return g.isInspecting
	if Input.is_action_just_pressed("inspect"):
		if g.isInspecting:
			g.isInspecting = false
			g.inspectPosition = 1
			owner.PlayInspectEnd()
			_turn(&"Inspect_Idle")
			return true
		if (open or state == &"Insert_Idle") and not _closing and _passing == 0:
			g.isInspecting = true
			g.inspectPosition = 1
			owner.PlayInspectStart()
			_turn(&"Inspect_Front")
	elif g.isInspecting and Input.is_action_just_pressed("weapon_high") and g.inspectPosition == 1:
		g.inspectPosition = 2
		owner.PlayInspectRotate()
		_turn(&"Inspect_Back")
	elif g.isInspecting and Input.is_action_just_pressed("weapon_low") and g.inspectPosition == 2:
		g.inspectPosition = 1
		owner.PlayInspectRotate()
		_turn(&"Inspect_Front")
	return g.isInspecting


# Which way the animator goes while inspecting. Left on, as the game does.
func _turn(way: StringName) -> void:
	for condition in [&"Inspect_Front", &"Inspect_Back", &"Inspect_Idle"]:
		owner.animator["parameters/conditions/" + condition] = condition == way


# A magazine change with the bolt open. The game loads the first round from a new magazine by itself. Here that round
# goes back into the magazine, as it is the bolt that loads it.
func _change_open(slot) -> void:
	var swap: bool = owner.magazine.visible
	var loaded: bool = slot.chamber
	if not owner.interface.GetMagazine(owner.data, owner.weaponSlot, swap):
		return
	if slot.chamber and not loaded:
		slot.chamber = false
		slot.amount += 1
	owner.weaponSlot.get_child(0).UpdateDetails()
	if swap:
		owner.PlayReloadTactical()
		_pass("Insert_Reload")
		return
	owner.PlayMagazineAttachTactical()
	await _pass("Insert_Attach")
	owner.magazine.show()
	owner.UpdateBullets()


func _magazine_has_room(slot) -> bool:
	return owner.magazine.visible and slot.amount < owner.data.magazineSize


func _room(slot) -> bool:
	return _magazine_has_room(slot) or not slot.chamber


# Lets the animator go on to a state, once
func _pass(state: String) -> void:
	var condition := "parameters/conditions/" + state
	_passing += 1
	owner.animator[condition] = true
	await get_tree().create_timer(0.1, false).timeout
	owner.animator[condition] = false
	_passing -= 1


func _state() -> StringName:
	return owner.animator.get("parameters/playback").get_current_node()


# Follows the animation that is playing, and does what the stroke does at the right moments
func _follow(slot) -> void:
	var state := _state()
	var changing := CHANGES.has(state)
	var in_menu: bool = changing and owner.gameData.freeze   # the menu does not close during a reload, but as with the game's rifles it may
	if _working or (changing and not in_menu):   # the game forgets this at the start of a magazine change, and the view would stay zoomed in
		owner.gameData.isReloading = true
	elif _changing or in_menu:   # the game's own step, which ends a reload, does not run while the menu is open
		owner.gameData.isReloading = false
	_changing = changing
	var at: float = owner.animator.get("parameters/playback").get_current_play_position()
	var last := stroke
	grip = 1.0
	if base["native"]:
		reaching = Stroke.reaching(owner.GetAnimationLength() - (base["times"]["length"] if Stroke.STARTS.has(state) else 0.0), at) if CHANGES.has(state) else 0.0
	var times: Dictionary = base["times"]
	_round.visible = state == &"Insert" and at < Stroke.PUSHED
	match state:
		&"Insert_Start":
			stroke = Stroke.opening(times, at)
			grip = 1.0 - smoothstep(Stroke.LEAVE.x, Stroke.LEAVE.x + 0.12, at)
		&"Insert_Idle", &"Insert", &"Insert_Reload", &"Insert_Attach":
			stroke = times["hold"]
			grip = 0.0
			if _round.visible:
				_round.transform = Stroke.round_at(config, at).scaled_local(Vector3.ONE * config.round_size)
			elif state == &"Insert":
				owner.UpdateBullets()
		&"Insert_End":
			stroke = Stroke.closing(times, at)
			grip = smoothstep(Stroke.COME.y - 0.12, Stroke.COME.y, at)
		_:
			if String(state).begins_with(Stroke.OPEN):
				stroke = times["hold"]
				grip = 0.0
				return
			if not Stroke.STARTS.has(state):
				if _working and stroke >= 0.0:
					_working = false
					owner.gameData.isReloading = false
				if _closing and state == &"Idle":
					_closing = false
					owner.gameData.isInserting = false
				stroke = -1.0
				return
			if state == &"Charge":
				owner.animator["parameters/conditions/Charge"] = false
			stroke = maxf(at - Stroke.STARTS[state], -1.0)
	if last < 0.0 and stroke >= 0.0 and not _working and Stroke.STARTS.has(state):
		owner.PlayReload()
	if last < times["pull"][1] and stroke >= times["pull"][1] and slot.casing:
		slot.casing = false
		_eject()
	if last < times["lower"][1] and stroke >= times["lower"][1]:
		owner.slideLocked = false
		if (_working or _closing) and not slot.chamber and slot.amount > 0:
			slot.chamber = true
			slot.amount -= 1
			owner.UpdateBullets()
		closed.emit()


func _eject() -> void:
	var case: Node3D = owner.rigManager.casingRifle.instantiate()
	owner.ejector.add_child(case)
	case.Emit(false, 1.0)
	owner.PlayCasingDrop()
	case_thrown.emit()
