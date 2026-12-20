extends Control

## Сенсорный оверлей, который переводит мобильные жесты в существующие
## действия InputMap, используемые игровыми скриптами.

const JOYSTICK_ACTIONS := {
	"left": &"ui_left",
	"right": &"ui_right",
	"up": &"ui_up",
	"down": &"ui_down",
}

# Картинки мобильного управления.
const ATTACK_TEXTURE: Texture2D = preload(
	"res://Gameplay object button/Mob.V/Attack.png"
)
const SHIFT_TEXTURE: Texture2D = preload(
	"res://Gameplay object button/Mob.V/Shift.png"
)
const E_TEXTURE: Texture2D = preload(
	"res://Gameplay object button/Mob.V/E.png"
)
const ESC_TEXTURE: Texture2D = preload(
	"res://Gameplay object button/Mob.V/Esc.png"
)
const RMB_TEXTURE: Texture2D = preload(
	"res://Gameplay object button/Mob.V/rmb.png"
)
const Q_TEXTURE: Texture2D = preload(
	"res://Gameplay object button/Mob.V/Q.png"
)
const F_TEXTURE: Texture2D = preload(
	"res://Gameplay object button/Mob.V/F.png"
)
const I_TEXTURE: Texture2D = preload(
	"res://Gameplay object button/Mob.V/I.png"
)
const JOYSTICK_BASE_TEXTURE: Texture2D = preload(
	"res://Gameplay object button/Mob.V/Joystick1.png"
)
const JOYSTICK_HANDLE_TEXTURE: Texture2D = preload(
	"res://Gameplay object button/Mob.V/Joystick2.png"
)

# size_mult задаёт максимальную сторону кнопки в долях от радиуса стика,
# поэтому визуальный размер и хитбокс всегда совпадают и не перекрываются.
const BUTTONS := [
	{
		"id": "shift",
		"action": &"ui_shift",
		"hold": true,
		"texture": SHIFT_TEXTURE,
		"size_mult": 1.12,
	},
	{
		"id": "interact",
		"action": &"interact",
		"hold": false,
		"texture": E_TEXTURE,
		"size_mult": 1.12,
	},
	{
		"id": "attack",
		"action": &"attack",
		"hold": false,
		"texture": ATTACK_TEXTURE,
		"size_mult": 1.56,
	},
	{
		"id": "cancel",
		"action": &"ui_cancel",
		"hold": false,
		"texture": ESC_TEXTURE,
		"size_mult": 1.04,
	},
	{
		"id": "rmb",
		"action": &"",
		"hold": false,
		"texture": RMB_TEXTURE,
		"size_mult": 0.98,
	},
	{
		"id": "pickup",
		"action": &"pickup_item",
		"hold": false,
		"texture": Q_TEXTURE,
		"size_mult": 1.08,
	},
	{
		"id": "drop",
		"action": &"drop_inventory_item",
		"hold": false,
		"texture": F_TEXTURE,
		"size_mult": 1.05,
	},
	{
		"id": "inventory",
		"action": &"inventory_toggle",
		"hold": false,
		"texture": I_TEXTURE,
		"size_mult": 1.08,
	},
]

# Координаты центров в долях от безопасной области экрана (по скриншоту 1840x920).
const JOYSTICK_ANCHOR := Vector2(0.098, 0.707)
const BUTTON_ANCHORS := {
	"drop": Vector2(0.068, 0.478), # F слева над стиком, верхний ряд
	"rmb": Vector2(0.125, 0.478), # кнопка мыши рядом с F
	"pickup": Vector2(0.174, 0.571), # Q ниже и правее F/RMB
	"inventory": Vector2(0.764, 0.826), # I внизу ближе к центру, перед Shift
	"shift": Vector2(0.832, 0.783),
	"interact": Vector2(0.913, 0.565), # E справа сверху от атаки
	"attack": Vector2(0.910, 0.696),
	"cancel": Vector2(0.951, 0.065), # Esc в правом верхнем углу
}

