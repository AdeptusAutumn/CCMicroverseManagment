# Microverse Management — SPEC (FINAL, decisions locked 2026-12-14)

Target: Minecraft 1.20.1 (Monifactory), CC:Tweaked, Advanced Peripherals
**0.8 indev only** (the owner runs 0.8; `importItem`/`exportItem`/`importFluid`/
`exportFluid` are verified on the AP 0.8 source). No 0.7 support in v1.
Baseline reference: `CCAE2Autocrafter` v3.4 — module split, installer, update
checker, monitor/touch conventions reused here.

---

## 0. Problem statement

Microverse missions are GTCEu multiblock recipes (`monilabs:microverse`). They
take a **reusable microminer** plus consumable items/fluids and return the miner
(sometimes damaged) plus several ore outputs. AE2 patterns cannot express this:

- AE2 patterns have **one primary output**; missions have several.
- AE2 would craft a fresh microminer for every pattern request; the miner is
  reusable and must never be re-crafted.

So the Manager drives the multiblock through a barrel + pipes, using the AP 0.8
ME Bridge for stock checks, autocrafting consumables, and AE↔barrel transfers.
A Master coordinates several Managers.

---

## 1. Verified facts (from Monilabs / Monifactory / AP 0.8 source)

### 1.1 The multiblock

- `MicroverseProjectorMachine` extends `WorkableElectricMultiblockMachine`
  (GTCEu). Recipe type `microverse`, **IO.IN only**: max **9 item inputs,
  9 item outputs, 3 fluid inputs, 0 fluid outputs**.
- Standard hatches only (`Predicates.autoAbilities`): item import/export buses,
  fluid import hatches, energy hatches, maintenance, plus Microverse
  type/stability sensor hatches. The **controller itself is a CC peripheral**
  (verified on the Basic projector, side `back`):
  `getProgress`, `getMaxProgress`, `isActive`, `isWorkingEnabled`,
  `setWorkingEnabled`, `setSuspendAfterFinish`, `setBufferedText`,
  `parsePlaceholders`. The Manager reads progress/activity directly from it
  (it never calls `setWorkingEnabled` — that is a user setting).
- Recipe logic is GTCEu-standard: inputs are consumed when the recipe starts;
  outputs appear when it finishes. There is no "start" trigger to call —
  the Manager watches `isActive` / `getProgress` to detect start and finish.
- Projector tiers: Basic=1, Advanced=2, Elite=3, Hyperbolic=4 (machine tier).
  Recipes carry `projector_tier` data; `beforeWorking` refuses recipes above
  the projector's tier. OC/voltage: recipe EUt tier must be ≤ projector tier.
- Microverse types: `none(0)`, `normal(1)`, `hostile(2)`, `shattered(3)`,
  `corrupted(4)`. Recipes carry `requiredMicroverse` (capability input, max 1).
  `updateMicroverse` changes the type after a recipe; `damage_rate` drains/heals
  integrity.
- Integrity: max **100 000**. Hostile/corrupted decay over time. Repairable
  types (normal/corrupted) heal by consuming `monilabs:quantum_flux` from input
  buses (1000 flux = 1 integrity unit). If integrity hits 0 mid-recipe, the
  recipe is reset; the miner is returned iff config
  `microminerReturnedOnZeroIntegrity` (default true); SHATTERED collapses to
  CORRUPTED at half integrity, others → NONE.
- `blacklistParallel` recipes cannot be parallelised via a parallel hatch.
  Parallels are **out of scope for v1** — one mission at a time per Manager.

### 1.2 Missions (Monifactory `kubejs/server_scripts/microverse/*`)

- Built by `microverse_mission(event, minerTier, projectorTier, duration, EUt,
  minerReturnChance)`: input `kubejs:microminer_t<N>` (or
  `stabilized_microminer_t<N>` for the stabilized counterpart of tiers
  2half/3half/4half/6/7/8), output the miner back (plain, or `_damaged` when
  `minerReturnChance > 0`), plus mission-specific consumables (`itemInputs`)
  and fluids (`inputFluids`), several item outputs.
- Durations: tier defaults 100–360 s; EUt tier defaults per tier
  (`mission_utils.js`). Mission IDs are `kubejs:mission_t<N>_<counter>` —
  **not discoverable from CC**, so config is a manual transcription.
- **Damaged miners are left alone** (owner decision): the Manager waits for an
  undamaged miner; damaged miners stay in the AE network for manual repair.
  Repair exists in Assemblers (`kubejs:repair_t<N>`, chanced inputs +
  soldering alloy) but is not automated here.

### 1.3 Advanced Peripherals 0.8 ME Bridge (verified in source)

