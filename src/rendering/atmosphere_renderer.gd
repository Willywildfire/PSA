class_name AtmosphereRenderer
extends Node
## Drives the GPU starfield and continuous polar atmosphere shaders using
## exact 64-bit camera altitude and radial orientation from FloatingOrigin.
## Synced with AtmosphereSystem (v0.03.1): H = 7,500 m, smooth fade 45-50 km,
## clean daytime star fade-out at high density, solar halo & polar aurora.

const DEFAULT_SUN_DIR: Vector2 = Vector2(0.72, -0.69)

var starfield_rect: ColorRect = null
var atmosphere_rect: ColorRect = null
var planet: CelestialBodyData = null
var origin: FloatingOrigin = null

var _star_mat: ShaderMaterial = null
var _atmo_mat: ShaderMaterial = null
var _elapsed_time: float = 0.0


func setup(
	p_star_rect: ColorRect,
	p_atmo_rect: ColorRect,
	p_planet: CelestialBodyData,
	p_origin: FloatingOrigin
) -> void:
	starfield_rect = p_star_rect
	atmosphere_rect = p_atmo_rect
	planet = p_planet
	origin = p_origin

	if starfield_rect != null and starfield_rect.material is ShaderMaterial:
		_star_mat = starfield_rect.material as ShaderMaterial
	if atmosphere_rect != null and atmosphere_rect.material is ShaderMaterial:
		_atmo_mat = atmosphere_rect.material as ShaderMaterial


func update_visuals(delta: float) -> void:
	if planet == null or origin == null:
		return
	_elapsed_time += delta

	var cam_rel: Vec2D = origin.camera_pos_m.sub(planet.position_m)
	var r_cam: float = cam_rel.length()
	var cam_alt_m: float = r_cam - planet.radius_m
	var cam_up: Vector2 = Vector2(0.0, -1.0)
	if r_cam > 1.0:
		cam_up = Vector2(cam_rel.x / r_cam, cam_rel.y / r_cam)

	var mpp: float = origin.get_meters_per_pixel()
	var atmo_ratio: float = AtmosphereSystem.get_density_ratio(cam_alt_m, planet)
	var sun_dir: Vector2 = DEFAULT_SUN_DIR.normalized()

	if _star_mat != null:
		var px_x: float = fposmod(origin.camera_pos_m.x * 0.0000035, 100.0)
		var px_y: float = fposmod(origin.camera_pos_m.y * 0.0000035, 100.0)
		# Drop stars cleanly to 0.0 in dense lower atmosphere (atmo_ratio > 0.72),
		# fading in smoothly as altitude rises or when viewing from orbit.
		var alt_star_vis: float = smoothstep(18000.0, 47000.0, cam_alt_m) * clampf(1.0 - pow(clampf(atmo_ratio / 0.72, 0.0, 1.0), 0.65), 0.0, 1.0)
		var zoom_star_vis: float = clampf((mpp - 12.0) / 80.0, 0.0, 1.0)
		var star_vis: float = clampf(maxf(alt_star_vis, zoom_star_vis), 0.0, 1.0)

		_star_mat.set_shader_parameter("u_viewport_size", origin.viewport_size)
		_star_mat.set_shader_parameter("u_parallax_offset", Vector2(px_x, px_y))
		_star_mat.set_shader_parameter("u_star_visibility", star_vis)
		_star_mat.set_shader_parameter("u_time", _elapsed_time)
		_star_mat.set_shader_parameter("u_quality", SimConfig.quality)
		_star_mat.set_shader_parameter("u_nebula_strength", [0.26, 0.46, 0.62][SimConfig.quality])

	# Snowfall only near the ground, seen up close.
	var post := get_node_or_null("../PostLayer/PostRect") as ColorRect
	if post != null:
		var near: float = clampf(1.0 - cam_alt_m / 6000.0, 0.0, 1.0) * clampf(1.0 - mpp / 8.0, 0.0, 1.0)
		(post.material as ShaderMaterial).set_shader_parameter("u_snow", near * 0.8)

	if _atmo_mat != null:
		var alt_aurora: float = clampf((cam_alt_m - 3000.0) / 14000.0, 0.0, 1.0)
		var zoom_aurora: float = clampf((mpp - 25.0) / 180.0, 0.0, 1.0)
		var aurora_strength: float = lerpf(0.0, [0.15, 0.34, 0.48][SimConfig.quality], maxf(alt_aurora, zoom_aurora))

		_atmo_mat.set_shader_parameter("u_viewport_size", origin.viewport_size)
		_atmo_mat.set_shader_parameter("u_planet_radius_m", planet.radius_m)
		_atmo_mat.set_shader_parameter("u_atmo_height_m", planet.atmosphere_height_m)
		_atmo_mat.set_shader_parameter("u_scale_height_m", SimConfig.ATMOSPHERE_SCALE_HEIGHT_M)
		_atmo_mat.set_shader_parameter("u_atmo_fade_start_m", SimConfig.ATMOSPHERE_FADE_START_M)
		_atmo_mat.set_shader_parameter("u_cam_altitude_m", cam_alt_m)
		_atmo_mat.set_shader_parameter("u_meters_per_pixel", mpp)
		_atmo_mat.set_shader_parameter("u_cam_up", cam_up)
		_atmo_mat.set_shader_parameter("u_time", _elapsed_time)
		_atmo_mat.set_shader_parameter("u_sun_dir", sun_dir)
		_atmo_mat.set_shader_parameter("u_aurora_strength", aurora_strength)