# Системные клавиши Android/iOS, которые не должны прятать мобильный интерфейс.
const IGNORED_HARDWARE_KEYS := [
	KEY_VOLUMEUP,
	KEY_VOLUMEDOWN,
	KEY_VOLUMEMUTE,
	KEY_BACK,
	KEY_HOME,
	KEY_MENU,
	KEY_STANDBY,
	KEY_LAUNCHMAIL,
	KEY_SEARCH,
	KEY_MEDIAPLAY,
	KEY_MEDIASTOP,
	KEY_MEDIAPREVIOUS,
	KEY_MEDIANEXT,
	KEY_MEDIARECORD,
	KEY_UNKNOWN,
]

# Коэффициент перевода размера канваса Joystick1.png в видимый диаметр основания.
const JOYSTICK_DRAW_MULT := 2.25
const SAFE_MARGIN := 8.0

## Позволяет включить мобильный оверлей на ПК для тестирования раскладки.
@export var force_show_on_desktop := false
## Минимальное время удержания одиночного тапа, чтобы сработал is_action_just_pressed.
@export_range(0.02, 0.25, 0.01) var tap_hold_time := 0.08
## Мёртвая зона стика (внутри неё движение равно нулю, снаружи плавно масштабируется от 0 до 1).
@export_range(0.0, 0.5, 0.01) var joystick_deadzone := 0.18
## Запас зоны захвата стика относительно его радиуса.
@export_range(1.0, 1.8, 0.05) var joystick_hit_scale := 1.35
## Запас зоны нажатия кнопок относительно их визуального размера.
@export_range(0.9, 1.4, 0.02) var button_hit_scale := 1.08
## Прозрачность элементов в покое.
@export_range(0.2, 1.0, 0.05) var idle_opacity := 0.72
## Прозрачность активного (нажатого) элемента.
@export_range(0.5, 1.0, 0.05) var pressed_opacity := 1.0
## Лёгкое уменьшение кнопки при нажатии для тактильного отклика.
@export_range(0.75, 1.0, 0.01) var pressed_scale := 0.90

var is_mobile := false

var joystick_finger := -1
var joystick_value := Vector2.ZERO
# finger_id -> id кнопки или "joystick"
var touch_targets: Dictionary = {}
# action -> true (для hold-кнопок вроде Shift)
var held_actions: Dictionary = {}
# action -> { "remaining": float, "released": bool } (для тап-кнопок без await-гонок)
var tap_states: Dictionary = {}
# Быстрый словарь описаний кнопок по id.
var _buttons_by_id: Dictionary = {}


func _ready() -> void:
	for button in BUTTONS:
		_buttons_by_id[button["id"]] = button

	is_mobile = OS.get_name() in ["Android", "iOS"] or force_show_on_desktop

	# На ПК мобильное управление по умолчанию не используется.
	visible = is_mobile
	set_process_input(is_mobile)
	set_process(false)

	if is_mobile:
		var viewport := get_viewport()
		if not viewport.size_changed.is_connected(_on_viewport_size_changed):
			viewport.size_changed.connect(_on_viewport_size_changed)
		queue_redraw()


func _exit_tree() -> void:
	_release_all_actions()


func _notification(what: int) -> void:
	# При сворачивании приложения или потере фокуса touch-release может не прийти —
	# сбрасываем все зажатые кнопки и стик, чтобы персонаж не «залипал» на месте/беге.
	if what in [
		NOTIFICATION_APPLICATION_FOCUS_OUT,
		NOTIFICATION_APPLICATION_PAUSED,
		NOTIFICATION_WM_WINDOW_FOCUS_OUT,
	]:
		_release_all_actions()
		if is_mobile and visible:
			queue_redraw()


func _process(delta: float) -> void:
	if tap_states.is_empty():
		set_process(false)
		return

	var finished: Array[StringName] = []
	for action in tap_states:
		var state: Dictionary = tap_states[action]
		var remaining: float = float(state["remaining"]) - delta
		state["remaining"] = maxf(remaining, 0.0)

		if state["remaining"] <= 0.0 and bool(state["released"]):
			finished.append(action)

	for action in finished:
		tap_states.erase(action)
		Input.action_release(action)

	if tap_states.is_empty():
		set_process(false)


