shader_type spatial;
render_mode cull_disabled, fog_disabled;   // a hole in the fog, not a shape in it
// The figure's soaked black coat. Its surface never quite holds still: the outline
// crawls, as if what is under the coat is not the shape of a person.
#include "include/common.gdshaderinc"

uniform float writhe = 1.0;

void vertex() {
	float n = vnoise(vec2(VERTEX.y * 9.0 + TIME * 7.0, (VERTEX.x + VERTEX.z) * 9.0)) - 0.5;
	float ripple = sin(VERTEX.y * 31.0 - TIME * 13.0) * 0.5;
	VERTEX += NORMAL * (n * 0.035 + ripple * 0.006) * writhe * smoothstep(0.2, 1.0, VERTEX.y);
}

void fragment() {
	ALBEDO = vec3(0.004);
	ROUGHNESS = 0.35;
	SPECULAR = 0.3;
	CLEARCOAT = 0.25;
	CLEARCOAT_ROUGHNESS = 0.2;
	RIM = 0.3;
	RIM_TINT = 0.6;
}
