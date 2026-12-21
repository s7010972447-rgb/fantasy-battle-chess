extends SceneTree
## Phase-2 runtime tests: state machine on all 32, every character attack
## actually animated (bone/position motion sampled), layer extreme angles,
## arenas, real match capture, rapid-capture safety.
var passed := 0
var failed := 0
func check(name: String, cond: bool, extra: String = "") -> void:
	if cond:
		passed += 1
		print("PASS ", name, " ", extra)
	else:
		failed += 1
		print("FAIL ", name, " ", extra)

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.0).timeout
	inst._start_game("pass")
	await create_timer(1.0).timeout
	check("32 pieces", inst.piece_nodes.size() == 32)
	var idle_ct := 0
	var layer_ct := 0
	var grounded := 0
	var centered := 0
	for sq in inst.piece_nodes:
		var n = inst.piece_nodes[sq]
		if n.get_meta("anim_state") == "idle": idle_ct += 1
		if absf(n.position.y - 0.12) < 0.01: grounded += 1
		var expect = inst.sq_to_pos(sq)
		if Vector2(n.position.x, n.position.z).distance_to(Vector2(expect.x, expect.z)) < 0.01: centered += 1
		var skel = n.get_meta("viewport").get_child(0)
		var sprites := 0
		var stack: Array = [skel]
		while not stack.is_empty():
			var c = stack.pop_back()
			if c is Sprite2D: sprites += 1
			for ch in c.get_children(): stack.append(ch)
		if sprites == 9: layer_ct += 1
	check("all idle via state machine", idle_ct == 32, str(idle_ct))
	check("9 disjoint layers each", layer_ct == 32, str(layer_ct))
	check("grounded 32/32", grounded == 32, str(grounded))
	check("centered 32/32", centered == 32, str(centered))
	# arenas
	for aid in 3:
		inst.arena_id = aid
		inst._rebuild_arena()
		await create_timer(0.3).timeout
		check("arena %d builds" % aid, inst.arena_root.get_child_count() > 5, str(inst.arena_root.get_child_count()))
	inst.arena_id = 0
	inst._rebuild_arena()
	# real match with capture: e4 d5 Bc4 Nc6 Bxd5
	var seq = [[12, 28], [51, 35], [5, 26], [57, 42], [26, 35]]
	for mv in seq:
		var found = null
		for m in inst.engine.legal_moves():
			if m.from == mv[0] and m.to == mv[1]:
				found = m
				break
		if found == null:
			check("match move %s" % str(mv), false)
			break
		await inst._execute_move(found)
	check("match capture: 31 pieces", inst.piece_nodes.size() == 31, str(inst.piece_nodes.size()))
	var bishop = inst.piece_nodes.get(35)
	check("attacker bishop idle at d5", bishop != null and bishop.get_meta("anim_state") == "idle")
	if bishop:
		var hist: Array = bishop.get_meta("state_history")
		check("bishop history walk+attack+idle", hist.has("walk") and hist.has("attack") and hist[-1] == "idle", str(hist))
	# castling: rook profile must travel with the rook
	inst._start_game("pass")
	await create_timer(0.6).timeout
	for mv in [[12,28],[52,36],[6,21],[57,42],[5,26],[61,34],[4,6]]:
		var found2 = null
		for m in inst.engine.legal_moves():
			if m.from == mv[0] and m.to == mv[1]:
				found2 = m
				break
		if found2:
			await inst._execute_move(found2)
	check("castling rook profile at f1", inst.piece_profile.get(5, "") == "rook", str(inst.piece_profile.get(5, "")))
	check("castling rook node at f1 idle", inst.piece_nodes.has(5) and inst.piece_nodes[5].get_meta("anim_state") == "idle")
	# victim viewport keeps rendering through hit/death (fx registry)
	inst._start_game("pass")
	await create_timer(0.6).timeout
	for mv in [[12,28],[51,35],[5,26],[57,42]]:
		var f3 = null
		for m in inst.engine.legal_moves():
			if m.from == mv[0] and m.to == mv[1]:
				f3 = m
				break
		await inst._execute_move(f3)
	var cap = null
	for m in inst.engine.legal_moves():
		if m.from == 26 and m.to == 35:
			cap = m
			break
	var victim_node = inst.piece_nodes.get(35)
	var vp_before: int = inst.vp_render_requests
	var cap_done := [false]
	var saw_fx := [false]
	var saw_hit := [false]
	var cap_task = func():
		await inst._execute_move(cap)
		cap_done[0] = true
	cap_task.call()
	var guard2 := 0
	while not cap_done[0] and guard2 < 900:
		guard2 += 1
		if inst.fx_nodes.has(victim_node): saw_fx[0] = true
		if is_instance_valid(victim_node) and victim_node.get_meta("anim_state", "") in ["hit", "death"]: saw_hit[0] = true
		await process_frame
	check("victim in fx registry during capture", saw_fx[0])
	check("victim hit/death states reached", saw_hit[0])
	check("viewport renders during capture", inst.vp_render_requests > vp_before + 30, str(inst.vp_render_requests - vp_before))
	# rapid-capture safety: death is terminal
	var dummy = inst._spawn_piece(27, -1)
	inst._set_state(dummy, "hit")
	inst._set_state(dummy, "death")
	inst._set_state(dummy, "idle")
	inst._set_state(dummy, "walk")
	check("death terminal", dummy.get_meta("anim_state") == "death")
	dummy.queue_free()
	inst.piece_nodes.erase(27)
	await create_timer(0.2).timeout
	# every character attack, motion sampled during runtime
	var chars: Array = []
	for faction_sign in [1, -1]:
		for t in [6, 5, 3, 2, 4]:
			chars.append([faction_sign * t, 27])
		for f in 8:
			chars.append([faction_sign * 1, 24 + f])
	var atk_ok := 0
	for c in chars:
		var p: int = c[0]
		var sq: int = c[1]
		var attacker = inst._spawn_piece(sq, p)
		var victim = inst._spawn_piece(36, -sign(p))
		attacker.position = Vector3(-1.0, 0.12, 0)
		victim.position = Vector3(1.0, 0.12, 0)
		var profile: String = inst.piece_profile[sq]
		var label = ("light" if p > 0 else "shadow") + "_" + str(absi(p)) + "_" + profile
		var max_bone := 0.0
		var max_dev := 0.0
		var base_pos: Vector3 = attacker.position
		var done := [false]
		inst.proof_events.clear() # pawn-proof pose attacks: events, not bones
		# run attack as coroutine while sampling
		var task = func():
			await inst._attack_animation(attacker, victim, profile, Color(0.9, 0.75, 0.3))
			done[0] = true
		task.call()
		var guard := 0
		while not done[0] and guard < 600:
			guard += 1
			if is_instance_valid(attacker) and attacker.has_meta("bones"):
				var bb = attacker.get_meta("bones")
				for bn in ["shoulder_left", "shoulder_right", "torso", "head", "elbow_right"]:
					max_bone = maxf(max_bone, absf(bb[bn].rotation))
				max_dev = maxf(max_dev, attacker.position.distance_to(base_pos))
			await process_frame
		var hist2: Array = attacker.get_meta("state_history") if is_instance_valid(attacker) else []
		# Spear/sword pawns animate via pose frames + node motion + FX
		# (pawn proof); their evidence is proof events + position travel.
		var proof_ok = profile in ["spear", "slash"] \
			and inst.proof_events.size() >= 5 and max_dev > 0.15
		var ok = done[0] and (max_bone > 0.25 or proof_ok) and hist2.has("attack") and attacker.get_meta("anim_state") == "idle"
		if ok: atk_ok += 1
		check("attack " + label, ok, "max_bone=%.2f max_dev=%.2f proof_events=%d hist=%s" % [max_bone, max_dev, inst.proof_events.size(), str(hist2)])
		attacker.queue_free()
		# proof spear/sword victims are already removed by their fall
		# during the attack; freeing an invalid instance crashes Godot
		if is_instance_valid(victim):
			victim.queue_free()
		inst.piece_nodes.erase(sq)
		inst.piece_nodes.erase(36)
		await create_timer(0.05).timeout
	check("all 26 character attacks animated", atk_ok == 26, str(atk_ok) + "/26")
	# layer extreme angles: opaque coverage must not collapse
	for p in [6, -6, 5, 1]:
		var node = inst._spawn_piece(27, p)
		node.position = Vector3(0, 0.12, 0)
		await create_timer(0.4).timeout
		var vp = node.get_meta("viewport")
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var rest_img = vp.get_texture().get_image()
		var rest_ct := 0
		for y in range(0, rest_img.get_height(), 2):
			for x in range(0, rest_img.get_width(), 2):
				if rest_img.get_pixel(x, y).a > 0.1: rest_ct += 1
		inst._set_state(node, "attack") # stop idle tween
		var bb = node.get_meta("bones")
		for bn in bb:
			bb[bn].rotation = 0.9 if bn.hash() % 2 == 0 else -0.9
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var ext_img = vp.get_texture().get_image()
		var ext_ct := 0
		for y in range(0, ext_img.get_height(), 2):
			for x in range(0, ext_img.get_width(), 2):
				if ext_img.get_pixel(x, y).a > 0.1: ext_ct += 1
		check("layers extreme angles p=%d" % p, rest_ct > 1000 and ext_ct > rest_ct * 0.55, "rest=%d extreme=%d" % [rest_ct, ext_ct])
		node.queue_free()
		inst.piece_nodes.erase(27)
		await create_timer(0.1).timeout
	print("PHASE2 RESULT passed=", passed, " failed=", failed)
	quit(1 if failed > 0 else 0)
