extends SceneTree
## Uso: godot --headless --path . --script res://tests/test_shop.gd

var _failures := 0


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		printerr("FALHOU: " + label)


func _run(shop: Shop, seconds: float) -> void:
	for i in roundi(seconds * 10):
		shop.tick(0.1)


func _init() -> void:
	var shop := Shop.new()
	var first = shop.collections[0]
	shop.tick(2.5)
	_check(first.stock < 5 and shop.coins > 30.0, "vende sozinho desde o inicio")

	shop = Shop.new()
	first = shop.collections[0]
	_check(shop.restock(0) and first.stock == 15 and shop.coins == 0.0, "compra de estoque")
	_check(not shop.buy_upgrade(0, "shelf"), "melhoria sem dinheiro")

	shop.coins = 50.0
	var before: float = first.service_rate()
	_check(shop.buy_upgrade(0, "clerk") and first.service_rate() > before, "atendente agiliza")

	shop = Shop.new()
	shop.coins = 1000000.0
	_check(not shop.buy_upgrade(0, "ads"), "divulgacao travada sem atendente")
	_check(shop.buy_upgrade(0, "clerk") and shop.buy_upgrade(0, "ads"), "atendente libera divulgacao")
	_check(not shop.buy_upgrade(0, "ads"), "divulgacao nao passa do atendente")
	for i in 20:
		_check(shop.buy_upgrade(0, "price"), "vitrine ate 20")
	_check(not shop.buy_upgrade(0, "price") and shop.is_maxed(0, "price"), "teto da vitrine")

	shop = Shop.new()
	shop.coins = 1.0e12
	shop.unlock_collection()
	shop.collections[0].levels.clerk = 5
	shop.unlock_collection()
	for case in [[0, "shelf", 30], [1, "shelf", 30], [0, "clerk", 30], [0, "price", 20], [0, "ads", 10], [0, "stocker", 10],
			[1, "clerk", 30], [1, "price", 20], [1, "ads", 20], [1, "stocker", 10]]:
		shop.collections[case[0]].levels.clerk = 30
		shop.collections[case[0]].levels[case[1]] = case[2] - 1
		_check(shop.buy_upgrade(case[0], case[1]) and not shop.buy_upgrade(case[0], case[1])
				and shop.collections[case[0]].levels[case[1]] == case[2], "teto %s" % [case])

	shop = Shop.new()
	shop.coins = 4999.0
	for i in 5:
		shop.collections[0].levels.clerk = i
	_check(not shop.unlock_collection(), "colecao 2 exige atendente")
	shop.collections[0].levels.clerk = 5
	_check(not shop.unlock_collection(), "colecao 2 exige moedas")
	shop.coins = 5000.0
	_check(shop.unlock_collection() and shop.coins == 0.0 and shop.collections.size() == 2, "libera colecao 2")
	var second = shop.collections[1]
	_check(second.stock == 5 and second.levels.clerk == 0, "colecao 2 tem equipe propria")
	var space_before: int = shop.collections[0].space
	var demand_before: float = shop.collections[0].demand()
	second.levels.shelf = 5
	second.levels.ads = 3
	_check(shop.collections[0].space == space_before and shop.collections[0].demand() == demand_before,
			"colecao 2 nao interfere na 1")
	second.levels.shelf = 0
	second.levels.ads = 0
	_check(shop.upgrade_cost(1, "clerk") == ceilf(50.0 * 20.0 / 3.0), "custo base maior")
	second.levels.clerk = 4
	_check(shop.upgrade_cost(1, "clerk") == ceilf(50.0 * 20.0 / 3.0 * pow(1.25, 4)), "custo sobe 25%")
	shop.coins = 100000.0
	_check(not shop.unlock_collection(), "colecao 3 exige atendente 15 na colecao 2")
	second.levels.clerk = 15
	_check(shop.unlock_collection() and not shop.has_next_collection(), "libera colecao 3")
	_check(shop.collections[2].cost_growth == 1.30, "custo sobe 30% na colecao 3")
	_run(shop, 5.0)
	_check(shop.coins > 0.0, "colecoes vendem juntas")

	shop = Shop.new()
	first = shop.collections[0]
	var small: float = first.demand()
	shop.coins = 1000.0
	for i in 4:
		shop.buy_upgrade(0, "shelf")
	_check(is_equal_approx(first.demand(), small + 4 * first.DEMAND_PER_GROWTH), "clientes crescem com a loja")
	for case in [[0.6, 4.5], [0.8, 4.75], [1.0, 5.0], [1.2, 5.25], [1.4, 5.5]]:
		first.popularity = case[0]
		_check(is_equal_approx(first.price(), case[1]), "preco com popularidade %s" % case[0])
	for case in [[0.5, 0.6], [0.7, 0.6], [0.75, 0.7], [0.8, 0.8], [0.9, 1.0], [0.95, 1.2], [1.0, 1.4]]:
		_check(is_equal_approx(first.popularity_target(case[0]), case[1]), "alvo com %s atendidos" % case[0])

	shop = Shop.new()
	first = shop.collections[0]
	first.stock = 0
	_run(shop, 19.0)
	_check(first.lost_customers == 0 and first.popularity == 1.0, "cliente espera 20s")
	_run(shop, 2.0)
	_check(first.lost_customers == 1 and first.popularity < 1.0, "desistencia reduz popularidade")
	_run(shop, 300.0)
	_check(first.popularity < first.MIN_POPULARITY + 0.01, "piso de popularidade")
	_check(shop.coins == 30.0 and first.stock == 0, "sem estoquista nao repoe")
	first.stock = 1000
	_run(shop, 260.0)
	_check(first.popularity > 1.0 and first.popularity <= first.MAX_POPULARITY, "popularidade se recupera")

	shop = Shop.new()
	first = shop.collections[0]
	first.stock = 0
	first.queue.clear()
	shop.coins = 200.0
	_check(shop.buy_upgrade(0, "stocker"), "contrata estoquista")
	var coins_before := shop.coins
	shop.tick(0.1)
	_check(first.stock == first.low_stock_mark(), "compra de emergencia na hora")
	_check(is_equal_approx(coins_before - shop.coins, first.stock * 3.0 * 1.2), "emergencia custa 20% a mais")
	var emptied := false
	for i in 600:
		shop.tick(0.1)
		emptied = emptied or first.stock <= 0
	_check(not emptied, "com estoquista o estoque nao zera")

	shop = Shop.new()
	shop.collections[0].stock = 0
	shop.coins = 0.0
	shop.tick(0.1)
	_check(shop.restock(0) and shop.collections[0].stock == 1, "nunca trava")

	shop = Shop.new()
	var events := {"sold": 0, "lost": 0, "restocked": 0}
	shop.sold.connect(func(_i, _v): events.sold += 1)
	shop.customers_lost.connect(func(_i, n): events.lost += n)
	shop.restocked.connect(func(_i, _n): events.restocked += 1)
	_run(shop, 60.0)
	shop.restock(0)
	_check(events.sold == 5 and events.lost == shop.collections[0].lost_customers
			and events.restocked == 1, "avisos para a tela")

	_check_maxed()
	_simulate()

	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	_check(scene.get_script() != null, "cena principal carrega")

	print("falhas: %d" % _failures)
	quit(1 if _failures > 0 else 0)


