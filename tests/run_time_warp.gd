extends SceneTree
## Time warp tests.
## godot --headless --path . --script res://tests/run_time_warp.gd

const DT: float = SimConfig.FIXED_PHYSICS_DT
const END_STEP: int = 3600

var _ok: int = 0
var _fail: int = 0
var _m: MainWorld
var _w: PhysicsWorld
var _t: TimeWarp
var _r: PenguinRocket
var _step: int = 0
var _on_step: Callable


func _initialize() -> void:
	call_deferred("_run")


func _check(cond: bool, label: String) -> void:
	if cond:
		_ok += 1
		print("[OK] ", label)
	else:
		_fail += 1
		printerr("[ERROR] ", label)


func _new_world() -> void:
	if _m != null:
		_m.free()
	_m = load("res://scenes/main.tscn").instantiate()
	root.add_child(_m)
	_m.set_process(false)
	_w = _m.physics_world
	_w.set_physics_process(false)
	_t = _w.time_warp
	_t.budget_usec = 1000000000  # Tests are not frame bound.
	_r = _m.penguin_rocket
	_step = 0
	_on_step = Callable()
	_w.simulation_stepped.connect(func(_s: float) -> void:
		_step += 1
		if _on_step.is_valid():
			_on_step.call())


func _launch_free(alt_m: float, velocity: Vec2D) -> void:
	var b: SimBody = _r.sim_body
	b.position_m = Vec2D.from_polar_north(SimConfig.PLANET_RADIUS_M + alt_m, 0.0)
	b.velocity_mps = velocity
	b.is_grounded = false
	b.grounded_body = null
	_r.flight_state = PenguinRocket.FlightState.FLIGHT
	_r.set("_has_lifted_off", true)


func _state() -> Dictionary:
	var b: SimBody = _r.sim_body
	var traj: Dictionary = TrajectoryPredictor.predict(b, _m.planet, true)
	return {
		"pos": b.position_m.duplicate_vec(), "vel": b.velocity_mps.duplicate_vec(),
		"fuel": b.fuel_mass_kg, "rot": b.rotation_rad, "time": _r.flight_time_s,
		"alt": _r.get_altitude_m(), "ap": float(traj.get("apoapsis_alt_m", 0.0)),
	}


## Same flight at a requested rate. per_tick = controls arrive between frames, like a player.
func _flight(rate: float, per_tick: bool, at_steps: Array = []) -> Dictionary:
	_new_world()
	var b: SimBody = _r.sim_body
	var plan: Array = [
		[601, func() -> void: _r.set_throttle(0.8)],
		[903, func() -> void: _r.set_torque_input(0.3)],
		[962, func() -> void: _r.set_torque_input(0.0)],
		[1203, func() -> void: _r.set_sas_enabled(false)],
		[1262, func() -> void: _r.set_sas_enabled(true)],
		[1801, func() -> void: _r.cut_engine()],
	]
	for i: int in range(at_steps.size()):
		plan[i][0] = at_steps[i]
	var applied: Array = []
	var next: Array = [0]
	var apply := func() -> void:
		while next[0] < plan.size() and _step >= int(plan[next[0]][0]):
			(plan[next[0]][1] as Callable).call()
			applied.append(_step)
			next[0] += 1
	var out: Dictionary = {}
	var used: Dictionary = {}
	_on_step = func() -> void:
		used[_t.get_level()] = int(used.get(_t.get_level(), 0)) + 1
		if not per_tick:
			apply.call()
		if _step == END_STEP:
			out.merge(_state())
	_r.start_countdown()
	var ticks: int = 0
	while _step < END_STEP and ticks < 20000:
		if per_tick:
			apply.call()
		_t.set_level(rate)  # Player keeps asking for this rate; safety may refuse.
		_t.tick(DT)
		ticks += 1
	out["ticks"] = ticks
	out["used"] = used
	out["applied"] = applied
	out["burned"] = SimConfig.ROCKET_FUEL_MASS_KG - b.fuel_mass_kg
	return out


func _compare(a: Dictionary, b: Dictionary, label: String, max_pos: float, max_vel: float, max_fuel: float) -> void:
	var dp: float = (a["pos"] as Vec2D).distance_to(b["pos"])
	var dv: float = (a["vel"] as Vec2D).distance_to(b["vel"])
	var df: float = absf(float(a["fuel"]) - float(b["fuel"]))
	print("  %s: Δpos=%.6f m Δvel=%.6f m/s Δfuel=%.6f kg Δrot=%.6f rad Δt=%.6f s Δap=%.3f m ticks=%d passos/nivell=%s" % [
		label, dp, dv, df, absf(float(a["rot"]) - float(b["rot"])), absf(float(a["time"]) - float(b["time"])),
		absf(float(a["ap"]) - float(b["ap"])), int(b["ticks"]), str(b["used"])])
	_check(dp <= max_pos and dv <= max_vel and df <= max_fuel, label + " equivalent a x1")


