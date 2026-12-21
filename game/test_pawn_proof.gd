extends SceneTree
## Pawn-proof automated tests: real spear-throw + sword-slash pawn captures
## (both factions), scene order (prep -> projectile/slash -> impact ->
## victim removal -> attacker advance), bow pawn untouched, edge framing.
## Excluded from export.
var inst
var passed := 0
var failed := 0

func check(name: String, cond: bool, detail := "") -> void:
	if cond:
		passed += 1
		print("PASS ", name, " ", detail)
	else:
		failed += 1
		print("FAIL ", name, " ", detail)

func play_one(from_sq: int, to_sq: int) -> bool:
	for m in inst.engine.legal_moves():
		if m.from == from_sq and m.to == to_sq:
			await inst._execute_move(m)
			return true
	print("MOVE NOT FOUND ", from_sq, "->", to_sq)
	return false

## Run a capture while sampling attacker/victim/projectile every frame.
func sampled_capture(from_sq: int, to_sq: int) -> Dictionary:
	var attacker = inst.piece_nodes.get(from_sq)
	var victim = inst.piece_nodes.get(to_sq)
	var origin: Vector3 = attacker.position
	var target: Vector3 = inst.sq_to_pos(to_sq)
	var move = null
	for m in inst.engine.legal_moves():
		if m.from == from_sq and m.to == to_sq:
			move = m
	var samples := {"max_dev_before_release": 0.0, "saw_projectile": false,
		"victim_alive_at_impact": false, "attacker_far_at_victim_free": 0.0,
		"screen_ok": true, "min_dist_to_victim": 99.0,
		"victim_down_at_catch": false, "victim_down_at_recover": false,
		"sprites_at_advance": -1}
	inst.proof_events.clear()
	inst._execute_move.call_deferred(move)
	var wait_guard := 0
	while not inst.busy and wait_guard < 120:
		wait_guard += 1
		await process_frame
	var victim_freed := false
	var guard := 0
	while inst.busy and guard < 3000:
		guard += 1
		await process_frame
		if not is_instance_valid(attacker):
			break
		var evs: Array = inst.proof_events
		var released := false
		var impacted := false
		for e in evs:
			if e.ev in ["spear_release", "sword_dash"]:
				released = true
			if e.ev in ["spear_impact", "sword_impact"]:
				impacted = true
		if not released:
			samples.max_dev_before_release = maxf(samples.max_dev_before_release,
				attacker.position.distance_to(origin))
		if inst.projectile_in_flight:
			samples.saw_projectile = true
		if impacted and is_instance_valid(victim) and not samples.victim_alive_at_impact:
			samples.victim_alive_at_impact = true
		# victim must be falling/down/gone by catch (spear) and by recover
		# (sword) - never standing alive after the impact
		var victim_down: bool = not is_instance_valid(victim) \
			or victim.rotation.x < -0.45
		for e in evs:
			if e.ev == "spear_catch" and victim_down:
				samples.victim_down_at_catch = true
			if e.ev == "sword_recover" and victim_down:
				samples.victim_down_at_recover = true
			if e.ev == "advance" and samples.sprites_at_advance < 0:
				var n_sprites := 0
				for ch in attacker.get_children():
					if ch is Sprite3D:
						n_sprites += 1
				samples.sprites_at_advance = n_sprites
		if is_instance_valid(victim):
			samples.min_dist_to_victim = minf(samples.min_dist_to_victim,
				attacker.position.distance_to(victim.position))
			# edge framing: both fighters inside the viewport (with margin)
			if inst.camera and guard > 40:
				var vp := root.get_visible_rect().size
				for p in [attacker.position + Vector3(0, 1.0, 0),
						victim.position + Vector3(0, 1.0, 0)]:
					if inst.camera.is_position_behind(p):
						samples.screen_ok = false
					else:
						var sp: Vector2 = inst.camera.unproject_position(p)
						if sp.x < vp.x * 0.02 or sp.x > vp.x * 0.98 \
								or sp.y < vp.y * 0.02 or sp.y > vp.y * 0.98:
							samples.screen_ok = false
		elif not victim_freed:
			victim_freed = true
			samples.attacker_far_at_victim_free = \
				attacker.position.distance_to(target)
	samples["events"] = inst.proof_events.duplicate()
	samples["attacker"] = attacker
	samples["origin"] = origin
	samples["target"] = target
	return samples

