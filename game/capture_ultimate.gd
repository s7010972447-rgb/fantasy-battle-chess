extends SceneTree
## Ultimate evidence screenshots (real Godot render, Xvfb/OpenGL3).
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
	out_dir = ProjectSettings.globalize_path("res://") + "../tools-ultimate/integration/shots/"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	inst.language = "ar"
	inst._refresh_texts()
	# Board from both players' perspectives
	inst._select_arena(0)
	inst._start_game("pass")
	await create_timer(0.8).timeout
	inst.hud.visible = false
	inst.auto_orbit = false
	inst.yaw = 0.0
	inst.pitch = 0.72
	inst.distance = 23.6
	await create_timer(0.6).timeout
	await shot("board_white")
	inst.yaw = PI
	await create_timer(0.6).timeout
	await shot("board_black")
	inst.yaw = 0.0
	# All 8 arenas (dragon placed behind the board, breathing)
	for aid in 8:
		inst._select_arena(aid)
		await create_timer(0.7).timeout
		inst.hud.visible = false
		inst.menu_panel.visible = false
		inst.auto_orbit = false
		inst.yaw = 0.0
		inst.pitch = inst.TOUR_PITCH
		inst.distance = inst.TOUR_DIST
		inst.cam_look_y = inst.TOUR_LOOK_Y
		inst.camera.fov = inst.TOUR_FOV
		if not inst.dragons.is_empty():
			inst.dragons[0]._angle = PI - 0.27 # centred behind board at shot time
			inst.dragons[0].breathe(2.5)
		await create_timer(0.9).timeout
		await shot("arena_%d_%s" % [aid, inst.ARENAS[aid].key])
	# Dragon close-ish (perched on the tower)
	inst._select_arena(3)
	await create_timer(0.7).timeout
	inst.hud.visible = false
	inst.menu_panel.visible = false
	if not inst.dragons.is_empty():
		inst.dragons[0].set_flying(false)
	await create_timer(3.6).timeout
	inst.auto_orbit = false
	inst.yaw = -0.35 # perch tower far corner, dragon in frame, no tower in camera
	inst.pitch = inst.TOUR_PITCH
	inst.distance = inst.TOUR_DIST
	inst.cam_look_y = inst.TOUR_LOOK_Y
	inst.camera.fov = inst.TOUR_FOV
	await create_timer(0.7).timeout
	await shot("dragon_perched")
	# Arena select UI (Arabic RTL, live preview behind)
	inst._show_menu()
	await create_timer(0.4).timeout
	inst._show_arena_select()
	await create_timer(1.0).timeout
	await shot("arena_select_ar")
	inst.language = "en"
	inst._refresh_texts()
	await create_timer(0.5).timeout
	await shot("arena_select_en")
	inst.language = "ar"
	inst._refresh_texts()
	inst._hide_arena_select()
	# Queen magic attack from her own square (mid-projectile)
	inst._select_arena(3)
	inst._start_game("pass")
	await create_timer(0.6).timeout
	for c in inst.pieces_root.get_children():
		c.queue_free()
	await process_frame
	inst.piece_nodes.clear()
	inst.piece_profile.clear()
	inst.engine.board.fill(0)
	inst.engine.board[4] = 6
	inst.engine.board[60] = -6
	inst.engine.board[0] = 5
	inst.engine.board[48] = -1
	inst.engine.turn = 1
	inst.engine.castling = {"K": false, "Q": false, "k": false, "q": false}
	inst.engine.ep_square = -1
	inst.engine.history.clear()
	inst.engine.position_counts = {}
	for sq in [4, 60, 0, 48]:
		inst._spawn_piece(sq, inst.engine.board[sq])
	inst.hud.visible = false
	inst.auto_orbit = false
	inst.yaw = 0.5
	inst.pitch = 0.5
	inst.distance = 19.0
	await create_timer(0.6).timeout
	var mv = null
	for m in inst.engine.legal_moves():
		if m.from == 0 and m.to == 48:
			mv = m
	var done := [false]
	var task = func():
		await inst._execute_move(mv)
		done[0] = true
	task.call()
	var guard := 0
	while not inst.projectile_in_flight and guard < 900:
		guard += 1
		await process_frame
	inst.yaw = 0.15 # widen after the cinematic push-in so queen + projectile + victim all show
	inst.pitch = 0.62
	inst.distance = 25.0
	await create_timer(0.30).timeout
	await shot("queen_magic_attack")
	while not done[0]:
		await process_frame
	print("CAPTURE ULTIMATE DONE")
	quit()
