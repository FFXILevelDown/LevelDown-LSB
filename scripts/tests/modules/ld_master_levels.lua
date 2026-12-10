-- LD Master Levels (modules/LevelDown Custom Modules/content/LD Master Levels)
local ffi = require('ffi')
pcall(ffi.cdef, [[
    typedef struct {
        uint16_t id : 9;
        uint16_t size : 7;
        uint16_t sync;
        uint16_t Index;
        uint16_t padding00;
    } GP_CLI_COMMAND_JOB_POINTS_SPEND_LDTEST;
]])

describe('LD Master Levels', function()
    local ml = xi.ld.masterLevels
    local realUnlocked

    -- Spending 2,100 job points in a test means hundreds of menu packets, so most tests stand in for the unlock
    local function spawn(job, unlocked)
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.SIH_GATES, job = job or xi.job.WAR, level = 99 })
        player:setCharVar('Ratio', 3) -- LD 75 Cap warps characters without one to the setup deck
        player:setCharVar('LevelCap', 99)
        if unlocked then
            player:addKeyItem(xi.keyItem.MASTER_BREAKER)
            ml.unlocked = function(entity)
                return entity:isPC() and entity:getCharVar('LevelCap') == 99 and entity:getMainLvl() >= 99
            end
        end

        return player
    end

    local function setLevel(player, level, ep)
        player:setCharVar('[ML]Lv' .. player:getMainJob(), level)
        player:setCharVar('[ML]EP' .. player:getMainJob(), ep or 0)
        ml.update(player)
    end

    setup(function()
        realUnlocked = ml.unlocked
    end)

    -- lets the master_level effect tick (it rebuilds itself on its tick) and the timer it schedules run
    local function settle()
        for _ = 1, 3 do
            xi.test.world:tick(xi.tick.EFFECT)
            xi.test.world:skipTime(1)
        end
    end

    -- masters <job> the way a player does (2,100 job points, every category to 20, in a Mog House), then zones out
    local function masterJob(player, job)
        player:gotoMogHouse(xi.zone.SOUTHERN_SAN_DORIA)
        if player:isInEvent() then
            player.events:finish()
        end

        for category = 0, 9 do
            player:addJobPoints(job, 210) -- unspent job points cap at 500
            for _ = 1, 20 do
                local p = ffi.new('GP_CLI_COMMAND_JOB_POINTS_SPEND_LDTEST')
                p.Index = job * 0x20 + category
                player.packets:send(0x0BF, p, ffi.sizeof(p))
            end
        end

        player:gotoZone(xi.zone.SOUTHERN_SAN_DORIA)
    end

    after_each(function()
        ml.unlocked = realUnlocked
    end)

    it('stays locked without Master breaker and a mastered job', function()
        local player = spawn(xi.job.WAR, false)
        setLevel(player, 10)
        assert(not ml.unlocked(player), 'unlocked with no key item or job points')
        assert(ml.levelFor(player) == 0, 'Master Level counted while locked')
        assert(not player:hasStatusEffect(xi.effect.MASTER_LEVEL), 'effect on while locked')

        player:addKeyItem(xi.keyItem.MASTER_BREAKER)
        assert(not ml.unlocked(player), 'unlocked with the key item but no job points spent')
    end)

    it('gives the main job its Master Level stats', function()
        local player = spawn(xi.job.WAR, true)
        local before =
        {
            str   = player:getMod(xi.mod.STR),
            hp    = player:getMod(xi.mod.HP),
            mp    = player:getMod(xi.mod.MP),
            sword = player:getMod(xi.mod.SWORD),
            sing  = player:getMod(xi.mod.SINGING),
        }

        setLevel(player, 10)
        assert(player:hasStatusEffect(xi.effect.MASTER_LEVEL), 'no master_level effect')
        assert(player:getMod(xi.mod.STR) - before.str == 10, 'STR gained ' .. (player:getMod(xi.mod.STR) - before.str))
        assert(player:getMod(xi.mod.HP) - before.hp == 70, 'HP gained ' .. (player:getMod(xi.mod.HP) - before.hp))
        assert(player:getMod(xi.mod.MP) - before.mp == 20, 'MP gained ' .. (player:getMod(xi.mod.MP) - before.mp))
        assert(player:getMod(xi.mod.SWORD) - before.sword == 10, 'sword skill gained ' .. (player:getMod(xi.mod.SWORD) - before.sword))
        assert(player:getMod(xi.mod.SINGING) == before.sing, 'WAR got singing skill')
        assert(player:getCharVar('[ML]ShowLv') == 10 and player:getCharVar('[ML]ShowNext') == ml.expTable[11], 'display vars not set')

        -- a new level rebuilds the effect instead of stacking
        setLevel(player, 12)
        assert(player:getMod(xi.mod.STR) - before.str == 12, 'STR after ML 12: ' .. (player:getMod(xi.mod.STR) - before.str))
    end)

    it('holds Master Level at the Paragon gate until a job finishes every trial (cap 99)', function()
        local player = spawn(xi.job.WAR, true)
        local P      = xi.paragon
        for tier = 1, P.data.settings.maxTier do
            P.setChoice(player, xi.job.THF, tier, 0)
        end

        setLevel(player, 50, 0)
        ml.addEP(player, ml.needed(50) * 3)
        assert(ml.getLevel(player) == 50, 'went past the gate: ML ' .. ml.getLevel(player))
        assert(ml.getEP(player) == ml.needed(50), 'banked EP ' .. ml.getEP(player))

        -- every trial on another job (THF) opens it for WAR; the banked bar levels up on the next gain
        for tier = 1, P.data.settings.maxTier do
            P.setChoice(player, xi.job.THF, tier, 1)
        end

        ml.addEP(player, 1)
        assert(ml.getLevel(player) == 51 and ml.getEP(player) == 1, string.format('after the gate ML %d EP %d', ml.getLevel(player), ml.getEP(player)))

        -- nine trials are not enough
        P.setChoice(player, xi.job.THF, P.data.settings.maxTier, 0)
        setLevel(player, 50, 0)
        ml.addEP(player, ml.needed(50) + 5)
        assert(ml.getLevel(player) == 50, 'nine trials opened the gate')
    end)

    it('levels up and down through the EP table', function()
        local player = spawn(xi.job.WAR, true)
        setLevel(player, 0, 0)

        ml.addEP(player, 2500)
        assert(ml.getLevel(player) == 1 and ml.getEP(player) == 0, string.format('ML %d EP %d after 2,500', ml.getLevel(player), ml.getEP(player)))

        ml.addEP(player, 5550 + 8721 + 10)
        assert(ml.getLevel(player) == 3 and ml.getEP(player) == 10, string.format('ML %d EP %d', ml.getLevel(player), ml.getEP(player)))

        -- KO: 2% of the next level (11,919 -> 238); falls back to ML 2
        ml.onDeath(player, true)
        assert(ml.getLevel(player) == 2 and ml.getEP(player) == 8721 + 10 - 238, string.format('after KO ML %d EP %d', ml.getLevel(player), ml.getEP(player)))

        -- Raise III gives 90% back (215), not quite enough for ML 3
        ml.onRaise(player, 3)
        assert(ml.getLevel(player) == 2 and ml.getEP(player) == 8721 + 10 - 238 + 215,
            string.format('after raise ML %d EP %d', ml.getLevel(player), ml.getEP(player)))
        assert(player:getCharVar('[ML]Lost') == 0, 'lost EP not cleared')

        -- no loss when the core says the KO costs no EXP (battlefields etc.)
        local level, ep = ml.getLevel(player), ml.getEP(player)
        ml.onDeath(player, false)
        assert(ml.getLevel(player) == level and ml.getEP(player) == ep, 'lost EP on a KO without EXP loss')
    end)

    it('loses EP on a real KO through the core hook', function()
        local player = spawn(xi.job.WAR, true)
        setLevel(player, 5, 1000)

        player:setHP(0)
        xi.test.world:skipTime(2)
        assert(not player:isAlive(), 'player did not die')
        assert(ml.getEP(player) == 1000 - math.floor(ml.expTable[6] * 0.02), 'EP after KO: ' .. ml.getEP(player))
        assert(player:getCharVar('[ML]Lost') == math.floor(ml.expTable[6] * 0.02), 'lost EP not recorded')
    end)

    it('works out EP from level difference and mob category', function()
        local player = spawn(xi.job.WAR, true)
        setLevel(player, 0)
        local mob = player.entities:moveTo('Burrowing_Chapuli')

        mob:setMobLevel(129) -- 10 above effective level 119: 20 + 4 x 10
        assert(ml.baseEP(player, mob) == 60, 'Lv129 base ' .. ml.baseEP(player, mob))

        mob:setMobLevel(114) -- 5 below: 20 + 2 x -5
        assert(ml.baseEP(player, mob) == 10, 'Lv114 base ' .. ml.baseEP(player, mob))

        mob:setMobLevel(105) -- too weak
        assert(ml.baseEP(player, mob) == 0, 'Lv105 base ' .. ml.baseEP(player, mob))

        setLevel(player, 30) -- effective level 125
        mob:setMobLevel(129)
        assert(ml.baseEP(player, mob) == 36, 'ML30 vs Lv129 base ' .. ml.baseEP(player, mob))
    end)

    it('caps Master Level at the Level Sync designee', function()
        local player = spawn(xi.job.WAR, true)
        setLevel(player, 30)
        assert(ml.levelFor(player) == 30, 'ML before sync ' .. ml.levelFor(player))

        -- what core patch 69 leaves on a synced member: designee level 99, designee ML 3
        player:addStatusEffect(xi.effect.LEVEL_SYNC, { power = 99, subPower = 3, duration = 0, origin = player })
        assert(ml.levelFor(player) == 3, 'ML while synced to an ML 3 designee: ' .. ml.levelFor(player))
        assert(ml.effectiveLevel(player) == 119, 'effective level while synced ' .. ml.effectiveLevel(player))
        player:delStatusEffect(xi.effect.LEVEL_SYNC)
    end)

    it('real Level Sync carries the designee Master Level to the party', function()
        local leader   = spawn(xi.job.WAR, true)
        local designee = spawn(xi.job.WAR, true)
        setLevel(leader, 40)
        setLevel(designee, 2)
        leader.actions:inviteToParty(designee)
        designee.actions:acceptPartyInvite()
        xi.test.world:skipTime(1)

        leader.packets:clear()
        leader.actions:setLevelSync(designee)
        xi.test.world:skipTime(2)
        local got814 = false
        for _, packet in ipairs(leader.packets:getIncoming()) do
            if packet.type == 0x029 and packet.data[0x18] + packet.data[0x19] * 0x100 == 814 then
                got814 = packet.data[0x0C] == 2 -- "...your master level has been restricted to 2."
            end
        end

        assert(got814, 'no 814 sync message with the designee ML')
        local sync = leader:getStatusEffect(xi.effect.LEVEL_SYNC)
        assert(sync, 'leader not synced')
        assert(sync:getSubPower() == 2, 'sync sub power ' .. sync:getSubPower())
        assert(ml.levelFor(leader) == 2, 'leader ML while synced ' .. ml.levelFor(leader))
    end)

    it('works out the level gap from the highest effective level in the party', function()
        local low  = spawn(xi.job.WAR, true)
        local high = spawn(xi.job.WAR, true)
        setLevel(low, 0)
        setLevel(high, 30) -- effective level 125
        high.actions:inviteToParty(low)
        low.actions:acceptPartyInvite()
        xi.test.world:skipTime(1)
        assert(#(low:getAlliance() or {}) == 2, 'party not formed')

        local mob = low.entities:moveTo('Burrowing_Chapuli')
        mob:setMobLevel(129)
        -- the ML 0 member is paid against ML 30's effective level 125: 20 + 4 x 4, no split for party size
        assert(ml.baseEP(low, mob) == 36, 'ML 0 member in an ML 30 party: ' .. ml.baseEP(low, mob))
        assert(ml.baseEP(high, mob) == 36, 'ML 30 member: ' .. ml.baseEP(high, mob))
    end)

    -- retail 0x02D battle messages: 809 "gains <n> exemplar points", 810 "Master chain #<c>! ... gains <n> ..."
    local function epMessages(player)
        local found = {}
        for _, packet in ipairs(player.packets:getIncoming()) do
            if packet.type == 0x02D then
                local d = packet.data
                local msg = d[0x18] + d[0x19] * 0x100
                if msg == 809 or msg == 810 then
                    table.insert(found, { msg = msg, ep = d[0x10] + d[0x11] * 0x100 + d[0x12] * 0x10000, chain = d[0x14] + d[0x15] * 0x100 })
                end
            end
        end

        return found
    end

    it('pays EP for real kills with the retail messages and chains', function()
        local player = spawn(xi.job.WAR, true)
        player:addMod(xi.mod.HP, 1000000) -- a KO would take 2% EP
        player:setHP(player:getMaxHP())
        setLevel(player, 0, 0)
        local mob = player.entities:moveTo('Burrowing_Chapuli')
        mob:respawn()
        mob:setMobLevel(125)

        player.packets:clear()
        player:claimAndKillMob(mob)
        xi.test.world:skipTime(2)
        assert(ml.getEP(player) == 44, 'EP after a Lv125 kill: ' .. ml.getEP(player)) -- 20 + 4 x 6
        local first = epMessages(player)
        assert(#first == 1 and first[1].msg == 809 and first[1].ep == 44, 'first kill message: ' .. (first[1] and (first[1].msg .. ' ' .. first[1].ep) or 'none'))

        -- a second kill inside the window is chain #1: +2%
        mob:respawn()
        mob:setMobLevel(125)
        player.packets:clear()
        player:claimAndKillMob(mob)
        xi.test.world:skipTime(2)
        local second = epMessages(player)
        assert(#second == 1 and second[1].msg == 810 and second[1].chain == 1 and second[1].ep == 44, 'second kill message: ' .. (second[1] and (second[1].msg .. ' chain ' .. second[1].chain .. ' ep ' .. second[1].ep) or 'none'))
        assert(ml.getEP(player) == 88, 'EP after two kills: ' .. ml.getEP(player))
    end)

    it('shortens the chain window as the chain grows', function()
        assert(ml.chainWindows[1][2] == 60 and ml.chainWindows[2][2] == 45 and ml.chainWindows[3][2] == 33, 'chain windows changed')
        local player = spawn(xi.job.WAR, true)
        setLevel(player, 0, 0)
        local mob = player.entities:moveTo('Burrowing_Chapuli')
        mob:setMobLevel(125)

        -- at chain 25, a kill 40 s after the last one breaks the chain
        player:setLocalVar('[ML]Chain', 25)
        player:setLocalVar('[ML]ChainTime', os.time() - 40)
        ml.onKill(player, mob)
        assert(player:getLocalVar('[ML]Chain') == 0, 'chain 25 survived a 40 s gap')

        -- at chain 5, the same gap keeps it
        player:setLocalVar('[ML]Chain', 5)
        player:setLocalVar('[ML]ChainTime', os.time() - 40)
        ml.onKill(player, mob)
        assert(player:getLocalVar('[ML]Chain') == 6, 'chain 5 broke on a 40 s gap')
    end)

    it('player methods set and add Master Levels and EP for any job', function()
        local player = spawn(xi.job.WAR, true)
        setLevel(player, 0, 0)

        player:setMasterLevel(10)
        assert(player:getMasterLevel() == 10 and player:getEffectiveMasterLevel() == 10, 'setMasterLevel on the main job')
        assert(player:hasStatusEffect(xi.effect.MASTER_LEVEL), 'no effect after setMasterLevel')

        -- another job: stored, but the main job's stats don't change
        player:setMasterLevel(25, xi.job.BLM)
        assert(player:getMasterLevel(xi.job.BLM) == 25 and player:getMasterLevel() == 10, 'setMasterLevel on another job')

        player:setExemplarPoints(100)
        assert(player:getExemplarPoints() == 100, 'setExemplarPoints')
        player:addExemplarPoints(ml.expTable[11]) -- one full ML 10 -> 11 bar
        assert(player:getMasterLevel() == 11 and player:getExemplarPoints() == 100, string.format('addExemplarPoints: ML %d EP %d', player:getMasterLevel(), player:getExemplarPoints()))
        player:addExemplarPoints(-200)
        assert(player:getMasterLevel() == 10, 'negative EP did not level down')
    end)

    it('EP gain follows the rate setting', function()
        local player = spawn(xi.job.WAR, true)
        setLevel(player, 0, 0)
        local mob = player.entities:moveTo('Burrowing_Chapuli')
        mob:setMobLevel(125)

        ml.epRate = 2.5
        local gain = ml.onKill(player, mob)
        ml.epRate = 1.0
        assert(gain == 110, 'EP at x2.5: ' .. gain) -- 44 x 2.5
    end)

    it('lists mastered jobs in the job info packet the Status menu reads', function()
        ml.unlocked = realUnlocked
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.SOUTHERN_SAN_DORIA, job = xi.job.THF, level = 99 })
        player:setCharVar('Ratio', 3)
        player:setCharVar('LevelCap', 99)

        -- master THF the way a player does: 2,100 job points, every category to 20, in a Mog House
        player:gotoMogHouse(xi.zone.SOUTHERN_SAN_DORIA)
        if player:isInEvent() then
            player.events:finish()
        end

        for category = 0, 9 do
            player:addJobPoints(xi.job.THF, 210) -- one category to 20 (unspent job points cap at 500)
            for _ = 1, 20 do
                local p = ffi.new('GP_CLI_COMMAND_JOB_POINTS_SPEND_LDTEST')
                p.Index = xi.job.THF * 0x20 + category
                player.packets:send(0x0BF, p, ffi.sizeof(p))
            end
        end

        assert(player:getSpentJobPoints() == 2100, 'job points spent ' .. player:getSpentJobPoints())
        player:addKeyItem(xi.keyItem.MASTER_BREAKER)
        player:setMasterLevel(3) -- also resends the job info packet

        local flags, level
        for _, packet in ipairs(player.packets:getIncoming()) do
            if packet.type == 0x01B and packet.size >= 0x84 then
                local d = packet.data
                flags = d[0x68] + d[0x69] * 0x100 + d[0x6A] * 0x10000 + d[0x6B] * 0x1000000
                level = d[0x6C + xi.job.THF]
            end
        end

        assert(flags, 'no full-size 0x01B job info packet')
        assert(bit.band(flags, bit.lshift(1, xi.job.THF)) ~= 0, 'THF not flagged as mastered: flags ' .. flags)
        assert(level == 3, 'THF master level in the packet: ' .. tostring(level))
    end)

    it('only Corsairs Roll and the rate setting raise EP', function()
        local player = spawn(xi.job.WAR, true)
        setLevel(player, 0, 0)
        local mob = player.entities:moveTo('Burrowing_Chapuli')
        mob:setMobLevel(125)

        -- other EXP boosts (rings, Dedication, food) go through EXP_BONUS / DEDICATION: no effect on EP
        player:addMod(xi.mod.EXP_BONUS, 50)
        player:addStatusEffect(xi.effect.DEDICATION, { power = 50, duration = 60, origin = player })
        assert(ml.onKill(player, mob) == 44, 'EXP boosts changed EP')
        player:delStatusEffect(xi.effect.DEDICATION)
        player:delMod(xi.mod.EXP_BONUS, 50)

        -- Corsair's Roll at 25%: 44 -> 55
        player:setLocalVar('[ML]ChainTime', 0)
        player:addStatusEffect(xi.effect.CORSAIRS_ROLL, { power = 25, duration = 60, origin = player })
        assert(ml.onKill(player, mob) == 55, 'EP with a 25 percent Corsair roll: ' .. ml.getEP(player))
        player:delStatusEffect(xi.effect.CORSAIRS_ROLL)
    end)

    it('bonuses belong to the main job and follow its Master Level down', function()
        -- measure Master Levels alone: the Adventurer Bonus (+20 stats at 99) would switch on mid-test
        local adventurer = xi.ld.adventurerBonus
        local abWas = adventurer and adventurer.enabled
        if adventurer then adventurer.enabled = false end
        local player = spawn(xi.job.WAR, true)
        local base = player:getMod(xi.mod.STR)
        setLevel(player, 10)
        player:setMasterLevel(4, xi.job.BLM)
        assert(player:getMod(xi.mod.STR) - base == 10, 'WAR ML 10 STR ' .. (player:getMod(xi.mod.STR) - base))

        -- BLM main: its own ML 4, not WAR's 10
        player:changeJob(xi.job.BLM)
        player:setLevel(99)
        settle()
        assert(player:getEffectiveMasterLevel() == 4, 'BLM main counts ML ' .. player:getEffectiveMasterLevel())
        assert(player:getMod(xi.mod.STR) - base == 4, 'BLM main STR bonus ' .. (player:getMod(xi.mod.STR) - base))

        -- a job with no Master Level: no bonus at all
        player:changeJob(xi.job.RDM)
        player:setLevel(99)
        settle()
        local placeholder = player:getStatusEffect(xi.effect.MASTER_LEVEL)
        assert(not placeholder or placeholder:getPower() == 0, 'ML effect with power on a job with ML 0')
        assert(player:getMod(xi.mod.STR) == base, 'RDM main kept a bonus: ' .. (player:getMod(xi.mod.STR) - base))

        -- back to WAR: 10 again, then losing a level drops it to 9
        player:changeJob(xi.job.WAR)
        player:setLevel(99)
        settle()
        assert(player:getMod(xi.mod.STR) - base == 10, 'WAR again STR ' .. (player:getMod(xi.mod.STR) - base))
        player:addExemplarPoints(-1)
        assert(player:getMasterLevel() == 9, 'ML after losing EP ' .. player:getMasterLevel())
        assert(player:getMod(xi.mod.STR) - base == 9, 'STR after dropping to ML 9: ' .. (player:getMod(xi.mod.STR) - base))
        assert(player:getStatusEffect(xi.effect.MASTER_LEVEL):getPower() == 9, 'effect power after the drop')
        if adventurer then adventurer.enabled = abWas end
    end)

    it('Paragon relevel keeps job points and Master Levels for when the job is back at 99', function()
        ml.unlocked = realUnlocked
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.SOUTHERN_SAN_DORIA, job = xi.job.THF, level = 99 })
        player:setCharVar('Ratio', 3)
        player:setCharVar('LevelCap', 99)
        masterJob(player, xi.job.THF)
        player:addKeyItem(xi.keyItem.MASTER_BREAKER)
        player:setMasterLevel(12)
        player:setExemplarPoints(500)
        local base = player:getMod(xi.mod.STR) - 12
        assert(player:getEffectiveMasterLevel() == 12, 'not unlocked for real: ' .. player:getEffectiveMasterLevel())

        -- what a Paragon T1 relevel does (content/LD Paragon paragon_core: player:setLevel(1))
        player:setLevel(1)
        settle() -- the effect's tick notices
        assert(player:getEffectiveMasterLevel() == 0, 'ML counted at level 1')
        local effect = player:getStatusEffect(xi.effect.MASTER_LEVEL)
        assert(not effect or effect:getPower() == 0, 'ML stats while releveling: power ' .. (effect and effect:getPower() or -1))
        assert(ml.getLevel(player) == 12 and ml.getEP(player) == 500, 'stored ML/EP changed by the reset')

        -- back to 99: job points and the Master Level come back as they were
        player:setLevel(99)
        settle()
        assert(player:getSpentJobPoints() == 2100, 'job points spent after the relevel ' .. player:getSpentJobPoints())
        assert(player:getEffectiveMasterLevel() == 12 and player:getExemplarPoints() == 500, 'ML/EP after the relevel')
        assert(player:getStatusEffect(xi.effect.MASTER_LEVEL):getPower() == 12, 'ML stats not back at 99')
        assert(player:getMod(xi.mod.STR) - base == 12, 'STR bonus after the relevel ' .. (player:getMod(xi.mod.STR) - base))
    end)

    it('Paragon relevel keeps job point categories and gifts for when the job is back at 99', function()
        ml.unlocked = realUnlocked
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.SOUTHERN_SAN_DORIA, job = xi.job.THF, level = 99 })
        player:setCharVar('Ratio', 3)
        player:setCharVar('LevelCap', 99)
        masterJob(player, xi.job.THF)
        player:recalculateStats()
        settle()

        local category = xi.job.THF * 0x20 -- first THF job point category
        local giftMods = { 'ATT', 'ACC', 'RATT', 'RACC', 'EVA', 'DEF', 'MATT', 'MACC', 'MEVA', 'CRITHITRATE', 'TRIPLE_ATTACK', 'DOUBLE_ATTACK', 'SNEAK_ATK_DEX', 'TREASURE_HUNTER' }
        local function snapshot()
            local out = {}
            for _, name in ipairs(giftMods) do
                if xi.mod[name] then
                    out[name] = player:getMod(xi.mod[name])
                end
            end

            return out
        end

        local before = snapshot()
        assert(player:getJobPointLevel(category) == 20, 'category level before ' .. player:getJobPointLevel(category))

        -- the gifts really are in these numbers: they go when the gifts do
        player:setLevel(1)
        settle()
        local atOne = snapshot()
        local gifted = {}
        for name, value in pairs(before) do
            if value ~= atOne[name] then
                table.insert(gifted, name)
            end
        end

        assert(#gifted > 0, 'no gift bonus showed up in the checked stats')
        player:setLevel(99)
        settle()
        assert(snapshot().ACC == before.ACC, 'quick relevel check')

        -- Paragon T1 relevel (paragon_core: setLevel(1)): job point bonuses switch off below 99
        player:setLevel(1)
        settle()
        assert(player:getJobPointLevel(category) == 0, 'job point category active at level 1')
        assert(player:getSpentJobPoints() == 0, 'gifts counted at level 1')

        -- back to 99: every category and gift as before, without zoning
        player:setLevel(99)
        settle()
        assert(player:getJobPointLevel(category) == 20, 'category level after ' .. player:getJobPointLevel(category))
        assert(player:getSpentJobPoints() == 2100, 'job points spent after ' .. player:getSpentJobPoints())
        local after = snapshot()
        for name, value in pairs(before) do
            assert(after[name] == value, string.format('%s gift bonus %d before the relevel, %d after', name, value, after[name]))
        end
    end)

    it('Nomad Moogle gives Master breaker through the retail event', function()
        local realCan = ml.canGetMasterBreaker
        ml.canGetMasterBreaker = function(entity)
            return not entity:hasKeyItem(xi.keyItem.MASTER_BREAKER)
        end

        local player = xi.test.world:spawnPlayer({ zone = xi.zone.RULUDE_GARDENS, job = xi.job.WAR, level = 99 })
        player:setCharVar('Ratio', 3)
        player:setCharVar('LevelCap', 99)
        player.entities:gotoAndTrigger('Nomad_Moogle', { eventId = 10294, finishOption = 29 })
        ml.canGetMasterBreaker = realCan
        assert(player:hasKeyItem(xi.keyItem.MASTER_BREAKER), 'no Master breaker after accepting')
    end)

    it('Nomad Moogle keeps its own event for characters that can not get Master breaker', function()
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.RULUDE_GARDENS, job = xi.job.WAR, level = 99 })
        player:setCharVar('Ratio', 3)
        player:setCharVar('LevelCap', 99)
        player.entities:gotoAndTrigger('Nomad_Moogle', { eventId = 10045, finishOption = 0 })
        assert(not player:hasKeyItem(xi.keyItem.MASTER_BREAKER), 'got Master breaker without a mastered job')
    end)
end)
