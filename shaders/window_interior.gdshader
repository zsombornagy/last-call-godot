shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
// Interior mapping: each 3 m facade cell gets a ray-traced fake room behind the glass.
// No geometry, no textures. Rooms vary by hash: colour, curtains, furniture, TV, lights off.
#include "include/common.gdshaderinc"

uniform float lit_chance = 0.34;
uniform float room_depth = 3.2;
uniform float glow = 1.0;
uniform vec3 force_tint : source_color = vec3(1.0);
uniform float shop = 0.0;           // 1 = stocked shelves, no curtains, always open

varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float box2(vec2 p, vec2 c, vec2 b) {
	vec2 d = abs(p - c) - b;
	return 1.0 - smoothstep(0.0, 0.03, max(d.x, d.y));
}

void fragment() {
	vec3 n = normalize(w_nrm);
	vec3 t = normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec3 ray = normalize(w_pos - CAMERA_POSITION_WORLD);
	vec3 rd = vec3(dot(ray, t), ray.y, max(-dot(ray, n), 0.001));
	vec2 wall = vec2(dot(w_pos, t), w_pos.y);
	vec2 id = floor(wall / 3.0);
	vec2 q = wall - id * 3.0;
	float plane_id = floor(dot(w_pos, n) / 2.0 + 0.5);
	vec2 seed = id + vec2(plane_id * 17.0, plane_id * 5.0 + n.x * 3.0);
	float h1 = hash12(seed + 1.3);
	float h2 = hash12(seed + 8.9);
	float h3 = hash12(seed + 15.1);

	// Slab intersection with the room box
	vec3 ro = vec3(q, 0.0);
	vec3 far = vec3(rd.x > 0.0 ? 3.0 : 0.0, rd.y > 0.0 ? 2.8 : 0.0, room_depth);
	vec3 tt = (far - ro) / (rd + vec3(1e-5));
	float hit = min(tt.x, min(tt.y, tt.z));
	vec3 pos = ro + rd * hit;

	vec3 wall_col = mix(vec3(0.62, 0.5, 0.36), vec3(0.45, 0.52, 0.48), step(0.6, h2));
	wall_col = mix(wall_col, vec3(0.6, 0.34, 0.28), step(0.86, h2));
	vec3 lamp_pos = vec3(1.5 + (h3 - 0.5) * 1.2, 2.45, 1.4);
	vec3 rn;
	vec3 col;
	if (hit == tt.z) {
		rn = vec3(0.0, 0.0, -1.0);
		col = wall_col;
		col = mix(col, vec3(0.16, 0.1, 0.07), box2(pos.xy, vec2(0.6 + h3 * 1.6, 1.0), vec2(0.42, 1.0)));
		col = mix(col, vec3(0.1, 0.13, 0.15), box2(pos.xy, vec2(2.4 - h3 * 1.7, 1.75), vec2(0.28, 0.2)));
	} else if (hit == tt.y) {
		rn = vec3(0.0, rd.y > 0.0 ? -1.0 : 1.0, 0.0);
		col = rd.y > 0.0 ? vec3(0.7, 0.66, 0.58) : vec3(0.22, 0.13, 0.08);
	} else {
		rn = vec3(rd.x > 0.0 ? -1.0 : 1.0, 0.0, 0.0);
		col = wall_col * 0.85;
	}
	if (shop > 0.5 && rn.y == 0.0) {
		// Shelves of packets and bottles on every wall
		float u = hit == tt.z ? pos.x : pos.z;
		float row = floor(pos.y / 0.42);
		float fy = fract(pos.y / 0.42);
		float wide = mix(0.07, 0.17, hash12(vec2(row, floor(u / 0.7) + h1 * 40.0)));
		vec2 slot = vec2(floor(u / wide), row);
		float hh = hash12(slot + 3.0);
		float tall = 0.45 + 0.4 * hash12(vec2(row, floor(u / 0.35)));
		vec3 pack = 0.5 + 0.5 * cos(6.283 * (hh * 1.3 + vec3(0.0, 0.18, 0.42)));
		pack = mix(vec3(0.8, 0.75, 0.65), pack, 0.75) * (0.5 + 0.5 * smoothstep(0.0, 0.2, fract(u / wide)));
		col = fy < 0.07 ? vec3(0.5, 0.45, 0.38) : (fy - 0.07 < tall && pos.y < 2.2 ? pack : vec3(0.1, 0.07, 0.05));
	}
	vec3 to_lamp = lamp_pos - pos;
	float d2 = dot(to_lamp, to_lamp);
	float lam = max(dot(rn, to_lamp) / sqrt(d2), 0.0) * 1.9 / (0.3 + d2) + 0.05;
	lam = mix(lam, 0.75 + 0.15 * pos.y, shop);

	vec3 warm = mix(vec3(1.0, 0.62, 0.28), vec3(0.85, 0.95, 0.9), step(0.78, h1));
	warm *= force_tint;
	vec3 room = col * lam * warm;

	// Mid-depth furniture silhouettes
	float tm = 1.5 / rd.z;
	vec2 m = ro.xy + rd.xy * tm;
	float sil = (1.0 - shop) * box2(m, vec2(0.5 + h1 * 2.0, 0.4), vec2(0.5, 0.45));
	sil = max(sil, (1.0 - shop) * (1.0 - smoothstep(0.15, 0.2, length((m - vec2(2.5 - h2 * 2.0, 1.05)) * vec2(1.0, 0.75)))));
	room = mix(room, room * 0.12, sil * step(tm, hit));
	float bulb = exp(-pow(length((ro + rd * ((1.4) / rd.z) - lamp_pos).xy) * 7.0, 2.0));
	room += warm * bulb * 2.5;

	// Curtains hang right behind the glass
	float open = max(mix(0.1, 2.2, h3), shop * 9.0);
	float edge = abs(q.x - 1.5) + 0.04 * sin(q.y * 4.0 + h1 * 6.0);
	float curtain = smoothstep(open, open + 0.04, edge) * step(0.25, h2);
	float fold = 0.55 + 0.45 * sin(q.x * 42.0 + sin(q.y * 1.7) * 1.2);
	vec3 cloth = mix(vec3(0.75, 0.42, 0.2), vec3(0.6, 0.12, 0.08), step(0.7, h1)) * warm * (0.12 + 0.2 * fold) * (0.5 + 0.35 * q.y / 3.0);
	room = mix(room, cloth, curtain);

	float lit = max(step(1.0 - lit_chance, hash12(seed + 33.3)), shop);
	float tv = step(0.9, hash12(seed + 51.7)) * (1.0 - lit);
	float tv_f = 0.35 + 0.65 * vnoise(vec2(TIME * 5.0 + h1 * 90.0, h2 * 10.0));
	vec3 em = room * lit + (col * 0.35 * (1.0 - curtain) + curtain * 0.05) * vec3(0.25, 0.5, 1.0) * tv * tv_f;

	// Rain beading and a little dirt on the pane
	vec2 gp = wall * 38.0;
	float bead = smoothstep(0.72, 0.95, vnoise(gp) * 0.6 + vnoise(gp * 2.3) * 0.5) * wetness;
	float dirt = fbm(wall * 2.5);

	ALBEDO = vec3(0.012, 0.014, 0.016) + dirt * 0.012;
	ROUGHNESS = mix(0.05, 0.28, dirt * dirt) + bead * 0.1;
	SPECULAR = 0.6;
	METALLIC = 0.0;
	EMISSION = em * (0.6 + 0.4 * (1.0 - dirt)) * (1.0 + bead * 0.5) * glow * mains_power;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(t * (vnoise(gp) - 0.5) + vec3(0.0, vnoise(gp + 9.0) - 0.5, 0.0), 0.0)).xyz * bead * 0.6);
}
