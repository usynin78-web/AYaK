extends Control

const SLOT_SCENE = preload("res://UI/invetory/inventory_slot.tscn")
const CAKE_SCENE = preload("res://UI/HP/cake.tscn")
const CAKE_ITEM = preload("res://UI/invetory/item/cake_item.tres")

# Именованные расстояния вместо набора случайных координат.
const DROP_SIDE_DISTANCE: float = 105.0
const DROP_VERTICAL_DISTANCE: float = 85.0
const DROP_CANDIDATE_OFFSETS: Array[Vector2] = [
	Vector2(DROP_SIDE_DISTANCE, 0),
	Vector2(-DROP_SIDE_DISTANCE, 0),
	Vector2(0, DROP_VERTICAL_DISTANCE),
	Vector2(0, -DROP_VERTICAL_DISTANCE)
]

@onready var grid: GridContainer = $Panel/ScrollContainer/GridContainer

@export var inventory_size: int = 15
@export var columns: int = 5

# Список созданных ячеек.
var slots: Array[Button] = []

# Меню действий выбранного предмета.
var action_menu: VBoxContainer
var selected_slot_index: int = -1
# Индекс ячейки, которой управляет крестовина.
var gamepad_slot_index: int = 0
# Слот, предмет из которого переносится геймпадом; -1, если перенос не идёт.
var move_source_index: int = -1

# Экранные подсказки, которые открываются ПКМ по Кирчику при наличии торта.
var player_cake_prompts: VBoxContainer
var player_cake_prompts_open := false
var player_cake_prompt_tween: Tween


func _ready() -> void:
	# Группа нужна, чтобы предметы в мире могли найти инвентарь.
	add_to_group("inventory")

	hide()
	grid.columns = columns
	# Empty inventory background passes drag events to this full-screen drop target.
	$Panel.mouse_filter = Control.MOUSE_FILTER_PASS
	$Panel/ScrollContainer.mouse_filter = Control.MOUSE_FILTER_PASS
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	_create_action_menu()
	_create_slots()
	_create_player_cake_prompts()
	visibility_changed.connect(_on_visibility_changed)

	if CheckpointManager.has_inventory_state:
		# Возвращаем предметы, которые были в инвентаре до перезагрузки сцены.
		_restore_state()
	# При первом запуске инвентарь остаётся пустым.


func _process(delta: float) -> void:
	# Start (и клавиша I) открывает и закрывает инвентарь.
	# Фокус на слот при открытии ставит _on_visibility_changed().
	if Input.is_action_just_pressed("inventory_toggle"):
		visible = not visible
		_hide_action_menu()
		_set_player_cake_prompts_open(false)

	# Пока подсказки открыты, мобильные кнопки E/F проверяются в _process:
	# Input.action_press() из сенсорного UI не создаёт обычный InputEventKey.
	if player_cake_prompts_open:
		if Input.is_action_just_pressed("interact"):
			_eat_inventory_cake_from_player_prompt()
		elif Input.is_action_just_pressed("drop_inventory_item"):
			_drop_inventory_cake_from_player_prompt()

	# Close the world prompt when the last cake leaves the inventory.
	if player_cake_prompts_open and not _inventory_has_cake():
		_set_player_cake_prompts_open(false)

	if player_cake_prompts_open:
		_position_player_cake_prompts(delta)


# Инвентарь открылся — ставим фокус на слот. Закрылся — убираем меню действий.
func _on_visibility_changed() -> void:
	if visible:
		# Откладываем: фокус надёжно берётся, когда узлы уже видимы в дереве.
		_focus_first_available_slot.call_deferred()
	else:
		_cancel_gamepad_move()
		_hide_action_menu()


# Фокус на первый непустой слот; если инвентарь пуст — на первый слот.
func _focus_first_available_slot() -> void:
	if not visible or slots.is_empty():
		return

	gamepad_slot_index = 0
	for slot in slots:
		if slot.item != null:
			gamepad_slot_index = slot.slot_index
			break

	_focus_cursor_slot()


# Фокус на слот, которым сейчас управляет крестовина.
func _focus_cursor_slot() -> void:
	if gamepad_slot_index < 0 or gamepad_slot_index >= slots.size():
		return
	slots[gamepad_slot_index].grab_focus()


