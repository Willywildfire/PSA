shader_type canvas_item;

// Polaris seen from space. The coast on the rim matches the physical surface via u_land.
uniform sampler2D u_land : filter_linear, repeat_enable;
uniform vec2 u_sun = vec2(0.72, -0.69);
uniform int u_octaves = 5;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < u_octaves; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(11.7, 5.3);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.4; // planet radius = 1
	float r = length(p);
	float aa = fwidth(r);
	vec2 sun = normalize(u_sun);
	float z = sqrt(max(1.0 - r * r, 0.0));
	vec3 n = vec3(p, z);
	float light = smoothstep(-0.25, 0.55, dot(n, normalize(vec3(sun, 0.45))));

	// Spherical-looking coordinates.
	vec2 s = p / (0.55 + 0.45 * z);
	float rim_land = texture(u_land, vec2(fract(atan(p.x, -p.y) / TAU), 0.5)).r;
	float h = fbm(s * 3.2 + 4.0);
	h = mix(h, 0.30 + 0.40 * rim_land, smoothstep(0.86, 0.99, r));
	float land = smoothstep(0.495, 0.51, h);

	vec3 ocean = mix(vec3(0.015, 0.09, 0.22), vec3(0.06, 0.36, 0.52), smoothstep(0.36, 0.50, h));
	float detail = fbm(s * 11.0);
	vec3 ground = mix(vec3(0.55, 0.70, 0.80), vec3(0.93, 0.97, 1.0), smoothstep(0.35, 0.65, detail));
	ground = mix(ground, vec3(0.27, 0.33, 0.45), smoothstep(0.60, 0.72, fbm(s * 7.0 + 9.0)));
	vec3 col = mix(ocean, ground, land);
	col += vec3(1.0, 0.85, 0.65) * pow(max(dot(n, normalize(vec3(sun, 1.4))), 0.0), 40.0) * 0.45 * (1.0 - land);

	// Swirled clouds and their shadows.
	vec2 q = s * vec2(2.6, 4.2) + fbm(s * 2.0 + TIME * 0.004) * 2.2 + vec2(TIME * 0.006, 0.0);
	float cloud = smoothstep(0.50, 0.75, fbm(q));
	col *= 1.0 - smoothstep(0.50, 0.75, fbm(q + sun * 0.12)) * 0.28;
	col = mix(col, vec3(0.97, 0.98, 1.0), cloud * 0.85);

	col *= mix(vec3(0.05, 0.07, 0.16), vec3(1.0), light);
	col += vec3(1.0, 0.42, 0.22) * exp(-pow((light - 0.3) * 6.0, 2.0)) * 0.13;
	col = mix(col, vec3(0.25, 0.70, 1.0), pow(1.0 - z, 3.0) * 0.75 * (0.25 + 0.75 * light));

	float disc = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, r);
	float halo = exp(-max(r - 1.0, 0.0) * 28.0) * (1.0 - smoothstep(1.12, 1.2, r));
	float day = smoothstep(-0.4, 0.7, dot(p / max(r, 0.001), sun));
	vec3 halo_col = mix(vec3(0.10, 0.20, 0.55), vec3(0.35, 0.85, 1.0), day);
	COLOR = vec4(mix(halo_col, col, disc), max(disc, halo * (0.25 + 0.6 * day)));
}
