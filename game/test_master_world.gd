extends SceneTree
## Master world tests: 8 arenas build with architecture + a dragon each,
## dragon sweep flight (moves, changes height/direction, breathes, rolls),
## perch + takeoff cycle, never crosses the board cylinder, never blocks
## the board centre from the default play camera, independent fx quality
## settings apply and persist. Excluded from APK export.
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

func count_nodes(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += count_nodes(ch)
	return c

func find_named(n: Node, nm: String) -> Node:
	if n.name == nm:
		return n
	for ch in n.get_children():
		var r := find_named(ch, nm)
		if r:
			return r
	return null

func step_dragon(d, seconds: float) -> void:
	var steps := int(seconds / 0.05)
	for i in steps:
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

	# ---- 8 arenas build, architecture + dragon present, dragon moves ----
	for aid in 8:
		inst.arena_id = aid
		inst._rebuild_arena()
		await create_timer(0.4).timeout
		var nodes := count_nodes(inst)
		var detail := find_named(inst.arena_new_root, "DetailLOD")
		check("arena %d %s builds with architecture+dragon" % [aid, inst.ARENAS[aid].key],
			inst.dragons.size() >= 1 and detail != null and nodes > 1250,
			"nodes=%d dragons=%d detail=%s" % [nodes, inst.dragons.size(), detail != null])
		if not inst.dragons.is_empty():
			var d = inst.dragons[0]
			d.set_camera_azimuth(0.0)
			var p1: Vector3 = d.global_position
			step_dragon(d, 2.0)
			var p2: Vector3 = d.global_position
			check("arena %d dragon moves" % aid, p1.distance_to(p2) > 1.0,
				"moved=%.1fm scale=%.2f" % [p1.distance_to(p2), d.scale.x])

	# ---- sweep flight: height/direction change, breath, board safety ----
	inst.arena_id = 3
	inst._rebuild_arena()
	await create_timer(0.5).timeout
	inst.yaw = 0.0; inst.pitch = 0.72; inst.distance = 23.6
	inst.cam_look_y = 0.7; inst.camera.fov = 46.0
	inst.cam_target = Vector3(0, 0.7, 0)
	inst._update_camera()
	var d = inst.dragons[0]
	d.set_camera_azimuth(0.0)
	d.auto_perch = false
	var vp := root.get_visible_rect().size
	var center_sp: Vector2 = inst.camera.unproject_position(Vector3(0, 0.7, 0))
	var samples := 0
	var in_frame := 0
	var center_block := 0
	var min_r := 999.0
	var min_h := 999.0
	var max_h := -999.0
	var headings: Array = []
	for i in 1400:  # 70 s of simulated flight
		d._process(0.05)
		if i % 10 != 0:
			continue
		samples += 1
		var p: Vector3 = d.global_position
		min_r = minf(min_r, Vector2(p.x, p.z).length())
		min_h = minf(min_h, p.y)
		max_h = maxf(max_h, p.y)
		if d._vel.length() > 1.0:
			headings.append(Vector2(d._vel.x, d._vel.z).normalized())
		if inst.camera.is_position_behind(p):
			continue
		var sp: Vector2 = inst.camera.unproject_position(p)
		if sp.x >= 0 and sp.x <= vp.x and sp.y >= 0 and sp.y <= vp.y:
			in_frame += 1
			# blocking = dragon centre projected over the board centre area
			if sp.distance_to(center_sp) < vp.y * 0.20:
				center_block += 1
	var max_heading_change := 0.0
	for i in headings.size():
		for j in range(i + 1, headings.size()):
			max_heading_change = maxf(max_heading_change,
				absf(headings[i].angle_to(headings[j])))
	check("dragon visible from default play camera",
		float(in_frame) / samples >= 0.55,
		"in_frame=%d/%d frac=%.2f" % [in_frame, samples, float(in_frame) / samples])
	check("dragon never blocks board centre", center_block == 0,
		"center_block=%d" % center_block)
	check("dragon never crosses board cylinder", min_r >= 14.5,
		"min_radius=%.1f" % min_r)
	check("dragon changes height", max_h - min_h > 2.5,
		"height %.1f..%.1f" % [min_h, max_h])
	check("dragon changes direction", max_heading_change > 1.0,
		"max_heading_change=%.2frad rolls=%d breaths=%d" % [
			max_heading_change, d.rolls, d.breaths])
	var breaths_before: int = d.breaths
	d.breathe(1.5)
	check("dragon breath works", d.breaths == breaths_before + 1
		and d._breath_fx.emitting, "breaths=%d" % d.breaths)
	step_dragon(d, 2.0)

	# ---- perch + takeoff cycle (auto) ----
	d.auto_perch = true
	d._cycle_t = 0.01
	var guard := 0
	while d.state_name() != "perched" and guard < 400:
		d._process(0.05)
		guard += 1
	check("dragon auto-perches on landmark", d.state_name() == "perched"
		and d.landings >= 1,
		"state=%s landings=%d perch_dist=%.1f" % [d.state_name(), d.landings,
			d.global_position.distance_to(d.perch_position + Vector3(0, -0.91, 0))])
	d._perch_stay = 0.01
	guard = 0
	while d.state_name() != "fly" and guard < 400:
		d._process(0.05)
		guard += 1
	check("dragon takes off again", d.state_name() == "fly" and d.takeoffs >= 1,
		"state=%s takeoffs=%d" % [d.state_name(), d.takeoffs])
	# manual set_flying round-trip (tour/test surface)
	d.set_flying(false)
	guard = 0
	while d.state_name() != "perched" and guard < 400:
		d._process(0.05)
		guard += 1
	var manual_ok: bool = d.state_name() == "perched"
	d.set_flying(true)
	guard = 0
	while d.state_name() != "fly" and guard < 400:
		d._process(0.05)
		guard += 1
	check("set_flying manual perch/takeoff", manual_ok and d.state_name() == "fly")

	# ---- independent fx quality: applies + persists ----
	inst.fx_particles = 0
	inst.fx_shadows = 0
	inst.fx_effects = 0
	inst._apply_fx_settings()
	var ratio_ok := true
	var stack: Array = [inst.arena_new_root]
	while not stack.is_empty():
		var c = stack.pop_back()
		if c is GPUParticles3D and c.amount_ratio > 0.26:
			ratio_ok = false
		for ch in c.get_children():
			stack.append(ch)
	var detail2 := find_named(inst.arena_new_root, "DetailLOD")
	check("fx low cuts particles/shadows/glow/detail",
		ratio_ok and not inst.sun_ref.shadow_enabled
		and not inst.env_ref.glow_enabled
		and detail2 != null and not detail2.visible)
	await process_frame
	await process_frame
	var draw_low := int(Performance.get_monitor(
		Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	inst.fx_particles = 2
	inst.fx_shadows = 2
	inst.fx_effects = 2
	inst._apply_fx_settings()
	await process_frame
	await process_frame
	var draw_high := int(Performance.get_monitor(
		Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	check("low fx quality really cuts draw calls",
		draw_low < draw_high * 0.94,
		"draw_calls low=%d high=%d" % [draw_low, draw_high])
	check("fx high restores shadows/glow/detail",
		inst.sun_ref.shadow_enabled and inst.env_ref.glow_enabled
		and detail2.visible
		and inst.sun_ref.directional_shadow_mode
			== DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	inst._save_settings()
	inst.fx_particles = 1; inst.fx_shadows = 1; inst.fx_effects = 1
	inst._load_settings()
	check("fx settings persist in settings.cfg",
		inst.fx_particles == 2 and inst.fx_shadows == 2 and inst.fx_effects == 2,
		"fx=%d/%d/%d" % [inst.fx_particles, inst.fx_shadows, inst.fx_effects])
	check("settings UI has fx buttons",
		inst.menu_buttons.has("set_fx_particles")
		and inst.menu_buttons.has("set_fx_shadows")
		and inst.menu_buttons.has("set_fx_effects"))
	# restore sane defaults for whoever runs next
	inst.quality = 1
	inst._apply_quality()
	inst._save_settings()

	print("MASTER WORLD RESULT passed=", passed, " failed=", failed)
	quit(1 if failed > 0 else 0)
