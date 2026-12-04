shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Alley floor: asphalt worn through to old cobbles, with puddles that fill by height.
#include "include/common.gdshaderinc"

uniform sampler2D asphalt_d : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_arm : filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_h : filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_d : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_arm : filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_h : filter_linear_mipmap, repeat_enable;
uniform float asphalt_scale = 0.42;
uniform float cobble_scale = 0.4;
uniform float puddle_level : hint_range(0.0, 1.0) = 0.5;

varying vec3 w_pos;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// UV basis must match world XZ for the normal maps.
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, -1.0);
}

void fragment() {
	vec2 p = w_pos.xz;
	vec2 uva = vec2(p.x, -p.y) * asphalt_scale;
	vec2 uvc = vec2(p.x, -p.y) * cobble_scale;
	float ah = texture(asphalt_h, uva).r;
	float ch = texture(cobble_h, uvc).r;

	float wear = fbm(p * 0.33 + 5.3) + 0.18 * smoothstep(1.6, 3.0, abs(p.x)) - 0.04;
	float k = smoothstep(0.5, 0.62, wear + (ch - ah) * 0.12);

	vec3 col = mix(texture(asphalt_d, uva).rgb, texture(cobble_d, uvc).rgb, k);
	vec3 arm = mix(texture(asphalt_arm, uva).rgb, texture(cobble_arm, uvc).rgb, k);
	vec3 nm = mix(texture(asphalt_n, uva).rgb, texture(cobble_n, uvc).rgb, k);
	float h = mix(ah * 0.35 + 0.45, ch, k);
	col *= 0.55 + 0.6 * fbm(p * 0.7);

	// Central drainage channel collects water; large noise gives irregular pools.
	float basin = fbm(p * 0.42 + 21.0) * 0.8 + fbm(p * 1.4) * 0.2;
	basin += 0.12 * exp(-p.x * p.x * 0.9) - 0.05;
	float level = basin + (puddle_level - 0.5) - (h - 0.5) * 0.16;
	float pool = smoothstep(0.47, 0.54, level) * smoothstep(0.1, 0.7, wetness);
	float damp = wetness;

	float dist = length(VERTEX);
	vec2 rip = rain_ripples(p, TIME, rain_amount) * smoothstep(22.0, 6.0, dist);
	vec2 wind = (vec2(vnoise(p * 6.0 + TIME * 0.9), vnoise(p.yx * 6.0 - TIME * 0.8)) - 0.5) * 0.02;

	vec3 water_n = normalize(vec3(rip.x * 0.16 + wind.x, 1.0, rip.y * 0.16 + wind.y));
	vec2 wet_xy = mix(nm.xy, vec2(0.5 + water_n.x * 0.5, 0.5 - water_n.z * 0.5), pool);

	col *= mix(1.0, 0.5, damp);
	col = mix(col, col * vec3(0.32, 0.35, 0.36), pool);

	ALBEDO = col;
	ROUGHNESS = mix(mix(arm.g, arm.g * 0.42 + 0.02, damp), 0.025, pool);
	METALLIC = 0.0;
	SPECULAR = 0.5;
	AO = mix(arm.r, 1.0, pool);
	NORMAL_MAP = vec3(wet_xy, 1.0);
	NORMAL_MAP_DEPTH = mix(1.0, 1.0, pool);
}
