extends Node
## 本机 WebSocket 客户端：连接 Python 语音服务 ws://127.0.0.1:8765
## 只负责收发 JSON，不涉及任何音频/AI 逻辑。

signal state_changed(value: String)
signal transcript_received(text: String)
signal response_received(text: String)
signal server_error(message: String)
signal connection_changed(connected: bool)

const URL := "ws://127.0.0.1:8765"
const RETRY_SEC := 3.0

var _peer: WebSocketPeer
var _connected := false
var _retry := RETRY_SEC


func _ready() -> void:
	_connect()


func _connect() -> void:
	_peer = WebSocketPeer.new()
	var err := _peer.connect_to_url(URL)
	if err != OK:
		push_warning("[VOICE] connect_to_url 失败: %d" % err)
	else:
		print("[VOICE] 正在连接 ", URL)


func _process(delta: float) -> void:
	if _peer == null:
		return
	_peer.poll()
	match _peer.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _connected:
				_connected = true
				_retry = RETRY_SEC
				print("[VOICE] 已连接")
				connection_changed.emit(true)
			while _peer.get_available_packet_count() > 0:
				_handle(_peer.get_packet().get_string_from_utf8())
		WebSocketPeer.STATE_CLOSED:
			if _connected:
				_connected = false
				print("[VOICE] 连接断开")
				connection_changed.emit(false)
			_retry -= delta
			if _retry <= 0.0:
				_retry = RETRY_SEC
				_connect()


func is_connected_to_service() -> bool:
	return _connected


func send_listen() -> bool:
	if not _connected:
		return false
	var err := _peer.send_text(JSON.stringify({"cmd": "listen"}))
	if err != OK:
		push_warning("[VOICE] 发送失败: %d" % err)
		return false
	print("[VOICE] → listen")
	return true


func _handle(text: String) -> void:
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("[VOICE] 非法消息: " + text)
		return
	var ev := String(data.get("event", ""))
	print("[VOICE] ← ", data)
	match ev:
		"state":
			state_changed.emit(String(data.get("value", "idle")))
		"transcript":
			transcript_received.emit(String(data.get("text", "")))
		"response":
			response_received.emit(String(data.get("text", "")))
		"error":
			server_error.emit(String(data.get("message", "未知错误")))
