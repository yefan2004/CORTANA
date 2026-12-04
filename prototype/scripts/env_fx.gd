extends Node3D
## 场景环境层：深色科幻天空、雾、发光地板网格、数字粒子、全屏扫描线。
## 与人物模型完全分离，人物在 HologramFigure 节点下。

const GRID_SHADER: Shader = preload("res://shaders/grid.gdshader")
const SCANLINE_SHADER: Shader = preload("res://shaders/scanline.gdshader")


func _ready() -> void:
	_build_world_environment()
	_build_grid_floor()
	_build_particles()
	_build_scanlines()


func _build_world_environment() -> void:
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.010, 0.018, 0.042)
	sky_mat.sky_horizon_color = Color(0.028, 0.075, 0.135)
	sky_mat.sky_energy_multiplier = 0.55
	sky_mat.ground_bottom_color = Color(0.006, 0.010, 0.018)
	sky_mat.ground_horizon_color = Color(0.020, 0.050, 0.090)
	sky_mat.sun_angle_max = 0.0
	sky_mat.sun_curve = 0.0
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.40
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05

	# 基础发光（Bloom）
	env.glow_enabled = true
	env.glow_intensity = 0.85
	env.glow_strength = 1.05
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 0.85
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE

	# 蓝色体积感
	env.fog_enabled = true
	env.fog_light_color = Color(0.030, 0.080, 0.145)
	env.fog_light_energy = 0.55
	env.fog_density = 0.010
	env.fog_sky_affect = 0.15

	world_env.environment = env
	add_child(world_env)


func _build_grid_floor() -> void:
	var floor_node := MeshInstance3D.new()
	floor_node.name = "GridFloor"

	var mesh := PlaneMesh.new()
	mesh.size = Vector2(30.0, 30.0)
	floor_node.mesh = mesh

	var mat := ShaderMaterial.new()
	mat.shader = GRID_SHADER
	mat.set_shader_parameter("cell", 0.55)
	mat.set_shader_parameter("fade_radius", 6.0)
	mat.set_shader_parameter("line_width", 1.05)
	floor_node.material_override = mat
	floor_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	add_child(floor_node)


func _build_particles() -> void:
	var particles := GPUParticles3D.new()
	particles.name = "DataParticles"
	particles.amount = 650
	particles.lifetime = 7.5
	particles.preprocess = 4.0
	particles.emitting = true
	particles.visibility_aabb = AABB(Vector3(-9.0, -1.0, -9.0), Vector3(18.0, 11.0, 18.0))

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(4.4, 0.20, 2.8)
	process.direction = Vector3(0.0, 1.0, 0.0)
	process.spread = 25.0
	process.initial_velocity_min = 0.12
	process.initial_velocity_max = 0.60
	process.gravity = Vector3(0.0, 0.10, 0.0)
	process.scale_min = 0.4
	process.scale_max = 1.3
	process.color = Color(0.45, 0.85, 1.0, 0.70)
	particles.process_material = process

	var quad := QuadMesh.new()
	quad.size = Vector2(0.016, 0.016)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.55, 0.90, 1.0, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.30, 0.75, 1.0)
	mat.emission_energy_multiplier = 1.5
	quad.material = mat
	particles.draw_pass_1 = quad
	particles.position = Vector3(0.0, 1.10, 0.0)

	add_child(particles)


func _build_scanlines() -> void:
	var layer := CanvasLayer.new()
	layer.name = "ScanlineOverlay"
	layer.layer = 100

	var rect := ColorRect.new()
	rect.name = "Scanlines"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.color = Color(1.0, 1.0, 1.0, 1.0)

	var mat := ShaderMaterial.new()
	mat.shader = SCANLINE_SHADER
	rect.material = mat

	layer.add_child(rect)
	add_child(layer)
