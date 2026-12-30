describe('LD legacy mob stats', function()
    -- LSB's pre-patch-65 values, without the 1.5 MOB_STAT_MULTIPLIER
    local cases =
    {
        { zone = 'SIH_GATES',        mob = 'Apex_Jagil',       id = 17875218, level = 126, old = { ATT = 540, ACC = 487, DEF = 606, EVA = 573, STR = 146 } },
        { zone = 'CRAWLERS_NEST_S',  mob = 'Apex_Lugcrawler',  id = 17478063, level = 130, old = { ATT = 542, ACC = 489, DEF = 592, EVA = 587, STR = 151 } },
        { zone = 'BIBIKI_BAY',       mob = 'Locus_Camelopard', id = 16793806, level = 136, old = { ATT = 550, ACC = 492, DEF = 659, EVA = 619, STR = 166 } },
    }
    local stats = { 'ATT', 'ACC', 'DEF', 'EVA', 'STR', 'INT' }

    local function read(mob)
        local out = {}
        for _, stat in ipairs(stats) do
            out[stat] = mob:getStat(xi.mod[stat])
        end

        return out
    end

    local function show(values)
        local parts = {}
        for _, stat in ipairs(stats) do
            table.insert(parts, stat .. '=' .. values[stat])
        end

        return table.concat(parts, ' ')
    end

    for _, case in ipairs(cases) do
        it(case.mob .. ' uses the old stat formulas', function()
            xi.test.world:spawnPlayer({ zone = xi.zone[case.zone], job = xi.job.WAR, level = 99 })
            local mob = GetMobByID(case.id)

            assert(mob and mob:getName() == case.mob, case.mob .. ' not at ' .. case.id)
            assert(xi.ld.legacyStats.multiplierFor(case.mob) == 100, case.mob .. ' does not match a legacy pattern')

            mob:setMobLevel(case.level)
            local legacy = read(mob)

            for stat, value in pairs(case.old) do
                assert(legacy[stat] == value, string.format('%s %s expected %d, got %d (%s)', case.mob, stat, value, legacy[stat], show(legacy)))
            end
        end)
    end

    it('other level 100+ mobs keep the new scaling', function()
        xi.test.world:spawnPlayer({ zone = xi.zone.SIH_GATES, job = xi.job.WAR, level = 99 })
        local mob = GetMobByID(17874950) -- Burrowing_Chapuli

        mob:setMobLevel(126)
        assert(mob:getStat(xi.mod.ATT) > 1000, 'Burrowing_Chapuli ATT at 126 should be scaled, got ' .. mob:getStat(xi.mod.ATT))
    end)

    it('a pattern added at runtime applies on the next stat calculation, and exclude wins', function()
        local rules = xi.ld.legacyStats
        xi.test.world:spawnPlayer({ zone = xi.zone.SIH_GATES, job = xi.job.WAR, level = 99 })
        local chapuli = GetMobByID(17874950) -- Burrowing_Chapuli
        local jagil   = GetMobByID(17875218) -- Apex_Jagil

        table.insert(rules.patterns, '^Burrowing_')
        rules.exclude['Apex_Jagil'] = true
        chapuli:setMobLevel(126)
        jagil:setMobLevel(126)
        local chapuliAtt, jagilAtt = chapuli:getStat(xi.mod.ATT), jagil:getStat(xi.mod.ATT)
        table.remove(rules.patterns)
        rules.exclude['Apex_Jagil'] = nil

        assert(chapuliAtt < 700, 'Burrowing_Chapuli should use the old formulas, ATT ' .. chapuliAtt)
        assert(jagilAtt > 1000, 'Apex_Jagil is excluded and should be scaled, ATT ' .. jagilAtt)
    end)
end)
