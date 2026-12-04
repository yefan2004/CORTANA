extends Node3D
## 程序化女性人物占位模型：全部由基础几何体拼装，不引用任何外部模型。
## 自带待机动画（整体浮动 / 轻微身体摆动 / 头部转动 / 手臂微摆）与全息闪烁。
## 与场景环境分离：本节点只包含人物本体 + 全息投影底座。

const HOLO_SHADER: Shader = preload("res://shaders/hologram.gdshader")

var _mat: ShaderMaterial
var _field_mat: ShaderMaterial
var _body: Node3D
var _head: Node3D
var _arm_left: Node3D
var _arm_right: Node3D
var _chest: MeshInstance3D
var _field: MeshInstance3D
var _scan_ring: MeshInstance3D
var _rings: Array[Node3D] = []
var _t := 0.0


func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = HOLO_SHADER

	# 力场/底座使用同款 shader 但更淡的实例，避免叠加过曝
	_field_mat = _mat.duplicate() as ShaderMaterial
	_field_mat.set_shader_parameter("alpha_base", 0.008)
	_field_mat.set_shader_parameter("alpha_rim", 0.18)
	_field_mat.set_shader_parameter("scan_density", 200.0)

	_build_projection_base()
	_build_body()


# ---------- 全息投影底座（不随人物浮动） ----------

func _build_projection_base() -> void:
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
		_part(ring, torus, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 0.35, 1.0), _field_mat)
		_rings.append(ring)

	# 圆柱形力场外壳：叠加式菲涅尔边缘，形成"光柱"包围人物
	var field := MeshInstance3D.new()
	field.name = "ContainmentField"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.55
	cyl.bottom_radius = 0.55
	cyl.height = 2.30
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

	# 沿人物上下移动的扫描环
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


# ---------- 人物本体 ----------

func _build_body() -> void:
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)

	# 双腿 + 双脚
	for side in [-1.0, 1.0]:
		var x: float = 0.085 * side
		_part(_body, _capsule(0.052, 0.34), Vector3(x, 0.27, 0.0))
		_part(_body, _sphere(0.058), Vector3(x, 0.45, 0.0))
		_part(_body, _capsule(0.074, 0.40), Vector3(x + 0.003 * side, 0.65, 0.0))
		_part(_body, _box(Vector3(0.075, 0.05, 0.19)), Vector3(x, 0.035, 0.03))

	# 髋 / 腰 / 胸（简化女性轮廓：窄腰宽髋）
	_part(_body, _sphere(0.150), Vector3(0.0, 0.93, 0.0), Vector3.ZERO, Vector3(1.0, 0.78, 0.70))
	_part(_body, _cylinder(0.120, 0.146, 0.12), Vector3(0.0, 1.03, 0.0), Vector3.ZERO, Vector3(1.0, 1.0, 0.76))
	_chest = _part(_body, _capsule(0.145, 0.34), Vector3(0.0, 1.22, 0.0), Vector3.ZERO, Vector3(1.02, 1.0, 0.70))

	# 肩 + 颈
	for side in [-1.0, 1.0]:
		_part(_body, _sphere(0.058), Vector3(0.163 * side, 1.36, 0.0))
	_part(_body, _cylinder(0.036, 0.036, 0.10), Vector3(0.0, 1.42, 0.0), Vector3.ZERO, Vector3(1.0, 1.0, 0.9))

	# 头部（独立轴心，便于做头部运动）
	_head = Node3D.new()
	_head.name = "HeadPivot"
	_head.position = Vector3(0.0, 1.45, 0.0)
	_body.add_child(_head)
	_part(_head, _sphere(0.103), Vector3(0.0, 0.10, 0.0), Vector3.ZERO, Vector3(0.92, 1.12, 0.96))
	# 头发占位：后脑壳 + 马尾
	_part(_head, _sphere(0.100), Vector3(0.0, 0.115, -0.030), Vector3.ZERO, Vector3(0.98, 1.04, 0.80))
	_part(_head, _capsule(0.045, 0.30), Vector3(0.0, -0.035, -0.115), Vector3(18.0, 0.0, 0.0))

	# 双臂（肩部轴心）
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "ArmPivot"
		pivot.position = Vector3(0.163 * side, 1.35, 0.0)
		pivot.rotation_degrees = Vector3(0.0, 0.0, 8.0 * side)
		_body.add_child(pivot)
		_part(pivot, _capsule(0.038, 0.26), Vector3(0.0, -0.135, 0.0))
		_part(pivot, _sphere(0.040), Vector3(0.0, -0.270, 0.0))
		_part(pivot, _capsule(0.030, 0.25), Vector3(0.0, -0.400, 0.0))
		_part(pivot, _sphere(0.036), Vector3(0.0, -0.530, 0.0), Vector3.ZERO, Vector3(0.7, 1.1, 0.5))
		if side < 0.0:
			_arm_left = pivot
		else:
			_arm_right = pivot


# ---------- 待机动画 ----------

func _process(delta: float) -> void:
	_t += delta
	if _body == null:
		return

	# 整体待机浮动 + 极轻微左右摆动
	_body.position.y = sin(_t * 1.15) * 0.045
	_body.position.x = sin(_t * 0.62) * 0.012
	_body.rotation.y = sin(_t * 0.45) * 0.10
	_body.rotation.z = sin(_t * 0.83) * 0.012

	# 头部：缓慢环视 + 轻微俯仰
	_head.rotation.y = sin(_t * 0.37) * 0.20
	_head.rotation.x = sin(_t * 0.71) * 0.05 + 0.02
	_head.rotation.z = sin(_t * 0.51) * 0.035

	# 手臂微摆
	_arm_left.rotation_degrees.z = -8.0 + sin(_t * 0.90) * 3.0
	_arm_right.rotation_degrees.z = 8.0 - sin(_t * 0.90 + 0.7) * 3.0

	# 呼吸感
	_chest.scale = Vector3(1.0, 1.0 + sin(_t * 1.60) * 0.012, 0.70)

	# 底座光环缓慢旋转
	for i in _rings.size():
		_rings[i].rotation.y += delta * (0.22 + float(i) * 0.14)
	_field.rotation.y -= delta * 0.06

	# 扫描环自下而上循环
	_scan_ring.position.y = 0.06 + fmod(_t * 0.42, 2.30)
	_scan_ring.rotation.y += delta * 0.35

	# 全息闪烁（shader 强度扰动）
	var boost := 1.0 + sin(_t * 6.0) * 0.05 + sin(_t * 21.0) * 0.02
	_mat.set_shader_parameter("glow_boost", boost)
	_field_mat.set_shader_parameter("glow_boost", boost)


# ---------- 几何体工具 ----------

func _part(parent: Node3D, mesh: Mesh, pos: Vector3,
		rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE,
		mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat if mat != null else _mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = maxf(height, radius * 2.0 + 0.001)
	m.radial_segments = 24
	m.rings = 6
	return m


func _sphere(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 24
	m.rings = 12
	return m


func _cylinder(top_radius: float, bottom_radius: float, height: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top_radius
	m.bottom_radius = bottom_radius
	m.height = height
	m.radial_segments = 24
	m.rings = 2
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m
