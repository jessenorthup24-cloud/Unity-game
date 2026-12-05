extends CanvasLayer
## OTA updater (autoload "Updater").
## On launch it checks the latest GitHub Release. If its build number is newer than this build,
## it offers to download the APK and hands it to Android's installer.

const REPO := "jessenorthup24-cloud/Unity-game"
const API_URL := "https://api.github.com/repos/" + REPO + "/releases/latest"
const APK_PATH := "user://update.apk"

var current_build := 1
var _latest_build := 0
var _apk_url := ""
var _page_url := ""
var _http: HTTPRequest
var _dl: HTTPRequest
var _panel: PanelContainer
var _msg: Label
var _bar: ProgressBar
var _btn_update: Button
var _btn_later: Button


func _ready() -> void:
	layer = 120   # above the loading screen (100), so it can be tapped while the island loads
	process_mode = Node.PROCESS_MODE_ALWAYS
	if FileAccess.file_exists("res://build.txt"):
		current_build = FileAccess.get_file_as_string("res://build.txt").strip_edges().to_int()
	_http = HTTPRequest.new()
	_http.timeout = 15.0
	add_child(_http)
	_http.request_completed.connect(_on_check)
	_dl = HTTPRequest.new()
	_dl.download_file = APK_PATH
	_dl.timeout = 300.0
	add_child(_dl)
	_dl.request_completed.connect(_on_download)
	_build_ui()
	await get_tree().create_timer(2.0).timeout
	check_now()


func version_text() -> String:
	return "v1.0.%d" % current_build


func check_now() -> void:
	if _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http.request(API_URL, ["User-Agent: Backroads", "Accept: application/vnd.github+json"])


func _process(_d: float) -> void:
	if _bar.visible and _dl.get_body_size() > 0:
		_bar.value = 100.0 * _dl.get_downloaded_bytes() / _dl.get_body_size()


func _on_check(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if typeof(data) != TYPE_DICTIONARY:
		return
	var tag := str(data.get("tag_name", ""))
	_latest_build = tag.trim_prefix("build-").to_int()
	_page_url = str(data.get("html_url", ""))
	for a in data.get("assets", []):
		if str(a.get("name", "")).ends_with(".apk"):
			_apk_url = str(a.get("browser_download_url", ""))
	if _latest_build > current_build and _apk_url != "":
		_msg.text = "Update available!\nv1.0.%d  (you have %s)" % [_latest_build, version_text()]
		_panel.visible = true


func _start_update() -> void:
	Settings.save()
	if OS.get_name() != "Android":
		OS.shell_open(_page_url)
		_panel.visible = false
		return
	_btn_update.disabled = true
	_btn_later.visible = false
	_msg.text = "Downloading update..."
	_bar.visible = true
	_bar.value = 0
	var err := _dl.request(_apk_url, ["User-Agent: Backroads"])
	if err != OK:
		_fallback()


func _on_download(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	_bar.visible = false
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fallback()
		return
	_msg.text = "Tap INSTALL on the next screen.\n(Allow installs from this app if asked.)"
	_btn_update.disabled = false
	_btn_update.text = "INSTALL"
	_btn_later.visible = true
	_install()


func _install() -> void:
	var err := OS.shell_open(ProjectSettings.globalize_path(APK_PATH))
	if err != OK:
		_fallback()


func _fallback() -> void:
	# If the in-app install doesn't work, let the browser download it instead.
	_msg.text = "Opening the download in your browser..."
	OS.shell_open(_apk_url)


func _on_update_pressed() -> void:
	if _btn_update.text == "INSTALL":
		_install()
	else:
		_start_update()


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(560, 0)
	_panel.position = Vector2(-280, -160)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.12, 0.2, 0.96)
	sb.border_color = Color(1.0, 0.8, 0.15)
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(22)
	sb.set_content_margin_all(30)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.visible = false
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 20)
	_panel.add_child(v)
	_msg = Label.new()
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg.add_theme_font_size_override("font_size", 32)
	v.add_child(_msg)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(0, 30)
	_bar.visible = false
	v.add_child(_bar)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 20)
	v.add_child(h)
	_btn_later = _button("LATER", Color(0.35, 0.37, 0.45))
	_btn_later.pressed.connect(func() -> void: _panel.visible = false)
	h.add_child(_btn_later)
	_btn_update = _button("UPDATE", Color(0.95, 0.6, 0.1))
	_btn_update.pressed.connect(_on_update_pressed)
	h.add_child(_btn_update)


func _button(text: String, c: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(210, 80)
	b.add_theme_font_size_override("font_size", 32)
	for state in ["normal", "hover", "pressed", "focus"]:
		var s := StyleBoxFlat.new()
		s.bg_color = c if state != "pressed" else c.darkened(0.2)
		s.set_corner_radius_all(16)
		b.add_theme_stylebox_override(state, s)
	return b
