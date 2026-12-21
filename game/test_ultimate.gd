extends SceneTree
## Ultimate Cinematic integration tests: board/indicators/legal paths,
## 8 arenas + moving dragons, ranged attack from own square, 8 states,
## camera, arena select persistence, audio (OGG loops), real match
## capture/castling/promotion/checkmate, quality scaling.
var passed := 0
var failed := 0
var inst

func check(name: String, cond: bool, extra: String = "") -> void:
	if cond:
		passed += 1
		print("PASS ", name, " ", extra)
	else:
		failed += 1
		print("FAIL ", name, " ", extra)

func count_nodes(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += count_nodes(ch)
	return c

func find_move(from_sq: int, to_sq: int, promo: int = 0):
	for m in inst.engine.legal_moves():
		if m.from == from_sq and m.to == to_sq and (promo == 0 or m.promo == promo):
			return m
	return null

func play(from_sq: int, to_sq: int, promo: int = 0) -> bool:
	var m = find_move(from_sq, to_sq, promo)
	if m == null:
		return false
	await inst._execute_move(m)
	return true

func set_position(pieces: Dictionary, turn: int = 1) -> void:
	for c in inst.pieces_root.get_children():
		c.queue_free()
	await process_frame
	inst.piece_nodes.clear()
	inst.piece_profile.clear()
	inst.engine.board.fill(0)
	for sq in pieces:
		inst.engine.board[sq] = pieces[sq]
	inst.engine.turn = turn
	inst.engine.castling = {"K": false, "Q": false, "k": false, "q": false}
	inst.engine.ep_square = -1
	inst.engine.history.clear()
	inst.engine.position_counts = {}
	inst.mode = "pass"
	inst.game_active = true
	inst.busy = false
	inst.hud.visible = true
	inst.menu_panel.visible = false
	for sq in pieces:
		inst._spawn_piece(sq, pieces[sq])
	await create_timer(0.3).timeout

func indicator_kinds(arr: Array) -> Dictionary:
	var kinds := {}
	for h in arr:
		var k: String = h.get_meta("kind", "?")
		kinds[k] = kinds.get(k, 0) + 1
	return kinds

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout

	# ---- board ----
	var squares: Array = inst.board_info.get("squares", [])
	check("board 64 squares", squares.size() == 64, str(squares.size()))
	check("board labels 32", inst.board_info.get("labels", []).size() == 32)
	check("a1 dark, h1 light", squares[0].get_meta("is_light") == false and squares[7].get_meta("is_light") == true)
	var alt_ok := true
	var center_ok := true
	for sq in 64:
		var f := sq % 8
		var r := sq / 8
		if squares[sq].get_meta("is_light") != ((f + r) % 2 == 1):
			alt_ok = false
		var expect: Vector3 = inst.sq_to_pos(sq)
		var got: Vector3 = squares[sq].position
		if absf(got.x - expect.x) > 0.01 or absf(got.z - expect.z) > 0.01:
			center_ok = false
	check("board alternation all 64", alt_ok)
	check("square centres match sq_to_pos", center_ok)
	check("board root scale 1", inst.board_root.scale == Vector3.ONE)
	for kind in ["selected", "legal", "capture", "last_move", "check"]:
		var ind = inst.BB.make_indicator(kind)
		check("indicator " + kind, ind.get_meta("kind") == kind)
		ind.queue_free()

	# ---- pawn weapon profiles ----
	var expect_profiles = ["slash", "spear", "axe", "bow", "fast", "crossbow", "mace", "halberd"]
	var pawn_ok := true
	for f in 8:
		if inst.profile_of(1, 8 + f) != expect_profiles[f]:
			pawn_ok = false
		if inst.profile_of(-1, 48 + f) != expect_profiles[f]:
			pawn_ok = false
	check("pawn profiles match real weapons", pawn_ok)

	# ---- visual legal paths ----
	inst._start_game("pass")
	await create_timer(0.6).timeout
	var path_cases = [
		[5, 27, 27, "queen d4"], [3, 27, 13, "bishop d4"],
		[2, 27, 8, "knight d4"], [4, 27, 14, "rook d4"],
	]
	for pc in path_cases:
		await set_position({4: 6, 60: -6, pc[1]: pc[0]})
		var mine: Array = []
		for m in inst.engine.legal_moves():
			if m.from == pc[1]:
				mine.append(m)
		inst._show_highlights(mine, pc[1])
		var kinds := indicator_kinds(inst.highlights)
		var shown: int = kinds.get("legal", 0) + kinds.get("capture", 0)
		check("legal path " + pc[3], mine.size() == pc[2] and shown == mine.size() and kinds.get("selected", 0) == 1,
			"moves=%d shown=%d kinds=%s" % [mine.size(), shown, str(kinds)])
	await set_position({4: 6, 60: -6, 28: 1, 35: -1, 37: -1})
	var pawn_moves: Array = []
	for m in inst.engine.legal_moves():
		if m.from == 28:
			pawn_moves.append(m)
	inst._show_highlights(pawn_moves, 28)
	var pk := indicator_kinds(inst.highlights)
	check("pawn path e4 (1 legal + 2 capture)", pawn_moves.size() == 3 and pk.get("legal", 0) == 1 and pk.get("capture", 0) == 2, str(pk))

	# ---- 8 arenas + dragons move ----
	inst._show_menu()
	await create_timer(0.3).timeout
	var expect_dragons = [1, 1, 1, 1, 1, 1, 1, 2] # master: legacy arenas gained dragons too
	for aid in 8:
		inst._select_arena(aid)
		await create_timer(0.5).timeout
		var nodes := count_nodes(inst)
		check("arena %d %s builds" % [aid, inst.ARENAS[aid].key],
			inst.board_info.squares.size() == 64 and inst.dragons.size() == expect_dragons[aid],
			"nodes=%d dragons=%d" % [nodes, inst.dragons.size()])
		if not inst.dragons.is_empty():
			var p1: Vector3 = inst.dragons[0].global_position
			await create_timer(0.7).timeout
			var p2: Vector3 = inst.dragons[0].global_position
			check("arena %d dragon moves" % aid, p1.distance_to(p2) > 0.5,
				"moved=%.2fm" % p1.distance_to(p2))

	# ---- arena select UI + persistence + RTL/LTR ----
	inst._show_arena_select()
	await create_timer(0.3).timeout
	check("arena select panel + 8 cards", inst.arena_select_panel.visible and inst.arena_cards.size() == 8)
	inst.language = "ar"
	inst._refresh_texts()
	check("arena select RTL in Arabic", inst.arena_select_panel.layout_direction == Control.LAYOUT_DIRECTION_RTL)
	inst.language = "en"
	inst._refresh_texts()
	check("arena select LTR in English", inst.arena_select_panel.layout_direction == Control.LAYOUT_DIRECTION_LTR)
	inst.language = "ar"
	inst._refresh_texts()
	inst._select_arena(6)
	var cfg := ConfigFile.new()
	var cfg_ok := cfg.load("user://settings.cfg") == OK and int(cfg.get_value("game", "arena", -1)) == 6
	check("arena choice saved to settings", cfg_ok)
	inst.arena_id = 0
	inst._load_settings()
	check("arena choice reloads", inst.arena_id == 6, str(inst.arena_id))
	inst._hide_arena_select()
	inst._select_arena(3) # dragon kingdom for the match tests

	# ---- camera ----
	inst._start_game("pass")
	await create_timer(0.6).timeout
	check("camera buttons present", inst.cam_buttons.size() == 7)
	var d0: float = inst.distance
	inst._on_cam_button("zoom_in")
	await create_timer(0.7).timeout
	check("camera zoom in button", inst.distance < d0 and inst.distance >= 8.0, "%.1f->%.1f" % [d0, inst.distance])
	var p0: float = inst.pitch
	inst.cam_pitch_by(0.3)
	await create_timer(0.7).timeout
	check("camera pitch up within limits", inst.pitch > p0 and inst.pitch <= 1.25, "%.2f->%.2f" % [p0, inst.pitch])
	var y0: float = inst.yaw
	inst.cam_yaw_by(0.45)
	await create_timer(0.7).timeout
	check("camera yaw rotates", absf(inst.yaw - y0) > 0.3, "%.2f->%.2f" % [y0, inst.yaw])
	inst.cam_reset()
	await create_timer(0.9).timeout
	check("camera reset to play view", absf(inst.pitch - 0.72) < 0.03 and absf(inst.distance - 23.6) < 0.3,
		"pitch=%.2f dist=%.1f" % [inst.pitch, inst.distance])

	# ---- ranged queen: stays on her square until projectile hits ----
	await set_position({4: 6, 60: -6, 0: 5, 48: -1})
	var queen = inst.piece_nodes[0]
	var victim = inst.piece_nodes[48]
	var home := Vector2(inst.sq_to_pos(0).x, inst.sq_to_pos(0).z)
	var max_dev := [0.0]
	var saw_proj := [false]
	var saw_cast := [false]
	var done := [false]
	var task = func():
		await play(0, 48)
		done[0] = true
	task.call()
	var guard := 0
	while not done[0] and guard < 1200:
		guard += 1
		if inst.projectile_in_flight:
			saw_proj[0] = true
			var dev := Vector2(queen.position.x, queen.position.z).distance_to(home)
			max_dev[0] = maxf(max_dev[0], dev)
		if is_instance_valid(queen) and queen.get_meta("anim_state", "") == "cast":
			saw_cast[0] = true
		await process_frame
	check("queen projectile travelled", saw_proj[0] and inst.last_projectile_kind == "lightning_bolt", inst.last_projectile_kind)
	check("queen stayed on own square during projectile", max_dev[0] < 0.05, "max_dev=%.3fm" % max_dev[0])
	check("queen cast state reached", saw_cast[0])
	check("queen then moved legally to a7", inst.piece_nodes.get(48) == queen and queen.get_meta("anim_state") == "idle")
	var qhist: Array = queen.get_meta("state_history")
	check("queen history idle/cast/attack/walk", qhist.has("idle") and qhist.has("cast") and qhist.has("attack") and qhist.has("walk"), str(qhist))
	var persist := indicator_kinds(inst.persistent_indicators)
	check("last_move indicators shown", persist.get("last_move", 0) == 2, str(persist))

	# ---- run state (knight) + victory state ----
	inst._start_game("pass")
	await create_timer(0.6).timeout
	check("knight move plays", await play(6, 21))
	var knight = inst.piece_nodes[21]
	check("knight run state reached", knight.get_meta("state_history").has("run"), str(knight.get_meta("state_history")))
	inst._end_game(1, "test")
	await create_timer(0.4).timeout
	var vic := 0
	for sq in inst.piece_nodes:
		if inst.piece_nodes[sq].get_meta("anim_state", "") == "victory":
			vic += 1
	check("victory state on winning pieces", vic >= 15, str(vic))

	# ---- real match: capture + castling ----
	inst._start_game("pass")
	await create_timer(0.6).timeout
	var seq_ok := true
	for mv in [[12, 28], [51, 35], [5, 26], [57, 42], [26, 35]]:
		seq_ok = await play(mv[0], mv[1]) and seq_ok
	check("real match bishop capture", seq_ok and inst.piece_nodes.size() == 31, str(inst.piece_nodes.size()))
	inst._start_game("pass")
	await create_timer(0.6).timeout
	seq_ok = true
	for mv in [[12, 28], [52, 36], [6, 21], [57, 42], [5, 26], [61, 34], [4, 6]]:
		seq_ok = await play(mv[0], mv[1]) and seq_ok
	check("real match castling", seq_ok and inst.engine.board[6] == 6 and inst.engine.board[5] == 4)

	# ---- promotion in a real match ----
	inst._start_game("pass")
	await create_timer(0.6).timeout
	seq_ok = true
	for mv in [[8, 24], [49, 33], [24, 33], [48, 40], [33, 40], [50, 42], [40, 48], [51, 43]]:
		seq_ok = await play(mv[0], mv[1]) and seq_ok
	seq_ok = await play(48, 57, 5) and seq_ok
	check("real match promotion axb8=Q", seq_ok and inst.engine.board[57] == 5 and inst.piece_profile.get(57, "") == "queen",
		str(inst.piece_profile.get(57, "")))

	# ---- checkmate in a real match + check indicator ----
	inst._start_game("pass")
	await create_timer(0.6).timeout
	seq_ok = true
	for mv in [[13, 21], [52, 36], [14, 30], [59, 31]]:
		seq_ok = await play(mv[0], mv[1]) and seq_ok
	# epic kingdom-collapse scene plays before the result panel
	var cm_guard := 0
	while not inst.over_panel.visible and cm_guard < 900:
		cm_guard += 1
		await process_frame
	await create_timer(0.4).timeout
	var st: Dictionary = inst.engine.game_status()
	var persist2 := indicator_kinds(inst.persistent_indicators)
	check("fool's mate ends game", seq_ok and st.over and st.reason == "checkmate" and inst.over_panel.visible, str(st))
	check("check indicator on king", inst.check_square == 4 and persist2.get("check", 0) == 1, str(persist2))

	# ---- audio: OGG loops + SFX + ambient per arena + volumes ----
	check("audio manager present", inst.audio != null)
	check("sfx plays", inst.audio.play_sfx("sword_clash") == true)
	check("music match plays", inst.audio.play_music("match") and inst.audio.current_music() == "match")
	check("music menu plays", inst.audio.play_music("menu") and inst.audio.current_music() == "menu")
	var ogg = inst.audio._load_stream("music_match", true)
	check("music is looping OGG", ogg is AudioStreamOggVorbis and ogg.loop == true)
	var amb = inst.audio._load_stream("ambient_forest", true)
	check("ambient is looping OGG", amb is AudioStreamOggVorbis and amb.loop == true)
	var amb_ok := true
	for aid in 8:
		if not inst.audio.set_ambient_for_arena(inst.ARENAS[aid].audio_key):
			amb_ok = false
	check("ambient mapped for all 8 arenas", amb_ok)
	inst.audio.set_music_volume(0.4)
	inst.audio.set_sfx_volume(0.7)
	check("volume controls", absf(inst.audio.get_music_volume() - 0.4) < 0.01 and absf(inst.audio.get_sfx_volume() - 0.7) < 0.01)
	inst._on_volume_changed(0.55, "music")
	inst._on_volume_changed(0.9, "sfx")

	# ---- quality low really cuts particles/shadows/glow ----
	inst.quality = 0
	inst._apply_quality()
	inst._rebuild_arena()
	await create_timer(0.5).timeout
	var ratio_ok := true
	var stack: Array = [inst.arena_new_root, inst.arena_root]
	while not stack.is_empty():
		var c = stack.pop_back()
		if c is GPUParticles3D and c.amount_ratio > 0.36:
			ratio_ok = false
		for ch in c.get_children():
			stack.append(ch)
	check("low quality cuts particles/shadows/glow", ratio_ok and not inst.sun_ref.shadow_enabled and not inst.env_ref.glow_enabled)
	inst.quality = 1
	inst._apply_quality()
	inst._rebuild_arena()
	inst._select_arena(0) # restore a neutral saved arena
	inst._save_settings()

	print("ULTIMATE RESULT passed=", passed, " failed=", failed)
	quit(1 if failed > 0 else 0)
