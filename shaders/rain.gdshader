shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
// Streaks have no colour of their own: they only show up where a light catches them.
#include "include/common.gdshaderinc"
uniform float brightness = 1.0;

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float ends = smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.75, UV.y);
	float near = smoothstep(0.8, 3.2, length(VERTEX));
	ALBEDO = vec3(1.0);
	ALPHA = across * across * ends * near * brightness * COLOR.a;
	EMISSION = vec3(0.014, 0.018, 0.024) + vec3(0.3, 0.36, 0.5) * lightning * 0.15;
}

void light() {
	// Forward-scattering phase: brightest looking towards the source.
	float fwd = clamp(dot(-LIGHT, VIEW), 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.25 + 1.4 * pow(fwd, 4.0)) / PI;
}
