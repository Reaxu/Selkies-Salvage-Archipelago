from dataclasses import dataclass

from Options import Choice, DefaultOnToggle, PerGameCommonOptions, Range


class Goal(Choice):
    """What you need to do to finish.
    heaven_buster: Fire the Heaven Buster once.
    ocean: Clear all 256 ocean cells.
    sky: Clear the sky pollution (fire the Heaven Buster and start NG+ three times).
         Each firing needs its own Heaven Buster item.
    ocean_and_sky: Sky, but each run the Heaven Buster can only be bought once the whole
         ocean is clean. Clear the ocean, fire, three times."""
    display_name = "Goal"
    option_heaven_buster = 0
    option_ocean = 1
    option_sky = 2
    option_ocean_and_sky = 3
    default = 0


class CellCheckRuns(Range):
    """Sky goals only (sky, ocean_and_sky): how many runs have ocean cell checks.
    1 = just the first run, 2 = also NG+, 3 = also NG++ (256 checks each).
    Other goals are a single run, so this is ignored for them."""
    display_name = "Cell Check Runs"
    range_start = 1
    range_end = 3
    default = 3


class HeavenBusterSendsCells(DefaultOnToggle):
    """sky goal only: firing the Heaven Buster sends every cell check you haven't done yet
    for that run, so each run ends with a big payoff instead of a long cleanup.
    (With ocean_and_sky the Heaven Buster can't be bought until the ocean is clean anyway.)"""
    display_name = "Heaven Buster Sends Cells"


class EarlyCarryCapacity(Range):
    """How many Carry Capacity items are guaranteed to be in sphere 1 (reachable right
    from the start, in anyone's world). More arrive soon after either way: logic expects
    1-3 Carry Capacity before the outer ocean rings."""
    display_name = "Early Carry Capacity"
    range_start = 0
    range_end = 5
    default = 1


class EarlyValueUpgrades(Range):
    """How many upgrades that raise what your garbage is worth are guaranteed to be in
    sphere 1, picked at random from Grinder Efficiency, Electrolysis Hoop and Luck.
    More arrive soon after either way: logic expects 1-2 of them before the outer rings."""
    display_name = "Early Value Upgrades"
    range_start = 0
    range_end = 5
    default = 1


class ShopChecksPerUpgrade(Range):
    """Most checks any one shop upgrade can have. Upgrades with more levels than this
    are bundled: e.g. Carry Capacity (249 levels) at 10 gives 10 checks, and each
    Carry Capacity item is worth about 25 levels."""
    display_name = "Shop Checks per Upgrade"
    range_start = 1
    range_end = 25
    default = 10


class OpenShop(DefaultOnToggle):
    """Every shop upgrade's checks can be bought from the start. When off, the game's own
    requirements apply (e.g. Hoop Size only appears once you own an Electrolysis Hoop)."""
    display_name = "Open Shop"


class NGPlusShopChecks(DefaultOnToggle):
    """The NG+ shop (bought with Treasure Points after firing the Heaven Buster) also has checks.
    Its upgrades are always items either way."""
    display_name = "NG+ Shop Checks"


class TreasurePointWeight(Range):
    """Percent of filler items that are Treasure Points (spent in the NG+ shop) instead of Gold Bundles."""
    display_name = "Treasure Point Filler %"
    range_start = 0
    range_end = 100
    default = 20


@dataclass
class SelkieOptions(PerGameCommonOptions):
    goal: Goal
    cell_check_runs: CellCheckRuns
    heaven_buster_sends_cells: HeavenBusterSendsCells
    shop_checks_per_upgrade: ShopChecksPerUpgrade
    early_carry_capacity: EarlyCarryCapacity
    early_value_upgrades: EarlyValueUpgrades
    open_shop: OpenShop
    ng_plus_shop_checks: NGPlusShopChecks
    treasure_point_weight: TreasurePointWeight
