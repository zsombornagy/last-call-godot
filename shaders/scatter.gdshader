shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// Analytic light scattering in wet air.
//
// For a point light, single scattering along a view ray has a closed form:
//     integral dt / (h^2 + (t - t0)^2)  =  (atan((b - t0) / h) - atan((a - t0) / h)) / h
// where h is the ray's closest distance to the light. Spot lights use the same integral
// clipped to the part of the ray inside the cone. No ray marching, no noise, no froxels,
// and it needs no image atomics, so it runs on GPUs that can't do volumetric fog.
// Trade-off: the beams are not shadowed by geometry.
#include "include/common.gdshaderinc"

const int MAX_LIGHTS = 16;
uniform int light_count = 0;
uniform vec4 light_pos[MAX_LIGHTS];    // xyz, range
uniform vec4 light_dir[MAX_LIGHTS];    // xyz, cos(angle); -1 = omni
uniform vec4 light_col[MAX_LIGHTS];    // rgb * energy, source size squared
uniform float density = 0.03;
uniform float scatter_gain = 0.0075;
uniform vec3 ambient : source_color = vec3(0.05, 0.062, 0.085);
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	vec3 vp = v.xyz / v.w;
	float dist = d <= 0.00001 ? 140.0 : min(length(vp), 140.0);
	vec3 rd = normalize((INV_VIEW_MATRIX * vec4(vp, 0.0)).xyz);
	vec3 ro = CAMERA_POSITION_WORLD;

	// Slow banks of thicker air
	float bank = 0.0;
	for (int i = 1; i <= 3; i++) {
		vec3 p = ro + rd * min(dist, 30.0) * float(i) * 0.3;
		bank += fbm(p.xz * 0.28 + vec2(TIME * 0.06, p.y * 0.35 - TIME * 0.03));
	}
	float sigma = density * (0.45 + 1.1 * bank / 3.0) * (0.6 + 0.4 * rain_amount);

	float trans = exp(-sigma * dist);
	vec3 amb = ambient * (0.35 + 0.65 * mains_power) + vec3(0.5, 0.62, 0.9) * lightning * 0.22;
	vec3 col = amb * (1.0 - trans);

	for (int i = 0; i < light_count; i++) {
		vec3 o = ro - light_pos[i].xyz;
		float range = light_pos[i].w;
		float t0 = -dot(o, rd);
		float h2 = dot(o, o) - t0 * t0;
		if (h2 > range * range) {
			continue;
		}
		float half_len = sqrt(range * range - h2);
		float a = max(t0 - half_len, 0.0);
		float b = min(t0 + half_len, dist);
		float c = light_dir[i].w;
		float edge = 1.0;
		if (c > -0.5) {
			vec3 ax = light_dir[i].xyz;
			float dv = dot(rd, ax);
			float ov = dot(o, ax);
			float qa = dv * dv - c * c;
			float qb = dv * ov - c * c * dot(rd, o);
			float qc = ov * ov - c * c * dot(o, o);
			float disc = qb * qb - qa * qc;
			if (disc <= 0.0 || abs(qa) < 1e-6) {      // grazing the cone's rim exactly: a divide by zero
				continue;
			}
			float s = sqrt(disc);
			float r1 = (-qb - s) / qa;
			float r2 = (-qb + s) / qa;
			float lo = min(r1, r2);
			float hi = max(r1, r2);
			if (qa < 0.0) {
				if (ov + dv * (lo + hi) * 0.5 < 0.0) {
					continue;
				}
				a = max(a, lo);
				b = min(b, hi);
			} else if (dv > 0.0) {
				a = max(a, hi);
			} else {
				b = min(b, lo);
			}
		}
		if (b <= a) {
			continue;
		}
		if (c > -0.5) {
			// Fade towards the cone's rim, judged where the ray is deepest inside the beam
			vec3 mid = o + rd * clamp(t0, a, b);
			vec3 far_mid = o + rd * mix(a, b, 0.5);
			// Not normalize(): a ray straight through the light gives a zero vector, and NaN
			float m = max(dot(mid * inversesqrt(max(dot(mid, mid), 1e-8)), light_dir[i].xyz),
					dot(far_mid * inversesqrt(max(dot(far_mid, far_mid), 1e-8)), light_dir[i].xyz));
			edge = smoothstep(c, mix(c, 1.0, 0.75), m);
		}
		float h = sqrt(max(h2, 0.0) + max(light_col[i].w, 1e-4));
		float integral = (atan((b - t0) / h) - atan((a - t0) / h)) / h;
		float fade = 1.0 - h2 / (range * range);
		// Henyey-Greenstein, g = 0.5: brighter looking into the light
		vec3 tl = light_pos[i].xyz - ro;
		float ct = dot(rd, tl * inversesqrt(max(dot(tl, tl), 1e-8)));
		float phase = 0.75 / pow(1.25 - ct, 1.5) * 0.35 + 0.2;
		vec3 add = light_col[i].rgb * integral * fade * fade * edge * phase * sigma * scatter_gain * 20.0
				* exp(-sigma * max(a, 0.0));
		if (!any(isnan(add)) && !any(isinf(add))) {
			col += add;
		}
	}
	// One bad pixel here turns black, and bloom then smears it into a visible block
	ALBEDO = any(isnan(col)) || any(isinf(col)) ? amb * (1.0 - trans) : col;
	ALPHA = 1.0 - trans;
}
