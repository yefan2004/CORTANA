extends Node3D
## CORTANA-002B 原型主控：装配场景、ESC 退出、验证用截图。
## 只负责视觉层装配，不含任何 AI / 语音 / 数据库 / 系统控制逻辑。

const EnvironmentFX := preload("res://scripts/env_fx.gd")
const HologramFigure := preload("res://scripts/hologram_figure.gd")
const CortanaModel := preload("res://scripts/cortana_model.gd")
const VoiceLinkScript := preload("res://scripts/voice_link.gd")

## 回滚开关：false = 回到程序化占位人偶（hologram_figure.gd 完全未改动）
const USE_REAL_MODEL := true

var _voice_link: Node
var _model_node: Node
var _user_label: Label
var _cortana_label: Label
var _status_label: Label
var _voice_busy := false
var _voice_test_frames: Array = []

var _frames := 0
var _shot_path := ""
var _shot_at := -1
var _esc_test_at := -1
var _shot_div := 1
var _esc_sent := false
var _finishing := false


func _ready() -> void:
	_parse_args()
	_build_camera()
	_attach("EnvironmentFX", EnvironmentFX)
	if USE_REAL_MODEL:
		_attach("CortanaModel", CortanaModel)
	else:
		_attach("HologramFigure", HologramFigure)
	_report_environment()
	_build_ui()
	_attach_voice_link()
	print("[CHECK] 场景装配完成，一级子节点数=", get_child_count())


func _parse_args() -> void:
	# 仅用于自动验证；正常启动时不需要任何参数。
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			_shot_path = arg.split("=", true, 1)[1]
			if _shot_at < 0:
				_shot_at = 150
		elif arg.begins_with("--frames="):
			_shot_at = int(arg.split("=", true, 1)[1])
		elif arg.begins_with("--preview="):
			# 仅用于把截图缩小后便于查看，不影响实际渲染分辨率
			_shot_div = maxi(1, int(arg.split("=", true, 1)[1]))
		elif arg.begins_with("--esc-test="):
			_esc_test_at = int(arg.split("=", true, 1)[1])
		elif arg.begins_with("--voice-test="):
			for s in arg.split("=", true, 1)[1].split(",", false):
				_voice_test_frames.append(int(s))


func _build_camera() -> void:
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.fov = 42.0
	cam.near = 0.05
	cam.far = 80.0
	add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.25, 3.70), Vector3(0.0, 0.95, 0.0), Vector3.UP)
	cam.current = true


func _attach(node_name: String, script: Script) -> void:
	var node := Node3D.new()
	node.name = node_name
	node.set_script(script)
	add_child(node)


func _report_environment() -> void:
	print("=========== CORTANA 全息原型 ===========")
	print("[CHECK] Godot: ", Engine.get_version_info().get("string", "?"))
	print("[CHECK] 渲染方法/驱动: ", RenderingServer.get_current_rendering_method(),
		" / ", RenderingServer.get_current_rendering_driver_name())
	print("[CHECK] GPU: ", RenderingServer.get_video_adapter_vendor(), " - ",
		RenderingServer.get_video_adapter_name())
	print("[CHECK] 窗口模式(3=全屏): ", DisplayServer.window_get_mode(),
		" 屏幕: ", DisplayServer.screen_get_size())
	print("========================================")


func _unhandled_input(event: InputEvent) -> void:
	# ESC 退出：同时覆盖原始按键与 ui_cancel 动作映射。
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			if key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE:
				_quit_by_escape("原始 ESC 按键")
				return
			if key.keycode == KEY_F2 or key.physical_keycode == KEY_F2:
				_start_listen()
				return
	if event.is_action_pressed("ui_cancel"):
		_quit_by_escape("ui_cancel 动作")


func _quit_by_escape(source: String) -> void:
	if _finishing:
		return
	_finishing = true
	print("[CHECK] 收到退出指令（", source, "），窗口模式=", DisplayServer.window_get_mode())
	print("[CHECK] ESC 正常退出")
	get_tree().quit(0)


func _process(_delta: float) -> void:
	_frames += 1

	# 自动验证：按帧号注入 F2（与真实按键走同一条 _unhandled_input 路径）
	if _voice_test_frames.has(_frames):
		_inject_key(KEY_F2)

	# 可选：把待机动画的实际状态打印出来，用于验证动画确实在运行
	if _frames % 60 == 0:
		if USE_REAL_MODEL:
			var fig := get_node_or_null("CortanaModel")
			if fig != null:
				print("[CHECK] 帧 %d 动画: %s" % [_frames, fig.debug_state()])
		else:
			var body := get_node_or_null("HologramFigure/Body")
			var head := get_node_or_null("HologramFigure/Body/HeadPivot")
			if body != null and head != null:
				print("[CHECK] 帧 %d 动画: Body.y=%.4f Body.rot.y=%.4f Head.rot.y=%.4f Head.rot.x=%.4f" % [
					_frames, body.position.y, body.rotation.y, head.rotation.y, head.rotation.x])

	# 自动验证：注入一次真实 ESC 按键事件，走完整输入管线
	if _esc_test_at > 0 and not _esc_sent and _frames >= _esc_test_at:
		_esc_sent = true
		_send_escape_event()
		return

	if _shot_at > 0 and _frames >= _shot_at:
		_finish_with_screenshot()


