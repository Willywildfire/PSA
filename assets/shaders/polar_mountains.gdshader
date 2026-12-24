shader_type canvas_item;

// Three parallax ranges drawn per pixel: irregular ridged profiles, gullies, snow and haze.
#include "res://assets/shaders/noise_common.gdshaderinc"

uniform vec2 u_size = vec2(1920.0, 1080.0);
uniform float u_ppm = 14.0;
uniform float u_cam_arc = 0.0;
uniform float u_cam_alt = 10.0;
uniform float u_opacity = 1.0;
uniform int u_quality = 2;

float noise1(float x, float seed) {
	return vnoise(vec2(x, seed));
}

// Ridged fractal skyline in 0..1. px = pixel footprint in noise units.
float skyline(float x, float seed, float px, int octaves) {
	x += (noise1(x * 0.7, seed + 40.0) - 0.5) * 0.9;
	float v = 0.0;
	float a = 0.55;
	float f = 1.0;
	float prev = 1.0;
	for (int i = 0; i < octaves; i++) {
		float n = 1.0 - abs(noise1(x * f, seed + float(i) * 7.0) * 2.0 - 1.0);
		n *= n;
		float keep = 1.0 - smoothstep(0.2, 0.6, px * f);
		v += mix(0.33, n, keep) * a * mix(1.0, prev, 0.45);
		prev = n;
		f *= 2.13;
		a *= 0.5;
	}
	float massif = 0.35 + 0.9 * noise1(x * 0.31, seed + 90.0);
	return clamp(v * massif, 0.0, 1.1);
}

void fragment() {
	vec2 p = UV * u_size;
	float unit = u_size.y / 1080.0;
	float sea_y = u_size.y * 0.5 + u_cam_alt * u_ppm;
	// The terrain mesh always covers everything below the curved sea horizon.
	float dx = p.x - u_size.x * 0.5;
	if (p.y > sea_y + dx * dx / (600000.0 * u_ppm) + 24.0) {
		discard;
	}
	vec3 sum = vec3(0.0);
	float cov = 0.0;
	// Near to far, stopping as soon as the pixel is opaque (cheap on mobile).
	for (int i = 2; i >= (u_quality > 0 ? 0 : 1) && cov < 0.995; i--) {
		float fi = float(i);
		float k = 2.9 - fi * 0.7;
		float q = u_ppm / (1.0 + u_ppm * k) * unit;
		float base = min(sea_y, u_size.y * (0.76 + fi * 0.07) + max(u_cam_alt - 8.0, -20.0) * q * 0.65);
		float height = 1150.0 - fi * 360.0;
		float len = 1900.0 - fi * 430.0;
		float seed = 11.0 + fi * 23.0;
		if (p.y < base - height * 1.1 * q) {
			continue;
		}
		float u = (p.x - u_size.x * 0.5) / q + u_cam_arc;
		float px = 1.0 / (q * len);
		float top = base - skyline(u / len, seed, px, 4 + u_quality) * height * q - 4.0 * unit;
		float cover = clamp(p.y - top + 0.5, 0.0, 1.0);
		if (cover <= 0.0) {
			continue;
		}
		float below = max(p.y - top, 0.0) / (height * q); // 0 at the crest
		float elev = max(base - p.y, 0.0) / (height * q);
		// Spurs run diagonally down from the crest.
		float warp = (vnoise(vec2(u / len * 7.0, below * 6.0 + seed)) - 0.5) * 0.22;
		float su = u / len + below * 0.34 + warp;
		float e = 0.035;
		float grad = skyline(su + e, seed, px * 2.0, 4) - skyline(su - e, seed, px * 2.0, 4);
		float lit = smoothstep(-0.07, 0.07, grad * -1.0);
		float grain = vnoise(vec2(u / len * 38.0 + warp * 20.0, below * 30.0)) - 0.5;
		grain *= 1.0 - smoothstep(0.1, 0.4, px * 38.0);
		vec3 rock_col = mix(vec3(0.20, 0.31, 0.50), vec3(0.40, 0.55, 0.70), lit);
		rock_col += grain * 0.09;
		vec3 snow_col = mix(vec3(0.60, 0.71, 0.90), vec3(0.95, 0.97, 1.0), lit);
		float snow_n = vnoise(vec2(su * 16.0, below * 9.0 + seed)) * 0.6 + vnoise(vec2(su * 47.0, below * 17.0)) * 0.4;
		float snow = smoothstep(-0.06, 0.06, elev - 0.40 + (snow_n - 0.5) * 0.75);
		snow = max(snow, 1.0 - smoothstep(0.02, 0.07, below + (snow_n - 0.5) * 0.08));
		vec3 col = mix(rock_col, snow_col, snow);
		// Aerial perspective: farther ranges and valley floors dissolve into haze.
		vec3 haze = vec3(0.66, 0.83, 0.94);
		float fog = clamp(0.52 - fi * 0.20 + (1.0 - smoothstep(0.0, 0.34, elev)) * 0.45, 0.0, 0.92);
		col = mix(col, haze, fog);
		sum += col * cover * (1.0 - cov);
		cov += cover * (1.0 - cov);
	}
	COLOR = vec4(sum / max(cov, 0.001), cov * u_opacity);
}
