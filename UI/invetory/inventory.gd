extends Control

const SLOT_SCENE = preload("res://UI/invetory/inventory_slot.tscn")
const WORLD_ITEM_SCENE = preload("res://UI/invetory/item/world_inventory_item.tscn")

# Именованные расстояния вместо набора случайных координат.
const DROP_SIDE_DISTANCE: float = 105.0
const DROP_VERTICAL_DISTANCE: float = 85.0
const DROP_CANDIDATE_OFFSETS: Array[Vector2] = [
	Vector2(DROP_SIDE_DISTANCE, 0),
	Vector2(-DROP_SIDE_DISTANCE, 0),
	Vector2(0, DROP_VERTICAL_DISTANCE),
	Vector2(0, -DROP_VERTICAL_DISTANCE)
]

# Результаты _plan_move(): перемещение невозможно / обычное перемещение.
# Неотрицательное значение — индекс предмета, с которым нужно поменяться местами.
const PLAN_IMPOSSIBLE := -2
const PLAN_MOVE := -1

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
# Ячейка, на которой сейчас нарисована рамка «куда ляжет предмет» при переносе.
var ghost_slot_index: int = -1
# Поворот хранится отдельно для каждого предмета, а не в общем ItemData resource.
var rotated_origins: Dictionary = {}

# Экранные подсказки, которые открываются ПКМ по Кирчику при наличии торта.
var player_item_prompts: VBoxContainer
var player_item_prompts_open := false
var player_item_prompt_tween: Tween


func _ready() -> void:
	# Группа нужна, чтобы предметы в мире могли найти инвентарь.
	add_to_group("inventory")

	hide()
	grid.columns = columns
	# Чуть увеличиваем промежутки, чтобы слоты не слипались визуально.
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	# Empty inventory background passes drag events to this full-screen drop target.
	# У панели инвентаря прозрачная заливка: видны только слоты и предметы.
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0, 0, 0, 0)
	panel_style.border_color = Color(0, 0, 0, 0)
	panel_style.set_border_width_all(0)
	$Panel.add_theme_stylebox_override("panel", panel_style)
	$Panel.mouse_filter = Control.MOUSE_FILTER_PASS
	$Panel/ScrollContainer.mouse_filter = Control.MOUSE_FILTER_PASS
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	_create_action_menu()
	_create_slots()
	_create_player_item_prompts()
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
		_set_player_item_prompts_open(false)

	# Пока подсказки открыты, мобильные кнопки E/F проверяются в _process:
	# Input.action_press() из сенсорного UI не создаёт обычный InputEventKey.
	if player_item_prompts_open:
		if Input.is_action_just_pressed("interact"):
			_use_inventory_item_from_player_prompt()
		elif Input.is_action_just_pressed("drop_inventory_item"):
			_drop_inventory_item_from_player_prompt()

	# Close the world prompt when the last item leaves the inventory.
	if player_item_prompts_open and not _inventory_has_item():
		_set_player_item_prompts_open(false)

	if player_item_prompts_open:
		_position_player_item_prompts(delta)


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
		JOY_BUTTON_X:
			_rotate_selected_item()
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
	_update_move_ghost()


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
	_update_move_ghost()


func _finish_gamepad_move() -> void:
	var from_index := move_source_index
	_cancel_gamepad_move()
	move_item(from_index, gamepad_slot_index)
	_focus_cursor_slot()


# Сбрасывает перенос и возвращает слоту обычный вид.
func _cancel_gamepad_move() -> void:
	_clear_move_ghost()
	if move_source_index >= 0 and move_source_index < slots.size():
		slots[move_source_index].modulate = Color.WHITE
	move_source_index = -1


