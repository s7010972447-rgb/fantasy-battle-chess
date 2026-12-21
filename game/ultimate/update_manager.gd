extends Node
class_name RoyalUpdateManager
## In-game update checker/downloader for Fantasy Battle Chess.
##
## Self-contained and NOT wired into main.gd yet (integration is a separate,
## approved step). Safe by default: with no version_url configured, or while
## offline, every entry point reports a state/signal and returns an error
## code instead of crashing or blocking gameplay.
##
## Flow: check_for_updates() -> update_available(info) -> download_update()
## (progress signals, SHA-256 verified, fail-closed) -> open_installer(),
## which hands the downloaded APK to Android's official package installer UI
## via OS.shell_open(). There is NO silent install: the user always sees and
## confirms Android's own install screen, and Android may still require the
## "install unknown apps" permission for this app on first use.
##
## version.json schema (see ~/workspace/chess-rebuild/version.json):
##   version_name (String), version_code (int), download_url (https String,
##   may be "" in a placeholder), release_notes (String), sha256 (64 hex or
##   "" in a placeholder), minimum_supported_version (int), force_update (bool)

signal check_started
signal update_available(info: Dictionary)
signal up_to_date(info: Dictionary)
signal check_failed(reason: String)
signal download_progress(received_bytes: int, total_bytes: int, ratio: float)
signal download_finished(apk_path: String)
signal download_failed(reason: String)
signal install_requested(apk_path: String)
signal install_failed(reason: String)

enum State { IDLE, DISABLED, CHECKING, UP_TO_DATE, UPDATE_AVAILABLE, DOWNLOADING, DOWNLOADED, ERROR }

## Johnson's public repository (linked 2026-12-21). The release workflow
## publishes a filled version.json asset with every official release, so
## this stable latest-release URL is what the game polls. Until the first
## official release exists it 404s and the check fails soft (offline-safe).
const DEFAULT_VERSION_URL := "https://github.com/s7010972447-rgb/fantasy-battle-chess/releases/latest/download/version.json"
const DEFAULT_CURRENT_VERSION_NAME := "3.6.0"
const DEFAULT_CURRENT_VERSION_CODE := 36
const REQUEST_TIMEOUT_SEC := 20.0

@export var version_url: String = DEFAULT_VERSION_URL
@export var current_version_name: String = DEFAULT_CURRENT_VERSION_NAME
@export var current_version_code: int = DEFAULT_CURRENT_VERSION_CODE
@export var download_dir: String = "user://updates"

var state: State = State.IDLE
var last_info: Dictionary = {}
var last_error: String = ""
var downloaded_apk_path: String = ""

var _check_http: HTTPRequest
var _download_http: HTTPRequest
var _pending_download_path: String = ""
var _pending_expected_sha256: String = ""


# ---------------------------------------------------------------------------
# Pure, testable helpers (no I/O, no scene tree)
# ---------------------------------------------------------------------------

## -1 if remote is older, 0 if equal, 1 if remote is newer than current.
static func compare_version_codes(current_code: int, remote_code: int) -> int:
	if remote_code > current_code:
		return 1
	if remote_code < current_code:
		return -1
	return 0


static func is_valid_sha256(value: String) -> bool:
	var v := value.strip_edges().to_lower()
	if v.length() != 64:
		return false
	for i in v.length():
		var c := v.unicode_at(i)
		var is_digit := c >= 48 and c <= 57 # 0-9
		var is_hex_letter := c >= 97 and c <= 102 # a-f
		if not (is_digit or is_hex_letter):
			return false
	return true


