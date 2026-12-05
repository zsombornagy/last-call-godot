shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled, world_vertex_coords;
// Streaks have no colour of their own: they only show up where a light catches them.
//
// Each drop is a motion-blurred segment along the fall direction. The quad is built here
// rather than by the particle system's velocity billboard, which spins at random when a
// drop falls straight at the camera. Here the streak is foreshortened: looking up, drops
// shrink to points coming out of the sky, as real rain does.
#include "include/common.gdshaderinc"
uniform float brightness = 1.0;
uniform vec3 fall = vec3(0.06, -1.0, 0.04);
uniform float streak_length = 0.42;
uniform float streak_width = 0.007;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - centre);
	vec3 f = normalize(fall);
	// The fall direction as seen on screen, and how much of it survives foreshortening
	vec3 along = f - dot(f, to_cam) * to_cam;
	float seen = length(along);
	along = seen > 1e-3 ? along / seen : normalize(cross(to_cam, abs(to_cam.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 across = normalize(cross(along, to_cam));
	float len = streak_length * seen + streak_width * 1.5;
	VERTEX = centre + (across * (UV.x - 0.5) * streak_width + along * (0.5 - UV.y) * len) * s;
	NORMAL = to_cam;
	// A point-on drop is brighter per pixel than a long smear of the same water
	COLOR.a *= mix(2.2, 1.0, smoothstep(0.0, 0.5, seen));
}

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
