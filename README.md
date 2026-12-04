# GankPlates

Small nameplate add-on for WoW Forever (interface 16001). Built for a rogue whose job is to kill a list of mobs fast and kick their casts.

It hides Blizzard's plate art and draws simple flat boxes instead. Clicking a plate to target still works.

## Features

- **Simple plates**: flat health box with health %, name above.
- **Clear names**: outlined name above the health box. Your target's name is bigger.
- **Dimming**: plates that aren't your target fade to a set opacity (slider in `/gp`).
- **Target glow**: white border around your current target.
- **Kill list**: list mobs get a red border, red name and their kill-order number.
- **Kill-order markers**: list mobs show a marker left of the health box in kill order (#1 Skull, #2 Cross, #3 Square...). Drawn by the addon, so only you see them. WoW Forever blocks addons from placing real raid markers.
- **Real raid markers**: if someone in your group places one, it shows right of the health box.
- **Combo points**: pips under your target's health box, shown once you have points. The cast box moves down to make room.
- **Cast bar**: flat box under the health box, spell name left, time left right, coloured by kick state (see below).
- **Kick icon**: small Kick icon with a cooldown swipe next to the cast bar while Kick is on cooldown.
- **GP Target macro**: targets the highest list mob in range. Created and updated when you save the list (out of combat only).

## Cast bar colours

| Colour | Meaning |
|---|---|
| Yellow | Can kick |
| Red | List mob, or a Blizzard "important" cast |
| Purple | Kick on cooldown |
| Orange | Kick on cooldown but back before the cast ends |
| Blue | Out of kick range |
| Grey | Can't be kicked |
| Green "INTERRUPTED" | Cast was interrupted |

## Commands

| Command | What it does |
|---|---|
| `/gp` | Opens options: kill list, opacity, sizes, tick boxes. Hover an option for a sketch of what it changes |
| `/gp log` | Opens the log window |
| `/gp debug` | Prints log lines to chat as they happen (on/off) |
| `/gp clearlog` | Empties the log |
| `/gp mark on` / `/gp mark off` | Turns kill-order markers on or off |

## Logs

- In game: `/gp log`. Click the text, Ctrl+A, Ctrl+C.
- On disk: `WTF\Account\<ACCOUNT>\SavedVariables\GankPlates.lua`, written on `/reload` or logout.
- `== Counts ==` lists how often each event happened, e.g. `probe:name:HIDDEN:COMBAT = 42` means the mob name was hidden 42 times in combat.
- The first 5 lines of each kind are kept in full. Errors include where they happened.

## Known limits (modern client)

- The game can hide mob names, spell names and kick state in combat. When hidden, those features skip quietly and the log says so.
- `/targetexact` can target corpses.
