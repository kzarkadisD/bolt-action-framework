extends SceneTree
# Plays a rifle made with the framework, with the game's own weapon code and simulated keys: shots, bolt, magazine changes, single rounds.
# PART: only the single rounds (rounds), only magazine changes with the bolt open (open), only inspecting with it open (inspect), or all the rest (main).
# MOD_ZIP: the packed mod, FRAMEWORK: the packed framework, as .zip files. IXP: optional, a .zip copy of the mod ImmersiveXP, which replaces the game's weapon code. GUN, MAG: the rifle's and its magazine's .tres. RIG: its _Rig.tscn.
var bad := 0
func check(name: String, ok: bool, extra = "") -> void:
	print("CHECK ", "ok   " if ok else "FAIL ", name, " ", extra)
	if not ok: bad += 1
func node(name: String, parent: Node, made: Node = null) -> Node:
	var n := made if made != null else Node3D.new(); n.name = name; parent.add_child(n); return n
func script(code: String) -> GDScript: var s := GDScript.new(); s.source_code = code; s.reload(); return s
var keep := []   # or the replaced scripts would be dropped again
var rig; var slot; var g; var ui; var man; var gun; var mag; var far := 0.0; var clicks := 0; var cases := 0; var sounds := []
func steps(n: int) -> void: for i in n: await physics_frame
func seconds(t: float) -> void: await steps(int(t * Engine.physics_ticks_per_second))
func tap(action: String) -> void:
	Input.action_press(action); await steps(2); Input.action_release(action); await steps(2)
func settle(limit := 8.0) -> float:   # waits until the rifle is at rest and tells how long it took
	var t := 0
	while t < limit * Engine.physics_ticks_per_second:
		await physics_frame; t += 1
		if t > 30 and rig.animator.get("parameters/playback").get_current_node() == &"Idle" and not g.isReloading: break
	return float(t) / Engine.physics_ticks_per_second
