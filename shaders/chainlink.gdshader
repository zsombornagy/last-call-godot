shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
// Chain-link mesh on a plain quad: diamond wires drawn from UV, their coverage antialiased
// so the fence thins to a grey haze with distance instead of shimmering.
uniform vec2 panel = vec2(2.0, 1.9);      // metres, to keep the diamonds square
uniform float pitch = 0.16;               // metres between wires: coarse, so it can't shimmer
uniform float wire = 0.006;               // wire radius, metres

void fragment() {
	vec2 p = UV * panel / pitch;
	vec2 d = vec2(p.x + p.y, p.x - p.y) * 0.7071;
	vec2 g = abs(fract(d) - 0.5);
	float dist = (0.5 - max(g.x, g.y)) * pitch;          // metres to the nearest wire
	float aa = max(fwidth(dist), 1e-4);
	float cover = 1.0 - smoothstep(wire - aa, wire + aa, dist);
	// Far off the wires smear into a faint grey screen
	cover = max(cover, clamp(aa / pitch, 0.0, 0.2));
	ALBEDO = vec3(0.2, 0.2, 0.21);
	METALLIC = 0.6;
	ROUGHNESS = 0.6;
	ALPHA = cover;
}