# Рамка размером с переносимый предмет на ячейке курсора:
# зелёная — предмет ляжет сюда, красная — не поместится.
func _update_move_ghost() -> void:
	_clear_move_ghost()
	if move_source_index < 0 or move_source_index >= slots.size():
		return
	var moving: ItemData = slots[move_source_index].item
	if moving == null or gamepad_slot_index < 0 or gamepad_slot_index >= slots.size():
		return

	var dest := _resolve_origin(gamepad_slot_index)
	var possible: bool = _can_merge(move_source_index, dest) \
		or _plan_move(move_source_index, gamepad_slot_index) != PLAN_IMPOSSIBLE
	var color := Color(0.3, 1.0, 0.3) if possible else Color(1.0, 0.3, 0.3)
	slots[gamepad_slot_index].show_frame(_get_item_cells(move_source_index), color)
	ghost_slot_index = gamepad_slot_index


func _clear_move_ghost() -> void:
	if ghost_slot_index >= 0 and ghost_slot_index < slots.size():
		slots[ghost_slot_index].hide_frame()
	ghost_slot_index = -1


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
		slot.item_double_clicked.connect(_on_slot_double_clicked)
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
	var inspect_button := _create_action_prompt("Осмотреть")
	var use_button := _create_action_prompt("Использовать")
	var drop_button := _create_action_prompt("Выбросить")
	# Теперь действие выбирается кликом по кнопке, а не запоминанием клавиши.
	var move_button := _create_action_prompt("Переместить")
	inspect_button.pressed.connect(inspect_selected_item)
	use_button.pressed.connect(use_selected_item)
	drop_button.pressed.connect(_drop_inventory_item)
	move_button.pressed.connect(_start_gamepad_move)
	action_menu.add_child(inspect_button)
	action_menu.add_child(use_button)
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
func _create_player_item_prompts() -> void:
	player_item_prompts = VBoxContainer.new()
	player_item_prompts.name = "PlayerItemPrompts"
	player_item_prompts.add_theme_constant_override("separation", 4)
	player_item_prompts.z_index = 120
	# Inventory is hidden by default. Keep the world prompt as a sibling of
	# Inventory under the visible UI CanvasLayer so it can render independently.
	get_parent().add_child.call_deferred(player_item_prompts)

	player_item_prompts.add_child(_create_player_item_prompt(
		preload("res://Gameplay object button/Ebutton.svg"),
		"Использовать"
	))
	player_item_prompts.add_child(_create_player_item_prompt(
		preload("res://Gameplay object button/Fbutton.svg"),
		"Выбросить"
	))

	player_item_prompts.hide()


# Собирает подсказку в том же стиле, что и взаимодействие с тортом в мире.
func _create_player_item_prompt(icon_texture: Texture2D, action_text: String) -> HBoxContainer:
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
				_set_player_item_prompts_open(false)
		elif event is InputEventMouseButton and event.pressed:
			if not _is_over_inventory_ui(event.position) and not get_viewport().gui_is_dragging():
				hide()
				_hide_action_menu()
				_set_player_item_prompts_open(false)

	# Пока подсказки возле игрока открыты, E съедает торт, F выбрасывает.
	if player_item_prompts_open and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E:
			_use_inventory_item_from_player_prompt()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F:
			_drop_inventory_item_from_player_prompt()
			get_viewport().set_input_as_handled()
		return

	# F на мобильной кнопке вызывает то же выбрасывание предмета из подсказки.
	if player_item_prompts_open and Input.is_action_just_pressed("drop_inventory_item"):
		_drop_inventory_item_from_player_prompt()
		get_viewport().set_input_as_handled()




# Вызывается C3, когда ПКМ попал непосредственно по рисунку игрока.
# Показывает подсказки только если торт действительно есть в инвентаре.
func toggle_player_item_prompts() -> void:
	if visible or not _inventory_has_item():
		return

	_set_player_item_prompts_open(not player_item_prompts_open)


