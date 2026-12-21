extends SceneTree
## Comprehensive-mission tests: settings drag scrolling + reachability at
## several window sizes, Auto graphics quality (simulated device caps,
## cycle, persistence, real Low reductions, fx independence), and the
## two-army intro battle (march/clash/arrows/magic/falls/dragons/climax
## with real frame cycling). Excluded from export.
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

func ev_index(ev_name: String) -> int:
	for i in inst.proof_events.size():
		if inst.proof_events[i].ev == ev_name:
			return i
	return -1

func touch_drag(start: Vector2, delta: Vector2, steps := 12) -> void:
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.position = start
	press.pressed = true
	root.push_input(press, true)
	await process_frame
	for i in steps:
		var d := InputEventScreenDrag.new()
		d.index = 0
		d.position = start + delta * float(i + 1) / float(steps)
		d.relative = delta / float(steps)
		root.push_input(d, true)
		await process_frame
	var rel := InputEventScreenTouch.new()
	rel.index = 0
	rel.position = start + delta
	rel.pressed = false
	root.push_input(rel, true)
	await process_frame
	await process_frame

func tap(pos: Vector2) -> void:
	await touch_drag(pos, Vector2.ZERO, 1)

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	inst.auto_orbit = false
	# Snapshot the player's real settings; restored at the end.
	var saved := {"quality": inst.quality, "quality_auto": inst.quality_auto,
		"fx_particles": inst.fx_particles, "fx_shadows": inst.fx_shadows,
		"fx_effects": inst.fx_effects, "haptics": inst.haptics_on,
		"bus": inst.bus_volumes.duplicate(), "sfx_master": inst.sfx_master,
		"intro_seen": inst.intro_seen, "language": inst.language}

	# ---- settings: presence of sliders / quality / haptics ----
	inst._open_settings()
	await process_frame
	await process_frame
	check("settings scroll + list exist",
		inst.settings_scroll != null and inst.settings_list != null
		and inst.settings_list.get_child_count() >= 26,
		"rows=%d" % inst.settings_list.get_child_count())
	check("two main sliders exist",
		inst.main_music_slider != null and inst.main_sfx_slider != null)
	check("six bus sliders exist", inst.bus_sliders.size() == 6,
		str(inst.bus_sliders.keys()))
	check("quality + haptics buttons exist with text",
		inst.menu_buttons.has("set_quality")
		and inst.menu_buttons.has("set_haptics")
		and inst.menu_buttons["set_quality"].text != ""
		and inst.menu_buttons["set_haptics"].text != "",
		inst.menu_buttons["set_quality"].text)
	check("settings RTL in Arabic / LTR in English",
		(inst.language != "ar"
			or inst.settings_panel.layout_direction
				== Control.LAYOUT_DIRECTION_RTL))

	# ---- settings: reachability at several window sizes ----
	var scroll: ScrollContainer = inst.settings_scroll
	var last: Control = inst.settings_list.get_child(
		inst.settings_list.get_child_count() - 1)
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080),
			Vector2i(1024, 600), Vector2i(800, 480), Vector2i(640, 360)]:
		root.content_scale_size = size
		await process_frame
		await process_frame
		inst._fit_settings_panel()
		await process_frame
		await process_frame
		var vp := root.get_visible_rect()
		var panel_rect: Rect2 = inst.settings_panel.get_global_rect()
		check("panel inside viewport %s" % str(size),
			vp.encloses(panel_rect.grow(-2.0)),
			"panel=%s vp=%s" % [str(panel_rect), str(vp)])
		var vbar := scroll.get_v_scroll_bar()
		var last_bottom: float = last.position.y + last.size.y
		check("scroll max reaches last row %s" % str(size),
			vbar.max_value >= last_bottom - 1.0
			and vbar.max_value - vbar.page
				>= last_bottom - scroll.size.y - 1.0,
			"max=%.0f page=%.0f last_bottom=%.0f scroll_h=%.0f"
			% [vbar.max_value, vbar.page, last_bottom, scroll.size.y])
		scroll.scroll_vertical = int(vbar.max_value)
		await process_frame
		await process_frame
		var last_rect: Rect2 = last.get_global_rect()
		var scroll_rect: Rect2 = scroll.get_global_rect()
		check("last row fully visible at max scroll %s" % str(size),
			last_rect.position.y >= scroll_rect.position.y - 2.0
			and last_rect.position.y + last_rect.size.y
				<= scroll_rect.position.y + scroll_rect.size.y + 2.0,
			"last=%s scroll=%s" % [str(last_rect), str(scroll_rect)])
		scroll.scroll_vertical = 0
	root.content_scale_size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	inst._open_settings()
	await process_frame
	await process_frame

	# ---- settings: real touch drag scrolling ----
	var quality_before: int = inst.quality
	var yaw_before: float = inst.yaw
	var qbtn: Button = inst.menu_buttons["set_quality"]
	await touch_drag(qbtn.get_global_rect().get_center(), Vector2(0, -320))
	check("touch drag over button scrolls the list",
		scroll.scroll_vertical > 200, "scroll_v=%d" % scroll.scroll_vertical)
	check("scroll drag does not fire the button",
		inst.quality == quality_before and not qbtn.is_pressed(),
		"quality %d->%d pressed=%s"
		% [quality_before, inst.quality, str(qbtn.is_pressed())])
	check("scroll drag does not rotate the camera",
		absf(inst.yaw - yaw_before) < 0.001,
		"yaw %.4f -> %.4f" % [yaw_before, inst.yaw])
	# Drag starting on a slider (at its current value x) scrolls and
	# leaves the value alone.
	scroll.scroll_vertical = 620
	await process_frame
	await process_frame
	var slider: HSlider = inst.bus_sliders["Music"]
	var srect: Rect2 = slider.get_global_rect()
	var value_before: float = slider.value
	var start := Vector2(srect.position.x + srect.size.x * value_before,
		srect.get_center().y)
	var scroll_before: int = scroll.scroll_vertical
	await touch_drag(start, Vector2(0, -260))
	check("touch drag over slider scrolls the list",
		scroll.scroll_vertical > scroll_before + 150,
		"scroll_v %d -> %d" % [scroll_before, scroll.scroll_vertical])
	check("vertical slider drag leaves value unchanged",
		absf(slider.value - value_before) < 0.02,
		"value %.3f -> %.3f" % [value_before, slider.value])
	# Horizontal slider drag still adjusts and does not scroll.
	scroll.scroll_vertical = 620
	await process_frame
	await process_frame
	srect = slider.get_global_rect()
	start = Vector2(srect.position.x + srect.size.x * slider.value,
		srect.get_center().y)
	scroll_before = scroll.scroll_vertical
	value_before = slider.value
	await touch_drag(start, Vector2(90, 0))
	check("horizontal slider drag adjusts value, no scroll",
		slider.value > value_before + 0.05
		and absi(scroll.scroll_vertical - scroll_before) <= 2,
		"value %.3f -> %.3f scroll_v=%d"
		% [value_before, slider.value, scroll.scroll_vertical])
	# A plain tap on a button still fires it (haptics toggle).
	var hbtn: Button = inst.menu_buttons["set_haptics"]
	scroll.scroll_vertical = int(hbtn.position.y) - 120
	await process_frame
	await process_frame
	var haptics_before: bool = inst.haptics_on
	await tap(hbtn.get_global_rect().get_center())
	check("tap still fires settings button",
		inst.haptics_on != haptics_before)
	inst.settings_panel.visible = false

	# ---- Auto quality: simulated device caps ----
	var gib := 1073741824
	var cases := [
		["weak phone 2GiB/4c/Mali-G31/720p",
			{"ram_bytes": 2 * gib, "cores": 4, "gpu": "Mali-G31",
			"screen_w": 1280, "screen_h": 720}, 0],
		["low phone 3GiB/4c/Adreno 610/1080p",
			{"ram_bytes": 3 * gib, "cores": 4, "gpu": "Adreno (TM) 610",
			"screen_w": 1920, "screen_h": 1080}, 0],
		["mid phone 6GiB/8c/Adreno 642/1080p",
			{"ram_bytes": 6 * gib, "cores": 8, "gpu": "Adreno (TM) 642",
			"screen_w": 2400, "screen_h": 1080}, 1],
		["flagship 12GiB/8c/Adreno 750/1440p",
			{"ram_bytes": 12 * gib, "cores": 8, "gpu": "Adreno (TM) 750",
			"screen_w": 3200, "screen_h": 1440}, 2],
		["desktop 16GiB/16c/GeForce/1080p",
			{"ram_bytes": 16 * gib, "cores": 16,
			"gpu": "NVIDIA GeForce RTX 4070",
			"screen_w": 1920, "screen_h": 1080}, 2],
		["software renderer is always Low",
			{"ram_bytes": 32 * gib, "cores": 16, "gpu": "SwiftShader",
			"screen_w": 1920, "screen_h": 1080}, 0],
		["unknown caps are neutral Medium",
			{"ram_bytes": 0, "cores": 0, "gpu": "",
			"screen_w": 0, "screen_h": 0}, 1],
	]
	for c in cases:
		var level: int = inst._auto_quality_level(c[1])
		check("auto level: " + c[0], level == c[2],
			"level=%d want=%d" % [level, c[2]])

	# Cycle Low -> Medium -> High -> Auto -> Low, label + persistence.
	inst.quality_auto = false
	inst.quality = 0
	inst._cycle_quality()
	check("cycle Low->Medium", inst.quality == 1 and not inst.quality_auto)
	inst._cycle_quality()
	check("cycle Medium->High", inst.quality == 2 and not inst.quality_auto)
	inst._cycle_quality()
	check("cycle High->Auto resolves from device",
		inst.quality_auto
		and inst.quality == inst._auto_quality_level(inst._device_caps()),
		"auto level=%d" % inst.quality)
	inst._refresh_texts()
	check("quality button shows Auto label",
		"Auto" in inst.menu_buttons["set_quality"].text,
		inst.menu_buttons["set_quality"].text)
	inst._save_settings()
	inst.quality_auto = false
	inst.quality = 0
	inst._load_settings()
	check("Auto persists across save/load",
		inst.quality_auto
		and inst.quality == inst._auto_quality_level(inst._device_caps()))
	inst._cycle_quality()
	check("cycle Auto->Low", inst.quality == 0 and not inst.quality_auto)

	# Low is a real reduction; High restores; fx stay independent.
	inst.quality = 0
	inst._apply_quality()
	check("Low: 30fps, MSAA off, 0.75 render scale",
		Engine.max_fps == 30
		and root.msaa_3d == Viewport.MSAA_DISABLED
		and absf(root.scaling_3d_scale - 0.75) < 0.001,
		"fps=%d msaa=%d scale=%.2f"
		% [Engine.max_fps, root.msaa_3d, root.scaling_3d_scale])
	check("Low: shadows/glow/fog off via fx sync",
		inst.fx_particles == 0 and inst.fx_shadows == 0
		and inst.fx_effects == 0
		and not inst.sun_ref.shadow_enabled
		and not inst.env_ref.glow_enabled
		and not inst.env_ref.fog_enabled)
	inst._on_settings_button("fx_particles")
	check("fx levels independent after preset",
		inst.fx_particles == 1 and inst.fx_shadows == 0
		and inst.fx_effects == 0)
	inst.quality = 2
	inst._apply_quality()
	check("High: 60fps, MSAA 4x, full scale, shadows/glow/fog on",
		Engine.max_fps == 60
		and root.msaa_3d == Viewport.MSAA_4X
		and absf(root.scaling_3d_scale - 1.0) < 0.001
		and inst.sun_ref.shadow_enabled
		and inst.env_ref.glow_enabled
		and inst.env_ref.fog_enabled)

	# ---- intro battle: armies march/clash/fall, dragons, climax ----
	inst.proof_events.clear()
	inst._epic_play_intro()
	Engine.time_scale = 20.0
	var guard := 0
	while inst.intro_active and guard < 6000 and (inst.intro_scene < 4
			or int(inst.intro_battle_stats.get("dragon_breaths", 0)) < 2):
		guard += 1
		await process_frame
	Engine.time_scale = 1.0
	var stats: Dictionary = inst.intro_battle_stats
	check("intro battle reached board/logo scene", inst.intro_scene >= 4,
		"scene=%d" % inst.intro_scene)
	check("battle fighters >= 12 (both armies + kings)",
		int(stats.get("fighters", 0)) >= 12, str(stats))
	check("battle pose frames actually cycled (>150 swaps)",
		int(stats.get("frame_swaps", 0)) > 150, str(stats))
	check("battle arrows fired >= 4", int(stats.get("arrows", 0)) >= 4)
	check("battle magic bolts >= 2", int(stats.get("magic", 0)) >= 2)
	check("battle clash arcs >= 6", int(stats.get("clashes", 0)) >= 6)
	check("battle soldiers fell >= 2", int(stats.get("falls", 0)) >= 2)
	check("battle dragons breathed (2)", int(stats.get("dragon_breaths", 0)) == 2)
	var order := ["intro_battle_march", "intro_battle_clash",
		"intro_battle_arrows", "intro_battle_magic", "intro_battle_fall",
		"intro_battle_dragons", "intro_battle_climax"]
	var order_ok := true
	var last_idx := -1
	for ev in order:
		var idx := ev_index(ev)
		if idx <= last_idx:
			order_ok = false
		last_idx = idx
	check("battle events in order march<clash<arrows<magic<fall<dragons<climax",
		order_ok)
	if inst.intro_active and inst.intro_skip_btn:
		inst.intro_skip_btn.pressed.emit()
	await create_timer(0.4).timeout
	check("intro skip after battle -> menu",
		not inst.intro_active and inst.menu_panel.visible)

	# Restore the player's real settings.
	inst.quality = saved.quality
	inst.quality_auto = saved.quality_auto
	inst.fx_particles = saved.fx_particles
	inst.fx_shadows = saved.fx_shadows
	inst.fx_effects = saved.fx_effects
	inst.haptics_on = saved.haptics
	inst.bus_volumes = saved.bus
	inst.sfx_master = saved.sfx_master
	inst.intro_seen = saved.intro_seen
	inst.language = saved.language
	for b in inst.bus_volumes:
		inst.audio.set_bus_volume(b, inst.bus_volumes[b])
	inst._apply_quality(false)
	inst._save_settings()
	inst._refresh_texts()

	print("RESULT passed=%d failed=%d" % [passed, failed])
	quit(1 if failed > 0 else 0)
