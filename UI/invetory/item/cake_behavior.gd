extends ItemBehavior
class_name CakeBehavior

# Сколько здоровья восстанавливает торт.
@export var heal_amount: int = 25

# Сколько мотивации восстанавливает торт.
@export var motivation_heal_amount: int = 15

# Применяет эффект к персонажу. true означает, что торт успешно использован.
func use_item(target: Node, _item_data: ItemData) -> bool:
	var health: Node = _find_health_component(target)
	if health == null or health.current_health >= health.max_health:
		return false # Нельзя съесть торт, если здоровье уже полное.

	var health_before: int = health.current_health
	health.heal(heal_amount)

	var motivation: Node = _find_motivation_component(target)
	if motivation != null:
		motivation.change_motivation(motivation_heal_amount)

	print("Кир восстановил ", health.current_health - health_before, " HP")
	return true

# Ищет компонент здоровья по имени или группе hp.
func _find_health_component(target: Node) -> Node:
	var component := target.get_node_or_null("HealthComponent")
	if component != null:
		return component
	for child in target.get_children():
		if child.is_in_group("hp") and child.has_method("heal"):
			return child
	return null

# Ищет компонент мотивации по имени или наличию метода изменения мотивации.
func _find_motivation_component(target: Node) -> Node:
	var component := target.get_node_or_null("MotivationComponent")
	if component != null:
		return component
	for child in target.get_children():
		if child.has_method("change_motivation"):
			return child
	return null
