shader_type canvas_item;

// Procedural multi-layer starfield & polar nebula for Penguin Space Agency (v0.03.1).
// Mobile-optimized GLES3 / GL Compatibility fragment shader.

uniform vec2 u_viewport_size = vec2(1920.0, 1080.0);
uniform vec2 u_parallax_offset = vec2(0.0, 0.0);
uniform float u_star_visibility : hint_range(0.0, 1.0) = 1.0;
uniform float u_time = 0.0;
uniform float u_nebula_strength : hint_range(0.0, 1.5) = 1.0;

uniform vec3 u_deep_space_color : source_color = vec3(0.020, 0.047, 0.098);
uniform vec3 u_space_blue_color : source_color = vec3(0.043, 0.098, 0.188); // #0B1930
uniform vec3 u_ice_tint : source_color = vec3(0.851, 0.957, 1.000);         // #D9F4FF
uniform vec3 u_turquoise_tint : source_color = vec3(0.329, 0.875, 0.788);   // #54DFC9
uniform vec3 u_warm_tint : source_color = vec3(1.000, 0.678, 0.420);        // Warm accent

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	float n = hash21(p);
	return vec2(n, hash21(p + vec2(17.13, 41.71)));
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Lightweight 2-octave fractal noise for mobile GL Compatibility.
float fbm2(vec2 p) {
	float v = 0.0;
	v += 0.65 * value_noise(p);
	p = p * 2.07 + vec2(13.1, 7.7);
	v += 0.35 * value_noise(p);
	return v;
}

vec3 star_layer(vec2 uv_aspect, float grid_scale, float parallax_mul, float size_mul, float threshold, float seed_offset, float allow_spikes) {
	vec2 p = uv_aspect * grid_scale + u_parallax_offset * parallax_mul + vec2(seed_offset * 13.7, seed_offset * 29.3);
	vec2 cell = floor(p);
	vec2 local = fract(p) - vec2(0.5);

	float rnd = hash21(cell + vec2(seed_offset * 7.1));
	if (rnd < threshold) {
		return vec3(0.0);
	}

	vec2 jitter = (hash22(cell + vec2(seed_offset * 19.3)) - vec2(0.5)) * 0.72;
	vec2 delta = local - jitter;
	float dist = length(delta);

	float brightness_norm = clamp((rnd - threshold) / max(1.0 - threshold, 0.001), 0.0, 1.0);
	float radius = mix(0.024, 0.095, brightness_norm) * size_mul;

	float core = smoothstep(radius, radius * 0.14, dist);
	float glow = exp(-dist / max(radius * 1.95, 0.001)) * 0.38 * brightness_norm;

	// Subtle 4-point diffraction spikes on the brightest foreground/mid stars.
	float spikes = 0.0;
	if (allow_spikes > 0.5 && brightness_norm > 0.68) {
		float spike_strength = smoothstep(0.68, 1.0, brightness_norm);
		float s_len = radius * mix(3.2, 5.8, spike_strength);
		float s_wid = max(radius * 0.18, 0.005);
		float h_arm = exp(-abs(delta.y) / s_wid) * smoothstep(s_len, 0.0, abs(delta.x));
		float v_arm = exp(-abs(delta.x) / s_wid) * smoothstep(s_len, 0.0, abs(delta.y));
		spikes = (h_arm + v_arm) * 0.42 * spike_strength;
	}

	float phase = hash21(cell + vec2(53.1, 11.7)) * 6.28318;
	float speed = mix(0.28, 0.95, hash21(cell + vec2(91.4, 3.2)));
	float twinkle = 0.92 + 0.08 * sin(u_time * speed + phase);
	float chroma_shift = sin(u_time * speed * 0.4 + phase * 1.7) * 0.5 + 0.5;

	float color_pick = hash21(cell + vec2(7.7, 88.2));
	vec3 star_col = u_ice_tint;
	if (color_pick > 0.87) {
		star_col = mix(u_ice_tint, u_warm_tint, 0.62 + 0.12 * chroma_shift);
	} else if (color_pick > 0.72) {
		star_col = mix(u_ice_tint, vec3(0.76, 0.88, 1.0), 0.55);
	} else if (color_pick < 0.20) {
		star_col = mix(u_ice_tint, u_turquoise_tint, 0.52 + 0.14 * chroma_shift);
	} else if (color_pick < 0.30) {
		star_col = mix(u_ice_tint, vec3(0.78, 0.74, 1.0), 0.35);
	}

	float intensity = mix(0.42, 1.32, brightness_norm) * twinkle;
	float edge = smoothstep(0.5, 0.38, max(abs(local.x), abs(local.y)));
	return star_col * (core + glow + spikes) * intensity * edge;
}

void fragment() {
	float aspect = u_viewport_size.x / max(u_viewport_size.y, 1.0);
	vec2 uv_aspect = vec2((UV.x - 0.5) * aspect, UV.y - 0.5);

	// Diagonal polar milky-way band with gentle 2-octave fractal nebula structure.
	vec2 neb_uv = uv_aspect * 2.6 + u_parallax_offset * 0.035;
	float neb_a = fbm2(neb_uv + vec2(1.4, -2.1));
	float neb_b = fbm2(neb_uv * 1.45 - vec2(3.7, 0.9) + vec2(neb_a * 0.45));
	float band_d = uv_aspect.y * 1.75 - uv_aspect.x * 0.48 + (neb_a - 0.5) * 0.22;
	float band = exp(-(band_d * band_d) * 3.8);
	float sec_d = uv_aspect.y * 1.3 + uv_aspect.x * 0.65 - 0.28;
	float secondary_cloud = exp(-(sec_d * sec_d) * 5.2) * neb_b;

	vec3 bg = mix(u_deep_space_color, u_space_blue_color, 0.28 + 0.46 * band * neb_a);
	vec3 indigo_dust = vec3(0.095, 0.135, 0.275);
	bg += indigo_dust * (0.34 * secondary_cloud * u_nebula_strength);
	bg += u_turquoise_tint * (0.048 * band * neb_b * smoothstep(0.32, 0.88, neb_a) * u_nebula_strength);
	bg += u_warm_tint * (0.014 * secondary_cloud * smoothstep(0.58, 0.95, neb_a) * u_nebula_strength);

	// Deep-space vignette keeping center bright and edges crisp.
	float vig = clamp(1.0 - dot(uv_aspect * 0.52, uv_aspect * 0.52) * 0.28, 0.72, 1.0);
	bg *= vig;

	vec3 stars = vec3(0.0);
	stars += star_layer(uv_aspect, 68.0, 0.035, 0.56, 0.70, 0.5, 0.0) * 0.36;
	stars += star_layer(uv_aspect, 42.0, 0.065, 0.74, 0.75, 1.0, 0.0) * 0.62;
	stars += star_layer(uv_aspect, 23.0, 0.115, 0.96, 0.83, 2.0, 1.0) * 0.92;
	stars += star_layer(uv_aspect, 11.5, 0.180, 1.26, 0.90, 3.0, 1.0) * 1.22;

	vec3 final_col = bg + stars * u_star_visibility;
	COLOR = vec4(final_col, 1.0);
}
