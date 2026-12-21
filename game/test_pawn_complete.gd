extends SceneTree
## Pawn-complete automated tests: real captures by crossbow/axe/dagger/
## mace/halberd pawns (both factions), scene order (prep -> attack/
## projectile -> impact -> victim removal -> attacker advance), staying
## on the square before release/dash, victim falling at impact, bow pawn
## untouched, edge framing. Excluded from export.
var inst
var passed := 0
var failed := 0

const RELEASE_EVENTS = ["crossbow_release", "axe_chop", "dagger_dash",
	"mace_slam", "halberd_thrust", "spear_release", "sword_dash"]
const IMPACT_EVENTS = ["crossbow_impact", "axe_impact", "dagger_impact",
	"mace_impact", "halberd_impact", "spear_impact", "sword_impact"]
const RECOVER_EVENTS = ["crossbow_recover", "axe_recover", "dagger_recover",
	"mace_recover", "halberd_recover", "spear_catch", "sword_recover"]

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
		"victim_down_at_recover": false, "sprites_at_advance": -1,
		"victim_alive_at_strike2": false}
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
			if e.ev in RELEASE_EVENTS:
				released = true
			if e.ev in IMPACT_EVENTS:
				impacted = true
			if e.ev == "dagger_strike2" and is_instance_valid(victim):
				samples.victim_alive_at_strike2 = true
		if not released:
			samples.max_dev_before_release = maxf(samples.max_dev_before_release,
				attacker.position.distance_to(origin))
		if inst.projectile_in_flight:
			samples.saw_projectile = true
		if impacted and is_instance_valid(victim) \
				and not samples.victim_alive_at_impact:
			samples.victim_alive_at_impact = true
		var victim_down: bool = not is_instance_valid(victim) \
			or victim.rotation.x < -0.45
		for e in evs:
			if e.ev in RECOVER_EVENTS and victim_down:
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
	if inst.arena_id != 0:
		inst.arena_id = 0
		inst._rebuild_arena()
	inst._start_game("pass")
	await create_timer(0.7).timeout
	inst.auto_orbit = false
	inst.yaw = 0.35
	inst.pitch = 0.55
	inst.distance = 20.0
	inst.camera.fov = 46.0

## One light capture with the full assertion set.
func light_case(label: String, setup: Array, cap: Array, order: Array,
		board_sq: int, far_min: float) -> Dictionary:
	await fresh_game()
	for mv in setup:
		await play_one(mv[0], mv[1])
	var s := await sampled_capture(cap[0], cap[1])
	var ev: Array = s.events
	check(label + " event order", order_ok(ev, order),
		str(ev.map(func(e): return e.ev)))
	check(label + " stayed on own square before release/dash",
		s.max_dev_before_release < 0.40, "dev=%.3f" % s.max_dev_before_release)
	check(label + " victim alive at impact, removed after",
		s.victim_alive_at_impact)
	check(label + " attacker still far from target when victim removed",
		s.attacker_far_at_victim_free > far_min,
		"dist=%.2f" % s.attacker_far_at_victim_free)
	check(label + " attacker ends on capture square",
		is_instance_valid(s.attacker)
		and s.attacker.position.distance_to(s.target) < 0.05
		and inst.engine.board[board_sq] == 1
		and inst.piece_nodes.get(board_sq) == s.attacker)
	check(label + " duel framed on screen", s.screen_ok)
	check(label + " attacker back to idle",
		s.attacker.get_meta("anim_state", "") == "idle")
	check(label + " victim falling/down/gone by recover",
		s.victim_down_at_recover)
	check(label + " no overlay sprite left at advance",
		s.sprites_at_advance >= 0 and s.sprites_at_advance <= 1,
		"sprites=%d" % s.sprites_at_advance)
	check(label + " advance after recover in event order",
		order_ok(ev, [order[order.size() - 1], "advance"]))
	return s

