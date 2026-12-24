shader_type canvas_item;

// v0.03.1 screen post-process: soft bloom, colour grade, vignette and polar snowfall.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float u_snow : hint_range(0.0, 1.0) = 1.0;
uniform float u_bloom : hint_range(0.0, 1.0) = 0.35;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float flakes(vec2 uv, float scale, float speed, float size) {
	vec2 p = uv * scale + vec2(TIME * speed * 0.35, -TIME * speed);
	p.x += sin(p.y * 1.3 + TIME * 0.6) * 0.18;
	vec2 cell = floor(p);
	float rnd = hash21(cell);
	vec2 jitter = vec2(hash21(cell + 3.1), hash21(cell + 7.7)) * 0.6 + 0.2;
	return (1.0 - smoothstep(0.0, size, length(fract(p) - jitter))) * step(0.55, rnd);
}

void fragment() {
	vec3 col = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;

	// Bloom: only the bright, saturated or warm light sources glow (not flat white snow).
	vec3 glow = vec3(0.0);
	for (int i = 2; i <= 5; i++) {
		vec3 s = textureLod(screen_tex, SCREEN_UV, float(i)).rgb;
		float sat = max(s.r, max(s.g, s.b)) - min(s.r, min(s.g, s.b));
		glow += s * smoothstep(0.25, 0.8, sat) * 0.25;
	}
	col += glow * u_bloom;

	// Gentle contrast and saturation.
	col = mix(col, col * col * (3.0 - 2.0 * col), 0.22);
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, 1.10);

	vec2 c = SCREEN_UV - 0.5;
	col *= 1.0 - smoothstep(0.22, 0.75, dot(c, c) * 1.6) * 0.30;

	if (u_snow > 0.01) {
		vec2 uv = vec2(SCREEN_UV.x * SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, SCREEN_UV.y);
		float snow = flakes(uv, 9.0, 0.9, 0.055) * 0.8 + flakes(uv + 5.3, 17.0, 0.8, 0.07) * 0.5;
		col = mix(col, vec3(1.0), clamp(snow, 0.0, 1.0) * u_snow);
	}

	// Dithering avoids banding in the sky gradients.
	col += (hash21(FRAGCOORD.xy) - 0.5) / 255.0;
	COLOR = vec4(col, 1.0);
}
