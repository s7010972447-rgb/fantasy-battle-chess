extends SceneTree
## Local tests for ultimate/update_manager.gd pure helpers + the
## offline/placeholder behaviour. No network is touched: the default
## version_url now points at Johnson's GitHub repo, so the test clears it
## explicitly and check/download must report "not configured" instead of
## crashing or hanging.
## Run: Godot --headless --path game --script res://test_royal_update.gd

const UpdateManager = preload("res://ultimate/update_manager.gd")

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
	# --- compare_version_codes ---
	check("compare newer", UpdateManager.compare_version_codes(35, 36) == 1)
	check("compare equal", UpdateManager.compare_version_codes(36, 36) == 0)
	check("compare older", UpdateManager.compare_version_codes(36, 35) == -1)

	# --- parse: valid full document ---
	var good := UpdateManager.parse_version_json(JSON.stringify({
		"version_name": "3.6.0", "version_code": 36,
		"download_url": "https://example.invalid/app.apk",
		"release_notes": "notes",
		"sha256": "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
		"minimum_supported_version": 30, "force_update": true,
	}))
	check("parse valid ok", bool(good["ok"]), str(good["error"]))
	var info: Dictionary = good["info"]
	check("parse code int", int(info["version_code"]) == 36)
	check("parse not placeholder", not bool(info["is_placeholder"]))
	check("parse force flag", bool(info["force_update"]))

	# --- parse: placeholder (the shipped version.json shape) ---
	var ph := UpdateManager.parse_version_json(JSON.stringify({
		"version_name": "3.6.0", "version_code": 36, "download_url": "",
		"release_notes": "placeholder", "sha256": "",
		"minimum_supported_version": 0, "force_update": false,
	}))
	check("parse placeholder ok", bool(ph["ok"]), str(ph["error"]))
	check("placeholder flagged", bool(ph["info"]["is_placeholder"]))

	# --- parse: malformed inputs never crash, always ok=false ---
	check("parse empty rejected", not bool(UpdateManager.parse_version_json("")["ok"]))
	check("parse garbage rejected", not bool(UpdateManager.parse_version_json("not json {")["ok"]))
	check("parse array rejected", not bool(UpdateManager.parse_version_json("[1,2]")["ok"]))
	check("parse missing code rejected", not bool(UpdateManager.parse_version_json(
		JSON.stringify({"version_name": "3.6.0"}))["ok"]))
	check("parse fractional code rejected", not bool(UpdateManager.parse_version_json(
		JSON.stringify({"version_name": "3.6.0", "version_code": 36.5}))["ok"]))
	check("parse http url rejected", not bool(UpdateManager.parse_version_json(JSON.stringify({
		"version_name": "3.6.0", "version_code": 36,
		"download_url": "http://example.invalid/app.apk"}))["ok"]))
	check("parse bad sha rejected", not bool(UpdateManager.parse_version_json(JSON.stringify({
		"version_name": "3.6.0", "version_code": 36, "sha256": "xyz"}))["ok"]))

	# --- evaluate_update: available / force / minimum ---
	var v_new := UpdateManager.evaluate_update(35, info)
	check("evaluate update available", bool(v_new["update_available"]))
	check("evaluate force from flag", bool(v_new["force_update"]))
	check("evaluate downloadable", bool(v_new["downloadable"]))
	var v_same := UpdateManager.evaluate_update(36, info)
	check("evaluate same code no update", not bool(v_same["update_available"]))
	check("evaluate same code not forced", not bool(v_same["force_update"]))
	var min_info := info.duplicate()
	min_info["force_update"] = false
	var v_min := UpdateManager.evaluate_update(29, min_info)
	check("evaluate below minimum", bool(v_min["below_minimum"]))
	check("evaluate below minimum forces", bool(v_min["force_update"]))
	var v_ph := UpdateManager.evaluate_update(35, ph["info"])
	check("placeholder update seen but not downloadable",
		bool(v_ph["update_available"]) and not bool(v_ph["downloadable"]))

	# --- SHA-256 known vector: sha256("abc") ---
	var abc := "abc".to_utf8_buffer()
	var abc_sha := "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
	check("sha256 abc vector", UpdateManager.sha256_of_bytes(abc) == abc_sha)
	check("verify bytes ok", UpdateManager.verify_bytes_sha256(abc, abc_sha))
	check("verify bytes uppercase ok", UpdateManager.verify_bytes_sha256(abc, abc_sha.to_upper()))
	check("verify bytes mismatch rejected", not UpdateManager.verify_bytes_sha256(
		"abd".to_utf8_buffer(), abc_sha))
	check("verify empty hash fail-closed", not UpdateManager.verify_bytes_sha256(abc, ""))
	check("verify garbage hash fail-closed", not UpdateManager.verify_bytes_sha256(abc, "zz"))

	# --- offline / unconfigured placeholder: no crash, clear state ---
	var mgr = UpdateManager.new()
	root.add_child(mgr)
	check("default url points at github repo",
		mgr.version_url == "https://github.com/s7010972447-rgb/fantasy-battle-chess/releases/latest/download/version.json")
	check("default url configured", mgr.is_configured())
	mgr.version_url = ""
	check("cleared url unconfigured", not mgr.is_configured())
	check("check unconfigured returns error", mgr.check_for_updates() == ERR_UNCONFIGURED)
	check("check unconfigured state DISABLED", mgr.state == UpdateManager.State.DISABLED)
	check("check unconfigured reason", mgr.last_error == "not_configured")
	check("download placeholder refused", mgr.download_update(ph["info"]) == ERR_UNCONFIGURED)
	check("installer with no apk refused", mgr.open_installer("") == ERR_INVALID_PARAMETER)
	check("installer missing file refused",
		mgr.open_installer("user://updates/does-not-exist.apk") == ERR_FILE_NOT_FOUND)
	mgr.queue_free()

	print("ROYAL-UPDATE-TESTS passed=", passed, " failed=", failed)
	quit(1 if failed > 0 else 0)