func shadow_case(label: String, setup: Array, cap: Array, order: Array,
		board_sq: int) -> void:
	await fresh_game()
	for mv in setup:
		await play_one(mv[0], mv[1])
	var s := await sampled_capture(cap[0], cap[1])
	check(label + " event order", order_ok(s.events, order),
		str(s.events.map(func(e): return e.ev)))
	check(label + " ends on capture square",
		is_instance_valid(s.attacker)
		and s.attacker.position.distance_to(s.target) < 0.05
		and inst.engine.board[board_sq] == -1)
	check(label + " victim falling/down/gone by recover",
		s.victim_down_at_recover)

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout

	# ---- assets + profile structure ----
	for kind in ["light_crossbow", "shadow_crossbow", "light_axe",
			"shadow_axe", "light_dagger", "shadow_dagger", "light_mace",
			"shadow_mace", "light_halberd", "shadow_halberd"]:
		var ok := true
		for i in range(1, 5):
			if not ResourceLoader.exists(
					"res://assets/pawn_complete/%s_%d.png" % [kind, i]):
				ok = false
		check("pose assets " + kind, ok)
	for arc in ["axe_arc_light", "axe_arc_shadow", "dagger_arc_light",
			"dagger_arc_shadow", "mace_arc_light", "mace_arc_shadow"]:
		check("arc asset " + arc,
			ResourceLoader.exists("res://assets/pawn_complete/%s.png" % arc))
	var AP = inst.AP
	check("crossbow ranged bolt", AP.is_ranged("crossbow")
		and AP.projectile_for("crossbow").get("kind", "") == "bolt")
	check("bow still ranged arrow (untouched)", AP.is_ranged("bow")
		and AP.projectile_for("bow").get("kind", "") == "arrow")
	check("halberd not ranged (never thrown)", not AP.is_ranged("halberd"))
	for profile in ["axe", "fast", "crossbow", "mace", "halberd"]:
		var seq: Array = AP.attack_sequence(profile)
		check("fallback sequence " + profile + " staged", seq.size() >= 4,
			"steps=%d" % seq.size())

	# ---- light crossbow: f4 e5 fxe5 ----
	var s := await light_case("crossbow", [[13, 29], [52, 36]], [29, 36],
		["crossbow_load", "crossbow_draw", "crossbow_aim",
			"crossbow_release", "crossbow_flight_mid", "crossbow_impact",
			"crossbow_recover"], 36, 1.2)
	check("crossbow bolt flew from own square", s.saw_projectile
		and inst.last_projectile_kind == "bolt",
		"kind=" + inst.last_projectile_kind)
	check("crossbow detailed bolt parts>=15 (12 model + 3 trail)",
		inst.last_projectile_parts >= 15,
		"parts=%d" % inst.last_projectile_parts)

	# ---- light axe: c4 d5 cxd5 ----
	s = await light_case("axe", [[10, 26], [51, 35]], [26, 35],
		["axe_grip", "axe_raise", "axe_hold", "axe_chop", "axe_impact",
			"axe_follow", "axe_recover"], 35, 0.55)
	check("axe dashed into strike range", s.min_dist_to_victim < 1.35,
		"min_dist=%.2f" % s.min_dist_to_victim)
	check("axe arc spawned", int(inst.proof_last.get("arc_parts", 0)) >= 2)

	# ---- light dagger: e4 d5 exd5 ----
	s = await light_case("dagger", [[12, 28], [51, 35]], [28, 35],
		["dagger_crouch", "dagger_dash", "dagger_strike1", "dagger_strike2",
			"dagger_strike3", "dagger_impact", "dagger_recover"], 35, 0.55)
	check("dagger victim alive through strike2 (falls only at final)",
		s.victim_alive_at_strike2)
	check("dagger closed to strike range", s.min_dist_to_victim < 1.30,
		"min_dist=%.2f" % s.min_dist_to_victim)

	# ---- light mace: g4 f5 gxf5 ----
	s = await light_case("mace", [[14, 30], [53, 37]], [30, 37],
		["mace_crouch", "mace_windup", "mace_slam", "mace_impact",
			"mace_recover"], 37, 0.55)
	check("mace dashed into slam range", s.min_dist_to_victim < 1.40,
		"min_dist=%.2f" % s.min_dist_to_victim)
	check("mace arc spawned", int(inst.proof_last.get("arc_parts", 0)) >= 2)

	# ---- light halberd: h4 g5 hxg5 (edge file framing) ----
	s = await light_case("halberd", [[15, 31], [54, 38]], [31, 38],
		["halberd_brace", "halberd_pull", "halberd_thrust",
			"halberd_impact", "halberd_recoil", "halberd_recover"], 38, 1.2)
	check("halberd struck from long reach (min dist > 1.30)",
		s.min_dist_to_victim > 1.30 and s.min_dist_to_victim < 2.10,
		"min_dist=%.2f" % s.min_dist_to_victim)
	check("halberd threw no projectile", not s.saw_projectile)

	# ---- shadow captures ----
	await shadow_case("shadow crossbow", [[12, 28], [53, 37], [8, 16]], [37, 28],
		["crossbow_load", "crossbow_draw", "crossbow_aim",
			"crossbow_release", "crossbow_impact", "crossbow_recover"], 28)
	check("shadow crossbow bolt kind", inst.last_projectile_kind == "bolt")
	await shadow_case("shadow axe", [[11, 27], [50, 34], [8, 16]], [34, 27],
		["axe_grip", "axe_raise", "axe_chop", "axe_impact", "axe_recover"], 27)
	await shadow_case("shadow dagger", [[11, 27], [52, 36], [8, 16]], [36, 27],
		["dagger_crouch", "dagger_strike1", "dagger_strike2",
			"dagger_strike3", "dagger_impact", "dagger_recover"], 27)
	await shadow_case("shadow mace", [[13, 29], [54, 38], [8, 16]], [38, 29],
		["mace_crouch", "mace_windup", "mace_slam", "mace_impact",
			"mace_recover"], 29)
	await shadow_case("shadow halberd", [[14, 30], [55, 39], [8, 16]], [39, 30],
		["halberd_brace", "halberd_pull", "halberd_thrust",
			"halberd_impact", "halberd_recover"], 30)

	# ---- bow pawn untouched: d4 e5 dxe5 still shoots an arrow ----
	await fresh_game()
	await play_one(11, 27)
	await play_one(52, 36)
	inst.proof_events.clear()
	inst.last_projectile_kind = ""
	await play_one(27, 36)
	check("bow pawn unchanged (arrow, no proof/complete events)",
		inst.last_projectile_kind == "arrow" and inst.proof_events.is_empty(),
		"kind=" + inst.last_projectile_kind)
	check("bow capture landed", inst.engine.board[36] == 1)

	print("PAWN COMPLETE RESULT passed=", passed, " failed=", failed)
	quit(1 if failed > 0 else 0)
