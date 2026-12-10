shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
// Interior mapping: each 3 m facade cell gets a ray-traced fake room behind the glass.
// No geometry, no textures. The room box (walls, floor, ceiling) is traced first, then
// flat "cards" standing at fixed depths are layered over it back to front: furniture against
// the back wall, a sofa or a table, a hanging lamp. No people: drawn flat, they read as
// cut-outs.
// Everything varies by a per-window hash: wallpaper, pictures, a doorway to a lit hall,
// curtains or blinds, a TV, lights off. Net curtains and misted glass soften most of it.
#include "include/common.gdshaderinc"

uniform float lit_chance = 0.34;
uniform float room_depth = 3.2;
uniform float glow = 1.0;
uniform vec3 force_tint : source_color = vec3(1.0);
uniform float shop = 0.0;           // 1 = convenience store: shelves, fridges, a counter

varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float box2(vec2 p, vec2 c, vec2 b) {
	vec2 d = abs(p - c) - b;
	return 1.0 - smoothstep(0.0, 0.02, max(d.x, d.y));
}

float disc(vec2 p, vec2 c, float r) {
	return 1.0 - smoothstep(r - 0.015, r + 0.015, length(p - c));
}

// Where the view ray crosses the plane z = depth, in room x/y; w = 1 if in front of `limit`.
vec3 card(vec3 ro, vec3 rd, float depth, float limit) {
	float t = depth / rd.z;
	return vec3(ro.xy + rd.xy * t, step(t, limit));
}

// Light from the room lamp (and a little fill) at a point with normal n.
float lamp_light(vec3 p, vec3 n, vec3 lamp) {
	vec3 l = lamp - p;
	float d2 = dot(l, l);
	return max(dot(n, l) / sqrt(d2), 0.0) * 1.9 / (0.3 + d2) + 0.06;
}

