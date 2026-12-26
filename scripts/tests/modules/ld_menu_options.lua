-- LD Menu Options (modules/LevelDown Custom Modules/content/LD Menu Options)
describe('LD Menu Options', function()
    local function spawn(level)
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.WAR, level = level })
        player:setCharVar('Ratio', 3) -- LD 75 Cap warps characters without one to the setup deck
        player:setCharVar('LevelCap', 99)
        return player
    end

    -- Runs !ldmenu with a test action set up on the entry; returns how often the action ran and what it was given.
    local function trigger(player, page, position, times, remote)
        local ran = { count = 0 }
        xi.ld.menuOptions.actions['ld_test'] =
        {
            label  = 'Test',
            help   = 'Test',
            remote = remote,
            run    = function(who, entry)
                ran.count  = ran.count + 1
                ran.player = who
                ran.param  = entry.param
            end,
        }
        xi.ld.menuOptions.entries[page][position] = { action = 'ld_test', param = 'hello' }
        xi.ld.menuOptions.recent[player:getID()]  = nil
        for _ = 1, times do
            xi.ld.menuOptions.command.onTrigger(player, page, position)
        end

        xi.ld.menuOptions.entries[page][position] = nil
        xi.ld.menuOptions.actions['ld_test']      = nil
        return ran
    end

    it('runs the action picked for a page and position', function()
        local player = spawn(99)
        local ran    = trigger(player, 1, 13, 1)
        assert(ran.player == player, 'page 1 position 13 should run its action')
        assert(ran.param == 'hello', 'the action should get the entry\'s text')
    end)

    it('ignores a second command within the wait', function()
        local player = spawn(99)
        local ran    = trigger(player, 2, 14, 2)
        assert(ran.count == 1, 'two commands in a row should run the action once')
    end)

    it('keeps remote actions from Traditional path characters', function()
        local player = spawn(99)
        player:setCharVar('Ratio', 1)
        local ran = trigger(player, 1, 14, 1, true)
        assert(ran.count == 0, 'a Traditional path character should not run a remote action')
    end)
end)
