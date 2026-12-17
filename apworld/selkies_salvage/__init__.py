import math
from typing import Any, Mapping

from BaseClasses import Item, ItemClassification, Location, Region
from worlds.AutoWorld import World

from . import data
from .options import Goal, SelkieOptions

GAME = "Selkie's Salvage&Co."
SAFE_DIFFICULTY = 4       # ocean cells this close to the middle need nothing special
ECON_SHARE_EDGE = 0.4     # share of all money-making items logic expects for the far edge
ECON_SHARE_SKY = 0.6      # ... and for clearing the sky (three NG+ loops)
# Carry Capacity and value upgrades (Grinder Efficiency, Electrolysis Hoop, Luck) that
# logic expects from these ocean difficulties on, so some always land in early spheres.
CARRY_STEPS = [(5, 1), (7, 2), (9, 3)]
VALUE_STEPS = [(6, 1), (8, 2)]

# Lines another line depends on (their button only shows once you own one).
REQUIRED_LINES = {v[3] for v in data.SHOP.values() if v[3] in data.SHOP}
ITEM_TO_LINE = {v[0]: u for u, v in data.SHOP.items()}


class SelkieItem(Item):
    game = GAME


class SelkieLocation(Location):
    game = GAME


class SelkieWorld(World):
    """
    A first-person physics incremental fishing game: fish up scrap from a flooded
    planet, grind it down, and expand your salvage operation.
    """

    game = GAME
    options_dataclass = SelkieOptions
    options: SelkieOptions

    item_name_to_id = data.ITEM_NAME_TO_ID
    location_name_to_id = data.LOCATION_NAME_TO_ID
    origin_region_name = "Ocean"

    item_name_groups = {
        "Trinkets": set(data.TRINKETS),
        "Upgrades": {v[0] for v in data.SHOP.values()},
    }
    location_name_groups = {
        "Trinkets": {data.trinket_location(t) for t in data.TRINKETS},
        "Cells": {data.cell_location(x, y) for x in range(data.GRID) for y in range(data.GRID)},
        "Shop": {n for n in data.LOCATION_NAME_TO_ID if n.startswith("Shop: ")},
    }

    # ------------------------------------------------------------ setup
    def generate_early(self) -> None:
        cap = self.options.shop_checks_per_upgrade.value
        self.econ_items = [data.SHOP[u][0] for u in data.SHOP if u not in data.NON_ECONOMY and u != data.FUEL_LINE]
        self.max_econ = sum(data.slots(u, cap) for u in data.SHOP if u not in data.NON_ECONOMY and u != data.FUEL_LINE)
        self.max_fuel = data.slots(data.FUEL_LINE, cap)
        self.max_carry = data.slots(data.CARRY_LINE, cap)
        self.max_value = sum(data.slots(u, cap) for u in data.VALUE_LINES)
        goal = self.options.goal.value
        # Only sky goals need more than one firing. Those get one Heaven Buster per
        # firing, and NG+/NG++ cell checks; other goals are a single run.
        self.sky_goal = goal in (Goal.option_sky, Goal.option_ocean_and_sky)
        self.fires = data.MAX_FIRES if self.sky_goal else 1
        self.runs = self.options.cell_check_runs.value if self.sky_goal else 1
        # ocean_and_sky: the Heaven Buster can only be bought with a clean ocean.
        self.clean_before_fire = goal == Goal.option_ocean_and_sky
        # sky: firing sends that run's remaining cell checks.
        self.fire_sends_cells = goal == Goal.option_sky and bool(self.options.heaven_buster_sends_cells)
        self._set_early_items(cap)

    def _set_early_items(self, cap: int) -> None:
        """Guarantee some Carry Capacity and value upgrades land in sphere 1."""
        early: dict[str, int] = {}
        carry = min(self.options.early_carry_capacity.value, data.slots(data.CARRY_LINE, cap))
        if carry:
            early[data.SHOP[data.CARRY_LINE][0]] = carry
        left = {u: data.slots(u, cap) for u in data.VALUE_LINES}
        for _ in range(self.options.early_value_upgrades.value):
            choices = [u for u, n in left.items() if n > 0]
            if not choices:
                break
            u = self.random.choice(choices)
            left[u] -= 1
            name = data.SHOP[u][0]
            early[name] = early.get(name, 0) + 1
        for name, count in early.items():
            self.multiworld.early_items[self.player][name] = \
                self.multiworld.early_items[self.player].get(name, 0) + count

    # ------------------------------------------------------------ logic helpers
    def _econ(self, state) -> int:
        return sum(state.count(n, self.player) for n in self.econ_items)

    def _econ_for_price(self, price: float) -> int:
        tier = min(1.0, max(0.0, math.log10(max(price, 1.0)) / 5))  # 1G -> 0, 100kG -> 1
        return math.floor(tier * ECON_SHARE_EDGE * self.max_econ)

    def _can(self, econ: int, fuel: int = 0, heaven_busters: int = 0, line: int = 0,
             carry: int = 0, value: int = 0):
        p = self.player
        fuel_item = data.SHOP[data.FUEL_LINE][0]
        need_item = data.SHOP[line][0] if line in data.SHOP else None
        carry_item = data.SHOP[data.CARRY_LINE][0]
        value_items = [data.SHOP[u][0] for u in data.VALUE_LINES]
        carry = min(carry, self.max_carry)
        value = min(value, self.max_value)
        return lambda state: (self._econ(state) >= econ
                              and state.count(fuel_item, p) >= fuel
                              and state.count(data.HEAVEN_BUSTER, p) >= heaven_busters
                              and state.count(carry_item, p) >= carry
                              and (value == 0 or sum(state.count(n, p) for n in value_items) >= value)
                              and (need_item is None or state.has(need_item, p)))

    @staticmethod
    def _step(steps, d: int) -> int:
        """Requirement from a [(difficulty, count), ...] table for difficulty d."""
        need = 0
        for at, count in steps:
            if d >= at:
                need = count
        return need

    def _ocean_rule(self, d: int, run: int = 0):
        """Cell of difficulty d in run 0/1/2. Later runs need one more Heaven Buster each
        (to get there) and a stronger operation (the game makes the ocean dirtier each NG+)."""
        frac = max(0, d - SAFE_DIFFICULTY) / (16 - SAFE_DIFFICULTY)
        share = min(0.9, frac * ECON_SHARE_EDGE + 0.1 * run)
        return self._can(math.floor(share * self.max_econ),
                         math.ceil(frac * 0.67 * self.max_fuel), heaven_busters=run,
                         carry=self._step(CARRY_STEPS, d), value=self._step(VALUE_STEPS, d))

    def _fire_rule(self, n: int):
        """n-th firing: needs n Heaven Busters and 50,000 G x n (and a clean ocean that run,
        for ocean_and_sky)."""
        can_pay = self._can(self._econ_for_price(50000 * n), math.ceil(0.25 * self.max_fuel), heaven_busters=n,
                            carry=2, value=1)
        if not self.clean_before_fire:
            return can_pay
        clean = self._ocean_rule(16, n - 1)
        return lambda state: can_pay(state) and clean(state)

    # ------------------------------------------------------------ generation
    def create_item(self, name: str) -> SelkieItem:
        line = ITEM_TO_LINE.get(name)
        if name == data.HEAVEN_BUSTER or name in self.econ_items_all() or line in REQUIRED_LINES \
                or line == data.FUEL_LINE:
            cls = ItemClassification.progression
        elif line is not None or name in data.TRINKETS:
            cls = ItemClassification.useful
        else:
            cls = ItemClassification.filler
        return SelkieItem(name, cls, self.item_name_to_id.get(name), self.player)

    @staticmethod
    def econ_items_all() -> set[str]:
        return {data.SHOP[u][0] for u in data.SHOP if u not in data.NON_ECONOMY and u != data.FUEL_LINE}

    def get_filler_item_name(self) -> str:
        if self.random.randrange(100) < self.options.treasure_point_weight.value:
            return data.TREASURE_POINT
        return data.GOLD_BUNDLE

    def _add(self, region: Region, name: str, address: int | None) -> SelkieLocation:
        loc = SelkieLocation(self.player, name, address, region)
        region.locations.append(loc)
        return loc

    def _event(self, region: Region, name: str) -> None:
        self._add(region, name, None).place_locked_item(
            SelkieItem(name, ItemClassification.progression, None, self.player))

    def _shop_lines(self):
        """Shop lines that have checks in this seed."""
        for u, (_, _, _, _, ng) in data.SHOP.items():
            if ng and not self.options.ng_plus_shop_checks:
                continue
            yield u

    def create_regions(self) -> None:
        ocean = Region(self.origin_region_name, self.player, self.multiworld)
        self.multiworld.regions.append(ocean)
        names = [data.trinket_location(t) for t in data.TRINKETS]
        for run in range(self.runs):
            names += [data.cell_location(x, y, run) for x in range(data.GRID) for y in range(data.GRID)]
        names += [data.fire_location(n) for n in range(1, self.fires + 1)]
        cap = self.options.shop_checks_per_upgrade.value
        for u in self._shop_lines():
            names += [data.shop_location(u, s) for s in range(1, data.slots(u, cap) + 1)]
        for name in names:
            self._add(ocean, name, self.location_name_to_id[name])
        for event in ("Ocean Pollution Cleared", "Victory"):
            self._event(ocean, event)
        if self.sky_goal:
            self._event(ocean, "Sky Pollution Cleared")

    def create_items(self) -> None:
        cap = self.options.shop_checks_per_upgrade.value
        pool: list[Item] = []
        for u, (name, *_rest) in data.SHOP.items():
            pool += [self.create_item(name) for _ in range(data.slots(u, cap))]
        pool += [self.create_item(t) for t in data.TRINKETS]
        pool += [self.create_item(data.HEAVEN_BUSTER) for _ in range(self.fires)]
        n_locations = len(self.multiworld.get_unfilled_locations(self.player))
        pool += [self.create_item(self.get_filler_item_name()) for _ in range(n_locations - len(pool))]
        self.multiworld.itempool += pool

    def set_rules(self) -> None:
        cap = self.options.shop_checks_per_upgrade.value
        fire = self._fire_rule(1)

        for u in self._shop_lines():
            _, _, _, req, ng = data.SHOP[u]
            for s in range(data.slots(u, cap)):
                loc = self.get_location(data.shop_location(u, s + 1))
                if ng:
                    loc.access_rule = fire  # the NG+ shop opens after firing the Heaven Buster
                else:
                    need = 0 if self.options.open_shop else req
                    loc.access_rule = self._can(self._econ_for_price(data.slot_price(u, s, cap)), line=need)

        for run in range(self.runs):
            for x in range(data.GRID):
                for y in range(data.GRID):
                    rule = self._ocean_rule(data.difficulty(x, y), run)
                    if self.fire_sends_cells and run < self.fires:
                        # Either clear it, or fire the Heaven Buster that ends this run.
                        clear, fire_n = rule, self._fire_rule(run + 1)
                        rule = lambda state, c=clear, f=fire_n: c(state) or f(state)
                    self.get_location(data.cell_location(x, y, run)).access_rule = rule
        for t, (_, (x, y)) in data.TRINKETS.items():
            self.get_location(data.trinket_location(t)).access_rule = self._ocean_rule(data.difficulty(x, y))

        for n in range(1, self.fires + 1):
            self.get_location(data.fire_location(n)).access_rule = self._fire_rule(n)
        # Ocean goal: every cell check, in every run that has them.
        self.get_location("Ocean Pollution Cleared").access_rule = self._ocean_rule(16, self.runs - 1)
        if self.sky_goal:
            self.get_location("Sky Pollution Cleared").access_rule = self._can(
                math.floor(ECON_SHARE_SKY * self.max_econ), math.ceil(0.5 * self.max_fuel),
                heaven_busters=data.MAX_FIRES)

        p = self.player
        goal = self.options.goal.value
        if goal == Goal.option_heaven_buster:
            victory = fire
        elif goal == Goal.option_ocean:
            victory = lambda state: state.has("Ocean Pollution Cleared", p)
        elif goal == Goal.option_sky:
            victory = lambda state: state.has("Sky Pollution Cleared", p)
        else:
            victory = lambda state: state.has_all(("Ocean Pollution Cleared", "Sky Pollution Cleared"), p)
        self.get_location("Victory").access_rule = victory
        self.multiworld.completion_condition[p] = lambda state: state.has("Victory", p)

    def fill_slot_data(self) -> Mapping[str, Any]:
        cap = self.options.shop_checks_per_upgrade.value
        return {
            "goal": self.options.goal.value,
            "cell_check_runs": self.runs,
            "heaven_busters": self.fires,
            "clean_before_fire": self.clean_before_fire,
            "fire_sends_cells": self.fire_sends_cells,
            "shop_checks_per_upgrade": cap,
            "ng_plus_shop_checks": self.options.ng_plus_shop_checks.value,
            "open_shop": self.options.open_shop.value,
            # upgrade id -> [item name, levels, checks/items, NG+ shop?]; the game mod reads this.
            "shop": {str(u): [v[0], v[1], data.slots(u, cap), v[4]] for u, v in data.SHOP.items()},
        }
