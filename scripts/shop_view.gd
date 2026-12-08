extends Control
## Loja visível com arte provisória (formas simples). Só lê o Shop, sem regras.

signal collection_clicked(index: int)

const COLORS := [Color("4f9cf0"), Color("b072e8"), Color("f0a23c")]
const FLOOR := Color("3a332e")
const WOOD := Color("7a5634")
const SKIN := Color("f2c9a0")
const GREEN := Color("63c76a")
const YELLOW := Color("e8c84a")
const RED := Color("e0524a")
## Máximos desenhados; o excedente vira número.
const SHOWN_CUSTOMERS := 14
const SHOWN_CLERKS := 5
const SHOWN_BOOSTERS := 40
## Intervalo para juntar vendas num único "+moedas".
const POPUP_INTERVAL := 0.5
## Sem fila, os clientes atendidos ainda aparecem passando pelo balcão.
const VISIT_INTERVAL := 0.3
const VISIBLE_QUEUE := 3

var shop: Shop
var selected := 0

var _time := 0.0
var _popup_time := 0.0
var _last_visit := [0.0, 0.0, 0.0]
var _earned := [0.0, 0.0, 0.0]
## Quanto a fila de cada coleção ainda precisa andar, em lugares.
var _shift := [0.0, 0.0, 0.0]
## Efeitos passageiros: {kind, lane, age, text}.
var _effects: Array[Dictionary] = []


func _init(source: Shop) -> void:
	shop = source
	shop.sold.connect(_on_sold)
	shop.customers_lost.connect(_on_lost)
	shop.restocked.connect(_on_restocked)
	clip_contents = true


func _process(delta: float) -> void:
	_time += delta
	_popup_time += delta
	if _popup_time >= POPUP_INTERVAL:
		_popup_time = 0.0
		for i in _earned.size():
			if _earned[i] > 0.0:
				_add_effect("coins", i, "+%.0f" % _earned[i])
				_earned[i] = 0.0
	for i in _shift.size():
		_shift[i] = move_toward(_shift[i], 0.0, delta * maxf(4.0, _shift[i] * 8.0))
	for effect in _effects:
		effect.age += delta
	_effects = _effects.filter(func(effect): return effect.age < 1.2)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var index := int(event.position.y / _lane_height())
		if index < shop.collections.size():
			collection_clicked.emit(index)


func _on_sold(index: int, value: float) -> void:
	_earned[index] += value
	_shift[index] = minf(_shift[index] + 1.0, 3.0)
	if shop.collections[index].queue.size() < VISIBLE_QUEUE and _time - _last_visit[index] >= VISIT_INTERVAL:
		_last_visit[index] = _time
		_add_effect("visit", index, "")


func _on_lost(index: int, amount: int) -> void:
	# Várias desistências seguidas viram um só cliente saindo, para não poluir.
	for effect in _effects:
		if effect.kind == "lost" and effect.lane == index and effect.age < 0.4:
			return
	_add_effect("lost", index, "-%d" % amount)


func _on_restocked(index: int, amount: int) -> void:
	_add_effect("box", index, "+%d" % amount)


func _add_effect(kind: String, lane: int, text: String) -> void:
	_effects.append({"kind": kind, "lane": lane, "age": 0.0, "text": text})


func _lane_height() -> float:
	return size.y / Shop.COLLECTIONS.size()


func _draw() -> void:
	for i in Shop.COLLECTIONS.size():
		var area := Rect2(0, i * _lane_height(), size.x, _lane_height() - 8)
		draw_rect(area, FLOOR)
		if i >= shop.collections.size():
			draw_rect(area, Color(0, 0, 0, 0.45))
			_text(area.position + Vector2(16, area.size.y / 2), "%s: bloqueada" % Shop.COLLECTIONS[i].name, 20, Color.GRAY)
			continue
		_draw_lane(i, area)
		if i == selected:
			draw_rect(area.grow(-1), COLORS[i], false, 2.0)
	for effect in _effects:
		_draw_effect(effect)