// Spines on shelves: a bookcase, or packets in the shop
vec3 shelves(vec2 p, float pitch, float seed, float fill) {
	float row = floor(p.y / pitch);
	float fy = fract(p.y / pitch);
	float wide = mix(0.04, 0.12, hash12(vec2(row, floor(p.x / 0.5) + seed)));
	float slot = floor(p.x / wide);
	float hh = hash12(vec2(slot, row) + seed);
	float tall = 0.5 + 0.4 * hash12(vec2(slot * 1.7, row + seed));
	vec3 c = 0.5 + 0.5 * cos(6.283 * (hh * 1.3 + vec3(0.0, 0.18, 0.42)));
	// Faded packaging under dim strip lights, not a box of crayons
	c = mix(vec3(dot(c, vec3(0.33))), c, 0.35) * 0.6;
	// Each pack rounds off at its sides and sits in its shelf's shadow at the bottom
	float fy0 = clamp((fy - 0.06) / max(tall, 0.01), 0.0, 1.0);
	c = mix(vec3(0.62, 0.55, 0.45), c, fill) * (0.55 + 0.45 * smoothstep(0.0, 0.25, fract(p.x / wide)) * smoothstep(1.0, 0.75, fract(p.x / wide))) * (0.55 + 0.45 * fy0);
	float gap = step(hh, 0.12);
	// Labels: a pale band across most packs
	c = mix(c, vec3(0.5), step(0.35, hh) * step(abs(fy - 0.06 - tall * 0.45), 0.05) * fill);
	// Bottles: narrow the top of tall slim items into a neck
	float fx = fract(p.x / wide) - 0.5;
	float neck = step(0.75, hash12(vec2(slot, row) + seed + 3.0)) * step(tall * 0.7, fy - 0.06) * step(0.18, abs(fx));
	vec3 shelf_edge = fill > 0.75 ? vec3(0.9, 0.9, 0.85) : vec3(0.32, 0.22, 0.14);
	return fy < 0.06 ? shelf_edge : (fy - 0.06 < tall && gap < 0.5 && neck < 0.5 ? c : vec3(0.07, 0.05, 0.04));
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
	float h4 = hash12(seed + 42.7);
	float h5 = hash12(seed + 63.1);
	float is_shop = step(0.5, shop);

	// --- the room box --------------------------------------------------------
	vec3 ro = vec3(q, 0.0);
	vec3 far = vec3(rd.x > 0.0 ? 3.0 : 0.0, rd.y > 0.0 ? 2.8 : 0.0, room_depth);
	vec3 tt = (far - ro) / (rd + vec3(1e-5));
	float hit = min(tt.x, min(tt.y, tt.z));
	vec3 pos = ro + rd * hit;

	vec3 wall_col = mix(vec3(0.62, 0.5, 0.36), vec3(0.45, 0.52, 0.48), step(0.6, h2));
	wall_col = mix(wall_col, vec3(0.6, 0.34, 0.28), step(0.86, h2));
	wall_col = mix(wall_col, vec3(0.82, 0.84, 0.8), is_shop);
	vec3 lamp_pos = vec3(1.5 + (h3 - 0.5) * 1.2, 2.3, 1.4);
	float tv_room = step(0.8, h4) * (1.0 - is_shop);
	float door_x = h5 < 0.5 ? 0.55 + h5 : 2.0 + (h5 - 0.5);
	float hall = step(0.35, h3);       // the hall light is on
	vec3 rn;
	vec3 col;
	float extra = 0.0;                 // self-lit (doesn't take the room lamp)
	if (hit == tt.z) {
		rn = vec3(0.0, 0.0, -1.0);
		col = wall_col;
		// Wallpaper stripes in some rooms, a skirting board in all
		col *= 1.0 - 0.08 * step(0.55, h1) * step(0.5, fract(pos.x * 5.0));
		col = mix(col, vec3(0.2, 0.14, 0.1), step(pos.y, 0.12));
		// Pictures: a frame, a mount, something inside
		for (int i = 0; i < 2; i++) {
			float fi = float(i);
			vec2 pc = vec2(0.6 + fi * 1.6 + hash12(seed + fi) * 0.4, 1.55 + hash12(seed + fi + 4.0) * 0.25);
			vec2 ps = vec2(0.18, 0.22) * (0.8 + 0.6 * hash12(seed + fi + 9.0));
			vec3 art = 0.5 + 0.45 * cos(6.283 * (hash12(seed + fi * 3.0) + vec3(0.0, 0.3, 0.6)));
			art *= 0.6 + 0.4 * vnoise(pos.xy * 14.0 + fi * 7.0);
			col = mix(col, vec3(0.12, 0.08, 0.05), box2(pos.xy, pc, ps + 0.03) * (1.0 - is_shop));
			col = mix(col, art, box2(pos.xy, pc, ps) * (1.0 - is_shop));
		}
		// A wall clock in some rooms
		float clk = disc(pos.xy, vec2(2.4, 2.25), 0.13) * step(0.6, h5) * (1.0 - is_shop);
		col = mix(col, vec3(0.85, 0.82, 0.75), clk);
		col = mix(col, vec3(0.05), clk * (1.0 - smoothstep(0.005, 0.015, abs(pos.x - 2.4))) * step(2.25, pos.y));
		// Doorway to the hall: dark, or lit warm from round the corner
		float door = box2(pos.xy, vec2(door_x, 1.0), vec2(0.42, 1.0)) * (1.0 - is_shop);
		vec3 hall_col = vec3(0.09, 0.06, 0.04) + hall * vec3(1.0, 0.7, 0.4) * (0.25 + 0.5 * smoothstep(0.0, 1.8, pos.y)) * smoothstep(door_x - 0.5, door_x + 0.4, pos.x);
		col = mix(col, vec3(0.0), door);
		extra += door;
		col += door * hall_col;
	} else if (hit == tt.y) {
		rn = vec3(0.0, rd.y > 0.0 ? -1.0 : 1.0, 0.0);
		if (rd.y > 0.0) {
			col = vec3(0.7, 0.66, 0.58);
			// Shop: fluorescent battens in the ceiling
			float tube = is_shop * (1.0 - smoothstep(0.03, 0.05, abs(fract(pos.z * 0.8) - 0.5))) * step(0.3, pos.x) * step(pos.x, 2.7);
			col += tube * vec3(3.0);
			extra += tube;
		} else {
			// Floorboards, a rug
			float board = fract(pos.x * 6.0 + hash12(vec2(floor(pos.x * 6.0), 0.0)) * 0.0);
			col = vec3(0.22, 0.13, 0.08) * (0.8 + 0.25 * hash12(vec2(floor(pos.x * 6.0), floor(pos.z * 0.8 + pos.x * 6.0)))) * (0.85 + 0.15 * step(0.04, board));
			col = mix(col, vec3(0.32, 0.3, 0.28), is_shop * (0.8 + 0.2 * step(0.5, fract(floor(pos.x * 3.0) * 0.5 + floor(pos.z * 3.0) * 0.5))));
			vec3 rug = 0.4 * (0.5 + 0.5 * cos(6.283 * (h3 + vec3(0.0, 0.25, 0.5))));
			rug *= 0.75 + 0.25 * step(0.5, fract((pos.x + pos.z) * 4.0));
			col = mix(col, rug, box2(pos.xz, vec2(1.5, 1.6), vec2(0.9, 0.7)) * (1.0 - is_shop));
		}
	} else {
		rn = vec3(rd.x > 0.0 ? -1.0 : 1.0, 0.0, 0.0);
		col = wall_col * 0.85;
		vec2 sp = vec2(pos.z, pos.y);
		// A poster on one side wall
		vec3 poster = 0.45 + 0.4 * cos(6.283 * (h2 + vec3(0.1, 0.4, 0.7)));
		col = mix(col, poster * (0.7 + 0.3 * vnoise(sp * 9.0)), box2(sp, vec2(1.1 + h1, 1.5), vec2(0.3, 0.42)) * step(0.4, h5) * (1.0 - is_shop) * step(0.5, rn.x * (h1 - 0.5) + 0.5));
		// Shop: one wall of lit drinks fridges
		float fridge = is_shop * step(0.0, rn.x) * step(0.15, pos.y) * step(pos.y, 2.1);
		vec3 drinks = shelves(vec2(pos.z * 1.4, pos.y), 0.34, 7.0, 0.9) * vec3(0.8, 0.95, 1.2) * 1.6;
		drinks *= 0.8 + 0.2 * smoothstep(0.0, 0.05, abs(fract(pos.z / 0.75) - 0.5));
		col = mix(col, drinks, fridge);
		extra += fridge;
	}
	if (is_shop > 0.5 && rn.y == 0.0 && extra < 0.5) {
		float u = hit == tt.z ? pos.x : pos.z;
		col = pos.y < 2.0 ? shelves(vec2(u, pos.y), 0.42, h1 * 40.0, 1.0) : col;
		// Shop sign strip along the top of the back wall
		col = mix(col, vec3(0.1, 0.55, 0.35), step(2.25, pos.y) * step(pos.y, 2.5) * step(0.5, -rn.z));
	}

	float lam = lamp_light(pos, rn, lamp_pos);
	// Shop: closed for the night, the strip lights off; the drinks fridges light it
	lam = mix(lam, 0.1 + 0.08 * pos.y, is_shop);
	vec3 warm = mix(vec3(1.0, 0.62, 0.28), vec3(0.85, 0.95, 0.9), step(0.78, h1));
	warm = mix(warm, vec3(0.95, 1.0, 0.98), is_shop);
	warm *= force_tint;
	vec3 room = mix(col * lam * warm, col, clamp(extra, 0.0, 1.0));

	// --- cards, back to front ------------------------------------------------
	// Against the back wall: a wardrobe or a bed
	vec3 c = card(ro, rd, room_depth - 0.35, hit);
	float kind = 1.0 + floor(h2 * 2.0);
	float bx = 0.5 + h1 * 2.0;
	if (is_shop < 0.5) {
		if (kind < 1.0) {
			float m = box2(c.xy, vec2(bx, 1.0), vec2(0.45, 1.0)) * c.z;
			room = mix(room, shelves(c.xy - vec2(bx, 0.0), 0.36, h3 * 10.0, 0.6) * lamp_light(vec3(c.xy, room_depth - 0.35), vec3(0, 0, -1), lamp_pos) * warm, m);
		} else if (kind < 2.0) {
			float m = box2(c.xy, vec2(bx, 1.0), vec2(0.5, 1.0)) * c.z;
			vec3 wood = vec3(0.3, 0.18, 0.1) * (0.85 + 0.15 * step(0.02, abs(c.x - bx)));
			room = mix(room, wood * lamp_light(vec3(c.xy, room_depth - 0.35), vec3(0, 0, -1), lamp_pos) * warm, m);
		} else {
			float m = box2(c.xy, vec2(bx, 0.3), vec2(0.75, 0.3)) * c.z;
			vec3 sheet = mix(vec3(0.8, 0.78, 0.72), 0.3 + 0.3 * cos(6.283 * (h4 + vec3(0.0, 0.3, 0.6))), step(0.5, h5));
			sheet *= 0.75 + 0.25 * smoothstep(0.2, 0.6, c.y);
			room = mix(room, sheet * lamp_light(vec3(c.xy, room_depth - 0.6), vec3(0, 1, -0.3), lamp_pos) * warm, m);
			float head = box2(c.xy, vec2(bx, 0.75), vec2(0.78, 0.18)) * c.z;
			room = mix(room, vec3(0.2, 0.12, 0.07) * lamp_light(vec3(c.xy, room_depth - 0.35), vec3(0, 0, -1), lamp_pos) * warm, head * step(0.6, c.y));
		}
	} else {
		// A low aisle unit in the middle of the floor
		vec3 g = card(ro, rd, 1.9, hit);
		float unit = box2(g.xy, vec2(1.2, 0.7), vec2(0.9, 0.7)) * g.z;
		room = mix(room, shelves(g.xy, 0.35, 19.0, 1.0) * 0.95, unit);
		// Shop counter with a till
		c = card(ro, rd, 1.3, hit);
		float desk = box2(c.xy, vec2(2.2, 0.5), vec2(0.7, 0.5)) * c.z;
		room = mix(room, vec3(0.5, 0.45, 0.4) * (0.7 + 0.3 * step(0.9, c.y)), desk);
		room += vec3(0.4, 0.9, 0.6) * box2(c.xy, vec2(1.8, 1.08), vec2(0.1, 0.06)) * c.z;
	}

	// TV in the corner, throwing blue light
	float tv_f = 0.35 + 0.65 * vnoise(vec2(TIME * 5.0 + h1 * 90.0, h2 * 10.0));
	c = card(ro, rd, 2.2, hit);
	float tv_x = 3.0 - bx * 0.6;
	float screen = box2(c.xy, vec2(tv_x, 0.85), vec2(0.32, 0.2)) * c.z * tv_room;
	vec3 tv_col = vec3(0.35, 0.6, 1.0) * tv_f * (0.8 + 0.2 * vnoise(c.xy * 30.0 + TIME * 3.0));
	room = mix(room, vec3(0.02), box2(c.xy, vec2(tv_x, 0.85), vec2(0.36, 0.24)) * c.z * tv_room);
	room = mix(room, tv_col * 2.0, screen);
	room = mix(room, vec3(0.03), box2(c.xy, vec2(tv_x, 0.3), vec2(0.4, 0.3)) * c.z * tv_room);

	// Mid-room: a sofa (with someone on it, if the TV is on) or a table and chairs
	c = card(ro, rd, 1.5, hit);
	float mid_lit = lamp_light(vec3(c.xy, 1.5), vec3(0, 0, -1), lamp_pos);
	if (is_shop < 0.5) {
		vec3 tint = 0.3 + 0.3 * cos(6.283 * (h5 + vec3(0.0, 0.2, 0.5)));
		if (h3 < 0.5 || tv_room > 0.5) {
			float sofa = (box2(c.xy, vec2(1.5 + (h1 - 0.5), 0.35), vec2(0.8, 0.35)) + box2(c.xy, vec2(1.5 + (h1 - 0.5), 0.6), vec2(0.85, 0.12))) * c.z;
			room = mix(room, tint * mid_lit * warm, min(sofa, 1.0));
		} else {
			float top = box2(c.xy, vec2(1.5, 0.74), vec2(0.6, 0.03));
			float legs = box2(vec2(abs(c.x - 1.5), c.y), vec2(0.52, 0.36), vec2(0.03, 0.36));
			float chair = box2(vec2(abs(c.x - 1.5), c.y), vec2(0.85, 0.7), vec2(0.18, 0.04)) + box2(vec2(abs(c.x - 1.5), c.y), vec2(0.99, 0.75), vec2(0.03, 0.45));
			room = mix(room, vec3(0.25, 0.15, 0.08) * mid_lit * warm, min(top + legs + chair, 1.0) * c.z);
			// A bottle and a glass catching the lamp
			room += warm * 0.4 * box2(c.xy, vec2(1.3, 0.85), vec2(0.025, 0.09)) * c.z * step(0.3, h4);
		}
	}

	// Hanging lamp: flex and a shade, glowing underneath
	c = card(ro, rd, lamp_pos.z, hit);
	float flex = (1.0 - smoothstep(0.004, 0.01, abs(c.x - lamp_pos.x))) * step(lamp_pos.y + 0.12, c.y) * c.z;
	vec2 sh = c.xy - lamp_pos.xy;
	float shade = step(-0.12, sh.y) * step(sh.y, 0.12) * step(abs(sh.x), 0.12 + (0.12 - sh.y) * 0.5) * c.z;
	vec3 shade_col = mix(vec3(0.75, 0.55, 0.3), vec3(0.2, 0.25, 0.22), step(0.5, h4)) * warm * 0.9;
	room = mix(room, vec3(0.02), flex * (1.0 - is_shop));
	room = mix(room, shade_col + warm * 1.6 * smoothstep(0.0, -0.12, sh.y), shade * (1.0 - is_shop));
	room += warm * 1.2 * exp(-pow(length(sh - vec2(0.0, -0.16)) * 6.0, 2.0)) * c.z * (1.0 - is_shop);


	// --- the window dressing ----------------------------------------------------
	// Curtains, or venetian blinds part-way down, hang right behind the glass
	float blinds = step(0.25, h2) * step(h2, 0.42) * (1.0 - is_shop);
	float open = max(mix(0.1, 2.2, h3), is_shop * 9.0);
	float edge = abs(q.x - 1.5) + 0.04 * sin(q.y * 4.0 + h1 * 6.0);
	float curtain = smoothstep(open, open + 0.04, edge) * step(0.42, h2) * (1.0 - is_shop);
	float fold = 0.55 + 0.45 * sin(q.x * 42.0 + sin(q.y * 1.7) * 1.2);
	vec3 cloth = mix(vec3(0.75, 0.42, 0.2), vec3(0.6, 0.12, 0.08), step(0.7, h1)) * warm * (0.12 + 0.2 * fold) * (0.5 + 0.35 * q.y / 3.0);
	room = mix(room, cloth, curtain);
	float drop = 2.8 - h4 * 1.6;
	float slat = smoothstep(0.35, 0.45, fract(q.y * 12.0)) * step(drop, q.y) * blinds;
	room = mix(room, warm * 0.35 * (0.6 + 0.4 * fract(q.y * 12.0)), slat);

	// --- what the glass does to it ------------------------------------------------
	// At night you never see a room crisply through a window: most have net curtains, and
	// on a cold wet night every pane mists over, except where drops have run down it. Both
	// turn the room into soft light, which also hides how simply it is drawn.
	vec2 lc = q - vec2(1.5 + (h3 - 0.5) * 1.2, 2.2);
	vec3 soft = warm * (0.08 + 0.4 * exp(-dot(lc, lc) * 0.7)) + room * 0.12;
	soft = mix(soft, vec3(0.55, 0.75, 0.85) * (0.12 + 0.25 * smoothstep(1.5, 3.0, q.x)), is_shop);   // the fridges' cold glow
	float net = step(0.35, hash12(seed + 71.0)) * (1.0 - is_shop) * (1.0 - curtain) * (1.0 - slat);
	float weave = 0.8 + 0.2 * sin(q.x * 150.0) * sin(q.y * 150.0);
	room = mix(room, soft * weave, net * 0.85);
	float runs = smoothstep(0.6, 0.78, vnoise(vec2(q.x * 24.0, q.y * 0.5 + h2 * 7.0)));
	float mist = mix(0.55, 0.9, is_shop) * (1.0 - runs * mix(1.0, 0.6, is_shop));
	room = mix(room, soft, mist);

	float lit = max(step(1.0 - lit_chance, hash12(seed + 33.3)), is_shop);
	float tv = tv_room * (1.0 - lit);
	// Lights off: only the TV and the hall remain
	vec3 dark = (col * 0.3 + room * 0.15) * vec3(0.25, 0.5, 1.0) * tv * tv_f + room * 0.04 * hall;
	vec3 em = room * lit + dark;
	em *= mix(1.0, 0.8, is_shop);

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
