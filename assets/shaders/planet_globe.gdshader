shader_type canvas_item;

// Polaris seen from space. The coast on the rim matches the physical surface via u_land.
uniform sampler2D u_land : filter_linear, repeat_enable;
uniform vec2 u_sun = vec2(0.72, -0.69);
uniform int u_octaves = 5;
uniform float u_cloud_strength = 0.85;

#include "res://assets/shaders/noise_common.gdshaderinc"

float fbm_n(vec2 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < octaves; i++) {
		v += a * vnoise(p);
		p = mat2(vec2(1.62, 1.18), vec2(-1.18, 1.62)) * p + vec2(11.7, 5.3);
		a *= 0.5;
	}
	return v + a;
}

// Geography always uses the same octaves: quality never moves a coastline.
float fbm(vec2 p) { return fbm_n(p, 5); }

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
	vec2 warp = vec2(fbm(s * 2.3 + 17.0), fbm(s * 2.3 + 41.0)) - 0.5;
	vec2 g = s + warp * 0.55;
	float arc_n = atan(p.x, -p.y) / TAU + (fbm(s * 7.0 + 3.0) - 0.5) * 0.05 * (1.0 - smoothstep(0.93, 1.0, r));
	float rim_land = texture(u_land, vec2(fract(arc_n), 0.5)).r;
	float h = fbm(g * 3.0 + 4.0) + (fbm(g * 13.0 + 2.0) - 0.5) * 0.09;
	h = mix(h, 0.32 + 0.36 * rim_land + (h - 0.5) * 0.25, smoothstep(0.78, 0.99, r));
	float land = smoothstep(0.497, 0.509, h);
	// The north-pole bay is narrower than a texel at full overview. Keep it on the
	// rim, with ragged soft shores so no straight sector edge shows while zooming.
	float ragged = fbm(p * 90.0) - 0.5;
	float arc_m = atan(p.x, -p.y) * 300000.0 + ragged * 9000.0 * (1.0 - smoothstep(0.985, 1.0, r));
	float arctic = smoothstep(-900.0, 1400.0, arc_m) * (1.0 - smoothstep(13500.0, 18500.0, arc_m));
	float rim_w = smoothstep(0.955, 0.999, r + ragged * 0.035);
	land = mix(land, 1.0 - arctic, rim_w * (1.0 - smoothstep(17500.0, 24000.0, abs(arc_m))));

	float detail = fbm(g * 11.0);
	// Deep basins, open sea and turquoise shelves.
	float basin = fbm(g * 5.0 + 23.0);
	vec3 ocean = mix(vec3(0.012, 0.065, 0.180), vec3(0.028, 0.170, 0.345), smoothstep(0.30, 0.70, basin));
	ocean = mix(ocean, vec3(0.055, 0.310, 0.480), smoothstep(0.40, 0.50, h));
	ocean = mix(ocean, vec3(0.170, 0.520, 0.600), smoothstep(0.470, 0.500, h) * 0.8);
	ocean *= 0.95 + 0.10 * fbm(s * 34.0);
	// Temperate, steppe and ice belts; geography is stable, weather drifts.
	float latitude = abs(p.y) + (fbm(g * 6.0 + 8.0) - 0.5) * 0.24;
	float moisture = fbm(g * 4.5 + vec2(18.9, 6.4));
	float relief = fbm(g * 9.0 + 9.0);
	vec3 temperate = mix(vec3(0.15, 0.28, 0.22), vec3(0.37, 0.50, 0.33), smoothstep(0.40, 0.66, detail));
	vec3 tundra = mix(vec3(0.36, 0.45, 0.43), vec3(0.62, 0.71, 0.71), detail);
	vec3 dry_ground = mix(vec3(0.43, 0.38, 0.29), vec3(0.66, 0.56, 0.39), detail);
	vec3 ground = mix(dry_ground, temperate, smoothstep(0.40, 0.58, moisture));
	ground = mix(ground, tundra, smoothstep(0.38, 0.64, latitude));
	ground = mix(ground, vec3(0.34, 0.39, 0.45), smoothstep(0.56, 0.70, relief) * 0.85);
	// Ridge shading from the sun side.
	float lift = fbm(g * 9.0 + sun * 0.20 + 9.0) - relief;
	ground *= 1.0 - clamp(lift * 2.4, -0.28, 0.28);
	ground = mix(ground, vec3(0.88, 0.93, 0.97), smoothstep(0.66, 0.74, relief));
	// Ragged polar caps with sea ice around them.
	float cap = latitude + (detail - 0.5) * 0.22;
	ground = mix(ground, mix(vec3(0.76, 0.85, 0.93), vec3(0.95, 0.98, 1.0), detail), smoothstep(0.66, 0.73, cap));
	float pack = smoothstep(0.74, 0.86, cap) * smoothstep(0.34, 0.60, fbm(g * 21.0 + 5.0));
	ocean = mix(ocean, vec3(0.72, 0.84, 0.92), pack * 0.9);
	vec3 col = mix(ocean, ground, land);
	vec3 half_v = normalize(vec3(sun, 1.4));
	float spec = pow(max(dot(n, half_v), 0.0), 36.0);
	col += vec3(1.0, 0.85, 0.65) * spec * (0.30 + 0.35 * fbm(s * 55.0)) * (1.0 - land) * (1.0 - pack);

	// Fine grain that only appears when the disc is large enough to resolve it.
	float fine_a = 1.0 - smoothstep(0.25, 0.8, aa * 90.0);
	float fine_b = 1.0 - smoothstep(0.25, 0.8, aa * 380.0);
	col *= 1.0 + (vnoise(g * 90.0) - 0.5) * 0.16 * fine_a + (vnoise(g * 380.0) - 0.5) * 0.12 * fine_b;

	// Swirled clouds and their shadows.
	vec2 swirl = vec2(fbm_n(s * 2.0 + TIME * 0.004, u_octaves), fbm_n(s * 2.0 + 31.0, u_octaves)) - 0.5;
	vec2 q = s * vec2(2.4, 4.0) + swirl * 2.8 + vec2(TIME * 0.006, 0.0);
	float wisps = 0.65 + 0.7 * fbm_n(q * 3.7, u_octaves);
	float cloud = clamp(smoothstep(0.53, 0.78, fbm_n(q, u_octaves)) * wisps, 0.0, 1.0);
	col *= 1.0 - smoothstep(0.53, 0.78, fbm_n(q + sun * 0.12, u_octaves)) * 0.24;
	col = mix(col, vec3(0.97, 0.98, 1.0), cloud * u_cloud_strength);

	col *= mix(vec3(0.05, 0.07, 0.16), vec3(1.0), light);
	col += vec3(1.0, 0.42, 0.22) * exp(-pow((light - 0.3) * 6.0, 2.0)) * 0.13;
	col = mix(col, vec3(0.25, 0.70, 1.0), pow(1.0 - z, 3.0) * 0.75 * (0.25 + 0.75 * light));

	float disc = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, r);
	float halo = exp(-max(r - 1.0, 0.0) * 28.0) * (1.0 - smoothstep(1.12, 1.2, r));
	float day = smoothstep(-0.4, 0.7, dot(p / max(r, 0.001), sun));
	vec3 halo_col = mix(vec3(0.10, 0.20, 0.55), vec3(0.35, 0.85, 1.0), day);
	COLOR = vec4(mix(halo_col, col, disc), max(disc, halo * (0.25 + 0.6 * day)));
}
