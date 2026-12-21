extends SceneTree
## Epic-upgrade performance probe (dev environment only): idle frame
## times, node count, frame times + wall time during real captures by
## knight/queen/rook. Same script run before/after the epic change.
## Excluded from export.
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

func run_case(label: String, setup: Array, cap: Array) -> void:
	inst._start_game("pass")
	await create_timer(0.4).timeout
	inst.auto_orbit = false
	for mv in setup:
		await play_one(mv[0], mv[1])
	samples.clear()
	proc_samples.clear()
	sampling = true
	var t0 := Time.get_ticks_msec()
	await play_one(cap[0], cap[1])
	var wall := Time.get_ticks_msec() - t0
	sampling = false
	stats(label)
	print("PERF ", label, " capture_wall_ms=", wall)

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	if inst.has_method("_epic_skip_intro"):
		inst._epic_skip_intro()
	inst._start_game("pass")
	await create_timer(0.5).timeout
	inst.auto_orbit = false
	samples.clear()
	proc_samples.clear()
	sampling = true
	await create_timer(2.0).timeout
	sampling = false
	stats("idle_match")
	var nodes := 0
	var stack: Array = [inst]
	while not stack.is_empty():
		var c = stack.pop_back()
		nodes += 1
		for ch in c.get_children():
			stack.append(ch)
	print("PERF node_count=", nodes)
	# knight capture: Nc3 d5 e4 dxe4 Nxe4
	await run_case("knight_capture", [[1, 18], [51, 35], [12, 28], [35, 28]], [18, 28])
	# queen capture: e4 d5 exd5 Qxd5
	await run_case("queen_capture", [[12, 28], [51, 35], [28, 35]], [59, 35])
	# rook capture: a4 b5 axb5 a6 bxa6 Rxa6
	await run_case("rook_capture", [[8, 24], [49, 33], [24, 33], [48, 40], [33, 40]], [56, 40])
	print("PERF EPIC DONE")
	quit()
