shader_type canvas_item;

// One continuous mesh for land and sea.
// UV = (arc metres, altitude metres above sea level).
// Vertex COLOR = (surface elevation m, signed coast distance m (+ sea), slope, unused).
#include "res://assets/shaders/noise_common.gdshaderinc"

uniform float u_opacity = 1.0;
uniform float u_mpp = 1.0;
uniform float u_time = 0.0;
uniform int u_quality = 2;

varying vec3 v_data;

void vertex() {
	v_data = COLOR.rgb;
}

// Octave of noise that fades to its mean before it gets smaller than a pixel (no zoom popping).
float tex(vec2 p, float size) {
	float w = 1.0 - smoothstep(0.25, 0.75, u_mpp / size);
	return w > 0.0 ? mix(0.5, vnoise(p / size), w) : 0.5;
}

vec3 rock(vec2 w) {
	float warp = tex(w, 90.0) * 60.0 + tex(w + 31.0, 23.0) * 14.0;
	float strata = tex(vec2(w.x * 0.12, w.y + warp + w.x * 0.08), 11.0);
	float mass = tex(w + vec2(warp), 140.0) * 0.6 + tex(w, 37.0) * 0.4;
	vec3 col = mix(vec3(0.150, 0.245, 0.370), vec3(0.340, 0.465, 0.585), mass);
	col *= 0.86 + 0.28 * strata;
	// Fractured faces and grain.
	float crack = abs(tex(vec2(w.x + warp * 0.4, w.y * 0.55), 7.0) - 0.5);
	col *= 1.0 - (1.0 - smoothstep(0.0, 0.22, crack)) * 0.09;
	col += (tex(w, 1.4) - 0.5) * 0.07;
	return col;
}

const vec3 ABYSS = vec3(0.016, 0.066, 0.145);

// Water colour by depth, shared by the sea and the submerged ground so they meet seamlessly.
vec3 water_body(float d) {
	float t = 1.0 - exp(-d / (52.0 * max(1.0, u_mpp * 2.2)));
	vec3 c = mix(vec3(0.120, 0.470, 0.640), vec3(0.050, 0.250, 0.430), smoothstep(0.0, 0.55, t));
	return mix(c, ABYSS, smoothstep(0.45, 1.0, t));
}

vec3 sea_bed(vec2 w) {
	float d = max(-w.y, 0.0);
	float deep = 1.0 - exp(-d / max(420.0, u_mpp * 240.0));
	return mix(mix(rock(w), water_body(d), 0.52), ABYSS, deep * 0.75);
}

