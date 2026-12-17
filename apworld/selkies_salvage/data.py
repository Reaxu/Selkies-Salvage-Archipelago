"""Game data for Selkie's Salvage&Co., read from the game's own scripts and shop scene."""

# Shop upgrade lines: game upgrade id -> (item name, levels, base price, required upgrade id, NG+ shop?)
# "required" is the upgrade you must own before the game shows the button (0 = none).
SHOP: dict[int, tuple[str, int, float, int, bool]] = {
    1: ('Carry Capacity', 249, 0.2, 0, False),
    3: ('Handgun Module', 1, 20.0, 7, False),
    4: ('Handgun Efficiency', 10, 5.0, 3, False),
    5: ('Grab Range', 20, 10.0, 1, False),
    7: ('Electrolysis Hoop', 1, 10.0, 14, False),
    8: ('Shotgun Module', 1, 150.0, 25, False),
    9: ('Shotgun Efficiency', 10, 25.0, 8, False),
    14: ('Fishing Speed', 25, 1.0, 43, False),
    15: ('Fisher Hand', 20, 5.0, 14, False),
    16: ('Perfect Catcher', 20, 15.0, 15, False),
    17: ('Auto Fisher', 10, 250.0, 32, False),
    18: ('Auto Fisher Weight', 10, 300.0, 17, False),
    20: ('Auto Fisher Speed', 10, 200.0, 17, False),
    21: ('Grinder Efficiency', 5, 250.0, 17, False),
    22: ('Trickshot Efficiency', 4, 250.0, 8, False),
    23: ('Grinder Magnet', 1, 100000.0, 21, False),
    24: ('Luck', 10, 10.0, 43, False),
    25: ('Bloon Finder', 10, 15.0, 3, False),
    26: ('Bloon Size', 10, 10.0, 25, False),
    27: ('Hoop Size', 4, 30.0, 7, False),
    28: ('Hoop Efficiency', 4, 30.0, 7, False),
    29: ('Bubble Zone Chance', 5, 20.0, 32, False),
    30: ('Bubble Zone Size', 20, 10.0, 29, False),
    31: ('Bubble Zone Duration', 5, 15.0, 29, False),
    32: ('Fishnet', 1, 20.0, 5, False),
    33: ('Fishnet Speed', 10, 20.0, 32, False),
    34: ('Fishnet Capacity', 40, 5.0, 32, False),
    35: ('Drill', 5, 30.0, 3, False),
    36: ('Drill Capacity', 20, 5.0, 35, False),
    37: ('Drill Speed', 10, 25.0, 35, False),
    38: ('Overclock', 1, 500.0, 32, False),
    39: ('Overclock Duration', 6, 15.0, 38, False),
    40: ('Overclock Cooldown', 10, 15.0, 38, False),
    41: ('Overclock Power', 4, 500.0, 38, False),
    43: ('Fishing Capacity', 99, 0.5, 0, False),
    44: ('Boat Fuel', 18, 8.0, 1, False),
    66: ('Boat Speed Upgrade', 1, 50000.0, 21, False),
    67: ('Handgun Full-Auto', 1, 10000.0, 4, False),
    45: ('Additional Magnet Bait', 3, 10.0, 0, True),
    46: ('Perfect Auto Fishers', 5, 5.0, 0, True),
    47: ('Twin Auto Fisher', 5, 5.0, 0, True),
    48: ('Starter Drill', 5, 1.0, 0, True),
    49: ('Resource Plus', 5, 5.0, 0, True),
    50: ('Double Net', 1, 5.0, 0, True),
    51: ('Loaded Catch', 1, 5.0, 0, True),
    52: ('Treasure Hunter', 1, 5.0, 0, True),
    53: ('Starter Magnet', 1, 20.0, 0, True),
    54: ('Starter Overclock', 1, 5.0, 0, True),
    57: ('x2 Bloons', 1, 10.0, 0, True),
    59: ('Cleaning Speed', 5, 5.0, 0, True),
    64: ('Bloon Frenzy', 5, 10.0, 0, True),
    65: ('Move Speed', 4, 10.0, 0, True),
}
MAX_SLOTS = 25  # most checks any one line can have (the option's upper limit)

# Lines that don't help you earn (weapons, bloons, trick shots, boat speed).
NON_ECONOMY = {3, 4, 8, 9, 22, 25, 26, 67, 66, 57, 64, 65}
FUEL_LINE = 44

# Upgrades that raise what garbage is worth (by the game's own descriptions), for
# the early_value_upgrades option. Hoop Efficiency is left out: it does nothing
# until you have the Electrolysis Hoop.
CARRY_LINE = 1
VALUE_LINES = [21, 7, 24]  # Grinder Efficiency, Electrolysis Hoop, Luck

