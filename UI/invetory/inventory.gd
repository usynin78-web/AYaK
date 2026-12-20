extends Control

const SLOT_SCENE = preload("res://UI/invetory/inventory_slot.tscn")
const CAKE_SCENE = preload("res://UI/HP/cake.tscn")
const CAKE_ITEM = preload("res://UI/invetory/item/cake_item.tres")

@onready var grid: GridContainer = $Panel/ScrollContainer/GridContainer

@export var inventory_size: int = 15
@export var columns: int = 5

# Список созданных ячеек.
var slots: Array[Button] = []

# Меню действий выбранного предмета.
var action_menu: VBoxContainer
var selected_slot_index: int = -1


func _ready() -> void:
	# Группа нужна, чтобы предметы в мире могли найти инвентарь.
	add_to_group("inventory")

	hide()
	grid.columns = columns
	_create_action_menu()
	_create_slots()

	if CheckpointManager.has_inventory_state:
		# Возвращаем предметы, которые были в инвентаре до перезагрузки сцены.
		_restore_state()
	# При первом запуске инвентарь остаётся пустым.


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("inventory_toggle"):
		visible = not visible
		_hide_action_menu()


# Создаёт ячейки инвентаря.
func _create_slots() -> void:
	for i in range(inventory_size):
		var slot = SLOT_SCENE.instantiate()
		grid.add_child(slot)
		slot.setup(i)
		slot.item_dropped.connect(_on_slot_item_dropped)
		slot.item_action_requested.connect(_on_slot_item_action_requested)
		slots.append(slot)


# Создаёт вертикальные подсказки действий в стиле подсказок торта в мире.
func _create_action_menu() -> void:
	action_menu = VBoxContainer.new()
	action_menu.name = "ItemActionMenu"
	action_menu.add_theme_constant_override("separation", 6)
	action_menu.z_index = 100
	add_child(action_menu)

	# Используем те же изображения клавиш, что и в подсказках взаимодействия с тортом в мире.
	var eat_prompt := _create_action_prompt(
		preload("res://Gameplay object button/Ebutton.svg"),
		"Съесть"
	)
	var drop_prompt := _create_action_prompt(
		preload("res://Gameplay object button/Fbutton.svg"),
		"Выбросить"
	)
	action_menu.add_child(eat_prompt)
	action_menu.add_child(drop_prompt)


# Собирает строку подсказки из иконки клавиши и текста.
func _create_action_prompt(icon_texture: Texture2D, action_text: String) -> HBoxContainer:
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

	action_menu.hide()


# Правый клик по ячейке открывает меню её действий.
func _on_slot_item_action_requested(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= slots.size() or slots[slot_index].item == null:
		_hide_action_menu()
		return

	selected_slot_index = slot_index
	var slot: Control = slots[slot_index]
	action_menu.position = slot.get_global_position() + Vector2(slot.size.x + 10, 0)
	action_menu.show()


func _hide_action_menu() -> void:
	if action_menu != null:
		action_menu.hide()
	selected_slot_index = -1


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not action_menu.visible or selected_slot_index < 0:
		return

	# E — съесть торт, F — выбросить его в игровой мир.
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E:
			_eat_inventory_cake()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F:
			_drop_inventory_cake()
			get_viewport().set_input_as_handled()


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

	# Проверяем свободное место по физической форме торта, включая слой World.
	# В проекте стены находятся на 3-м слое, поэтому маска самого торта
	# не подходит: она может не видеть стены.
	# Ищем место совсем рядом с Киром, а не в полуметре от него.
	# Сначала небольшое смещение в стороны, затем чуть дальше, если тесно.
	var offsets: Array[Vector2] = [
		Vector2(35, 0), Vector2(-35, 0),
		Vector2(0, 35), Vector2(0, -35),
		Vector2(45, 35), Vector2(-45, 35),
		Vector2(45, -35), Vector2(-45, -35),
		Vector2(65, 0), Vector2(-65, 0),
		Vector2(0, 65), Vector2(0, -65)
	]
	var space := get_viewport().get_world_2d().direct_space_state
	var cake_shape_node := cake.get_node_or_null("CollisionShape2D") as CollisionShape2D
	var placed := false

	if cake_shape_node != null and cake_shape_node.shape != null:
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = cake_shape_node.shape
		query.collision_mask = 7 # Player + NPC + World, включая стены.
		# Исключаем Кира и сам создаваемый торт из проверки пересечений.
		query.exclude = [player.get_rid(), cake.get_rid()]
		for offset in offsets:
			cake.global_position = player.global_position + offset
			# Берём глобальный transform формы после перемещения торта,
			# чтобы учитывать её локальное смещение и поворот в cake.tscn.
			query.transform = cake_shape_node.global_transform
			if space.intersect_shape(query, 1).is_empty():
				placed = true
				break

	if not placed:
		cake.queue_free()
		return

	CheckpointManager.register_dropped_cake(cake.global_position)
	_consume_one_from_slot(slot)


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
