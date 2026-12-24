extends Node
## Global game data (autoload "GameState").
##
## Owns: cash, the garage cars, owned cars, the current car, upgrade levels
## and paint. Everything here is saved to user://apex_save.json.
##
## Tuning lives in the dictionaries below so this prototype is easy to expand.

signal cash_changed(value: int)
signal garage_changed

const SAVE_PATH := "user://apex_save.json"
const START_CASH := 2000
const MAX_LEVEL := 3
const UPGRADE_COSTS := [800, 1600, 2600]  # cost for level 1, 2, 3

var paint_colors: Array = [
	Color(0.86, 0.18, 0.16),  # red
	Color(0.16, 0.42, 0.92),  # blue
	Color(0.97, 0.82, 0.18),  # yellow
]


# Eight real-name cars in the style of a Forza Horizon roster. Values are
# arcade numbers, not real physics.
# Index 0 is the free starter car; the others are bought in the garage.
# Visual keys (cabin_size, cabin_z, stripe, spoiler, rim) give each car its own
# shape. Paint colours and upgrades still apply on top of them.
var cars: Array = [
	{
		"name": "2023 Nissan Z Performance",
		"engine": "i4",          # sound set: "v8" or "i4"
		"engine_pitch": 0.92,   # rpm tone shift for this car
		"price": 1500,
		"drivetrain": "AWD",   # AWD = planted; RWD = slides under power
		"accel": 13.0,          # forward acceleration in m/s^2
		"top_speed": 32.0,      # m/s (~115 km/h)
		"reverse_speed": 9.0,
		"turn_rate": 2.10,      # rad/s
		"grip": 13.0,           # lateral grip (higher = less slide)
		"drift_grip": 2.6,      # lateral grip while the handbrake is held
		"body_size": Vector3(1.90, 0.90, 4.35),
		"cabin_size": Vector3(1.50, 0.54, 1.90),
		"cabin_z": -0.10,
		"stripe": Color(0.92, 0.94, 0.98),
		"spoiler": true,
		"rim": Color(0.72, 0.74, 0.80),
		"color": Color(0.86, 0.88, 0.92),
	},
	{
		"name": "1997 Mazda RX-7 Type RS",
		"engine": "i4",          # sound set: "v8" or "i4"
		"engine_pitch": 1.15,   # rpm tone shift for this car
		"price": 4000,
		"drivetrain": "RWD",
		"accel": 17.0,
		"top_speed": 38.0,      # m/s (~137 km/h)
		"reverse_speed": 10.0,
		"turn_rate": 2.50,
		"grip": 11.0,
		"drift_grip": 1.6,
		"body_size": Vector3(1.95, 0.80, 4.00),
		"cabin_size": Vector3(1.45, 0.50, 1.70),
		"cabin_z": -0.05,
		"stripe": Color(0.10, 0.10, 0.12),
		"spoiler": true,
		"rim": Color(0.86, 0.87, 0.90),
		"color": Color(0.95, 0.42, 0.10),
	},
	{
		"name": "2024 Ford Mustang Dark Horse",
		"engine": "v8",          # sound set: "v8" or "i4"
		"engine_pitch": 0.90,   # rpm tone shift for this car
		"price": 6000,
		"drivetrain": "RWD",
		"accel": 19.0,
		"top_speed": 41.0,
		"reverse_speed": 10.0,
		"turn_rate": 2.35,
		"grip": 12.5,
		"drift_grip": 1.9,
		"body_size": Vector3(2.00, 0.86, 4.55),
		"cabin_size": Vector3(1.50, 0.52, 1.70),
		"cabin_z": 0.28,
		"stripe": Color(0.96, 0.96, 0.96),
		"spoiler": false,
		"rim": Color(0.20, 0.20, 0.22),
		"color": Color(0.12, 0.20, 0.46),
	},
	{
		"name": "2022 Subaru WRX STI",
		"engine": "i4",          # sound set: "v8" or "i4"
		"engine_pitch": 0.96,   # rpm tone shift for this car
		"price": 8500,
		"drivetrain": "AWD",
		"accel": 18.5,
		"top_speed": 39.0,
		"reverse_speed": 11.0,
		"turn_rate": 2.70,
		"grip": 14.5,
		"drift_grip": 2.4,
		"body_size": Vector3(1.85, 0.92, 4.05),
		"cabin_size": Vector3(1.55, 0.58, 2.10),
		"cabin_z": -0.12,
		"stripe": Color(0.10, 0.28, 0.75),
		"spoiler": true,
		"rim": Color(0.86, 0.72, 0.20),
		"color": Color(0.92, 0.94, 0.95),
	},
	{
		"name": "2020 Toyota GR Supra 3.0",
		"engine": "i4",          # sound set: "v8" or "i4"
		"engine_pitch": 0.88,   # rpm tone shift for this car
		"price": 12000,
		"drivetrain": "RWD",
		"accel": 21.0,
		"top_speed": 44.0,
		"reverse_speed": 11.0,
		"turn_rate": 2.65,
		"grip": 10.5,
		"drift_grip": 1.4,
		"body_size": Vector3(1.95, 0.78, 4.25),
		"cabin_size": Vector3(1.42, 0.52, 1.65),
		"cabin_z": -0.05,
		"stripe": Color(0.06, 0.06, 0.07),
		"spoiler": true,
		"rim": Color(0.76, 0.77, 0.81),
		"color": Color(0.78, 0.10, 0.12),
	},
	{
		"name": "2023 Porsche 911 Turbo S",
		"engine": "i4",          # sound set: "v8" or "i4"
		"engine_pitch": 0.94,   # rpm tone shift for this car
		"price": 20000,
		"drivetrain": "AWD",
		"accel": 24.0,
		"top_speed": 52.0,
		"reverse_speed": 12.0,
		"turn_rate": 2.55,
		"grip": 15.0,
		"drift_grip": 2.2,
		"body_size": Vector3(2.05, 0.74, 4.40),
		"cabin_size": Vector3(1.40, 0.50, 1.85),
		"cabin_z": 0.10,
		"stripe": Color(0.95, 0.80, 0.20),
		"spoiler": true,
		"rim": Color(0.90, 0.90, 0.92),
		"color": Color(0.66, 0.70, 0.76),
	},
	{
		"name": "1986 Toyota Sprinter Trueno",
		"engine": "i4",          # sound set: "v8" or "i4"
		"engine_pitch": 1.12,   # rpm tone shift for this car
		"price": 30000,
		"drivetrain": "RWD",
		"accel": 23.0,
		"top_speed": 47.0,
		"reverse_speed": 12.0,
		"turn_rate": 2.85,
		"grip": 9.5,
		"drift_grip": 1.2,
		"body_size": Vector3(2.00, 0.76, 4.30),
		"cabin_size": Vector3(1.45, 0.54, 1.95),
		"cabin_z": 0.05,
		"stripe": Color(0.08, 0.08, 0.09),
		"spoiler": false,
		"rim": Color(0.80, 0.80, 0.82),
		"color": Color(0.95, 0.95, 0.93),
	},
	{
		# Yellow Lamborghini with its own low-poly wedge body (Car.gd).
		"name": "2023 Lamborghini Aventador SVJ",
		"engine": "v8",          # sound set: "v8" or "i4"
		"engine_pitch": 0.84,   # rpm tone shift for this car
		"price": 50000,
		"drivetrain": "AWD",
		"accel": 32.0,
		"top_speed": 97.22,     # m/s = 350 km/h, this car only
		"reverse_speed": 13.0,
		"turn_rate": 2.60,
		"grip": 16.0,
		"drift_grip": 2.3,
		"body_size": Vector3(2.10, 0.78, 4.70),
		"cabin_size": Vector3(1.40, 0.40, 1.70),
		"cabin_z": 0.20,
		"stripe": Color(0.93, 0.73, 0.20),
		"spoiler": false,
		"rim": Color(0.88, 0.88, 0.90),
		"color": Color(0.92, 0.71, 0.22),
		"custom_body": "lambo",
	},
]

