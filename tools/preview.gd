extends SceneTree
# Draws moments of the bolt stroke, the reloads and single rounds of a rifle made with the framework, without starting the game.
# Animations: SVD_Charge (the stroke), SVD_Reload_Empty, SVD_Magazine_Attach_Empty, Bolt_Insert_Start, Bolt_Insert, Bolt_Insert_End.
# FRAMEWORK, MOD_ZIP: the packed framework and mod, as .zip files. RIG: the rifle's _Rig.tscn. OUTD: where the pictures go. SHOTS: name,animation,time,view[,a sight to show];...
const VIEWS := {"R": [Vector3(-.62, .16, -.06), Vector3(0, -.02, .0), 48.0], "FP": [Vector3(-.05, .11, -.2), Vector3(-.03, -.02, .4), 65.0], "BACK": [Vector3(-.4, .25, -.42), Vector3(-.02, -.01, .02), 40.0],
	"L": [Vector3(.62, -.05, .3), Vector3(0, -.08, .1), 50.0], "BELOW": [Vector3(.35, -.45, .32), Vector3(0, -.08, .11), 48.0]}
func strip(n: Node) -> void:
	n.set_script(null)
	for c in n.get_children(): strip(c)
func _initialize() -> void: run()
func run() -> void:
	for z in ["FRAMEWORK", "MOD_ZIP"]: if OS.get_environment(z) != "": ProjectSettings.load_resource_pack(OS.get_environment(z))
	var St = load("res://BoltAction/Stroke.gd")
	var vp := SubViewport.new(); vp.size = Vector2i(900, 600); vp.own_world_3d = true; vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.55, .6, .65); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color.WHITE; e.ambient_light_energy = .8; we.environment = e; vp.add_child(we)
	var sun := DirectionalLight3D.new(); vp.add_child(sun); sun.rotation_degrees = Vector3(-45, 150, 0)
	var rig = load(OS.get_environment("RIG")).instantiate(); var sk: Skeleton3D = rig.skeleton; var at = rig.attachments; var ap: AnimationPlayer = rig.animations; var tree = rig.animator; rig.animator.active = false; var C = sk.get_node("References/Bolt").config; strip(rig); vp.add_child(rig)
	var fake = load("res://BoltAction/BoltRifle.gd").new(); fake.config = C; fake.rest = sk.get_node("References/Bolt").position   # only holds the numbers for the hands
	var hand := SkeletonModifier3D.new(); hand.set_script(load("res://BoltAction/Hands.gd")); hand.bolt = fake; sk.add_child(hand)
	var rnd: Node3D = load("res://Items/Ammo/Cartridges/Cartridge_Rifle.tscn").instantiate(); sk.get_node("References").add_child(rnd)
	St.prepare(C, ap, tree, sk); ap.callback_mode_method = AnimationMixer.ANIMATION_CALLBACK_MODE_METHOD_DEFERRED
	for l in [&"SVD_Reload_Empty"]: print("length ", l, " ", ap.get_animation(l).length)
	var bolt: Node3D = sk.get_node("References/Bolt"); var rest := bolt.position; sk.get_node("Magazine").visible = true
	for c in sk.get_node("Ammo_Magazine/Bullets").get_children(): c.show()
	var cam := Camera3D.new(); cam.near = .01; vp.add_child(cam); cam.current = true
	for s in OS.get_environment("SHOTS").split(";", false):
		var a := s.split(","); var t := float(a[2]); var start: float = {"SVD_Charge": 0.0, "SVD_Reload_Empty": 4.15, "SVD_Magazine_Attach_Empty": 2.75}.get(a[1], 100.0)
		for m in ap.get_animation(a[1]).get_track_count(): if ap.get_animation(a[1]).track_get_type(m) == Animation.TYPE_METHOD: ap.get_animation(a[1]).track_set_enabled(m, false)
		fake.stroke = maxf(t - start, -1.0); fake.grip = 1.0; rnd.visible = a[1] == "Bolt_Insert" and t < St.PUSHED
		match a[1]:
			"Bolt_Insert_Start": fake.stroke = St.at(St.OPEN, t); fake.grip = 1.0 - smoothstep(St.LEAVE.x, St.LEAVE.x + .12, t)
			"Bolt_Insert_Idle", "Bolt_Insert": fake.stroke = St.HOLD; fake.grip = 0.0; rnd.transform = St.round_at(C, t).scaled_local(Vector3.ONE * C.round_size)
			"Bolt_Insert_End": fake.stroke = St.at(St.CLOSE, t); fake.grip = smoothstep(St.COME.y - .12, St.COME.y, t)
		if a.size() > 4: at.get_node(a[4]).show()
		bolt.position = rest - Vector3(0, 0, C.pull_length * St.pulled(fake.stroke)); bolt.get_node("Handle").rotation_degrees.z = -C.lift_angle * St.lifted(fake.stroke)
		ap.play(a[1]); ap.seek(t, true); ap.pause()
		for i in 2: await process_frame
		var g := sk.global_transform * sk.get_bone_global_pose(0) * sk.get_bone_global_rest(0).affine_inverse(); var v: Array = VIEWS[a[3]]; cam.fov = v[2]; cam.look_at_from_position(g * v[0], g * v[1], (g.basis.y if a[3] != "BELOW" else Vector3.UP))
		for i in 3: await process_frame
		vp.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("OUTD"), a[0]])
	print("PREVIEW DONE"); quit()
