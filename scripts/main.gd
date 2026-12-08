extends Control
## Interface provisória do protótipo, montada por código.

const ShopView := preload("res://scripts/shop_view.gd")

var shop := Shop.new()
## Coleção mostrada na tela.
var _selected := 0

var _view: ShopView
var _coins: Label
var _tabs: HBoxContainer
var _status: Label
var _restock: Button
var _unlock: Button
var _upgrade_buttons := {}


func _ready() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)

	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 16)
	margin.add_child(sides)

	_view = ShopView.new(shop)
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view.collection_clicked.connect(func(index): _selected = index)
	sides.add_child(_view)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(500, 0)
	sides.add_child(scroll)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	scroll.add_child(column)

	_coins = _add_label(column, 22)
	_unlock = _add_button(column, func(): shop.unlock_collection())

	_tabs = HBoxContainer.new()
	column.add_child(_tabs)

	_status = _add_label(column, 18)
	_restock = _add_button(column, func(): shop.restock(_selected))
	for id in Shop.UPGRADES:
		_upgrade_buttons[id] = _add_button(column, func(): shop.buy_upgrade(_selected, id))

	_refresh()


func _process(delta: float) -> void:
	shop.tick(delta)
	_view.selected = _selected
	_refresh()


func _add_label(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _add_button(parent: Control, action: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, 44)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _add_tab() -> void:
	var index := _tabs.get_child_count()
	var tab := _add_button(_tabs, func(): _selected = index)
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab.toggle_mode = true
	tab.text = shop.collections[index].name


func _refresh() -> void:
	while _tabs.get_child_count() < shop.collections.size():
		_add_tab()
	for i in _tabs.get_child_count():
		var tab: Button = _tabs.get_child(i)
		tab.set_pressed_no_signal(i == _selected)
		# Avisa sobre coleções paradas sem precisar abrir a aba.
		tab.text = shop.collections[i].name + (" (vazia!)" if shop.collections[i].stock <= 0 else "")

	_coins.text = "Moedas: %.1f" % shop.coins
	_unlock.visible = shop.has_next_collection()
	if shop.has_next_collection():
		var data: Dictionary = Shop.COLLECTIONS[shop.collections.size()]
		var missing := shop.next_collection_requirement()
		_unlock.text = "Liberar %s (-%.0f)" % [data.name, data.unlock]
		if not missing.is_empty():
			_unlock.text += ", requer " + missing
		_unlock.disabled = shop.coins < data.unlock or not missing.is_empty()

	_refresh_collection()


func _refresh_collection() -> void:
	var item := shop.collections[_selected]
	var sales := "sem estoque!" if item.stock <= 0 else "%.2f por segundo" % item.sales_rate()
	_status.text = "Estoque: %d / %d\nFila: %d / %d (chegam %.2f/s)\nPopularidade: %d%%  |  Desistências: %d\nVendas: %s\nPreço: %.2f (%+.1f%% pela popularidade)" % [
		item.stock, item.space, item.queue.size(), item.max_queue(), item.demand(),
		roundi(item.popularity * 100), item.lost_customers, sales,
		item.price(), item.popularity_price_bonus() * 100]
	if item.served_ratio() >= 0.0:
		_status.text += "\nAtendidos há pouco: %d%%" % roundi(item.served_ratio() * 100)
	if item.levels.stocker > 0:
		_status.text += "\nEntrega de %d em %ds" % [item.stocker_amount(), ceili(item.seconds_to_delivery())]

	var amount := shop.restock_quantity(_selected)
	_restock.text = "Comprar %d boosters (-%.0f)" % [amount, amount * item.cost]
	_restock.disabled = amount <= 0

	for id in _upgrade_buttons:
		var info: Dictionary = Shop.UPGRADES[id]
		var button: Button = _upgrade_buttons[id]
		var level: int = item.levels[id]
		var cost := shop.upgrade_cost(_selected, id)
		var missing := shop.missing_requirement(_selected, id)
		button.disabled = shop.coins < cost
		button.text = "%s nv. %d: %s (-%.0f)" % [info.name, level, info.desc, cost]
		if shop.is_maxed(_selected, id):
			button.text = "%s nv. %d: nível máximo" % [info.name, level]
			button.disabled = true
		elif not missing.is_empty():
			button.text = "%s nv. %d: requer %s" % [info.name, level, missing]
			button.disabled = true