# Геймпад в открытом инвентаре: крестовина, A и B. Возвращает true, если событие
# использовано. Левый стик не двигает выбор: его события гасятся, чтобы встроенная
# навигация фокуса Control не реагировала на ui_left/ui_right/ui_up/ui_down со стика.
# Движение персонажа читает стик через Input, поэтому на него это не влияет.
# Select обрабатывается как Esc (действие ui_cancel), см. handle_cancel().
func _handle_gamepad_input(event: InputEvent) -> bool:
	var motion_event := event as InputEventJoypadMotion
	if motion_event != null:
		return motion_event.axis == JOY_AXIS_LEFT_X or motion_event.axis == JOY_AXIS_LEFT_Y

	var button_event := event as InputEventJoypadButton
	if button_event == null or not button_event.pressed:
		return false

	match button_event.button_index:
		JOY_BUTTON_DPAD_UP:
			_gamepad_move(Vector2i.UP)
		JOY_BUTTON_DPAD_DOWN:
			_gamepad_move(Vector2i.DOWN)
		JOY_BUTTON_DPAD_LEFT:
			_gamepad_move(Vector2i.LEFT)
		JOY_BUTTON_DPAD_RIGHT:
			_gamepad_move(Vector2i.RIGHT)
		JOY_BUTTON_A:
			_gamepad_accept()
		JOY_BUTTON_B:
			_gamepad_back()
		_:
			return false

	return true


# Крестовина: по слотам сетки или, если открыто меню действий, по его пунктам.
func _gamepad_move(direction: Vector2i) -> void:
	if _menu_has_focus():
		var items := action_menu.get_children()
		var current := items.find(get_viewport().gui_get_focus_owner())
		var target := clampi(current + direction.y, 0, items.size() - 1)
		(items[target] as Control).grab_focus()
		return

	gamepad_slot_index = _next_slot_index(gamepad_slot_index, direction)
	_focus_cursor_slot()


# Соседний слот в сетке. На краях выбор остаётся на месте, без перехода на другую строку.
func _next_slot_index(index: int, direction: Vector2i) -> int:
	var column_count := maxi(columns, 1)
	var target_column := index % column_count + direction.x
	var target := index + direction.x + direction.y * column_count
	if target_column < 0 or target_column >= column_count:
		return index
	if target < 0 or target >= slots.size():
		return index
	return target


# A: подтверждает сфокусированный пункт меню, иначе выбирает слот и открывает меню.
func _gamepad_accept() -> void:
	if move_source_index >= 0:
		_finish_gamepad_move()
	elif _menu_has_focus():
		(get_viewport().gui_get_focus_owner() as Button).pressed.emit()
	else:
		_on_slot_pressed(gamepad_slot_index)


# B: закрывает меню действий, а если оно закрыто — сам инвентарь.
func _gamepad_back() -> void:
	if move_source_index >= 0:
		_cancel_gamepad_move()
		_focus_cursor_slot()
	elif action_menu.visible:
		_hide_action_menu()
		_focus_cursor_slot()
	else:
		hide()


# Esc и Select (оба — действие ui_cancel) закрывают открытый инвентарь.
# Возвращает true, если нажатие использовано, чтобы main.gd не вышел в меню.
func handle_cancel() -> bool:
	if not visible:
		return false
	hide()
	return true


# Пункт «Переместить»: предмет выбранного слота берётся в руку, крестовина выбирает
# слот назначения, A кладёт предмет (занятый слот меняется местами), B отменяет.
func _start_gamepad_move() -> void:
	var slot := _get_selected_slot()
	if slot == null:
		return

	move_source_index = slot.slot_index
	gamepad_slot_index = move_source_index
	slot.modulate = Color(1.0, 1.0, 1.0, 0.45)
	_hide_action_menu()
	_focus_cursor_slot()


func _finish_gamepad_move() -> void:
	var from_index := move_source_index
	_cancel_gamepad_move()
	move_item(from_index, gamepad_slot_index)
	_focus_cursor_slot()


# Сбрасывает перенос и возвращает слоту обычный вид.
func _cancel_gamepad_move() -> void:
	if move_source_index >= 0 and move_source_index < slots.size():
		slots[move_source_index].modulate = Color.WHITE
	move_source_index = -1


