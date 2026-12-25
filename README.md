# Microverse Management

Two [CC:Tweaked](https://tweaked.cc) programs for automating **Microverse
missions** in Monifactory. AE2 patterns can't express them — one primary
output, and a reusable microminer that must never be re-crafted — so the
programs drive the projector multiblock directly through a barrel and pipes,
using the **ME Bridge** from [Advanced Peripherals](https://docs.advanced-peripherals.de/)
only for stock, autocrafting and transfers.

> **Disclaimer:** This program was primarily written by AI.

---

## The two programs

| Program | Where it runs | What it does |
|---|---|---|
| **Microverse Manager** | One computer per projector multiblock | Feeds a mission (miner + consumables + fluids), watches the controller's progress, collects the outputs. |
| **Microverse Master** | One central computer | Polls all Managers over a wireless modem and starts missions — by touch on an Advanced monitor, or by physical "token" items. |

---

## Features

- **Manager** — autocrafts consumables as needed; waits for a free (reusable)
  microminer instead of crafting one; never crafts the miner.
- **Progress display** — a progress bar and a blue `[Working /]` spinner
  (terminal + external monitor), driven by the controller's `isActive` /
  `getProgress`.
- **Disabled warning** — if `isWorkingEnabled` is false, the display shows a
  blinking red error and reports it to the Master.
- **Repeats** — pick a number of runs at start (default 1), or toggle
  infinite auto-repeat per mission.
- **Master** — live slave states with progress bars; tap a mission to start
  it on the first idle slave (one start per second).
- **Token queue** — items renamed (anvil) to a mission's display name in an
  adjacent inventory dispatch one mission per count; the token is reinserted
  into the AE network only after a successful mission.
- **Updates** — version check at startup; the installer offers to update.
- **Version branches** — every release gets a `v<version>` branch with a
  frozen copy of the files; the installer can install a specific version.

---

## Requirements

| | |
|---|---|
| Minecraft | 1.20.1 (Monifactory) |
| Mod | CC:Tweaked |
| Mod | Advanced Peripherals **0.8** *(for the ME Bridge)* |
| Mod | Applied Energistics 2 (AE network) |
| Hardware (Manager) | Computer adjacent to the projector's main block; an ME Bridge next to a barrel; pipes from the barrel to the input/output buses and fluid hatch |
| Hardware (Master) | Wireless modem; optionally an Advanced (colour) monitor for touch, an ME Bridge + adjacent inventory for tokens |

---

## Installation

Each program has a one-file installer.

### Microverse Manager

```
wget https://raw.githubusercontent.com/AdeptusAutumn/CCMicroverseManagment/main/CCMicroverseManager/micromanager.lua micromanager_install
micromanager_install
```

### Microverse Master

```
wget https://raw.githubusercontent.com/AdeptusAutumn/CCMicroverseManagment/main/CCMicroverseMaster/micromaster.lua micromaster_install
micromaster_install
```

> **Do not save the installer as `micromanager` / `micromaster`.**
> The programs install their own folders, and a file with those names would
> block them. The installer detects this and tells you.

The installer downloads the remaining files, then starts the program. On later
runs it detects the existing install and starts immediately.

### Installing a specific version

Give the installer a version argument to install from that release's branch:

```
micromanager 1.0
micromaster 1.0
```

With no argument, the installer uses `main` (latest). See the
[releases](https://github.com/AdeptusAutumn/CCMicroverseManagment/releases).

---

## Configuration

### Manager — `micromanager/missions.lua`

Edit this file in game (e.g. with `edit micromanager/missions.lua`). Each
mission needs:

- `name` — display name (also the token name for the Master)
- `miner` — the reusable microminer item id (e.g. `kubejs:microminer_t1`)
- `minerReturnsDamaged` — whether the mission returns a `_damaged` miner
- `consumables` — items fed into the barrel (autocrafted as needed)
- `fluids` — fluids fed into the fluid handler
- `outputs` — expected outputs (for verification/display)
- `requiredMicroverse` — `none` / `normal` / `hostile` / `shattered` /
  `corrupted` (warning field; the machine state cannot be read from CC)
- `durationSeconds` — for the timeout

The file is validated at startup; bad entries are reported and refused.
Three verified T1 missions ship as examples.

### Manager settings

Settings → External Monitor, Monitor Scale, Auto-start on boot,
Check for Updates, Controller Side. Settings are saved to `micromanager.cfg`.

### Master — slaves

Settings → **Slaves** → Enter to add a slave by name and its rednet address
(the wireless modem's address, e.g. shown by `rednet` / the computer's
network address). The Master fetches each slave's mission list automatically
at poll time. Settings are saved to `micromaster.cfg`.

---

## How it works

1. The Manager checks AE stock for every consumable/fluid and autocrafts
   anything missing. If no free miner is in the network, it waits.
2. It exports the miner, consumables and fluids into the barrel (and the
   fluid handler) via the ME Bridge. Pipes deliver them to the input bus.
3. It watches the controller: `isActive` becoming true means the recipe
   started; the display shows a progress bar and `[Working /]` spinner.
4. When the recipe finishes, it imports the outputs (and the returned miner)
   from the barrel back into the AE network and verifies the counts.
5. If the recipe times out, it recovers whatever is still in the barrel.

The Master polls each Manager every 5 seconds. A tap on a mission starts it
on the first idle Manager that has it. With an inventory attached, an item
renamed to a mission's display name dispatches one mission per count; after
the mission succeeds, one token is reinserted into the AE network.

---

## Controls

| | |
|---|---|
| Manager menu | Up/Down select, Enter confirm, Q/Esc back |
| Manager mission list | Up/Down select, Enter start, **T** toggle auto-repeat |
| Manager live status | **Q** stops the mission, **R** refresh |
| Master monitor | Tap a mission to start it, tap a slave to stop it |
| Master settings | Up/Down select, Left/Right change, Enter for Slaves |

---

## Changelog

Per program: [`CCMicroverseManager/CHANGELOG.md`](CCMicroverseManager/CHANGELOG.md)
and [`CCMicroverseMaster/CHANGELOG.md`](CCMicroverseMaster/CHANGELOG.md).

Design details are in [`docs/SPEC.md`](docs/SPEC.md).