func state() -> Array: return [slot.amount, slot.chamber]
func is_state(name: String, amount: int, chamber: bool) -> void: check(name, slot.amount == amount and slot.chamber == chamber, state())
func _initialize() -> void: run()
func run() -> void:
	for z in ["FRAMEWORK", "MOD_ZIP"]: if OS.get_environment(z) != "": check(z + " mounts", ProjectSettings.load_resource_pack(OS.get_environment(z)))
	g = load("res://Resources/GameData.tres")
	if OS.get_environment("IXP") != "":
		check("ImmersiveXP mounts", ProjectSettings.load_resource_pack(OS.get_environment("IXP")))
		for n in ["Recoil", "WeaponRig", "Handling"]: var s: Script = load("res://ImmersiveXP/%s.gd" % n); s.take_over_path("res://Scripts/%s.gd" % n); keep.append(s)
		g.set_script(load("res://ImmersiveXP/GameData.gd"))
		for b in ["SVD/SVD", "M28/M28", "M28/M28_MOD", "Mosin/Mosin"]: keep.append(ResourceLoader.load("res://Items/Weapons/%s_Rig.tscn" % b, "", ResourceLoader.CACHE_MODE_REPLACE))   # the game has it loaded with the plain code
	var scene := OS.get_environment("RIG"); gun = load(OS.get_environment("GUN")); mag = load(OS.get_environment("MAG")); check("animations made at the start", load("res://BoltAction/Stroke.gd").warm_up(load(scene))); var full: int = mag.maxAmount
	# The few parts of the game's scene that the weapon code asks for
	var map := Node.new(); map.name = "Map"; root.add_child(map); current_scene = map; var core := node("Core", map); var cam := node("Camera", core); node("ID", cam)
	man = node("Manager", cam, script("extends Node3D\nvar primarySlot\nvar secondarySlot\nvar flash\nvar muzzleFlash = load('res://Test/x') if false else null\nvar muzzleSmoke\nvar casingRifle\nvar hitDefault\nvar hitBlood\n").new())
	var u := node("UI", core); var item := script("extends Node\nvar slotData\nfunc UpdateDetails(): pass\nfunc UpdateSprite(): pass\n")
	# GetMagazine is the game's own (Interface.gd), with the magazines in a list instead of the inventory grid
	ui = node("Interface", u, script("""extends Node
var mags := []
var loose := 0
func GetAmmo(_data):
	if loose == 0: return false
	loose -= 1; return true
func GetMagazine(_data, weaponSlot, swap):
	var best = null
	for m in mags: if m.amount != 0 and (best == null or m.amount > best.amount): best = m
	if best == null: return false
	var s = weaponSlot.get_child(0).slotData
	if swap:
		var w = s.amount; s.amount = best.amount; best.amount = w
		if s.amount != 0 and not s.chamber: s.chamber = true; s.amount -= 1
	else:
		if s.chamber: s.amount = best.amount
		else: s.amount = best.amount - 1; s.chamber = true
		mags.erase(best)
	return true
""").new())
	var hud := node("HUD", u, script("extends Node3D\nvar chamber\nvar magazine\n").new())
	for n in ["chamber", "magazine"]: var a := node(n, hud, Control.new()); var b := node("B", a, Control.new()); node("L", b, Label.new()); hud.set(n, a)
	slot = load("res://Scripts/SlotData.gd").new(); slot.itemData = gun; slot.amount = full; slot.chamber = true; slot.condition = 100; slot.mode = 1; slot.nested.append(mag)
	var ps := node("Primary", map, Node.new()); var it = item.new(); it.slotData = slot; ps.add_child(it); man.primarySlot = ps
	# Simple stand-ins for smoke and cases: they only count
	var fx := PackedScene.new(); var puff = script("extends Node3D\nfunc Emit(_a, _b): get_tree().set_meta('cases', get_tree().get_meta('cases', 0) + 1)\n").new(); fx.pack(puff); man.casingRifle = fx
	var fy := PackedScene.new(); fy.pack(script("extends Node3D\nfunc Emit(_a, _b): pass\n").new()); man.muzzleSmoke = fy; man.muzzleFlash = fy
	for p in ["freeze", "isCaching", "isPlacing", "isDrawing", "isOccupied", "isInserting", "isTransitioning", "isColliding", "isAiming", "secondary"]: g.set(p, false)
	g.primary = true; g.aimMode = 1
	rig = load(scene).instantiate(); man.add_child(rig); await steps(5); rig.Magazine(true, false); g.weaponPosition = 2; await steps(20)
	check("weapon code in use", OS.get_environment("IXP") == "" or "jamMultiplier" in rig, rig.get_script().resource_path)
	if rig.bullets:
		var shown := []; var had: int = slot.amount
		for n in 3: slot.amount = n; rig.UpdateBullets(); shown.append(rig.bullets.get_children().slice(0, 2).map(func(b): return b.is_visible_in_tree()))
		slot.amount = had; rig.UpdateBullets(); check("rounds show in the magazine as long as there are any", shown == [[false, false], [false, true], [true, true]] and (not rig.skeleton.get_node("References/Bolt").base.native or rig.magazine.is_ancestor_of(rig.bullets)), shown)
	check("at rest", rig.animator.get("parameters/playback").get_current_node() == &"Idle" and rig.magazine.visible)
	rig.child_entered_tree.connect(func(_n): clicks += 1)   # sounds of the rifle itself, like the click, are added to it
	var bolt = rig.skeleton.get_node("References/Bolt"); var closed: Vector3 = bolt.position
	far = bolt.config.pull_length; check("set up by itself", rig.skeleton.has_node("References/Round") and rig.skeleton.has_node("Hands") and bolt.has_node("First")); var told := []
	for n in ["shot", "case_thrown", "closed", "round_loaded"]: bolt.connect(n, func(): told.append(n))

	if OS.get_environment("PART") in ["rounds", "open", "inspect"]: await call({"open": "open_changes", "rounds": "rounds", "inspect": "inspects"}[OS.get_environment("PART")], bolt, closed, full); print("CHECK RESULT ", "PASS" if bad == 0 else "FAIL %d" % bad); quit(bad); return
	clicks = 0; await tap("fire"); check("no click with the shot", clicks == 0, clicks); is_state("a shot empties the chamber, no round lost", full, false); check("case stays in", slot.casing and get_meta("cases", 0) == 0)
	await seconds(.3); clicks = 0; await tap("fire"); check("one click on an empty chamber", clicks == 1, clicks); g.weaponPosition = 1; clicks = 0; await tap("fire"); check("no click while lowered", clicks == 0 and slot.amount == full, clicks); g.weaponPosition = 2; is_state("no second shot without the bolt", full, false)
	Input.action_press("aim"); await steps(5); check("aims", g.isAiming and (OS.get_environment("IXP") == "" or "overhaulSettings" in rig.get_node("Handling"))); var aimed := true; var camera = script("extends 'res://Scripts/Camera.gd'\nfunc _ready(): pass\nfunc _physics_process(_d): pass\n").new(); camera.camera = Camera3D.new(); g.aimFOV = 20.0; g.baseFOV = 70.0; camera.camera.fov = 20.0
	ui.mags = [slot_mag(3)]; Input.action_press("reload"); await steps(2); Input.action_release("reload"); var back := 0.0; var lift := 0.0; var early := false; var during := 0
	for i in int(1.0 * Engine.physics_ticks_per_second):
		await physics_frame; g.aimFOV = 20.0; camera.FOV(1.0 / 120.0); aimed = aimed and g.isAiming and absf(camera.camera.fov - 20.0) < 1.0; back = maxf(back, closed.z - bolt.position.z); lift = maxf(lift, absf(bolt.get_node("Handle").rotation_degrees.z)); early = early or (slot.chamber and bolt.stroke >= 0.0 and bolt.stroke < bolt.base.times.lower[0])
		if i == 60: Input.action_press("fire"); 
		if i == 64: Input.action_release("fire")
	Input.action_release("aim"); camera.camera.free(); camera.free(); check("stays aimed and zoomed in while the bolt is worked", aimed)
	check("bolt moves all the way", back > far * .95 and lift > bolt.config.lift_angle * .92, [snappedf(back, .001), snappedf(lift, 1)]); check("not loaded before it closes", not early); check("one case out", get_meta("cases", 0) == 1 and not slot.casing)
	var took: float = 1.0 + await settle(); await steps(2); check("handled as before after the stroke", rig.get_node("Handling").is_physics_processing() and g.weaponAction == "Semi"); is_state("bolt loads one round", full - 1, true); check("magazine not changed by the same key", ui.mags.size() == 1 and ui.mags[0].amount == 3); check("bolt closed again", bolt.position.is_equal_approx(closed)); check("stroke time", took < 2.0, snappedf(took, .01))
	check("signals", told == ["shot", "case_thrown", "closed"], told)
	ui.mags = []; await tap("reload"); await seconds(.3); is_state("R with nothing to load does nothing", full - 1, true)
	# Ammo check: the sound fits the animation, and on the M28 and Mosin the bolt opens a little and closes again
	var looks: Animation = rig.animations.get_animation(rig.animator.tree_root.get_node("Ammo_Check").animation); var heard: float = gun.ammoCheck.audioClips[0].get_length(); check("ammo check sound fits the animation", heard <= looks.length and heard > looks.length - .6, [snappedf(heard, .01), snappedf(looks.length, .01)])
	back = 0.0; lift = 0.0; var firm := 0.0; await tap("ammo_check")
	for i in int((looks.length + .3) * Engine.physics_ticks_per_second): await physics_frame; back = maxf(back, closed.z - bolt.position.z); lift = maxf(lift, absf(bolt.get_node("Handle").rotation_degrees.z)); firm = maxf(firm, bolt.held())
	await settle(); check("bolt in the ammo check", (back > far * .3 and back < far * .7 and lift > bolt.config.lift_angle * .95 and firm > .99) if bolt.base.native else (back == 0.0 and lift == 0.0 and firm == 0.0), [snappedf(back, .001), snappedf(lift, 1), firm]); check("bolt closed after the ammo check", bolt.position.is_equal_approx(closed) and is_zero_approx(bolt.get_node("Handle").rotation_degrees.z)); is_state("ammo check changes nothing", full - 1, true)
	# Swap to a magazine with one round less: the same change in numbers as a shot
	ui.mags = [slot_mag(full - 2)]; await tap("reload"); took = await settle(); is_state("changing to a fuller-looking magazine is no shot", full - 2, true); check("magazine change time", took > 3.5 and took < 4.6, snappedf(took, .01)); check("old magazine kept its rounds", ui.mags[0].amount == full - 1)
	# Empty it
	ui.mags = []; var shots := 0
	while slot.chamber and shots < 20:
		await seconds(.15); await tap("fire"); shots += 1; await steps(4)
		if slot.amount > 0: await tap("reload"); await settle()
	check("every round fires once", shots == full - 1, shots); is_state("empty", 0, false); check("cases out", get_meta("cases", 0) == shots, get_meta("cases", 0))
	await tap("reload"); await seconds(.3); is_state("empty with no magazine", 0, false)
	var before: int = get_meta("cases", 0); ui.mags = [slot_mag(full)]; back = 0.0; Input.action_press("reload"); Input.action_press("aim"); await steps(2); Input.action_release("reload"); var held_off := true
	for i in int(5.3 * Engine.physics_ticks_per_second): await physics_frame; back = maxf(back, closed.z - bolt.position.z); held_off = held_off and (i < 4 or (g.isReloading and not g.isAiming))
	Input.action_release("aim"); await settle(); check("the view zooms out for the whole change", held_off); is_state("empty reload", full - 1, true); check("empty reload works the bolt", back > far * .95 and get_meta("cases", 0) == before + 1)
	await seconds(.2); await tap("fire"); is_state("fires after an empty reload", full - 1, false)
	# A new magazine from the inventory while the chamber is empty (the game loads the round, then calls Magazine)
	# The menu is open for this, which stops the game's own step. A leftover isReloading would keep the menu from closing.
	slot.amount = full - 1; slot.chamber = true; back = 0.0; g.freeze = true; rig.Magazine(true, true)
	for i in int(5.3 * Engine.physics_ticks_per_second): await physics_frame; back = maxf(back, closed.z - bolt.position.z)
	check("magazine from the inventory ends with the bolt", back > far * .95); await seconds(.9); check("menu can be closed after a magazine is put in", not g.isReloading and anim() == &"Idle", [g.isReloading, anim(), bolt.stroke]); g.freeze = false; await settle()
	# Out and in again
	g.freeze = true; rig.Magazine(false, true); await seconds(1.0); check("menu can be closed while the magazine is taken out", not g.isReloading and anim() == &"Magazine_Detach", anim()); g.freeze = false; await steps(3); check("closing it early counts as a reload again", g.isReloading); g.freeze = true; await steps(3); check("and the menu can be opened and closed again", not g.isReloading); await seconds(2.2); check("menu can be closed after a magazine is taken out", not g.isReloading and anim() == &"Idle"); g.freeze = false; await seconds(.2); check("magazine out", not rig.magazine.visible and slot.amount == 0 and slot.chamber); await tap("fire"); is_state("the round in the chamber still fires", 0, false)
	ui.mags = [slot_mag(full)]; await tap("reload"); await seconds(.2); check("attach plays", rig.animator.get("parameters/playback").get_current_node() == &"Magazine_Attach_Empty"); await seconds(4.2); await settle(); is_state("magazine in, bolt worked", full - 1, true); check("magazine shown", rig.magazine.visible)
	# Jam: the key clears it and leaves the bolt alone
	ui.mags = []; slot.state = "Jammed"; clicks = 0; await tap("fire"); check("no click of ours when jammed", clicks == (1 if rig.has_method("PlayTriggerClick") else 0), clicks); is_state("no shot when jammed", full - 1, true); await tap("reload"); await steps(10); check("jam is cleared by the game", bolt.stroke < 0.0); await seconds(2.2); check("jam cleared", slot.state == ""); is_state("jam loses nothing", full - 1, true); await tap("fire")
	# Put away in the middle of a stroke
	await tap("reload"); await seconds(.3); rig.free(); g.isReloading = false; rig = load(scene).instantiate(); man.add_child(rig); await steps(5); rig.Magazine(true, false); g.weaponPosition = 2; await steps(10)
	is_state("put away half way: still to be worked", full - 1, false); await tap("reload"); await settle(); is_state("and works when drawn again", full - 2, true)
	print("CHECK RESULT ", "PASS" if bad == 0 else "FAIL %d" % bad); quit(bad)