# Находится ли фокус геймпада внутри открытого меню действий.
func _menu_has_focus() -> bool:
	if not action_menu.visible:
		return false
	var focused := get_viewport().gui_get_focus_owner()
	return focused is Button and action_menu.is_ancestor_of(focused)


# Создаёт ячейки инвентаря.
func _create_slots() -> void:
	for i in range(inventory_size):
		var slot = SLOT_SCENE.instantiate()
		grid.add_child(slot)
		slot.setup(i)
		slot.item_dropped.connect(_on_slot_item_dropped)
		slot.item_hovered.connect(_on_slot_item_hovered)
		slot.item_drag_started.connect(_on_slot_item_drag_started)
		slot.pressed.connect(_on_slot_pressed.bind(i))
		slots.append(slot)


# Создаёт вертикальные подсказки действий в стиле подсказок торта в мире.
func _create_action_menu() -> void:
	action_menu = VBoxContainer.new()
	action_menu.name = "ItemActionMenu"
	action_menu.add_theme_constant_override("separation", 6)
	action_menu.z_index = 100
	add_child(action_menu)

	# В меню инвентаря оставляем только текст действий, без декоративных картинок клавиш.
	var eat_button := _create_action_prompt("Съесть")
	var drop_button := _create_action_prompt("Выбросить")
	# Теперь действие выбирается кликом по кнопке, а не запоминанием клавиши.
	var move_button := _create_action_prompt("Переместить")
	eat_button.pressed.connect(_eat_inventory_cake)
	drop_button.pressed.connect(_drop_inventory_cake)
	move_button.pressed.connect(_start_gamepad_move)
	action_menu.add_child(eat_button)
	action_menu.add_child(drop_button)
	action_menu.add_child(move_button)
	action_menu.hide()


# Собирает строку подсказки из иконки клавиши и текста.
func _create_action_prompt(action_text: String) -> Button:
	var button := Button.new()
	button.text = tr(action_text)
	button.custom_minimum_size = Vector2(250, 75)
	button.add_theme_font_override(
		"font",
		preload("res://font/Neucha forayak/Neucha-Regular.ttf")
	)
	button.add_theme_font_size_override("font_size", 36)
	return button


# Наведение на заполненную ячейку показывает меню её действий.
# Создаёт текстовые подсказки для действий с тортом рядом с Киром.
func _create_player_cake_prompts() -> void:
	player_cake_prompts = VBoxContainer.new()
	player_cake_prompts.name = "PlayerCakePrompts"
	player_cake_prompts.add_theme_constant_override("separation", 4)
	player_cake_prompts.z_index = 120
	# Inventory is hidden by default. Keep the world prompt as a sibling of
	# Inventory under the visible UI CanvasLayer so it can render independently.
	get_parent().add_child.call_deferred(player_cake_prompts)

	player_cake_prompts.add_child(_create_player_cake_prompt(
		preload("res://Gameplay object button/Ebutton.svg"),
		"Съесть"
	))
	player_cake_prompts.add_child(_create_player_cake_prompt(
		preload("res://Gameplay object button/Fbutton.svg"),
		"Выбросить"
	))

	player_cake_prompts.hide()


# Собирает подсказку в том же стиле, что и взаимодействие с тортом в мире.
func _create_player_cake_prompt(icon_texture: Texture2D, action_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var icon := TextureRect.new()
	icon.texture = icon_texture
	icon.custom_minimum_size = Vector2(70, 70)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)

	var label := Label.new()
	label.text = tr(action_text)
	label.add_theme_font_override(
		"font",
		preload("res://font/Neucha forayak/Neucha-Regular.ttf")
	)
	label.add_theme_font_size_override("font_size", 48)
	row.add_child(label)

	return row


func _is_over_inventory_ui(viewport_position: Vector2) -> bool:
	if $Panel.get_global_rect().has_point(viewport_position):
		return true
	return action_menu.visible and action_menu.get_global_rect().has_point(viewport_position)


