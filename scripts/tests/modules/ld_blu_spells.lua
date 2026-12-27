-- Cast times and recasts are in seconds, from each spell's BG Wiki page. They are set in
-- modules/LevelDown Custom Modules/data/spells.yaml.
describe('LD Blue Magic spells', function()
    -- name, spell id, cast time, recast, cast on self
    local cases =
    {
        { 'metallic_body',         517,    7,    60, true  },
        { 'death_ray',             522,  4.5,    30, false },
        { 'ice_break',             531,    5, 33.75, false },
        { 'poison_breath',         536,    5,    60, false },
        { 'magic_fruit',           593,  3.5,     6, true  },
        { 'infrasonics',           610,    5,   120, false },
        { 'bomb_toss',             626,    4,    25, false },
        { 'enervation',            633,    6,    60, false },
        { 'warm_up',               636,    7,   120, true  },
        { 'amplification',         642,    7,   120, true  },
        { 'zephyr_mantle',         647,    7,    60, true  },
        { 'regurgitation',         648,    5,    24, false },
        { 'seedspray',             650,    4,    35, false },
        { 'corrosive_ooze',        651,  4.5,    30, false },
        { 'spiral_spin',           652,    4,    45, false },
        { 'triumphant_roar',       655,    3,    90, true  },
        { 'acrid_stream',          656,    4,    23, false },
        { 'blazing_bound',         657,    6,    30, false },
        { 'plenilune_embrace',     658,    4,    10, true  },
        { 'demoralizing_roar',     659, 2.75,    20, false },
        { 'cimicine_discharge',    660,    3,    20, false },
        { 'battery_charge',        662,    5,    75, true  },
        { 'leafstorm',             663,    7,    62, false },
        { 'regeneration',          664,    2,    60, true  },
        { 'final_sting',           665,    5,    11, false },
        { 'vanity_dive',           667,  0.5,    40, false },
        { 'whirl_of_rage',         669,    1,    30, false },
        { 'benthic_typhoon',       670,  0.5,    55, false },
        { 'osmosis',               672,    4,   120, false },
        { 'thermal_pulse',         675,  5.5,    70, false },
        { 'dream_flower',          678,  2.5,    45, false },
        { 'occultation',           679,    2,    90, true  },
        { 'charged_whisker',       680,    5,    85, false },
        { 'winds_of_promyvion',    681,    3,    20, true  },
        { 'everyones_grudge',      683,  5.5,    70, false },
        { 'barrier_tusk',          685,    6,    60, true  },
        { 'mortal_ray',            686,    8,   150, false },
        { 'water_bomb',            687,    3,    32, false },
        { 'heavy_strike',          688,    1,    30, false },
        { 'dark_orb',              689,    9,    72, false },
        { 'white_wind',            690,    7,    20, true  },
        { 'sudden_lunge',          692,    1,    12, false },
        { 'quadrastrike',          693,    2,  42.5, false },
        { 'vapor_spray',           694,    3,    56, false },
        { 'orcish_counterstance',  696,  4.5,   120, true  },
        { 'wind_breath',           698,  1.5,  29.5, false },
        { 'embalming_earth',       703,  4.5,    24, false },
        { 'paralyzing_triad',      704,    1,    15, false },
        { 'glutinous_dart',        706,    1,     6, false },
        { 'retinal_glare',         707,    1,    45, false },
        { 'subduction',            708,  0.5,     5, false },
        { 'erratic_flutter',       710,    1,    45, true  },
        { 'diffusion_ray',         713,  4.5,    45, false },
        { 'sinker_drill',          714,    1,    20, false },
        { 'atramentous_libations', 718,    4,   180, false },
        { 'spectral_floe',         720,    5,    60, false },
        { 'anvil_lightning',       721,    5,    60, false },
        { 'entomb',                722,    5,    60, false },
        { 'scouring_spate',        726,    5,    60, false },
        { 'silent_storm',          727,    5,    60, false },
        { 'thunderbolt',           736,  8.5,    30, false },
        { 'harden_shell',          737,  1.5,    25, true  },
        { 'droning_whirlwind',     744,  1.5,    22, false },
        { 'blistering_roar',       746,  0.5,   120, false },
    }

    local player
    local mob

    before_each(function()
        player = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.BLU, level = 99 })
        mob    = player.entities:moveTo('Forest_Hare')

        player:addMod(xi.mod.MP, 2000)
        player:capAllSkills()
        player:addMod(xi.mod.SPELLINTERRUPT, 100)
        player:updateHealth()
        player:setUnkillable(true)

        mob:spawn()
        mob:setUnkillable(true)
        mob:setAutoAttackEnabled(false)
        mob:setMobAbilityEnabled(false)
        mob:setMobMod(xi.mobMod.NO_MOVE, 1)
    end)

    -- Casts the spell and returns the measured cast time and recast
    local function cast(spell, onSelf)
        player:eraseAllStatusEffect()
        player:delStatusEffectSilent(xi.effect.HASTE)
        mob:setHP(mob:getMaxHP())
        player:setHP(player:getMaxHP())
        player:setMP(player:getMaxMP())
        player:addSpell(spell)

        if spell >= 736 then
            player:addStatusEffect(xi.effect.UNBRIDLED_LEARNING, { power = 16, duration = 60, origin = player })
        else
            player.actions:setBlueSpells({ spell })
            xi.test.world:skipTime(15)
        end

        player:setPos(mob:getXPos() + 1, mob:getYPos(), mob:getZPos())
        player:lookAt(mob:getPos())

        local castAt = xi.test.world:getSteadyTime()
        player.actions:useSpell(onSelf and player or mob, spell)

        while
            not player:hasRecast(xi.recast.MAGIC, spell) and
            xi.test.world:getSteadyTime() < castAt + 15
        do
            xi.test.world:skipTime(0)
        end

        local recastAt = xi.test.world:getSteadyTime()
        while
            player:hasRecast(xi.recast.MAGIC, spell) and
            xi.test.world:getSteadyTime() < recastAt + 200
        do
            xi.test.world:skipTime(1)
        end

        return recastAt - castAt, xi.test.world:getSteadyTime() - recastAt
    end

    it('matches BG Wiki', function()
        local wrong = {}

        for _, case in ipairs(cases) do
            local castTime, recast = cast(case[2], case[5])

            -- The clock moves in steps of 0.4 seconds while casting and up to 1.5 seconds after
            if math.abs(castTime - case[3]) > 0.9 or math.abs(recast - case[4]) > 1.6 then
                table.insert(wrong, string.format('%s: expected %.2f and %.2f, got %.2f and %.2f', case[1], case[3], case[4], castTime, recast))
            end
        end

        assert(#wrong == 0, table.concat(wrong, '; '))
    end)

    it('damages without script errors', function()
        local spells =
        {
            xi.magic.spell.EVERYONES_GRUDGE,
            xi.magic.spell.BARBED_CRESCENT,
            xi.magic.spell.ATRAMENTOUS_LIBATIONS,
            xi.magic.spell.ANVIL_LIGHTNING,
            xi.magic.spell.BLOODRAKE,
        }

        player:addMod(xi.mod.ACC, 1000)
        player:addMod(xi.mod.MACC, 1000)

        for _, spell in ipairs(spells) do
            local hits = 0

            mob:addListener('TAKE_DAMAGE', 'LD_BLU_TEST', function(_, amount)
                hits = hits + amount
            end)

            cast(spell, false)
            mob:removeListener('LD_BLU_TEST')
            assert(hits > 0, string.format('spell %d did no damage', spell))
        end

        for _, line in ipairs(xi.test.world:getLogs()) do
            assert(not string.find(line, 'onSpellCast', 1, true), line)
        end
    end)

    it('erases an effect with Winds of Promyvion', function()
        player:addSpell(xi.magic.spell.WINDS_OF_PROMYVION)
        player.actions:setBlueSpells({ xi.magic.spell.WINDS_OF_PROMYVION })
        xi.test.world:skipTime(15)
        player:addStatusEffect(xi.effect.SLOW, { power = 1000, duration = 300, origin = mob })
        player.actions:useSpell(player, xi.magic.spell.WINDS_OF_PROMYVION)
        xi.test.world:skipTime(4)
        xi.test.world:skipTime(4)

        assert(not player:hasStatusEffect(xi.effect.SLOW), 'Slow should have been erased')
    end)

    it('drains (skill x 0.11) x 9 with Atramentous Libations', function()
        local expected = math.floor(player:getSkillLevel(xi.skill.BLUE_MAGIC) * 0.11) * 9 * xi.settings.main.BLUE_POWER
        local drained  = 0

        mob:addMod(xi.mod.HP, 5000)
        mob:updateHealth()
        mob:addListener('TAKE_DAMAGE', 'LD_BLU_TEST', function(_, amount)
            drained = drained + amount
        end)

        player:addMod(xi.mod.MACC, 1000)
        cast(xi.magic.spell.ATRAMENTOUS_LIBATIONS, false)

        -- Day and weather move the result a little
        assert(drained > expected * 0.7 and drained < expected * 1.4, string.format('expected about %d, got %d', expected, drained))
    end)

    it('uses BG Wiki MP costs', function()
        for _, case in ipairs({ { xi.magic.spell.POLLEN, 5, true }, { xi.magic.spell.BLOOD_SABER, 48, false } }) do
            local mpAtCast = 0

            player:addListener('MAGIC_USE', 'LD_BLU_TEST', function(caster)
                mpAtCast = caster:getMP()
            end)

            cast(case[1], case[3])
            player:removeListener('LD_BLU_TEST')

            assert(player:getMaxMP() - mpAtCast == case[2], string.format('spell %d cost %d MP', case[1], player:getMaxMP() - mpAtCast))
        end
    end)
end)