- Peripheral type `me_bridge`. Stock/crafting: `getItem`/`getFluid`/`getItems`/
  `getFluids`, `getCraftableItems`/`getCraftableFluids`, `craftItem`/`craftFluid`
  (job objects), `isCraftable`/`isCrafting`, `getCraftingCPUs`.
- **Transfers**: `exportItem(side, filter)`, `importItem(side, filter)`,
  `exportFluid(side, filter)`, `importFluid(side, filter)` move between the AE
  network and an adjacent inventory/fluid handler (by side string or peripheral
  name). Filters: `name`, `count`, `components`/`fingerprint`. Return: moved
  amount (0 + status string on failure).

---

## 2. Hardware model (owner-confirmed)

The ME Bridge sits next to a **barrel**. Pipes distribute items from the barrel
to the projector's input bus and bring outputs back from the output bus into
the barrel (the hatches cannot all touch the bridge physically). The Manager
computer is adjacent to the projector's **controller** (verified on side
`back`) and talks to **one barrel side** (and one fluid-handler side if fluids
are used):

| Side (configurable) | Block | Role |
|---|---|---|
| Controller | Projector main block | `getProgress` / `getMaxProgress` / `isActive` / `isWorkingEnabled` |
| ME Bridge | ME Bridge | Stock, autocraft, transfers |
| Barrel | Barrel | `exportItem` feeds it; `importItem` collects outputs |
| Fluid handler | Fluid tank / fluid import hatch | `exportFluid` fills it (optional) |

Wired modems are used locally to reach the display / bridge / barrel in
awkward spots (peripheral extension). **Master↔Slave networking is wireless**
(rednet over wireless modems); wired modems do not carry rednet traffic.

**Mission execution state machine (no bus reading needed):**

0. **Pre-flight** — if `isWorkingEnabled` is **false**, refuse to start:
   show a **blinking red error** and report the error to the Master (see
   §3.1). `setWorkingEnabled` is never called by the program.
1. **Prepare** — check AE stock for every consumable/fluid; `craftItem`/
   `craftFluid` for anything missing and craftable (reuse autocrafter's
   job-tracking/backoff). Miner: **never craft**. If no free miner in AE
   stock, **wait** (poll) until one returns from a previous mission; do not
   start.
2. **Feed** — `exportItem`/`exportFluid` everything (miner + consumables +
   fluids) into the barrel / fluid handler. Verify moved amounts equal
   requested. Pipes then deliver items to the input bus.
