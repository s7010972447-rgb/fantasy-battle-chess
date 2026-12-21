extends SceneTree
## v3.2.0 dragon generalization + staged weapon animation tests.
## 8 arenas: expected sprite-dragon kind, flap frames cycle, breath,
## perch/takeoff, board-cylinder safety. Weapons: staged sequences run
## for real via _attack_animation, projectile kinds verified, poses
## inside safe limits, jump/turn/idle states vary. Excluded from export.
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

func step_dragon(d, seconds: float) -> void:
	for i in int(seconds / 0.05):
		d._process(0.05)

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.0).timeout
	inst._start_game("pass")
	await create_timer(0.6).timeout
	inst.hud.visible = false
	inst.auto_orbit = false
	var expect_kind = ["royal", "arcane", "fire", "royal",
		"frost", "fire", "nature", "sky"]
	for aid in 8:
		inst.arena_id = aid
		inst._rebuild_arena()
		await create_timer(0.35).timeout
		var d = inst.dragons[0]
		d.set_camera_azimuth(0.0)
		d.auto_perch = false
		var p1: Vector3 = d.global_position
		var prev: Vector3 = p1
		var path_len := 0.0
		var min_r := 999.0
		for i in 240:  # 12 s simulated flight
			d._process(0.05)
			var p: Vector3 = d.global_position
			path_len += p.distance_to(prev)
			prev = p
			min_r = minf(min_r, Vector2(p.x, p.z).length())
		var dbg: Dictionary = d.debug_state()
		check("arena %d %s sprite dragon kind=%s" % [aid, inst.ARENAS[aid].key, expect_kind[aid]],
			d.kind == expect_kind[aid] and inst.dragons.size() == (2 if aid == 7 else 1),
			"kind=%s dragons=%d" % [d.kind, inst.dragons.size()])
		check("arena %d dragon flies+flaps frames" % aid,
			path_len > 20.0
			and dbg.frames_seen.has("fly_up") and dbg.frames_seen.has("fly_mid")
			and dbg.frames_seen.has("fly_down"),
			"frames=%s path=%.1fm" % [str(dbg.frames_seen), path_len])
		check("arena %d dragon never crosses board cylinder" % aid,
			min_r >= 15.5, "min_radius=%.1f" % min_r)
		var b0: int = d.breaths
		d.breathe(1.2)
		check("arena %d dragon breath (%s) emits" % [aid, d.kind],
			d.breaths == b0 + 1 and d._breath_fx.emitting)
		step_dragon(d, 1.5)
		# perch + takeoff round trip
		d.set_flying(false)
		var guard := 0
		while d.state_name() != "perched" and guard < 400:
			d._process(0.05)
			guard += 1
		step_dragon(d, 2.0)  # settle into folded perch frame
		var perched_ok: bool = d.state_name() == "perched" and d.landings >= 1 \
			and d.debug_state().frames_seen.has("perch_down")
		d.set_flying(true)
		guard = 0
		while d.state_name() != "fly" and guard < 400:
			d._process(0.05)
			guard += 1
		check("arena %d dragon perches on landmark + takes off" % aid,
			perched_ok and d.state_name() == "fly" and d.takeoffs >= 1,
			"landings=%d takeoffs=%d" % [d.landings, d.takeoffs])

	# ---- staged weapon sequences: structure + safe limits ----
	var AP = inst.AP
	var staged = {"slash": 5, "spear": 5, "axe": 5, "bow": 5, "fast": 5,
		"crossbow": 4, "mace": 5, "halberd": 4, "magic": 4, "queen": 4,
		"king": 3, "lance": 3, "rook": 3}
	for profile in staged:
		var seq: Array = AP.attack_sequence(profile)
		var total := 0.0
		var limits_ok := true
		for step in seq:
			total += float(step.dur)
			var clamped: Dictionary = AP.clamp_pose(step.pose, "armored")
			for bn in step.pose:
				if absf(float(clamped.get(bn, 0.0))) > AP.limit_for(bn, "armored") + 0.001:
					limits_ok = false
		check("weapon %s staged steps>=%d" % [profile, staged[profile]],
			seq.size() >= staged[profile] and total > 0.5 and total < 2.2 and limits_ok,
			"steps=%d total=%.2fs" % [seq.size(), total])
	for profile in ["bow", "crossbow", "magic", "queen"]:
		var has_proj := false
		for step in AP.attack_sequence(profile):
			if not step.projectile.is_empty():
				has_proj = true
		check("ranged %s launches real projectile step" % profile, has_proj)

	# ---- states vary over phase (idle breathing/head, jump tuck, turn) ----
	for state in ["idle", "walk", "run", "victory", "cast", "jump", "turn"]:
		var a: Dictionary = AP.state_pose(state, 0.3, "armored")
		var b: Dictionary = AP.state_pose(state, 1.6, "armored")
		var diff := 0.0
		for bn in a:
			diff += absf(float(a[bn]) - float(b.get(bn, 0.0)))
		check("state %s pose animates over phase" % state, diff > 0.05,
			"diff=%.3f" % diff)

	# ---- real attack execution per profile (attacker returns to idle) ----
	inst.arena_id = 3
	inst._rebuild_arena()
	await create_timer(0.4).timeout
	inst._start_game("pass")
	await create_timer(0.5).timeout
	var attacker = inst.piece_nodes[12]  # e2 pawn node as test body
	var victim = inst.piece_nodes[52]    # e7 pawn node
	var base_pos: Vector3 = attacker.position
	for profile in ["slash", "axe", "spear", "fast", "mace", "halberd",
			"bow", "crossbow", "magic", "queen", "king", "lance", "rook"]:
		inst.last_projectile_kind = ""
		await inst._attack_animation(attacker, victim, profile, Color(0.9, 0.7, 0.3))
		var hist: Array = attacker.get_meta("state_history", [])
		var proj_ok := true
		if profile in ["bow", "crossbow", "magic", "queen"]:
			proj_ok = inst.last_projectile_kind != ""
		check("attack %s executes, returns idle" % profile,
			attacker.get_meta("anim_state", "") == "idle"
			and attacker.position.distance_to(base_pos) < 0.01 and proj_ok,
			"proj=%s hist_tail=%s" % [inst.last_projectile_kind,
				str(hist.slice(maxi(0, hist.size() - 3)))])
	print("DRAGON GENERALIZE RESULT passed=", passed, " failed=", failed)
	quit(1 if failed > 0 else 0)
