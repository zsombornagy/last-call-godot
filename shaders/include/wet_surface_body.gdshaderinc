// Drop-in replacement for the imported PBR materials that adds rain response:
// porous surfaces darken, roughness falls, water sheets down walls and beads on top faces.
#include "common.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D orm_tex : filter_linear_mipmap, hint_default_white;
uniform vec3 tint : source_color = vec3(1.0);
uniform float saturation = 1.0;
uniform float metallic_mult = 1.0;
uniform float grime = 0.0;          // world-space dirt and tiling break-up, for architecture
uniform float rust = 0.0;           // painted steel: rust patches, and rust run down from them
uniform float paint_vary = 0.0;     // painted steel: each door its own old colour
uniform float wet_response = 1.0;
uniform float wet_roughness = 0.3;
uniform float normal_strength = 1.0;

varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
#ifdef CUTOUT
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
#endif
	vec3 orm = texture(orm_tex, UV).rgb;
	vec3 nm = texture(normal_tex, UV).rgb;
	vec3 col = tex.rgb * tint;
	col = mix(vec3(dot(col, vec3(0.2126, 0.7152, 0.0722))), col, saturation);

	float up = clamp(w_nrm.y, 0.0, 1.0);
	float side = 1.0 - abs(w_nrm.y);
	float along = abs(w_nrm.x) > abs(w_nrm.z) ? w_pos.z : w_pos.x;

	if (grime > 0.0) {
		float macro = fbm(vec2(along, w_pos.y) * 0.35 + 3.0);
		float streak = fbm(vec2(along * 3.2, w_pos.y * 0.28));
		float splash = 1.0 - smoothstep(0.0, 1.3, w_pos.y + macro * 0.5);
		float dirt = smoothstep(0.42, 0.75, streak) * 0.5 + splash * 0.55;
		col *= mix(1.0, 0.55 + macro * 0.75, grime);
		col = mix(col, col * vec3(0.36, 0.34, 0.31), dirt * grime);
	}
	if (paint_vary > 0.0) {
		// One colour per door: they sit on a 3 m grid, so the cell along the wall picks it
		float pick = fract(sin(floor(along / 3.0) * 127.1 + floor(w_pos.y / 3.0) * 311.7) * 43758.5);
		vec3 paint = pick < 0.3 ? vec3(0.5, 0.72, 0.58) : pick < 0.55 ? vec3(0.78, 0.42, 0.36) : pick < 0.8 ? vec3(0.46, 0.56, 0.78) : vec3(0.62);
		col *= mix(vec3(1.0), paint, paint_vary);
	}
	if (rust > 0.0) {
		float r = fbm(vec2(along, w_pos.y) * 2.3 + 11.0);
		float spots = smoothstep(0.56, 0.74, r);
		float runs = smoothstep(0.5, 0.8, fbm(vec2(along * 7.0, w_pos.y * 0.5) + 5.0)) * smoothstep(1.8, 0.1, w_pos.y);
		col = mix(col, vec3(0.2, 0.1, 0.05) * (0.7 + r * 0.6), clamp((spots + runs * 0.7) * rust, 0.0, 1.0));
	}

	// Water film
	float sheet = smoothstep(0.35, 0.7, fbm(vec2(along * 5.0, w_pos.y * 0.45 + TIME * 0.35)));
	float film = wetness * wet_response * clamp(up + side * (0.45 + 0.45 * sheet), 0.0, 1.0);
	float metal = orm.b * metallic_mult;
	float porous = clamp((orm.g - 0.35) * 1.8, 0.0, 1.0) * (1.0 - metal);
	col *= mix(1.0, 0.48, film * porous);
	float rough = mix(orm.g, min(orm.g, wet_roughness + 0.14 * side * (1.0 - sheet)), film);

	// Beads on upward faces
	vec2 bead = (vec2(vnoise(w_pos.xz * 90.0), vnoise(w_pos.zx * 90.0 + 31.0)) - 0.5) * up * film * 0.35;

	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = clamp(rough, 0.06, 1.0);
	SPECULAR = 0.5;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.35;
	NORMAL_MAP = vec3(nm.xy + bead, nm.z);
	NORMAL_MAP_DEPTH = normal_strength;
}