func press(action: String) -> void:   # the left mouse button is both keys at once, as in the game
	for a in [action] + (["fire"] if action == "insert" else []): Input.action_press(a)
	await steps(2)
	for a in [action] + (["fire"] if action == "insert" else []): Input.action_release(a)
	await steps(2)
func anim() -> StringName: return rig.animator.get("parameters/playback").get_current_node()
func rounds(bolt, closed: Vector3, full: int) -> void:
	# Without a magazine: one round, straight into the chamber
	rig.Magazine(false, false); slot.nested.clear(); slot.amount = 0; slot.chamber = false; slot.casing = true; ui.loose = 3; set_meta("cases", 0)
	await press("prepare"); await seconds(1.5); check("bolt opens", anim() == &"Insert_Idle" and closed.z - bolt.position.z > far * .95 and g.isInserting, anim()); check("old case out", get_meta("cases", 0) == 1 and not slot.casing)
	await seconds(1.5); check("and stays back", anim() == &"Insert_Idle" and closed.z - bolt.position.z > far * .95); await press("reload"); await seconds(.2); check("reload key does nothing meanwhile", anim() == &"Insert_Idle")
	await press("insert"); await steps(4); check("round in the hand", anim() == &"Insert" and rig.skeleton.get_node("References/Round").visible); await seconds(1.0); is_state("one round goes in", 0, true); check("taken from the inventory", ui.loose == 2); check("round no longer in the hand", not rig.skeleton.get_node("References/Round").visible)
	await press("insert"); await seconds(.3); is_state("no room for a second, and no shot with the bolt open", 0, true); check("nothing taken", ui.loose == 2 and anim() == &"Insert_Idle")
	await press("prepare"); await seconds(2.0); check("bolt closes", anim() == &"Idle" and bolt.position.is_equal_approx(closed) and not g.isInserting and not g.isReloading, anim()); is_state("round still there", 0, true)
	await tap("fire"); is_state("and fires", 0, false); await seconds(.2)
	# With a magazine: fill it up
	rig.Magazine(true, false); slot.nested.append(mag); slot.amount = full - 3; ui.loose = 9; await steps(5)
	await press("prepare"); await seconds(1.5)
	for i in 5: await press("insert"); await seconds(1.0)
	is_state("magazine filled, then the chamber, not more", full, true); check("only as many as fit", ui.loose == 5, ui.loose); await press("prepare"); await seconds(2.0); is_state("nothing changes on closing", full, true)
	# The case from the first test in the game: full, one shot, then the loading key
	await tap("fire"); await seconds(.2); await press("prepare"); await seconds(1.5); check("opens with a full magazine", anim() == &"Insert_Idle"); await press("insert"); await seconds(1.0); is_state("round goes into the chamber", full, true); await press("prepare"); await seconds(2.0)
	await tap("fire"); await seconds(.2); await press("prepare"); await seconds(1.5); await press("prepare"); await seconds(2.0); is_state("open and close alone loads from the magazine", full - 1, true)
	await press("prepare"); await seconds(1.5); check("a loaded rifle can be topped up", anim() == &"Insert_Idle"); await press("insert"); await seconds(1.0); await press("prepare"); await seconds(2.0); is_state("full and one in the chamber", full, true)
	await press("prepare"); await seconds(1.5); check("opens even when all is full, like the M28", anim() == &"Insert_Idle"); var had: int = ui.loose; await press("insert"); await seconds(.3); check("but takes nothing", ui.loose == had and slot.amount == full and slot.chamber); await press("prepare"); await seconds(2.0); is_state("still full", full, true)
	await tap("fire"); slot.amount = 1; ui.loose = 0; await seconds(.2); await press("prepare"); await seconds(1.5); await press("insert"); await seconds(.3); is_state("no loose ammo", 1, false); check("bolt still open", anim() == &"Insert_Idle"); await press("prepare"); await seconds(2.0); is_state("closing loads from the magazine", 0, true)
	slot.amount = 0; slot.state = "Jammed"; await press("prepare"); await seconds(.3); check("not while jammed", anim() == &"Idle" and not g.isInserting); slot.state = ""
	await sight(full)
	# The rest still works afterwards
	await tap("fire"); ui.mags = [slot_mag(full)]; await tap("reload"); await seconds(5.6); await settle(); is_state("empty reload afterwards", full - 1, true); await tap("fire"); await seconds(.2); await tap("reload"); await settle(); is_state("bolt afterwards", full - 2, true)
	# Two rifles in a row use the same prepared animations
	rig.free(); g.isReloading = false; rig = load(OS.get_environment("RIG")).instantiate(); man.add_child(rig); await steps(5); rig.Magazine(true, false); g.weaponPosition = 2; slot.amount = 2; ui.loose = 1; await steps(10); await press("prepare"); await seconds(1.5); check("works on the next rifle", anim() == &"Insert_Idle"); await press("insert"); await seconds(1.0); check("round taken", slot.amount == 3 and ui.loose == 0)
