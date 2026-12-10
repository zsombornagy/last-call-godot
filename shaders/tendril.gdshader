shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled, fog_disabled;
// A ribbon of shadow from the figure's back: UV.y runs from root (0) to tip (1), COLOR.r
// is its own phase. It writhes more towards the tip and frays away to nothing.
#include "include/common.gdshaderinc"

void vertex() {
	float s = UV.y;
	float ph = COLOR.r * 6.283;
	VERTEX += vec3(sin(TIME * 2.6 + s * 5.0 + ph), sin(TIME * 1.9 + s * 4.0 + ph * 1.7) * 0.7, cos(TIME * 2.2 + s * 6.0 + ph)) * s * s * 0.28;
}

void fragment() {
	float s = UV.y;
	float edge = 1.0 - abs(UV.x - 0.5) * 2.0;
	float a = smoothstep(0.0, 0.35, edge) * (1.0 - smoothstep(0.5, 1.0, s));
	a *= 0.55 + 0.45 * vnoise(vec2(UV.x * 6.0, s * 14.0 - TIME * 3.0));
	ALBEDO = vec3(0.0);
	ALPHA = a;
}