func _draw_lane(index: int, area: Rect2) -> void:
	var item = shop.collections[index]
	var origin := area.position
	var color: Color = COLORS[index]

	_text(origin + Vector2(12, 22), item.name, 18, color)
	var mood: Color = GREEN if item.popularity >= 1.1 else (YELLOW if item.popularity >= 0.9 else RED)
	_text(origin + Vector2(130, 22), "popularidade %d%%" % roundi(item.popularity * 100), 15, mood)

	# Prateleira: cada pacotinho é um booster (ou vários, se não couberem).
	var per_icon := maxi(1, ceili(float(item.space) / SHOWN_BOOSTERS))
	var slots := ceili(float(item.space) / per_icon)
	var filled := ceili(float(item.stock) / per_icon)
	for slot in slots:
		var pos := origin + Vector2(12 + (slot % 20) * 13, 34 + floorf(slot / 20.0) * 20)
		if slot < filled:
			draw_rect(Rect2(pos, Vector2(10, 16)), color)
			draw_rect(Rect2(pos + Vector2(2, 5), Vector2(6, 4)), Color.WHITE)
		else:
			draw_rect(Rect2(pos, Vector2(10, 16)), Color(1, 1, 1, 0.12), false)
	_text(origin + Vector2(280, 48), "%d / %d" % [item.stock, item.space], 14, Color.WHITE)
	if item.stock <= 0 and fmod(_time, 0.8) < 0.5:
		_text(origin + Vector2(280, 68), "SEM ESTOQUE!", 16, RED)
	if item.levels.stocker > 0:
		var progress: float = 1.0 - item.seconds_to_delivery() / item.STOCKER_INTERVAL
		var bar := Rect2(origin + Vector2(area.size.x - 112, 14), Vector2(100, 8))
		draw_rect(bar, Color(1, 1, 1, 0.15))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * progress, bar.size.y)), color)
		_text(bar.position + Vector2(0, 22), "entrega", 12, Color.LIGHT_GRAY)

	# Balcão e atendentes (o dono mais os contratados).
	var ground := area.end.y - 16
	var clerks: int = 1 + item.levels.clerk
	for n in mini(clerks, SHOWN_CLERKS):
		var bob := sin(_time * (3.0 + item.service_rate()) + n * 1.7) * 2.0
		_person(Vector2(origin.x + 18 + n * 18, ground - 14 + bob), color)
	if clerks > SHOWN_CLERKS:
		_text(Vector2(origin.x + 12, ground - 46), "x%d" % clerks, 13, Color.WHITE)
	draw_rect(Rect2(origin.x + 8, ground - 14, 100, 18), WOOD)

	# Fila: a cor mostra a paciência que resta.
	var shown := mini(item.queue.size(), SHOWN_CUSTOMERS)
	for n in shown:
		var waited: float = item.queue[n] / item.PATIENCE
		var shirt := GREEN.lerp(YELLOW, waited * 2.0) if waited < 0.5 else YELLOW.lerp(RED, waited * 2.0 - 1.0)
		var x: float = origin.x + 128 + (n + _shift[index]) * 22
		var hop := absf(sin(_time * 8.0 + n)) * 3.0 if _shift[index] > 0.05 else 0.0
		_person(Vector2(x, ground - hop), shirt)
		if waited > 0.75:
			_text(Vector2(x - 2, ground - 36), "!", 16, RED)
	if item.queue.size() > shown:
		_text(Vector2(origin.x + 132 + shown * 22, ground - 6), "+%d" % (item.queue.size() - shown), 15, Color.WHITE)


func _draw_effect(effect: Dictionary) -> void:
	var top: float = effect.lane * _lane_height()
	var ground := top + _lane_height() - 24
	var fade: float = 1.0 - effect.age / 1.2
	match effect.kind:
		"visit":
			# Chega pela direita, compra no balcão e some levando o booster.
			var walk := minf(effect.age / 0.9, 1.0)
			var pos := Vector2(lerpf(size.x - 40, 128, walk), ground + 8 - absf(sin(effect.age * 14.0)) * 3.0)
			var alpha := clampf((1.2 - effect.age) / 0.3, 0.0, 1.0)
			_person(pos, Color(GREEN, alpha))
			if walk >= 1.0:
				draw_rect(Rect2(pos + Vector2(8, -18), Vector2(8, 12)), Color(COLORS[effect.lane], alpha))
		"coins":
			var pos := Vector2(64, ground - 40 - effect.age * 36)
			draw_circle(pos + Vector2(-9, -6), 6, Color(YELLOW, fade))
			_text(pos, effect.text, 17, Color(YELLOW, fade))
		"lost":
			var pos := Vector2(size.x - 130 + effect.age * 90, ground)
			_person(pos, Color(RED, fade))
			_text(pos + Vector2(-4, -34), effect.text, 15, Color(RED, fade))
		"box":
			# A caixa cai na prateleira.
			var pos := Vector2(340, top + 30 + minf(effect.age * 3.0, 1.0) * 40)
			draw_rect(Rect2(pos, Vector2(22, 18)), Color(WOOD.lightened(0.25), fade))
			_text(pos + Vector2(26, 15), effect.text, 15, Color(1, 1, 1, fade))


## Boneco com os pés em "feet".
func _person(feet: Vector2, shirt: Color) -> void:
	draw_rect(Rect2(feet + Vector2(-7, -18), Vector2(14, 18)), shirt)
	draw_circle(feet + Vector2(0, -24), 6, Color(SKIN, shirt.a))


func _text(pos: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
