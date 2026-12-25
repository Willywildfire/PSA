class_name TimeWarp
extends RefCounted
## Central time manager. Accelerates or slows the simulation by running a different
## NUMBER of fixed steps (SimConfig.FIXED_PHYSICS_DT); the step size never changes.
## Real time (wall clock) and simulated time (PhysicsWorld.simulation_time_s) are separate.

signal level_changed(level: float)

const LEVELS: Array[float] = [0.0, 0.25, 0.5, 1.0, 2.0, 5.0, 10.0, 25.0, 50.0, 100.0]
const INDEX_REAL: int = 3
const MAX_ENGINE_ON: float = 5.0
const MAX_IN_ATMOSPHERE: float = 10.0
const MAX_IN_SPACE: float = 100.0
## Terrain proximity: below this clearance, or this many seconds from it, force x1.
const NEAR_TERRAIN_M: float = 200.0
const NEAR_TERRAIN_LOOKAHEAD_S: float = 15.0
const MAX_STEPS_PER_TICK: int = 100
## Physics CPU time allowed per rendered frame for the extra (warp) steps.
const DEFAULT_BUDGET_USEC: int = 8000
const MEASURE_WINDOW_USEC: int = 500000

var budget_usec: int = DEFAULT_BUDGET_USEC
var limit_reason: String = ""
var effective_multiplier: float = 1.0
var real_time_s: float = 0.0
var steps_last_tick: int = 0

var _world: PhysicsWorld
var _index: int = INDEX_REAL
var _resume_index: int = INDEX_REAL
var _accumulator: float = 0.0
var _frame_id: int = -1
var _frame_used_usec: int = 0
var _window_start_usec: int = 0
var _window_sim_s: float = 0.0


func _init(world: PhysicsWorld) -> void:
	_world = world
	world.body_impacted.connect(_on_body_impacted)


func get_level() -> float:
	return LEVELS[_index]


func is_paused() -> bool:
	return _index == 0


func faster() -> void:
	_set_index(_index + 1)


func slower() -> void:
	_set_index(_index - 1)


func toggle_pause() -> void:
	_set_index(_resume_index if is_paused() else 0)


func set_real_time() -> void:
	limit_reason = ""
	_set_index(INDEX_REAL)


func set_level(level: float) -> void:
	_set_index(LEVELS.find(level) if LEVELS.has(level) else INDEX_REAL)


## Called once per engine physics tick; `delta` is the engine's fixed real tick.
func tick(delta: float) -> void:
	real_time_s += delta
	steps_last_tick = 0
	_enforce_limits()
	if is_paused() or _world.paused:
		_accumulator = 0.0
		_measure(0.0)
		return

	var frame: int = Engine.get_process_frames()
	if frame != _frame_id:
		_frame_id = frame
		_frame_used_usec = 0
	var dt: float = SimConfig.FIXED_PHYSICS_DT
	_accumulator += get_level() * delta / dt
	var start: int = Time.get_ticks_usec()
	while _accumulator >= 1.0 - 1e-6 and steps_last_tick < MAX_STEPS_PER_TICK:
		# One step is always allowed (real time); warp steps must fit the frame budget.
		if steps_last_tick > 0 and _frame_used_usec + Time.get_ticks_usec() - start >= budget_usec:
			break
		_world.step(dt)
		steps_last_tick += 1
		_accumulator -= 1.0
		var before: float = get_level()
		_enforce_limits()  # Checked after every step, before the next one runs.
		if get_level() < before:
			_accumulator = 0.0
			break
	_frame_used_usec += Time.get_ticks_usec() - start
	# Never carry a backlog: whatever did not fit is dropped, only the fraction stays.
	if _accumulator >= 1.0 - 1e-6:
		_accumulator = 0.0
	_accumulator = maxf(_accumulator, 0.0)
	_measure(steps_last_tick * dt)


func _set_index(index: int) -> void:
	var target: int = clampi(index, 0, LEVELS.size() - 1)
	if target > _index:
		limit_reason = ""
	_apply_index(target)
	_enforce_limits()


