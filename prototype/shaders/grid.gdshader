shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

// 全息地板网格：发光格线 + 径向衰减 + 向外扩散的能量脉冲。
uniform vec4 line_color : source_color = vec4(0.05, 0.32, 1.0, 1.0);
uniform float cell = 0.55;
uniform float fade_radius = 6.0;
uniform float line_width = 1.05;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 g = abs(fract(world_pos.xz / cell - 0.5) - 0.5) / fwidth(world_pos.xz / cell);
	float d = min(g.x, g.y);
	float line = 1.0 - clamp(d / line_width, 0.0, 1.0);
	float halo = exp(-d * 1.1) * 0.12;

	float r = length(world_pos.xz);
	float fade = 1.0 - smoothstep(fade_radius * 0.20, fade_radius, r);
	float ripple = 0.82 + 0.18 * sin(r * 1.8 - TIME * 2.2);

	EMISSION = line_color.rgb * (line * 0.50 + halo) * fade * ripple;
	ALPHA = clamp(line * 0.45 + halo, 0.0, 1.0) * fade;
}
