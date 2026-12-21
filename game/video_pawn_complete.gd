extends SceneTree
## Pawn-complete evidence video choreography (Godot Movie Maker).
## User arg: all8 (all eight pawn captures, named on screen, file order
## a-h) or one of crossbow|axe|dagger|mace|halberd (close-up).
## Real pass-and-play match moves; setup moves run at 2.5x so the video
## is mostly the captures themselves, not camera framing / setup.
## Excluded from export.
var inst
var label: Label

const CASES = [
	{"key": "sword", "name": "1/8 جندي السيف — Sword Pawn",
		"setup": [[8, 24], [49, 33]], "cap": [24, 33]},
	{"key": "spear", "name": "2/8 جندي الرمح — Spear Pawn",
		"setup": [[9, 25], [48, 32]], "cap": [25, 32]},
	{"key": "axe", "name": "3/8 جندي الفأس — Axe Pawn",
		"setup": [[10, 26], [51, 35]], "cap": [26, 35]},
	{"key": "bow", "name": "4/8 حامل القوس — Bow Pawn",
		"setup": [[11, 27], [52, 36]], "cap": [27, 36]},
	{"key": "dagger", "name": "5/8 جندي الخنجر — Dagger Pawn",
		"setup": [[12, 28], [51, 35]], "cap": [28, 35]},
	{"key": "crossbow", "name": "6/8 جندي النشاب — Crossbow Pawn",
		"setup": [[13, 29], [52, 36]], "cap": [29, 36]},
	{"key": "mace", "name": "7/8 جندي الهراوة — Mace Pawn",
		"setup": [[14, 30], [53, 37]], "cap": [30, 37]},
	{"key": "halberd", "name": "8/8 جندي الرمح الطويل — Halberd Pawn",
		"setup": [[15, 31], [54, 38]], "cap": [31, 38]},
]

func play_one(from_sq: int, to_sq: int) -> void:
	for m in inst.engine.legal_moves():
		if m.from == from_sq and m.to == to_sq:
			await inst._execute_move(m)
			return
	print("VIDEO MOVE NOT FOUND ", from_sq, "->", to_sq)

func run_case(c: Dictionary, closeup: bool) -> void:
	if inst.arena_id != 0:
		inst.arena_id = 0
		inst._rebuild_arena()
	inst._start_game("pass")
	await create_timer(0.5).timeout
	inst.auto_orbit = false
	inst.yaw = 0.35
	inst.pitch = 0.55
	inst.distance = 20.0
	inst.camera.fov = 46.0
	inst.menu_panel.visible = false
	label.text = c.name
	Engine.time_scale = 2.5 # fast setup moves, captures at full speed
	for mv in c.setup:
		await play_one(mv[0], mv[1])
	Engine.time_scale = 1.0
	await create_timer(0.30).timeout
	inst.proof_events.clear()
	if closeup:
		_zoom_soon()
	print("VIDEO_CAPTURE_FRAME ", Engine.get_process_frames(), " ", c.key)
	await play_one(c.cap[0], c.cap[1])
	await create_timer(0.55).timeout
	print("VIDEO_SEGMENT_END_FRAME ", Engine.get_process_frames(), " ", c.key)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "all8"
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	var layer := CanvasLayer.new()
	layer.layer = 50
	inst.add_child(layer)
	label = Label.new()
	label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	label.position = Vector2(-420, 18)
	label.size = Vector2(840, 54)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 36)
	label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.55))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(label)
	if mode == "all8":
		for c in CASES:
			await run_case(c, false)
	elif mode.begins_with("seg_"):
		# one all8 segment at match framing (rendered separately and
		# concatenated: a single 8-capture movie exceeds render timeouts
		# on software GL; segments are the same real match captures)
		for c in CASES:
			if c.key == mode.trim_prefix("seg_"):
				await run_case(c, false)
	else:
		for c in CASES:
			if c.key == mode:
				await run_case(c, true)
	print("VIDEO_END_FRAME ", Engine.get_process_frames())
	print("VIDEO PAWN COMPLETE DONE ", mode)
	quit()

func _zoom_soon() -> void:
	while inst.proof_events.is_empty():
		await process_frame
	var tw = inst.create_tween().set_parallel(true)
	tw.tween_property(inst, "distance", 5.4, 0.30) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(inst, "pitch", 0.36, 0.30) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