# Heaven Buster (MEGA_WEAPON, id 63): the item unlocks the shop button; you still pay for it.
HEAVEN_BUSTER = "Heaven Buster"

# Trinket item name -> (game trinket enum id, cell (x, y) of its ring, 0-based)
TRINKETS: dict[str, tuple[int, tuple[int, int]]] = {
    "Glowing Ore": (0, (0, 0)),
    "Wolf Figure": (1, (10, 11)),
    "Dragon Figure": (2, (8, 15)),
    "Rabbit Figure": (3, (13, 8)),
    "Avian Figure": (4, (15, 15)),
    "Chessboard": (5, (9, 0)),
    "Die": (6, (13, 2)),
    "Lava Lamp": (7, (4, 8)),
    "Four Leaf Clover Pin": (8, (0, 15)),
    "Basketball": (9, (6, 10)),
    "Drill Trinket": (10, (12, 4)),
    "Fishing Net Trinket": (11, (3, 3)),
    "Metal Detector": (12, (8, 6)),
    "Magnet": (13, (6, 4)),
    "Chair": (14, (3, 11)),
    "Satellite": (15, (12, 10)),
    "Conductor Hat": (16, (1, 7)),
    "Recycling for Dummies": (17, (10, 4)),
    "Ship's Wheel": (18, (11, 7)),
    "Dart": (19, (5, 13)),
}

GOLD_BUNDLE = "Gold Bundle"
TREASURE_POINT = "Treasure Point"
FILLER_ITEMS = [GOLD_BUNDLE, TREASURE_POINT]

GRID = 16
FIRE_HEAVEN_BUSTER = "Fire Heaven Buster"


def slots(upg: int, cap: int) -> int:
    """How many checks (and items) a shop line has with this cap."""
    return min(SHOP[upg][1], cap)


def slot_price(upg: int, slot: int, cap: int) -> float:
    """Price of buying check `slot` (0-based): the game's price for the first level it stands for."""
    _, levels, base, _, ng = SHOP[upg]
    q = slot * levels // slots(upg, cap)
    if ng:
        return base * 3 * (1 + 0.5 * q)  # Treasure Points
    return base * (1 + q + q * q)


def difficulty(x: int, y: int) -> int:
    """The game's own ocean difficulty: distance from the middle of the map (0-16)."""
    return abs(8 - x) + abs(8 - y)


MAX_RUNS = 3  # the first run, NG+ and NG++ can have cell checks
MAX_FIRES = 3  # Heaven Buster firings that can be checks (three clear the sky)
RUN_PREFIX = ["", "NG+ ", "NG++ "]


def cell_location(x: int, y: int, run: int = 0) -> str:
    """Matches the game's "CELL x,y CLEARED" message (1-based). run 0 = first run, 1 = NG+, 2 = NG++."""
    return f"{RUN_PREFIX[run]}Cell {x + 1},{y + 1}"


def fire_location(n: int) -> str:
    """n-th firing of the Heaven Buster (1-based)."""
    return FIRE_HEAVEN_BUSTER if n == 1 else f"{FIRE_HEAVEN_BUSTER} {n}"


def trinket_location(t: str) -> str:
    return f"Trinket: {t}"


def shop_location(upg: int, slot: int) -> str:
    """slot is 1-based."""
    return f"Shop: {SHOP[upg][0]} {slot}"


BASE_ID = 0x5E1_0000

ITEM_NAME_TO_ID: dict[str, int] = {}
for _i, _name in enumerate([*(v[0] for v in SHOP.values()), *TRINKETS, HEAVEN_BUSTER, *FILLER_ITEMS]):
    ITEM_NAME_TO_ID[_name] = BASE_ID + _i

LOCATION_NAME_TO_ID: dict[str, int] = {}
_next = BASE_ID
for _t in TRINKETS:
    LOCATION_NAME_TO_ID[trinket_location(_t)] = _next
    _next += 1
for _x in range(GRID):
    for _y in range(GRID):
        LOCATION_NAME_TO_ID[cell_location(_x, _y)] = _next
        _next += 1
LOCATION_NAME_TO_ID[FIRE_HEAVEN_BUSTER] = _next
_next += 1
for _u in SHOP:
    for _s in range(1, min(SHOP[_u][1], MAX_SLOTS) + 1):
        LOCATION_NAME_TO_ID[shop_location(_u, _s)] = _next
        _next += 1
# Added in 0.4.0 (kept at the end so earlier ids don't change)
for _r in range(1, MAX_RUNS):
    for _x in range(GRID):
        for _y in range(GRID):
            LOCATION_NAME_TO_ID[cell_location(_x, _y, _r)] = _next
            _next += 1
for _n in range(2, MAX_FIRES + 1):
    LOCATION_NAME_TO_ID[fire_location(_n)] = _next
    _next += 1
