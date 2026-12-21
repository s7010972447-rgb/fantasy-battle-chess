extends SceneTree
## Perf-after measurement, same method as tools-ultimate/perf-before.md:
## headless, pass match, 32 pieces idle, 180 frames — per arena.
## Excluded from APK export.
func count_nodes(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += count_nodes(ch)
	return c

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.0).timeout
	inst._start_game("pass")
	await create_timer(0.8).timeout
	for aid in 8:
		inst.arena_id = aid
		inst._rebuild_arena()
		await create_timer(0.6).timeout
		var nodes := count_nodes(inst)
		var vp0: int = inst.vp_render_requests
		var t0 := Time.get_ticks_msec()
		for i in 180:
			await process_frame
		var ms := Time.get_ticks_msec() - t0
		print("PERF arena=%d key=%s nodes=%d ms=%d ms_per_frame=%.1f vp_requests=%d pieces=%d" % [
			aid, inst.ARENAS[aid].key, nodes, ms, float(ms) / 180.0,
			inst.vp_render_requests - vp0, inst.piece_nodes.size()])
	print("PERF DONE")
	quit()
