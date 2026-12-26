# Changelog — Microverse Manager

Newest first. In-game, view this with `edit /CHANGELOG.md`.

---

## v1.3.1

- Fixed a crash when opening Status: `drawStatus` was referenced before its
  `local function` declaration, so it resolved to a nil global
  (`attempt to call global 'drawStatus'`).

## v1.3

- Monitor lines are now placed with setCursorPos instead of `write("
")`:
  monitors do not interpret newlines, so every line was collapsing onto the
  first row. Line 1 is `MM v<version>`, line 2 is `State: ...`.
- Fixed a serious mission bug: `os.pullEventTimeout` does not exist in
  CC:Tweaked, so every mission silently died at its first wait (after feeding
  the barrel) and never collected its outputs. Waits now use a proper
  startTimer + pullEvent helper.
- Missions run synchronously and pump the event queue, so the display and the
  rednet link to the Master stay live during a mission (Q still stops it).
- The controller peripheral is re-discovered when reads fail, so unplugging or
  replacing the projector is picked up.

## v1.2

- Monitor header shortened to `MM v<version>` (State on the second line),
  so a single monitor block suffices.
- The external monitor now redraws every tick in every state, refreshing
  the controller — the blinking working-disabled error now appears without
  a manual refresh.

## v1.1

- Disk drive support: if a disk is mounted, a valid `/disk/missions.lua`
  takes priority over the local `micromanager/missions.lua`.
- Settings now offer copying the mission file and `micromanager.cfg` to and
  from the disk (copy-from-disk reloads immediately when idle).

## v1.0

First release.

- Drives one Microverse projector multiblock through a barrel + pipes and an
  Advanced Peripherals 0.8 ME Bridge: feeds miner + consumables + fluids,
  watches the controller's `isActive` / `getProgress`, collects outputs.
- Reusable microminer is never crafted; the Manager waits for a free one.
  Consumables are autocrafted as needed.
- Hand-written `micromanager/missions.lua` config, validated at startup.
- Progress bar and blue `[Working /]` spinner on terminal and monitor;
  blinking red error when `isWorkingEnabled` is false, reported to the Master.
- Wireless rednet link to the Master; repeat prompt and auto-repeat toggle.
