// Shared noise, rain ripple and wetness helpers.
global uniform float rain_amount;   // 0 dry sky .. 1 downpour
global uniform float wetness;       // 0 dry surfaces .. 1 soaked
global uniform float mains_power;   // 1 normal, 0 blackout
global uniform float lightning;     // flash intensity

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.03 + 17.1;
		a *= 0.5;
	}
	return s / 0.9375;
}

// One layer of expanding ring ripples. Returns the surface slope.
vec2 ripple_layer(vec2 uv, float t, float density) {
	vec2 cell = floor(uv);
	vec2 slope = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			float phase = hash12(c + 7.7);
			float tt = t + phase;
			float cycle = floor(tt);
			float life = fract(tt);
			if (hash12(c + cycle * 13.7) > density) {
				continue;
			}
			vec2 centre = c + 0.2 + 0.6 * hash22(c + cycle * 3.1);
			vec2 d = uv - centre;
			float r = length(d);
			float front = life * 0.95;
			float band = (r - front) * 22.0;
			float w = exp(-band * band * 0.12) * (1.0 - life) * (1.0 - life);
			slope += (d / max(r, 0.001)) * cos(band) * w;
		}
	}
	return slope;
}

vec2 rain_ripples(vec2 world_xz, float t, float amount) {
	vec2 s = ripple_layer(world_xz * 5.0, t * 1.7, amount * 0.75);
	s += ripple_layer(world_xz * 8.3 + 4.1, t * 2.1, amount * 0.75) * 0.7;
	s += ripple_layer(world_xz * 3.1 + 9.7, t * 1.3, amount * 0.45) * 1.1;
	return s;
}
