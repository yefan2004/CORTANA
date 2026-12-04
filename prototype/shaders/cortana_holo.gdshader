shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, specular_disabled;

// CORTANA 人物材质 v3
// 优先级：① 还原 Halo 4 本人的脸/头发/身体纹理（颜色与本相）② 人物实体清晰
//        ③ 只把"全息感"放在轮廓发光与扫描线上，不再整体染蓝/整体透明
// 仅用于人物，不影响占位人偶使用的 hologram.gdshader。

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D emission_tex : source_color, filter_linear_mipmap, repeat_enable;

// 本色自发光：场景没有实体灯光，靠贴图自身提供亮度，颜色保持原样
uniform float self_glow : hint_range(0.0, 2.5) = 0.64;
uniform float albedo_boost : hint_range(0.0, 2.0) = 1.15;
uniform float emi_strength : hint_range(0.0, 1.0) = 0.25;
uniform float shadow_fill : hint_range(0.0, 0.4) = 0.0;   // 暗部补光（默认关闭：会压低对比度）

// 轮廓光（全息感的主要来源）
uniform vec4 rim_color : source_color = vec4(0.45, 0.80, 1.0, 1.0);
uniform float rim_glow : hint_range(0.0, 4.0) = 0.95;
uniform float rim_power : hint_range(0.5, 8.0) = 3.2;
uniform float rim_alpha : hint_range(0.0, 1.0) = 0.0;

// 扫描线：只在轮廓附近出现，正面尽量干净
uniform float scan_density = 140.0;
uniform float scan_speed = 1.0;
uniform float scan_strength : hint_range(0.0, 1.0) = 0.10;
uniform float sweep_strength : hint_range(0.0, 1.0) = 0.0;

uniform float use_tex_alpha : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	vec3 emi = texture(emission_tex, UV).rgb;

	// 边缘菲涅尔：轮廓发光
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);

	// 扫描线（世界空间水平线），只叠加在轮廓附近
	float scan = smoothstep(0.62, 1.0, sin(world_pos.y * scan_density - TIME * scan_speed * 6.2831853));
	float sweep = smoothstep(0.90, 1.0, 1.0 - abs(fract(world_pos.y * 0.40 - TIME * 0.12) - 0.5) * 2.0);
	float edge_mask = 0.15 + 0.85 * smoothstep(0.10, 0.70, fres);

	// 亮度（用于暗部补光）
	float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));

	// ① 本色：直接使用贴图颜色，不加蓝色染色
	ALBEDO = tex.rgb * albedo_boost;

	// ② 发光：贴图本色自发光（保证暗场景清晰）+ 轻微原始 emission + 蓝色轮廓光
	EMISSION = tex.rgb * self_glow
		+ emi * emi_strength
		+ rim_color.rgb * shadow_fill * (1.0 - clamp(lum, 0.0, 1.0))
		+ rim_color.rgb * (fres * rim_glow + (scan * scan_strength + sweep * sweep_strength) * edge_mask);

	// ③ 实体呈现：身体完全不透明；只有头发按贴图 alpha 抠边
	ALPHA = mix(1.0, tex.a, use_tex_alpha);
}


