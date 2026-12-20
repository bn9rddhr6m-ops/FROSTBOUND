shader_type spatial;
// Ice on the cab windshield. `frost` 0..1 comes from VehicleSystems: it creeps
// in from the frame first, in feathery fern-like patches, until the glass is
// a milky white sheet. Procedural, no textures.
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

uniform float frost : hint_range(0.0, 1.0) = 0.0;
uniform vec3 ice_color : source_color = vec3(0.80, 0.86, 0.93);
// Pane size in metres, so the crystals keep their size on any glass.
uniform vec2 pane_size = vec2(3.9, 0.86);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

// Sharp branching streaks: ridges of warped noise.
float ferns(vec2 p) {
	vec2 w = p + 0.6 * vec2(fbm(p * 0.7), fbm(p * 0.7 + 3.1));
	float r = 1.0 - abs(fbm(w * 3.0) * 2.0 - 1.0);
	return pow(r, 10.0);
}

void fragment() {
	vec2 m = UV * pane_size;
	vec2 edge2 = min(UV, 1.0 - UV) * pane_size;
	float edge = min(edge2.x, edge2.y * 1.6);           // metres from the frame
	float big = fbm(m * 1.6);
	// Where the ice front is: near the frame first, ragged.
	float reach = frost * 1.35;
	float front = edge * 1.1 + big * 0.45 - 0.12;
	float covered = smoothstep(front - 0.05, front + 0.02, reach);
	float fern = ferns(m * 3.0) * 0.6 + ferns(m * 8.0 + 5.0) * 0.4;
	float fine = fbm(m * 22.0);
	// Thick milky ice once nearly full; thin feathers near the front.
	float thick = smoothstep(0.55, 1.0, frost) * 0.55;
	float body = clamp(covered * (0.45 + 0.35 * fern + 0.25 * fine) + covered * thick, 0.0, 0.97);
	ALBEDO = ice_color * (0.82 + 0.25 * fern + 0.1 * fine);
	ALPHA = body;
	ROUGHNESS = 0.45 + 0.4 * fine;
	SPECULAR = 0.6;
}