# Плавно показывает или скрывает подсказки, отменяя незавершённый переход.
func _set_player_item_prompts_open(open: bool) -> void:
	if player_item_prompts == null:
		return

	player_item_prompts_open = open
	if player_item_prompt_tween != null and player_item_prompt_tween.is_running():
		player_item_prompt_tween.kill()

	if open:
		_position_player_item_prompts()
		player_item_prompts.pivot_offset = player_item_prompts.get_combined_minimum_size() / 2.0
		player_item_prompts.modulate = Color(1, 1, 1, 0)
		player_item_prompts.scale = Vector2(0.94, 0.94)
		player_item_prompts.show()

		player_item_prompt_tween = create_tween().set_parallel(true)
		player_item_prompt_tween.tween_property(
			player_item_prompts, "modulate", Color.WHITE, 0.16
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		player_item_prompt_tween.tween_property(
			player_item_prompts, "scale", Vector2.ONE, 0.2
		).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		if not player_item_prompts.visible:
			return
		player_item_prompt_tween = create_tween().set_parallel(true)
		player_item_prompt_tween.tween_property(
			player_item_prompts, "modulate", Color(1, 1, 1, 0), 0.12
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		player_item_prompt_tween.tween_property(
			player_item_prompts, "scale", Vector2(0.96, 0.96), 0.12
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		player_item_prompt_tween.chain().tween_callback(player_item_prompts.hide)


# Размещает подсказки рядом с границей видимого спрайта, не поверх персонажа.
func _position_player_item_prompts(delta: float = 0.0) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or player_item_prompts == null:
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
	var prompt_size := player_item_prompts.get_combined_minimum_size()
	var prompt_position := Vector2(right_edge + 18.0, top_edge)
	if prompt_position.x + prompt_size.x > viewport_size.x - 12.0:
		prompt_position.x = left_edge - prompt_size.x - 18.0

	prompt_position.x = clampf(prompt_position.x, 12.0, maxf(12.0, viewport_size.x - prompt_size.x - 12.0))
	prompt_position.y = clampf(top_edge, 12.0, maxf(12.0, viewport_size.y - prompt_size.y - 12.0))
	if delta > 0.0:
		var follow_weight := 1.0 - exp(-delta * 18.0)
		player_item_prompts.position = player_item_prompts.position.lerp(prompt_position, follow_weight)
	else:
		player_item_prompts.position = prompt_position


func _inventory_has_item() -> bool:
	for slot in slots:
		if slot.item != null and slot.item.item_id == "cake":
			return true
	return false


# Находит ячейку с тортом для действия из подсказок возле игрока.
func _get_first_item_slot() -> Button:
	for slot in slots:
		if slot.item != null and slot.item.item_id == "cake":
			return slot
	return null


func _use_inventory_item_from_player_prompt() -> void:
	var slot := _get_first_item_slot()
	if slot == null or slot.item.behavior == null:
		return
	selected_slot_index = slot.slot_index
	use_selected_item()


func _drop_inventory_item_from_player_prompt() -> void:
	var slot := _get_first_item_slot()
	if slot == null:
		return
	selected_slot_index = slot.slot_index
	_drop_inventory_item()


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


func _on_slot_item_drag_started(source_index: int) -> void:
	_cancel_gamepad_move()
	_hide_action_menu()
	# Затемняем весь предмет: схваченной может быть и резервная ячейка.
	if source_index >= 0 and source_index < slots.size():
		slots[source_index].modulate = Color(1.0, 1.0, 1.0, 0.45)


# Когда перетаскивание закончилось (успешно или нет), возвращаем ячейкам обычный вид.
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		for slot in slots:
			if slot.slot_index != move_source_index:
				slot.modulate = Color.WHITE


func _on_slot_item_hovered(slot_index: int) -> void:
	# Резервная ячейка открывает меню всего предмета, а не своё собственное.
	var origin := _resolve_origin(slot_index)
	if origin < 0:
		_hide_action_menu()
		return
	# Рамка прежнего выбранного предмета снимается, само меню остаётся открытым.
	if selected_slot_index >= 0 and selected_slot_index != origin \
			and selected_slot_index != ghost_slot_index:
		slots[selected_slot_index].hide_frame()

	selected_slot_index = origin
	var slot: Button = slots[origin]
	var cells: Vector2i = _get_item_cells(origin)
	# Меню справа от всего предмета, рамка выделяет предмет целиком.
	action_menu.position = slot.get_global_position() + Vector2(slot.span_for(cells).x + 10, 0)
	action_menu.show()
	if ghost_slot_index != origin:
		slot.show_frame(cells, Color(1.0, 1.0, 1.0))
	# Открытое меню действий доступно для навигации геймпадом.
	for child in action_menu.get_children():
		if child is Control:
			child.focus_mode = Control.FOCUS_ALL


func _hide_action_menu() -> void:
	if action_menu != null:
		action_menu.hide()
	if selected_slot_index >= 0 and selected_slot_index < slots.size() \
			and selected_slot_index != ghost_slot_index:
		slots[selected_slot_index].hide_frame()
	selected_slot_index = -1


# Показывает текстовое описание выбранного предмета в отдельном окне.
func inspect_selected_item() -> void:
	var slot: Button = _get_selected_slot()
	if slot == null or slot.item == null:
		return

	var dialog := AcceptDialog.new()
	dialog.title = slot.item.item_name
	dialog.dialog_text = slot.item.description if not slot.item.description.is_empty() else "Описание отсутствует."
	dialog.dialog_text = tr(dialog.dialog_text)
	dialog.ok_button_text = "Закрыть"
	dialog.min_size = Vector2(420, 220)
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()


# Использует выбранный предмет через его ItemBehavior.
# Инвентарь не знает, какой эффект выполняется: он только вызывает поведение
# и расходует предмет, если use_item() успешно завершился и это разрешено ItemData.
func use_selected_item() -> void:
	var slot: Button = _get_selected_slot()
	if slot == null or slot.item == null:
		return

	var behavior: ItemBehavior = slot.item.behavior
	if behavior == null:
		return # У предмета нет действия «использовать».

	var player: Node = get_tree().get_first_node_in_group("player")
	if player == null:
		return

	# Поведение сообщает true, если действие удалось.
	# Расходование задаётся самим ресурсом ItemData, а не типом предмета.
	if behavior.use_item(player, slot.item):
		if slot.item.consume_on_use:
			_consume_one_from_slot(slot)
		else:
			_hide_action_menu()
			if visible:
				gamepad_slot_index = slot.slot_index
				_focus_cursor_slot()


# Выбрасывает один торт рядом с игроком, создавая объект торта из игровой сцены.
func _drop_inventory_item() -> void:
	# Выбрасываем выбранный предмет независимо от его ID и поведения.
	var slot: Button = _get_selected_slot()
	if slot == null:
		return

	var player: Node2D = get_tree().get_first_node_in_group("player") as Node2D
	var world: Node = get_tree().current_scene
	if player == null or world == null:
		return

	# Сцена предмета имеет корень Area2D. Не ссылаемся на class_name,
	# чтобы парсер не зависел от глобальной регистрации пользовательского класса.
	var world_item: Area2D = WORLD_ITEM_SCENE.instantiate() as Area2D
	if world_item == null:
		return
	var item_resource_path: String = str(slot.item.get_meta("inventory_resource_path", slot.item.resource_path))
	world_item.set("item_data", slot.item)
	world_item.set("item_resource_path", item_resource_path)
	world.add_child(world_item)

	# Используем существующую проверку свободной позиции и форму новой мировой сцены.
	var drop_position := _find_safe_item_position(player, world_item)
	if drop_position == Vector2.INF:
		world_item.queue_free()
		push_warning("Не найдено безопасное место для выбрасывания предмета.")
		return

	world_item.global_position = drop_position
	var sprite := world_item.get_node_or_null("Sprite2D") as Sprite2D
	if sprite != null:
		sprite.position = Vector2(0, -35)
		# Создаём анимацию подпрыгивания предмета после выбрасывания.
		var tween: Tween = world_item.create_tween()
		tween.tween_property(sprite, "position", Vector2.ZERO, 0.22)
		tween.set_trans(Tween.TRANS_BOUNCE)
		tween.set_ease(Tween.EASE_OUT)

	CheckpointManager.register_dropped_item(item_resource_path, drop_position)
	_consume_one_from_slot(slot)

# Ищет свободную позицию, проверяя реальную CollisionShape2D предмета.
# Возвращает Vector2.INF, если все кандидаты заняты.
func _find_safe_item_position(player: Node2D, item: Node2D) -> Vector2:
	var player_shape := player.get_node_or_null("CollisionShape2D") as CollisionShape2D
	var item_shape := item.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if player_shape == null or item_shape == null or item_shape.shape == null:
		push_warning("Не найдена CollisionShape2D игрока или торта.")
		return Vector2.INF

	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = item_shape.shape
	# Проверяем пересечение со слоями игрока и геометрии комнаты.
	query.collision_mask = 9
	query.exclude = [player.get_rid(), item.get_rid()]

	var space := get_viewport().get_world_2d().direct_space_state
	for offset in DROP_CANDIDATE_OFFSETS:
		var item_origin: Vector2 = player_shape.global_position + offset
		item.global_position = item_origin
		query.transform = item_shape.global_transform

		if space.intersect_shape(query, 1).is_empty():
			return item_origin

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
		_clear_item(slot.slot_index)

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
	var cells: Vector2i = item.get_cells()
	var left: int = amount

	# Свободное место в уже существующих стопках.
	if item.stackable:
		for slot in slots:
			if slot.item == item:
				left -= item.max_stack - slot.item_count
		if left <= 0:
			return true

	# Остаток должен уместиться в свободные области нужного размера.
	var cell_owner := _owner_map()
	while left > 0:
		var origin := _find_free_origin(cells, cell_owner)
		if origin < 0:
			return false
		for cell in _footprint(origin, cells):
			cell_owner[cell] = origin
		left -= stack_size

	return true


# Добавляет предмет в инвентарь. Предмет занимает область своего размера.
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

	# Остаток раскладываем по первым свободным областям.
	var stack_size: int = item.max_stack if item.stackable else 1

	while left > 0:
		var origin := _find_free_origin(item.get_cells(), _owner_map())
		if origin < 0:
			break
		var placed: int = mini(stack_size, left)
		_place(origin, item, placed)
		left -= placed

	_save_state()
	return true


# --- Размещение предметов разного размера ---

# Для каждой ячейки: индекс исходного слота предмета, который её занимает, или -1.
func _owner_map() -> Array[int]:
	var cell_owner: Array[int] = []
	cell_owner.resize(slots.size())
	cell_owner.fill(-1)
	for slot in slots:
		if slot.item != null:
			cell_owner[slot.slot_index] = slot.slot_index
		elif slot.reserved_by >= 0:
			cell_owner[slot.slot_index] = slot.reserved_by
	return cell_owner


# Индексы ячеек области размера cells с левым верхним углом origin.
# Пустой массив, если область выходит за сетку.
func _footprint(origin: int, cells: Vector2i) -> Array[int]:
	var result: Array[int] = []
	if origin < 0 or origin >= slots.size():
		return result

	var column_count := maxi(columns, 1)
	var origin_column := origin % column_count
	var origin_row := floori(origin / float(column_count))
	if origin_column + cells.x > column_count:
		return result

	for y in range(cells.y):
		for x in range(cells.x):
			var index := (origin_row + y) * column_count + origin_column + x
			if index >= slots.size():
				return []
			result.append(index)
	return result


# Первая свободная область нужного размера (по рядам слева направо) или -1.
func _find_free_origin(cells: Vector2i, cell_owner: Array[int]) -> int:
	for index in range(slots.size()):
		var area := _footprint(index, cells)
		if area.is_empty():
			continue
		var free := true
		for cell in area:
			if cell_owner[cell] >= 0:
				free = false
				break
		if free:
			return index
	return -1


# Исходный слот предмета, которому принадлежит ячейка (сама или резервная), или -1.
func _resolve_origin(index: int) -> int:
	if index < 0 or index >= slots.size():
		return -1
	if slots[index].item != null:
		return index
	return slots[index].reserved_by


# Можно ли положить предмет в origin: область в пределах сетки и все ячейки свободны.
func _can_place(item: ItemData, origin: int) -> bool:
	var area := _footprint(origin, item.get_cells())
	if area.is_empty():
		return false
	for cell in area:
		if slots[cell].item != null or slots[cell].reserved_by >= 0:
			return false
	return true


# Кладёт предмет: исходный слот хранит предмет, остальные ячейки области резервируются.
func _place(origin: int, item: ItemData, count: int, rotated: bool = false) -> void:
	slots[origin].set_item(item, count)
	if rotated:
		rotated_origins[origin] = true
	else:
		rotated_origins.erase(origin)
	for cell in _footprint(origin, _get_item_cells(origin)):
		if cell != origin:
			slots[cell].reserve(origin, item)


# Убирает предмет и освобождает все резервные ячейки, связанные с ним.
func _clear_item(origin: int) -> void:
	rotated_origins.erase(origin)
	for slot in slots:
		if slot.reserved_by == origin:
			slot.release()
	slots[origin].clear_slot()


# Левый верхний угол предмета, если его бросили на ячейку to_index.
# grab_index — ячейка предмета, за которую его схватили (-1: за исходный слот).
# Возвращает -1, если угол выходит за сетку.
func _target_origin(origin: int, to_index: int, grab_index: int) -> int:
	var column_count := maxi(columns, 1)
	var delta_column := 0
	var delta_row := 0
	if grab_index >= 0 and grab_index < slots.size():
		delta_column = grab_index % column_count - origin % column_count
		delta_row = floori(grab_index / float(column_count)) - floori(origin / float(column_count))

	var target_column := to_index % column_count - delta_column
	var target_row := floori(to_index / float(column_count)) - delta_row
	if target_column < 0 or target_column >= column_count or target_row < 0:
		return -1

	var target := target_row * column_count + target_column
	return target if target < slots.size() else -1


# Проверяет перемещение, ничего не меняя. Возвращает PLAN_IMPOSSIBLE, PLAN_MOVE
# или индекс предмета, с которым нужно поменяться местами (оба должны поместиться).
func _plan_move(origin: int, target: int) -> int:
	if origin < 0 or origin >= slots.size() or slots[origin].item == null:
		return PLAN_IMPOSSIBLE

	var cell_owner := _owner_map()
	_erase_owner(cell_owner, origin)

	var area := _footprint(target, _get_item_cells(origin))
	if area.is_empty():
		return PLAN_IMPOSSIBLE

	var hit: Array[int] = []
	for cell in area:
		if cell_owner[cell] >= 0 and not hit.has(cell_owner[cell]):
			hit.append(cell_owner[cell])

	if hit.is_empty():
		return PLAN_MOVE
	if hit.size() > 1:
		return PLAN_IMPOSSIBLE

	# Обмен: второй предмет должен лечь на прежнее место первого.
	var other: int = hit[0]
	_erase_owner(cell_owner, other)
	for cell in area:
		cell_owner[cell] = origin
	var other_area := _footprint(origin, _get_item_cells(other))
	if other_area.is_empty():
		return PLAN_IMPOSSIBLE
	for cell in other_area:
		if cell_owner[cell] >= 0:
			return PLAN_IMPOSSIBLE
	return other


func _erase_owner(cell_owner: Array[int], origin: int) -> void:
	for i in range(cell_owner.size()):
		if cell_owner[i] == origin:
			cell_owner[i] = -1


# Можно ли переложить часть стопки from_origin в стопку dest.
func _can_merge(from_origin: int, dest: int) -> bool:
	if from_origin < 0 or dest < 0 or from_origin == dest:
		return false
	var from_slot: Button = slots[from_origin]
	var to_slot: Button = slots[dest]
	if from_slot.item == null or not from_slot.item.stackable or to_slot.item != from_slot.item:
		return false
	return to_slot.item.max_stack - to_slot.item_count > 0


# Перемещает предмет целиком. Левым верхним углом становится to_index (с учётом
# ячейки захвата grab_index). Если на новом месте занято одним предметом —
# они меняются местами, но только если помещаются оба. Иначе ничего не меняется.
func move_item(from_index: int, to_index: int, grab_index: int = -1) -> void:
	if to_index < 0 or to_index >= slots.size():
		return

	var origin := _resolve_origin(from_index)
	if origin < 0:
		return

	# Одинаковые стакающиеся предметы объединяем в одну стопку.
	var dest := _resolve_origin(to_index)
	if _can_merge(origin, dest):
		var from_slot: Button = slots[origin]
		var to_slot: Button = slots[dest]
		var free: int = to_slot.item.max_stack - to_slot.item_count
		var moved: int = mini(free, from_slot.item_count)
		var rest: int = from_slot.item_count - moved
		to_slot.set_item(to_slot.item, to_slot.item_count + moved)
		if rest > 0:
			from_slot.set_item(from_slot.item, rest)
		else:
			_clear_item(origin)
		_save_state()
		return

	var target := _target_origin(origin, to_index, grab_index)
	if target < 0 or target == origin:
		return

	var plan := _plan_move(origin, target)
	if plan == PLAN_IMPOSSIBLE:
		return

	var moving_item: ItemData = slots[origin].item
	var moving_count: int = slots[origin].item_count
	var moving_rotated: bool = rotated_origins.has(origin)
	_clear_item(origin)
	if plan >= 0:
		var other_item: ItemData = slots[plan].item
		var other_count: int = slots[plan].item_count
		var other_rotated: bool = rotated_origins.has(plan)
		_clear_item(plan)
		_place(target, moving_item, moving_count, moving_rotated)
		_place(origin, other_item, other_count, other_rotated)
	else:
		_place(target, moving_item, moving_count, moving_rotated)
	_save_state()


# Внешняя область инвентаря принимает торт как выбрасывание в мир.
func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if not visible or not data is Dictionary or data.get("type", "") != "inventory_slot":
		return false

	var from_index := int(data.get("from", -1))
	if from_index < 0 or from_index >= slots.size():
		return false

	var source_slot: Button = slots[from_index]
	if source_slot.item == null:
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


func _drop_data(at_position: Vector2, data: Variant) -> void:
	# Перетаскивание в пределах панели инвентаря не выбрасывает предмет.
	# Слоты сами обрабатывают drop, а пустые промежутки просто поглощают его.
	if _is_inside_inventory_panel(at_position):
		return

	if not data is Dictionary:
		return

	var from_index := int(data.get("from", -1))
	if from_index < 0 or from_index >= slots.size():
		return

	_hide_action_menu()
	selected_slot_index = from_index
	_drop_inventory_item()


# Проверяет попадание курсора в визуальную панель инвентаря,
# учитывая реальные canvas-трансформации и масштаб интерфейса.
func _is_inside_inventory_panel(root_local_position: Vector2) -> bool:
	var pointer_viewport := get_global_transform_with_canvas() * root_local_position
	var panel := $Panel as Control
	var panel_local_position := panel.get_global_transform_with_canvas().affine_inverse() * pointer_viewport
	return Rect2(Vector2.ZERO, panel.size).has_point(panel_local_position)


# Двойной клик мышью и кнопка X на геймпаде поворачивают выбранный предмет.
func _on_slot_double_clicked(origin: int) -> void:
	selected_slot_index = origin
	_rotate_selected_item()

func _rotate_selected_item() -> void:
	var origin := _resolve_origin(selected_slot_index if selected_slot_index >= 0 else gamepad_slot_index)
	if origin < 0 or slots[origin].item == null:
		return
	var item: ItemData = slots[origin].item
	var old_cells := _get_item_cells(origin)
	if old_cells.x == old_cells.y:
		return # Квадратный предмет визуально не меняется.
	var new_cells := Vector2i(old_cells.y, old_cells.x)
	var cell_owner := _owner_map()
	_erase_owner(cell_owner, origin)
	var area := _footprint(origin, new_cells)
	if area.is_empty():
		return
	for cell in area:
		if cell_owner[cell] >= 0:
			return # Не поворачиваем, если новая форма занята.
	var count: int = slots[origin].item_count
	# ItemData — общий Resource. Дублируем его, чтобы поворот экземпляра
	# в инвентаре не менял базовый .tres и другие предметы этого типа.
	var rotated_item := item.duplicate() as ItemData
	# Duplicate Resource может потерять resource_path. Храним путь исходного
	# .tres в metadata экземпляра, чтобы предмет не пропал из следующего сейва.
	rotated_item.set_meta("inventory_resource_path", item.get_meta("inventory_resource_path", item.resource_path))
	rotated_item.slot_size = new_cells
	_clear_item(origin)
	_place(origin, rotated_item, count, true)
	_save_state()
	selected_slot_index = origin
	if visible:
		slots[origin].show_frame(new_cells, Color.WHITE)

# Размер с учётом индивидуального поворота предмета.
func _get_item_cells(origin: int) -> Vector2i:
	if origin < 0 or origin >= slots.size() or slots[origin].item == null:
		return Vector2i.ONE
	return slots[origin].item.get_cells()

# Игрок перетащил предмет из одной ячейки в другую.
func _on_slot_item_dropped(from_index: int, to_index: int, grab_index: int) -> void:
	_hide_action_menu()
	move_item(from_index, to_index, grab_index)


# Публичная синхронизация для CheckpointManager перед сохранением дня.
# Считывает фактическое состояние ячеек прямо перед записью файла.
func sync_inventory_state() -> void:
	_save_state()


# Запоминает содержимое инвентаря, чтобы оно пережило перезагрузку сцены.
func _save_state() -> void:
	var data: Array = []
	for slot in slots:
		if slot.item == null:
			continue
		# Используем исходный путь, даже если Resource был duplicate() при повороте.
		var item_path: String = str(slot.item.get_meta("inventory_resource_path", slot.item.resource_path))
		if item_path.is_empty():
			push_warning("Не удалось сохранить предмет без пути к ресурсу: %s" % slot.item.item_name)
			continue
		var cells: Vector2i = _get_item_cells(slot.slot_index)
		data.append({
			"slot": slot.slot_index,
			"item": item_path,
			"count": slot.item_count,
			"rotated": rotated_origins.has(slot.slot_index),
			# Сохраняем фактический размер, чтобы не вращать уже повёрнутый ресурс повторно.
			"cells_x": cells.x,
			"cells_y": cells.y
		})
	CheckpointManager.inventory_items = data
	CheckpointManager.has_inventory_state = true


# Восстанавливает предметы строго в сохранённые ячейки.
# Никакого автоматического перекладывания в свободные места: сохранённый порядок
# должен оставаться таким, каким игрок его оставил.
func _restore_state() -> void:
	# Перед восстановлением гарантированно очищаем сетку и флаги ориентации.
	# Это защищает от остатков, если инвентарь повторно инициализировали в той же сцене.
	for slot in slots:
		slot.clear_slot()
	rotated_origins.clear()

	# Восстанавливаем в фиксированном порядке индексов, а не в порядке записей
	# в сохранении. Размерные предметы занимают резервные клетки, поэтому порядок
	# обработки должен быть одинаковым при каждом запуске.
	var entries: Array = CheckpointManager.inventory_items.duplicate()
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("slot", -1)) < int(b.get("slot", -1))
	)

	for entry in entries:
		var index: int = int(entry.get("slot", -1))
		var path: String = str(entry.get("item", ""))
		var count: int = int(entry.get("count", 1))

		if not ResourceLoader.exists(path):
			push_warning("Не найден ресурс предмета при восстановлении: %s" % path)
			continue

		# Дублируем Resource: поворот одного предмета не должен менять общий .tres.
		var source_item := load(path) as ItemData
		if source_item == null:
			push_warning("Ресурс не является ItemData: %s" % path)
			continue
		var item := source_item.duplicate() as ItemData
		# Запоминаем исходный ресурс для последующих сохранений и перемещений.
		item.set_meta("inventory_resource_path", path)

		var rotated: bool = bool(entry.get("rotated", false))
		# Новые сохранения содержат точные размеры; старые читаем по флагу поворота.
		if entry.has("cells_x") and entry.has("cells_y"):
			item.slot_size = Vector2i(int(entry["cells_x"]), int(entry["cells_y"]))
		elif rotated:
			var base_cells := item.get_cells()
			item.slot_size = Vector2i(base_cells.y, base_cells.x)

		if index >= 0 and index < slots.size() and _can_place(item, index):
			_place(index, item, count, rotated)
		else:
			push_warning(
				"Предмет не восстановлен в исходной ячейке %d: %s" % [index, item.item_name]
			)
