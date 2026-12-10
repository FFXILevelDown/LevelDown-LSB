-- LD Adventurer Bonus (modules/LevelDown Custom Modules/content/LD Adventurer Bonus)
describe('LD Adventurer Bonus', function()
    local bonus = xi.ld.adventurerBonus

    -- 99-path characters keep a power 0 placeholder while they don't qualify
    local function hasBonus(player)
        local effect = player:getStatusEffect(xi.effect.ADVENTURER_BONUS)
        return effect ~= nil and effect:getPower() == 1
    end

    local function spawn(level, cap)
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.WAR, level = level })
        player:setCharVar('Ratio', 3) -- LD 75 Cap warps characters without one to the setup deck
        player:setCharVar('LevelCap', cap)
        return player
    end

    local function mods(player)
        local out = {}
        for _, mod in ipairs(bonus.mods) do
            out[mod[1]] = player:getMod(mod[1])
        end

        return out
    end

    it('gives every mod to a 99-path character at 99', function()
        local player = spawn(99, 99)
        player:delStatusEffect(xi.effect.ADVENTURER_BONUS)
        local before = mods(player)

        bonus.update(player)
        assert(hasBonus(player), 'bonus missing at 99')

        local after = mods(player)
        for _, mod in ipairs(bonus.mods) do
            local gained = after[mod[1]] - before[mod[1]]
            assert(gained == mod[2], string.format('mod %d gained %d, expected %d', mod[1], gained, mod[2]))
        end
    end)

    it('takes the mods back off when the character stops qualifying', function()
        local player = spawn(99, 99)
        player:delStatusEffect(xi.effect.ADVENTURER_BONUS)
        local before = player:getMod(xi.mod.ACC)

        bonus.update(player)
        player:setCharVar('LevelCap', 75)
        bonus.update(player)

        assert(not hasBonus(player), 'bonus still on after LevelCap 75')
        assert(player:getMod(xi.mod.ACC) == before, 'ACC not restored, got ' .. player:getMod(xi.mod.ACC) .. ' expected ' .. before)
    end)

    it('skips the 75 path, levels below 99, and Paragon trials', function()
        local p75 = spawn(99, 75)
        bonus.update(p75)
        assert(not hasBonus(p75), '75-path character got the bonus')

        local low = spawn(98, 99)
        bonus.update(low)
        assert(not hasBonus(low), 'level 98 character got the bonus')

        local trial = spawn(99, 99)
        trial:addStatusEffect(xi.effect.PARAGON_TRIAL, { power = 1, duration = 0, icon = xi.effect.NONE, silent = true, origin = trial })
        bonus.update(trial)
        assert(not hasBonus(trial), 'character in a Paragon trial got the bonus')
        trial:delStatusEffect(xi.effect.PARAGON_TRIAL)
    end)

    it('does not stack when updated twice', function()
        local player = spawn(99, 99)
        player:delStatusEffect(xi.effect.ADVENTURER_BONUS)
        local before = player:getMod(xi.mod.ACC)

        bonus.update(player)
        bonus.update(player)

        assert(player:getMod(xi.mod.ACC) - before == 50, 'ACC gained ' .. (player:getMod(xi.mod.ACC) - before))
    end)
end)
