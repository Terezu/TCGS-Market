class_name Shop
extends RefCounted
## Regras da loja, sem interface. Valores iniciais de balanceamento.

const Collection := preload("res://scripts/collection.gd")

## Avisos para a tela; as regras não dependem deles.
signal sold(index: int, value: float)
signal customers_lost(index: int, amount: int)
signal restocked(index: int, amount: int)

const RESTOCK_AMOUNT := 10
const EMERGENCY_MARKUP := 1.2
## Boosters que acompanham a liberação de uma coleção.
const UNLOCK_STOCK := 5

## "unlock" é pago na liberação; "clerk" é o Atendente exigido na coleção anterior.
const COLLECTIONS := [
	{"name": "Coleção 1", "cost": 3.0, "price": 5.0, "demand": 1.0, "growth": 1.15,
		"scale": 1.0, "unlock": 0.0, "clerk": 0,
		"max": {"shelf": 30, "clerk": 30, "price": 20, "ads": 10, "stocker": 10}},
	{"name": "Coleção 2", "cost": 20.0, "price": 35.0, "demand": 0.7, "growth": 1.25,
		"scale": 20.0 / 3.0, "unlock": 5000.0, "clerk": 5,
		"max": {"shelf": 30, "clerk": 30, "price": 20, "ads": 20, "stocker": 10}},
	{"name": "Coleção 3", "cost": 150.0, "price": 270.0, "demand": 0.3, "growth": 1.30,
		"scale": 50.0, "unlock": 100000.0, "clerk": 15,
		"max": {"shelf": 30, "price": 20}},
]

## Melhorias de cada coleção.
const UPGRADES := {
	"shelf": {"name": "Prateleira", "desc": "+10 de capacidade", "base": 25.0},
	"ads": {"name": "Divulgação", "desc": "mais clientes por segundo", "base": 40.0},
	"price": {"name": "Vitrine", "desc": "+10% no preço de venda", "base": 60.0},
	"clerk": {"name": "Atendente", "desc": "vende mais rápido", "base": 50.0},
	"stocker": {"name": "Estoquista", "desc": "repõe sozinho", "base": 150.0},
}

## Travas de progressão: o nível da melhoria não passa do nível da outra.
const LEVEL_LIMITED_BY := {
	"ads": "clerk",
}

var coins := 30.0
## Coleções liberadas.
var collections: Array[Collection] = []


func _init() -> void:
	_add_collection()
	collections[0].stock = 5


func has_next_collection() -> bool:
	return collections.size() < COLLECTIONS.size()


## Texto do que falta, além das moedas, para liberar a próxima coleção.
func next_collection_requirement() -> String:
	if not has_next_collection():
		return ""
	var needed: int = COLLECTIONS[collections.size()].clerk
	if collections.back().levels.clerk < needed:
		return "Atendente nv. %d na %s" % [needed, collections.back().name]
	return ""


func unlock_collection() -> bool:
	if not has_next_collection() or not next_collection_requirement().is_empty():
		return false
	var cost: float = COLLECTIONS[collections.size()].unlock
	if coins < cost:
		return false
	coins -= cost
	_add_collection()
	collections.back().stock = UNLOCK_STOCK
	return true


func upgrade_cost(index: int, id: String) -> float:
	var collection := collections[index]
	return ceilf(UPGRADES[id].base * collection.upgrade_scale
		* pow(collection.cost_growth, collection.levels[id]))


func is_maxed(index: int, id: String) -> bool:
	var limits: Dictionary = COLLECTIONS[index].max
	return limits.has(id) and collections[index].levels[id] >= limits[id]


## Texto do que falta para liberar a melhoria; vazio se já está liberada.
func missing_requirement(index: int, id: String) -> String:
	var other: String = LEVEL_LIMITED_BY.get(id, "")
	var levels: Dictionary = collections[index].levels
	if not other.is_empty() and levels[id] >= levels[other]:
		return "%s nv. %d" % [UPGRADES[other].name, levels[id] + 1]
	return ""


func buy_upgrade(index: int, id: String) -> bool:
	var cost := upgrade_cost(index, id)
	if is_maxed(index, id) or not missing_requirement(index, id).is_empty() or coins < cost:
		return false
	coins -= cost
	collections[index].levels[id] += 1
	return true


func restock_quantity(index: int, limit := RESTOCK_AMOUNT, markup := 1.0) -> int:
	var collection := collections[index]
	var affordable := int(coins / (collection.cost * markup))
	return maxi(0, mini(limit, mini(affordable, collection.space - collection.stock)))


func restock(index: int, limit := RESTOCK_AMOUNT, markup := 1.0) -> bool:
	var amount := restock_quantity(index, limit, markup)
	if amount <= 0:
		return false
	collections[index].stock += amount
	coins -= amount * collections[index].cost * markup
	restocked.emit(index, amount)
	return true


func tick(delta: float) -> void:
	for i in collections.size():
		var collection := collections[i]
		var lost_before := collection.lost_customers
		collection.move_queue(delta)
		if collection.lost_customers > lost_before:
			customers_lost.emit(i, collection.lost_customers - lost_before)
		if collection.delivery_due(delta):
			restock(i, collection.stocker_amount())
		# As vendas são automáticas.
		for sale in collection.serve(delta):
			coins += collection.price()
			sold.emit(i, collection.price())
		# Compra de emergência, mais cara, depois das vendas.
		if collection.levels.stocker > 0 and collection.stock <= collection.low_stock_mark():
			restock(i, collection.low_stock_mark(), EMERGENCY_MARKUP)
		collection.update_popularity(delta)

	_avoid_softlock()


## Evita travar o jogo sem estoque e sem dinheiro.
func _avoid_softlock() -> void:
	for collection in collections:
		if collection.stock > 0:
			return
	var first := collections[0]
	var minimum := first.cost * (EMERGENCY_MARKUP if first.levels.stocker > 0 else 1.0)
	coins = maxf(coins, minimum)


func _add_collection() -> void:
	collections.append(Collection.new(COLLECTIONS[collections.size()]))
