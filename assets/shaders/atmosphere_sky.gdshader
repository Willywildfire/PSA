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

#include "res://assets/shaders/noise_common.gdshaderinc"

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

	float screen_zenith = clamp(0.5 + dot(UV - vec2(0.5), up_dir), 0.0, 1.0);
	float local_sky_grad = screen_zenith * (1.0 - orbital_blend) * exp(-max(hc, 0.0) / 11000.0);

	vec3 sky_col = mix(u_horizon_color, u_low_sky_color, smoothstep(0.0, 0.16, norm_h + local_sky_grad * 0.22));
	sky_col = mix(sky_col, u_mid_sky_color, smoothstep(0.12, 0.48, norm_h + local_sky_grad * 0.14));
	sky_col = mix(sky_col, u_high_sky_color, smoothstep(0.36, 0.88, norm_h));

	// v0.03.2: deeper zenith so the daytime sky is not washed out.
	float zenith = smoothstep(0.25, 1.0, screen_zenith) * (1.0 - orbital_blend) * edge_cutoff * exp(-max(hc, 0.0) / 12000.0);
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
	float sun_fade = (1.0 - orbital_blend) * smoothstep(-10.0, 5.0, h) * clamp((atmo_density > 0.0) ? pow(max(atmo_density, 0.00001), 0.35) : 0.0, 0.0, 1.0);
	float mie_wide = exp(-sun_dist * 3.1) * 0.22;
	float mie_core = exp(-sun_dist * 14.0) * 0.40;
	float sun_disc = (1.0 - smoothstep(0.018, 0.022, sun_dist)) * 0.88;
	sky_col += mix(vec3(1.0, 0.88, 0.72), vec3(1.0, 0.98, 0.94), (1.0 - smoothstep(0.0, 0.20, sun_dist))) * (mie_wide + mie_core + sun_disc) * sun_fade;

	// Soft, irregular sun rays: non-periodic noise around the sun direction.
	vec2 ray_dir = sun_delta / max(sun_dist, 0.001);
	float rays = smoothstep(0.42, 0.95, vnoise(ray_dir * 4.0 + vec2(u_time * 0.025, 11.0))) * (0.55 + 0.45 * vnoise(ray_dir * 9.0 - vec2(u_time * 0.02, 3.0)));
	sky_col += vec3(1.0, 0.93, 0.80) * rays * exp(-sun_dist * 2.8) * smoothstep(0.02, 0.18, sun_dist) * 0.10 * sun_fade;

	// Clear arctic air: muted golden light only close to the horizon.
	float warm_horizon = (1.0 - smoothstep(0.0, 0.35, screen_zenith)) * exp(-max(hc, 0.0) / 6500.0) * (1.0 - orbital_blend);
	sky_col = mix(sky_col, vec3(0.88, 0.93, 0.94), warm_horizon * 0.45);
	sky_col *= 1.0 - smoothstep(8000.0, 42000.0, hc) * 0.8 * (1.0 - orbital_blend);

	// Orbital limb glow & turquoise rim.
	float limb_glow = exp(-h_pos / 4200.0) * smoothstep(-3000.0, 0.0, h) * edge_cutoff;
	float halo_band = exp(-h_pos / 12000.0) * edge_cutoff;
	vec2 rel_vec = vec2(d_perp, r_par);
	vec2 rel_dir = rel_vec / max(length(rel_vec), 1.0);
	float day_side = smoothstep(-0.35, 0.65, dot(right_dir * rel_dir.x + up_dir * rel_dir.y, sun_dir));
	vec3 orbital_halo_col = mix(u_mid_sky_color * 0.72, u_halo_rim_color, 0.64 * halo_band * (0.45 + 0.55 * day_side));
	orbital_halo_col = mix(orbital_halo_col, u_horizon_color, (0.42 + 0.34 * day_side) * limb_glow);

	vec3 final_col = mix(sky_col, orbital_halo_col, orbital_blend * 0.82);

	// Polar aurora: irregular curtains with a ragged lower hem and soft upward fade.
	float aurora_env = smoothstep(9000.0, 15000.0, h_pos) * (1.0 - smoothstep(40000.0, 56000.0, h_pos));
	float aurora_alpha = 0.0;
	if (aurora_env > 0.005 && u_aurora_strength > 0.005) {
		float arc = atan(d_perp, max(r_par, 1.0)) * R;
		float drift = u_time * 0.018;
		float warp = (vnoise(vec2(arc / 23000.0 + drift, h_pos / 26000.0)) - 0.5) * 17000.0;
		float x = arc + warp;
		float hem = 15000.0 + vnoise(vec2(x / 31000.0 - drift, 5.0)) * 13000.0 + (vnoise(vec2(x / 8000.0, 9.0 + drift)) - 0.5) * 5000.0;
		float above = h_pos - hem;
		float fall = 5000.0 + 13000.0 * vnoise(vec2(x / 12000.0 + drift, 2.0));
		float profile = smoothstep(-3500.0, 800.0, above) * exp(-max(above, 0.0) / fall);
		float patches = 0.25 + 0.75 * smoothstep(0.30, 0.75, vnoise(vec2(x / 37000.0 + drift * 0.6, 13.0)));
		float ray_keep = 1.0 - smoothstep(500.0, 1600.0, u_meters_per_pixel);
		float fine = vnoise(vec2(x / 2600.0 + drift * 4.0, h_pos / 60000.0)) * 0.65 + vnoise(vec2(x / 900.0 - drift * 7.0, h_pos / 30000.0)) * 0.35;
		float streak = mix(0.8, 0.35 + 1.3 * fine * fine, ray_keep);
		float aurora_alt_boost = max(orbital_blend * 0.90, smoothstep(5000.0, 22000.0, max(hc, 0.0)) * 0.85);
		float intensity = aurora_env * profile * patches * streak * aurora_alt_boost * u_aurora_strength;
		vec3 aurora_col = mix(vec3(0.22, 0.95, 0.66), vec3(0.20, 0.72, 0.86), smoothstep(1000.0, 9000.0, above));
		aurora_col = mix(aurora_col, vec3(0.52, 0.40, 0.90), smoothstep(7000.0, 19000.0, above));
		final_col += aurora_col * intensity * 1.25;
		aurora_alpha = clamp(intensity * 0.8, 0.0, 1.0);
	}

	float surface_opacity = clamp(((atmo_density > 0.0) ? pow(max(atmo_density, 0.00001), 0.48) : 0.0) * 1.22, 0.0, 1.0);
	float halo_opacity = clamp(((atmo_density > 0.0) ? pow(max(atmo_density, 0.00001), 0.62) : 0.0) * 0.92 * (0.45 + 0.55 * day_side) + limb_glow * 0.26, 0.0, 0.96);
	float alpha = mix(surface_opacity, halo_opacity, orbital_blend);

	float twilight = (1.0 - smoothstep(0.35, 1.0, norm_h)) * smoothstep(0.0, 0.28, norm_h) * 0.20 * (1.0 - orbital_blend) * edge_cutoff;
	alpha = clamp(alpha + twilight + aurora_alpha, 0.0, 1.0);

	if (h < 0.0) {
		alpha = mix(1.0, 0.0, smoothstep(-2500.0, -25000.0, h) * orbital_blend);
	}

	COLOR = vec4(final_col, alpha);
}
