extends SceneTree
## Royal-project tests: royal main menu (real buttons incl. exit,
## RTL/LTR), four independent volume groups, reversed slider VALUE
## (right lowers / left raises), persistence, update notice wiring.
## Excluded from export.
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

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(1.2).timeout
	inst.auto_orbit = false
	var saved_bus: Dictionary = inst.bus_volumes.duplicate()
	var saved_group: Dictionary = inst.group_volumes.duplicate()
	var saved_lang: String = inst.language

	# ---- royal menu ----
	inst._show_menu()
	await process_frame
	await process_frame
	check("menu visible with royal bg", inst.menu_panel.visible
		and inst.menu_bg != null and inst.menu_bg.visible)
	for key in ["play_ai", "pass", "showcase", "arena_tour", "settings", "lang", "exit"]:
		check("menu real button " + key, inst.menu_buttons.has(key)
			and inst.menu_buttons[key] is Button
			and inst.menu_buttons[key].text != "",
			inst.menu_buttons[key].text if inst.menu_buttons.has(key) else "missing")
	check("menu title present", inst.title_label.text != "", inst.title_label.text)
	inst.language = "ar"
	inst._refresh_texts()
	check("menu RTL Arabic", inst.menu_panel.layout_direction == Control.LAYOUT_DIRECTION_RTL)
	inst.language = "en"
	inst._refresh_texts()
	check("menu LTR English", inst.menu_panel.layout_direction == Control.LAYOUT_DIRECTION_LTR
		and inst.menu_buttons["exit"].text.contains("Exit"))
	inst.language = saved_lang
	inst._refresh_texts()

	# ---- four groups exist, sliders reversed in value ----
	inst._open_settings()
	await process_frame
	check("four group sliders", inst.group_sliders.size() == 4,
		str(inst.group_sliders.keys()))
	for g in inst.group_sliders:
		var sl: HSlider = inst.group_sliders[g]
		check("slider reversed value " + g,
			absf(sl.value - (1.0 - inst.group_volumes[g])) < 0.02
			and sl.layout_direction == Control.LAYOUT_DIRECTION_LTR,
			"slider=%.2f vol=%.2f" % [sl.value, inst.group_volumes[g]])
	# Dragging right = slider value up = volume down (real handler path).
	var before: float = inst.group_volumes["Music"]
	inst.group_sliders["Music"].value = 0.9 # far right
	await process_frame
	check("drag right lowers music", inst.group_volumes["Music"] < 0.15
		and inst.bus_volumes["Music"] < 0.15,
		"before=%.2f after=%.2f" % [before, inst.group_volumes["Music"]])
	inst.group_sliders["Music"].value = 0.1 # far left
	await process_frame
	check("drag left raises music", inst.group_volumes["Music"] > 0.85,
		"after=%.2f" % inst.group_volumes["Music"])

	# ---- group independence ----
	inst._on_group_volume_changed(0.5, "Music")
	inst._on_group_volume_changed(0.5, "SFX")
	inst._on_group_volume_changed(0.5, "Combat")
	inst._on_group_volume_changed(0.5, "MagicDragons")
	var snap: Dictionary = inst.bus_volumes.duplicate()
	inst._on_group_volume_changed(0.2, "Combat")
	check("combat group only touches Combat bus",
		inst.bus_volumes["Combat"] < snap["Combat"]
		and absf(inst.bus_volumes["Music"] - snap["Music"]) < 0.001
		and absf(inst.bus_volumes["Magic"] - snap["Magic"]) < 0.001
		and absf(inst.bus_volumes["Environment"] - snap["Environment"]) < 0.001)
	snap = inst.bus_volumes.duplicate()
	inst._on_group_volume_changed(0.9, "MagicDragons")
	check("magic&dragons touches Magic+Dragons only",
		inst.bus_volumes["Magic"] > snap["Magic"]
		and inst.bus_volumes["Dragons"] > snap["Dragons"]
		and absf(inst.bus_volumes["Combat"] - snap["Combat"]) < 0.001
		and absf(inst.bus_volumes["UI"] - snap["UI"]) < 0.001)
	snap = inst.bus_volumes.duplicate()
	inst._on_group_volume_changed(0.1, "SFX")
	check("sfx touches Environment+UI only",
		inst.bus_volumes["Environment"] < snap["Environment"]
		and inst.bus_volumes["UI"] < snap["UI"]
		and absf(inst.bus_volumes["Music"] - snap["Music"]) < 0.001)
	# restore from zero
	inst._on_group_volume_changed(0.0, "Combat")
	inst._on_group_volume_changed(0.8, "Combat")
	check("combat restores from zero", inst.bus_volumes["Combat"] > 0.7,
		"%.2f" % inst.bus_volumes["Combat"])

	# ---- persistence round-trip ----
	inst._on_group_volume_changed(0.37, "MagicDragons")
	var cfg := ConfigFile.new()
	check("settings file saved", cfg.load("user://settings.cfg") == OK)
	check("group level persisted",
		absf(float(cfg.get_value("game", "group_magicdragons", -1.0)) - 0.37) < 0.01)

	# ---- update notice wiring (no network) ----
	check("update panel hidden by default", not inst.update_panel.visible)
	inst._on_update_available({"version_name": "9.9.9", "release_notes": "test",
		"force_update": false})
	check("update notice shows version+notes+later",
		inst.update_panel.visible and inst.update_label.text.contains("9.9.9")
		and inst.update_later_btn.visible)
	inst._on_update_available({"version_name": "9.9.9", "release_notes": "x",
		"force_update": true})
	check("force update hides later", not inst.update_later_btn.visible)
	inst.update_panel.visible = false

	# restore player settings
	inst.bus_volumes = saved_bus
	inst.group_volumes = saved_group
	inst.language = saved_lang
	inst._save_settings()
	inst._refresh_texts()
	print("RESULT passed=%d failed=%d" % [passed, failed])
	quit(1 if failed > 0 else 0)
