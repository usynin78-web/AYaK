extends Resource
class_name ItemBehavior

# Базовый метод использования предмета.
# Наследники переопределяют его и возвращают true, если действие выполнено.
func use_item(_target: Node, _item_data: ItemData) -> bool:
	return false
