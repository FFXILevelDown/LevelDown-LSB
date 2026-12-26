-----------------------------------
-- High-tier fights whose mobs come from the module: data/zones/{the_celestial_nexus,jade_sepulcher}
-----------------------------------
describe('LD HTBF fights', function()
    local player

    after_each(function()
        if player:getBattlefield() then
            player:leaveBattlefield(xi.battlefield.leaveCode.EXIT)
        end
    end)

    it('runs Celestial Nexus II through both phases', function()
        player = xi.test.world:spawnPlayer({ zone = xi.zone.THE_CELESTIAL_NEXUS, job = xi.job.WAR, level = 99 })
        player:addKeyItem(xi.keyItem.CELESTIAL_NEXUS_PHANTOM_GEM)
        player.bcnm:enter('_513', xi.battlefield.id.CELESTIAL_NEXUS_II)

        local base      = zones[xi.zone.THE_CELESTIAL_NEXUS].mob.EALDNARCHE_HTBF
        local eald      = player.entities:get(base)
        local exoplates = player.entities:get(base + 1)
        assert(eald:isSpawned() and exoplates:isSpawned(), 'phase 1 should be up')
        assert(eald:getMainLvl() >= 120, 'Eald\'narche should be the high-tier one')
        assert(eald:getMaxHP() >= 80000, 'Eald\'narche should have high-tier HP')

        exoplates:setUnkillable(false)
        eald:setUnkillable(false)
        player:claimAndKillMob(exoplates)
        player:claimAndKillMob(eald)
        player.events:expect({ eventId = 32004 })

        local phaseTwo = player.entities:get(base + 2)
        assert(phaseTwo:isSpawned(), 'phase 2 should follow the cutscene')
        player:claimAndKillMob(phaseTwo)
        player.bcnm:expectWin()
    end)

    for arena = 1, 3 do
        it(string.format('runs Puppet in Peril II in arena %d', arena), function()
            player = xi.test.world:spawnPlayer({ zone = xi.zone.JADE_SEPULCHER, job = xi.job.WAR, level = 99 })
            local content = xi.battlefield.contents[xi.battlefield.id.PUPPET_IN_PERIL_II]
            local ids     = zones[xi.zone.JADE_SEPULCHER].mob
            local offset  = (arena - 1) * 7

            player:addKeyItem(xi.keyItem.PUPPET_IN_PERIL_PHANTOM_GEM)
            local result = player:registerBattlefield(content.battlefieldId, arena, player:getID(), content)
            assert(result == xi.battlefield.returnCode.CUTSCENE, string.format('arena should register, got %d', result))
            player:enterBattlefield()
            xi.test.world:tick()

            local boss = GetMobByID(ids.LANCELORD_GAHEEL_JA_HTBF + offset)
            assert(boss and not boss:isSpawned(), 'the boss should wait for its guards')

            for guard = 1, 5 do
                local mob = player.entities:get(ids.LANCELORD_GAHEEL_JA_HTBF + offset + guard)
                assert(mob:isSpawned(), string.format('guard %d should be up', guard))
                assert(mob:getMainLvl() >= 120, string.format('guard %d should be high-tier', guard))
                assert(not boss:isSpawned(), 'the boss came before the last guard fell')
                player:claimAndKillMob(mob)
            end

            assert(boss:isSpawned(), 'the boss should follow the fifth guard')
            player:claimAndKillMob(player.entities:get(boss:getID()))
            assert(player:getBattlefield():getStatus() == xi.battlefield.status.WON, 'killing the boss should win')
        end)
    end
end)
