extends SceneTree
## Master-update camera/touch tests: automatic duel framing by screen
## projection (edges/corners/ranks/centre, melee + ranged, several
## initial player cameras and all 8 arenas), real captures sampled
## mid-animation with camera restore, per-index pinch simulation
## (zoom in/out, no jump on finger lift, one-finger drag, tap, HUD
## button consumption), projectile construction, tour/showcase/select.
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

func find_move(from_sq: int, to_sq: int):
	for m in inst.engine.legal_moves():
		if m.from == from_sq and m.to == to_sq:
			return m
	return null

## Screen-space bounds of duel points under the CURRENT camera.
func screen_bounds(points: Array) -> Dictionary:
	var vp: Vector2 = root.get_visible_rect().size
	var mn := Vector2(9, 9)
	var mx := Vector2(-9, -9)
	var behind := 0
	for p in points:
		if inst.camera.is_position_behind(p):
			behind += 1
		var s: Vector2 = inst.camera.unproject_position(p) / vp
		mn = mn.min(s)
		mx = mx.max(s)
	return {"mn": mn, "mx": mx, "behind": behind,
		"inside_margin": behind == 0 and mn.x >= 0.06 and mn.y >= 0.09 and mx.x <= 0.94 and mx.y <= 0.91}

func touch(idx: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var ev := InputEventScreenTouch.new()
	ev.index = idx
	ev.position = pos
	ev.pressed = pressed
	return ev

func drag(idx: int, pos: Vector2, rel: Vector2) -> InputEventScreenDrag:
	var ev := InputEventScreenDrag.new()
	ev.index = idx
	ev.position = pos
	ev.relative = rel
	return ev

func reset_cam(yaw_v: float, pitch_v: float, dist_v: float) -> void:
	if inst.cam_tween and inst.cam_tween.is_valid():
		inst.cam_tween.kill()
	inst.yaw = yaw_v
	inst.pitch = pitch_v
	inst.distance = dist_v
	inst.cam_target = Vector3(0, 0.7, 0)
	inst.camera.fov = 46.0
	inst.auto_orbit = false
	inst._update_camera()

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	inst._select_arena(0)
	inst._start_game("pass")
	await create_timer(1.1).timeout # start-game glide finished

	# ---------- framing matrix: cases x initial player cameras ----------
	# [attacker_sq, victim_sq, ranged, arc, label]
	var cases = [
		[0, 9, false, 0.0, "corner a1xb2"], [7, 14, false, 0.0, "corner h1xg2"],
		[56, 49, false, 0.0, "corner a8xb7"], [63, 54, false, 0.0, "corner h8xg7"],
		[15, 23, false, 0.0, "far-right h2xh3"], [8, 16, false, 0.0, "far-left a2xa3"],
		[1, 9, false, 0.0, "first-rank b1xb2"], [57, 49, false, 0.0, "last-rank b8xb7"],
		[27, 36, false, 0.0, "centre d4xe5"], [28, 35, false, 0.0, "centre e4xd5"],
		[0, 56, true, 0.55, "queen a1xa8"], [7, 63, true, 0.55, "queen h1xh8"],
		[0, 63, true, 0.55, "queen a1xh8 diag"], [56, 7, true, 0.55, "queen a8xh1 diag"],
		[0, 7, true, 0.55, "queen a1xh1 rank"], [27, 63, true, 0.55, "queen d4xh8"],
		[2, 47, true, 0.85, "bishop c1xh6"], [11, 18, true, 0.70, "bow d2xc3"],
		[13, 20, true, 0.05, "crossbow f2xe3"],
	]
	var initials = [[0.0, 0.72, 23.6], [2.8, 0.30, 12.0], [-1.9, 1.10, 40.0], [PI, 0.50, 16.0]]
	var ci := 0
	for cs in cases:
		var a: Vector3 = inst.sq_to_pos(cs[0])
		var v: Vector3 = inst.sq_to_pos(cs[1])
		var points: Array = inst._duel_points(a, v, cs[2], cs[3])
		for init in initials:
			reset_cam(init[0], init[1], init[2])
			var before = screen_bounds(points)
			var frame: Dictionary = inst._frame_duel(a, v, cs[2], cs[3])
			inst.yaw = frame.yaw
			inst.pitch = frame.pitch
			inst.distance = frame.distance
			inst.cam_target = frame.target
			inst.camera.fov = frame.fov
			inst._update_camera()
			await process_frame
			var after = screen_bounds(points)
			ci += 1
			print("FRAME %-18s init_yaw=%5.2f dist0=%4.1f before_x=[%6.3f,%6.3f] before_y=[%6.3f,%6.3f] -> framed_dist=%5.2f after_x=[%6.3f,%6.3f] after_y=[%6.3f,%6.3f]" % [
				cs[4], init[0], init[2], before.mn.x, before.mx.x, before.mn.y, before.mx.y,
				frame.distance, after.mn.x, after.mx.x, after.mn.y, after.mx.y])
			check("frame %s init%d" % [cs[4], initials.find(init)], after.inside_margin,
				"dist=%.2f" % frame.distance)
	check("framing matrix combos", ci == cases.size() * initials.size(), str(ci))

	# ---------- framing in all 8 arenas ----------
	for aid in 8:
		inst._select_arena(aid)
		await create_timer(0.35).timeout
		var ok_all := true
		var detail := ""
		for cs in [[7, 14, false, 0.0], [0, 56, true, 0.55], [63, 54, false, 0.0]]:
			reset_cam(2.4, 0.35, 34.0)
			var a: Vector3 = inst.sq_to_pos(cs[0])
			var v: Vector3 = inst.sq_to_pos(cs[1])
			var frame: Dictionary = inst._frame_duel(a, v, cs[2], cs[3])
			inst.yaw = frame.yaw
			inst.pitch = frame.pitch
			inst.distance = frame.distance
			inst.cam_target = frame.target
			inst._update_camera()
			await process_frame
			var b = screen_bounds(inst._duel_points(a, v, cs[2], cs[3]))
			ok_all = ok_all and b.inside_margin
			detail += " d=%.1f" % frame.distance
		check("framing arena %d %s" % [aid, inst.ARENAS[aid].key], ok_all, detail)
	inst._select_arena(0)
	await create_timer(0.35).timeout

	# ---------- real corner capture: framed mid-attack + restore ----------
	await set_position({4: 6, 60: -6, 7: 4, 15: -1}) # rook h1xh2, far-right edge
	reset_cam(2.9, 0.30, 38.0) # deliberately bad player camera
	var saved = [inst.yaw, inst.pitch, inst.distance, inst.cam_target]
	var done := [false]
	var task = func():
		await inst._execute_move(find_move(7, 15))
		done[0] = true
	task.call()
	await create_timer(1.25).timeout # framing done, strike/attack running
	var atk = inst.piece_nodes.get(15)
	var vic = null
	for n in inst.fx_nodes:
		vic = n
	var mid_ok := false
	var mid_detail := "attacker/victim missing"
	if atk != null and vic != null:
		var b = screen_bounds(inst._duel_points(atk.position, vic.position, false, 0.0))
		mid_ok = b.inside_margin
		mid_detail = "x=[%.3f,%.3f] y=[%.3f,%.3f] cinematic=%s" % [b.mn.x, b.mx.x, b.mn.y, b.mx.y, str(inst._cinematic_active)]
	check("real corner capture framed mid-attack", mid_ok, mid_detail)
	var guard0 := 0
	while not done[0] and guard0 < 3000:
		guard0 += 1
		await process_frame
	check("camera restored after capture",
		absf(wrapf(inst.yaw - saved[0], -PI, PI)) < 0.02 and absf(inst.pitch - saved[1]) < 0.02
		and absf(inst.distance - saved[2]) < 0.05 and inst.cam_target.distance_to(saved[3]) < 0.05
		and not inst._cinematic_active,
		"yaw=%.3f pitch=%.3f dist=%.2f target=%s" % [inst.yaw, inst.pitch, inst.distance, str(inst.cam_target)])

	# ---------- real ranged queen lightning: framed + bolt parts ----------
	await set_position({4: 6, 60: -6, 0: 5, 56: -1})
	reset_cam(-2.6, 1.05, 13.0)
	done[0] = false
	var queen = inst.piece_nodes[0]
	var qvic = inst.piece_nodes[56]
	var task2 = func():
		await inst._execute_move(find_move(0, 56))
		done[0] = true
	task2.call()
	var saw_bolt := false
	var bolt_parts := 0
	var proj_bounds_ok := false
	var guard := 0
	while not done[0] and guard < 3000:
		guard += 1
		if inst.projectile_in_flight and inst.last_projectile_kind == "lightning_bolt":
			saw_bolt = true
			bolt_parts = inst.last_projectile_parts
			await create_timer(0.35).timeout
			var b = screen_bounds(inst._duel_points(queen.position, qvic.position, true, 0.55))
			proj_bounds_ok = b.inside_margin
			print("QUEEN BOLT bounds x=[%.3f,%.3f] y=[%.3f,%.3f]" % [b.mn.x, b.mx.x, b.mn.y, b.mx.y])
			break
		await process_frame
	guard = 0
	while not done[0] and guard < 3000:
		guard += 1
		await process_frame
	check("queen lightning is segmented bolt", saw_bolt and bolt_parts >= 12, "parts=%d" % bolt_parts)
	check("queen duel framed during lightning", proj_bounds_ok)
	check("queen moved legally after bolt", inst.piece_nodes.get(56) == queen)

	# ---------- projectile construction: arrow / bolt / orb ----------
	var p_from = inst.sq_to_pos(11) + Vector3(0, 1.45, 0)
	var p_to = inst.sq_to_pos(35) + Vector3(0, 0.9, 0)
	await inst._projectile_typed(inst.AP.projectile_for("bow"), p_from, p_to)
	check("arrow detailed parts", inst.last_projectile_kind == "arrow" and inst.last_projectile_parts == 5,
		"kind=%s parts=%d" % [inst.last_projectile_kind, inst.last_projectile_parts])
	await inst._projectile_typed(inst.AP.projectile_for("crossbow"), p_from, p_to)
	check("crossbow bolt detailed parts", inst.last_projectile_kind == "bolt" and inst.last_projectile_parts == 5,
		"kind=%s parts=%d" % [inst.last_projectile_kind, inst.last_projectile_parts])
	await inst._projectile_typed(inst.AP.projectile_for("magic"), p_from, p_to)
	check("arcane orb still orb", inst.last_projectile_kind == "arcane_orb" and inst.last_projectile_parts == 1)

	# ---------- pinch / drag / tap simulation ----------
	inst._start_game("pass")
	await create_timer(1.1).timeout
	reset_cam(0.0, 0.72, 24.0)
	# one-finger drag rotates, never zooms
	inst._unhandled_input(touch(0, Vector2(400, 360), true))
	inst._unhandled_input(drag(0, Vector2(450, 360), Vector2(50, 0)))
	inst._unhandled_input(drag(0, Vector2(500, 370), Vector2(50, 10)))
	check("one-finger drag rotates, no zoom", inst.yaw < -0.5 and absf(inst.distance - 24.0) < 0.001,
		"yaw=%.3f dist=%.2f" % [inst.yaw, inst.distance])
	inst._unhandled_input(touch(0, Vector2(500, 370), false))
	check("drag release is not a tap", inst.selected == -1 and inst._touches.is_empty())
	# pinch out = zoom in, no jump at start
	reset_cam(0.0, 0.72, 24.0)
	inst._unhandled_input(touch(0, Vector2(500, 360), true))
	inst._unhandled_input(touch(1, Vector2(700, 360), true))
	check("pinch start no jump", absf(inst.distance - 24.0) < 0.001 and inst._pinch_active)
	inst._unhandled_input(drag(1, Vector2(800, 360), Vector2(100, 0))) # 200->300px
	check("pinch apart zooms in by ratio", absf(inst.distance - 16.0) < 0.01, "dist=%.3f" % inst.distance)
	inst._unhandled_input(drag(0, Vector2(400, 360), Vector2(-100, 0))) # 300->400px
	check("pinch apart continues smoothly", absf(inst.distance - 12.0) < 0.01 and absf(inst.yaw) < 0.001,
		"dist=%.3f yaw=%.3f" % [inst.distance, inst.yaw])
	# lift one finger: no jump, remaining finger drags without zooming
	inst._unhandled_input(touch(1, Vector2(800, 360), false))
	check("pinch end no jump", absf(inst.distance - 12.0) < 0.001 and not inst._pinch_active)
	inst._unhandled_input(drag(0, Vector2(440, 360), Vector2(40, 0)))
	check("remaining finger drags, no zoom", inst.yaw < -0.2 and absf(inst.distance - 12.0) < 0.001,
		"yaw=%.3f dist=%.3f" % [inst.yaw, inst.distance])
	inst._unhandled_input(touch(0, Vector2(440, 360), false))
	check("pinch sequence never taps", inst.selected == -1 and inst._touches.is_empty() and not inst.dragging)
	# pinch in = zoom out
	reset_cam(0.0, 0.72, 12.0)
	inst._unhandled_input(touch(0, Vector2(400, 360), true))
	inst._unhandled_input(touch(1, Vector2(800, 360), true))
	inst._unhandled_input(drag(1, Vector2(600, 360), Vector2(-200, 0))) # 400->200px
	check("pinch together zooms out by ratio", absf(inst.distance - 24.0) < 0.01, "dist=%.3f" % inst.distance)
	inst._unhandled_input(touch(1, Vector2(600, 360), false))
	inst._unhandled_input(touch(0, Vector2(400, 360), false))
	# third finger re-baseline
	reset_cam(0.0, 0.72, 20.0)
	inst._unhandled_input(touch(0, Vector2(400, 360), true))
	inst._unhandled_input(touch(1, Vector2(600, 360), true))
	inst._unhandled_input(touch(2, Vector2(900, 360), true))
	inst._unhandled_input(touch(1, Vector2(600, 360), false)) # pair becomes 0+2 (500px)
	var d_before_third: float = inst.distance
	inst._unhandled_input(drag(2, Vector2(1000, 360), Vector2(100, 0))) # 500->600
	check("third-finger re-baseline no jump, ratio zoom",
		absf(inst.distance - d_before_third * 500.0 / 600.0) < 0.01, "dist=%.3f" % inst.distance)
	inst._unhandled_input(touch(2, Vector2(1000, 360), false))
	inst._unhandled_input(touch(0, Vector2(400, 360), false))
	# tap selects a piece (real square picking through touch path)
	reset_cam(0.0, 0.72, 23.6)
	await process_frame
	var tap_pos: Vector2 = inst.camera.unproject_position(inst.sq_to_pos(12) + Vector3(0, 0.6, 0))
	inst._unhandled_input(touch(0, tap_pos, true))
	inst._unhandled_input(touch(0, tap_pos, false))
	check("touch tap selects e2 pawn", inst.selected == 12, "selected=%d tap=%s" % [inst.selected, str(tap_pos)])
	# mouse path still works; mouse ignored while a finger is down
	reset_cam(0.0, 0.72, 24.0)
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_WHEEL_UP
	mb.pressed = true
	inst._unhandled_input(mb)
	check("mouse wheel zooms", absf(inst.distance - 22.4) < 0.01, "dist=%.2f" % inst.distance)
	inst._unhandled_input(touch(0, Vector2(10, 10), true))
	var mb2 := InputEventMouseButton.new()
	mb2.button_index = MOUSE_BUTTON_LEFT
	mb2.pressed = true
	mb2.position = Vector2(600, 360)
	inst._unhandled_input(mb2)
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(120, 0)
	mm.position = Vector2(720, 360)
	inst._unhandled_input(mm)
	check("mouse ignored while finger down", absf(inst.yaw) < 0.001, "yaw=%.3f" % inst.yaw)
	inst._unhandled_input(touch(0, Vector2(10, 10), false))
	# emulation settings: no double delivery
	check("touch/mouse emulation disabled",
		ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch") == false
		and ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse") == false)
	# HUD button consumes its own touch (never reaches _unhandled_input)
	reset_cam(0.0, 0.72, 24.0)
	inst.hud.visible = true
	await create_timer(0.2).timeout
	var btn: Button = inst.cam_toggle
	var centre: Vector2 = btn.get_global_rect().get_center()
	var expanded_before: bool = inst.cam_expanded
	root.push_input(touch(0, centre, true))
	await process_frame
	root.push_input(touch(0, centre, false))
	await create_timer(0.2).timeout
	check("HUD button consumes touch", inst.cam_expanded != expanded_before and inst._touches.is_empty()
		and absf(inst.distance - 24.0) < 0.001,
		"expanded %s->%s touches=%d" % [str(expanded_before), str(inst.cam_expanded), inst._touches.size()])
	root.push_input(touch(0, centre, true))
	await process_frame
	root.push_input(touch(0, centre, false))
	await create_timer(0.2).timeout

	# ---------- tour / showcase / select + pinch there ----------
	inst._show_arena_tour()
	await create_timer(1.2).timeout
	check("tour framing intact", inst.tour_active and absf(inst.pitch - inst.TOUR_PITCH) < 0.03
		and inst.cam_target.distance_to(Vector3(0, inst.TOUR_LOOK_Y, 0)) < 0.05,
		"pitch=%.3f target=%s" % [inst.pitch, str(inst.cam_target)])
	var tour_dist: float = inst.distance
	inst._unhandled_input(touch(0, Vector2(500, 360), true))
	inst._unhandled_input(touch(1, Vector2(700, 360), true))
	inst._unhandled_input(drag(1, Vector2(900, 360), Vector2(200, 0))) # 200->400
	check("pinch works in tour", absf(inst.distance - tour_dist * 0.5) < 0.05,
		"%.2f->%.2f" % [tour_dist, inst.distance])
	inst._unhandled_input(touch(1, Vector2(900, 360), false))
	inst._unhandled_input(touch(0, Vector2(500, 360), false))
	inst._hide_arena_tour()
	await create_timer(1.0).timeout
	inst._show_showcase()
	await create_timer(1.0).timeout
	check("showcase framing intact", inst.showcase_active and absf(inst.pitch - 0.38) < 0.03
		and absf(inst.distance - 22.0) < 0.1 and inst.cam_target.distance_to(Vector3(0, 0.7, 0)) < 0.05,
		"pitch=%.3f dist=%.2f" % [inst.pitch, inst.distance])
	var show_dist: float = inst.distance
	inst._unhandled_input(touch(0, Vector2(500, 360), true))
	inst._unhandled_input(touch(1, Vector2(700, 360), true))
	inst._unhandled_input(drag(1, Vector2(600, 360), Vector2(-100, 0))) # 200->100
	check("pinch works in showcase", absf(inst.distance - show_dist * 2.0) < 0.1,
		"%.2f->%.2f" % [show_dist, inst.distance])
	inst._unhandled_input(touch(1, Vector2(600, 360), false))
	inst._unhandled_input(touch(0, Vector2(500, 360), false))
	inst._hide_showcase()
	await create_timer(1.0).timeout
	inst._show_arena_select()
	await create_timer(1.0).timeout
	inst._select_arena(5)
	await create_timer(0.6).timeout
	check("arena select intact", inst.arena_select_panel.visible and inst.arena_id == 5
		and absf(inst.pitch - inst.TOUR_PITCH) < 0.05, "pitch=%.3f" % inst.pitch)
	inst._hide_arena_select()
	inst._select_arena(0)
	inst._save_settings()
	await create_timer(0.9).timeout
	# cam reset recentres the look target
	inst.cam_target = Vector3(5, 2, -5)
	inst.cam_reset()
	await create_timer(0.9).timeout
	check("cam reset recentres target", inst.cam_target.distance_to(Vector3(0, 0.7, 0)) < 0.05,
		str(inst.cam_target))

	print("MASTER CAMERA RESULT passed=", passed, " failed=", failed)
	quit(1 if failed > 0 else 0)
