# Changelog — Microverse Manager

Newest first. In-game, view this with `edit /CHANGELOG.md`.

---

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