static func sha256_of_bytes(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		return ""
	if ctx.update(bytes) != OK:
		return ""
	return ctx.finish().hex_encode()


## Fail-closed: an empty/invalid expected hash never verifies.
static func verify_bytes_sha256(bytes: PackedByteArray, expected_sha256: String) -> bool:
	if not is_valid_sha256(expected_sha256):
		return false
	return sha256_of_bytes(bytes) == expected_sha256.strip_edges().to_lower()


static func verify_file_sha256(path: String, expected_sha256: String) -> bool:
	if not is_valid_sha256(expected_sha256) or not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		return false
	while not f.eof_reached():
		var chunk := f.get_buffer(1024 * 1024)
		if chunk.is_empty():
			break
		if ctx.update(chunk) != OK:
			return false
	return ctx.finish().hex_encode() == expected_sha256.strip_edges().to_lower()


## Parse + validate version.json text. Never throws: returns
## {ok: bool, error: String, info: Dictionary} with normalized field types.
## A placeholder (empty download_url / sha256) parses as ok but is flagged
## via info["is_placeholder"] and cannot be downloaded.
static func parse_version_json(text: String) -> Dictionary:
	var fail := func(reason: String) -> Dictionary:
		return {"ok": false, "error": reason, "info": {}}
	if text.strip_edges().is_empty():
		return fail.call("empty_response")
	var json := JSON.new()
	if json.parse(text) != OK:
		return fail.call("invalid_json")
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return fail.call("invalid_json")
	var raw: Dictionary = parsed

	# version_code: required, positive integer (JSON numbers arrive as float).
	if not raw.has("version_code") or not (raw["version_code"] is float or raw["version_code"] is int):
		return fail.call("missing_version_code")
	var code_f := float(raw["version_code"])
	if code_f <= 0.0 or code_f != floor(code_f):
		return fail.call("invalid_version_code")

	var version_name := str(raw.get("version_name", "")).strip_edges()
	if version_name.is_empty():
		return fail.call("missing_version_name")

	var download_url := str(raw.get("download_url", "")).strip_edges()
	if not download_url.is_empty() and not download_url.begins_with("https://"):
		return fail.call("download_url_must_be_https")

	var sha := str(raw.get("sha256", "")).strip_edges().to_lower()
	if not sha.is_empty() and not is_valid_sha256(sha):
		return fail.call("invalid_sha256")

	var minimum := 0
	if raw.has("minimum_supported_version"):
		if not (raw["minimum_supported_version"] is float or raw["minimum_supported_version"] is int):
			return fail.call("invalid_minimum_supported_version")
		var min_f := float(raw["minimum_supported_version"])
		if min_f < 0.0 or min_f != floor(min_f):
			return fail.call("invalid_minimum_supported_version")
		minimum = int(min_f)

	var info := {
		"version_name": version_name,
		"version_code": int(code_f),
		"download_url": download_url,
		"release_notes": str(raw.get("release_notes", "")),
		"sha256": sha,
		"minimum_supported_version": minimum,
		"force_update": bool(raw.get("force_update", false)),
		"is_placeholder": download_url.is_empty() or sha.is_empty(),
	}
	return {"ok": true, "error": "", "info": info}


## Decide what a parsed info means for a given installed version_code.
## force_update is true when the server flags it OR the installed build is
## below minimum_supported_version. Pure: safe to unit-test.
static func evaluate_update(installed_code: int, info: Dictionary) -> Dictionary:
	var remote_code := int(info.get("version_code", 0))
	var minimum := int(info.get("minimum_supported_version", 0))
	var available := compare_version_codes(installed_code, remote_code) > 0
	var below_minimum := minimum > 0 and installed_code < minimum
	return {
		"update_available": available,
		"below_minimum": below_minimum,
		"force_update": available and (bool(info.get("force_update", false)) or below_minimum),
		"downloadable": available and not bool(info.get("is_placeholder", true)),
	}


# ---------------------------------------------------------------------------
# Network flow (all failures are signals + state, never crashes)
# ---------------------------------------------------------------------------

func is_configured() -> bool:
	return version_url.strip_edges().begins_with("https://")


## Returns OK if a check was started, or an Error code (ERR_UNCONFIGURED when
## no URL is set yet, ERR_BUSY while a check/download is already running).
func check_for_updates() -> Error:
	if state == State.CHECKING or state == State.DOWNLOADING:
		return ERR_BUSY
	if not is_configured():
		state = State.DISABLED
		last_error = "not_configured"
		check_failed.emit(last_error)
		return ERR_UNCONFIGURED
	_ensure_http_nodes()
	state = State.CHECKING
	last_error = ""
	check_started.emit()
	var err := _check_http.request(version_url.strip_edges())
	if err != OK:
		state = State.ERROR
		last_error = "request_failed_%d" % err
		check_failed.emit(last_error)
		return err
	return OK


func _on_check_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		# Offline / DNS / TLS etc.: report, stay playable.
		state = State.ERROR
		last_error = "network_error_%d" % result
		check_failed.emit(last_error)
		return
	if response_code != 200:
		state = State.ERROR
		last_error = "http_%d" % response_code
		check_failed.emit(last_error)
		return
	var parsed := parse_version_json(body.get_string_from_utf8())
	if not bool(parsed["ok"]):
		state = State.ERROR
		last_error = str(parsed["error"])
		check_failed.emit(last_error)
		return
	last_info = parsed["info"]
	var verdict := evaluate_update(current_version_code, last_info)
	if bool(verdict["update_available"]):
		state = State.UPDATE_AVAILABLE
		var out := last_info.duplicate()
		out.merge(verdict)
		update_available.emit(out)
	else:
		state = State.UP_TO_DATE
		up_to_date.emit(last_info.duplicate())


## Download the APK described by info (defaults to the last checked info).
## Refuses placeholders and any download without a valid SHA-256 to verify.
func download_update(info: Dictionary = {}) -> Error:
	if state == State.DOWNLOADING or state == State.CHECKING:
		return ERR_BUSY
	var use_info := info if not info.is_empty() else last_info
	var url := str(use_info.get("download_url", "")).strip_edges()
	var sha := str(use_info.get("sha256", "")).strip_edges().to_lower()
	if url.is_empty() or sha.is_empty():
		last_error = "placeholder_no_download"
		download_failed.emit(last_error)
		return ERR_UNCONFIGURED
	if not url.begins_with("https://"):
		last_error = "download_url_must_be_https"
		download_failed.emit(last_error)
		return ERR_INVALID_PARAMETER
	if not is_valid_sha256(sha):
		last_error = "invalid_sha256"
		download_failed.emit(last_error)
		return ERR_INVALID_PARAMETER
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(download_dir)) != OK \
			and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(download_dir)):
		last_error = "cannot_create_download_dir"
		download_failed.emit(last_error)
		return ERR_CANT_CREATE
	_ensure_http_nodes()
	var file_name := "fantasy-battle-chess-v%s.apk" % str(use_info.get("version_name", "update")).replace("/", "_")
	_pending_download_path = download_dir.path_join(file_name)
	_pending_expected_sha256 = sha
	_download_http.download_file = _pending_download_path
	state = State.DOWNLOADING
	last_error = ""
	download_progress.emit(0, -1, 0.0)
	var err := _download_http.request(url)
	if err != OK:
		state = State.ERROR
		last_error = "request_failed_%d" % err
		download_failed.emit(last_error)
		return err
	return OK


