-- LD Pet Item Level (modules/LevelDown Custom Modules/content/LD Pet Item Level)
describe('LD Pet Item Level', function()
    local petItemLevel = xi.ld.petItemLevel

    local function spawn(job)
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = job, level = 99 })
        player:setCharVar('Ratio', 3) -- LD 75 Cap warps characters without one to the setup deck
        player:setCharVar('LevelCap', 99)
        player:addMod(xi.mod.SUPERIOR_LEVEL, 5) -- i119 pet items need su 2
        return player
    end

    local function equip(player, item, slot)
        player:addItem(item)
        player:equipItem(item, nil, slot)
        assert(player:getEquipID(slot) == item, 'could not equip ' .. item)
    end

    local function rateFor(kind, mod)
        local rate = petItemLevel.rates[kind]
        local byMod = { [xi.mod.ACC] = rate.acc, [xi.mod.ATT] = rate.att, [xi.mod.EVA] = rate.eva }
        return byMod[mod] or 0
    end

    local function summonRamuh(sachet)
        local player = spawn(xi.job.SMN)
        if sachet then
            equip(player, 21394, xi.slot.AMMO) -- Sancus Sachet: Avatar Lv.+20
        end

        player:addSpell(xi.magic.spell.RAMUH)
        player.actions:useSpell(player, xi.magic.spell.RAMUH)
        xi.test.world:skipTime(8)

        local pet = player:getPet()
        assert(pet, 'Ramuh did not come out')
        return pet
    end

    it('adds stats for an avatar raised to 119 by Sancus Sachet', function()
        local base   = summonRamuh(false)
        local raised = summonRamuh(true)
        assert(raised:getMainLvl() == 119, 'Ramuh level ' .. raised:getMainLvl())
        assert(petItemLevel.levelsAbove99(raised) == 20, 'levels above 99: ' .. petItemLevel.levelsAbove99(raised))

        -- LSB's own formulas add almost nothing past 99, so nearly all of the gap is the bonus
        for _, mod in ipairs({ xi.mod.ACC, xi.mod.ATT, xi.mod.EVA }) do
            local gained = raised:getMod(mod) - base:getMod(mod)
            assert(gained >= rateFor('avatar', mod) * 20, string.format('mod %d gained %d from 99 to 119, expected at least %d', mod, gained, rateFor('avatar', mod) * 20))
        end
    end)

    it('adds stats for an automaton raised to 119 by Animator P', function()
        local player = spawn(xi.job.PUP)
        equip(player, 21456, xi.slot.RANGED) -- Animator P: Automaton Lv.+20
        player.actions:useAbility(player, xi.jobAbility.ACTIVATE)
        xi.test.world:skipTime(8)

        local pet = player:getPet()
        assert(pet, 'automaton did not come out')
        assert(pet:getMainLvl() == 119, 'automaton level ' .. pet:getMainLvl())
        assert(pet:getMod(xi.mod.ACC) >= rateFor('automaton', xi.mod.ACC) * 20, 'automaton ACC mod ' .. pet:getMod(xi.mod.ACC))
    end)

    it('leaves a level 99 pet alone', function()
        local player = spawn(xi.job.SMN)
        player:addSpell(xi.magic.spell.RAMUH)
        player.actions:useSpell(player, xi.magic.spell.RAMUH)
        xi.test.world:skipTime(8)

        local pet = player:getPet()
        assert(pet, 'Ramuh did not come out')
        assert(pet:getMainLvl() == 99, 'Ramuh level ' .. pet:getMainLvl())
        assert(petItemLevel.levelsAbove99(pet) == 0, 'levels above 99 at Lv99')
    end)

    it('gives a jug pet the master Pet: gear mods and Pet: TP Bonus', function()
        local function callBeast(withGear)
            local player = spawn(xi.job.BST)
            player:addMod(xi.mod.JUG_LEVEL_RANGE, 2) -- no random level roll (Monster Gloves), so both pets match
            if withGear then
                player:addMod(xi.mod.PET_ACC_EVA, 100)
                player:addMod(xi.mod.PET_ATK_DEF, 80)
                player:addMod(xi.mod.PET_TP_BONUS, 700)
            end

            player:addItem(17920, 2)
            player:equipItem(17920, nil, xi.slot.AMMO) -- Blackbeard Randy (Lv99 cap without an i119 weapon)
            player.actions:useAbility(player, xi.jobAbility.CALL_BEAST)
            xi.test.world:skipTime(5)

            local pet = player:getPet()
            assert(pet, 'no jug pet')
            return pet
        end

        local plain  = callBeast(false)
        local geared = callBeast(true)
        assert(geared:getMainLvl() == plain:getMainLvl(), 'pet levels differ')
        assert(geared:getMod(xi.mod.TP_BONUS) - plain:getMod(xi.mod.TP_BONUS) == 700, 'TP bonus gained ' .. (geared:getMod(xi.mod.TP_BONUS) - plain:getMod(xi.mod.TP_BONUS)))
        assert(geared:getMod(xi.mod.EVA) - plain:getMod(xi.mod.EVA) >= 100, 'EVA gained ' .. (geared:getMod(xi.mod.EVA) - plain:getMod(xi.mod.EVA)))
        assert(geared:getMod(xi.mod.ATT) - plain:getMod(xi.mod.ATT) >= 80, 'ATT gained ' .. (geared:getMod(xi.mod.ATT) - plain:getMod(xi.mod.ATT)))
    end)
end)
