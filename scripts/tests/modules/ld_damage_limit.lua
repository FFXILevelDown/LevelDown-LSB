describe('Physical damage limit', function()
    -- damage_limit raises the holder's own pDIF cap (job trait), it must not cap damage the holder takes
    it('does not cap damage taken by a holder of the trait', function()
        xi.test.world:spawnPlayer({ zone = xi.zone.CRAWLERS_NEST_S, job = xi.job.WAR, level = 99 })
        local mob = GetMobByID(17478063) -- Apex_Lugcrawler
        mob:spawn()
        mob:setMod(xi.mod.DAMAGE_LIMIT, 20)

        local melee  = mob:physicalDmgTaken(1000, xi.damageType.SLASHING)
        local ranged = mob:rangedDmgTaken(1000, xi.damageType.PIERCING)

        assert(melee > 20, 'melee damage capped at ' .. melee)
        assert(ranged > 20, 'ranged damage capped at ' .. ranged)
    end)
end)
