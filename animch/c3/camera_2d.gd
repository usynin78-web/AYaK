extends Camera2D

# Максимальное смещение камеры при обычном слежении за мышью
@export var max_offset := 30.0

# Скорость обычного слежения за мышью
@export var offset_speed := 1.5

# Исходный масштаб камеры
@export var default_zoom := Vector2(0.7, 0.7)

# Масштаб при приближении
@export var focus_zoom := Vector2(0.85, 0.85)

# Время удержания приближения
@export var focus_duration := 2.0

# Скорость перемещения камеры к выбранной точке
@export var focus_move_speed := 1.5

# Скорость изменения масштаба
@export var zoom_speed := 1.5

# Максимальное расстояние камеры от Кирчика при приближении
@export var max_focus_distance := 200.0

# Сила смещения камеры за курсором во время приближения
@export var focus_mouse_offset := 12.0

# Скорость слежения за курсором во время приближения
@export var focus_mouse_speed := 1.2

# Таймер удержания приближения
var focus_timer := 0.0

# Точка, к которой камера приближается
var focus_position := Vector2.ZERO


func _input(event: InputEvent) -> void:
	# Проверяем, нажато ли колесо мыши вверх
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:

			# Получаем позицию курсора в мировых координатах
			var mouse_world: Vector2 = get_global_mouse_position()

			# Переводим мировые координаты в локальные относительно Кирчика
			var parent_node: Node2D = get_parent()
			var target_position: Vector2 = parent_node.to_local(mouse_world)

			# Ограничиваем расстояние перемещения камеры
			if target_position.length() > max_focus_distance:
				target_position = target_position.normalized() * max_focus_distance

			# Сохраняем выбранную точку
			focus_position = target_position

			# Запускаем таймер приближения
			focus_timer = focus_duration


func _process(delta: float) -> void:

	# Коэффициенты плавности движения
	var smooth_focus: float = 1.0 - exp(-focus_move_speed * delta)
	var smooth_zoom: float = 1.0 - exp(-zoom_speed * delta)
	var smooth_offset: float = 1.0 - exp(-offset_speed * delta)
	var smooth_focus_mouse: float = 1.0 - exp(-focus_mouse_speed * delta)

	# Получаем центр экрана
	var center: Vector2 = get_viewport_rect().size * 0.5

	# Получаем позицию курсора на экране
	var mouse: Vector2 = get_viewport().get_mouse_position()

	# Вычисляем смещение камеры за курсором
	var target_offset: Vector2 = mouse - center

	# Ограничиваем обычное смещение
	if target_offset.length() > max_offset:
		target_offset = target_offset.normalized() * max_offset

	# Если камера находится в режиме приближения
	if focus_timer > 0.0:

		# Уменьшаем время удержания приближения
		focus_timer -= delta

		# Плавно перемещаем камеру к выбранной точке
		position = position.lerp(focus_position, smooth_focus)

		# Плавно увеличиваем масштаб
		zoom = zoom.lerp(focus_zoom, smooth_zoom)

		# Создаём небольшое смещение за курсором во время приближения
		var focus_mouse: Vector2 = target_offset.normalized() * focus_mouse_offset

		# Плавно двигаем камеру за мышью
		offset = offset.lerp(focus_mouse, smooth_focus_mouse)

	else:

		# Плавно возвращаем камеру к Кирчику
		position = position.lerp(Vector2.ZERO, smooth_focus)

		# Возвращаем исходный масштаб
		zoom = zoom.lerp(default_zoom, smooth_zoom)

		# Возвращаем обычное слежение за мышью
		offset = offset.lerp(target_offset, smooth_offset)