# --- Saved state ---
var cash: int = START_CASH
var owned: Array = [0]       # indexes into `cars`
var current_car: int = 0
var engine_level: int = 0
var tire_level: int = 0
var paint: int = 0


func _ready() -> void:
	_load()


# ---------------------------------------------------------------- stats ----

## Full driving stats for the current car, with upgrades applied.
func get_stats() -> Dictionary:
	var stats: Dictionary = cars[current_car].duplicate(true)

	# Engine Boost: top speed + accel.
	stats.accel *= 1.0 + 0.12 * engine_level
	stats.top_speed *= 1.0 + 0.10 * engine_level

	# Drift Tires: quicker turn-in and less lateral grip (easier slides).
	stats.turn_rate *= 1.0 + 0.08 * tire_level
	stats.grip *= 1.0 - 0.05 * tire_level
	stats.drift_grip *= maxf(0.45, 1.0 - 0.18 * tire_level)

	stats.color = paint_colors[paint]
	return stats


# --------------------------------------------------------------- money ----

func add_cash(amount: int) -> void:
	cash += amount
	cash_changed.emit(cash)
	save()


# ------------------------------------------------------------- purchase ----

## Buy the car if needed, then make it the current car.
## Returns a short message for the HUD.
func select_car(index: int) -> String:
	if index < 0 or index >= cars.size():
		return "Unknown car."
	var car_name: String = cars[index].name

	if owned.has(index):
		current_car = index
		garage_changed.emit()
		save()
		return "Selected %s." % car_name

	var price: int = cars[index].price
	if cash < price:
		return "Need $%d more for the %s." % [price - cash, car_name]

	cash -= price
	owned.append(index)
	current_car = index
	cash_changed.emit(cash)
	garage_changed.emit()
	save()
	return "Bought the %s." % car_name


