class_name SimConfig
extends RefCounted
## Central configuration and SI physical constants for Penguin Space Agency (v0.03).

# --- Planetary Model: Polàris ---
const PLANET_ID: StringName = &"polaris"
const PLANET_NAME: String = "Polàris"
const PLANET_RADIUS_M: float = 300000.0
const SURFACE_GRAVITY_MPS2: float = 9.8
const STANDARD_GRAVITY_ISP_MPS2: float = 9.80665

# --- Atmosphere Model (v0.03: single source of truth for physics & sky shader) ---
const ATMOSPHERE_HEIGHT_M: float = 50000.0
const ATMOSPHERE_SCALE_HEIGHT_M: float = 7500.0
const ATMOSPHERE_FADE_START_M: float = 45000.0
const ATMOSPHERE_SEA_LEVEL_DENSITY_KG_M3: float = 1.225
const ATMOSPHERE_SEA_LEVEL_PRESSURE_PA: float = 101325.0
const ATMOSPHERE_SEA_LEVEL_TEMP_K: float = 258.15     # Crisp polar surface (-15 C)
const ATMOSPHERE_MIN_TEMP_K: float = 198.15           # Polar tropopause/stratosphere floor
const ATMOSPHERE_TEMP_LAPSE_K_M: float = 0.0055
const ATMOSPHERE_GAS_CONSTANT_AIR: float = 287.058    # J / (kg * K)
const ATMOSPHERE_ADIABATIC_GAMMA: float = 1.4

# --- Simulation Stepping & CCD ---
const FIXED_PHYSICS_DT: float = 1.0 / 60.0
const MAX_SUBSTEP_DISPLACEMENT_M: float = 4.0
const MAX_SUBSTEPS_PER_TICK: int = 16
const CCD_BINARY_SEARCH_ITERS: int = 16
const GROUND_SETTLE_SPEED_MPS: float = 0.9

# --- v0.01 TestProbe (Preserved for debug & regression tests) ---
const PROBE_MASS_KG: float = 240.0
const PROBE_VISUAL_HEIGHT_M: float = 3.2
const PROBE_BOTTOM_OFFSET_M: float = 1.48
const PROBE_RESTITUTION: float = 0.08
const PROBE_MAX_REBOUND_MPS: float = 2.8
const DEFAULT_SPAWN_ALTITUDE_M: float = 100.0
const SPAWN_ALTITUDE_PRESETS_M: Array[float] = [100.0, 1000.0, 10000.0, 100000.0]

# --- v0.02 / v0.03 PENGUIN-1 Rocket (SI Units) ---
const ROCKET_NAME: String = "PENGUIN-1"
const ROCKET_HEIGHT_M: float = 12.0
const ROCKET_DIAMETER_M: float = 2.0
const ROCKET_BOTTOM_OFFSET_M: float = 6.0

# Variable mass & fuel (v0.03)
const ROCKET_DRY_MASS_KG: float = 3000.0
const ROCKET_FUEL_MASS_KG: float = 7000.0
const ROCKET_MASS_KG: float = ROCKET_DRY_MASS_KG + ROCKET_FUEL_MASS_KG  # 10,000 kg wet

# Altitude-compensated propulsion (constant mass flow at 100% throttle = 67.981081 kg/s)
const ROCKET_MAX_THRUST_N: float = 180000.0           # Legacy alias = sea-level thrust
const ROCKET_THRUST_SL_N: float = 180000.0
const ROCKET_THRUST_VAC_N: float = 200000.0
const ROCKET_ISP_SL_S: float = 270.0
const ROCKET_ISP_VAC_S: float = 300.0
const ROCKET_RESTITUTION: float = 0.04
const ROCKET_SURFACE_FRICTION: float = 0.90

# Modular component stations (meters from base / nozzle tip at 0 m -> nose at 12 m)
const COMP_ENGINE_MASS_KG: float = 600.0
const COMP_ENGINE_Z_M: float = 1.1
const COMP_FINS_MASS_KG: float = 300.0
const COMP_FINS_Z_M: float = 2.5
const COMP_TANK_DRY_MASS_KG: float = 1100.0
const COMP_TANK_DRY_Z_M: float = 5.4
const COMP_TANK_BOTTOM_Z_M: float = 2.4
const COMP_TANK_HEIGHT_M: float = 6.0
const COMP_CAPSULE_MASS_KG: float = 1000.0
const COMP_CAPSULE_Z_M: float = 9.5
const COMP_CAPSULE_HEIGHT_M: float = 2.6

# --- Aerodynamics & Weathercock Stability (v0.03) ---
const AERO_CD_FRONT: float = 0.35                     # Nose-first axial drag coeff
const AERO_CD_TAIL: float = 0.85                      # Tail-first blunt base drag coeff
const AERO_CD_SIDE: float = 1.15                      # Broadside crossflow drag coeff
const AERO_FRONT_AREA_M2: float = PI * (ROCKET_DIAMETER_M * 0.5) * (ROCKET_DIAMETER_M * 0.5)
const AERO_SIDE_AREA_M2: float = ROCKET_HEIGHT_M * ROCKET_DIAMETER_M  # 24.0 m^2
const AERO_CP_BODY_Z_M: float = 6.2
const AERO_CN_BODY: float = 2.0
const AERO_CP_FINS_Z_M: float = 2.0
const AERO_CN_FINS: float = 8.0
const AERO_STABILITY_GAIN: float = 0.35               # Tuned restoring torque gain
const AERO_DAMPING_GAIN: float = 1.6                  # Base physical aerodynamic damping
const AERO_TARGET_ZETA: float = 0.72                  # Damping ratio floor when statically stable (SM > 0)
const AERO_MAX_ANG_ACCEL_RAD_S2: float = 18.0
const AERO_MAX_DRAG_VEL_FRAC: float = 0.85            # Stability clamp per substep
const AERO_HEAT_FLUX_ONSET: float = 1.2e6             # sqrt(rho) * v^3 threshold for visible glow
const AERO_HEAT_FLUX_MAX: float = 2.6e8               # Normalized saturation (heating_ratio = 1.0)
const AERO_TRANSONIC_MACH_LOW: float = 0.82
const AERO_TRANSONIC_MACH_PEAK: float = 1.02
const AERO_TRANSONIC_MACH_HIGH: float = 1.45
const AERO_TRANSONIC_CD_BOOST: float = 0.22           # Subtle wave drag peak around Mach 1

