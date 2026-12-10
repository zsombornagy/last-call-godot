shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A billboard around the figure that bends and darkens what is behind it (and its own
// outline): the air around it is wrong.
#include "include/common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 c = (UV - vec2(0.5, 0.45)) * vec2(1.0, 0.75);
	float m = 1.0 - smoothstep(0.1, 0.42, length(c));
	vec2 off = vec2(vnoise(UV * vec2(5.0, 9.0) + vec2(0.0, TIME * 2.5)) - 0.5,
			vnoise(UV * vec2(7.0, 4.0) - vec2(TIME * 1.7, 0.0)) - 0.5) * 0.022 * m;
	ALBEDO = textureLod(screen_tex, SCREEN_UV + off, 0.0).rgb * mix(1.0, 0.85, m);
	ALPHA = m;
}