3. **Wait** — watch the controller: `isActive` becoming true ⇒ recipe started;
   display a **progress bar** from `getProgress` / `getMaxProgress` plus a
   blue `[Working /]` spinner (`/`, `-`, `\`, `|`). When `isActive` goes
   false and `getProgress` reaches `getMaxProgress`, the recipe finished;
   then import outputs from the barrel. Timeout = `duration +
   pipeMarginSeconds` (config). On timeout: `importItem`/`importFluid` back
   whatever is still in the barrel/handler; report failure (likely wrong
   microverse type / tier / integrity collapse). Items already piped into
   the input bus cannot be recovered by the Manager (not adjacent) —
   reported, left for manual clearing. This is an accepted limitation of
   the barrel layout.
4. **Collect** — import all outputs into AE; verify counts against config.
5. **Repeat** — see §2.1. **Report** — status to terminal/monitor and, if
   linked, to the Master.

Miner-while-busy: while a mission runs, its miner is in the barrel/input bus —
AE stock shows one fewer free miner, so "wait for a free one" is naturally
satisfied by stock checks.

### 2.1 Repeats

- At start time the Manager **prompts for a number of runs** (default **1**).
  The Master touch starts **1 run**.
- A **toggle button** (terminal menu + external monitor footer where touch is
  available) switches **infinite auto-repeat** for the currently running /
  selected mission. Toggling it persists in the Manager's settings cfg
  (`autoRepeat[missionName]`). A Master start respects the slave's toggle:
  on ⇒ the slave loops until stopped (Master cancel / local stop).
- Finite repeats run the mission that many times back-to-back, then stop.

---

## 3. Programs

### 3.1 Microverse Manager (per projector)

- Entry point: `micromanagermain`; installer `micromanager.lua` (invoked as
  `micromanager [version]`, §6).
- Owns one projector. Loads its mission config (§4.1), runs the state machine
  (§2).
- Terminal menu: Start mission (pick from config, then repeat prompt), Status,
  Settings, Exit. External monitor status display (mirrors autocrafter:
  `useMonitor`, `monitorScale`, slideshow; **no touch controls** — the
  auto-repeat button is a terminal-menu entry, plus a monitor footer button
  only if the monitor is colour/touch-capable).
- **Live display:** when `isActive`, a **progress bar** (`getProgress` /
  `getMaxProgress`) with a blue **`[Working /]`** spinner cycling
  `/ - \ |`. When `isWorkingEnabled` is false, a **blinking red error**
  message (alternating red/white) is shown on both terminal and monitor and
  the error is reported to the Master via status polls.
- Autostart on boot: optional (settings; writes `/startup.lua`, mirroring
  autocrafter).
- Receives start requests from the Master over **wireless** rednet.
  Wired modems are used only as local peripheral extensions (display /
  bridge / barrel reach), not for rednet.

### 3.2 Microverse Master

- Entry point: `micromastermain`; installer `micromaster.lua` (invoked as
  `micromaster [version]`, §6).
- Core needs only modem + Advanced (colour) monitor. Optionally adjacent to
  an ME Bridge + an inventory (barrel/chest) for the token queue (§3.2.1);
  without a Bridge the token feature is disabled.
- Shows all slaves: per-slave state (idle / running mission / progress), and
  the union of available missions (duplicates across slaves shown once, with
  the slaves that can run them).
- **Touch**: tap a mission → start it on the **first idle slave** (in config
  order). Dispatches **at most one start per second** — staggering makes a
  same-miner race highly unlikely (owner decision; no reservation tracking).
  Tapping a slave row shows slave detail / stop.
- Terminal fallback menu for non-touch use.

### 3.2.1 Token queue (Master, optional ME Bridge + inventory)

Physical mission requests: any item **renamed (anvil) to a mission's display
name** placed in the adjacent inventory is a request token. The Master polls
the inventory (configurable side) and dispatches **one mission per count**
of a matching token, to the first idle slave that has that mission, still
throttled to **one dispatch per second**. If no idle slave is free at poll
time, tokens simply wait in the inventory until a later poll — the inventory
*is* the queue; no separate queue state is kept.

- Matching is by **display name** (exact match against the union of slave
  mission names); unrecognised names are ignored and shown on the monitor.
- **Reinsertion:** after a slave reports a mission **success**, the Master
  imports **one** token of that display name from the inventory into the AE
  network via `importItem` (slot-targeted via `fromSlot`, after re-reading
  the inventory). On **failure** the token stays in the inventory, so it is
  available again at the next poll.
- The Master tracks `pendingTokens[missionName]` (dispatched but not yet
  reinserted) so a running mission's token is not re-dispatched while its
  mission is in flight. Available count = inventory count − pending.
- The ME Bridge on the Master is used **only** for reinserting tokens.
  No stock checking, no autocrafting on the Master.

### 3.3 Repo layout (one repo at the root, both programs)

```
CCMicroverseManagment/
    CCMicroverseManager/
        micromanager.lua            ← installer
        micromanagermain.lua       ← entry point
        micromanager/             ← config, bridge, transfer, logic, update, util, peripheral, gui/*
        CHANGELOG.md
        version.txt
    CCMicroverseMaster/
        micromaster.lua
        micromastermain.lua
        micromaster/              ← config, net, gui/*, update, util
        CHANGELOG.md
        version.txt
    docs/
        SPEC.md                   ← this file
```

---

## 4. Configuration

### 4.1 Manager mission config — hand-written Lua file (owner decision)

`micromanager/missions.lua`, loaded by the program; validated at startup
(errors shown, bad entries refused).

**Disk priority (v1.1):** if a disk drive is connected with a mounted disk
and `/disk/missions.lua` is present and valid, it takes priority over the
local file. Settings offer copying the mission file and `micromanager.cfg`
to and from the disk; copy-from-disk reloads immediately when idle.

Example:

```lua
return {
    projectorTier = 2,          -- this projector's tier
    barrelSide = "north",       -- barrel next to the ME Bridge
    fluidSide = "west",         -- fluid handler (nil if no fluids)
    pipeMarginSeconds = 60,     -- extra wait beyond mission duration
    missions = {
        {
            name = "T1 Diamond",
            miner = "kubejs:microminer_t1",   -- reusable; never crafted
            minerReturnsDamaged = false,      -- true if mission returns _damaged
            consumables = {                   -- autocrafted as needed
                { name = "kubejs:basic_drilling_kit", count = 1 },
                { name = "gtceu:diamond_drill_head", count = 1 },
                { name = "kubejs:gem_sensor", count = 1 },
            },
            fluids = { { name = "gtceu:rocket_fuel", amount = 2000 } },
            outputs = {                      -- expected, for verification/display
                { name = "gtceu:raw_diamond", count = 48 },
                ...
            },
            requiredMicroverse = "normal",  -- none|normal|hostile|shattered|corrupted
            durationSeconds = 100,
            eutTier = "hv",                -- informational / sanity check
        },
        ...
    },
}
```

- `outputs` are **verification only** — the program imports whatever is in
  the barrel; counts are checked and reported, not gated on.
- `requiredMicroverse` cannot be read from the machine (no peripheral); it is
  a warning field (shown in status; timeout failure ⇒ "check microverse
  type"). Missions that change microverse type (`updateMicroverse`) are
  **not** tracked — the field is the pre-mission requirement only.
- `miner` is a single item (count 1). Stabilized miners are just another
  `miner` name (`kubejs:stabilized_microminer_t<N>`).

### 4.2 Manager settings (serialized cfg, like autocrafter)

`useMonitor`, `monitorName`, `monitorScale`, `slideshowEnabled`,
`startupEnabled`, `checkForUpdates`, `version`, `controllerSide`
(default `back`), `masterAddress` (rednet address of the Master, if
linked), `autoRepeat` (per-mission toggles, §2.1). Rednet is wireless;
no modem-type setting.

### 4.3 Master config (static slave list)

Slaves: `{ name = "Projector 1", address = <rednet id> }` — the Master
fetches each slave's mission list at poll time, so no per-slave mission
duplication in the Master config. Master settings: `useMonitor`,
`monitorName`, `monitorScale`, `checkForUpdates`, `version`, plus
`inventorySide` (adjacent inventory for the token queue, nil if unused) and
`tokenPollSeconds` (default 5). Offline / unreachable slaves are shown as
such.

---

## 5. Master↔Slave protocol (rednet; wired or wireless modem)

- Slaves open rednet on their modem, register an ID, and answer status polls.
- Master polls each slave every ~5 s: `{ state, mission, startedAt,
  duration, autoRepeat, progress, maxProgress, isActive, workingEnabled }`.
  Slave replies include its mission list (name + miner + requiredMicroverse)
  for display. The Master shows per-slave progress bars, the `[Working /]`
  spinner, and a red error when `workingEnabled` is false.
- Master → slave: `start { missionName }` (matched by name in the slave's
  config). Slave replies `accepted` / `busy` / `unknown_mission` / `no_miner`.
- **Dispatch throttle: at most one start per second** (§3.2) — no miner
  reservation protocol.
- `stop` cancels a running mission (Manager aborts, recovers barrel contents,
  reports).
- Slaves report their **last mission result** (`success` / `failure` +
  mission name) in status polls; the Master uses it for token reinsertion
  (§3.2.1).

---

## 6. Distribution & updates

- One-file installer per program (atomic temp-file + rename, never touches
  `*.cfg`, presence check over the full file tree).
- **Version branches:** when a release is made, a new branch named
  `v<version>` (e.g. `v1.0`) is created from the release commit, with the
  files copied there as a frozen snapshot. A GitHub release (tag + notes)
  is published for the same version. `main` keeps developing; branches are
  never modified after creation.
- **Installer argument:** `micromanager [version]` / `micromaster [version]`.
  With no argument, the installer downloads from `main` (latest). With a
  version argument (e.g. `micromanager 1.0`), it downloads from branch
  `v1.0` — the exact release snapshot. Raw URLs:
  `https://raw.githubusercontent.com/<owner>/<repo>/<branch>/<path>`.
  The update check compares the installed `version.txt` against `main`'s
  `version.txt` (bounded, silent on failure, never blocks), mirroring
  autocrafter's update.lua; an installed old branch therefore still offers
  the update.
- AI disclaimer header: `Disclaimer: This program was primarily written by AI.`
  (exact wording, as in autocrafter).

---

## 7. Non-goals (v1)

- No in-game mission editor (config is hand-written Lua).
- No parallels (multiple miners at once).
- No projector state reading (type/integrity) — no peripheral exists.
- No fluid outputs (none exist in the recipe type).
- No damaged-miner repair automation.
- No 0.7 support.

## 8. Acceptance

- `luac -p` passes on all files; Lua 5.1 only.
- Manager: feed/wait/collect works on a real projector via barrel + pipes;
  progress bar + `[Working /]` spinner show while `isActive`; `isWorkingEnabled`
  false ⇒ blinking red error locally and reported to the Master; timeout
  recovers barrel contents; missing consumable autocrafts; no miner ⇒ waits,
  never crafts; repeat prompt / auto-repeat button work.
- Master: touch starts a mission on an idle slave; status refreshes;
  offline slaves shown; one start per second throttle holds.
- Master token queue: renamed token in the inventory dispatches one mission
  per count; token reinserted into AE only after success; failed missions
  leave the token in place; no idle slave ⇒ tokens wait for the next poll.
- Installers: fresh install, update offer, cfg preserved.