## Com tudo no máximo, nenhuma coleção perde clientes nem deixa a fila impaciente.
func _check_maxed() -> void:
	var shop := Shop.new()
	shop.coins = 1.0e12
	shop.collections[0].levels.clerk = 5
	shop.unlock_collection()
	shop.collections[1].levels.clerk = 15
	shop.unlock_collection()
	for i in 3:
		var item = shop.collections[i]
		for id in Shop.UPGRADES:
			# A coleção 3 ainda não tem todos os tetos: usa 30.
			item.levels[id] = Shop.COLLECTIONS[i].max.get(id, 30)
		item.popularity = item.MAX_POPULARITY
		item.stock = item.space
	var longest := [0.0, 0.0, 0.0]
	for step in 6000:
		shop.tick(0.1)
		for i in 3:
			var queue: Array[float] = shop.collections[i].queue
			if not queue.is_empty():
				longest[i] = maxf(longest[i], queue[0])
	for i in 3:
		var item = shop.collections[i]
		print("maximo colecao %d: chegam %.2f/s caixa %.2f/s maior espera %.1fs desistencias %d" % [
				i + 1, item.demand(), item.service_rate(), longest[i], item.lost_customers])
		_check(item.lost_customers == 0 and longest[i] < 5.0, "colecao %d verde no maximo" % (i + 1))


## Jogador simples, uma compra por segundo, para estimar o tempo até cada coleção.
## Compra o que falta para liberar a próxima; depois, a melhoria mais barata.
func _simulate() -> void:
	var shop := Shop.new()
	var unlocked := 1
	for step in 144000:
		shop.tick(0.1)
		if step % 10 != 0:
			continue
		_play(shop)
		if shop.collections.size() > unlocked:
			unlocked = shop.collections.size()
			print("colecao %d liberada aos %.1f min" % [unlocked, step / 600.0])
		if step % 18000 == 0:
			print("%d min: moedas=%.0f %s" % [step / 600, shop.coins,
				shop.collections.map(func(c): return c.levels.values())])


func _play(shop: Shop) -> void:
	for i in shop.collections.size():
		var item = shop.collections[i]
		if item.levels.stocker == 0:
			if item.stock < 5:
				shop.restock(i)
			shop.buy_upgrade(i, "stocker")
	if shop.has_next_collection():
		if shop.next_collection_requirement().is_empty():
			# Junta para liberar, se não for demorar demais ficar só nisso.
			if shop.unlock_collection():
				return
			var income := 0.0
			for item in shop.collections:
				income += item.sales_rate() * (item.price() - item.cost)
			if (Shop.COLLECTIONS[shop.collections.size()].unlock - shop.coins) / income < 600.0:
				return
		else:
			shop.buy_upgrade(shop.collections.size() - 1, "clerk")

	# Melhoria mais barata em relação ao custo do booster da coleção.
	var best := []
	var best_cost := INF
	for i in shop.collections.size():
		for id in Shop.UPGRADES:
			if shop.is_maxed(i, id) or not shop.missing_requirement(i, id).is_empty():
				continue
			# Estoquista além do necessário não ajuda.
			var item = shop.collections[i]
			if id == "stocker" and item.stocker_amount() >= item.sales_rate() * item.STOCKER_INTERVAL:
				continue
			var cost := shop.upgrade_cost(i, id)
			if cost < best_cost:
				best_cost = cost
				best = [i, id]
	if not best.is_empty():
		shop.buy_upgrade(best[0], best[1])
