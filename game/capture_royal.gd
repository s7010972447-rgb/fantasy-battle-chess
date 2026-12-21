extends SceneTree
## Royal evidence capture: main menu (ar/en), settings four groups,
## update notice. Run with xvfb + Movie Maker or --write-movie.
var inst

func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png("res://../tools-royal/evidence/" + name + ".png")
	print("SHOT ", name, " ", img.get_size())

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://../tools-royal/evidence"))
	var scene: PackedScene = load("res://main.tscn")
	inst = scene.instantiate()
	root.add_child(inst)
	await create_timer(2.0).timeout
	inst._show_menu()
	await create_timer(1.0).timeout
	await shot("menu-ar")
	inst.language = "en"
	inst._refresh_texts()
	await create_timer(0.5).timeout
	await shot("menu-en")
	inst.language = "ar"
	inst._refresh_texts()
	inst._open_settings()
	await create_timer(0.5).timeout
	inst.settings_scroll.scroll_vertical = 900
	await create_timer(0.5).timeout
	await shot("settings-groups")
	inst.settings_panel.visible = false
	inst._on_update_available({"version_name": "3.7.0",
		"release_notes": "مثال إشعار تحديث / example update notice",
		"force_update": false})
	await create_timer(0.5).timeout
	await shot("update-notice")
	print("CAPTURE DONE")
	quit()