# ПКМ по Кирчику открывает подсказки, если в инвентаре есть торт.
func _input(event: InputEvent) -> void:
	# Геймпад в открытом инвентаре. Событие поглощается, чтобы встроенная
	# навигация фокуса не обработала его второй раз.
	if visible and _handle_gamepad_input(event):
		get_viewport().set_input_as_handled()
		return

	# Close the inventory on general input while preserving clicks on its UI.
	if visible:
		if event is InputEventKey and event.pressed and not event.echo:
			# Esc закрывает инвентарь через handle_cancel(), как и Select.
			if not InputMap.event_is_action(event, "inventory_toggle") \
					and not InputMap.event_is_action(event, "ui_cancel"):
				hide()
				_hide_action_menu()
				_set_player_cake_prompts_open(false)
		elif event is InputEventMouseButton and event.pressed:
			if not _is_over_inventory_ui(event.position) and not get_viewport().gui_is_dragging():
				hide()
				_hide_action_menu()
				_set_player_cake_prompts_open(false)

	# Пока подсказки возле игрока открыты, E съедает торт, F выбрасывает.
	if player_cake_prompts_open and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E:
			_eat_inventory_cake_from_player_prompt()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F:
			_drop_inventory_cake_from_player_prompt()
			get_viewport().set_input_as_handled()
		return

	# F на мобильной кнопке вызывает то же выбрасывание предмета из подсказки.
	if player_cake_prompts_open and Input.is_action_just_pressed("drop_inventory_item"):
		_drop_inventory_cake_from_player_prompt()
		get_viewport().set_input_as_handled()




# Вызывается C3, когда ПКМ попал непосредственно по рисунку игрока.
# Показывает подсказки только если торт действительно есть в инвентаре.
func toggle_player_cake_prompts() -> void:
	if visible or not _inventory_has_cake():
		return

	_set_player_cake_prompts_open(not player_cake_prompts_open)


