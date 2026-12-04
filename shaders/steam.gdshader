shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;
// Soft lit steam puff. Alpha comes from noise, so it needs no texture.
#include "include/common.gdshaderinc"
uniform sampler2D depth_tex : hint_depth_texture, filter_linear, repeat_disable;
uniform float opacity = 0.2;
varying float seed;

void vertex() {
	seed = INSTANCE_CUSTOM.z * 50.0;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n = fbm(p * 1.7 + seed + vec2(0.0, TIME * 0.25));
	float a = smoothstep(1.0, 0.0, length(p) + (n - 0.5) * 0.9) * n;
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float gap = VERTEX.z - v.z / v.w;
	ALBEDO = vec3(0.85);
	ALPHA = clamp(a * opacity * COLOR.a * smoothstep(0.0, 0.5, gap) * smoothstep(0.3, 1.5, -VERTEX.z), 0.0, 1.0);
	EMISSION = vec3(0.5, 0.62, 0.9) * lightning * 0.2;
}

void light() {
	float fwd = clamp(dot(-LIGHT, VIEW), 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.3 + 0.7 * fwd * fwd) / PI;
}
