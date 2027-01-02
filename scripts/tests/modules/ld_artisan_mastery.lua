-- LD Artisan Mastery (modules/LevelDown Custom Modules/content/LD Artisan Mastery)
describe('LD Artisan Mastery', function()
    local function spawn(level)
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.WAR, level = level })
        player:setCharVar('Ratio', 3) -- LD 75 Cap warps characters without one to the setup deck
        player:setCharVar('LevelCap', 99)
        return player
    end

    local function cleanup(player)
        for index in ipairs(xi.ld.artisanMastery.crafts) do
            player:setCharVar(string.format(xi.ld.artisanMastery.var.POINTS, index), 0)
            player:setCharVar(string.format(xi.ld.artisanMastery.var.ORDER, index), 0)
            player:setCharVar(string.format(xi.ld.artisanMastery.var.DONE, index), 0)
            player:setCharVar(string.format(xi.ld.artisanMastery.var.REROLL, index), 0)
        end
    end

    it('turns points into ranks: 50 per skill rank, 100 per HQ rank, capped at 200', function()
        local mastery = xi.ld.artisanMastery
        assert(mastery.getRank(0) == 0, 'no points, no rank')
        assert(mastery.getRank(49) == 0, '49 points is still rank 0')
        assert(mastery.getRank(50) == 1, '50 points is rank 1')
        assert(mastery.getRank(2050) == 41, '2050 points is rank 41')
        assert(mastery.getRank(2149) == 41, '2149 points is still rank 41')
        assert(mastery.getRank(2150) == 42, '2150 points is rank 42')
        assert(mastery.getRank(17950) == 200, '17950 points is rank 200')
        assert(mastery.getRank(99999) == 200, 'rank caps at 200')
        assert(mastery.pointsToNext(17950) == 0, 'nothing to earn at the cap')
    end)

    it('applies skill ranks to the craft mod and later ranks to that craft HQ rate only', function()
        local player  = spawn(99)
        local mastery = xi.ld.artisanMastery
        cleanup(player)

        local woodBefore  = player:getMod(xi.mod.WOOD)
        local smithBefore = player:getMod(xi.mod.SMITH)

        mastery.addPoints(player, 1, 50 * 10)
        assert(player:getMod(xi.mod.WOOD) == woodBefore + 10, 'rank 10 gives +10 woodworking')
        assert(player:getMod(xi.mod.SYNTH_HQ_RATE_WOODWORKING) == 0, 'no HQ rate below rank 42')

        mastery.addPoints(player, 1, 2050 - 500 + 100 * 5)
        assert(player:getMod(xi.mod.WOOD) == woodBefore + 41, 'skill bonus stops at +41')
        assert(player:getMod(xi.mod.SYNTH_HQ_RATE_WOODWORKING) == 5, 'rank 46 gives +5 woodworking HQ rate')
        assert(player:getMod(xi.mod.SMITH) == smithBefore, 'smithing is untouched')

        mastery.apply(player)
        assert(player:getMod(xi.mod.WOOD) == woodBefore + 41, 're-applying does not stack')

        cleanup(player)
        mastery.apply(player)
        assert(player:getMod(xi.mod.WOOD) == woodBefore, 'reset removes the bonus')
    end)

    it('gives no orders below level 110 in the craft', function()
        local player = spawn(99)
        cleanup(player)

        player:setSkillLevel(xi.skill.SMITHING, 1090)
        assert(xi.ld.artisanMastery.getOrder(player, 2) == nil, 'level 109 smith gets no order')

        player:setSkillLevel(xi.skill.SMITHING, 1100)
        local order = xi.ld.artisanMastery.getOrder(player, 2)
        assert(order ~= nil, 'level 110 smith gets an order')
        assert(order.level <= 110, 'order is within reach')

        cleanup(player)
    end)

    it('only draws orders whose other crafts are within 15 levels of the player', function()
        local player  = spawn(99)
        local mastery = xi.ld.artisanMastery
        cleanup(player)

        for _, craft in ipairs(mastery.crafts) do
            player:setSkillLevel(craft.skill, 0)
        end

        player:setSkillLevel(xi.skill.SMITHING, 1100)
        local orderVar = string.format(mastery.var.ORDER, 2)
        for _ = 1, 30 do
            player:setCharVar(orderVar, 0)
            local order = mastery.getOrder(player, 2)
            assert(order ~= nil, 'a smith with no other crafts still gets an order')
            for subIndex, subLevel in pairs(order.sub) do
                assert(subLevel <= 15, string.format('%s needs %s %d', order.name, mastery.crafts[subIndex].name, subLevel))
            end
        end

        cleanup(player)
    end)

    it('replaces an open order that is no longer in the pool', function()
        local player  = spawn(99)
        local mastery = xi.ld.artisanMastery
        cleanup(player)

        player:setSkillLevel(xi.skill.SMITHING, 1100)
        player:setCharVar(string.format(mastery.var.ORDER, 2), xi.item.CURSED_CELATA) -- cannot be signed, dropped from the pool

        local order = mastery.getOrder(player, 2)
        assert(order ~= nil and order.item ~= xi.item.CURSED_CELATA, 'stale order is replaced')
        assert(player:getCharVar(string.format(mastery.var.ORDER, 2)) == order.item, 'new order is saved')

        cleanup(player)
    end)

    it('swaps an order once per craft per day', function()
        local player  = spawn(99)
        local mastery = xi.ld.artisanMastery
        cleanup(player)

        player:setSkillLevel(xi.skill.SMITHING, 1100)
        player:setSkillLevel(xi.skill.GOLDSMITHING, 1100)

        local first   = mastery.getOrder(player, 2)
        local swapped = mastery.reroll(player, 2)
        assert(swapped ~= nil and swapped.item ~= first.item, 'reroll gives a different order')
        assert(mastery.getOrder(player, 2) == swapped, 'the new order is the open one')
        assert(mastery.rerollsLeft(player, 2) == 0, 'the reroll is used up')

        assert(mastery.reroll(player, 2) == nil, 'no second reroll today')
        assert(mastery.getOrder(player, 2) == swapped, 'a refused reroll keeps the order')

        assert(mastery.rerollsLeft(player, 3) == 1, 'goldsmithing still has its own reroll')

        cleanup(player)
    end)
end)
