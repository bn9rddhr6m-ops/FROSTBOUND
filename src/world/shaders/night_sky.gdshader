shader_type sky;
// Polar night sky: deep blue zenith, a faint glow along the horizon, stars
// that thin out near the horizon haze, and the moon at the first light.

uniform vec3 zenith : source_color = vec3(0.006, 0.01, 0.024);
uniform vec3 horizon : source_color = vec3(0.12, 0.16, 0.24);
uniform vec3 ground : source_color = vec3(0.02, 0.025, 0.035);
uniform float star_density = 0.9975;
uniform float star_brightness = 2.2;
uniform float moon_size = 0.012;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void sky() {
	vec3 d = EYEDIR;
	float up = d.y;
	vec3 col = mix(horizon, zenith, pow(clamp(up, 0.0, 1.0), 0.35));
	if (up < 0.0) {
		col = mix(horizon, ground, clamp(-up * 8.0, 0.0, 1.0));
	}
	{
		// Stars on a fine direction grid; each cell holds at most one star.
		vec3 cell = floor(d * 380.0);
		float h = hash13(cell);
		if (h > star_density && up > 0.02) {
			vec3 center = (cell + 0.5 + (vec3(hash13(cell + 7.0), hash13(cell + 13.0), hash13(cell + 29.0)) - 0.5) * 0.6) / 380.0;
			float s = smoothstep(0.0028, 0.0, length(d - normalize(center)));
			float twinkle = 0.6 + 0.4 * hash13(cell + 3.0);
			col += vec3(0.85, 0.9, 1.0) * s * star_brightness * twinkle * smoothstep(0.02, 0.25, up);
		}
	}
	// The moon: the first directional light.
	if (LIGHT0_ENABLED) {
		float m = dot(d, LIGHT0_DIRECTION);
		float disk = smoothstep(cos(moon_size), cos(moon_size * 0.85), m);
		float halo = pow(max(m, 0.0), 300.0) * 0.25 + pow(max(m, 0.0), 30.0) * 0.04;
		col += vec3(0.95, 0.97, 1.0) * disk * 3.0 + vec3(0.5, 0.6, 0.8) * halo;
	}
	COLOR = col;
}
