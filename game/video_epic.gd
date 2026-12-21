extends SceneTree
## Epic evidence video choreography (Godot Movie Maker, fixed 30 fps,
## real captures / real intro / real checkmate). User arg: knight |
## rook | king | bishop | queen | queen_shadow | checkmate_light |
## checkmate_shadow | intro. Excluded from export.
var inst
var label: Label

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
	inst.menu_panel.visible = false

func play_one(from_sq: int, to_sq: int) -> void:
	for m in inst.engine.legal_moves():
		if m.from == from_sq and m.to == to_sq:
			await inst._execute_move(m)
			return
	print("VIDEO MOVE NOT FOUND ", from_sq, "->", to_sq)

func run_capture(name: String, pieces: Dictionary, turn: int,
		from_sq: int, to_sq: int) -> void:
	setup_position(pieces, turn)
	await create_timer(0.6).timeout
	label.text = "" # review fix: no overlay title
	inst.proof_events.clear()
	print("VIDEO_CAPTURE_FRAME ", Engine.get_process_frames())
	await play_one(from_sq, to_sq)
	await create_timer(0.7).timeout
	print("VIDEO_SEGMENT_END_FRAME ", Engine.get_process_frames())

func run_checkmate(shadow_wins: bool) -> void:
	if inst.arena_id != 0:
		inst.arena_id = 0
		inst._rebuild_arena()
	inst._start_game("pass")
	await create_timer(0.6).timeout
	inst.auto_orbit = false
	inst.menu_panel.visible = false
	label.text = ""
	if shadow_wins:
		# fool's mate: f3 e5 g4 Qh4#
		for mv in [[13, 21], [52, 36], [14, 30]]:
			await play_one(mv[0], mv[1])
		print("VIDEO_CAPTURE_FRAME ", Engine.get_process_frames())
		await play_one(59, 31)
	else:
		# scholar's mate: e4 e5 Bc4 Nc6 Qh5 Nf6 Qxf7#
		for mv in [[12, 28], [52, 36], [5, 26], [57, 42], [3, 39],
				[62, 45]]:
			await play_one(mv[0], mv[1])
		print("VIDEO_CAPTURE_FRAME ", Engine.get_process_frames())
		await play_one(39, 53)
	var guard := 0
	while not inst.over_panel.visible and guard < 3000:
		guard += 1
		await process_frame
	await create_timer(1.2).timeout
	print("VIDEO_SEGMENT_END_FRAME ", Engine.get_process_frames())

func run_intro() -> void:
	label.text = ""
	inst._show_menu()
	await create_timer(0.6).timeout
	print("VIDEO_CAPTURE_FRAME ", Engine.get_process_frames())
	inst._epic_play_intro()
	var guard := 0
	while inst.intro_active and guard < 4000:
		guard += 1
		await process_frame
	await create_timer(1.0).timeout
	print("VIDEO_SEGMENT_END_FRAME ", Engine.get_process_frames())

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "knight"
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	var layer := CanvasLayer.new()
	layer.layer = 50
	inst.add_child(layer)
	label = Label.new()
	label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	label.position = Vector2(-420, 18)
	label.size = Vector2(840, 54)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 36)
	label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.55))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(label)
	match mode:
		"knight":
			await run_capture("الفارس يرمي الرمح — Knight Spear Throw",
				{4: 6, 60: -6, 18: 2, 28: -1}, 1, 18, 28)
		"rook":
			await run_capture("القلعة تقصف بالقنبلة — Rook Bomb",
				{4: 6, 60: -6, 0: 4, 32: -1}, 1, 0, 32)
		"king":
			await run_capture("الملك وسيفه الثقيل — King Greatsword",
				{28: 6, 60: -6, 36: -1}, 1, 28, 36)
		"bishop":
			await run_capture("سحر الفيل — Bishop Magic",
				{4: 6, 60: -6, 9: 3, 36: -1}, 1, 9, 36)
		"queen":
			await run_capture("الملكة وصاعقة السماء — Queen Sky Lightning",
				{4: 6, 60: -6, 3: 5, 35: -1}, 1, 3, 35)
		"queen_shadow":
			await run_capture("",
				{4: 6, 60: -6, 59: -5, 27: 1}, -1, 59, 27)
		"bishop_shadow":
			await run_capture("",
				{4: 6, 60: -6, 49: -3, 28: 1}, -1, 49, 28)
		"rook_shadow":
			await run_capture("",
				{4: 6, 60: -6, 56: -4, 24: 1}, -1, 56, 24)
		"king_shadow":
			await run_capture("",
				{0: 6, 36: -6, 28: 1}, -1, 36, 28)
		"checkmate_shadow":
			await run_checkmate(true)
		"checkmate_light":
			await run_checkmate(false)
		"intro":
			await run_intro()
	print("VIDEO_END_FRAME ", Engine.get_process_frames())
	print("VIDEO EPIC DONE ", mode)
	quit()
