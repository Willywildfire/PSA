shader_type canvas_item;

// Continuous Polar Atmosphere, Mie Solar Halo & Aurora Borealis shader for PSA v0.03.1.
// Synced with AtmosphereSystem: scale height H = 7,500 m, smoothstep fade 45-50 km,
// and exact zero atmospheric density above u_atmo_height_m (50,000 m).
// Uses a subtraction-free rationalized altitude identity:
//   h = (hc*(2R + hc) + 2*(R + hc)*d_par + |d|^2) / (length(d_perp, R + hc + d_par) + R)

uniform vec2 u_viewport_size = vec2(1920.0, 1080.0);
uniform float u_planet_radius_m = 300000.0;
uniform float u_atmo_height_m = 50000.0;
uniform float u_scale_height_m = 7500.0;
uniform float u_atmo_fade_start_m = 45000.0;
uniform float u_cam_altitude_m = 100.0;
uniform float u_meters_per_pixel = 0.0625;
uniform vec2 u_cam_up = vec2(0.0, -1.0);
uniform float u_time = 0.0;
uniform vec2 u_sun_dir = vec2(0.72, -0.69);
uniform float u_aurora_strength : hint_range(0.0, 1.5) = 1.0;

uniform vec3 u_horizon_color : source_color = vec3(0.835, 0.957, 1.000);   // Bright ice horizon
uniform vec3 u_low_sky_color : source_color = vec3(0.325, 0.725, 0.925);   // Clear polar blue
uniform vec3 u_mid_sky_color : source_color = vec3(0.118, 0.345, 0.620);   // Stratospheric cobalt
uniform vec3 u_high_sky_color : source_color = vec3(0.043, 0.098, 0.188);  // #0B1930 space blue
uniform vec3 u_halo_rim_color : source_color = vec3(0.329, 0.875, 0.788);  // #54DFC9 polar turquoise

