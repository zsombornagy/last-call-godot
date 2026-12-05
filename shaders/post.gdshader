shader_type canvas_item;
// Final lens pass: rain on the lens, slight chromatic aberration, vignette, grain.
#include "include/common.gdshaderinc"
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float aberration = 0.0006;
uniform float vignette = 0.42;
uniform float grain = 0.028;
uniform float lens_rain : hint_range(0.0, 1.0) = 0.0;

vec3 lens_drops(vec2 uv, float aspect) {
	// Few, small, irregular beads that land and slide off: a hint of water, not bubbles.
	vec2 g = uv * vec2(aspect, 1.0) * 9.0;
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	float t = TIME * 0.3 + hash12(id) * 10.0;
	float cyc = floor(t);
	float age = fract(t);
	vec2 off = (hash22(id + cyc * 7.0) - 0.5) * 0.6;
	off.y -= age * age * 0.25;       // heavy ones start to run
	float size = mix(0.035, 0.11, hash12(id + cyc * 3.0));
	float on = step(hash12(id + cyc), 0.35 * lens_rain);
	vec2 d = f - off;
	d.y *= mix(0.85, 0.6, age);
	float wob = 1.0 + 0.18 * (vnoise(normalize(d + 1e-4) * 2.0 + id * 3.7) - 0.5);
	float r = length(d) / wob;
	float m = smoothstep(size, size * 0.6, r) * on * smoothstep(1.0, 0.55, age);
	return vec3(-d / max(size, 0.01) * m * 0.018, m);
}

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 uv = SCREEN_UV;
	vec3 drop = lens_rain > 0.001 ? lens_drops(uv, aspect) : vec3(0.0);
	uv += drop.xy;
	vec2 c = uv - 0.5;
	vec2 ca = c * dot(c, c) * aberration * 8.0;
	float lod = drop.z * 2.0;
	vec3 col;
	col.r = textureLod(screen_tex, uv + ca, lod).r;
	col.g = textureLod(screen_tex, uv, lod).g;
	col.b = textureLod(screen_tex, uv - ca, lod).b;
	float v = dot(c * vec2(1.0, 0.85), c * vec2(1.0, 0.85));
	col *= 1.0 - smoothstep(0.08, 0.62, v) * vignette * 1.6;
	float g = hash12(FRAGCOORD.xy + fract(TIME * 7.13) * 311.0) - 0.5;
	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col += g * grain * (1.0 - luma * 0.7);
	COLOR = vec4(col, 1.0);
}
