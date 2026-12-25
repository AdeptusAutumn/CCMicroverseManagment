--[[
    Microverse Manager — mission configuration.

    Hand-written Lua. This file is loaded by the program and validated at
    startup; bad entries are reported and refused.

    Field reference:
      name                Display name. Used for Master matching and token
                         display-name matching. Must be unique.
      miner              Reusable microminer item id (count 1). Never crafted.
                         e.g. "kubejs:microminer_t1" or
                         "kubejs:stabilized_microminer_t6".
      minerReturnsDamaged  true when the mission returns a _damaged miner.
      consumables        Items fed into the barrel; autocrafted as needed.
                         { { name = ..., count = ... }, ... }
      fluids             Fluids fed into the fluid handler.
                         { { name = ..., amount = ... }, ... }
      outputs            Expected outputs, for verification/display only.
                         { { name = ..., count = ... }, ... }
      requiredMicroverse  "none" | "normal" | "hostile" | "shattered" |
                         "corrupted". Warning field only — the machine
                         state cannot be read from CC.
      durationSeconds    Mission duration, for the timeout.
      eutTier            Informational sanity check (e.g. "hv").
]]

return {
    -- This projector's tier (Basic=1, Advanced=2, Elite=3, Hyperbolic=4).
    projectorTier = 1,

    -- Sides next to the computer (through a wired modem if awkward).
    controllerSide = "back",   -- projector main block
    barrelSide = "north",      -- barrel next to the ME Bridge
    fluidSide = "west",        -- fluid handler (nil if no fluids)

    -- Extra wait beyond the mission duration, for pipe travel time.
    pipeMarginSeconds = 60,

    missions = {
        {
            name = "T1 Diamond",
            miner = "kubejs:microminer_t1",
            minerReturnsDamaged = false,
            consumables = {
                { name = "kubejs:basic_drilling_kit", count = 1 },
                { name = "gtceu:diamond_drill_head", count = 1 },
                { name = "kubejs:gem_sensor", count = 1 },
            },
            fluids = { { name = "gtceu:rocket_fuel", amount = 2000 } },
            outputs = {
                { name = "gtceu:raw_diamond", count = 48 },
                { name = "gtceu:raw_apatite", count = 32 },
                { name = "gtceu:raw_tricalcium_phosphate", count = 48 },
                { name = "gtceu:raw_nether_quartz", count = 32 },
            },
            requiredMicroverse = "normal",
            durationSeconds = 100,
            eutTier = "hv",
        },
        {
            name = "T1 Goethite",
            miner = "kubejs:microminer_t1",
            minerReturnsDamaged = false,
            consumables = {
                { name = "kubejs:basic_drilling_kit", count = 1 },
                { name = "gtceu:invar_drill_head", count = 1 },
            },
            fluids = { { name = "gtceu:rocket_fuel", amount = 2000 } },
            outputs = {
                { name = "gtceu:raw_goethite", count = 64 },
                { name = "gtceu:raw_goethite", count = 48 },
                { name = "gtceu:raw_yellow_limonite", count = 64 },
                { name = "gtceu:raw_garnierite", count = 32 },
                { name = "gtceu:raw_nickel", count = 32 },
            },
            requiredMicroverse = "normal",
            durationSeconds = 100,
            eutTier = "hv",
        },
        {
            name = "T1 Cassiterite",
            miner = "kubejs:microminer_t1",
            minerReturnsDamaged = false,
            consumables = {
                { name = "kubejs:basic_drilling_kit", count = 1 },
                { name = "gtceu:bronze_drill_head", count = 1 },
            },
            fluids = { { name = "gtceu:rocket_fuel", amount = 2000 } },
            outputs = {
                { name = "gtceu:raw_cassiterite", count = 32 },
                { name = "gtceu:raw_chalcopyrite", count = 64 },
                { name = "gtceu:raw_chalcopyrite", count = 48 },
                { name = "gtceu:raw_zeolite", count = 16 },
            },
            requiredMicroverse = "normal",
            durationSeconds = 100,
            eutTier = "hv",
        },
    },
}