func _run() -> void:
	print("--- Mateix vol a x1 / x2 / x5 ---")
	for per_tick: bool in [false, true]:
		var base: Dictionary = _flight(1.0, per_tick)
		print("  referència x1: alt=%.1f m v=%.1f m/s cremat=%.1f kg ap=%.0f m" % [base["alt"], (base["vel"] as Vec2D).length(), base["burned"], base["ap"]])
		for rate: float in [2.0, 5.0]:
			var other: Dictionary = _flight(rate, per_tick)
			if per_tick:
				# Input arrives between frames, so it lands up to (rate - 1) steps later.
				_compare(base, other, "x%d controls per fotograma" % int(rate), 50.0, 1.0, 5.0)
				var replay: Dictionary = _flight(1.0, false, other["applied"])
				_compare(replay, other, "x%d contra x1 amb els mateixos instants %s" % [int(rate), str(other["applied"])], 1e-6, 1e-6, 1e-6)
			else:
				_compare(base, other, "x%d controls al mateix instant" % int(rate), 1e-6, 1e-6, 1e-6)
			_check(int((other["used"] as Dictionary).get(rate, 0)) > 1000, "x%d s'ha aplicat de veritat" % int(rate))

	print("--- Límits, col·lisions i impacte ---")
	_new_world()
	_t.set_level(100.0)
	_check(_t.get_level() == 1.0, "A la plataforma (terreny): x1")
	_launch_free(80000.0, Vec2D.zero())
	_t.set_level(100.0)
	_check(_t.get_level() == 100.0, "Fora de l'atmosfera: x100")
	_r.set_throttle(1.0)
	_t.tick(DT)
	_check(_t.get_level() == 5.0 and _t.steps_last_tick == 5, "Motor encès: màxim x5 abans del primer pas")
	_r.set_throttle(0.0)
	_launch_free(20000.0, Vec2D.zero())
	_t.set_level(100.0)
	_check(_t.get_level() == 10.0, "Dins l'atmosfera: màxim x10")

	for case: Array in [[80000.0, -300.0, true], [70000.0, -3000.0, false], [500.0, -2500.0, false]]:
		_new_world()
		_r.set_aero_enabled(case[2])
		_launch_free(case[0], Vec2D.new(0.0, -float(case[1])))
		var min_clear: Array = [INF]
		var levels: Dictionary = {}
		_on_step = func() -> void:
			var th: float = _m.planet.get_angle_from_position(_r.sim_body.position_m)
			var c: float = _r.sim_body.position_m.length() - _r.sim_body.bottom_offset_m - _m.planet.get_surface_radius_at_angle(th)
			min_clear[0] = minf(min_clear[0], c)
			levels[_t.get_level()] = true
		var i: int = 0
		while i < 40000 and not _r.sim_body.is_grounded:
			if i == 0:
				_t.set_level(100.0)
			_t.tick(DT)
			i += 1
		_check(_r.sim_body.is_grounded and min_clear[0] > -0.01, "Caiguda %d m a %d m/s: no travessa (marge mínim %.4f m)" % [case[0], -case[1], min_clear[0]])
		_check(_t.get_level() == 1.0, "  acaba a x1 (nivells usats %s)" % str(levels.keys()))

	_new_world()
	_launch_free(80000.0, Vec2D.zero())
	_t.set_level(100.0)
	_w.body_impacted.emit(_r.sim_body, 5.0, _r.sim_body.position_m)
	_check(_t.get_level() == 1.0, "Impacte: torna a x1")
	_launch_free(80000.0, Vec2D.zero())
	_r.flight_state = PenguinRocket.FlightState.FLIGHT
	_t.set_level(100.0)
	_m.call("_on_reset_requested")
	_check(_t.get_level() == 1.0 and not _w.paused, "Reiniciar: torna a x1")

	print("--- Òrbita, pausa, ritmes i retard ---")
	var finals: Array = []
	for rate: float in [1.0, 100.0]:
		_new_world()
		var radius: float = SimConfig.PLANET_RADIUS_M + 100000.0
		_launch_free(100000.0, Vec2D.new(sqrt(_m.planet.mu / radius), 0.0))
		var rec: Dictionary = {}
		_on_step = func() -> void:
			if _step == 60000:
				rec.merge(_state())
		while _step < 60000:
			_t.set_level(rate)
			_t.tick(DT)
		finals.append(rec)
	var orbit_r: float = (finals[1]["pos"] as Vec2D).length() - SimConfig.PLANET_RADIUS_M
	_check((finals[0]["pos"] as Vec2D).distance_to(finals[1]["pos"]) < 1e-6 and absf(orbit_r - 100000.0) < 5.0,
			"Gravetat: 1000 s d'òrbita idèntics a x1 i x100 (altitud %.3f m)" % orbit_r)

	_t.set_level(100.0)
	_t.toggle_pause()
	var before: Dictionary = _state()
	var sim_t: float = _w.simulation_time_s
	var real_t: float = _t.real_time_s
	for i: int in range(600):
		_t.tick(DT)
	_check(_w.paused and _w.simulation_time_s == sim_t and (before["pos"] as Vec2D).distance_to(_r.sim_body.position_m) == 0.0
			and _r.flight_time_s == float(before["time"]), "Pausa: estat i temps de missió congelats")
	_check(_t.real_time_s - real_t > 9.9, "El temps real continua en pausa")
	_t.toggle_pause()
	_check(_t.get_level() == 100.0, "P reprèn el multiplicador anterior")

	for rate: float in [0.25, 0.5, 1.0, 2.0, 5.0, 10.0, 25.0, 50.0, 100.0]:
		_t.set_level(rate)
		var s0: int = _step
		var time0: float = _r.flight_time_s
		for i: int in range(240):
			_t.tick(DT)
		_check(_step - s0 == int(240 * rate) and absf(_r.flight_time_s - time0 - 240 * rate * DT) < 1e-5,
				"x%s: %d passos en 240 tics, temps de missió coherent" % [str(rate), _step - s0])

	_t.budget_usec = 0
	_t.set_level(100.0)
	var s1: int = _step
	for i: int in range(120):
		_t.tick(DT)
	_check(_step - s1 == 120, "Sense pressupost: 1 pas per tic, el retard es descarta")
	_t.budget_usec = 1000000000
	s1 = _step
	_t.tick(DT)
	_check(_step - s1 == 100, "En recuperar-se no hi ha ràfega acumulada")

	print("--- Bucle real del motor i controls ---")
	_new_world()
	_launch_free(80000.0, Vec2D.new(1500.0, 0.0))
	await physics_frame
	_w.set_physics_process(true)
	await physics_frame
	for rate: float in [1.0, 5.0]:
		_t.set_level(rate)
		var s0: int = _step
		var f0: int = Engine.get_physics_frames()
		for i: int in range(60):
			await physics_frame
		var frames: int = Engine.get_physics_frames() - f0
		_check(_step - s0 == int(frames * rate), "x%d: %d passos en %d tics del motor (sense doble física)" % [int(rate), _step - s0, frames])
	_w.set_physics_process(false)

	_t.set_level(1.0)
	_key(KEY_PLUS)
	_check(_t.get_level() == 2.0, "Tecla +")
	_key(KEY_MINUS)
	_key(KEY_MINUS)
	_check(_t.get_level() == 0.5, "Tecla -")
	_key(KEY_1)
	_check(_t.get_level() == 1.0, "Tecla 1")
	_key(KEY_P)
	_check(_t.is_paused(), "Tecla P pausa")
	_key(KEY_P)
	_check(_t.get_level() == 1.0, "Tecla P reprèn")
	var bar: Node = _m.get_node("UiLayer").get_children().filter(func(n: Node) -> bool: return n is TimeWarpBar)[0]
	var buttons: Array = bar.get_child(0).get_children().filter(func(n: Node) -> bool: return n is Button)
	(buttons[1] as Button).pressed.emit()
	_check(_t.get_level() == 2.0, "Botó +")
	(buttons[0] as Button).pressed.emit()
	(buttons[2] as Button).pressed.emit()
	_check(_t.is_paused(), "Botons − i pausa")
	(buttons[3] as Button).pressed.emit()
	_check(_t.get_level() == 1.0, "Botó x1")

	print("--- Rendiment en aquesta màquina ---")
	_launch_free(80000.0, Vec2D.new(1500.0, 0.0))
	_t.set_level(100.0)
	var t0: int = Time.get_ticks_usec()
	for i: int in range(100):
		_t.tick(DT)
	print("  %.1f µs per pas (vol balístic)" % ((Time.get_ticks_usec() - t0) / 10000.0))

	print("=== Resultat: %d OK | %d ERRORS ===" % [_ok, _fail])
	quit(0 if _fail == 0 else 1)


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.pressed = pressed
		root.push_input(ev)