func _apply_index(target: int) -> void:
	if target == _index:
		return
	if target == 0:
		_resume_index = _index
	_index = target
	_accumulator = 0.0
	_window_start_usec = 0
	effective_multiplier = get_level()
	_world.paused = _index == 0
	level_changed.emit(get_level())


## Safety caps lower the selected level and never raise it again on their own.
func _enforce_limits() -> void:
	var cap: float = MAX_IN_SPACE
	var reason: String = ""
	for body: SimBody in _world.sim_bodies:
		if not body.active:
			continue
		var planet: CelestialBodyData = GravitySystem.get_dominant_body(body.position_m, _world.celestial_bodies)
		if planet == null:
			continue
		if _is_near_terrain(body, planet):
			cap = 1.0
			reason = "TERRENY"
			break
		var burning: bool = body.thrust_accel_mag_mps2 > 0.0
		if body.propulsion_enabled:
			burning = body.throttle > 0.0 and body.fuel_mass_kg > 1e-6
		if burning and cap > MAX_ENGINE_ON:
			cap = MAX_ENGINE_ON
			reason = "MOTOR"
		var altitude: float = body.position_m.distance_to(planet.position_m) - planet.radius_m
		if altitude < planet.atmosphere_height_m and cap > MAX_IN_ATMOSPHERE:
			cap = MAX_IN_ATMOSPHERE
			reason = "ATMOSFERA"
	if limit_reason != "" and LEVELS[_index] < cap and _index >= INDEX_REAL:
		limit_reason = ""  # There is room to speed up again.
	var index: int = _index
	while index > 0 and LEVELS[index] > cap:
		index -= 1
	if index != _index:
		limit_reason = reason
		_apply_index(index)
	# A paused game must not resume above the current cap.
	while _resume_index > 1 and LEVELS[_resume_index] > cap:
		_resume_index -= 1


func _is_near_terrain(body: SimBody, planet: CelestialBodyData) -> bool:
	if body.is_grounded:
		return true
	var rel: Vec2D = body.position_m.sub(planet.position_m)
	var theta: float = planet.get_angle_from_position(body.position_m)
	var clearance: float = rel.length() - body.bottom_offset_m - planet.get_surface_radius_at_angle(theta)
	if clearance < NEAR_TERRAIN_M:
		return true
	# Closing on terrain (also sideways into a mountain): look ahead along the velocity.
	var speed: float = body.velocity_mps.length()
	if clearance > speed * NEAR_TERRAIN_LOOKAHEAD_S + 2000.0:
		return false
	for fraction: float in [0.2, 0.4, 0.6, 0.8, 1.0]:
		var ahead: Vec2D = body.position_m.add(body.velocity_mps.mul(NEAR_TERRAIN_LOOKAHEAD_S * fraction))
		var ground: float = planet.get_surface_radius_at_angle(planet.get_angle_from_position(ahead))
		if ahead.distance_to(planet.position_m) - body.bottom_offset_m - ground < 0.0:
			return true
	return false


func _on_body_impacted(_body: SimBody, _speed: float, _contact: Vec2D) -> void:
	if get_level() > 1.0:
		limit_reason = "IMPACTE"
		_apply_index(INDEX_REAL)


## Effective rate = simulated seconds per wall-clock second over a short window.
func _measure(sim_s: float) -> void:
	var now: int = Time.get_ticks_usec()
	if _window_start_usec == 0 or is_paused():
		_window_start_usec = now
		_window_sim_s = 0.0
		effective_multiplier = get_level()
		return
	_window_sim_s += sim_s
	var span: int = now - _window_start_usec
	if span < MEASURE_WINDOW_USEC:
		return
	var rate: float = _window_sim_s / (span / 1000000.0)
	# Hide timer jitter; show the real value when the device cannot keep up.
	effective_multiplier = get_level() if rate > get_level() * 0.92 else rate
	_window_start_usec = now
	_window_sim_s = 0.0
