extends Node3D
# Makes a held rifle a bolt-action rifle that takes magazines. Put it on the bolt, below References in a rig that is
# built on the game's SVD_Rig.tscn, with a child called Handle, and give it a BoltConfig. It adds the rest by itself.
# - A shot leaves the chamber empty. The reload key then works the bolt, as on the game's M28.
# - With the magazine empty or missing, the reload key is the game's own magazine change, which ends with the stroke.
# - The key for loading single rounds opens the bolt, which stays back. The fire key then puts in one loose round after
#   the other, and the first key closes the bolt again. A magazine in the rifle is filled up first. Without one, or with
#   a full one, a single round goes into the empty chamber.
# - Pulling the trigger on an empty chamber clicks.
# The game itself handles the rifle as a semi-automatic, which is what gives it magazines.

signal shot                 # a round was fired, and the chamber is empty now
signal case_thrown          # the bolt has pulled the empty case out
signal closed               # the bolt is closed again
signal round_loaded         # a single round was put in by hand

const Stroke := preload("res://BoltAction/Stroke.gd")
const CHANGES := [&"Reload_Tactical", &"Reload_Empty", &"Magazine_Attach_Tactical", &"Magazine_Attach_Empty", &"Magazine_Detach"]
const CARTRIDGE := "res://Items/Ammo/Cartridges/Cartridge_Rifle.tscn"

@export var config: Resource

var stroke := -1.0        # seconds into the stroke, below 0 when the bolt is at rest
var grip := 1.0           # how firmly the right hand holds the bolt, for Hands.gd
var rest: Vector3         # where the bolt is when it is closed
var _view := 18.0
var _muzzle := 0.0
var _working := false     # this stroke was started with the reload key
var _stopped := false     # the game's own step is skipped once
var _closing := false
var _had_round := false   # before the game's own step
var _had_amount := 0
var _had_timer := 0.0
var _sighted_data: Resource   # copies of the rifle's data for the recoil only: with a red dot
var _scoped_data: Resource    # and with a magnifying scope

var _handle: Node3D
var _round: Node3D


func _ready() -> void:
	var wrong := problems(owner)
	if not wrong.is_empty():
		push_error("[BoltAction] %s stays a semi-automatic: %s" % [owner.name, ", ".join(wrong)])
		set_process(false)
		set_physics_process(false)
		return
	rest = position
	_handle = get_node("Handle")
	_muzzle = owner.muzzle.position.z
	Stroke.prepare(config, owner.animations, owner.animator, owner.skeleton)
	owner.fireTimer = 1.0
	prepare_recoil()
	var first := Node.new()
	first.name = "First"
	first.set_script(load("res://BoltAction/First.gd"))
	add_child(first)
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


# What is wrong with how the rifle is set up, in words for its maker. Empty if it is fine.
func problems(rig: Node) -> PackedStringArray:
	var wrong := PackedStringArray()
	if config == null or config.get_script() != load("res://BoltAction/BoltConfig.gd"):
		wrong.append("the bolt has no BoltConfig")
	if not has_node("Handle"):
		wrong.append("the bolt has no child called Handle")
	if rig == null or not "skeleton" in rig or rig.skeleton == null or rig.skeleton.find_bone("SVD_Slide") != 3 or rig.skeleton.find_bone("SVD_Magazine") != 6:
		wrong.append("the rig is not built on the game's SVD_Rig.tscn")
	elif get_parent() != rig.skeleton.get_node_or_null("References"):
		wrong.append("the bolt is not directly below References")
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
	position = rest + Vector3(0, 0, -config.pull_length * Stroke.pulled(stroke))
	_handle.rotation_degrees.z = -config.lift_angle * Stroke.lifted(stroke)
	_zoom(delta)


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
	_load_rounds(slot)


# Runs right after the game's own step
func _physics_process(_delta: float) -> void:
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


func _magazine_has_room(slot) -> bool:
	return owner.magazine.visible and slot.amount < owner.data.magazineSize


func _room(slot) -> bool:
	return _magazine_has_room(slot) or not slot.chamber


# Lets the animator go on to a state, once
func _pass(state: String) -> void:
	var condition := "parameters/conditions/" + state
	owner.animator[condition] = true
	await get_tree().create_timer(0.1, false).timeout
	owner.animator[condition] = false


func _state() -> StringName:
	return owner.animator.get("parameters/playback").get_current_node()


# Follows the animation that is playing, and does what the stroke does at the right moments
func _follow(slot) -> void:
	var state := _state()
	if _working or CHANGES.has(state):   # the game forgets this at the start of a magazine change, and the view would stay zoomed in
		owner.gameData.isReloading = true
	var at: float = owner.animator.get("parameters/playback").get_current_play_position()
	var last := stroke
	grip = 1.0
	_round.visible = state == &"Insert" and at < Stroke.PUSHED
	match state:
		&"Insert_Start":
			stroke = Stroke.at(Stroke.OPEN, at)
			grip = 1.0 - smoothstep(Stroke.LEAVE.x, Stroke.LEAVE.x + 0.12, at)
		&"Insert_Idle", &"Insert":
			stroke = Stroke.HOLD
			grip = 0.0
			if _round.visible:
				_round.transform = Stroke.round_at(config, at).scaled_local(Vector3.ONE * config.round_size)
			elif state == &"Insert":
				owner.UpdateBullets()
		&"Insert_End":
			stroke = Stroke.at(Stroke.CLOSE, at)
			grip = smoothstep(Stroke.COME.y - 0.12, Stroke.COME.y, at)
		_:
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
	if last < Stroke.PULL.y and stroke >= Stroke.PULL.y and slot.casing:
		slot.casing = false
		_eject()
	if last < Stroke.LOWER.y and stroke >= Stroke.LOWER.y:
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