## kind is "engine" or "tires". Returns a short message for the HUD.
func buy_upgrade(kind: String) -> String:
	var level: int = engine_level if kind == "engine" else tire_level
	var label: String = "Engine Boost" if kind == "engine" else "Drift Tires"

	if level >= MAX_LEVEL:
		return "%s is already max level." % label

	var cost: int = UPGRADE_COSTS[level]
	if cash < cost:
		return "Need $%d more for %s level %d." % [cost - cash, label, level + 1]

	cash -= cost
	if kind == "engine":
		engine_level += 1
	else:
		tire_level += 1
	cash_changed.emit(cash)
	garage_changed.emit()
	save()
	return "%s is now level %d." % [label, level + 1]


func set_paint(index: int) -> void:
	paint = clampi(index, 0, paint_colors.size() - 1)
	garage_changed.emit()
	save()


# ------------------------------------------------------------- developer ---

## Give every car, without changing which one is in use.
func unlock_all_cars() -> void:
	for index in cars.size():
		if not owned.has(index):
			owned.append(index)
	garage_changed.emit()
	save()


func max_upgrades() -> void:
	engine_level = MAX_LEVEL
	tire_level = MAX_LEVEL
	garage_changed.emit()
	save()


## Back to a fresh save. Used only from the Developer panel.
func reset_save() -> void:
	cash = START_CASH
	owned = [0]
	current_car = 0
	engine_level = 0
	tire_level = 0
	paint = 0
	cash_changed.emit(cash)
	garage_changed.emit()
	save()


func upgrade_cost(level: int) -> int:
	return UPGRADE_COSTS[clampi(level, 0, MAX_LEVEL - 1)]


# ----------------------------------------------------------------- save ----

func save() -> void:
	var data := {
		"cash": cash,
		"owned": owned,
		"current_car": current_car,
		"engine_level": engine_level,
		"tire_level": tire_level,
		"paint": paint,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Could not write save file.")
		return
	file.store_string(JSON.stringify(data))
	file.close()


func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return

	cash = int(parsed.get("cash", START_CASH))
	current_car = clampi(int(parsed.get("current_car", 0)), 0, cars.size() - 1)
	engine_level = clampi(int(parsed.get("engine_level", 0)), 0, MAX_LEVEL)
	tire_level = clampi(int(parsed.get("tire_level", 0)), 0, MAX_LEVEL)
	paint = clampi(int(parsed.get("paint", 0)), 0, paint_colors.size() - 1)

	owned = [0]
	for value in parsed.get("owned", [0]):
		var index := int(value)
		if index >= 0 and index < cars.size() and not owned.has(index):
			owned.append(index)
