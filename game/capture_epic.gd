extends SceneTree
## Epic evidence screenshots from real captures (event-driven, slow-mo
## so software rendering lands on the right phase) + intro scenes +
## checkmate + dragon close-up. Excluded from export.
var inst
var out_dir := ""

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out_dir + name + ".png")
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height())

func setup_position(pieces: Dictionary, turn: int) -> void:
	if inst.arena_id != 0:
		inst.arena_id = 0
		inst._rebuild_arena()
	inst._start_game("pass")
	inst.engine.board = []
	for i in 64:
		inst.engine.board.append(0)
	for sq in pieces:
		inst.engine.board[sq] = pieces[sq]
	inst.engine.turn = turn
	inst.engine.castling = {"K": false, "Q": false, "k": false, "q": false}
	inst.engine.ep_square = -1
	inst.engine.history.clear()
	inst.engine.position_counts.clear()
	inst._spawn_all_pieces()
	inst.busy = false
	inst.game_active = true
	inst.auto_orbit = false
	inst.yaw = 0.35
	inst.pitch = 0.55
	inst.distance = 20.0
	inst.camera.fov = 46.0
	inst.hud.visible = true
	inst.menu_panel.visible = false

func capture_case(case_name: String, pieces: Dictionary, turn: int,
		from_sq: int, to_sq: int) -> void:
	setup_position(pieces, turn)
	await create_timer(0.7).timeout
	var move = null
	for m in inst.engine.legal_moves():
		if m.from == from_sq and m.to == to_sq:
			move = m
	inst.proof_events.clear()
	Engine.time_scale = 0.32
	inst._execute_move.call_deferred(move)
	var wait_guard := 0
	while not inst.busy and wait_guard < 240:
		wait_guard += 1
		await process_frame
	var seen := {}
	while inst.busy:
		await process_frame
		if Engine.time_scale == 1.0:
			Engine.time_scale = 0.32
		for e in inst.proof_events:
			if not seen.has(e.ev):
				seen[e.ev] = true
				await shot(case_name + "_" + e.ev)
	Engine.time_scale = 1.0
	await create_timer(0.5).timeout
	await shot(case_name + "_settled_ground")

func play_one(from_sq: int, to_sq: int) -> void:
	for m in inst.engine.legal_moves():
		if m.from == from_sq and m.to == to_sq:
			await inst._execute_move(m)
			return

func capture_checkmate() -> void:
	if inst.arena_id != 0:
		inst.arena_id = 0
		inst._rebuild_arena()
	inst._start_game("pass")
	await create_timer(0.7).timeout
	inst.auto_orbit = false
	inst.menu_panel.visible = false
	for mv in [[13, 21], [52, 36], [14, 30]]:
		await play_one(mv[0], mv[1])
	inst.proof_events.clear()
	Engine.time_scale = 0.45
	var move = null
	for m in inst.engine.legal_moves():
		if m.from == 59 and m.to == 31:
			move = m
	inst._execute_move.call_deferred(move)
	var seen := {}
	var guard := 0
	while not inst.over_panel.visible and guard < 6000:
		guard += 1
		await process_frame
		if Engine.time_scale == 1.0:
			Engine.time_scale = 0.45
		for e in inst.proof_events:
			if not seen.has(e.ev) and e.ev.begins_with("checkmate"):
				seen[e.ev] = true
				await shot("checkmate_" + e.ev)
	Engine.time_scale = 1.0
	await shot("checkmate_panel")

func capture_intro() -> void:
	inst._show_menu()
	await create_timer(0.6).timeout
	inst.proof_events.clear()
	inst._epic_play_intro()
	var marks := [2.5, 6.0, 10.5, 14.0, 19.0, 23.5, 28.0, 32.0, 36.5, 39.0]
	var t := 0.0
	for i in marks.size():
		var wait: float = marks[i] - t
		t = marks[i]
		await create_timer(wait).timeout
		await shot("intro_%02d_t%04.1f" % [i, marks[i]])
	var guard := 0
	while inst.intro_active and guard < 600:
		guard += 1
		await process_frame
	await shot("intro_menu_after")

func capture_dragon() -> void:
	inst.arena_id = 5 # infernal fortress, fire dragon
	inst._rebuild_arena()
	inst._start_game("pass")
	await create_timer(1.0).timeout
	inst.auto_orbit = false
	inst.menu_panel.visible = false
	if not inst.dragons.is_empty():
		var d = inst.dragons[0]
		inst.cam_target = d.position
		inst.distance = 11.0
		inst.pitch = 0.18
		inst.yaw = 0.6
		await create_timer(0.4).timeout
		inst.cam_target = d.position
		await shot("dragon_fire_closeup_game")
	inst.arena_id = 3 # dragon kingdom, royal dragon
	inst._rebuild_arena()
	await create_timer(1.0).timeout
	if not inst.dragons.is_empty():
		var d2 = inst.dragons[0]
		inst.cam_target = d2.position
		inst.distance = 11.0
		inst.pitch = 0.18
		await create_timer(0.4).timeout
		inst.cam_target = d2.position
		await shot("dragon_royal_closeup_game")

func _init() -> void:
	out_dir = ProjectSettings.globalize_path("res://") + \
		"../tools-epic/evidence/shots/"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	var args := OS.get_cmdline_user_args()
	var only: String = args[0] if args.size() > 0 else ""
	if only == "" or only == "knight":
		await capture_case("knight", {4: 6, 60: -6, 18: 2, 28: -1}, 1, 18, 28)
	if only == "" or only == "rook":
		await capture_case("rook", {4: 6, 60: -6, 0: 4, 32: -1}, 1, 0, 32)
	if only == "" or only == "king":
		await capture_case("king", {28: 6, 60: -6, 36: -1}, 1, 28, 36)
	if only == "" or only == "bishop":
		await capture_case("bishop", {4: 6, 60: -6, 9: 3, 36: -1}, 1, 9, 36)
	if only == "" or only == "queen":
		await capture_case("queen", {4: 6, 60: -6, 3: 5, 35: -1}, 1, 3, 35)
	if only == "" or only == "queen_shadow":
		await capture_case("queen_shadow",
			{4: 6, 60: -6, 59: -5, 27: 1}, -1, 59, 27)
	if only == "bishop_shadow":
		await capture_case("bishop_shadow",
			{4: 6, 60: -6, 49: -3, 28: 1}, -1, 49, 28)
	if only == "rook_shadow":
		await capture_case("rook_shadow",
			{4: 6, 60: -6, 56: -4, 24: 1}, -1, 56, 24)
	if only == "" or only == "checkmate":
		await capture_checkmate()
	if only == "" or only == "intro":
		await capture_intro()
	if only == "" or only == "dragon":
		await capture_dragon()
	print("CAPTURE EPIC DONE")
	quit()
