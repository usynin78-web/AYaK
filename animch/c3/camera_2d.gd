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

# Время удержания зума с колёсика мыши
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

# Состояние мобильного зума: повторное двойное касание отключает его
var mobile_focus_active := false


func _input(event: InputEvent) -> void:
	# Обрабатываем колесо мыши на компьютере
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_start_focus(get_global_mouse_position(), focus_zoom)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_start_focus(get_global_mouse_position(), distant_zoom)
		else:
			return

		# Зум с мыши не считается мобильным режимом
		mobile_focus_active = false

	# Обрабатываем двойное касание на сенсорных устройствах
	elif event is InputEventScreenTouch and event.pressed:
		if event.double_tap:
			# Повторное двойное касание возвращает камеру к Кирчику
			if mobile_focus_active:
				mobile_focus_active = false
				focus_timer = 0.0
				focus_position = Vector2.ZERO
				target_zoom = default_zoom
			else:
				# Переводим точку касания из экранных координат в мировые
				var world_position: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * event.position

				# Приближаем камеру к месту двойного касания
				_start_focus(world_position, focus_zoom)
				mobile_focus_active = true


func _start_focus(world_position: Vector2, zoom_target: Vector2) -> void:
	# Переводим мировую позицию в локальные координаты Кирчика
	var parent_node: Node2D = get_parent()
	var target_position: Vector2 = parent_node.to_local(world_position)

	# Ограничиваем максимальное расстояние от Кирчика
	if target_position.length() > max_focus_distance:
		target_position = target_position.normalized() * max_focus_distance

	# Сохраняем точку фокуса и целевой масштаб
	focus_position = target_position
	target_zoom = zoom_target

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
	var stick_vector := Vector2.ZERO
	if InputMap.has_action("camera_right") and InputMap.has_action("camera_left") and InputMap.has_action("camera_down") and InputMap.has_action("camera_up"):
		stick_vector = Vector2(Input.get_action_strength("camera_right") - Input.get_action_strength("camera_left"), Input.get_action_strength("camera_down") - Input.get_action_strength("camera_up"))
	# Правый стик управляет смещением камеры; без отклонения остаётся мышь.
	var target_offset: Vector2 = stick_vector.normalized() * max_offset if stick_vector.length() > 0.2 else mouse - center

	# Ограничиваем обычное смещение
	if target_offset.length() > max_offset:
		target_offset = target_offset.normalized() * max_offset

	# Режим временного зума
	if focus_timer > 0.0:
		# Уменьшаем таймер
		focus_timer -= delta

		# Плавно перемещаем камеру к выбранной точке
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