# The reload key while the bolt is open: the magazine is changed, the bolt stays back, and closing it loads the first round
func open_change(bolt, closed: Vector3, name: StringName) -> Dictionary:
	var seen := {"played": false, "back": true, "busy": true, "round": false, "low": 0.0, "time": 0.0}; var body: int = rig.skeleton.find_bone(load("res://BoltAction/Base.gd").body(bolt.base))
	var mag_bone: int = rig.skeleton.find_bone(load("res://BoltAction/Base.gd").magazine_bone(bolt.base)); var there := func() -> Vector3: return (rig.skeleton.get_bone_global_pose(body).affine_inverse() * rig.skeleton.get_bone_global_pose(mag_bone)).origin
	var home: Vector3 = there.call(); await press("reload"); await steps(4)
	while anim() == name and seen.time < 8.0:
		seen.played = true; seen.time += 1.0 / Engine.physics_ticks_per_second; seen.back = seen.back and closed.z - bolt.position.z > far * .95; seen.busy = seen.busy and g.isReloading and g.isInserting; seen.round = seen.round or rig.skeleton.get_node("References/Round").visible; seen.low = maxf(seen.low, there.call().distance_to(home)); await physics_frame
	await steps(2); seen.home = there.call().distance_to(home); return seen
func open_changes(bolt, closed: Vector3, full: int) -> void:
	set_meta("cases", 0); slot.state = ""; slot.amount = 0; slot.chamber = false; slot.casing = true; ui.loose = 0; ui.mags = []; await seconds(.3); await press("prepare"); await seconds(1.5); check("open for a magazine change", anim() == &"Insert_Idle" and get_meta("cases", 0) == 1)
	await press("reload"); await seconds(.3); check("no magazine, nothing happens", anim() == &"Insert_Idle"); is_state("  and nothing is lost", 0, false)
	ui.mags = [slot_mag(full)]; var seen: Dictionary = await open_change(bolt, closed, &"Insert_Reload"); check("R changes the magazine with the bolt back", seen.played and seen.back and seen.busy and not seen.round, seen); check("  the magazine comes out and goes back in", seen.low > .1 and seen.home < .002, [snappedf(seen.low, .001), snappedf(seen.home, .0001)]); check("  takes as long as the game's", seen.time > 3.0 and seen.time < 4.6, snappedf(seen.time, .01))
	is_state("  the chamber stays empty until the bolt closes", full, false); check("  bolt still open", anim() == &"Insert_Idle" and g.isInserting and not g.isReloading and closed.z - bolt.position.z > far * .95); check("  the empty one is in the pocket", ui.mags.size() == 1 and ui.mags[0].amount == 0)
	await press("prepare"); await seconds(2.0); is_state("  closing loads the first round", full - 1, true); check("  closed, nothing left on", bolt.position.is_equal_approx(closed) and anim() == &"Idle" and not g.isInserting and not g.isReloading and get_meta("cases", 0) == 1); await tap("fire"); is_state("  and it fires", full - 1, false)
	# A round in the chamber stays there, and the old magazine keeps its rounds. A single round can follow.
	slot.amount = full - 1; slot.chamber = true; slot.casing = false; ui.mags = [slot_mag(full - 2)]; ui.loose = 1; await seconds(.3); await press("prepare"); await seconds(1.5); await open_change(bolt, closed, &"Insert_Reload"); is_state("with a round in the chamber", full - 2, true); check("  no round lost or made", ui.mags[0].amount == full - 1)
	await press("insert"); await seconds(1.0); is_state("  single rounds still go in afterwards", full - 1, true); await press("reload"); await seconds(.1); Input.action_press("prepare"); await steps(2); Input.action_release("prepare"); await seconds(.3); check("  the bolt cannot be closed during the change", anim() == &"Insert_Reload"); await seconds(5.0); check("  and stays open after it", anim() == &"Insert_Idle"); await press("prepare"); await seconds(2.0)
	# Without a magazine
	rig.Magazine(false, false); slot.nested.erase(mag); slot.amount = 0; slot.chamber = false; ui.mags = [slot_mag(full)]; await press("prepare"); await seconds(1.5); seen = await open_change(bolt, closed, &"Insert_Attach"); check("R puts a magazine in with the bolt back", seen.played and seen.back and seen.busy and rig.magazine.visible and seen.low > .1, seen); is_state("  chamber still empty", full, false); check("  taken from the inventory", ui.mags.is_empty())
	await press("prepare"); await seconds(2.0); is_state("  closing loads the first round", full - 1, true)
	# One round put in by hand first, then the magazine: one more than the magazine holds
	rig.Magazine(false, false); slot.amount = 0; slot.chamber = false; ui.loose = 1; ui.mags = [slot_mag(full)]; await press("prepare"); await seconds(1.5); await press("insert"); await seconds(1.0); await open_change(bolt, closed, &"Insert_Attach"); await press("prepare"); await seconds(2.0); is_state("a round by hand, then a full magazine", full, true)
	if slot.nested.count(mag) == 0: slot.nested.append(mag)
