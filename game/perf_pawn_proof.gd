extends SceneTree
## Pawn-proof performance probe (dev environment only): idle frame times,
## node count, and frame times during real spear + sword pawn captures.
## Same script run before/after the proof change. Excluded from export.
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

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	inst._start_game("pass")
	await create_timer(0.8).timeout
	inst.auto_orbit = false
	print("PERF nodes=", inst.get_tree().get_node_count(),
		" vp_renders=", inst.vp_render_requests)
	samples.clear(); proc_samples.clear(); sampling = true
	await create_timer(5.0).timeout
	sampling = false
	stats("idle_5s")
	# spear capture: b4 a5 bxa5 (light spear pawn file b)
	await play_one(9, 25)
	await play_one(48, 32)
	samples.clear(); proc_samples.clear(); sampling = true
	var t0 := Time.get_ticks_msec()
	await play_one(25, 32)
	sampling = false
	print("PERF spear_capture_wall_ms=", Time.get_ticks_msec() - t0)
	stats("spear_capture")
	# sword capture in a fresh game: a4 b5 axb5 (light sword pawn file a)
	inst._start_game("pass")
	await create_timer(0.8).timeout
	inst.auto_orbit = false
	await play_one(8, 24)
	await play_one(49, 33)
	samples.clear(); proc_samples.clear(); sampling = true
	t0 = Time.get_ticks_msec()
	await play_one(24, 33)
	sampling = false
	print("PERF sword_capture_wall_ms=", Time.get_ticks_msec() - t0)
	stats("sword_capture")
	print("PERF nodes_after=", inst.get_tree().get_node_count(),
		" vp_renders=", inst.vp_render_requests)
	print("PERF PAWN PROOF DONE")
	quit()
