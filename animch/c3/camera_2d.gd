extends Camera2D

# Максимальное смещение камеры при обычном слежении за мышью
@export var max_offset := 30.0

# Скорость обычного слежения за мышью
@export var offset_speed := 1.5

# Исходный масштаб камеры
@export var default_zoom := Vector2(0.7, 0.7)

# Масштаб при приближении
@export var focus_zoom := Vector2(0.85, 0.85)

# Масштаб при отдалении
@export var distant_zoom := Vector2(0.55, 0.55)

# Время удержания зума
@export var focus_duration := 2.0

# Скорость перемещения камеры к выбранной точке
@export var focus_move_speed := 1.5

# Скорость изменения масштаба
@export var zoom_speed := 1.5

# Максимальное расстояние камеры от Кирчика
@export var max_focus_distance := 200.0

# Сила смещения камеры за курсором при зуме
@export var focus_mouse_offset := 12.0

# Скорость слежения за курсором при зуме
@export var focus_mouse_speed := 1.2

# Таймер удержания зума
var focus_timer := 0.0

# Точка, к которой камера перемещается
var focus_position := Vector2.ZERO

# Целевой масштаб камеры
var target_zoom := Vector2(0.7, 0.7)


func _input(event: InputEvent) -> void:
	# Обрабатываем события колёсика мыши
	if event is InputEventMouseButton and event.pressed:

		# Приближение колёсиком вверх
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_zoom = focus_zoom

		# Отдаление колёсиком вниз
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_zoom = distant_zoom

		# Если был использован зум, выбираем точку фокуса
		else:
			return

		# Получаем позицию курсора в мировых координатах
		var mouse_world: Vector2 = get_global_mouse_position()

		# Переводим координаты курсора в локальные координаты Кирчика
		var parent_node: Node2D = get_parent()
		var target_position: Vector2 = parent_node.to_local(mouse_world)

		# Ограничиваем максимальное расстояние от Кирчика
		if target_position.length() > max_focus_distance:
			target_position = target_position.normalized() * max_focus_distance

		# Сохраняем точку фокуса
		focus_position = target_position

		# Запускаем таймер удержания зума
		focus_timer = focus_duration


func _process(delta: float) -> void:

	# Коэффициенты плавности
	var smooth_focus: float = 1.0 - exp(-focus_move_speed * delta)
	var smooth_zoom: float = 1.0 - exp(-zoom_speed * delta)
	var smooth_offset: float = 1.0 - exp(-offset_speed * delta)
	var smooth_focus_mouse: float = 1.0 - exp(-focus_mouse_speed * delta)

	# Центр экрана
	var center: Vector2 = get_viewport_rect().size * 0.5

	# Позиция курсора на экране
	var mouse: Vector2 = get_viewport().get_mouse_position()

	# Смещение камеры за курсором
	var target_offset: Vector2 = mouse - center

	# Ограничиваем обычное смещение
	if target_offset.length() > max_offset:
		target_offset = target_offset.normalized() * max_offset

	# Режим временного зума
	if focus_timer > 0.0:

		# Уменьшаем таймер
		focus_timer -= delta

		# Плавно перемещаем камеру к точке под курсором
		position = position.lerp(focus_position, smooth_focus)

		# Плавно меняем масштаб
		zoom = zoom.lerp(target_zoom, smooth_zoom)

		# Небольшое движение камеры за курсором
		var focus_mouse: Vector2 = target_offset.normalized() * focus_mouse_offset

		# Плавно изменяем смещение
		offset = offset.lerp(focus_mouse, smooth_focus_mouse)

	else:

		# Возвращаем камеру к Кирчику
		position = position.lerp(Vector2.ZERO, smooth_focus)

		# Возвращаем исходный масштаб
		zoom = zoom.lerp(default_zoom, smooth_zoom)

		# Возвращаем обычное слежение за мышью
		offset = offset.lerp(target_offset, smooth_offset)