func _send_escape_event() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.physical_keycode = KEY_ESCAPE
	ev.pressed = true
	print("[CHECK] 注入 ESC 事件，测试退出路径")
	Input.parse_input_event(ev)


func _finish_with_screenshot() -> void:
	if _finishing:
		return
	_finishing = true
	await RenderingServer.frame_post_draw

	if _shot_path != "":
		var img: Image = get_viewport().get_texture().get_image()
		_sample_pixels(img)
		if _shot_div > 1:
			img.resize(img.get_width() / _shot_div, img.get_height() / _shot_div,
				Image.INTERPOLATE_LANCZOS)
		var err := img.save_png(_shot_path)
		print("[CHECK] 截图: ", _shot_path, " err=", err,
			" 尺寸=", img.get_width(), "x", img.get_height())

	print("[CHECK] 运行 %d 帧, FPS=%d, 窗口模式=%d, 窗口尺寸=%s" % [
		_frames, Engine.get_frames_per_second(),
		DisplayServer.window_get_mode(), str(DisplayServer.window_get_size())])
	print("[CHECK] 正常退出")
	get_tree().quit(0)


func _sample_pixels(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var points: Array[Vector2i] = [
		Vector2i(w / 2, h / 2), Vector2i(w / 2, int(h * 0.12)),
		Vector2i(int(w * 0.06), h / 2), Vector2i(w / 2, int(h * 0.95))]
	var out: Array[String] = []
	for p in points:
		out.append(str(img.get_pixelv(p)))
	print("[CHECK] 像素采样(中心/上/左/下): ", out)


# ============ 语音 UI 与 WebSocket 接线 ============

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "VoiceUI"
	layer.layer = 10
	add_child(layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	box.offset_left = 240.0
	box.offset_right = -240.0
	box.offset_top = -340.0
	box.offset_bottom = -70.0
	box.add_theme_constant_override("separation", 16)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)

	_user_label = _make_label(34, Color(0.55, 0.88, 1.0))
	_cortana_label = _make_label(34, Color(0.88, 0.96, 1.0))
	box.add_child(_user_label)
	box.add_child(_cortana_label)

	_status_label = _make_label(32, Color(0.55, 0.95, 1.0))
	root.add_child(_status_label)
	var vp := get_viewport().get_visible_rect().size
	_status_label.position = Vector2(vp.x - 640.0, 40.0)
	_status_label.size = Vector2(580.0, 60.0)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_set_status("IDLE", false)


func _make_label(font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _attach_voice_link() -> void:
	_model_node = get_node_or_null("CortanaModel")
	_voice_link = Node.new()
	_voice_link.name = "VoiceLink"
	_voice_link.set_script(VoiceLinkScript)
	add_child(_voice_link)
	_voice_link.state_changed.connect(_on_voice_state)
	_voice_link.transcript_received.connect(_on_voice_transcript)
	_voice_link.response_received.connect(_on_voice_response)
	_voice_link.server_error.connect(_on_voice_error)
	_voice_link.connection_changed.connect(_on_voice_connection)


func _start_listen() -> void:
	if _voice_busy:
		print("[VOICE] 正在处理中，忽略本次触发")
		return
	if _voice_link == null or not _voice_link.is_connected_to_service():
		_set_status("ERROR", true, "语音服务未连接 ws://127.0.0.1:8765")
		return
	if _voice_link.send_listen():
		_voice_busy = true
		_set_status("LISTENING", false)


func _on_voice_state(value: String) -> void:
	var v := value.to_upper()
	_set_status(v, v == "ERROR")
	if _model_node != null and _model_node.has_method("set_state"):
		_model_node.set_state(value)
	if value == "idle" or value == "error":
		_voice_busy = false


func _on_voice_transcript(text: String) -> void:
	if _user_label:
		_user_label.text = "你：" + text


func _on_voice_response(text: String) -> void:
	if _cortana_label:
		_cortana_label.text = "柯塔娜：" + text


func _on_voice_error(message: String) -> void:
	_voice_busy = false
	_set_status("ERROR", true, message)
	if _cortana_label:
		_cortana_label.text = "⚠ " + message


func _on_voice_connection(connected: bool) -> void:
	if connected:
		_set_status("IDLE", false)
	else:
		_voice_busy = false
		_set_status("ERROR", true, "WebSocket 已断开，正在重连…")


func _set_status(text: String, is_error: bool, detail: String = "") -> void:
	if _status_label == null:
		return
	var shown := text
	if detail != "":
		shown += "  |  " + detail
	_status_label.text = shown
	_status_label.add_theme_color_override(
		"font_color", Color(1.0, 0.45, 0.45) if is_error else Color(0.55, 0.95, 1.0))
	print("[STATUS] ", shown)


func _inject_key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	print("[CHECK] 注入按键 ", OS.get_keycode_string(code))
	Input.parse_input_event(ev)