func _input(event: InputEvent) -> void:
	if not is_mobile:
		return

	# Физическая клавиатура: скрываем мобильное управление (игнорируя системные кнопки телефона).
	if event is InputEventKey and event.pressed and not event.echo:
		if not force_show_on_desktop and not (event.keycode in IGNORED_HARDWARE_KEYS):
			if visible:
				_hide_mobile_ui()
		return

	# Сенсорный ввод: возвращаем мобильное управление.
	if event is InputEventScreenTouch:
		if not visible:
			_show_mobile_ui()

		if event.pressed:
			if _handle_touch_pressed(event.index, event.position):
				get_viewport().set_input_as_handled()
		else:
			if _handle_touch_released(event.index):
				get_viewport().set_input_as_handled()

	elif event is InputEventScreenDrag and event.index == joystick_finger:
		_update_joystick(event.position)
		get_viewport().set_input_as_handled()


func _on_viewport_size_changed() -> void:
	if is_mobile and visible:
		queue_redraw()


func _hide_mobile_ui() -> void:
	_release_all_actions()
	visible = false
	queue_redraw()


func _show_mobile_ui() -> void:
	visible = true
	queue_redraw()


func _handle_touch_pressed(finger: int, position: Vector2) -> bool:
	var safe_rect := _get_safe_rect()
	var radius := _joystick_radius(safe_rect)

	if joystick_finger == -1 and _joystick_center(safe_rect, radius).distance_to(position) <= radius * joystick_hit_scale:
		joystick_finger = finger
		touch_targets[finger] = "joystick"
		_update_joystick(position)
		return true

	# Если касание задевает зоны нескольких кнопок, выбираем ближайшую по центру.
	var best_id := ""
	var best_dist := INF
	for button in BUTTONS:
		var id: String = button["id"]
		var hit_radius := _button_hit_radius(button, safe_rect, radius)
		var dist := _button_center(button, safe_rect, radius).distance_to(position)
		if dist <= hit_radius and dist < best_dist:
			best_dist = dist
			best_id = id

	if best_id.is_empty():
		return false

	touch_targets[finger] = best_id
	if best_id == "rmb":
		_toggle_player_item_prompts()
		queue_redraw()
	else:
		_press_button(_buttons_by_id[best_id])

	return true


func _handle_touch_released(finger: int) -> bool:
	if not touch_targets.has(finger):
		return false

	var target: String = touch_targets[finger]
	touch_targets.erase(finger)

	if target == "joystick":
		joystick_finger = -1
		joystick_value = Vector2.ZERO
		_set_joystick_actions(Vector2.ZERO)
		queue_redraw()
		return true

	if target == "rmb":
		queue_redraw()
		return true

	var button: Dictionary = _buttons_by_id.get(target, {})
	if button.is_empty():
		queue_redraw()
		return true

	var action: StringName = button["action"]
	if bool(button["hold"]):
		# Отпускаем hold-действие только когда на этой кнопке не осталось других пальцев.
		if not _is_button_pressed(target):
			held_actions.erase(action)
			Input.action_release(action)
	elif not action.is_empty() and tap_states.has(action):
		var state: Dictionary = tap_states[action]
		if float(state["remaining"]) <= 0.0:
			tap_states.erase(action)
			Input.action_release(action)
		else:
			state["released"] = true

	queue_redraw()
	return true


func _toggle_player_item_prompts() -> void:
	# На телефоне кнопка ПКМ открывает тот же контекст предмета у Кира,
	# что и правая кнопка мыши на ПК, без имитации положения курсора.
	var inventory := get_tree().get_first_node_in_group("inventory")
	if inventory != null and inventory.has_method("toggle_player_cake_prompts"):
		inventory.toggle_player_cake_prompts()


