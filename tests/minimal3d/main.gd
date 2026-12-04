extends Node3D
## CORTANA-002A 最小 3D 渲染验证脚本。
## 全部几何体程序化生成，不引用任何外部模型资源。
## 用法：godot --path . [--rendering-method forward_plus|gl_compatibility] \
##        [--fullscreen] -- --frames=180 --shot=/tmp/x.png

var _frames := 0
var _max_frames := 180
var _shot_path := ""
var _shots_done := false
var _hard_deadline := 0

var _model: Node3D


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="):
			_max_frames = int(arg.split("=")[1])
		elif arg.begins_with("--shot="):
			_shot_path = arg.split("=")[1]
	_hard_deadline = _max_frames + 300
	_build_scene()
	_report_environment()


func _build_scene() -> void:
	# 相机
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.fov = 60.0
	add_child(cam)
	# 必须在节点入树后调整朝向
	cam.look_at_from_position(Vector3(2.8, 1.9, 3.6), Vector3(0.0, 0.55, 0.0), Vector3.UP)

	# 平行光（带阴影，用于验证阴影贴图管线）
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.rotation_degrees = Vector3(-42.0, -38.0, 0.0)
	sun.light_energy = 1.8
	sun.shadow_enabled = true
	add_child(sun)

	# 环境（程序化天空 + ACES 色调映射，验证 HDR/后处理）
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	world_env.environment = env
	add_child(world_env)

	_model = Node3D.new()
	_model.name = "Model"
	add_child(_model)

	# 主体：立方体
	var box := MeshInstance3D.new()
	box.name = "Cube"
	box.mesh = BoxMesh.new()
	box.scale = Vector3.ONE * 1.1
	box.position = Vector3(0.0, 0.55, 0.0)
	_model.add_child(box)

	# 上方圆环
	var torus := MeshInstance3D.new()
	torus.name = "Torus"
	var torus_mesh := TorusMesh.new()
	torus_mesh.inner_radius = 0.55
	torus_mesh.outer_radius = 0.85
	torus.mesh = torus_mesh
	torus.position = Vector3(0.0, 2.1, 0.0)
	torus.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_model.add_child(torus)

	# 地面
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(14.0, 14.0)
	ground.mesh = plane
	add_child(ground)

	print("[CHECK] 场景构建完成，子节点数=", get_child_count())


func _report_environment() -> void:
	print("========== CORTANA-002A 渲染环境 ==========")
	print("[CHECK] Godot 版本: ", Engine.get_version_info())
	print("[CHECK] 渲染驱动: ", RenderingServer.get_current_rendering_driver_name())
	print("[CHECK] 渲染方法: ", RenderingServer.get_current_rendering_method())
	print("[CHECK] GPU 厂商: ", RenderingServer.get_video_adapter_vendor())
	print("[CHECK] GPU 型号: ", RenderingServer.get_video_adapter_name())
	print("[CHECK] 设备类型: ", RenderingServer.get_video_adapter_type())
	print("[CHECK] API 版本: ", RenderingServer.get_video_adapter_api_version())
	print("[CHECK] 窗口模式: ", DisplayServer.window_get_mode())
	print("[CHECK] 窗口尺寸: ", DisplayServer.window_get_size())
	print("[CHECK] 屏幕尺寸: ", DisplayServer.screen_get_size())
	print("[CHECK] 目标帧数: ", _max_frames)
	print("==========================================")


func _process(delta: float) -> void:
	_frames += 1
	if _model:
		_model.rotation.y += delta * 0.7

	if _frames == 30:
		print("[CHECK] 第 30 帧 FPS=", Engine.get_frames_per_second(),
			" 帧时间=", "%.2f ms" % (delta * 1000.0))

	if not _shots_done and _frames >= _max_frames - 1:
		_shots_done = true
		_take_shot_and_finish()
		return

	# 兜底：截图流程异常时不至于永久挂起
	if _frames > _hard_deadline:
		push_warning("达到兜底帧数上限，强制退出")
		get_tree().quit(1)


func _take_shot_and_finish() -> void:
	if _shot_path != "":
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		var err := img.save_png(_shot_path)
		print("[CHECK] 截图保存: ", _shot_path, " err=", err,
			" 尺寸=", img.get_width(), "x", img.get_height())
		if err == OK:
			_report_pixels(img)
	else:
		await get_tree().process_frame

	print("[CHECK] 渲染完成，总帧数=", _frames,
		" 运行 FPS=", Engine.get_frames_per_second())
	print("[CHECK] 正常退出")
	get_tree().quit(0)


func _report_pixels(img: Image) -> void:
	# 采样若干点，确认画面不是纯色/黑屏
	var w := img.get_width()
	var h := img.get_height()
	var colors: Array[String] = []
	for p in [Vector2i(w / 2, h / 2), Vector2i(w / 4, h / 4),
			Vector2i(w * 3 / 4, h / 4), Vector2i(w / 2, h * 9 / 10)]:
		colors.append(str(img.get_pixelv(p)))
	print("[CHECK] 像素采样(中心/左上/右上/底部): ", colors)
