extends Node2D

@export var location_id := "roomtest01"


func _ready() -> void:
	# Добавляем тестовые предметы после готовности интерфейса родительской сцены.
	_add_inventory_test_items.call_deferred()


# Добавляет тестовые ресурсы разных габаритов в инвентарь этой локации.
# Проверка item_id не позволяет дублировать их при повторном открытии сцены.
func _add_inventory_test_items() -> void:
	var inventory := get_tree().get_first_node_in_group("inventory")
	if inventory == null or not inventory.has_method("add_item"):
		push_warning("Не найден инвентарь для тестовых предметов.")
		return

	var test_items: Array[ItemData] = [
		preload("res://UI/invetory/item/test_item_1x1.tres"),
		preload("res://UI/invetory/item/test_item_2x1.tres"),
		preload("res://UI/invetory/item/test_item_3x1.tres"),
		preload("res://UI/invetory/item/test_item_2x2.tres")
	]

	for test_item in test_items:
		var already_added := false
		for slot in inventory.slots:
			if slot.item != null and slot.item.item_id == test_item.item_id:
				already_added = true
				break
		if not already_added:
			if not inventory.add_item(test_item):
				push_warning("Тестовый предмет не поместился в инвентарь: %s" % test_item.item_name)
