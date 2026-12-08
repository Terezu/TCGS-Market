extends RefCounted
## Uma coleção à venda, com fila, equipe, melhorias e popularidade próprias.
## Não mexe em moedas: compras e vendas passam pelo Shop.

## Segundos que um cliente espera antes de desistir.
const PATIENCE := 20.0
## O limite da fila passa da paciência para a sobrecarga aparecer como desistência.
const QUEUE_SECONDS := 30.0
const MIN_POPULARITY := 0.6
const MAX_POPULARITY := 1.4
## Alvo da popularidade conforme a fração de clientes atendidos.
const POPULARITY_TARGETS := [[0.7, 0.6], [0.8, 0.8], [0.9, 1.0], [0.95, 1.2], [1.0, 1.4]]
## Memória do atendimento recente e ritmo da popularidade, em segundos.
const SERVICE_MEMORY := 30.0
const POPULARITY_RESPONSE := 45.0
## 40 pontos de popularidade valem 10% no preço.
const PRICE_PER_POPULARITY := 0.25
## O estoquista faz entregas grandes e espaçadas.
const STOCKER_INTERVAL := 20.0
const STOCKER_PER_LEVEL := 12
## Estoque baixo: o que o caixa vende em alguns segundos, com um mínimo.
const LOW_STOCK_SECONDS := 2.0
const LOW_STOCK_MIN := 5
const BASE_DEMAND := 0.4
const DEMAND_PER_GROWTH := 0.03
const DEMAND_PER_AD := 0.2

var name: String
var cost: float
var base_price: float
## Procura em relação à primeira coleção.
var demand_factor: float
var cost_growth: float
## Multiplica o custo base das melhorias.
var upgrade_scale: float

var stock := 0
## Capacidade da prateleira desta coleção.
var space: int:
	get:
		return 20 + 10 * levels.shelf
## Tempo de espera de cada cliente, do mais antigo ao mais novo.
var queue: Array[float] = [0.0]
var popularity := 1.0
var lost_customers := 0
var levels := {"shelf": 0, "ads": 0, "price": 0, "clerk": 0, "stocker": 0}

var _recent_served := 0.0
var _recent_lost := 0.0
var _arrival := 0.0
var _service := 0.0
var _stocking := 0.0


func _init(data: Dictionary) -> void:
	name = data.name
	cost = data.cost
	base_price = data.price
	demand_factor = data.demand
	cost_growth = data.growth
	upgrade_scale = data.scale


## Tamanho da loja para esta coleção: níveis comprados, fora a Divulgação.
func growth() -> int:
	return levels.shelf + levels.price + levels.clerk + levels.stocker


## Chegada sem o efeito da popularidade.
func base_demand() -> float:
	return (BASE_DEMAND + DEMAND_PER_GROWTH * growth() + DEMAND_PER_AD * levels.ads) * demand_factor


## Clientes por segundo.
func demand() -> float:
	return base_demand() * popularity


## Vendas por segundo que o caixa consegue atender.
func service_rate() -> float:
	return 0.4 + 0.25 * levels.clerk


## Ritmo real de vendas enquanto houver estoque.
func sales_rate() -> float:
	return minf(demand(), service_rate())


func max_queue() -> int:
	return ceili(service_rate() * QUEUE_SECONDS - 0.001) + 2


func price() -> float:
	return base_price * (1.0 + 0.1 * levels.price) * (1.0 + popularity_price_bonus())


## Ajuste do preço pela popularidade: de -10% (60%) a +10% (140%), zero em 100%.
func popularity_price_bonus() -> float:
	return (popularity - 1.0) * PRICE_PER_POPULARITY


## Boosters que o estoquista compra a cada entrega.
func stocker_amount() -> int:
	return STOCKER_PER_LEVEL * levels.stocker


## Abaixo disso o estoquista faz uma compra pequena na hora.
func low_stock_mark() -> int:
	return maxi(LOW_STOCK_MIN, ceili(service_rate() * LOW_STOCK_SECONDS))


func seconds_to_delivery() -> float:
	return STOCKER_INTERVAL - _stocking


## Fração dos clientes recentes que foi atendida; -1 sem movimento.
func served_ratio() -> float:
	var total := _recent_served + _recent_lost
	return _recent_served / total if total > 0.5 else -1.0


func popularity_target(ratio: float) -> float:
	var last: Array = POPULARITY_TARGETS[0]
	for point in POPULARITY_TARGETS:
		if ratio <= point[0]:
			if point == last:
				return point[1]
			return remap(ratio, last[0], point[0], last[1], point[1])
		last = point
	return last[1]


## Clientes chegam e os impacientes desistem.
func move_queue(delta: float) -> void:
	_arrival += demand() * delta
	while _arrival >= 1.0:
		_arrival -= 1.0
		# Com a fila cheia o cliente nem entra, sem afetar a popularidade.
		if queue.size() < max_queue():
			queue.append(0.0)

	for i in queue.size():
		queue[i] += delta
	while not queue.is_empty() and queue[0] >= PATIENCE:
		queue.pop_front()
		lost_customers += 1
		_recent_lost += 1.0


## Avança o relógio do estoquista; verdadeiro quando é hora da entrega.
func delivery_due(delta: float) -> bool:
	if levels.stocker == 0:
		return false
	_stocking += delta
	if _stocking < STOCKER_INTERVAL:
		return false
	_stocking = 0.0
	return true


## Avança o caixa; devolve quantos clientes foram atendidos.
func serve(delta: float) -> int:
	# O caixa parado não acumula atendimentos.
	_service += service_rate() * delta
	var served := 0
	while _service >= 1.0 and stock > 0 and not queue.is_empty():
		_service -= 1.0
		stock -= 1
		queue.pop_front()
		_recent_served += 1.0
		served += 1
	_service = minf(_service, 1.0)
	return served


func update_popularity(delta: float) -> void:
	var ratio := served_ratio()
	# Sem clientes no período, a popularidade fica parada.
	if ratio >= 0.0:
		popularity = lerpf(popularity, popularity_target(ratio), 1.0 - exp(-delta / POPULARITY_RESPONSE))
	var keep := exp(-delta / SERVICE_MEMORY)
	_recent_served *= keep
	_recent_lost *= keep