func ev_index(events: Array, name: String) -> int:
	for i in events.size():
		if events[i].ev == name:
			return i
	return -1

func order_ok(events: Array, names: Array) -> bool:
	var last := -1
	for n in names:
		var i := ev_index(events, n)
		if i <= last:
			return false
		last = i
	return true

func fresh_game() -> void:
	inst._start_game("pass")
	await create_timer(0.7).timeout
	inst.auto_orbit = false
	inst.yaw = 0.35
	inst.pitch = 0.55
	inst.distance = 20.0
	inst.camera.fov = 46.0

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout

	# ---- assets + profile structure ----
	for kind in ["light_spear", "shadow_spear", "light_sword", "shadow_sword"]:
		for i in range(1, 5):
			var p := "res://assets/pawn_proof/%s_%d.png" % [kind, i]
			check("pose asset %s_%d" % [kind, i], ResourceLoader.exists(p))
	for arc in ["slash_arc_light", "slash_arc_shadow"]:
		check("arc asset " + arc,
			ResourceLoader.exists("res://assets/pawn_proof/%s.png" % arc))
	var AP = inst.AP
	check("spear is ranged (throws from own square)", AP.is_ranged("spear"))
	check("spear projectile spec thrown_spear",
		AP.projectile_for("spear").get("kind", "") == "thrown_spear")
	check("bow still ranged arrow", AP.is_ranged("bow")
		and AP.projectile_for("bow").get("kind", "") == "arrow")
	for profile in ["spear", "slash"]:
		var seq: Array = AP.attack_sequence(profile)
		var total := 0.0
		for step in seq: total += float(step.dur)
		check("sequence %s staged" % profile,
			seq.size() >= 5 and total > 0.5 and total < 2.4,
			"steps=%d total=%.2f" % [seq.size(), total])

	# ---- light spear: b4 a5 bxa5 ----
	await fresh_game()
	await play_one(9, 25)
	await play_one(48, 32)
	var s := await sampled_capture(25, 32)
	var ev: Array = s.events
	check("spear event order raise<coil<release<flight<impact<return<catch",
		order_ok(ev, ["spear_raise", "spear_coil", "spear_release",
			"spear_flight_mid", "spear_impact", "spear_return_start",
			"spear_catch"]), str(ev.map(func(e): return e.ev)))
	check("spear stayed on own square before release",
		s.max_dev_before_release < 0.40, "dev=%.3f" % s.max_dev_before_release)
	check("spear projectile flew", s.saw_projectile
		and inst.last_projectile_kind == "thrown_spear",
		"kind=" + inst.last_projectile_kind)
	check("spear detailed parts>=15 (12 model + 3 trail, no gold ball)",
		inst.last_projectile_parts >= 15,
		"parts=%d" % inst.last_projectile_parts)
	check("victim alive at spear impact, removed after",
		s.victim_alive_at_impact)
	check("attacker still far from target when victim removed",
		s.attacker_far_at_victim_free > 1.2,
		"dist=%.2f" % s.attacker_far_at_victim_free)
	check("spear attacker ends on capture square",
		is_instance_valid(s.attacker)
		and s.attacker.position.distance_to(s.target) < 0.05
		and inst.engine.board[32] == 1 and inst.piece_nodes.get(32) == s.attacker)
	check("spear edge duel framed on screen", s.screen_ok)
	check("spear attacker back to idle",
		s.attacker.get_meta("anim_state", "") == "idle")
	check("victim falling/down/gone by spear catch (not standing alive)",
		s.victim_down_at_catch)
	check("no ghost/overlay sprite left at spear advance",
		s.sprites_at_advance >= 0 and s.sprites_at_advance <= 1,
		"sprites=%d" % s.sprites_at_advance)
	check("spear advance after catch in event order",
		order_ok(ev, ["spear_catch", "advance"]))

	# ---- light sword: a4 b5 axb5 ----
	await fresh_game()
	await play_one(8, 24)
	await play_one(49, 33)
	s = await sampled_capture(24, 33)
	ev = s.events
	check("sword event order raise<coil<dash<slash<impact<follow<recover",
		order_ok(ev, ["sword_raise", "sword_coil", "sword_dash",
			"sword_slash", "sword_impact", "sword_follow", "sword_recover"]),
		str(ev.map(func(e): return e.ev)))
	check("sword stayed put during raise/coil",
		s.max_dev_before_release < 0.40, "dev=%.3f" % s.max_dev_before_release)
	check("sword dashed into strike range", s.min_dist_to_victim < 1.35,
		"min_dist=%.2f" % s.min_dist_to_victim)
	check("slash arc spawned", ev_index(ev, "sword_slash") >= 0
		and int(inst.proof_last.get("arc_parts", 0)) >= 2,
		"arc_parts=%s" % str(inst.proof_last.get("arc_parts", 0)))
	check("victim alive at sword impact, removed after",
		s.victim_alive_at_impact)
	check("sword attacker still far from target when victim removed",
		s.attacker_far_at_victim_free > 0.55,
		"dist=%.2f" % s.attacker_far_at_victim_free)
	check("sword attacker ends on capture square",
		is_instance_valid(s.attacker)
		and s.attacker.position.distance_to(s.target) < 0.05
		and inst.engine.board[33] == 1 and inst.piece_nodes.get(33) == s.attacker)
	check("sword edge duel framed on screen", s.screen_ok)
	check("sword attacker back to idle",
		s.attacker.get_meta("anim_state", "") == "idle")
	check("victim falling/down/gone by sword recover (not standing alive)",
		s.victim_down_at_recover)
	check("no ghost/overlay sprite left at sword advance",
		s.sprites_at_advance >= 0 and s.sprites_at_advance <= 1,
		"sprites=%d" % s.sprites_at_advance)
	check("sword advance after recover in event order",
		order_ok(ev, ["sword_recover", "advance"]))

	# ---- shadow spear: a3 b5 a4 bxa4 ----
	await fresh_game()
	await play_one(8, 16)
	await play_one(49, 33)
	await play_one(16, 24)
	s = await sampled_capture(33, 24)
	ev = s.events
	check("shadow spear throw order + catch",
		order_ok(ev, ["spear_raise", "spear_coil", "spear_release",
			"spear_impact", "spear_catch"])
		and inst.last_projectile_kind == "thrown_spear")
	check("shadow spear ends on capture square",
		is_instance_valid(s.attacker)
		and s.attacker.position.distance_to(s.target) < 0.05
		and inst.engine.board[24] == -1)

	# ---- shadow sword: b3 a5 b4 axb4 ----
	await fresh_game()
	await play_one(9, 17)
	await play_one(48, 32)
	await play_one(17, 25)
	s = await sampled_capture(32, 25)
	ev = s.events
	check("shadow sword slash order",
		order_ok(ev, ["sword_raise", "sword_coil", "sword_dash",
			"sword_slash", "sword_impact", "sword_recover"]))
	check("shadow sword ends on capture square",
		is_instance_valid(s.attacker)
		and s.attacker.position.distance_to(s.target) < 0.05
		and inst.engine.board[25] == -1)

	# ---- bow pawn untouched: d4 e5 dxe5 still shoots an arrow ----
	await fresh_game()
	await play_one(11, 27)
	await play_one(52, 36)
	inst.proof_events.clear()
	inst.last_projectile_kind = ""
	await play_one(27, 36)
	check("bow pawn unchanged (arrow, no proof events)",
		inst.last_projectile_kind == "arrow" and inst.proof_events.is_empty(),
		"kind=" + inst.last_projectile_kind)
	check("bow capture landed", inst.engine.board[36] == 1)

	print("PAWN PROOF RESULT passed=", passed, " failed=", failed)
	quit(1 if failed > 0 else 0)
