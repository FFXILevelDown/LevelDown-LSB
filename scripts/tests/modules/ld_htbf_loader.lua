-- HTBF loader (modules/LevelDown Custom Modules/lua/battlefields/htbf_loader.lua) and module zone ids
describe('LD HTBF loader', function()
    it('registers module battlefields behind the core ones', function()
        local contents = xi.battlefield.contentsByZone[xi.zone.CLOISTER_OF_FLAMES]
        local content  = xi.battlefield.contents[xi.battlefield.id.TRIAL_BY_FIRE_II]

        assert(content, 'Trial by Fire II should be registered')
        assert(contents[1] ~= content, 'a core battlefield should own the shared entry handlers')
        assert(InteractionGlobal.lookup.containers[content.id], 'its handlers should be in the interaction lookup')
    end)

    it('gives the battlefield its mob ids', function()
        local content = xi.battlefield.contents[xi.battlefield.id.WARRIORS_PATH_II]
        local ids     = zones[xi.zone.SEALIONS_DEN].mob

        assert(content, 'Warriors Path II should be registered')
        assert(type(ids.TENZEN_HTBF) == 'number', 'data/zone_ids should add TENZEN_HTBF')
        assert(type(ids.CHERUKIKI) == 'number', 'core ids should still be there')
    end)

    it('applies a mob\'s mixins', function()
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.CLOISTER_OF_FLAMES, job = xi.job.WAR, level = 75 })
        player:setCharVar('Ratio', 3)

        local mob = player:getZone():queryEntitiesByName('Ifrit_Prime_HTBF')[1]
        assert(mob, 'Ifrit Prime should be in the zone')
        assert(mob:hasListener('ENGAGE'), 'job_special should be attached')
    end)
end)