# Inspecting while the bolt is open. The keys are sent as events, so that the game's own _input gets them as well.
func key(action: String) -> void:
	for down in [true, false]: var e := InputEventAction.new(); e.action = action; e.pressed = down; Input.parse_input_event(e); await steps(2)
func inspects(bolt, closed: Vector3, full: int) -> void:
	var sk: Skeleton3D = rig.skeleton; var B = load("res://BoltAction/Base.gd"); var body: int = sk.find_bone(B.body(bolt.base)); var mag_bone: int = sk.find_bone(B.magazine_bone(bolt.base)); var names := ["Arm_Upper_R", "Wrist_R", "Arm_Upper_L", "Wrist_L"]
	var pose := func() -> Array: return [sk.get_bone_global_pose(body)] + names.map(func(n): return sk.get_bone_global_pose(sk.find_bone(n)))
	var turned := func() -> float: return rad_to_deg(sk.get_bone_global_pose(body).basis.get_rotation_quaternion().angle_to(sk.get_bone_global_rest(body).basis.get_rotation_quaternion()))
	var native: int = sk.find_bone(bolt.base.prefix + "_Bolt_Main"); var mag_at := func() -> Vector3: return (sk.get_bone_global_pose(body).affine_inverse() * sk.get_bone_global_pose(mag_bone)).origin
	set_meta("cases", 0); slot.state = ""; slot.amount = 2; slot.chamber = false; slot.casing = true; ui.loose = 1; ui.mags = [slot_mag(full)]; await seconds(.3)
	# The same with the bolt closed is the game's own, to compare with
	var plain := [0.0]; var mag_plain: Vector3 = mag_at.call(); var look := func() -> void: plain[0] = maxf(plain[0], mag_at.call().distance_to(mag_plain))
	physics_frame.connect(look)
	await key("inspect"); await seconds(2.0); check("closed: inspects as always", anim() == &"Inspect_Front" and g.isInspecting and closed.is_equal_approx(bolt.position), anim()); var front: Array = pose.call(); await key("weapon_high"); await seconds(1.5); check("closed: the other side", anim() == &"Inspect_Back", anim()); var behind: Array = pose.call(); await key("inspect"); await seconds(2.0); check("closed: and back", anim() == &"Idle" and not g.isInspecting, anim()); for i in 3: await key("inspect"); await seconds(.3)
	await seconds(1.7); await key("inspect"); await seconds(2.0); physics_frame.disconnect(look)   # quick presses let the magazine swing a little, also in the game's own
	await press("prepare"); await seconds(1.6); check("bolt open", anim() == &"Insert_Idle" and g.isInserting); var home: Array = pose.call(); var mag_home: Vector3 = mag_at.call(); var own_bolt := sk.get_bone_pose_position(native) if native >= 0 else Vector3.ZERO
	var seen := {"back": true, "bolt": true, "mag": 0.0, "jump": 0.0, "busy": true, "names": []}; var last := [pose.call()]
	var watch := func() -> void:
		if not seen.names.has(anim()): seen.names.append(anim())
		seen.back = seen.back and closed.z - bolt.position.z > far * .95 and absf(bolt.get_node("Handle").rotation_degrees.z) > bolt.config.lift_angle * .95; seen.busy = seen.busy and g.isInserting and not g.isReloading; seen.mag = maxf(seen.mag, mag_at.call().distance_to(mag_home))
		if native >= 0: seen.bolt = seen.bolt and sk.get_bone_pose_position(native).distance_to(own_bolt) < .001
		var now: Array = pose.call(); for i in now.size(): seen.jump = maxf(seen.jump, now[i].origin.distance_to(last[0][i].origin))
		last[0] = now
	physics_frame.connect(watch); var near := func(a: Array, b: Array) -> float: return range(a.size()).map(func(i): return a[i].origin.distance_to(b[i].origin) + a[i].basis.get_rotation_quaternion().angle_to(b[i].basis.get_rotation_quaternion()) * .1).max()
	await key("inspect"); check("open: the key starts it", g.isInspecting and g.inspectPosition == 1); await seconds(2.0); check("  front, in the game's own pose", anim() == &"Open_Inspect_Front" and near.call(pose.call(), front) < .003, [anim(), snappedf(near.call(pose.call(), front), .0001)]); check("  the rifle is turned", turned.call() > 30.0, snappedf(turned.call(), 1))
	await key("weapon_high"); await seconds(1.5); check("  back, in the game's own pose", anim() == &"Open_Inspect_Back" and g.inspectPosition == 2 and near.call(pose.call(), behind) < .003, [anim(), snappedf(near.call(pose.call(), behind), .0001)])
	await key("weapon_low"); await seconds(1.5); check("  and front again", anim() == &"Open_Inspect_Back_Return" and near.call(pose.call(), front) < .003, anim())
	await press("prepare"); await press("insert"); await press("reload"); await tap("fire"); await seconds(.3); check("  the other keys do nothing meanwhile", g.isInspecting and g.isInserting and String(anim()).begins_with("Open_") and ui.loose == 1 and ui.mags.size() == 1); is_state("  nothing loaded or fired", 2, false)
	await key("inspect"); await seconds(2.0); check("  the key ends it", anim() == &"Insert_Idle" and not g.isInspecting and g.isInserting, anim()); check("  hands and rifle where they were", near.call(pose.call(), home) < .001, near.call(pose.call(), home))
	await key("inspect"); await seconds(1.6); await key("weapon_high"); await seconds(1.2); await key("inspect"); await seconds(2.0); check("  ends from the back as well", anim() == &"Insert_Idle" and not g.isInspecting and g.inspectPosition == 1, [anim(), g.inspectPosition]); check("  hands and rifle where they were", near.call(pose.call(), home) < .001)
	await key("inspect"); await seconds(.3); await key("inspect"); await seconds(.3); await key("inspect"); await seconds(2.0); check("  pressed three times quickly", g.isInspecting and anim() == &"Open_Inspect_Front", anim()); await key("inspect"); await seconds(2.0)
	physics_frame.disconnect(watch); check("  the bolt stays back all the time", seen.back and seen.bolt and seen.busy, seen.names); check("  the magazine is as steady as in the game's own", seen.mag < plain[0] + .005, [snappedf(seen.mag, .0001), snappedf(plain[0], .0001)]); check("  no jumps", seen.jump < .06, snappedf(seen.jump, .001)); check("  one case, once", get_meta("cases", 0) == 1, get_meta("cases", 0))
	# Two keys right after each other: whichever comes first counts, and nothing gets stuck
	Input.action_press("insert"); await steps(1); Input.action_release("insert"); await key("inspect"); await seconds(2.5); check("a round and then inspect: nothing stuck", (anim() == &"Insert_Idle") != g.isInspecting and slot.amount == 3 and ui.loose == 0, [anim(), g.isInspecting]); if g.isInspecting: await key("inspect"); await seconds(2.0)
	await press("reload"); await key("inspect"); check("not during a magazine change", not g.isInspecting and anim() == &"Insert_Reload", anim()); await seconds(5.0)
	await press("prepare"); await key("inspect"); check("not while the bolt closes", not g.isInspecting, anim()); await seconds(2.2); check("closed, nothing left on", anim() == &"Idle" and bolt.position.is_equal_approx(closed) and not g.isInserting and not g.isInspecting and not g.isReloading, anim()); is_state("  loaded", full - 1, true)
	await seconds(1.0); check("  and stays at rest", anim() == &"Idle"); await tap("fire"); is_state("  fires", full - 1, false); await seconds(.5); await key("inspect"); await seconds(2.0); check("the game's own inspecting still works", anim() == &"Inspect_Front" and closed.is_equal_approx(bolt.position), anim()); await key("inspect"); await seconds(2.0); check("  and ends", anim() == &"Idle" and not g.isInspecting, anim())
