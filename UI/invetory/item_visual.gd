extends Control

# Визуальная раскачка только у картинки перетаскиваемого предмета.
# Реальные координаты и логика сетки инвентаря не затрагиваются.
var _last_position: Vector2
var _swing: float = 0.0
var _velocity: float = 0.0
var _rotation_strength: float = 0.045


func _ready() -> void:
	# Drag preview может создаваться до помещения в SceneTree.
	# Считываем позицию мыши только после входа в дерево сцены.
	if is_inside_tree():
		_last_position = get_global_mouse_position()


func _process(delta: float) -> void:
	# Не обращаемся к canvas-трансформации Control, пока preview вне SceneTree.
	if not is_inside_tree():
		return

	var mouse_position := get_global_mouse_position()
	var movement := mouse_position - _last_position
	_last_position = mouse_position

	# Резкое движение мыши задаёт наклон, а пружина постепенно возвращает предмет.
	var target_swing := clampf(movement.x * _rotation_strength, -0.22, 0.22)
	_velocity += (target_swing - _swing) * 18.0 * delta
	_velocity *= pow(0.12, delta)
	_swing += _velocity * delta
	rotation = _swing
