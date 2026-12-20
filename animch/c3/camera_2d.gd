extends Camera2D

# Максимальное смещение камеры от центра
@export var max_offset := 30.0

# Скорость изменения смещения
@export var offset_speed := 3.0

# Обычный масштаб камеры, с которым она работает постоянно.
@export var default_zoom := Vector2(0.7, 0.7)

# Временный масштаб при прокрутке колёсика вверх.
@export var temporary_zoom := Vector2(0.85, 0.85)

# Сколько секунд камера остаётся приближённой после прокрутки.
@export var zoom_duration := 2.0

# Скорость плавного возвращения к обычному масштабу.
@export var zoom_return_speed := 5.0

# Таймер временного приближения.
var zoom_timer: float = 0.0


func _input(event: InputEvent) -> void:
	# Колёсико мыши вверх временно приближает камеру к точке под курсором.
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_zoom_at_mouse(temporary_zoom)
			zoom_timer = zoom_duration


func _process(delta: float) -> void:
	# Центр экрана
	var center := get_viewport_rect().size * 0.5

	# Положение мыши
	var mouse := get_viewport().get_mouse_position()

	# Вектор от центра к мыши
	var target_offset := mouse - center

	# Ограничиваем максимальное смещение
	if target_offset.length() > max_offset:
		target_offset = target_offset.normalized() * max_offset

	# Плавно изменяем offset
	offset = offset.lerp(target_offset, delta * offset_speed)

	# После временного приближения постепенно возвращаем исходный масштаб.
	if zoom_timer > 0.0:
		zoom_timer -= delta
	else:
		# Возвращаем масштаб относительно точки под курсором,
		# чтобы эта точка не уезжала по экрану при изменении зума.
		var next_zoom := zoom.lerp(default_zoom, delta * zoom_return_speed)
		set_zoom_at_mouse(next_zoom)

		# Фиксируем исходный масштаб, когда камера уже почти вернулась.
		if zoom.distance_to(default_zoom) < 0.01:
			set_zoom_at_mouse(default_zoom)


func set_zoom_at_mouse(new_zoom: Vector2) -> void:
	# Запоминаем мировую точку, на которую указывает мышь до изменения масштаба.
	var mouse_world_before := get_global_mouse_position()

	# Меняем масштаб камеры.
	zoom = new_zoom

	# После изменения масштаба курсор соответствует другой мировой точке.
	var mouse_world_after := get_global_mouse_position()

	# Сдвигаем камеру на разницу, чтобы исходная точка осталась под курсором.
	global_position += mouse_world_before - mouse_world_after
