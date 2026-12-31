# Moonbar

A lightweight **Rogue-only** addon for **World of Warcraft: Forever** (`Interface: 16001`) that replaces the default red combo points on `TargetFrame` with glowing silver/lavender crescent moons (horizontally above the enemy bar or in a non-overlapping arc around the portrait) and styles the Energy bar in a cosmic violet nebula theme with glow and an edge spark.

## Features

- **Rogue-only:** On any other class, Moonbar does not hook Blizzard frames or register combat/unit events.
- **Two layout modes (`MoonbarComboArc`):**
  - **`Above Bar` (default):** All 5 crescent moons aligned **horizontally** left-to-right above the enemy's name/health bar (`TargetFrame`), with sliders for *Vertical Offset*, *Horizontal Offset*, and *Moon Spacing*.
  - **`Around Portrait`:** All 5 crescent moons in a **dynamic circular arc around the target portrait** whose radius and angular spacing scale automatically with moon size to prevent overlap. Bar-only offset/spacing sliders are disabled in this mode.
- **Smooth moons and animations:**
  - Completely hides Blizzard's default red dots (`ComboFrame`, `ComboPoint1..5`, `RogueComboPointBarFrame`, `ComboPointPlayerFrame`) using `SetAlpha(0)` and invisible texture hooks (zero combat taint).
  - Includes 3 pre-filtered mip-tier textures (`128x128`, `64x64`, and `32x32` 32-bit BGRA `.tga`) with `TRILINEAR` filtering and pixel-grid snapping disabled so moons stay crisp even at smaller sizes.
  - Shows all 5 dark silver-rimmed empty moons when targeting an attackable enemy, igniting left-to-right with a smooth **fade-in + scale pop + star flare**, and smoothly **fading out** when spent.
  - Compatible with WoW 12.0 / Forever *Secret Values* (including a safe fallback reading native `Highlight:IsShown()`).
- **Cosmic violet Energy bar with glow & spark:**
  - High-contrast nebula texture (`Media/EnergyFill.tga`) plus an additive inner glow overlay (`Media/EnergyGlow.tga`) over a dark obsidian-violet backdrop.
  - Bright vertical edge spark (`Media/EnergySpark.tga`) anchored to the right edge of `GetStatusBarTexture()` with no arithmetic on protected values and no clipping at 100% energy.
  - Restores Blizzard's native bar style on non-Energy resources (such as vehicles) and re-applies Moonbar when returning to Energy.
- **Self-contained settings menu (`/moonbar` or `/mb`):**
  - Custom horizontal sliders, checkboxes, layout selector (`Above Bar` / `Around Portrait`), close button, and a **live inline preview box** — zero dependency on legacy XML templates.
  - Closing the menu or entering combat automatically stops the floating preview.
- **Skycoat compatible:** Never moves, resizes, or re-anchors `PlayerFrame`, `TargetFrame`, or `ManaBar`.

## Installation (WoW Forever)

### Option 1: Release ZIP (Recommended)
1. Download `moonbar-v1.0.0.zip` from the [latest release](https://github.com/lucarpio/moonbar/releases/latest).
2. Extract the `moonbar` folder directly into:
   ```text
   World of Warcraft\_forever_\Interface\AddOns\
   ```
3. Restart the game or run `/reload`.

### Option 2: Git Clone
```bash
cd "World of Warcraft/_forever_/Interface/AddOns"
git clone https://github.com/lucarpio/moonbar.git
```

## Slash Commands (`/moonbar` or `/mb`)

- `/moonbar` or `/moonbar config` — Toggle the settings window.
- `/moonbar layout <bar|portrait>` — Switch between horizontal bar row or circular portrait arc.
- `/moonbar preview` — Toggle the 4/5 moon preview (works even with no target selected, out of combat).
- `/moonbar scale <0.6-2.0>` — Adjust moon size.
- `/moonbar offset <x> <y>` — Adjust horizontal and vertical offset in `bar` mode.
- `/moonbar spacing <14-68>` — Adjust spacing between moons in `bar` mode.
- `/moonbar energy <#RRGGBB>` — Set the Energy bar color.
- `/moonbar glow <#RRGGBB>` — Set the moon outer glow color.
- `/moonbar moon <#RRGGBB>` — Set the active moon tint color.
- `/moonbar spark` — Toggle the vertical Energy bar spark.
- `/moonbar pulse` — Toggle the soft moon glow pulse animation.
- `/moonbar empty` — Toggle showing dark empty moons at 0 combo points on attackable targets.
- `/moonbar reset` — Restore default settings.
- `/moonbar help` — Print the command list.

## Offline Tests

```bash
luac -p Compat.lua Database.lua EnergyBar.lua ComboMoons.lua Config.lua Core.lua tests/run_tests.lua
lua tests/run_tests.lua
```
