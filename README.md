# Selkie's Salvage&Co. — Archipelago Randomizer

An [Archipelago](https://archipelago.gg) multiworld randomizer for
[Selkie's Salvage&Co.](https://store.steampowered.com/app/4984870/Selkies_SalvageCo/), the
first-person physics incremental fishing game by uglycoal.

Every shop upgrade, every treasure ring and every cleaned ocean cell becomes a check, and the
upgrades and trinkets you'd normally earn are shuffled into a multiworld with other players'
games. Buy a shop upgrade and you might send someone their sword; someone beats a boss in
their game and your Auto Fisher shows up.

> **Unofficial fan project.** Not made by or affiliated with uglycoal or Shady Corner Games.
> You need your own copy of the game. This repository contains **no game files**: only the
> Archipelago world and a small set of scripts the game loads at startup.

> **AI disclosure:** the code and documentation in this repository were written with an AI
> assistant (Claude, by Anthropic), directed, play-tested and reviewed by Reaxu.
> See [AI disclosure](#ai-disclosure) for details.

---

## Contents

- [What's randomized](#whats-randomized)
- [Goals](#goals)
- [Options](#options)
- [Installing](#installing)
- [Playing](#playing)
- [How it works](#how-it-works)
- [Custom item model](#custom-item-model)
- [Known issues](#known-issues)
- [Uninstalling](#uninstalling)
- [Building from source](#building-from-source)
- [AI disclosure](#ai-disclosure)
- [Credits](#credits)

---

## What's randomized

### Checks (locations)

| Checks | How you get them | Count |
|---|---|---|
| **Shop** | Buying an upgrade sends a check instead of giving you the upgrade. | 303 by default (see [Shop Checks per Upgrade](#options)) |
| **Ocean cells** | Cleaning a cell of the 16×16 ocean grid ("CELL 3,5 CLEARED"). | 256 per run |
| **Treasure rings** | Fishing up one of the 20 glowing treasure rings. | 20 |
| **Heaven Buster** | Firing the Heaven Buster. | 1, or 3 with sky goals |

A default game (Heaven Buster goal, 10 checks per upgrade) has **580 checks**.

### Items

- **Every shop upgrade**, including the NG+ shop's. Your real upgrade levels are whatever
  Archipelago has sent you. Upgrades with lots of levels are **bundled**: with the default
  setting, Carry Capacity (249 levels) has 10 items worth ~25 levels each.
- **All 20 trinkets** (Metal Detector, Lava Lamp, Wolf Figure...). A trinket only appears on
  your shelf once it's been sent to you.
- **Heaven Buster**: unlocks the Heaven Buster in the shop (you still pay for it). Sky goals
  have three, one per firing.
- **Filler**: Gold Bundles (+50 G or +10% of your gold, whichever is more) and Treasure Points.

### In the shop

- Upgrade buttons show **"[AP]"**; hovering shows *Checks bought* and *Items found* for that
  upgrade.
- Prices rise with each check you buy, using the game's own price formula, so a line's last
  checks cost what its last levels would have.
- The number on each button is the level Archipelago has given you.
- Locked buttons (like the Heaven Buster before you've found it) show a red **AP** and
  **LOCKED**.

### Treasure rings

Reeling in a ring whose check hasn't been sent pulls up an **Archipelago item** instead of
the trinket. Its description and Selkie's comment say what it is and who it's for, e.g.
*"An Archipelago item! Looks like it's Grab Range for Tori."* Once checked, a ring disappears
for good.

---

## Goals

| Goal | You win when... |
|---|---|
| `heaven_buster` *(default)* | You fire the Heaven Buster once. |
| `ocean` | All 256 ocean cells have been cleaned. |
| `sky` | The sky is clean: fire the Heaven Buster and start NG+ **three times**. |
| `ocean_and_sky` | Like `sky`, but each run the Heaven Buster can only be bought **once the whole ocean is clean**. |

### How NG+ works with sky goals

Firing the Heaven Buster starts NG+, which normally wipes your upgrades, trinkets and ocean.
With this randomizer:

- **Everything Archipelago has sent you comes back** after NG+. Items are never lost.
- Shop checks you've bought stay bought, and their prices stay where they were.
- **Each firing needs its own Heaven Buster item**, so you can't just fire three times in a
  row. The shop button unlocks while you've found more Heaven Busters than you've fired.
- Cleaning cells in NG+ and NG++ sends new checks (`NG+ Cell 3,5`, `NG++ Cell 3,5`), set by
  *Cell Check Runs*.
- `sky`: firing the Heaven Buster sends **all of that run's remaining cell checks** at once,
  so each run ends with a big payoff instead of a long cleanup.
- `ocean_and_sky`: the Heaven Buster is locked until the whole ocean is clean that run.
  Clean, fire, repeat, three times.

---

## Options

Set these in your player YAML (a template is in [`templates/Selkie.yaml`](templates/Selkie.yaml)).

| Option | Default | What it does |
|---|---|---|
| `goal` | `heaven_buster` | See [Goals](#goals). |
| `cell_check_runs` | `3` | Sky goals only. How many runs have cell checks: 1 = first run, 2 = also NG+, 3 = also NG++ (256 each). |
| `heaven_buster_sends_cells` | `true` | `sky` goal only. Firing sends that run's remaining cell checks. |
| `shop_checks_per_upgrade` | `10` | Most checks (and items) any one upgrade can have, 1–25. Upgrades with fewer levels have one check per level. Higher = more upgrade items, less filler. |
| `open_shop` | `true` | Every upgrade's checks can be bought from the start. When `false`, the game's own "unlock X first" requirements apply (e.g. Hoop Size needs the Electrolysis Hoop). |
| `ng_plus_shop_checks` | `true` | The NG+ shop (bought with Treasure Points after firing) also has checks. Its upgrades are items either way. |
| `treasure_point_weight` | `20` | Percent of filler that's Treasure Points instead of Gold Bundles. |

Shop check counts: **303** at 10, **353** at 15, **421** at 25 (43 of them in the NG+ shop).

### Logic, briefly

- Cells and rings near the middle of the ocean are always in logic. Further out, the game
  burns more fuel and the trash gets heavier, so logic expects more **Boat Fuel** and more
  money-making upgrades the further you go, using the game's own difficulty (distance from
  the center).
- Shop checks expect more money-making upgrades as their price goes up.
- Each NG+ run's cells expect one more Heaven Buster and a stronger operation, because the
  game makes the ocean dirtier each run.

---

## Installing

You need:
- **Selkie's Salvage&Co.** (Steam, Windows)
- **Archipelago 0.6.7 or newer**: [download](https://github.com/ArchipelagoMW/Archipelago/releases)

Download both files from the [latest release](../../releases/latest):
`selkies_salvage.apworld` and `Selkies-Salvage-Archipelago-Mod.zip`.

### 1. Archipelago side

Put **`selkies_salvage.apworld`** in your Archipelago **`custom_worlds`** folder
(for example `C:\ProgramData\Archipelago\custom_worlds`). Only keep one copy: delete any
older `selkies_salvage.apworld` (including renamed copies like `selkies_salvage (1).apworld`).

### 2. Game side

1. Open the game folder: in Steam, right-click the game → **Manage → Browse local files**.
2. Unzip **`Selkies-Salvage-Archipelago-Mod.zip`** there. You should end up with an
   `archipelago` folder next to `Selkie.exe`.
3. Double-click **`archipelago\install.bat`**. It creates `override.cfg` next to the game,
   which tells the game to load the mod.
4. Start the game. A small *"Archipelago: press F8 to connect"* line in the top-left corner
   means it worked.

If you move the game to another folder, run `install.bat` again.

---

## Playing

1. Copy `archipelago\Selkie.yaml` into Archipelago's **`Players`** folder, set your `name`
   (slot name) and options, and **generate** a game as usual.
2. **Host** it with Archipelago's *Host* tool. (archipelago.gg's website can only host games it has installed, so custom worlds like this one are hosted locally.)
3. In Selkie's Salvage&Co., **start a new save**.
4. Press **F8**, enter the server address (e.g. `archipelago.gg:38281`), your slot name and
   password (if any), and click **Connect**.

Messages (items found and sent, chat) appear in the top-left corner and fade after a few
seconds. Items you receive also pop up near the top of the screen (not while the shop is
open). Press F8 again to reconnect after a disconnect; your progress is kept.

**Use a new save for each Archipelago game.** An old save already has upgrades and trinkets
that would get mixed up with what Archipelago sends.

---

## How it works

The mod doesn't change any of the game's files. Godot reads an optional `override.cfg` next to
the game, and the installer uses it to add one extra script (`ap_bridge.gd`) that runs
alongside the game's own. That script:

- talks to the Archipelago server over WebSocket (`ap_client.gd`, game-independent);
- every frame, sets your upgrade levels and trinkets to what Archipelago has sent you, and
  treats any level the shop adds on top as a purchased check;
- adjusts each shop button's price and limit so the shop sells exactly the next check;
- watches the ocean grid, treasure rings and Heaven Buster for checks;
- adds the F8 connection panel and message log (`ap_ui.gd`) and the item model
  (`ap_item_model.gd`).

Progress (which items this save has already been given) is stored in the game's user folder
as `archipelago_<seed>_<slot>.json`.

| File | Purpose |
|---|---|
| `mod/archipelago/ap_client.gd` | Archipelago network protocol (connect, items, checks, scouting) |
| `mod/archipelago/ap_bridge.gd` | Everything game-specific |
| `mod/archipelago/ap_ui.gd` | F8 panel and message log |
| `mod/archipelago/ap_item_model.gd` | The "Archipelago item" you reel in |
| `apworld/selkies_salvage/data.py` | Shop lines, trinkets, cell grid and location/item ids |
| `apworld/selkies_salvage/__init__.py` | Item pool, locations and logic |
| `apworld/selkies_salvage/options.py` | Player options |

---

## Custom item model

When you reel in an unchecked ring, you get a glowing placeholder orb. To use your own, put
one of these in the `archipelago` folder (first one found wins):

- **`ap_item.glb`**: a 3D model (Blender: *File → Export → glTF 2.0*, format *glTF Binary*).
  Any size; it's scaled to trinket size, centered, and spins slowly.
- **`ap_item.png`**: a picture, shown facing the camera.

Start the game with `Selkie.console.exe` to see "using custom item model" when it's picked up.

---

## Known issues

- **Grinding a trinket** removes it from your shelf until you reload. Its effect stays.
- The server log shows *"your client does not support compressed websocket connections"*.
  Godot's WebSocket doesn't support compression; it doesn't affect play.
- Tested against Selkie's Salvage&Co. as of December 2026 (Godot 4.7). A game update that
  renames things in the shop or ocean could break the mod. Please open an issue.

---

## Uninstalling

Run **`archipelago\uninstall.bat`** (deletes `override.cfg`), then delete the `archipelago`
folder if you like. Your normal saves are untouched.

---

## Building from source

```
python tools/build_release.py
```

builds `dist/selkies_salvage.apworld` and `dist/Selkies-Salvage-Archipelago-Mod.zip`.

To work on the world, link or copy `apworld/selkies_salvage` into an Archipelago source
checkout's `worlds/` folder and run its tests (`python -m pytest test/general`).

---

## AI disclosure

This project was made with **Claude**, an AI assistant by Anthropic.

**What the AI did**
- Wrote the code: the Archipelago world (`apworld/`), the in-game mod scripts (`mod/`),
  the installer and the build script.
- Wrote this README and the option descriptions.
- Worked out how the game is put together (shop upgrade lines, prices, ocean grid, treasure
  rings, Heaven Buster and NG+) by reading the game's own scripts and scenes from the
  player's installed copy, so the mod could hook into them. None of that game data or code
  is included here; only names and numbers the randomizer needs (like upgrade names and
  level counts) appear in `data.py`.
- Tested the world by generating many seeds and running Archipelago's test suite, and tested
  the mod against a local Archipelago server using a stand-in for the game.
- Made the placeholder "Archipelago item" model, which is built from simple shapes.

**What Reaxu did**
- Designed the randomizer: which items and checks to include, the goals, open shop,
  progressive Heaven Buster, per-run cell checks and the other rules.
- Play-tested it in the real game and reported what needed fixing (shop display, text
  placement, trinket behavior and more).
- Reviews and publishes the project.

If you find something wrong, please open an issue. A human reads them.

---

## Credits

- **Selkie's Salvage&Co.** by uglycoal, published by uglycoal and Shady Corner Games.
- **[Archipelago](https://github.com/ArchipelagoMW/Archipelago)** multiworld framework and community.
- Randomizer by **Reaxu**, written with Claude (Anthropic). See [AI disclosure](#ai-disclosure).

Licensed under the [MIT License](LICENSE).
