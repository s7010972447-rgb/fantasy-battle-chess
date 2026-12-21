extends SceneTree
## v3.2.0 evidence screenshots: 8 arenas with sprite dragons (breathing),
## perched close views, edge attacks. Real render (Xvfb/OpenGL3).
## Excluded from APK export.
var inst
var out_dir := ""

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out_dir + name + ".png")
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height())

func _init() -> void:
	out_dir = ProjectSettings.globalize_path("res://") + \
		"../tools-dragon-generalize/evidence/shots/"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	inst._start_game("pass")
	await create_timer(0.8).timeout
	inst.hud.visible = false
	inst.menu_panel.visible = false
	inst.auto_orbit = false
	for aid in 8:
		inst.arena_id = aid
		inst._rebuild_arena()
		await create_timer(0.5).timeout
		inst.hud.visible = false
		inst.menu_panel.visible = false
		inst.auto_orbit = false
		inst.yaw = 0.0
		inst.pitch = inst.TOUR_PITCH
		inst.distance = inst.TOUR_DIST
		inst.cam_look_y = inst.TOUR_LOOK_Y
		inst.camera.fov = inst.TOUR_FOV
		inst._update_camera()
		# place dragon centred behind board, breathing, for the shot
		for d in inst.dragons:
			d.set_camera_azimuth(0.0)
			d.position = Vector3(-3.0, 5.2, -18.5)
			d._vel = Vector3(7.5, 0.4, 0)
			d.breathe(2.5)
		await create_timer(0.55).timeout
		await shot("arena_%d_%s" % [aid, inst.ARENAS[aid].key])
	# perched close views: frost + fire + nature
	for aid in [4, 5, 6]:
		inst.arena_id = aid
		inst._rebuild_arena()
		await create_timer(0.5).timeout
		inst.hud.visible = false
		inst.menu_panel.visible = false
		inst.auto_orbit = false
		var d = inst.dragons[0]
		d.set_camera_azimuth(0.0)
		d.set_flying(false)
		var guard := 0
		while d.state_name() != "perched" and guard < 300:
			d._process(0.05)
			guard += 1
		# frame the perch landmark
		var pp: Vector3 = d.global_position
		inst.yaw = atan2(pp.x, pp.z) + PI  # camera opposite the perch
		inst.pitch = 0.34
		inst.distance = 27.0
		inst.cam_target = Vector3(pp.x * 0.45, pp.y - 3.0, pp.z * 0.45)
		inst.cam_look_y = inst.cam_target.y
		inst.camera.fov = 50.0
		inst._update_camera()
		d.breathe(1.6)
		await create_timer(0.5).timeout
		await shot("perched_%d_%s" % [aid, inst.ARENAS[aid].key])
		inst.cam_target = Vector3.ZERO
	# edge attacks still framed (rook corner melee + queen corner lightning)
	inst.arena_id = 3
	inst._rebuild_arena()
	await create_timer(0.4).timeout
	inst._start_game("pass")
	await create_timer(0.6).timeout
	inst.hud.visible = true
	inst.auto_orbit = false
	inst.yaw = 0.9
	inst.pitch = 0.72
	inst.distance = 23.6
	inst.cam_look_y = 0.7
	inst.camera.fov = 46.0
	# rook h1xh2 style: use real moves e4 d5 Bc4 Nc6 Bxd5 (magic ranged)
	for mv in [[12, 28], [51, 35], [5, 26], [57, 42]]:
		for m in inst.engine.legal_moves():
			if m.from == mv[0] and m.to == mv[1]:
				await inst._execute_move(m)
				break
		await create_timer(0.3).timeout
	for m in inst.engine.legal_moves():
		if m.from == 26 and m.to == 35:
			inst._execute_move.call_deferred(m)
			await create_timer(1.15).timeout
			await shot("edge_magic_attack")
			await create_timer(2.5).timeout
			break
	print("CAPTURE DRAGON GENERALIZE DONE")
	quit()
