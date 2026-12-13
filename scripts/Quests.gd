extends Node
## Coin earning quests.
##
## The player always has one small goal. Finishing it pays a bonus and the next
## quest starts, so there is always a reason to keep driving. The list loops.

signal changed(text: String)
signal completed(title: String, reward: int)

const QUESTS := [
	{"kind": "coins", "goal": 5, "reward": 250, "text": "Collect 5 coins"},
	{"kind": "drift", "goal": 120, "reward": 400, "text": "Score 120 drift points"},
	{"kind": "coins", "goal": 12, "reward": 600, "text": "Collect 12 coins"},
	{"kind": "speed", "goal": 110, "reward": 800, "text": "Hit 110 km/h in the speed trap"},
	{"kind": "drift", "goal": 300, "reward": 900, "text": "Score 300 drift points"},
	{"kind": "coins", "goal": 20, "reward": 1200, "text": "Collect 20 coins"},
]

var index := 0
var progress := 0.0


## Call once, after the HUD is ready to receive the text.
func start() -> void:
	index = 0
	progress = 0.0
	_publish()


func current() -> Dictionary:
	return QUESTS[index]


## Short line for the HUD.
func get_text() -> String:
	var quest := current()
	var goal: int = quest.goal
	var reward: int = quest.reward
	return "QUEST   %s   %d/%d   +$%d" % [String(quest.text), int(minf(progress, goal)), goal, reward]


func on_coin() -> void:
	_add(1.0)


func on_drift(points: float) -> void:
	_add(points)


func on_speed(kmh: float) -> void:
	if String(current().kind) != "speed":
		return
	progress = maxf(progress, kmh)
	_check()


func _add(amount: float) -> void:
	if amount <= 0.0:
		return
	var kind := String(current().kind)
	if kind != "coins" and kind != "drift":
		return
	progress += amount
	_check()


func _check() -> void:
	var quest := current()
	if progress < float(quest.goal):
		_publish()
		return
	# Pay the bonus, then move to the next quest.
	GameState.add_cash(int(quest.reward))
	completed.emit(String(quest.text), int(quest.reward))
	index = (index + 1) % QUESTS.size()
	progress = 0.0
	_publish()


func _publish() -> void:
	changed.emit(get_text())
