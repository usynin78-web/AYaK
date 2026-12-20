extends Camera2D

# Максимальное смещение камеры от центра из-за движения мыши.
@export var max_offset := 30.0

# Скорость изменения обычного смещения камеры.
@export var offset_speed := 3.0

# Обычный масштаб камеры.
@export var default_zoom := Vector2(0.7, 0.7)

# Масштаб при приближении к выбранной точке.
@export var focus_zoom := Vector2(0.85, 0.85)

# Сколько секунд камера удерживает выбранную точку.
@export var focus_duration := 2.0

# Скорость плавного перемещения камеры к точке и обратно.
@export var focus_move_speed := 4.0

# Скорость плавного изменения масштаба.
@export var zoom_return_speed := 4.0

# Таймер удержания выбранной точки.
var focus_timer: float = 0.0

# Локальная позиция камеры, к которой она плавно перемещается.
var focus_position := Vector2.ZERO


func _input(event: InputEvent) -> void:
	# Колёсико вверх приближает камеру и направляет её к точке под курсором.
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			var mouse_world := get_global_mouse_position()

			# Камера является дочерним узлом Кирчика, поэтому переводим
			# мировую точку курсора в локальные координаты относительно него.
			focus_position = get_parent().to_local(mouse_world)

			zoom = focus_zoom
			focus_timer = focus_duration


func _process(delta: float) -> void:
	# Пока таймер активен, камера плавно приближается к выбранной точке.
	if focus_timer > 0.0:
		focus_timer -= delta
		position = position.lerp(focus_position, delta * focus_move_speed)
	else:
		# После удержания возвращаем камеру к Кирчику и обычному масштабу.
		position = position.lerp(Vector2.ZERO, delta * focus_move_speed)
		zoom = zoom.lerp(default_zoom, delta * zoom_return_speed)

		# Фиксируем исходные значения, когда камера почти вернулась.
		if position.length() < 0.5:
			position = Vector2.ZERO
		if zoom.distance_to(default_zoom) < 0.01:
			zoom = default_zoom

	# Обычное небольшое смещение камеры вслед за мышью.
	var center := get_viewport_rect().size * 0.5
	var mouse := get_viewport().get_mouse_position()
	var target_offset := mouse - center

	if target_offset.length() > max_offset:
		target_offset = target_offset.normalized() * max_offset

	offset = offset.lerp(target_offset, delta * offset_speed)
