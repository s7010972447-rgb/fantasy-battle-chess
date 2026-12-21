extends SceneTree
## Pawn-complete keyframe screenshots from real captures (event-driven):
## crossbow/axe/dagger/mace/halberd close-ups. Excluded from export.
var inst
var out_dir := ""

const CASES = {
	"crossbow": {"setup": [[13, 29], [52, 36]], "cap": [29, 36]},
	"axe": {"setup": [[10, 26], [51, 35]], "cap": [26, 35]},
	"dagger": {"setup": [[12, 28], [51, 35]], "cap": [28, 35]},
	"mace": {"setup": [[14, 30], [53, 37]], "cap": [30, 37]},
	"halberd": {"setup": [[15, 31], [54, 38]], "cap": [31, 38]},
}

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out_dir + name + ".png")
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height())

func play_one(from_sq: int, to_sq: int) -> void:
	for m in inst.engine.legal_moves():
		if m.from == from_sq and m.to == to_sq:
			await inst._execute_move(m)
			return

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
	inst.hud.visible = true
	inst.menu_panel.visible = false

func capture_shots(case_name: String) -> void:
	var c: Dictionary = CASES[case_name]
	await fresh_game()
	for mv in c.setup:
		await play_one(mv[0], mv[1])
	var move = null
	for m in inst.engine.legal_moves():
		if m.from == c.cap[0] and m.to == c.cap[1]:
			move = m
	inst.proof_events.clear()
	# slow-motion evidence capture: software rendering runs at a few fps,
	# so at full speed an event shot lands phases late.
	Engine.time_scale = 0.30
	inst._execute_move.call_deferred(move)
	var wait_guard := 0
	while not inst.busy and wait_guard < 240:
		wait_guard += 1
		await process_frame
	var seen := {}
	while inst.busy:
		await process_frame
		if Engine.time_scale == 1.0: # hit-stop restored it; re-apply
			Engine.time_scale = 0.30
		for e in inst.proof_events:
			if not seen.has(e.ev):
				seen[e.ev] = true
				# real close-up on the two fighters from the first
				# prep frame onward (duel target kept, pushed in)
				inst.distance = 5.4
				inst.pitch = 0.36
				await shot(case_name + "_close_" + e.ev)
	Engine.time_scale = 1.0
	await create_timer(0.4).timeout
	await shot(case_name + "_close_settled")

func _init() -> void:
	out_dir = ProjectSettings.globalize_path("res://") + \
		"../tools-pawn-complete/evidence/shots/"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	var args := OS.get_cmdline_user_args()
	var only: String = args[0] if args.size() > 0 else ""
	for case_name in CASES:
		if only == "" or only == case_name:
			await capture_shots(case_name)
	print("CAPTURE PAWN COMPLETE DONE")
	quit()