# Aiming through a sight while the bolt is open: the sight stays in front of the eye
class Eye extends Node:      # looks at the end of each frame, when everything has moved: that is what the player sees
	var look: Callable; var worst := 0.0
	func _init() -> void: process_priority = 1000
	func _process(_delta: float) -> void: worst = maxf(worst, look.call())
func sight(full: int) -> void:
	var optics: Array = rig.attachments.get_children().filter(func(a): return "attachmentData" in a and a.attachmentData != null and a.attachmentData.subtype == "Optic")
	if optics.is_empty(): print("CHECK skipped: no sight on this rifle"); return
	var body: int = rig.skeleton.find_bone(load("res://BoltAction/Base.gd").body(rig.skeleton.get_node("References/Bolt").base)); var sk: Skeleton3D = rig.skeleton; var at: Vector3 = optics[0].position
	var place := func() -> Vector3: return sk.transform * (sk.get_bone_global_pose(body) * (sk.get_bone_global_rest(body).affine_inverse() * at))
	slot.amount = full - 2; slot.chamber = true; ui.loose = 5; g.isInserting = false; await seconds(1.0); var home: Transform3D = sk.transform; var still: Vector3 = place.call()
	await press("prepare"); await seconds(1.5); var off: float = place.call().distance_to(still); check("loading moves the rifle from the hip", off > .005 and sk.transform.is_equal_approx(home), snappedf(off, .0001)); await press("prepare"); await seconds(2.0)
	var eye := Eye.new(); eye.look = func() -> float: return place.call().distance_to(still)
	root.add_child(eye); print("CHECK info the animations run in the ", ["physics step", "frame", "script"][rig.animator.callback_mode_process])
	rig.activeOptic = optics[0]; Input.action_press("aim"); await seconds(.5); check("aimed", g.isAiming); await press("prepare"); await seconds(1.5); print("CHECK info aimed while loading: ", g.isAiming)
	if g.isAiming:
		eye.worst = 0.0; await press("insert")
		for i in 80: await process_frame
		check("the sight stays in front of the eye", eye.worst < .002, snappedf(eye.worst, .0001)); Input.action_release("aim"); await seconds(.6); check("and moves again when not aiming", sk.transform.is_equal_approx(home)); Input.action_press("aim"); await seconds(.6)
	await press("prepare"); await seconds(2.5); check("at rest in the same place", sk.transform.is_equal_approx(home) and place.call().distance_to(still) < .001 and anim() == &"Idle", place.call().distance_to(still))
	if g.isAiming:
		slot.amount = 2; slot.chamber = false; var played := false; eye.worst = 0.0; Input.action_press("reload"); await steps(2); Input.action_release("reload")
		for i in 150: await process_frame; played = played or anim() == &"Charge"
		await settle(); await seconds(.5); check("it stays there while the bolt is worked", played and eye.worst < .002 and slot.chamber and slot.amount == 1, snappedf(eye.worst, .0001)); check("  and rests where it was", sk.transform.is_equal_approx(home) and place.call().distance_to(still) < .001)
	eye.free(); Input.action_release("aim"); rig.activeOptic = null; await seconds(.5)
	slot.amount = 0; slot.chamber = true; slot.casing = false; ui.loose = 0
func slot_mag(n: int): var s = load("res://Scripts/SlotData.gd").new(); s.itemData = mag; s.amount = n; return s
