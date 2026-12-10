describe('LD Blue Magic set traits', function()
    local cases =
    {
        { 'natures_meditation',   700, 'ACCURACY_BONUS' },
        { 'tempestuous_upheaval', 701, 'EVASION_BONUS' },
        { 'rending_deluge',       702, 'MAGIC_DEFENSE_BONUS' },
        { 'embalming_earth',      703, 'ATTACK_BONUS' },
        { 'paralyzing_triad',     704, 'SKILLCHAIN_BONUS' },
        { 'foul_waters',          705, 'RESIST_SILENCE' },
        { 'retinal_glare',        707, 'CONSERVE_MP' },
        { 'subduction',           708, 'MAGIC_ATTACK_BONUS' },
        { 'thrashing_assault',    709, 'DOUBLE_ATTACK' },
        { 'erratic_flutter',      710, 'FAST_CAST' },
        { 'restoral',             711, 'MAX_HP_BOOST' },
        { 'rail_cannon',          712, 'MAGIC_BURST_BONUS' },
        { 'diffusion_ray',        713, 'STORE_TP' },
        { 'sinker_drill',         714, 'CRITICAL_ATTACK_BONUS' },
        { 'molting_plumage',      715, 'DUAL_WIELD' },
        { 'nectarous_deluge',     716, 'BEAST_KILLER' },
        { 'sweeping_gouge',       717, 'LIZARD_KILLER' },
        { 'atramentous_libation', 718, 'DEFENSE_BONUS' },
        { 'searing_tempest',      719, 'ATTACK_BONUS' },
        { 'spectral_floe',        720, 'MAGIC_ATTACK_BONUS' },
        { 'anvil_lightning',      721, 'ACCURACY_BONUS' },
        { 'entomb',               722, 'DEFENSE_BONUS' },
        { 'saurian_slide',        723, 'INQUARTATA' },
        { 'palling_salvo',        724, 'TENACITY' },
        { 'blinding_fulgor',      725, 'MAGIC_EVASION_BONUS' },
        { 'scouring_spate',       726, 'MAGIC_DEFENSE_BONUS' },
        { 'silent_storm',         727, 'EVASION_BONUS' },
        { 'tenebral_crush',       728, 'MAGIC_ACCURACY_BONUS' },
    }

    local function spawn(mainJob, subJob)
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = mainJob, level = 99 })

        player:changesJob(subJob)
        player:setsLevel(99)

        return player
    end

    local function sweep(label, mainJob, subJob, bonus)
        local player = spawn(mainJob, subJob)
        local miss   = {}

        if bonus then
            player:addMod(xi.mod.BLUE_JOB_TRAIT_BONUS, bonus)
        end

        for _, case in ipairs(cases) do
            local trait = xi.trait[case[3]]

            player:addSpell(case[2])
            player.actions:setBlueSpells({ case[2] })

            if trait == nil then
                table.insert(miss, case[1] .. '(no enum ' .. case[3] .. ')')
            elseif not player:hasTrait(trait) then
                table.insert(miss, case[1] .. '(set=' .. #player:getSetBlueSpells() .. ')')
            end
        end

        assert(#miss == 0, label .. ' missing traits: ' .. table.concat(miss, ' '))
    end

    it('sweeps every 8 point spell', function()
        sweep('BLU/WAR', xi.job.BLU, xi.job.WAR)
        sweep('WAR/BLU', xi.job.WAR, xi.job.BLU)
        sweep('BLU/WAR gift1', xi.job.BLU, xi.job.WAR, 1)
        sweep('BLU/WAR gift2', xi.job.BLU, xi.job.WAR, 2)
        sweep('RDM/BLU', xi.job.RDM, xi.job.BLU)
        sweep('BLU/NIN', xi.job.BLU, xi.job.NIN)
    end)

    it('keeps sub job traits through zoning', function()
        local list   = { 547, 632, 674, 678, 679, 701, 705, 708, 710, 711, 715, 720 }
        local player = spawn(xi.job.RDM, xi.job.BLU)

        for _, id in ipairs(list) do
            player:addSpell(id)
        end

        player.actions:setBlueSpells(list)
        player:gotoZone(xi.zone.EAST_RONFAURE)
        xi.test.world:skipTime(10)

        assert(#player:getSetBlueSpells() == #list, 'Expected the whole set to survive zoning')
        assert(player:hasTrait(xi.trait.DUAL_WIELD), 'Expected Dual Wield after zoning')
        assert(player:getMod(xi.mod.DUAL_WIELD) == 10, 'Expected Dual Wield I after zoning')
    end)
end)