# Плавно показывает или скрывает подсказки, отменяя незавершённый переход.
func _set_player_cake_prompts_open(open: bool) -> void:
	if player_cake_prompts == null:
		return

	player_cake_prompts_open = open
	if player_cake_prompt_tween != null and player_cake_prompt_tween.is_running():
		player_cake_prompt_tween.kill()

	if open:
		_position_player_cake_prompts()
		player_cake_prompts.pivot_offset = player_cake_prompts.get_combined_minimum_size() / 2.0
		player_cake_prompts.modulate = Color(1, 1, 1, 0)
		player_cake_prompts.scale = Vector2(0.94, 0.94)
		player_cake_prompts.show()

		player_cake_prompt_tween = create_tween().set_parallel(true)
		player_cake_prompt_tween.tween_property(
			player_cake_prompts, "modulate", Color.WHITE, 0.16
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		player_cake_prompt_tween.tween_property(
			player_cake_prompts, "scale", Vector2.ONE, 0.2
		).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		if not player_cake_prompts.visible:
			return
		player_cake_prompt_tween = create_tween().set_parallel(true)
		player_cake_prompt_tween.tween_property(
			player_cake_prompts, "modulate", Color(1, 1, 1, 0), 0.12
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		player_cake_prompt_tween.tween_property(
			player_cake_prompts, "scale", Vector2(0.96, 0.96), 0.12
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		player_cake_prompt_tween.chain().tween_callback(player_cake_prompts.hide)


# Размещает подсказки рядом с границей видимого спрайта, не поверх персонажа.
func _position_player_cake_prompts(delta: float = 0.0) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or player_cake_prompts == null:
		return

	var visible_sprite: Sprite2D
	for sprite_name in ["c3f", "c3b", "c3l", "c3r"]:
		var candidate := player.get_node_or_null(sprite_name) as Sprite2D
		if candidate != null and candidate.is_visible_in_tree() and candidate.texture != null:
			visible_sprite = candidate
			break
	if visible_sprite == null:
		return

	var sprite_rect := visible_sprite.get_rect()
	var sprite_transform := visible_sprite.get_global_transform_with_canvas()
	var top_left := sprite_transform * sprite_rect.position
	var top_right := sprite_transform * Vector2(sprite_rect.end.x, sprite_rect.position.y)
	var bottom_left := sprite_transform * Vector2(sprite_rect.position.x, sprite_rect.end.y)
	var bottom_right := sprite_transform * sprite_rect.end
	var left_edge := minf(minf(top_left.x, top_right.x), minf(bottom_left.x, bottom_right.x))
	var right_edge := maxf(maxf(top_left.x, top_right.x), maxf(bottom_left.x, bottom_right.x))
	var top_edge := minf(minf(top_left.y, top_right.y), minf(bottom_left.y, bottom_right.y))

	var viewport_size := get_viewport_rect().size
	var prompt_size := player_cake_prompts.get_combined_minimum_size()
	var prompt_position := Vector2(right_edge + 18.0, top_edge)
	if prompt_position.x + prompt_size.x > viewport_size.x - 12.0:
		prompt_position.x = left_edge - prompt_size.x - 18.0

	prompt_position.x = clampf(prompt_position.x, 12.0, maxf(12.0, viewport_size.x - prompt_size.x - 12.0))
	prompt_position.y = clampf(top_edge, 12.0, maxf(12.0, viewport_size.y - prompt_size.y - 12.0))
	if delta > 0.0:
		var follow_weight := 1.0 - exp(-delta * 18.0)
		player_cake_prompts.position = player_cake_prompts.position.lerp(prompt_position, follow_weight)
	else:
		player_cake_prompts.position = prompt_position


func _inventory_has_cake() -> bool:
	for slot in slots:
		if slot.item != null and slot.item.item_id == "cake":
			return true
	return false


# Находит ячейку с тортом для действия из подсказок возле игрока.
func _get_cake_slot() -> Button:
	for slot in slots:
		if slot.item != null and slot.item.item_id == "cake":
			return slot
	return null


func _eat_inventory_cake_from_player_prompt() -> void:
	selected_slot_index = _get_cake_slot().slot_index if _get_cake_slot() != null else -1
	_eat_inventory_cake()


func _drop_inventory_cake_from_player_prompt() -> void:
	selected_slot_index = _get_cake_slot().slot_index if _get_cake_slot() != null else -1
	_drop_inventory_cake()


# Нажатие на слот: в режиме переноса выбирает место назначения,
# иначе открывает меню действий предмета (мышь, клавиатура или A геймпада).
func _on_slot_pressed(slot_index: int) -> void:
	gamepad_slot_index = slot_index

	if move_source_index >= 0:
		var from_index := move_source_index
		_cancel_gamepad_move()
		move_item(from_index, slot_index)
		_hide_action_menu()
		gamepad_slot_index = slot_index
		_focus_cursor_slot()
		return

	_on_slot_item_hovered(slot_index)
	# После A переводим фокус на первое действие предмета.
	if action_menu.visible and action_menu.get_child_count() > 0:
		action_menu.get_child(0).grab_focus()


func _on_slot_item_drag_started(_slot_index: int) -> void:
	_cancel_gamepad_move()
	_hide_action_menu()


func _on_slot_item_hovered(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= slots.size() or slots[slot_index].item == null:
		_hide_action_menu()
		return

	selected_slot_index = slot_index
	var slot: Control = slots[slot_index]
	action_menu.position = slot.get_global_position() + Vector2(slot.size.x + 10, 0)
	action_menu.show()
	# Открытое меню действий доступно для навигации геймпадом.
	for child in action_menu.get_children():
		if child is Control:
			child.focus_mode = Control.FOCUS_ALL


func _hide_action_menu() -> void:
	if action_menu != null:
		action_menu.hide()
	selected_slot_index = -1


# Съедает один торт из выбранной ячейки, восстанавливая HP и мотивацию.
func _eat_inventory_cake() -> void:
	var slot: Button = _get_selected_slot()
	if slot == null or slot.item.item_id != "cake":
		return

	var player: Node = get_tree().get_first_node_in_group("player")
	if player == null:
		return

	var health: Node = player.get_node_or_null("HealthComponent")
	if health == null or health.current_health >= health.max_health:
		return

	health.heal(25)

	var motivation: Node = player.get_node_or_null("MotivationComponent")
	if motivation != null and motivation.has_method("change_motivation"):
		motivation.change_motivation(15)

	_consume_one_from_slot(slot)


# Выбрасывает один торт рядом с игроком, создавая объект торта из игровой сцены.
func _drop_inventory_cake() -> void:
	var slot: Button = _get_selected_slot()
	if slot == null or slot.item.item_id != "cake":
		return

	var player: Node2D = get_tree().get_first_node_in_group("player") as Node2D
	var world: Node = get_tree().current_scene
	if player == null or world == null:
		return

	var cake: Node2D = CAKE_SCENE.instantiate() as Node2D
	if cake == null:
		return

	# Группа назначается до add_child(), чтобы _ready() сразу видел,
	# что это выброшенный предмет, а не обычный торт из сцены.
	cake.add_to_group("dropped_cake")
	world.add_child(cake)

	# Ищем свободное место рядом с физической формой игрока.
	# Если безопасной точки нет, предмет и содержимое инвентаря не меняются.
	var drop_position := _find_safe_cake_position(player, cake)
	if drop_position == Vector2.INF:
		cake.queue_free()
		push_warning("Не найдено безопасное место для выбрасывания торта.")
		return

	cake.global_position = drop_position

	# Коллизия сразу остаётся в безопасной точке, а вниз анимируется только картинка.
	# Поэтому это визуальное «падение», а не физическое движение объекта.
	var cake_sprite := cake.get_node_or_null("Sprite2D") as Sprite2D
	if cake_sprite != null:
		cake_sprite.position = Vector2(0, -45)
		var drop_tween := cake.create_tween()
		drop_tween.tween_property(cake_sprite, "position", Vector2.ZERO, 0.25) \
			.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

	CheckpointManager.register_dropped_cake(drop_position)
	_consume_one_from_slot(slot)


# Ищет свободную позицию, проверяя реальную CollisionShape2D торта.
# Возвращает Vector2.INF, если все кандидаты заняты.
func _find_safe_cake_position(player: Node2D, cake: Node2D) -> Vector2:
	var player_shape := player.get_node_or_null("CollisionShape2D") as CollisionShape2D
	var cake_shape := cake.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if player_shape == null or cake_shape == null or cake_shape.shape == null:
		push_warning("Не найдена CollisionShape2D игрока или торта.")
		return Vector2.INF

	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = cake_shape.shape
	# Проверяем пересечение со слоями игрока и геометрии комнаты.
	query.collision_mask = 9
	query.exclude = [player.get_rid(), cake.get_rid()]

	var space := get_viewport().get_world_2d().direct_space_state
	for offset in DROP_CANDIDATE_OFFSETS:
		var cake_origin: Vector2 = player_shape.global_position + offset
		cake.global_position = cake_origin
		query.transform = cake_shape.global_transform

		if space.intersect_shape(query, 1).is_empty():
			return cake_origin

	return Vector2.INF


# Возвращает выбранную ячейку, если в ней ещё есть предмет.
func _get_selected_slot() -> Button:
	if selected_slot_index < 0 or selected_slot_index >= slots.size():
		return null

	var slot: Button = slots[selected_slot_index]
	if slot.item == null:
		return null
	return slot


# Уменьшает стопку на один предмет либо очищает ячейку, затем сохраняет инвентарь.
func _consume_one_from_slot(slot: Button) -> void:
	if slot.item_count > 1:
		slot.set_item(slot.item, slot.item_count - 1)
	else:
		slot.clear_slot()

	_save_state()
	_hide_action_menu()

	# Меню закрылось вместе с сфокусированной кнопкой: возвращаем фокус на слот.
	if visible:
		gamepad_slot_index = slot.slot_index
		_focus_cursor_slot()


# Проверяет, поместится ли предмет в инвентарь.
func has_space_for(item: ItemData, amount: int = 1) -> bool:
	if item == null or amount <= 0:
		return false

	var stack_size: int = item.max_stack if item.stackable else 1
	var left: int = amount

	for slot in slots:
		if slot.item == null:
			left -= stack_size
		elif item.stackable and slot.item == item:
			left -= item.max_stack - slot.item_count

		if left <= 0:
			return true

	return false


# Добавляет предмет в инвентарь. Каждый нестакающийся предмет занимает одну ячейку.
func add_item(item: ItemData, amount: int = 1) -> bool:
	if not has_space_for(item, amount):
		return false

	var left: int = amount

	# Сначала докладываем в уже существующие стопки.
	if item.stackable:
		for slot in slots:
			if left <= 0:
				break

			if slot.item == item and slot.item_count < item.max_stack:
				var added: int = mini(item.max_stack - slot.item_count, left)
				slot.set_item(item, slot.item_count + added)
				left -= added

	# Остаток раскладываем по пустым ячейкам.
	var stack_size: int = item.max_stack if item.stackable else 1

	for slot in slots:
		if left <= 0:
			break

		if slot.item == null:
			var placed: int = mini(stack_size, left)
			slot.set_item(item, placed)
			left -= placed

	_save_state()
	return true


# Перемещает предмет между ячейками. Если целевая занята — предметы меняются местами.
func move_item(from_index: int, to_index: int) -> void:
	if from_index == to_index:
		return
	if from_index < 0 or from_index >= slots.size():
		return
	if to_index < 0 or to_index >= slots.size():
		return

	var from_slot: Button = slots[from_index]
	var to_slot: Button = slots[to_index]
	if from_slot.item == null:
		return

	# Одинаковые стакающиеся предметы объединяем в одну стопку.
	if from_slot.item.stackable and to_slot.item == from_slot.item:
		var free: int = to_slot.item.max_stack - to_slot.item_count
		if free > 0:
			var moved: int = mini(free, from_slot.item_count)
			var rest: int = from_slot.item_count - moved
			to_slot.set_item(to_slot.item, to_slot.item_count + moved)
			if rest > 0:
				from_slot.set_item(from_slot.item, rest)
			else:
				from_slot.clear_slot()
			_save_state()
			return

	# Обычное перемещение или обмен местами.
	var moving_item: ItemData = from_slot.item
	var moving_count: int = from_slot.item_count
	if to_slot.item == null:
		from_slot.clear_slot()
	else:
		from_slot.set_item(to_slot.item, to_slot.item_count)
	to_slot.set_item(moving_item, moving_count)
	_save_state()


# Внешняя область инвентаря принимает торт как выбрасывание в мир.
func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if not visible or not data is Dictionary or data.get("type", "") != "inventory_slot":
		return false

	var from_index := int(data.get("from", -1))
	if from_index < 0 or from_index >= slots.size():
		return false

	var source_slot: Button = slots[from_index]
	if source_slot.item == null or source_slot.item.item_id != "cake":
		return false

	# Convert the root-local drag position and each cell through their actual
	# canvas transforms so slots continue to accept ordinary inventory moves.
	var pointer_viewport := get_global_transform_with_canvas() * at_position
	for slot in slots:
		if not slot.is_visible_in_tree():
			continue
		var slot_local := slot.get_global_transform_with_canvas().affine_inverse() * pointer_viewport
		if Rect2(Vector2.ZERO, slot.size).has_point(slot_local):
			return false

	return true


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not data is Dictionary:
		return

	var from_index := int(data.get("from", -1))
	if from_index < 0 or from_index >= slots.size():
		return

	_hide_action_menu()
	selected_slot_index = from_index
	_drop_inventory_cake()


# Игрок перетащил предмет из одной ячейки в другую.
func _on_slot_item_dropped(from_index: int, to_index: int) -> void:
	_hide_action_menu()
	move_item(from_index, to_index)


# Запоминает содержимое инвентаря, чтобы оно пережило перезагрузку сцены.
func _save_state() -> void:
	var data: Array = []
	for slot in slots:
		if slot.item == null or slot.item.resource_path.is_empty():
			continue
		data.append({
			"slot": slot.slot_index,
			"item": slot.item.resource_path,
			"count": slot.item_count
		})
	CheckpointManager.inventory_items = data
	CheckpointManager.has_inventory_state = true


# Восстанавливает содержимое инвентаря из сохранённых данных.
func _restore_state() -> void:
	for entry in CheckpointManager.inventory_items:
		var index: int = int(entry.get("slot", -1))
		var path: String = str(entry.get("item", ""))
		var count: int = int(entry.get("count", 1))
		if index < 0 or index >= slots.size():
			continue
		if not ResourceLoader.exists(path):
			continue
		var item := load(path) as ItemData
		if item != null:
			slots[index].set_item(item, count)
