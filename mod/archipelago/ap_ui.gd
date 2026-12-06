extends CanvasLayer
## Connect panel + message log for the Archipelago client.
## Press F8 in game to show/hide. Built entirely in code, so no .tscn is needed.

const SETTINGS_PATH := "user://archipelago_connect.cfg"
const TOGGLE_KEY := KEY_F8
const MAX_LOG_LINES := 5
const LOG_SECONDS := 8.0
# Server boilerplate that isn't useful in game.
const HIDDEN_MESSAGES := ["Now that you are connected", "Warning: your client does not support compressed"]

var ap: Node  # ap_client.gd instance, set by the bridge

var _panel: PanelContainer
var _server: LineEdit
var _slot: LineEdit
var _password: LineEdit
var _status: Label
var _log: Label
var _log_lines: Array = []  # [text, time added]
var _hint: Label


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_load_settings()
	ap.message.connect(_on_message)
	ap.connected.connect(_on_connected)
	ap.disconnected.connect(_on_disconnected)
	ap.connection_refused.connect(func(e): _status.text = "Refused: " + ", ".join(e))


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == TOGGLE_KEY:
		_panel.visible = not _panel.visible
		_hint.visible = not _panel.visible and not ap.is_connected_to_ap
		if _panel.visible:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # first-person game captures the mouse
		get_viewport().set_input_as_handled()


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(20, 20)
	_panel.custom_minimum_size = Vector2(360, 0)
	add_child(_panel)

	var box := VBoxContainer.new()
	_panel.add_child(box)

	var title := Label.new()
	title.text = "Archipelago  (F8 to hide)"
	box.add_child(title)

	_server = _field(box, "Server", "archipelago.gg:38281")
	_slot = _field(box, "Slot name", "")
	_password = _field(box, "Password", "")
	_password.secret = true

	var btn := Button.new()
	btn.text = "Connect"
	btn.pressed.connect(_on_connect_pressed)
	box.add_child(btn)

	_status = Label.new()
	_status.text = "Not connected"
	box.add_child(_status)
	_panel.visible = false  # stay out of the way until F8

	_hint = Label.new()
	_hint.text = "Archipelago: press F8 to connect"
	_hint.position = Vector2(30, 8)
	_hint.add_theme_font_size_override("font_size", 10)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 4)
	add_child(_hint)

	# Message log: small text in the top-left corner, above where the shop panel
	# starts, wrapping instead of running across the screen.
	_log = Label.new()
	_log.position = Vector2(30, 24)
	_log.size = Vector2(330, 120)
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log.add_theme_font_size_override("font_size", 10)
	_log.add_theme_color_override("font_outline_color", Color.BLACK)
	_log.add_theme_constant_override("outline_size", 3)
	add_child(_log)


func _field(parent: Node, label: String, placeholder: String) -> LineEdit:
	var l := Label.new()
	l.text = label
	parent.add_child(l)
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	parent.add_child(e)
	return e


func _on_connect_pressed() -> void:
	_save_settings()
	_status.text = "Connecting..."
	ap.connect_to_server(_server.text, _slot.text, _password.text)


func _on_connected(_slot_data: Dictionary) -> void:
	_status.text = "Connected"
	_panel.visible = false
	_hint.visible = false


func _on_disconnected(reason: String) -> void:
	_status.text = "Disconnected: " + reason
	_hint.text = "Archipelago: disconnected - press F8 to reconnect"
	_hint.visible = not _panel.visible


func _on_message(text: String) -> void:
	for hidden in HIDDEN_MESSAGES:
		if text.begins_with(hidden):
			return
	_log_lines.append([text, Time.get_ticks_msec() / 1000.0])
	while _log_lines.size() > MAX_LOG_LINES:
		_log_lines.pop_front()
	_redraw_log()


func _process(_delta: float) -> void:
	# Fade out old messages.
	var now := Time.get_ticks_msec() / 1000.0
	var changed := false
	while not _log_lines.is_empty() and now - _log_lines[0][1] > LOG_SECONDS:
		_log_lines.pop_front()
		changed = true
	if changed:
		_redraw_log()


func _redraw_log() -> void:
	var texts: Array[String] = []
	for line in _log_lines:
		texts.append(line[0])
	_log.text = "\n".join(texts)


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_server.text = cfg.get_value("ap", "server", "")
		_slot.text = cfg.get_value("ap", "slot", "")


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("ap", "server", _server.text)
	cfg.set_value("ap", "slot", _slot.text)
	cfg.save(SETTINGS_PATH)
