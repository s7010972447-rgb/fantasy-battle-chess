extends SceneTree
## Pawn-complete performance probe (dev environment only): idle frame
## times, node count, and frame times during real captures by the five
## newly animated pawns (crossbow/axe/dagger/mace/halberd). Same script
## run before/after the change. Excluded from export.
var inst
var sampling := false
var samples: Array = []
var proc_samples: Array = []

func _process(delta: float) -> bool:
	if sampling:
		samples.append(delta * 1000.0)
		proc_samples.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	return false

func stats(label: String) -> void:
	if samples.is_empty():
		print("PERF ", label, " no samples")
		return
	var s := samples.duplicate()
	s.sort()
	var total := 0.0
	for v in s: total += v
	var ptotal := 0.0
	var pmax := 0.0
	for v in proc_samples:
		ptotal += v
		pmax = maxf(pmax, v)
	print("PERF %s frames=%d avg_ms=%.3f p50_ms=%.3f p95_ms=%.3f max_ms=%.3f proc_avg_ms=%.3f proc_max_ms=%.3f" % [
		label, s.size(), total / s.size(), s[s.size() / 2],
		s[int(s.size() * 0.95)], s[s.size() - 1],
		ptotal / maxi(1, proc_samples.size()), pmax])

func play_one(from_sq: int, to_sq: int) -> void:
	for m in inst.engine.legal_moves():
		if m.from == from_sq and m.to == to_sq:
			await inst._execute_move(m)
			return
	print("PERF MOVE NOT FOUND ", from_sq, "->", to_sq)

func fresh() -> void:
	if inst.arena_id != 0:
		inst.arena_id = 0
		inst._rebuild_arena()
	inst._start_game("pass")
	await create_timer(0.8).timeout
	inst.auto_orbit = false

func measured(label: String, setup: Array, cap: Array) -> void:
	await fresh()
	for mv in setup:
		await play_one(mv[0], mv[1])
	samples.clear(); proc_samples.clear(); sampling = true
	var t0 := Time.get_ticks_msec()
	await play_one(cap[0], cap[1])
	sampling = false
	print("PERF ", label, "_capture_wall_ms=", Time.get_ticks_msec() - t0)
	stats(label + "_capture")

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	await fresh()
	print("PERF nodes=", inst.get_tree().get_node_count(),
		" vp_renders=", inst.vp_render_requests)
	samples.clear(); proc_samples.clear(); sampling = true
	await create_timer(5.0).timeout
	sampling = false
	stats("idle_5s")
	# crossbow f4 e5 fxe5 ; axe c4 d5 cxd5 ; dagger e4 d5 exd5
	# mace g4 f5 gxf5 ; halberd h4 g5 hxg5
	await measured("crossbow", [[13, 29], [52, 36]], [29, 36])
	await measured("axe", [[10, 26], [51, 35]], [26, 35])
	await measured("dagger", [[12, 28], [51, 35]], [28, 35])
	await measured("mace", [[14, 30], [53, 37]], [30, 37])
	await measured("halberd", [[15, 31], [54, 38]], [31, 38])
	print("PERF nodes_after=", inst.get_tree().get_node_count(),
		" vp_renders=", inst.vp_render_requests)
	print("PERF PAWN COMPLETE DONE")
	quit()
