
extends Resource
class_name ItemData

# Уникальный идентификатор предмета.
@export var item_id: String = ""

# Название предмета.
@export var item_name: String = "Предмет"

# Описание предмета.
@export_multiline var description: String = ""

# Иконка предмета.
@export var icon: Texture2D

# Поведение предмета: отдельный Resource со способом его использования.
# ItemData хранит ссылку, но не выполняет эффект самостоятельно.
@export var behavior: ItemBehavior

# Нужно ли расходовать одну единицу предмета после успешного использования.
# Например, еда расходуется, а записка или ключ могут оставаться в инвентаре.
@export var consume_on_use: bool = true

# Можно ли складывать несколько одинаковых предметов.
@export var stackable: bool = false

# Максимальное количество предметов в одной ячейке.
@export_range(1, 999) var max_stack: int = 1

# Размер предмета в ячейках инвентаря: ширина × высота (например 2×1, 3×1 или 2×2).
# Значение задаётся для каждого предмета отдельно прямо в ресурсе.
@export var slot_size: Vector2i = Vector2i(1, 1)


# Размер в ячейках, не меньше 1×1, даже если в редакторе ввели ноль или минус.
func get_cells() -> Vector2i:
	return Vector2i(maxi(slot_size.x, 1), maxi(slot_size.y, 1))


# Яркий цвет прямоугольника предмета, который занимает несколько ячеек.
# Берётся из item_id, поэтому разные предметы выглядят по-разному без новых текстур.
func get_display_color() -> Color:
	var key := item_id if not item_id.is_empty() else item_name
	return Color.from_hsv(float(absi(hash(key)) % 360) / 360.0, 0.7, 1.0)
