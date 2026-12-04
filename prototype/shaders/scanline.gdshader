shader_type canvas_item;

// 全屏叠层：水平扫描线 + 垂直暗角 + 缓慢下移的淡蓝光带。
uniform float line_count = 1080.0;
uniform float line_speed = 6.0;
uniform float line_strength = 0.22;
uniform float vignette_strength = 0.55;
uniform float band_strength = 0.07;
uniform vec4 tint : source_color = vec4(0.15, 0.65, 1.0, 1.0);

void fragment() {
	float scan = smoothstep(0.80, 1.0, sin(UV.y * line_count + TIME * line_speed));

	float band_y = fract(UV.y - TIME * 0.09);
	float band = smoothstep(0.80, 1.0, 1.0 - abs(band_y - 0.5) * 2.0);

	float vig = smoothstep(0.32, 0.92, distance(UV, vec2(0.5, 0.5)));

	float a = scan * line_strength + vig * vignette_strength + band * band_strength;
	vec3 c = mix(vec3(0.0, 0.01, 0.03), tint.rgb, band * 0.9);

	COLOR = vec4(c, clamp(a, 0.0, 1.0));
}
