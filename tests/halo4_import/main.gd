extends Node3D
## CORTANA-004A：独立 GLB 导入兼容性测试。不涉及 prototype/。

var _model: Node3D
var _cam: Camera3D
var _anim: AnimationPlayer
var _center := Vector3.ZERO
var _size := Vector3.ONE
var _dist := 4.0

var _frame := 0
var _shot_dir := ""
var _preview := 1
var _hard_stop := 600
var _caps := [
	{"deg": 180.0, "t": 0.0, "name": "front_rest"},
	{"deg": 90.0, "t": 0.0, "name": "side_right_rest"},
	{"deg": 0.0, "t": 0.0, "name": "back_rest"},
	{"deg": 135.0, "t": 0.0, "name": "three_quarter_rest"},
	{"deg": 180.0, "t": 7.6, "name": "front_anim_mid"},
	{"deg": 180.0, "t": 3.8, "name": "front_anim_quarter"},
]
var _cap_index := 0


func _ready() -> void:
	_parse_args()
	_add_light()
	_load_model()
	_place_camera(0.0)
	_report()


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot_dir = a.split("=", true, 1)[1]
		elif a.begins_with("--preview="):
			_preview = maxi(1, int(a.split("=", true, 1)[1]))


func _add_light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -25, 0)
	sun.light_energy = 2.0
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.025, 0.035)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.35, 0.4, 0.5)
	e.ambient_light_energy = 1.0
	env.environment = e
	add_child(env)


func _load_model() -> void:
	var packed: PackedScene = load("res://models/cortana.glb")
	print("[CHECK] glb 资源类型: ", packed)
	if packed == null:
		push_error("GLB 加载失败")
		get_tree().quit(2)
		return
	_model = packed.instantiate()
	add_child(_model)

	# 世界包围盒：蒙皮网格的 AABB 与节点变换不一致，改用骨骼静置位置估算
	var aabb := AABB()
	var first := true
	for sk in _collect(_model, "Skeleton3D"):
		for i in sk.get_bone_count():
			var p: Vector3 = sk.global_transform * sk.get_bone_global_rest(i).origin
			if first:
				aabb = AABB(p, Vector3.ZERO)
				first = false
			else:
				aabb = aabb.expand(p)
	if first:
		for mi in _collect(_model, "MeshInstance3D"):
			var b: AABB = mi.get_aabb()
			for i in 8:
				var p: Vector3 = mi.global_transform * b.get_endpoint(i)
				if first:
					aabb = AABB(p, Vector3.ZERO)
					first = false
				else:
					aabb = aabb.expand(p)
	_center = aabb.get_center()
	_size = aabb.size
	if _size.y < 0.1:
		_size.y = 1.747
	_dist = maxf(_size.y, 0.5) * 1.55
	print("[CHECK] 包围盒 center=", _center, " size=", _size)


func _place_camera(deg: float) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.name = "CheckCam"
		_cam.fov = 42.0
		add_child(_cam)
		_cam.current = true
	var rad := deg_to_rad(deg)
	var pos := _center + Vector3(sin(rad) * _dist, _size.y * 0.06, cos(rad) * _dist)
	_cam.look_at_from_position(pos, _center, Vector3.UP)


func _report() -> void:
	print("========== Godot 导入检查 ==========")
	print("[CHECK] Godot: ", Engine.get_version_info().get("string", "?"))
	print("[CHECK] 渲染: ", RenderingServer.get_current_rendering_method(), " / ",
		RenderingServer.get_current_rendering_driver_name())

	var meshes := _collect(_model, "MeshInstance3D")
	print("[CHECK] MeshInstance3D 数量: ", meshes.size())
	for mi in meshes:
		var mat: Material = mi.get_active_material(0)
		print("  - mesh=", mi.name, " surface=", mi.mesh.get_surface_count(),
			" material=", mat.get_class() if mat else "null",
			" res=", (mat.resource_name if mat else "-"))
		if mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			var tex := sm.albedo_texture
			print("      albedo_tex=", (tex.resource_path if tex else "null"),
				" emission_on=", sm.emission_enabled,
				" emission_energy=", sm.emission_energy_multiplier,
				" transparency=", sm.transparency,
				" cull_off=", sm.cull_mode == BaseMaterial3D.CULL_DISABLED)

	for sk in _collect(_model, "Skeleton3D"):
		print("[CHECK] Skeleton3D: ", sk.name, " 骨骼数=", sk.get_bone_count())

	var aps := _collect(_model, "AnimationPlayer")
	for ap_node in aps:
		var ap := ap_node as AnimationPlayer
		print("[CHECK] AnimationPlayer: ", ap.name, " 动画=", ap.get_animation_list())
		if _anim == null and ap.get_animation_list().size() > 0:
			_anim = ap
	if _anim:
		var list := _anim.get_animation_list()
		var an := list[0]
		var a := _anim.get_animation(an)
		print("[CHECK] 播放动画: ", an, " 长度=", "%.2f s" % a.length,
			" 轨道=", a.get_track_count())
		_anim.play(an)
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
	if _shot_dir == "":
		if _frame > _hard_stop:
			get_tree().quit(0)
		return
	if _cap_index >= _caps.size():
		if _frame > _hard_stop:
			print("[CHECK] 截图完成，退出")
			get_tree().quit(0)
		return
	var due := 40 * (_cap_index + 1)
	if _frame >= due:
		_capture(_cap_index)
		_cap_index += 1


func _capture(i: int) -> void:
	var cap: Dictionary = _caps[i]
	_place_camera(float(cap["deg"]))
	if _anim and _anim.get_animation_list().size() > 0:
		_anim.seek(float(cap["t"]), true)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if _preview > 1:
		img.resize(img.get_width() / _preview, img.get_height() / _preview,
			Image.INTERPOLATE_LANCZOS)
	var path := "%s/%s.png" % [_shot_dir, cap["name"]]
	var err := img.save_png(path)
	print("[CHECK] 截图 ", path, " err=", err, " ", img.get_width(), "x", img.get_height())
