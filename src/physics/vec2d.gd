class_name Vec2D
extends RefCounted
## 64-bit double-precision 2D vector for SI physical simulation (meters, m/s, m/s^2).
## GDScript 'float' is always IEEE 754 64-bit double, avoiding Godot Vector2 32-bit
## precision loss at planetary distances (300,000+ m).

var x: float = 0.0
var y: float = 0.0


func _init(px: float = 0.0, py: float = 0.0) -> void:
	x = px
	y = py


static func zero() -> Vec2D:
	return Vec2D.new(0.0, 0.0)


static func from_vector2(v: Vector2) -> Vec2D:
	return Vec2D.new(float(v.x), float(v.y))


static func from_polar_north(radius_m: float, theta_rad: float) -> Vec2D:
	## Polar coordinates where theta = 0 is North Pole (0, -R) in Godot 2D Y-down space,
	## and positive theta rotates clockwise (East).
	return Vec2D.new(radius_m * sin(theta_rad), -radius_m * cos(theta_rad))


func duplicate_vec() -> Vec2D:
	return Vec2D.new(x, y)


func set_xy(px: float, py: float) -> void:
	x = px
	y = py


func copy_from(other: Vec2D) -> void:
	x = other.x
	y = other.y


func add(other: Vec2D) -> Vec2D:
	return Vec2D.new(x + other.x, y + other.y)


func sub(other: Vec2D) -> Vec2D:
	return Vec2D.new(x - other.x, y - other.y)


func mul(scalar: float) -> Vec2D:
	return Vec2D.new(x * scalar, y * scalar)


func div(scalar: float) -> Vec2D:
	return Vec2D.new(x / scalar, y / scalar)


func negated() -> Vec2D:
	return Vec2D.new(-x, -y)


func dot(other: Vec2D) -> float:
	return x * other.x + y * other.y


func length_squared() -> float:
	return x * x + y * y


func length() -> float:
	return sqrt(x * x + y * y)


func distance_to(other: Vec2D) -> float:
	var dx: float = x - other.x
	var dy: float = y - other.y
	return sqrt(dx * dx + dy * dy)


func normalized() -> Vec2D:
	var len_val: float = length()
	if len_val <= 1e-12:
		return Vec2D.zero()
	return Vec2D.new(x / len_val, y / len_val)


func lerp_to(target: Vec2D, weight: float) -> Vec2D:
	return Vec2D.new(x + (target.x - x) * weight, y + (target.y - y) * weight)


func to_vector2() -> Vector2:
	return Vector2(x, y)


func _to_string() -> String:
	return "Vec2D(%.6f, %.6f)" % [x, y]