void fragment() {
	float x = UV.x;
	float alt = UV.y;
	float surf = v_data.x;
	float coast = v_data.y;
	float slope = v_data.z;
	vec2 w = vec2(x, alt);
	vec3 col;
	float a = 1.0;

	if (coast > 0.0) {
		// ---- Sea ----
		float amp = min(coast * 0.08, 1.0);
		float wave = (sin(x * 0.29 - u_time * 1.5) * 0.28 + sin(x * 0.097 + u_time * 0.9 + 2.0) * 0.34
				+ (vnoise(vec2(x * 0.22 - u_time * 0.6, u_time * 0.35)) - 0.5) * 0.55) * amp
				* (1.0 - smoothstep(0.7, 2.5, u_mpp));
		float d = wave - alt;
		a = clamp(d / max(u_mpp, 0.02) + 0.5, 0.0, 1.0);
		d = max(d, 0.0);
		float scale = max(1.0, u_mpp * 2.2);
		float t = 1.0 - exp(-d / (52.0 * scale));
		col = water_body(d);
		// Soft large-scale mottling keeps the gradient from looking flat.
		float swirl = vnoise(vec2(x, d * 2.4) / (55.0 * scale) + vec2(u_time * 0.035, 0.0));
		col *= 0.90 + 0.20 * swirl;
		// Slanted light shafts near the surface.
		if (u_quality > 0) {
			float shaft = vnoise(vec2((x + d * 0.55) / (9.0 * scale) + u_time * 0.12, u_time * 0.07));
			col += vec3(0.10, 0.30, 0.34) * smoothstep(0.55, 0.95, shaft) * exp(-d / (26.0 * scale));
		}
		// Broken horizontal reflections: short ripples, never full-width lines.
		float rs = max(1.0, u_mpp * 3.0);
		float ripple = vnoise(vec2((x + sin(d * 0.7 / rs + u_time) * 2.0 * rs) / (7.0 * rs) - u_time * 0.25, d / (1.1 * rs)));
		float ripple2 = vnoise(vec2(x / (19.0 * rs) + u_time * 0.11, d / (3.1 * rs) + 7.0));
		float glint = smoothstep(0.62, 0.92, ripple) * smoothstep(0.35, 0.75, ripple2);
		col += vec3(0.42, 0.72, 0.78) * glint * exp(-d / (13.0 * rs)) * 0.75;
		// Sun path on the water.
		float sun_path = exp(-pow((SCREEN_UV.x - 0.79) * 6.0, 2.0));
		col += vec3(0.95, 0.90, 0.78) * sun_path * smoothstep(0.45, 0.85, ripple) * exp(-d / (30.0 * rs)) * 0.38;

		// Underwater shelf continuing the coast rock down into the deep.
		float bed = coast * 0.45 + 900.0 * coast / (coast + 900.0);
		bed *= 0.75 + 0.5 * tex(vec2(x, 3.0), 70.0);
		bed += (tex(w, 9.0) - 0.5) * 7.0 * min(coast / 12.0, 1.0);
		float soft = max(u_mpp * 3.0, 2.0 + d * 0.12);
		float under = smoothstep(bed - soft, bed + soft, d);
		if (under > 0.0) {
			col = mix(col, sea_bed(w), under);
		}
		// Surface film and foam against the shore.
		float film = 1.0 - smoothstep(0.0, max(0.35, u_mpp * 1.6), d);
		col = mix(col, vec3(0.66, 0.90, 0.96), film * 0.8);
		float foam = (1.0 - smoothstep(2.0, 16.0 + 4.0 * sin(u_time * 1.3), coast))
				* (1.0 - smoothstep(0.3, max(1.8, u_mpp * 2.5), d)) * smoothstep(0.3, 0.7, tex(w * vec2(1.0, 3.0) + vec2(u_time, 0.0), 2.2));
		col = mix(col, vec3(0.93, 0.98, 1.0), foam);
	} else {
		// ---- Land ----
		float depth = max(surf - alt, 0.0);
		float steep = smoothstep(0.45, 1.6, abs(slope));
		float n1 = tex(vec2(x, 0.0), 41.0);
		float n2 = tex(vec2(x, 7.0), 9.0);
		float low = 1.0 - exp(-max(-alt, 0.0) / max(420.0, u_mpp * 240.0));
		col = mix(rock(w), ABYSS, low * 0.75);
		// Below sea level the coast blends into exactly the same colour as the sea bed.
		float shore = 1.0 - smoothstep(0.0, 130.0 + u_mpp * 110.0, -coast);
		col = mix(col, sea_bed(w), shore * (1.0 - smoothstep(-6.0, 1.0, alt)));

		// Glacial ice with an irregular, soft base.
		float ice_t = max(13.0, u_mpp * 30.0) * (0.45 + 0.8 * n1 + 0.3 * n2) * (1.0 - 0.55 * steep);
		float ice_edge = depth + (tex(w, 6.0) - 0.5) * ice_t * 0.45;
		float vein = tex(vec2(x * 0.35 + tex(w, 17.0) * 14.0, alt * 1.6), 4.0);
		vec3 ice = mix(vec3(0.66, 0.85, 0.95), vec3(0.20, 0.42, 0.63), smoothstep(0.05, 0.95, depth / max(ice_t, 0.1)));
		ice += (vein - 0.5) * 0.16 + (tex(w, 0.8) - 0.5) * 0.05;
		col = mix(col, ice, 1.0 - smoothstep(ice_t * 0.65, ice_t * 1.15, ice_edge));

		// Snow cover: thinner and patchy on steep slopes so rock shows through.
		float snow_t = max(2.6, u_mpp * 8.0) * (0.55 + 0.9 * n2) * (1.0 - 0.75 * steep);
		float snow_edge = depth + (tex(w, 2.3) - 0.5) * snow_t * 0.7;
		float light = clamp(0.5 + slope * 0.55, 0.0, 1.0);
		vec3 snow = mix(vec3(0.66, 0.76, 0.91), vec3(0.96, 0.98, 1.0), light);
		snow *= 0.94 + 0.09 * tex(vec2(x + alt * 2.0, alt), 3.4);
		snow += step(0.93, tex(w, 0.35)) * 0.10;
		col = mix(col, snow, 1.0 - smoothstep(snow_t * 0.7, snow_t * 1.2 + u_mpp, snow_edge));

		// Sea cliff: fluted ice face where the land meets the water.
		float face_w = max(9.0, u_mpp * 4.0) * (1.0 + tex(vec2(alt, 1.0), 8.0));
		float face = (1.0 - smoothstep(face_w * 0.4, face_w, -coast)) * step(-1.0, alt) * smoothstep(0.0, 3.0, depth);
		if (face > 0.0) {
			float flute = tex(vec2((x + tex(w, 13.0) * 5.0) * 3.0, alt * 0.35), 4.5);
			vec3 cliff = mix(vec3(0.30, 0.55, 0.74), vec3(0.80, 0.93, 0.98), flute);
			cliff *= 0.9 + 0.2 * tex(vec2(x, alt * 3.0), 5.0);
			col = mix(col, cliff, face);
		}
		// Wet dark tide line.
		col *= 1.0 - (1.0 - smoothstep(0.0, 2.0 + u_mpp, abs(alt))) * step(-14.0, coast) * 0.25;
	}
	// Deep down, land and sea always converge (no vertical edges at any zoom).
	col = mix(col, ABYSS, smoothstep(0.0, max(650.0, u_mpp * 260.0), -alt));
	COLOR = vec4(col, a * u_opacity);
}
