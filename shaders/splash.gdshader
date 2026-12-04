shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;
// Tiny crown splash: a few arcs thrown up from the impact point over the particle's life.
#include "include/common.gdshaderinc"
varying float life;
varying float seed;

void vertex() {
	life = INSTANCE_CUSTOM.y;
	seed = INSTANCE_CUSTOM.z;
	mat4 mv = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], vec4(0.0, 1.0, 0.0, 0.0), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = mv;
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float a = 0.0;
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		float vx = (hash12(vec2(fi, seed * 91.0)) - 0.5) * 1.7;
		float vy = 1.5 + hash12(vec2(fi + 9.0, seed * 37.0)) * 1.5;
		vec2 c = vec2(vx * life, vy * life - 2.9 * life * life);
		a += smoothstep(0.075, 0.0, length(p - c));
	}
	ALBEDO = vec3(1.0);
	ALPHA = clamp(a, 0.0, 1.0) * (1.0 - life) * 0.55;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.35 / PI;
}
