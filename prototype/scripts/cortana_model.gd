extends Node3D
## CORTANA 正式模型层：Halo 4 Cortana（cortana_idle.glb）+ 全息投影底座。
## 保留 hologram_figure.gd 不动，回滚只需把 main.gd 的 USE_REAL_MODEL 改为 false。
## 本脚本只做“装配 + 播放 Idle”，不含任何 AI / 语音逻辑。

const HOLO_SHADER: Shader = preload("res://shaders/hologram.gdshader")
const MODEL_PATH := "res://assets/models/cortana_idle.glb"
const IDLE_ANIM := "Idle"
const SECONDARY_ANIM := "Twerking"   # 保留在模型里，但不自动播放

var _field_mat: ShaderMaterial
var _field: MeshInstance3D
var _scan_ring: MeshInstance3D
var _rings: Array[Node3D] = []
var _model: Node3D
var _ap: AnimationPlayer
var _t := 0.0
var _state := "idle"


func _ready() -> void:
	_build_projection_base()
	_load_model()


# ---------- 全息投影底座（与占位人偶一致的视觉语言） ----------

func _build_projection_base() -> void:
	_field_mat = ShaderMaterial.new()
	_field_mat.shader = HOLO_SHADER
	_field_mat.set_shader_parameter("alpha_base", 0.003)
	_field_mat.set_shader_parameter("alpha_rim", 0.060)
	_field_mat.set_shader_parameter("scan_density", 240.0)

	for i in 2:
		var ring := Node3D.new()
		ring.name = "BaseRing%d" % i
		ring.position = Vector3(0.0, 0.015 + float(i) * 0.012, 0.0)
		add_child(ring)

		var torus := TorusMesh.new()
		torus.inner_radius = 0.56 + float(i) * 0.13
		torus.outer_radius = 0.585 + float(i) * 0.13
		torus.rings = 64
		torus.ring_segments = 8
		var mi := MeshInstance3D.new()
		mi.mesh = torus
		mi.material_override = _field_mat
		mi.scale = Vector3(1.0, 0.35, 1.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.add_child(mi)
		_rings.append(ring)

	var field := MeshInstance3D.new()
	field.name = "ContainmentField"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.62
	cyl.bottom_radius = 0.62
	cyl.height = 2.35
	cyl.cap_top = false
	cyl.cap_bottom = false
	cyl.radial_segments = 48
	cyl.rings = 1
	field.mesh = cyl
	field.material_override = _field_mat
	field.position = Vector3(0.0, 1.18, 0.0)
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(field)
	_field = field

	var scan := MeshInstance3D.new()
	scan.name = "ScanRing"
	var scan_mesh := TorusMesh.new()
	scan_mesh.inner_radius = 0.420
	scan_mesh.outer_radius = 0.446
	scan_mesh.rings = 64
	scan_mesh.ring_segments = 6
	scan.mesh = scan_mesh
	scan.material_override = _field_mat
	scan.scale = Vector3(1.0, 0.35, 1.0)
	scan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(scan)
	_scan_ring = scan


# ---------- 正式模型 ----------

func _load_model() -> void:
	var packed: PackedScene = load(MODEL_PATH)
	if packed == null:
		push_error("模型加载失败: " + MODEL_PATH)
		return

	_model = packed.instantiate()
	_model.name = "CortanaModel"
	# 模型在 Godot 中面向 -Z；相机在 +Z，需旋转 180° 才正对镜头
	_model.rotation.y = PI
	add_child(_model)

	# 落地：模型几何本身脚底就在 y=0（导出时已校正），此处不再按骨骼高度平移
	# （该骨架的骨骼静置空间比网格低约 1 m，用骨骼位置校正会把人抬到空中）
	_model.position.y = 0.0

	for n in _collect(_model, "AnimationPlayer"):
		_ap = n as AnimationPlayer
		break

	if _ap:
		var names := _ap.get_animation_list()
		if names.has(IDLE_ANIM):
			var a := _ap.get_animation(IDLE_ANIM)
			a.loop_mode = Animation.LOOP_LINEAR
			_ap.play(IDLE_ANIM)
			_ap.seek(0.0, true)
		else:
			push_error("模型缺少 " + IDLE_ANIM + " 动画")
	_report()


# ---------- 人物材质 ----------
# 005C：已移除自定义全息 Shader 绑定，人物直接使用 GLB 自带的原始材质
# （cortana_holo.gdshader 文件保留，但不再被人物引用）


func _bone_min_y() -> float:
	var m := 1e9
	for sk in _collect(_model, "Skeleton3D"):
		for i in sk.get_bone_count():
			m = minf(m, (sk.global_transform * sk.get_bone_global_rest(i).origin).y)
	return m if m < 1e8 else 0.0


func _report() -> void:
	print("----------- CORTANA 正式模型 -----------")
	print("[MODEL] 路径: ", MODEL_PATH)
	var meshes := _collect(_model, "MeshInstance3D")
	print("[MODEL] 网格数=", meshes.size())
	for mi in meshes:
		var mat: Material = mi.get_active_material(0)
		print("         ", mi.name, " material=", (mat.resource_name if mat else "null"))
	for sk in _collect(_model, "Skeleton3D"):
		print("[MODEL] 骨骼数=", sk.get_bone_count())
		var toe := -1
		for bi in sk.get_bone_count():
			if String(sk.get_bone_name(bi)).to_lower().contains("lefttoebase"):
				toe = bi
				break
		if toe >= 0:
			var d: Vector3 = (sk.global_transform.basis * sk.get_bone_global_pose(toe).basis.y).normalized()
			print("[MODEL] 左脚趾骨骼=", sk.get_bone_name(toe), " 朝向=(",
				"%.2f, %.2f, %.2f" % [d.x, d.y, d.z], ") → 相机在 +Z，",
				("正面朝向相机 ✅" if d.z > 0.5 else "背对相机 ❌"))
	if _ap:
		print("[MODEL] 动画列表=", _ap.get_animation_list(),
			" 当前=", _ap.current_animation,
			" 循环=", _ap.get_animation(IDLE_ANIM).loop_mode)
	print("[MODEL] 骨骼最低点 y=", "%.4f" % _bone_min_y(),
		" 模型位移 y=", "%.4f" % _model.position.y)

	# 屏幕构图检查：把脚底(0,0,0)与头顶(0,1.748,0)投影到屏幕
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var vp := get_viewport().get_visible_rect().size
		var feet := cam.unproject_position(Vector3(0.0, 0.0, 0.0))
		var head := cam.unproject_position(Vector3(0.0, 1.748, 0.0))
		print("[MODEL] 构图: 头顶屏幕 y=%.0f px（上边距 %.0f）  脚底 y=%.0f px（下边距 %.0f）视口高 %.0f"
			% [head.y, head.y, feet.y, vp.y - feet.y, vp.y])
		print("[MODEL] 人物占屏高 %.1f%%" % ((feet.y - head.y) / vp.y * 100.0))
	print("----------------------------------------")


func _collect(root: Node, cls: String) -> Array[Node]:
	var out: Array[Node] = []
	for c in root.get_children():
		if c.is_class(cls):
			out.append(c)
		out.append_array(_collect(c, cls))
	return out


func set_state(state: String) -> void:
	"""公开状态接口：只影响投影底座的扫描环速度，不改动画/骨骼/材质"""
	_state = state
	print("[MODEL] set_state(", state, ")")


func get_state() -> String:
	return _state


func debug_state() -> String:
	if _ap and _ap.current_animation != "":
		return "anim=%s t=%.2f loop=%d" % [
			_ap.current_animation, _ap.current_animation_position,
			int(_ap.get_animation(_ap.current_animation).loop_mode)]
	return "anim=none"


func _process(delta: float) -> void:
	_t += delta
	for i in _rings.size():
		_rings[i].rotation.y += delta * (0.22 + float(i) * 0.14)
	if _field:
		_field.rotation.y -= delta * 0.06
	if _scan_ring:
		var spd := 1.0
		match _state:
			"listening":
				spd = 1.8
			"thinking":
				spd = 2.6
			"speaking":
				spd = 1.3
		_scan_ring.position.y = 0.06 + fmod(_t * 0.42 * spd, 2.30)
		_scan_ring.rotation.y += delta * 0.35
	if _field_mat:
		_field_mat.set_shader_parameter("glow_boost",
			1.0 + sin(_t * 6.0) * 0.05 + sin(_t * 21.0) * 0.02)