void fragment() {
	vec2 pixel_offset = (UV - vec2(0.5)) * u_viewport_size;
	vec2 d = pixel_offset * u_meters_per_pixel;

	vec2 up_dir = normalize(u_cam_up);
	vec2 right_dir = vec2(-up_dir.y, up_dir.x);

	float d_par = dot(d, up_dir);
	float d_perp = dot(d, right_dir);

	float R = u_planet_radius_m;
	float hc = u_cam_altitude_m;
	float r_par = R + hc + d_par;
	float dist = length(vec2(d_perp, r_par));
	float num = hc * (2.0 * R + hc) + 2.0 * (R + hc) * d_par + dot(d, d);
	float h = num / max(dist + R, 1.0);

	float h_pos = max(h, 0.0);
	float norm_h = clamp(h_pos / max(u_atmo_height_m, 1.0), 0.0, 1.0);

	// Match AtmosphereSystem: exp(-h / H) with smooth fade from 45 km to 50 km.
	float exp_density = exp(-h_pos / max(u_scale_height_m, 1.0));
	float fade_start_norm = clamp(u_atmo_fade_start_m / max(u_atmo_height_m, 1.0), 0.0, 0.99);
	float edge_cutoff = 1.0 - smoothstep(fade_start_norm, 1.0, norm_h);
	float atmo_density = (h_pos >= u_atmo_height_m) ? 0.0 : (exp_density * edge_cutoff);

	float orbital_blend = smoothstep(15.0, 260.0, u_meters_per_pixel);

	float screen_zenith = clamp(1.0 - UV.y, 0.0, 1.0);
	float local_sky_grad = screen_zenith * (1.0 - orbital_blend) * exp(-max(hc, 0.0) / 11000.0);

	vec3 sky_col = mix(u_horizon_color, u_low_sky_color, smoothstep(0.0, 0.16, norm_h + local_sky_grad * 0.22));
	sky_col = mix(sky_col, u_mid_sky_color, smoothstep(0.12, 0.48, norm_h + local_sky_grad * 0.14));
	sky_col = mix(sky_col, u_high_sky_color, smoothstep(0.36, 0.88, norm_h));

	// v0.03.2: deeper zenith so the daytime sky is not washed out.
	float zenith = smoothstep(0.25, 1.0, screen_zenith) * (1.0 - orbital_blend) * edge_cutoff;
	sky_col = mix(sky_col, vec3(0.085, 0.30, 0.64), zenith * 0.78);

	// Subtle polar horizon & stratospheric twilight warmth.
	float warm_scatter = smoothstep(0.0, 0.08, norm_h) * (1.0 - smoothstep(0.08, 0.34, norm_h));
	sky_col += vec3(0.22, 0.16, 0.12) * warm_scatter * (1.0 - orbital_blend) * 0.35 * edge_cutoff;

	// Polar Mie forward-scattering solar glow in local sky.
	vec2 sun_dir = normalize(u_sun_dir);
	vec2 sun_uv = vec2(0.5 + sun_dir.x * 0.42, 0.42 + sun_dir.y * 0.38);
	float aspect = u_viewport_size.x / max(u_viewport_size.y, 1.0);
	vec2 sun_delta = vec2((UV.x - sun_uv.x) * aspect, UV.y - sun_uv.y);
	float sun_dist = length(sun_delta);
	float sun_fade = (1.0 - orbital_blend) * smoothstep(-1000.0, 200.0, h) * clamp((atmo_density > 0.0) ? pow(max(atmo_density, 0.00001), 0.35) : 0.0, 0.0, 1.0);
	float mie_wide = exp(-sun_dist * 3.1) * 0.22;
	float mie_core = exp(-sun_dist * 14.0) * 0.40;
	float sun_disc = smoothstep(0.036, 0.020, sun_dist) * 0.55;
	sky_col += mix(vec3(1.0, 0.88, 0.72), vec3(1.0, 0.98, 0.94), smoothstep(0.20, 0.0, sun_dist)) * (mie_wide + mie_core + sun_disc) * sun_fade;

	// v0.03.2: slow soft sun rays.
	float ray_ang = atan(sun_delta.y, sun_delta.x);
	float rays = pow(0.5 + 0.5 * sin(ray_ang * 11.0 + u_time * 0.07), 3.0) * (0.6 + 0.4 * sin(ray_ang * 5.0 - u_time * 0.05));
	sky_col += vec3(1.0, 0.93, 0.80) * rays * exp(-sun_dist * 2.4) * 0.13 * sun_fade;

	// v0.03.3: polar dusk sky with stars and aurora near the ground.
	float dusk = (1.0 - orbital_blend) * exp(-max(hc, 0.0) / 14000.0);
	float up = 1.0 - UV.y;
	vec3 dc = mix(vec3(1.0, 0.62, 0.42), vec3(0.78, 0.36, 0.58), smoothstep(0.20, 0.42, up));
	dc = mix(dc, vec3(0.22, 0.19, 0.50), smoothstep(0.40, 0.62, up));
	dc = mix(dc, vec3(0.025, 0.055, 0.17), smoothstep(0.60, 0.98, up));
	dc += vec3(1.0, 0.70, 0.40) * (exp(-sun_dist * 5.0) * 0.45 + smoothstep(0.038, 0.030, sun_dist) * 0.8);
	vec2 sp = UV * u_viewport_size / 26.0;
	vec2 id = floor(sp);
	float r = fract(sin(dot(id, vec2(12.9898, 78.233))) * 43758.5453);
	dc += vec3(step(0.93, r) * smoothstep(0.10, 0.0, length(fract(sp) - 0.5)) * smoothstep(0.55, 0.85, up) * (0.7 + 0.3 * sin(u_time * 2.0 + r * 90.0)));
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float base = 0.20 + 0.07 * k + 0.06 * sin(UV.x * (5.0 + k * 2.0) + u_time * 0.20 + k * 2.1) + 0.025 * sin(UV.x * 17.0 - u_time * 0.33);
		float dy = base - UV.y;
		float curtain = smoothstep(-0.012, 0.004, dy) * exp(-max(dy, 0.0) * 11.0);
		float streak = 0.55 + 0.45 * sin(UV.x * 140.0 + sin(UV.x * 31.0 + u_time * 0.5) * 3.0 + k * 4.0);
		float patchy = smoothstep(-0.3, 0.9, sin(UV.x * 4.0 + k * 2.6 - u_time * 0.08));
		dc += mix(vec3(0.15, 1.0, 0.62), vec3(0.55, 0.40, 1.0), clamp(dy * 7.0, 0.0, 1.0)) * curtain * streak * patchy * 0.55;
	}
	sky_col = mix(sky_col, dc, dusk);
	sky_col *= 1.0 - smoothstep(8000.0, 42000.0, hc) * 0.8 * (1.0 - orbital_blend);

	// Orbital limb glow & turquoise rim.
	float limb_glow = exp(-h_pos / 4200.0) * smoothstep(-3000.0, 0.0, h) * edge_cutoff;
	float halo_band = exp(-h_pos / 12000.0) * edge_cutoff;
	vec2 rel_vec = vec2(d_perp, r_par);
	vec2 rel_dir = rel_vec / max(length(rel_vec), 1.0);
	float day_side = smoothstep(-0.35, 0.65, dot(rel_dir, vec2(sun_dir.x, -sun_dir.y)));
	vec3 orbital_halo_col = mix(u_mid_sky_color * 0.72, u_halo_rim_color, 0.64 * halo_band * (0.45 + 0.55 * day_side));
	orbital_halo_col = mix(orbital_halo_col, u_horizon_color, (0.42 + 0.34 * day_side) * limb_glow);

	vec3 final_col = mix(sky_col, orbital_halo_col, orbital_blend * 0.82);

	// Polar Aurora Borealis ribbons (12 km - 52 km, stronger at high altitude / orbit).
	float aurora_band_lo = smoothstep(10500.0, 19500.0, h_pos);
	float aurora_band_hi = 1.0 - smoothstep(38000.0, 52000.0, h_pos);
	float aurora_env = aurora_band_lo * aurora_band_hi;
	float aurora_alpha = 0.0;
	if (aurora_env > 0.005 && u_aurora_strength > 0.005) {
		float polar_ang = atan(d_perp, max(r_par, 1.0));
		float ribbon_coord = polar_ang * 14.0 + d_perp * 0.000018;
		float wave1 = sin(ribbon_coord * 2.1 + u_time * 0.24) * 0.5 + 0.5;
		float wave2 = sin(ribbon_coord * 4.3 - u_time * 0.17 + 1.8) * 0.5 + 0.5;
		float wave_mix = wave1 * 0.62 + wave2 * 0.38;
		float curtain = (wave_mix > 0.0) ? pow(max(wave_mix, 0.00001), 2.4) : 0.0;
		float streak = 0.55 + 0.45 * sin(polar_ang * 65.0 + u_time * 0.6 + h_pos * 0.00015);
		float aurora_alt_boost = max(orbital_blend * 0.90, smoothstep(5000.0, 22000.0, max(hc, 0.0)) * 0.85);
		float aurora_intensity = aurora_env * curtain * streak * aurora_alt_boost * u_aurora_strength;
		vec3 aurora_col = mix(vec3(0.20, 0.92, 0.72), vec3(0.45, 0.52, 0.96), smoothstep(21000.0, 44000.0, h_pos));
		aurora_col = mix(aurora_col, vec3(0.55, 1.0, 0.86), wave2 * 0.35);
		final_col += aurora_col * aurora_intensity * 0.68;
		aurora_alpha = aurora_intensity * 0.44;
	}

	float surface_opacity = clamp(((atmo_density > 0.0) ? pow(max(atmo_density, 0.00001), 0.48) : 0.0) * 1.22, 0.0, 1.0);
	float halo_opacity = clamp(((atmo_density > 0.0) ? pow(max(atmo_density, 0.00001), 0.62) : 0.0) * 0.92 * (0.45 + 0.55 * day_side) + limb_glow * 0.26, 0.0, 0.96);
	float alpha = mix(surface_opacity, halo_opacity, orbital_blend);

	float twilight = smoothstep(1.0, 0.35, norm_h) * smoothstep(0.0, 0.28, norm_h) * 0.20 * (1.0 - orbital_blend) * edge_cutoff;
	alpha = clamp(alpha + twilight + aurora_alpha, 0.0, 1.0);

	if (h < 0.0) {
		alpha = mix(1.0, 0.0, smoothstep(-2500.0, -25000.0, h) * orbital_blend);
	}

	COLOR = vec4(final_col, alpha);
}
