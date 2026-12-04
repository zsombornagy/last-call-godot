shader_type sky;
// Low overcast lit from below by the city, and from within by lightning.
#include "include/common.gdshaderinc"
uniform vec3 zenith : source_color = vec3(0.1, 0.13, 0.19);
uniform vec3 city_glow : source_color = vec3(0.42, 0.26, 0.17);

void sky() {
	vec3 d = EYEDIR;
	float y = max(d.y, 0.02);
	vec2 uv = d.xz / (y + 0.25);
	float c = fbm(uv * 1.1 + TIME * 0.008);
	c = fbm(uv * 1.6 + c * 1.5 - TIME * 0.011);
	float horizon = exp(-y * 3.2);
	vec3 col = mix(zenith, city_glow * 0.55, horizon);
	col *= 0.45 + c * 1.1;
	col += vec3(0.55, 0.68, 1.0) * lightning * (0.15 + smoothstep(0.35, 0.8, c) * 0.9);
	COLOR = d.y < -0.02 ? vec3(0.004) : col;
}
