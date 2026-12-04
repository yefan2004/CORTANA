shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

// 蓝色全息材质：内部透明、边缘菲涅尔发光、水平扫描线、上下扫掠带。
uniform vec4 holo_color : source_color = vec4(0.22, 0.72, 1.0, 1.0);
uniform float rim_power = 2.2;
uniform float alpha_base = 0.085;
uniform float alpha_rim = 0.62;
uniform float scan_density = 110.0;
uniform float scan_speed = 2.4;
uniform float glow_boost = 1.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);

	float scan = smoothstep(0.72, 1.0, sin(world_pos.y * scan_density - TIME * scan_speed * 4.0));

	float sweep_pos = fract(world_pos.y * 0.42 - TIME * 0.16);
	float sweep = smoothstep(0.86, 1.0, 1.0 - abs(sweep_pos - 0.5) * 2.0);

	float energy = 0.95 + fres * 2.15 + scan * 0.50 + sweep * 1.35;

	ALBEDO = holo_color.rgb;
	EMISSION = holo_color.rgb * energy * glow_boost;
	ALPHA = clamp(alpha_base + fres * alpha_rim + scan * 0.10 + sweep * 0.18, 0.0, 1.0);
}
