# GankPlates

Simple enemy nameplates for WoW Forever (interface 16001), built for a rogue whose job is to kick casts and kill casters fast.

It hides Blizzard's plate art and draws flat boxes instead. Clicking a plate to target still works.

Everything here works inside dungeons. Features that WoW Forever blocks in dungeons (reading mob names, mob IDs, spell names, who interrupted) were removed in 0.7.0.

## Features

- **Simple plates**: flat health box with health %, name above or below.
- **Debuff icons**: Blizzard's own nameplate debuff icons (with timers) moved onto these plates, on the opposite side of the health box from the name. Blizzard chooses which debuffs show (normally yours plus crowd control); WoW Forever blocks addons from reading enemy auras in combat, so this is the same route Plater uses.
- **Cast box**: spell name left, time left right, coloured by kick state (see below). Shows "INTERRUPTED" when a cast is stopped.
- **Kick icon**: small Kick icon with a cooldown swipe next to the cast box while Kick is on cooldown.
- **Combo points**: pips under your target's health box, shown once you have points.
- **Threat colours**: health box shows your threat on mobs fighting you (safe / close to pulling / attacking you).
- **Claimed by others**: grey health box for mobs tagged by players outside your group.
- **Target box and opacity**: white box around your target; other plates fade (sliders for target and non-target opacity).
- **Raid markers**: markers placed by your group show right of the health box.
- **Colours**: every cast, health, threat and target colour can be changed in `/gp`.

## Cast box colours

| Colour | Meaning |
|---|---|
| Yellow | Can kick |
| Red | Blizzard marks the cast as important |
| Purple | Kick on cooldown |
| Orange | Kick on cooldown but back before the cast ends |
| Blue | Out of kick range |
| Grey | Can't be kicked |
| Green "INTERRUPTED" | Cast was interrupted |

## Commands

| Command | What it does |
|---|---|
| Minimap button | Left-click: options. Right-click: log. Drag to move. Also in the Addon Compartment |
| `/gp` | Opens options. Hover an option for a sketch of what it changes |
| `/gp log` | Opens the log window |
| `/gp debug` | Prints log lines to chat as they happen (on/off) |
| `/gp clearlog` | Empties the log |

## Logs

- Easiest: `/reload`, then double-click `tools\Export-Log.bat` (in the addon folder). It saves `GankPlates-log.txt` to your Desktop, with errors at the top.
- In game: `/gp log`. Click the text, Ctrl+A, Ctrl+C.
- On disk: `WTF\Account\<ACCOUNT>\SavedVariables\GankPlates.lua`, written on `/reload` or logout.
- Errors anywhere in the game that mention GankPlates are caught into the log.

## Known limits (WoW Forever)

- Spell names, mob names (in dungeons) and who interrupted are hidden from addons. They can be displayed but not read, so there are no spell lists or kill lists.
- Health numbers are hidden; the bar and % still show.
