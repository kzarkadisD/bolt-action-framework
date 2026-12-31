extends SceneTree
# Checks the framework's messages for rifles that are set up wrong, two rifles at once, and the example's registration.
# FRAMEWORK, EXAMPLE, EXAMPLE_M28: the packed .zip files. OTHER: a second mod on the framework, with its rig in OTHER_RIG. MLC: a copy of the loader's modloader.gd.
const E := "res://BoltExample/Bolt_Example"
var bad := 0
func check(name: String, ok: bool, extra = "") -> void:
	print("CHECK ", "ok   " if ok else "FAIL ", name, " ", extra)
	if not ok: bad += 1
func says(name: String, change: Callable, words: String) -> void:
	var rig = load(E + "_Rig.tscn").instantiate(); var bolt = rig.skeleton.get_node("References/Bolt"); rig.data = rig.data.duplicate(); change.call(rig, bolt)
	var told: PackedStringArray = bolt.problems(rig); check("says: " + name, told.size() == 1 and told[0].contains(words), told); rig.free()
func _initialize() -> void: run()
func run() -> void:
	for z in ["FRAMEWORK", "EXAMPLE_M28", "EXAMPLE", "OTHER"]: if OS.get_environment(z) != "": check(z + " mounts", ProjectSettings.load_resource_pack(OS.get_environment(z)))
	for f in ["Base", "BoltConfig", "BoltRifle", "First", "Hands", "Main", "ReloadKey", "Stroke"]: check(f + ".gd compiles", (load("res://BoltAction/%s.gd" % f) as GDScript).can_instantiate())
	var St = load("res://BoltAction/Stroke.gd"); var fine = load(E + "_Rig.tscn").instantiate(); check("the example is set up right", fine.skeleton.get_node("References/Bolt").problems(fine).is_empty(), fine.skeleton.get_node("References/Bolt").problems(fine)); fine.free()
	says("no settings", func(_r, b): b.config = null, "BoltConfig")
	says("wrong kind of settings", func(_r, b): b.config = Resource.new(), "BoltConfig")
	says("no handle", func(_r, b): b.get_node("Handle").name = "Lever", "Handle")
	says("wrong action", func(r, _b): r.data.weaponAction = "Manual", "weaponAction")
	says("casing", func(r, _b): r.data.casing = 2, "casing")
	says("slide lock", func(r, _b): r.data.slideLock = false, "slideLock")
	says("magazine size", func(r, _b): r.data.magazineSize = 0, "magazineSize")
	says("ammo", func(r, _b): r.data.ammo = null, "ammo")
	says("a sound", func(r, _b): r.data.insert = null, "insert is missing")
	says("wrong place", func(r, b): b.reparent(r.skeleton.get_node("Attachments"), false), "References")
	var ak = load("res://Items/Weapons/AKM/AKM_Rig.tscn").instantiate(); var bolt = load("res://BoltAction/BoltRifle.gd").new(); bolt.config = load(E + "_Bolt.tres"); ak.skeleton.get_node("References").add_child(bolt)
	check("says: other base rifle", ", ".join(bolt.problems(ak)).contains("not built on")); ak.free()
	# The M28 and Mosin
	for n in ["M28", "Mosin"]:
		var scene = load("res://BoltExampleM28/Bolt_Example_%s_Rig.tscn" % n); var r = scene.instantiate(); var b = r.skeleton.get_node("References/Bolt"); check(n + " is set up right", b.problems(r).is_empty(), b.problems(r))
		r.skeleton.get_node("References/Magazine").free(); check("says: %s without a magazine" % n, b.problems(r).size() == 1 and b.problems(r)[0].contains("Magazine"), b.problems(r)); r.free(); check(n + " prepares", St.warm_up(scene))
		var gun = load("res://BoltExampleM28/Bolt_Example_%s.tres" % n); var vsd = load("res://Items/Weapons/SVD/SVD_Magazine.tres"); check(n + " takes the VSD's magazine", vsd in gun.compatible and gun.ammo in vsd.compatible and gun.magazineSize == vsd.maxAmount)
		var ground = load("res://BoltExampleM28/Bolt_Example_%s.tscn" % n).instantiate(); check(n + " on the ground", ground.slotData.itemData == gun and ground.has_node("Attachments/SVD_Magazine") and gun.icon != null and gun.tetris != null); ground.free()
	for w in ["M28/M28", "M28/M28_MOD", "Mosin/Mosin"]:
		var own = load("res://Items/Weapons/%s_Rig.tscn" % w).instantiate(); check("the game's %s is left alone" % w, not own.animations.has_animation("Bolt_Charge") and not own.animator.tree_root.has_node("Charge") and own.data.weaponAction == "Manual" and own.skeleton.find_bone("BoltAction_Magazine") < 0 and own.animator.tree_root.get_node("Insert").animation.ends_with("_Insert") and not String(own.animator.tree_root.get_node("Insert").animation).begins_with("Bolt")); own.free()
	check("a rig without a bolt is refused", not St.warm_up(load("res://Items/Weapons/SVD/SVD_Rig.tscn")))
	# Two rifles with different settings
	check("example prepares", St.warm_up(load(E + "_Rig.tscn")))
	if OS.get_environment("OTHER_RIG") != "":
		check("second rifle prepares", St.warm_up(load(OS.get_environment("OTHER_RIG")))); check("each has its own animations", St._made.size() == 4)
		var at := []
		for c in St._made: at.append(St.round_at(c, 0.4).origin); check("  round goes to its own opening", at[-1].distance_to(c.opening) < 0.03, [at[-1], c.opening])
	var plain = load("res://Items/Weapons/SVD/SVD_Rig.tscn").instantiate(); check("the VSD is left alone", not plain.animations.has_animation("Bolt_Insert") and not plain.animator.tree_root.has_node("Insert") and plain.data.weaponAction == "Semi" and plain.data.casing == 2); plain.free()
	# The example through the real loader. The game's scene list does not exist here, so that one step is a type check.
	var s := GDScript.new(); s.source_code = "extends \"%s\"\nfunc _register_scene(_id: String, data: Variant) -> bool:\n\treturn data is PackedScene\n" % OS.get_environment("MLC"); s.reload(); var lib = s.new(); await process_frame
	var cfg := ConfigFile.new(); cfg.parse(FileAccess.get_file_as_string("res://mod.txt")); check("the example asks for the framework", lib._parse_dependency_list(cfg, "required") == ["bolt-action-framework"], lib._parse_dependency_list(cfg, "required"))
	var main = load("res://BoltExample/Main.gd").new(); main._lib = lib; var master = load("res://Loot/LT_Master.tres"); var gun = load(E + ".tres")
	main._register(); check("refuses without the framework", not master.items.has(gun)); lib._loaded_mod_ids["bolt-action-framework"] = {"version": "0.9.0"}; main._register(); check("refuses an older framework", not master.items.has(gun))
	lib._loaded_mod_ids["bolt-action-framework"] = {"version": load("res://BoltAction/Main.gd").VERSION}; main._register(); check("registers with it", master.items.count(gun) == 1 and lib.has("items", "Bolt_Example", false))
	print("CHECK RESULT ", "PASS" if bad == 0 else "FAIL %d" % bad); quit(bad)
