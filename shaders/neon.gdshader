shader_type spatial;
render_mode specular_schlick_ggx;
// Gas tube: white-hot core, saturated rim, per-instance power so the sign can stutter.
uniform vec3 gas : source_color = vec3(1.0, 0.07, 0.04);
uniform float energy = 9.0;
instance uniform float power = 1.0;

void fragment() {
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 core = mix(gas, vec3(1.0), 0.35);
	ALBEDO = mix(vec3(0.25), gas * 0.2, 0.5);
	ROUGHNESS = 0.12;
	EMISSION = mix(gas, core, pow(f, 2.5)) * energy * power;
}