func _press_button(button: Dictionary) -> void:
	var action: StringName = button["action"]
	if action.is_empty():
		queue_redraw()
		return

	if bool(button["hold"]):
		held_actions[action] = true
		Input.action_press(action)
	else:
		# Если действие ещё зажато от предыдущего быстрого тапа, сначала сбрасываем его,
		# чтобы гарантированно сработал новый is_action_just_pressed().
		if tap_states.has(action):
			Input.action_release(action)

		tap_states[action] = {
			"remaining": tap_hold_time,
			"released": false,
		}
		Input.action_press(action)
		set_process(true)

	queue_redraw()


func _update_joystick(position: Vector2) -> void:
	var safe_rect := _get_safe_rect()
	var radius := _joystick_radius(safe_rect)
	var offset := position - _joystick_center(safe_rect, radius)
	var raw_value := offset.limit_length(radius) / radius
	var length := raw_value.length()

	if length <= joystick_deadzone:
		joystick_value = Vector2.ZERO
	else:
		# Плавное перемасштабирование от 0 на границе мёртвой зоны до 1 на краю.
		var scaled_length := clampf((length - joystick_deadzone) / (1.0 - joystick_deadzone), 0.0, 1.0)
		joystick_value = raw_value.normalized() * scaled_length

	_set_joystick_actions(joystick_value)
	queue_redraw()


func _set_joystick_actions(value: Vector2) -> void:
	_set_direction_action(JOYSTICK_ACTIONS.left, maxf(-value.x, 0.0))
	_set_direction_action(JOYSTICK_ACTIONS.right, maxf(value.x, 0.0))
	_set_direction_action(JOYSTICK_ACTIONS.up, maxf(-value.y, 0.0))
	_set_direction_action(JOYSTICK_ACTIONS.down, maxf(value.y, 0.0))


func _set_direction_action(action: StringName, strength: float) -> void:
	if strength > 0.0:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


func _release_all_actions() -> void:
	_set_joystick_actions(Vector2.ZERO)

	for action in held_actions:
		Input.action_release(action)
	held_actions.clear()

	for action in tap_states:
		Input.action_release(action)
	tap_states.clear()
	set_process(false)

	# Сбрасываем информацию о текущих касаниях.
	joystick_finger = -1
	joystick_value = Vector2.ZERO
	touch_targets.clear()


func _is_button_pressed(id: String) -> bool:
	for finger in touch_targets:
		if touch_targets[finger] == id:
			return true
	return false


func _get_safe_rect() -> Rect2:
	var viewport_size := get_viewport_rect().size
	if not (OS.get_name() in ["Android", "iOS"]):
		return Rect2(Vector2.ZERO, viewport_size)

	var window_size := Vector2(DisplayServer.window_get_size())
	if window_size.x <= 0.0 or window_size.y <= 0.0:
		return Rect2(Vector2.ZERO, viewport_size)

	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return Rect2(Vector2.ZERO, viewport_size)

	var win_pos := Vector2(DisplayServer.window_get_position())
	var scale_factor := viewport_size / window_size
	var safe_pos := (Vector2(safe.position) - win_pos) * scale_factor
	var safe_end := (Vector2(safe.end) - win_pos) * scale_factor

	# Защитные пределы на случай некорректных значений safe area на отдельных прошивках.
	var left := clampf(safe_pos.x, 0.0, viewport_size.x * 0.25)
	var top := clampf(safe_pos.y, 0.0, viewport_size.y * 0.25)
	var right := clampf(safe_end.x, viewport_size.x * 0.75, viewport_size.x)
	var bottom := clampf(safe_end.y, viewport_size.y * 0.75, viewport_size.y)
	return Rect2(Vector2(left, top), Vector2(right - left, bottom - top))


func _clamp_center_to_rect(center: Vector2, half_size: Vector2, safe_rect: Rect2) -> Vector2:
	var min_pos := safe_rect.position + half_size + Vector2.ONE * SAFE_MARGIN
	var max_pos := safe_rect.end - half_size - Vector2.ONE * SAFE_MARGIN
	if min_pos.x > max_pos.x:
		center.x = safe_rect.get_center().x
	else:
		center.x = clampf(center.x, min_pos.x, max_pos.x)
	if min_pos.y > max_pos.y:
		center.y = safe_rect.get_center().y
	else:
		center.y = clampf(center.y, min_pos.y, max_pos.y)
	return center


