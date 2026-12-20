extends Control

const SLOT_SCENE = preload("res://UI/invetory/inventory_slot.tscn")

@onready var grid: GridContainer = $Panel/ScrollContainer/GridContainer

# Тестовый предмет для проверки инвентаря.
@export var test_item: ItemData
@export var inventory_size: int = 15
@export var columns: int = 5

# Список созданных ячеек.
var slots: Array[Button] = []


func _ready() -> void:
	# Группа нужна, чтобы предметы в мире могли найти инвентарь.
	add_to_group("inventory")

	hide()
	grid.columns = columns
	_create_slots()

	if CheckpointManager.has_inventory_state:
		# Возвращаем предметы, которые были в инвентаре до перезагрузки сцены.
		_restore_state()
	elif test_item != null:
		# Первый запуск: кладём тестовый предмет в первую свободную ячейку.
		add_item(test_item)


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("inventory_toggle"):
		visible = not visible


# Создаёт ячейки инвентаря.
func _create_slots() -> void:
	for i in range(inventory_size):
		var slot = SLOT_SCENE.instantiate()
		grid.add_child(slot)
		slot.setup(i)
		slot.item_dropped.connect(_on_slot_item_dropped)
		slots.append(slot)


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
