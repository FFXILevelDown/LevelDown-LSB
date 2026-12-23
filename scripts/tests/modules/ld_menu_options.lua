-- LD Menu Options (modules/LevelDown Custom Modules/content/LD Menu Options)
describe('LD Menu Options', function()
    local function spawn(level)
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.WAR, level = level })
        player:setCharVar('Ratio', 3) -- LD 75 Cap warps characters without one to the setup deck
        player:setCharVar('LevelCap', 99)
        return player
    end

    it('runs the handler set up for a page and position', function()
        local player = spawn(99)
        local ran    = nil
        xi.ld.menuOptions.handlers[1][13] = function(who)
            ran = who
        end

        xi.ld.menuOptions.recent[player:getID()] = nil
        xi.ld.menuOptions.command.onTrigger(player, 1, 13)
        xi.ld.menuOptions.handlers[1][13] = nil
        assert(ran == player, 'page 1 position 13 should run its handler')
    end)

    it('ignores a second command within the wait', function()
        local player = spawn(99)
        local count  = 0
        xi.ld.menuOptions.handlers[2][14] = function()
            count = count + 1
        end

        xi.ld.menuOptions.recent[player:getID()] = nil
        xi.ld.menuOptions.command.onTrigger(player, 2, 14)
        xi.ld.menuOptions.command.onTrigger(player, 2, 14)
        xi.ld.menuOptions.handlers[2][14] = nil
        assert(count == 1, 'two commands in a row should run the handler once')
    end)
end)
