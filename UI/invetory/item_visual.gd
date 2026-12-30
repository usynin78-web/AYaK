extends Control

# Весёлая раскачка предмета во время перетаскивания мышью.
# Используем скорость мыши из Input, чтобы не вычислять canvas-трансформации
# drag preview и не возвращать прежние предупреждения Godot.
var _swing: float = 0.0
var _velocity: float = 0.0
var _rotation_strength: float = 0.00045


func _process(delta: float) -> void:
	# Быстрое движение мыши наклоняет предмет; пружина плавно возвращает его.
	var mouse_velocity := Input.get_last_mouse_velocity()
	var target_swing := clampf(mouse_velocity.x * _rotation_strength, -0.22, 0.22)
	_velocity += (target_swing - _swing) * 18.0 * delta
	_velocity *= pow(0.12, delta)
	_swing += _velocity * delta
	rotation = _swing
