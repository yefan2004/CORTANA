extends Node3D
## CORTANA-004B：验证 cortana_idle.glb 中 Idle 与 Twerking 均能播放。

var _model: Node3D
var _cam: Camera3D
var _ap: AnimationPlayer
var _center := Vector3.ZERO
var _size := Vector3.ONE
var _dist := 3.0
var _frame := 0
var _out := ""
var _caps := [
	{"anim": "Idle", "t": 0.0, "deg": 180.0, "name": "idle_t0_front"},
	{"anim": "Idle", "t": 1.25, "deg": 180.0, "name": "idle_t1.25_front"},
	{"anim": "Idle", "t": 3.75, "deg": 180.0, "name": "idle_t3.75_front"},
	{"anim": "Idle", "t": 1.25, "deg": 90.0, "name": "idle_t1.25_side"},
	{"anim": "Twerking", "t": 2.0, "deg": 180.0, "name": "twerking_t2_front"},
	{"anim": "Twerking", "t": 6.0, "deg": 180.0, "name": "twerking_t6_front"},
]
var _i := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_out = a.split("=", true, 1)[1]

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -25, 0)
	sun.light_energy = 2.0
	add_child(sun)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.025, 0.035)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.4, 0.45, 0.55)
	e.ambient_light_energy = 1.2
	env.environment = e
	add_child(env)

	var packed: PackedScene = load("res://models/cortana_idle.glb")
	if packed == null:
		push_error("加载失败")
		get_tree().quit(2)
		return
	_model = packed.instantiate()
	add_child(_model)

	var mn := Vector3(1e9, 1e9, 1e9)
	var mx := Vector3(-1e9, -1e9, -1e9)
	for sk in _collect(_model, "Skeleton3D"):
		for i in sk.get_bone_count():
			var p: Vector3 = sk.global_transform * sk.get_bone_global_rest(i).origin
			mn = mn.min(p)
			mx = mx.max(p)
	print("[DBG] 静置骨骼包围盒 y=[%.3f, %.3f]" % [mn.y, mx.y], " 模型根位置=", _model.global_position)

	# 取 Idle 起始姿态下的骨骼包围盒，再补头顶/脚底余量
	var ap0: AnimationPlayer = null
	for apn in _collect(_model, "AnimationPlayer"):
		ap0 = apn as AnimationPlayer
	if ap0 and ap0.has_animation("Idle"):
		ap0.play("Idle")
		ap0.seek(0.0, true)
	var bmn := Vector3(1e9, 1e9, 1e9)
	var bmx := Vector3(-1e9, -1e9, -1e9)
	for sk in _collect(_model, "Skeleton3D"):
		for i in sk.get_bone_count():
			var p2: Vector3 = sk.global_transform * sk.get_bone_global_pose(i).origin
			bmn = bmn.min(p2)
			bmx = bmx.max(p2)
	bmn.y -= 0.05
	bmx.y += 0.15
	_center = (bmn + bmx) * 0.5
	_size = bmx - bmn
	var vfov := deg_to_rad(42.0)
	_dist = (_size.y * 1.22) / (2.0 * tan(vfov * 0.5))
	print("[DBG] 姿态骨骼包围盒 y=[%.3f, %.3f] 取景距离=%.2f m" % [bmn.y, bmx.y, _dist])

	_cam = Camera3D.new()
	_cam.fov = 42.0
	add_child(_cam)
	_cam.current = true

	print("========== 004B Godot 验证 ==========")
	print("[CHECK] Godot: ", Engine.get_version_info().get("string", "?"))
	var meshes := _collect(_model, "MeshInstance3D")
	print("[CHECK] 网格数=", meshes.size(), " 骨骼高度=%.3f m" % _size.y)
	for mi in meshes:
		var mat: Material = mi.get_active_material(0)
		var tex_note := "no-tex"
		if mat is StandardMaterial3D and (mat as StandardMaterial3D).albedo_texture:
			tex_note = "tex:" + (mat as StandardMaterial3D).albedo_texture.resource_path.get_file()
		print("  - ", mi.name, " mat=", (mat.resource_name if mat else "null"), " ", tex_note)
	for sk2 in _collect(_model, "Skeleton3D"):
		print("[CHECK] 骨骼数=", sk2.get_bone_count())
	for apn in _collect(_model, "AnimationPlayer"):
		_ap = apn as AnimationPlayer
		print("[CHECK] 动画列表=", _ap.get_animation_list())
		for an in _ap.get_animation_list():
			print("     - ", an, " 长度=%.2f s" % _ap.get_animation(an).length)
	print("====================================")


func _collect(root: Node, cls: String) -> Array[Node]:
	var out: Array[Node] = []
	for c in root.get_children():
		if c.is_class(cls):
			out.append(c)
		out.append_array(_collect(c, cls))
	return out


func _process(_delta: float) -> void:
	_frame += 1
	if _out == "":
		if _frame > 300:
			get_tree().quit(0)
		return
	if _i >= _caps.size():
		if _frame > 420:
			print("[CHECK] 完成")
			get_tree().quit(0)
		return
	if _frame >= 40 * (_i + 1):
		_capture(_i)
		_i += 1


func _capture(idx: int) -> void:
	var c: Dictionary = _caps[idx]
	var anim_name := String(c["anim"])
	if _ap.has_animation(anim_name):
		_ap.play(anim_name)
		_ap.seek(float(c["t"]), true)
	else:
		push_error("缺少动画 " + anim_name)
	var rad := deg_to_rad(float(c["deg"]))
	_cam.look_at_from_position(
		_center + Vector3(sin(rad) * _dist, 0.0, cos(rad) * _dist),
		_center, Vector3.UP)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [_out, c["name"]]
	var err := img.save_png(path)
	print("[SHOT] ", path, " err=", err, " anim=", anim_name, " t=", c["t"],
		" 当前动画=", _ap.current_animation,
		" 播放位置=%.2f" % _ap.current_animation_position)
	_report_pose_delta(anim_name, float(c["t"]))


func _bone_pose_snapshot() -> Array:
	var out: Array = []
	for sk in _collect(_model, "Skeleton3D"):
		for i in sk.get_bone_count():
			out.append(sk.get_bone_pose_rotation(i))
	return out


func _report_pose_delta(anim_name: String, t: float) -> void:
	# 与同一动画 t=0 的姿态比较，证明动画确实在驱动骨骼
	_ap.play(anim_name)
	_ap.seek(0.0, true)
	var a := _bone_pose_snapshot()
	_ap.seek(t, true)
	var b := _bone_pose_snapshot()
	var worst := 0.0
	for i in min(a.size(), b.size()):
		worst = maxf(worst, rad_to_deg(a[i].angle_to(b[i])))
	print("    骨骼姿态差(相对 t=0): 最大 %.3f° (骨骼数 %d)" % [worst, a.size()])