func _process(_delta: float) -> void:
	if state == State.DOWNLOADING and _download_http != null:
		var received := _download_http.get_downloaded_bytes()
		var total := _download_http.get_body_size() # -1 when server sends no length
		var ratio := float(received) / float(total) if total > 0 else 0.0
		download_progress.emit(received, total, clampf(ratio, 0.0, 1.0))


func _on_download_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	var path := _pending_download_path
	var expected := _pending_expected_sha256
	_pending_download_path = ""
	_pending_expected_sha256 = ""
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_delete_quietly(path)
		state = State.ERROR
		last_error = "download_network_error_%d_http_%d" % [result, response_code]
		download_failed.emit(last_error)
		return
	if not verify_file_sha256(path, expected):
		# Corrupt or tampered file: delete it, never offer it to the installer.
		_delete_quietly(path)
		state = State.ERROR
		last_error = "sha256_mismatch"
		download_failed.emit(last_error)
		return
	downloaded_apk_path = path
	state = State.DOWNLOADED
	download_progress.emit(1, 1, 1.0)
	download_finished.emit(path)


## Hand a verified local APK to Android's official installer UI.
## No silent install is attempted or possible through this path; the user
## confirms on Android's own screen. Note: on modern Android, opening a raw
## file:// path can be refused by the OS unless the app provides a
## FileProvider/content URI and the REQUEST_INSTALL_PACKAGES permission —
## that native piece must be added with the Android export/plugin setup and
## verified on a real device (see tools-royal/UPDATE-SETUP-AR.md). Any
## refusal is reported via install_failed, never hidden.
func open_installer(apk_path: String = "") -> Error:
	var path := apk_path if not apk_path.is_empty() else downloaded_apk_path
	if path.is_empty() or not path.to_lower().ends_with(".apk"):
		last_error = "no_apk_path"
		install_failed.emit(last_error)
		return ERR_INVALID_PARAMETER
	if not FileAccess.file_exists(path):
		last_error = "apk_not_found"
		install_failed.emit(last_error)
		return ERR_FILE_NOT_FOUND
	var absolute := ProjectSettings.globalize_path(path)
	var err := OS.shell_open(absolute)
	if err != OK:
		last_error = "shell_open_failed_%d" % err
		install_failed.emit(last_error)
		return err
	install_requested.emit(path)
	return OK


func _ensure_http_nodes() -> void:
	if _check_http == null:
		_check_http = HTTPRequest.new()
		_check_http.timeout = REQUEST_TIMEOUT_SEC
		_check_http.request_completed.connect(_on_check_completed)
		add_child(_check_http)
	if _download_http == null:
		_download_http = HTTPRequest.new()
		_download_http.timeout = 0.0 # large APK: progress, not a fixed deadline
		_download_http.request_completed.connect(_on_download_completed)
		add_child(_download_http)


func _delete_quietly(path: String) -> void:
	if not path.is_empty() and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