# --- Attitude & SAS Controls ---
const ROCKET_ANGULAR_ACCEL_RAD_S2: float = 2.4
const ROCKET_MAX_ANGULAR_VEL_RAD_S: float = 2.2
const ROCKET_INERTIA_FACTOR: float = 1.0
const ROCKET_SAS_DAMPING_RAD_S2: float = 5.2
const ROCKET_SAS_STOP_EPSILON: float = 0.008
const KEYBOARD_THROTTLE_RATE_PER_S: float = 0.65

# --- Trajectory Prediction (v0.03) ---
const TRAJ_MAX_ATMO_STEPS: int = 260
const TRAJ_ATMO_STEP_DT_MIN_S: float = 0.5
const TRAJ_ATMO_STEP_DT_MAX_S: float = 4.0
const TRAJ_ORBIT_SAMPLES: int = 128
const TRAJ_SUBORBITAL_MAX_TIME_S: float = 3600.0
const TRAJ_MIN_SAFE_ORBIT_ALT_M: float = ATMOSPHERE_HEIGHT_M  # Periapsis > 50 km -> pure ORBIT

# --- Launch Countdown ---
const LAUNCH_COUNTDOWN_SECONDS: float = 3.0

# --- Impact Classification Thresholds ---
const IMPACT_SAFE_MAX_SPEED_MPS: float = 5.0
const IMPACT_DAMAGE_MAX_SPEED_MPS: float = 12.0
const IMPACT_SAFE_MAX_TILT_DEG: float = 18.0
const IMPACT_SEVERE_TILT_DEG: float = 50.0

# --- Launchpad Geometry ---
const LAUNCHPAD_HALF_WIDTH_M: float = 28.0
const LAUNCHPAD_CORE_HALF_WIDTH_M: float = 9.5
const LAUNCHPAD_FLAT_ZONE_HALF_M: float = 180.0
## Graphics quality: 0 LOW, 1 MEDIUM, 2 HIGH (visual only).
static var quality: int = 2

const TOWER_OFFSET_X_M: float = -9.5
const TOWER_HEIGHT_M: float = 19.5

# --- Camera & Zoom Limits ---
const MIN_PIXELS_PER_METER: float = 0.00055           # Wide enough for full suborbital/orbital arcs
const MAX_PIXELS_PER_METER: float = 90.0
const DEFAULT_PIXELS_PER_METER: float = 14.0
const ROCKET_LAUNCH_VIEW_PPM: float = 38.0
const LAUNCHPAD_VIEW_PPM: float = 28.0
const PLANET_OVERVIEW_PPM: float = 0.00125
const ZOOM_SMOOTH_SPEED: float = 11.0
const FOLLOW_OFFSET_DECAY_SPEED: float = 8.5
const FREE_GLIDE_SPEED: float = 9.0
const WHEEL_ZOOM_STEP_FACTOR: float = 1.24

# Camera Shake (Screen-space only, zero world precision impact)
const IGNITION_SHAKE_INTENSITY_PX: float = 5.0
const EXPLOSION_SHAKE_INTENSITY_PX: float = 15.0
const EXPLOSION_SHAKE_DURATION_S: float = 0.70

# --- Official PSA Color Palette ---
const COLOR_SPACE_BLUE: Color = Color("#0B1930")
const COLOR_ICE_WHITE: Color = Color("#D9F4FF")
const COLOR_PSA_ORANGE: Color = Color("#FF913D")
const COLOR_TURQUOISE: Color = Color("#54DFC9")
const COLOR_ALERT_RED: Color = Color("#FF5252")
const COLOR_SAFE_GREEN: Color = Color("#4FE3A4")

# Supporting Polar Art Palette
const COLOR_DEEP_SPACE: Color = Color("#050C1A")
const COLOR_ARCTIC_OCEAN: Color = Color("#0F3D5E")
const COLOR_OCEAN_SURFACE: Color = Color("#16547C")
const COLOR_GLACIER_ICE: Color = Color("#A5D8F0")
const COLOR_GLACIER_SHADOW: Color = Color("#5E92B8")
const COLOR_BEDROCK_DARK: Color = Color("#1D3B59")
const COLOR_CONCRETE_DARK: Color = Color("#24364C")
const COLOR_CONCRETE_MID: Color = Color("#344D69")
const COLOR_CLOUD_BRIGHT: Color = Color("#EEF9FF")
const COLOR_CLOUD_SHADE: Color = Color("#9ECAE3")
const COLOR_TRAJ_SUBORBITAL: Color = Color("#FF913D")
const COLOR_TRAJ_ORBIT: Color = Color("#54DFC9")
const COLOR_TRAJ_ESCAPE: Color = Color("#A98CFF")
const COLOR_TRAJ_IMPACT: Color = Color("#FF5252")