func _joystick_radius(safe_rect: Rect2) -> float:
	return clampf(safe_rect.size.y * 0.105, 72.0, 128.0)


func _joystick_draw_size(radius: float) -> Vector2:
	var tex_size := JOYSTICK_BASE_TEXTURE.get_size()
	var max_side := maxf(tex_size.x, tex_size.y)
	var scale_factor := (radius * JOYSTICK_DRAW_MULT) / max_side
	return tex_size * scale_factor


func _joystick_center(safe_rect: Rect2, radius: float) -> Vector2:
	var raw_center := safe_rect.position + Vector2(
		safe_rect.size.x * JOYSTICK_ANCHOR.x,
		safe_rect.size.y * JOYSTICK_ANCHOR.y
	)
	var half_size := _joystick_draw_size(radius) * 0.5
	return _clamp_center_to_rect(raw_center, half_size, safe_rect)


func _button_draw_size(button: Dictionary, radius: float) -> Vector2:
	var texture: Texture2D = button["texture"]
	var tex_size := texture.get_size()
	var max_side := maxf(tex_size.x, tex_size.y)
	var target_side := radius * float(button["size_mult"])
	return tex_size * (target_side / max_side)


func _button_hit_radius(button: Dictionary, _safe_rect: Rect2, radius: float) -> float:
	var draw_size := _button_draw_size(button, radius)
	return maxf(draw_size.x, draw_size.y) * 0.5 * button_hit_scale


func _button_center(button: Dictionary, safe_rect: Rect2, radius: float) -> Vector2:
	var id: String = button["id"]
	var anchor: Vector2 = BUTTON_ANCHORS.get(id, Vector2.ZERO)
	var raw_center := safe_rect.position + Vector2(
		safe_rect.size.x * anchor.x,
		safe_rect.size.y * anchor.y
	)
	var half_size := _button_draw_size(button, radius) * 0.5
	return _clamp_center_to_rect(raw_center, half_size, safe_rect)


func _draw() -> void:
	if not is_mobile or not visible:
		return

	var safe_rect := _get_safe_rect()
	var radius := _joystick_radius(safe_rect)

	# Основание и ручка джойстика с пропорциональным масштабом.
	var joystick_center := _joystick_center(safe_rect, radius)
	var joystick_active := joystick_finger != -1
	var joystick_alpha := pressed_opacity if joystick_active else idle_opacity
	var joystick_color := Color(1.0, 1.0, 1.0, joystick_alpha)

	var base_size := _joystick_draw_size(radius)
	var base_scale := base_size.x / JOYSTICK_BASE_TEXTURE.get_width()
	draw_texture_rect(
		JOYSTICK_BASE_TEXTURE,
		Rect2(joystick_center - base_size * 0.5, base_size),
		false,
		joystick_color
	)

	var handle_center := joystick_center + joystick_value * radius
	var handle_size := JOYSTICK_HANDLE_TEXTURE.get_size() * base_scale
	draw_texture_rect(
		JOYSTICK_HANDLE_TEXTURE,
		Rect2(handle_center - handle_size * 0.5, handle_size),
		false,
		joystick_color
	)

	# Кнопки управления с откликом на нажатие.
	for button in BUTTONS:
		var id: String = button["id"]
		var texture: Texture2D = button["texture"]
		var center := _button_center(button, safe_rect, radius)
		var base_btn_size := _button_draw_size(button, radius)
		var is_pressed := _is_button_pressed(id)

		if is_pressed:
			var ring_radius := maxf(base_btn_size.x, base_btn_size.y) * 0.52
			draw_arc(center, ring_radius, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.35), 3.0, true)

		var draw_size := base_btn_size * (pressed_scale if is_pressed else 1.0)
		var color := Color(1.0, 1.0, 1.0, pressed_opacity if is_pressed else idle_opacity)
		draw_texture_rect(
			texture,
			Rect2(center - draw_size * 0.5, draw_size),
			false,
			color
		)
