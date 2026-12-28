-----------------------------------
-- LD Paragon (modules/LevelDown Custom Modules/content/LD Paragon): phase 1 checks
-- effects, bonus engine (main job only), trial lifecycle, retail rates (cpp/patches 53 + 54, paragon_rates.lua)
-- Run: xi_test.exe --keep-going --file ld_paragon
-----------------------------------

describe('LD Paragon', function()
    ---@type CClientEntityPair
    local player

    local P

    before_each(function()
        P      = xi.paragon
        player = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.WAR, level = 99 })
        player:setCharVar('LevelCap', 99)
    end)

    it('declares the three effects', function()
        assert(xi.effect.PARAGON == 650, 'paragon should be effect 650')
        assert(xi.effect.PARAGON_TRIAL == 651, 'paragon_trial should be effect 651')
        assert(xi.effect.PARAGON_WEIGHT == 652, 'paragon_weight should be effect 652')
        assert(P ~= nil, 'xi.paragon should be loaded')
    end)

    it('applies tier bonuses and Vitality to the main job', function()
        local str = player:getStat(xi.mod.STR)
        local hp  = player:getMaxHP()

        local dex = player:getStat(xi.mod.DEX)
        P.setChoice(player, xi.job.WAR, 1, 12) -- T1: STR +10 / DEX +10
        P.refreshBonus(player)
        player:recalculateStats()

        assert(player:hasStatusEffect(xi.effect.PARAGON), 'the bonus effect should be on')
        assert(player:getStat(xi.mod.STR) == str + 10, string.format('STR should be +10 (%d -> %d)', str, player:getStat(xi.mod.STR)))
        assert(player:getStat(xi.mod.DEX) == dex + 10, string.format('DEX should be +10 (%d -> %d)', dex, player:getStat(xi.mod.DEX)))
        assert(player:getMaxHP() >= hp + 500, string.format('T1 HP +300 and tank Vitality +200 (%d -> %d)', hp, player:getMaxHP()))
    end)

    it('offers 21 two-stat pairs at T1 and adds +5 all stats for every later trial', function()
        assert(#P.data.shared[1] == 21, 'T1 lists every pair of the 7 stats')

        local str, agi = player:getStat(xi.mod.STR), player:getStat(xi.mod.AGI)
        P.setChoice(player, xi.job.WAR, 1, 12) -- STR +10 / DEX +10
        P.setChoice(player, xi.job.WAR, 2, 1)  -- T2 done: +5 all stats
        P.setChoice(player, xi.job.WAR, 3, 1)  -- T3 done: +5 more
        P.refreshBonus(player)
        player:recalculateStats()

        assert(player:getStat(xi.mod.STR) == str + 20, string.format('STR = +10 (T1) +10 (T2, T3) (%d -> %d)', str, player:getStat(xi.mod.STR)))
        assert(player:getStat(xi.mod.AGI) == agi + 10, string.format('AGI = +10 from T2 and T3 (%d -> %d)', agi, player:getStat(xi.mod.AGI)))
    end)

    it('gives no bonus to another main job', function()
        P.setChoice(player, xi.job.WAR, 1, 12)
        P.setChoice(player, xi.job.WAR, 2, 1)

        assert(#P.collectMods(player, xi.job.WAR) > 0, 'WAR should have mods')
        assert(#P.collectMods(player, xi.job.WHM) == 0, 'WHM has no Paragon progress, so no mods')

        player:changeJob(xi.job.WHM)
        P.refreshBonus(player)

        assert(not player:hasStatusEffect(xi.effect.PARAGON), 'a main job with no tiers should not get the bonus effect')
    end)

    it('runs a trial from start state to completion', function()
        player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 1)
        P.ensureTrial(player)

        assert(player:hasStatusEffect(xi.effect.PARAGON_TRIAL), 'an active trial should carry the trial effect')
        assert(P.standing(player) == 1, 'standing should count the active trial')

        assert(P.completeTrial(player, 2), 'completing should succeed')
        assert(P.getChoice(player, xi.job.WAR, 1) == 2, 'the T1 choice should be stored')
        assert(not player:hasStatusEffect(xi.effect.PARAGON_TRIAL), 'the trial effect should be gone')
        assert(player:hasStatusEffect(xi.effect.PARAGON), 'the bonus effect should now be on')
    end)

    it('puts Paragon Weight on for weighted trials', function()
        player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 5)
        P.ensureTrial(player)

        assert(player:hasStatusEffect(xi.effect.PARAGON_WEIGHT), 'T5 should add Paragon Weight')

        P.failTrial(player, true)

        assert(not player:hasStatusEffect(xi.effect.PARAGON_WEIGHT), 'failing should remove Paragon Weight')
        assert(player:getCharVar('[Paragon]Cooldown') > os.time(), 'failing should start the cooldown')
    end)

    it('refuses script EXP during a trial', function()
        local low = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.WAR, level = 10 })

        low:addStatusEffect(xi.effect.PARAGON_TRIAL, { power = 1, duration = 0, origin = low })
        low:addExp(100000)
        assert(low:getMainLvl() == 10, 'script EXP should be refused during a trial')

        low:delStatusEffect(xi.effect.PARAGON_TRIAL)
        low:addExp(100000)
        assert(low:getMainLvl() > 10, 'script EXP should work outside a trial')
    end)

    it('refuses script CP during a trial', function()
        local jp = player:getJobPoints(xi.job.WAR)

        player:addStatusEffect(xi.effect.PARAGON_TRIAL, { power = 1, duration = 0, origin = player })
        player:addCapacityPoints(30000)
        assert(player:getJobPoints(xi.job.WAR) == jp, 'script CP should be refused during a trial')

        player:delStatusEffect(xi.effect.PARAGON_TRIAL)
        player:addCapacityPoints(30000)
        assert(player:getJobPoints(xi.job.WAR) > jp, 'script CP should work outside a trial')
    end)

    it('drops EXP bonuses from the kill EXP calculation during a trial', function()
        local low = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.WAR, level = 10 })
        local mob = low.entities:get('Land_Crab')
        low:addMod(xi.mod.EXP_BONUS, 100)

        local input =
        {
            baseExp = 100, mobDifficulty = 0, memberLevel = 10, highestMemberLevel = 10, partySize = 1,
            memberTNL = 1, highestMemberTNL = 1, regionId = 0, chainNumber = 0, chainActive = false,
        }

        local normal = xi.experiencePoints.calculate(low, mob, input).exp

        low:addStatusEffect(xi.effect.PARAGON_TRIAL, { power = 1, duration = 0, origin = low })
        local trial = xi.experiencePoints.calculate(low, mob, input).exp

        assert(trial == 100, string.format('trial EXP should be the plain 100 (got %d)', trial))
        assert(normal > trial, string.format('outside a trial the +100%% bonus applies (%d vs %d)', normal, trial))
    end)

    it('applies the party rule by Paragon standing on any job', function()
        local friend = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.WHM, level = 99 })
        player.actions:inviteToParty(friend)
        friend.actions:acceptPartyInvite()

        player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 2)

        assert(not P.partyQualifies(player), 'a friend with no Paragon standing should not qualify for T2')

        P.setChoice(friend, xi.job.BLM, 1, 12)
        P.setChoice(friend, xi.job.BLM, 2, 1) -- T2 done on another job
        assert(P.partyQualifies(player), 'T2 completed on any job should qualify for a T2 trial')

        player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 3)
        assert(not P.partyQualifies(player), 'T2 standing should not qualify for a T3 trial')
    end)

    it('blocks trusts in no-trust trials', function()
        local spell = GetSpell(xi.magic.spell.SHANTOTTO)
        local base  = xi.trust.canCast(player, spell)
        assert(base == 0, string.format('precondition: a Trust can be called outside a trial (got %s)', tostring(base)))

        player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 4) -- T4: no trusts
        assert(xi.trust.canCast(player, spell) == -1, 'T4 should refuse Trusts')
    end)

    it('counts deaths and charges Resolve progress', function()
        player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 8)
        P.setProgress(player, 100)

        xi.player.onPlayerDeath(player)

        assert(player:getCharVar('[Paragon]Deaths') == 1, 'the death should be counted')
        assert(P.getProgress(player) == 75, string.format('T8 should cost 25 Marks of progress (got %d)', P.getProgress(player)))
        assert(P.inTrial(player), 'a death outside a battlefield should not fail the trial')
    end)

    describe('Marks', function()
        local realIsMaster

        before_each(function()
            realIsMaster = P.isMaster
            P.isMaster   = function() return true end -- test characters have no spent job points
        end)

        after_each(function()
            P.isMaster = realIsMaster
        end)

        it('fills a Mark trial goal and sends the overflow to the balance', function()
            player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 3) -- T3: 200 Marks
            P.setProgress(player, 190)

            P.contentCleared(player, 'odyssey') -- 25

            assert(P.getProgress(player) == 200, 'progress should stop at the goal')
            assert(P.getMarks(player) == 15, string.format('15 Marks should overflow to the balance (got %d)', P.getMarks(player)))
            assert(P.trialReady(player), 'T3 should be ready at 200 Marks')
        end)

        it('needs distinct sources for T5', function()
            player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 5) -- T5: 300 Marks, 3 sources
            for _ = 1, 12 do
                P.contentCleared(player, 'odyssey')
            end

            assert(P.getProgress(player) == 300, 'progress should reach 300')
            assert(not P.trialReady(player), 'one source should not finish T5')

            P.contentCleared(player, 'legion')
            P.contentCleared(player, 'di')
            assert(P.trialReady(player), 'three sources should finish T5')
        end)

        it('pays the balance only to Paragon players', function()
            P.contentCleared(player, 'divergence')
            assert(P.getMarks(player) == 0, 'no standing: no Marks')

            P.setChoice(player, xi.job.WAR, 1, 12)
            P.contentCleared(player, 'divergence')
            assert(P.getMarks(player) == 25, 'standing T1: Marks go to the balance')
        end)

        it('re-picks a bonus for Marks and keeps T8 consistent with T4', function()
            for tier = 1, 8 do
                P.setChoice(player, xi.job.WAR, tier, 1)
            end

            P.setChoice(player, xi.job.WAR, 8, 2) -- T4 perk 1, T8 perk 2
            P.addMarks(player, 400)

            assert(P.repick(player, xi.job.WAR, 1, 3), 'T1 re-pick should work')
            assert(P.getChoice(player, xi.job.WAR, 1) == 3 and P.getMarks(player) == 300, 'T1 re-pick costs 100')

            assert(P.repick(player, xi.job.WAR, 4, 2), 'T4 re-pick should work')
            assert(P.getChoice(player, xi.job.WAR, 8) == 12, 'T8 held perk 2, so it becomes the perk 2 upgrade')
            assert(not P.repick(player, xi.job.WAR, 5, 2), 'a T5 re-pick costs 250 and only 200 are left')
        end)
    end)

    describe('Echoes', function()
        it('has 5 Echoes with rising levels for every job', function()
            for jobId, job in pairs(P.data.jobs) do
                local list = P.echoes[job]
                assert(list and #list == 5, job .. ' should have 5 Echoes')
                for i, echo in ipairs(list) do
                    assert(echo.zone and echo.zone > 0, string.format('%s Echo %d needs a zone', job, i))
                    assert(#echo.points == 3 and echo.shrine and echo.spawn and echo.lore, string.format('%s Echo %d needs its spots', job, i))
                    assert(#echo.shards > 0, string.format('%s Echo %d needs shard mobs', job, i))
                    assert(i == 1 or echo.level > list[i - 1].level, string.format('%s Echo levels should rise', job))
                end
            end
        end)

        it('reports the current Echo during T2', function()
            player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 2)
            P.resetEchoSteps(player)

            local status = P.echoStatus(player)
            assert(status and status:find('Echo 1 of 5'), 'T2 should report Echo 1: ' .. tostring(status))

            P.setProgress(player, 2)
            assert(P.echoStatus(player):find('Echo 3 of 5'), 'two Echoes down: the third is current')
        end)

        it('spawns an Echo NM from its mob group', function()
            local mob = player:getZone():insertDynamicEntity({
                objtype = xi.objType.MOB, name = 'Test Echo', x = player:getXPos(), y = player:getYPos(), z = player:getZPos(),
                rotation = 0, groupId = 26500 + xi.job.WAR, groupZoneId = 0, minLevel = 105, maxLevel = 105,
                releaseIdOnDisappear = true,
            })
            mob:setSpawn(player:getXPos(), player:getYPos(), player:getZPos(), 0)
            mob:spawn()

            assert(mob:isAlive(), 'the Echo should spawn (sql/paragon_echoes.sql applied?)')
            assert(mob:getMainJob() == xi.job.WAR, 'the WAR Echo should be a warrior')
            assert(mob:getMainLvl() == 105, 'the Echo should be level 105')
        end)

        it('tunes a foe to its data.foes targets and scales HP for a party', function()
            local t = P.data.foes.echo[5]
            for _, size in ipairs({ 1, 3 }) do
                local mob = player:getZone():insertDynamicEntity({
                    objtype = xi.objType.MOB, name = 'Tuned Echo ' .. size, x = player:getXPos(), y = player:getYPos(), z = player:getZPos(),
                    rotation = 0, groupId = 26500 + xi.job.WAR, groupZoneId = 0, minLevel = t.level, maxLevel = t.level,
                    releaseIdOnDisappear = true,
                    onMobSpawn = function(mobArg) P.applyFoeStats(mobArg, t, size) end,
                })
                mob:setSpawn(player:getXPos(), player:getYPos(), player:getZPos(), 0)
                mob:spawn()

                local hp = math.floor(t.hp * (1 + P.data.foes.partyHP * (size - 1)))
                assert(math.abs(mob:getMaxHP() - hp) <= hp / 100 and mob:getHP() == mob:getMaxHP(), string.format('party of %d: ~%d HP (got %d)', size, hp, mob:getMaxHP()))
                assert(mob:getStat(xi.mod.ATT) == t.att and mob:getStat(xi.mod.DEF) == t.def,
                    string.format('attack %d / defense %d (got %d / %d)', t.att, t.def, mob:getStat(xi.mod.ATT), mob:getStat(xi.mod.DEF)))
                assert(mob:getACC() == t.acc and mob:getEVA() == t.eva,
                    string.format('accuracy %d / evasion %d (got %d / %d)', t.acc, t.eva, mob:getACC(), mob:getEVA()))
            end
        end)

        it('logs a GM position for a spot in the zone and refuses anything else', function()
            local realLog = P.positionLog
            P.positionLog = 'log/paragon_positions_test.log'
            os.remove(P.positionLog)

            local here = P.spotsNear(player)
            local spot = { label = 'emissar', zone = xi.zone.MOG_GARDEN }
            for _, s in ipairs(P.positionSpots()) do
                if s.zone ~= player:getZoneID() then
                    spot = s
                end
            end

            local line, why = P.recordPosition(player, spot.label)
            assert(line == nil and string.find(why, 'zone', 1, true), 'a spot in another zone is refused')
            assert(P.recordPosition(player, 'WAR9 chronicler') == nil, 'an unknown spot is refused')

            if here[1] then
                local label = string.lower(here[1].label)
                local logged = P.recordPosition(player, label)
                assert(logged and string.find(logged, here[1].label, 1, true) == 1, 'any case finds the spot: ' .. tostring(logged))
                local f = io.open(P.positionLog, 'r')
                assert(f and string.find(f:read('*a'), here[1].label, 1, true), 'the line reaches the log')
                f:close()
            end

            os.remove(P.positionLog)
            P.positionLog = realLog
        end)

        it('fades a field foe after 60 seconds with nobody fighting it', function()
            local mob = player:getZone():insertDynamicEntity({
                objtype = xi.objType.MOB, name = 'Idle Echo', x = player:getXPos() + 30, y = player:getYPos(), z = player:getZPos(),
                rotation = 0, groupId = 26500 + xi.job.WAR, groupZoneId = 0, minLevel = 119, maxLevel = 119,
                releaseIdOnDisappear = true,
            })
            mob:setSpawn(player:getXPos() + 30, player:getYPos(), player:getZPos(), 0)
            mob:spawn()
            mob:setMobMod(xi.mobMod.NO_AGGRO, 1)
            P.fieldFoeTimeout(mob, 60, 30 * 60)

            for _ = 1, 10 do -- 50 s idle
                xi.test.world:skipTime(5)
                xi.test.world:tickEntity(mob)
            end

            assert(mob:isAlive(), 'still up after 50 s idle')

            for _ = 1, 4 do -- past 60 s
                xi.test.world:skipTime(5)
                xi.test.world:tickEntity(mob)
            end

            assert(not mob:isAlive(), 'faded after 60 s idle')
        end)

        it('keeps the Echo gear in its spawn packet and every update after it (cpp/patches 58 + 59)', function()
            local watcher = player
            xi.test.world:tickEntity(watcher)
            watcher.packets:clear()

            local t   = P.data.foes.echo[2]
            local mob = watcher:getZone():insertDynamicEntity({
                objtype = xi.objType.MOB, name = 'Echo of Meditate', packetName = 'Meditate', look = P.echoLook('SAM'),
                x = watcher:getXPos() + 3, y = watcher:getYPos(), z = watcher:getZPos(), rotation = 0,
                groupId = 26500 + xi.job.SAM, groupZoneId = 0, minLevel = t.level, maxLevel = t.level,
                releaseIdOnDisappear = true,
                onMobSpawn = function(mobArg) P.applyFoeStats(mobArg, t, 1) end,
            })
            mob:setSpawn(watcher:getXPos() + 3, watcher:getYPos(), watcher:getZPos(), 0)
            mob:spawn()
            mob:updateClaim(watcher)

            local seen = 0
            for _ = 1, 5 do
                xi.test.world:tickEntity(watcher)
                xi.test.world:skipTime(1)
                for _, pk in ipairs(watcher.packets:getIncoming()) do
                    local d = pk.data
                    if pk.type == 0x0E and d[4] + d[5] * 256 + d[6] * 65536 + d[7] * 16777216 == mob:getID() then
                        seen = seen + 1
                        -- 0x34 = head model (86, Myochin), 0x3E = main model (552, Amanomurakumo)
                        assert(d[0x34] + d[0x35] * 256 == 86 and d[0x3E] + d[0x3F] * 256 == 552,
                            string.format('packet %d (flags %02X) lost the gear: head %d main %d', seen, d[0x0A], d[0x34] + d[0x35] * 256, d[0x3E] + d[0x3F] * 256))
                        assert(seen == 1 or math.floor(d[0x0A] / 8) % 2 == 0, 'updates after the spawn must not set the name flag over the look')
                    end
                end

                watcher.packets:clear()
            end

            assert(seen >= 2, 'expected the spawn packet and at least one update')
        end)

        it('builds Echo looks in the look_t byte order', function()
            -- same layout as the retail pools (e.g. 1st_Gold_Musketeer 0x01000D02DE10...)
            assert(P.lookString(2, 8, { 64, 64, 64, 64, 64, 548 }) == '0100020840104020403040404050246200700080',
                'WAR look: ' .. P.lookString(2, 8, { 64, 64, 64, 64, 64, 548 }))
            for _, job in pairs(P.data.jobs) do
                assert(P.data.echoKit[job], job .. ' needs an Echo kit')
                assert(#P.echoLook(job) == 40, job .. ' look should be 40 hex characters')
            end
        end)

        it('gives a spawned Echo its job kit', function()
            local mob = player:getZone():insertDynamicEntity({
                objtype = xi.objType.MOB, name = 'Test Echo', look = P.echoLook('BLM'),
                x = player:getXPos(), y = player:getYPos(), z = player:getZPos(),
                rotation = 0, groupId = 26500 + xi.job.BLM, groupZoneId = 0, minLevel = 105, maxLevel = 105,
                releaseIdOnDisappear = true,
                onMobSpawn = function(mobArg) P.applyEchoKit(mobArg, 'BLM') end,
            })
            mob:setSpawn(player:getXPos(), player:getYPos(), player:getZPos(), 0)
            mob:spawn()

            assert(mob:isAlive(), 'the BLM Echo should spawn')
            assert(mob:getMobMod(xi.mobMod.SKILL_LIST) == P.data.echoKit.BLM.skills, 'the BLM Echo should use the staff skill list')
        end)

        it('walks a GM through the spots with !paragon goto / next and keeps seeall on', function()
            local gm  = xi.test.world:spawnPlayer({ zone = xi.zone.SOUTH_GUSTABERG, job = xi.job.WAR, level = 99 })
            local cmd = xi.commands.paragon
            local war = P.echoes.WAR[1]

            cmd.onTrigger(gm, 'goto', 'WAR1', 'trace1')
            assert(math.abs(gm:getXPos() - war.points[1].x) < 0.01 and math.abs(gm:getZPos() - war.points[1].z) < 0.01,
                string.format('goto lands on WAR1 trace1 (at %.2f %.2f)', gm:getXPos(), gm:getZPos()))
            assert(gm:getCharVar('[Paragon]SeeAll') == 1 and gm:getLocalVar('LD_VisAll') == 1, 'goto turns seeall on and saves it')

            cmd.onTrigger(gm, 'next')
            assert(math.abs(gm:getXPos() - war.points[2].x) < 0.01, 'next goes to WAR1 trace2')
            cmd.onTrigger(gm, 'prev')
            assert(math.abs(gm:getXPos() - war.points[1].x) < 0.01, 'prev goes back to WAR1 trace1')

            local trace1 = gm:getCharVar('[Paragon]SpotIdx')
            cmd.onTrigger(gm, 'goto', 'war')
            assert(gm:getCharVar('[Paragon]SpotIdx') == trace1 - 1, 'goto WAR is WAR1 chronicler, the spot before trace1')
            assert(math.abs(gm:getXPos() - war.lore.x) < 0.01, 'goto WAR stands on the Chronicler')

            cmd.onTrigger(gm, 'goto', 'nowhere9')
            assert(gm:getCharVar('[Paragon]SpotIdx') == trace1 - 1, 'an unknown spot does not move the GM')
            cmd.onTrigger(gm, 'seeall')
            assert(gm:getCharVar('[Paragon]SeeAll') == 0 and gm:getLocalVar('LD_VisAll') == 0, 'seeall turns it back off')
        end)

        it('shows an Echo hunt only to the player on that Echo', function()
            local war = xi.job.WAR
            xi.test.world:spawnPlayer({ zone = xi.zone.SOUTH_GUSTABERG, job = xi.job.WAR, level = 99 }) -- loads WAR Echo 1's zone
            assert(P.echoShrines.WAR1:getLocalVar('LD_VisKey') == P.shrineVisKey(war, 1), 'the shrine carries its key')

            P.updateVisibility(player)
            assert(player:getLocalVar('LD_VisKey1') == 0, 'no trial: no Paragon NPCs')

            player:setCharVar('[Paragon]Active', war * 100 + 2) -- T2: Echo 1
            P.ensureTrial(player)
            assert(player:getLocalVar('LD_VisKey1') == P.echoVisKey(war, 1), 'T2 Echo 1: its Chronicler, traces and lure')
            assert(player:getLocalVar('LD_VisKey2') == P.shrineVisKey(war, 1), 'T2 Echo 1: its shrine')

            P.setProgress(player, 1)
            assert(player:getLocalVar('LD_VisKey1') == P.echoVisKey(war, 2), 'progress moves the keys to Echo 2')

            P.pauseTrial(player)
            assert(player:getLocalVar('LD_VisKey1') == 0, 'paused: hidden again')
            P.resumeTrial(player)

            player:setCharVar('[Paragon]Active', war * 100 + 6) -- T6: Champion 1 (cores 1 and 2)
            P.setProgress(player, 0)
            assert(player:getLocalVar('LD_VisKey1') == P.shrineVisKey(war, 1) and player:getLocalVar('LD_VisKey2') == P.shrineVisKey(war, 2),
                'T6: the shrines of both Champion Echoes')
            assert(player:getLocalVar('LD_VisKey3') == P.championVisKey('tank', 1), 'T6: the Champion ???')

            P.failTrial(player, true)
            assert(player:getLocalVar('LD_VisKey1') == 0 and player:getLocalVar('LD_VisKey3') == 0, 'trial over: hidden')
        end)

        it('places every Chronicler with a facing', function()
            for job, list in pairs(P.echoes) do
                for i, echo in ipairs(list) do
                    assert(echo.lore.rot ~= nil, string.format('%s Echo %d Chronicler has no rotation', job, i))
                end
            end
        end)

        it('gives every Echo and Champion a name that fits over its head', function()
            for _, list in pairs(P.echoes) do
                for _, echo in ipairs(list) do
                    local short = P.shortName(echo.name)
                    assert(#short <= 15 and #short > 0, string.format('%s -> "%s"', echo.name, short))
                end
            end

            assert(P.shortName('Echo of the Ronin') == 'Ronin', 'Echo of the Ronin shows as Ronin')
            assert(P.shortName('Champion of the Vanguard') == 'Vanguard', 'Champion of the Vanguard shows as Vanguard')
            assert(P.shortName('Paragon Shade') == 'Paragon Shade', 'short names stay as they are')
        end)

        it('names the shard mobs in a line that fits the chat log', function()
            local longest, sample = 0, {}
            for job, list in pairs(P.echoes) do
                for i, echo in ipairs(list) do
                    local text = P.echoShardText(echo)
                    longest = math.max(longest, #text)
                    if job == 'SAM' or job == 'WAR' then
                        table.insert(sample, string.format('%s%d: %s', job, i, text))
                    end
                end
            end

            print(table.concat(sample, ' | '))
            assert(longest <= 70, string.format('a shard line is %d characters', longest))
        end)

        -- shards match mob:getName() (the spawn's script name), not the mobs.yaml template name
        local shardCases =
        {
            { job = xi.job.PUP, short = 'PUP', index = 1, mob = 'Sea_Puk' },
            { job = xi.job.PUP, short = 'PUP', index = 4, mob = 'Apex_Archaic_Cog' },
            { job = xi.job.SCH, short = 'SCH', index = 5, mob = 'Wandering_Sapling' },
        }

        for _, case in ipairs(shardCases) do
            it(string.format('gives %s Echo %d shards for %s', case.short, case.index, case.mob), function()
                local echo   = P.echoes[case.short][case.index]
                local hunter = xi.test.world:spawnPlayer({ zone = echo.zone, job = case.job, level = 99 })
                hunter:setCharVar('LevelCap', 99)
                hunter:setCharVar('[Paragon]Active', case.job * 100 + 2)
                P.setProgress(hunter, case.index - 1)
                P.resetEchoSteps(hunter)
                hunter:setCharVar('[Paragon]EStep', 2)

                local mob = hunter:getZone():queryEntitiesByName(case.mob)[1]
                assert(mob, case.mob .. ' should spawn in the zone')

                -- 40% a kill: 100 kills without 3 shards cannot happen by luck
                for _ = 1, 100 do
                    xi.mob.onMobDeathEx(mob, hunter, true, false)
                end

                assert(hunter:getCharVar('[Paragon]EShards') == 3, case.mob .. ' should give 3 Echo Shards')
            end)
        end

        it('needs the component with the shards at the shrine', function()
            for _, job in pairs(P.data.jobs) do
                for i, echo in ipairs(P.echoes[job]) do
                    assert(echo.component and echo.component.id > 0, string.format('%s Echo %d needs a component', job, i))
                end
            end

            local war = xi.test.world:spawnPlayer({ zone = xi.zone.SOUTH_GUSTABERG, job = xi.job.WAR, level = 99 })
            war:setCharVar('LevelCap', 99)
            war:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 2)
            P.resetEchoSteps(war)
            war:setCharVar('[Paragon]EStep', 2)
            war:setCharVar('[Paragon]EShards', 3)

            local shrine = P.echoShrines.WAR1
            local comp   = P.echoes.WAR[1].component
            assert(shrine, 'the WAR Echo 1 shrine should be placed in South Gustaberg')
            war:setPos(shrine:getXPos(), shrine:getYPos(), shrine:getZPos())

            war:addItem(comp.id)
            war.actions:tradeNpc(shrine, { comp.id })
            assert(war:getCharVar('[Paragon]EStep') == 3, 'the component and the shards attune the Lure')
            assert(not war:hasItem(comp.id), 'the component is taken')
        end)
    end)

    describe('Dormant and paused trials', function()
        it('sleeps on another main job and wakes on the trial job', function()
            player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 5) -- T5: Paragon Weight
            P.ensureTrial(player)
            assert(P.trialLive(player) and player:hasStatusEffect(xi.effect.PARAGON_WEIGHT), 'T5 is live on WAR')

            player:changeJob(xi.job.MNK)
            P.ensureTrial(player)
            assert(not P.trialLive(player), 'the WAR trial is dormant on MNK')
            assert(not player:hasStatusEffect(xi.effect.PARAGON_TRIAL) and not player:hasStatusEffect(xi.effect.PARAGON_WEIGHT),
                'no trial rules or Weight on another job')

            player:changeJob(xi.job.WAR)
            P.ensureTrial(player)
            assert(P.trialLive(player) and player:hasStatusEffect(xi.effect.PARAGON_WEIGHT), 'back on WAR the trial wakes')
        end)

        it('pauses on the trial job: no rules, no progress, no arena', function()
            player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 3) -- T3: Marks
            P.ensureTrial(player)

            assert(P.pauseTrial(player), 'the trial pauses')
            assert(not P.trialLive(player) and not player:hasStatusEffect(xi.effect.PARAGON_TRIAL), 'a paused trial has no rules')

            player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 3)
            P.contentCleared(player, 'legion')
            assert(P.getProgress(player) == 0, 'no Marks count while paused')

            player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 4)
            local ok = P.fights.enter(player)
            assert(not ok, 'no arena while paused')

            assert(P.resumeTrial(player), 'the trial resumes')
            assert(P.trialLive(player) and player:hasStatusEffect(xi.effect.PARAGON_TRIAL), 'resumed: the rules are back')
            assert(not P.resumeTrial(player), 'resuming twice is refused')
        end)

        it('forces retail movement speed only while the trial is live', function()
            local rs     = xi.ldRetailSpeed
            local ldBase = xi.settings.map.BASE_SPEED
            rs.apply(player)
            assert(player:getBaseSpeed() == ldBase, 'precondition: Level Down base speed')

            player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 1)
            P.ensureTrial(player)
            rs.apply(player)
            assert(player:getBaseSpeed() == rs.RETAIL_BASE, string.format('a live trial runs at retail speed (%d)', player:getBaseSpeed()))

            P.pauseTrial(player)
            rs.apply(player)
            assert(player:getBaseSpeed() == ldBase, 'paused: back to Level Down speed')

            P.resumeTrial(player)
            P.failTrial(player, true)
            rs.apply(player)
            assert(player:getBaseSpeed() == ldBase, 'trial over: back to Level Down speed')
        end)
    end)

    it('caps the sub job level at retail while a trial is live', function()
        player:changesJob(xi.job.NIN)
        player:setsLevel(99)
        player:recalculateStats()
        local normal = player:getSubLvl()
        assert(normal > 49, string.format('precondition: Level Down sub job ratio gives more than 49 (%d)', normal))

        player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 2)
        P.ensureTrial(player)
        player:recalculateStats()
        assert(player:getSubLvl() == 49, string.format('99 main: retail sub job 49 (%d)', player:getSubLvl()))

        player:setLevel(1)
        assert(player:getSubLvl() == 1, string.format('1 main: sub job 1 (%d)', player:getSubLvl()))
        player:setLevel(11)
        assert(player:getSubLvl() == 5, string.format('11 main: sub job 5 (%d)', player:getSubLvl()))
        for main, sub in pairs({ [74] = 37, [76] = 38, [89] = 44, [94] = 47, [98] = 49 }) do
            player:setLevel(main) -- no 75-era 37 cap at 75-98 during a trial
            assert(player:getSubLvl() == sub, string.format('%d main: sub job %d (%d)', main, sub, player:getSubLvl()))
        end

        player:setLevel(99)
        P.failTrial(player, true)
        player:recalculateStats()
        assert(player:getSubLvl() == normal, string.format('trial over: sub job back to %d (%d)', normal, player:getSubLvl()))
    end)

    it('puts the sub job level back on its own when a trial is completed', function()
        player:changesJob(xi.job.NIN)
        player:setsLevel(99)
        player:recalculateStats()
        local normal = player:getSubLvl()

        player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 2)
        P.ensureTrial(player)
        xi.test.world:skipTime(1)
        xi.test.world:tickEntity(player)
        assert(player:getSubLvl() == 49, string.format('live trial: sub job 49 (%d)', player:getSubLvl()))

        P.completeTrial(player, 1)
        for _ = 1, 3 do
            xi.test.world:skipTime(1)
            xi.test.world:tickEntity(player)
        end

        assert(not player:hasStatusEffect(xi.effect.PARAGON_TRIAL), 'trial effect gone')
        assert(player:getSubLvl() == normal, string.format('completed: sub job back to %d (%d)', normal, player:getSubLvl()))

        -- the trial marker's own onEffectLose (no Paragon bonus refresh on a fail)
        player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 3)
        P.ensureTrial(player)
        xi.test.world:skipTime(1)
        xi.test.world:tickEntity(player)
        assert(player:getSubLvl() == 49, string.format('live trial again: sub job 49 (%d)', player:getSubLvl()))
        P.failTrial(player, true)
        for _ = 1, 3 do
            xi.test.world:skipTime(1)
            xi.test.world:tickEntity(player)
        end

        assert(player:getSubLvl() == normal, string.format('failed: sub job back to %d (%d)', normal, player:getSubLvl()))
    end)

    it('rides at retail mount speed only while a trial is live', function()
        local function ride(subPower)
            player:addStatusEffect(xi.effect.MOUNTED, { power = xi.mount.CHOCOBO, subPower = subPower or 0, duration = 600, origin = player, silent = true })
            xi.test.world:skipTime(1)
            xi.test.world:tickEntity(player)
            local speed, mod = player:getSpeed(), player:getMod(xi.mod.MOUNT_MOVE)
            player:delStatusEffect(xi.effect.MOUNTED)
            xi.test.world:skipTime(1)
            xi.test.world:tickEntity(player)
            return speed, mod
        end

        local ldSpeed = ride()
        assert(ldSpeed == math.floor(xi.settings.map.MOUNT_SPEED / 2), string.format('no trial: Level Down mount speed (%d)', ldSpeed))

        player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 2)
        P.ensureTrial(player)
        local trialSpeed, trialMod = ride()
        assert(math.abs(trialSpeed - 40) <= 1, string.format('live trial: retail mount speed 80 (packet 40 +/- float truncation, got %d, MOUNT_MOVE %d)', trialSpeed, trialMod))

        local _, personalMod = ride(0x40)
        assert(personalMod == 0, string.format('a personal chocobo keeps its own speed (MOUNT_MOVE %d)', personalMod))

        P.failTrial(player, true)
        xi.test.world:skipTime(1)
        xi.test.world:tickEntity(player)
        assert(ride() == ldSpeed, 'trial over: Level Down mount speed')
        assert(player:getMod(xi.mod.MOUNT_MOVE) == 0, 'no MOUNT_MOVE left behind')
    end)

    it('lets a T1 relevel climb past 50 without the limit break quests', function()
        player:setLevelCap(50)
        player:setCharVar('[Paragon]Active', 0)
        player:setCharVar('[Paragon]Cooldown', 0)
        for t = 1, 10 do
            P.setChoice(player, xi.job.WAR, t, 0)
        end

        local realIsMaster = P.isMaster
        P.isMaster = function() return true end -- test characters have no spent job points
        local tier = P.startTrial(player)
        P.isMaster = realIsMaster
        assert(tier == 1, string.format('T1 started (%s)', tostring(tier)))
        assert(player:getLevelCap() == 99, string.format('limit break cap raised to 99 (%d)', player:getLevelCap()))

        -- a relevel already stuck at 50 from before the fix is raised on the next login / zone
        player:setLevelCap(50)
        player:gotoZone(xi.zone.EAST_RONFAURE)
        xi.test.world:skipTime(3)
        xi.test.world:tickEntity(player)
        assert(player:getLevelCap() == 99, string.format('login: limit break cap raised to 99 (%d)', player:getLevelCap()))
        P.failTrial(player, true)
    end)

    it('locks the main job while a trial is live, not while paused or dormant', function()
        player:unlockJob(xi.job.THF)
        player:unlockJob(xi.job.NIN)
        player:changesJob(xi.job.NIN)
        player:gotoMogHouse(xi.zone.SOUTHERN_SAN_DORIA)
        if player:isInEvent() then
            player.events:finish()
        end

        player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 2)
        P.ensureTrial(player)

        player.actions:changeJob(xi.job.THF)
        assert(player:getMainJob() == xi.job.WAR, 'live trial: main job change refused')

        player.actions:changeJob(0, xi.job.THF)
        assert(player:getSubJob() == xi.job.THF, 'live trial: sub job change still allowed')

        P.pauseTrial(player)
        player.actions:changeJob(xi.job.NIN)
        assert(player:getMainJob() == xi.job.NIN, 'paused: main job change allowed')

        player.actions:changeJob(xi.job.WAR)
        assert(player:getMainJob() == xi.job.WAR, 'back to the trial job')
        assert(P.resumeTrial(player), 'resumes on the trial job')
        player.actions:changeJob(xi.job.NIN)
        assert(player:getMainJob() == xi.job.WAR, 'resumed: locked again')

        player:setCharVar('[Paragon]Paused', 0)
        player:setCharVar('[Paragon]Active', xi.job.NIN * 100 + 2) -- dormant: an older job change left it on NIN
        player.actions:changeJob(xi.job.NIN)
        assert(player:getMainJob() == xi.job.NIN, 'dormant trial: switching to its job is allowed')
    end)

    it('gives the bonus back after a visit to a job with no trials done', function()
        player:unlockJob(xi.job.NIN)
        player:changesJob(xi.job.NIN)
        player:setsLevel(99)
        player:gotoMogHouse(xi.zone.SOUTHERN_SAN_DORIA)
        if player:isInEvent() then
            player.events:finish()
        end

        local settle = function()
            for _ = 1, 3 do
                xi.test.world:skipTime(1)
                xi.test.world:tickEntity(player)
            end
        end

        settle()
        local str, vit = player:getMod(xi.mod.STR), player:getMod(xi.mod.VIT)

        P.setChoice(player, xi.job.WAR, 1, 13) -- T1: STR +10 / VIT +10
        P.refreshBonus(player)
        assert(player:getMod(xi.mod.STR) == str + 10 and player:getMod(xi.mod.VIT) == vit + 10, 'T1 gives STR +10 / VIT +10')

        player.actions:changeJob(xi.job.NIN)
        settle()
        assert(player:getMainJob() == xi.job.NIN, 'on NIN')
        assert(not player:hasStatusEffect(xi.effect.PARAGON), 'NIN has no trials done, so no bonus')

        player.actions:changeJob(xi.job.WAR)
        settle()
        assert(player:getMainJob() == xi.job.WAR, 'back on WAR')
        assert(player:hasStatusEffect(xi.effect.PARAGON), 'the WAR bonus should be back without zoning')
        assert(player:getMod(xi.mod.STR) == str + 10, string.format('STR +10 once (%d -> %d)', str, player:getMod(xi.mod.STR)))
        assert(player:getMod(xi.mod.VIT) == vit + 10, string.format('VIT +10 once (%d -> %d)', vit, player:getMod(xi.mod.VIT)))
    end)

    it('puts the sub job level back after a sub job change during the trial', function()
        player:changesJob(xi.job.THF)
        player:setsLevel(99)
        player:changesJob(xi.job.NIN)
        player:setsLevel(99)
        player:recalculateStats()

        player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 2)
        P.ensureTrial(player)
        xi.test.world:skipTime(1)
        xi.test.world:tickEntity(player)

        player:unlockJob(xi.job.THF)
        player:gotoMogHouse(xi.zone.SOUTHERN_SAN_DORIA)
        if player:isInEvent() then
            player.events:finish()
        end

        assert(player:hasStatusEffect(xi.effect.PARAGON_TRIAL), 'trial live in the mog house')

        player.actions:changeJob(0, xi.job.THF)
        for _ = 1, 3 do
            xi.test.world:skipTime(1)
            xi.test.world:tickEntity(player)
        end

        assert(player:getSubJob() == xi.job.THF, 'sub job changed')
        assert(player:getJobLevel(xi.job.THF) == 99, string.format('stored THF level kept (%d)', player:getJobLevel(xi.job.THF)))
        assert(player:getSubLvl() == 49, string.format('new sub job held at 49 (%d)', player:getSubLvl()))

        P.completeTrial(player, 1)
        for _ = 1, 3 do
            xi.test.world:skipTime(1)
            xi.test.world:tickEntity(player)
        end

        assert(player:getJobLevel(xi.job.THF) == 99, string.format('stored THF level kept (%d)', player:getJobLevel(xi.job.THF)))
        assert(player:getSubLvl() == 99, string.format('completed: THF sub back to 99 (%d)', player:getSubLvl()))
    end)

    it('keeps the 75-cap JP Mastery bonus off 99-path jobs below 76', function()
        local low = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.SAM, level = 1 })
        low:setCharVar('LevelCap', 99)
        local hp, str = low:getMod(xi.mod.HP), low:getMod(xi.mod.STR)

        xi.custom_mastery.onRefreshGiftMods(low, 2100)
        xi.custom_mastery.onRefreshGiftMods(low, 2100)
        assert(low:getMod(xi.mod.HP) == hp and low:getMod(xi.mod.STR) == str,
            string.format('no Mastery mods on a 99-path job (HP mod %d -> %d)', hp, low:getMod(xi.mod.HP)))
    end)

    describe('Fight lines', function()
        it('gives every Echo, Shade and Champion something to say', function()
            local L = P.mechanics.lines
            for _, job in pairs(P.data.jobs) do
                local v = P.mechanics.voice(L.echoDefault, L.echo[job])
                for _, key in ipairs({ 'engage', 'hp75', 'hp50', 'hp25', 'kill', 'defeat' }) do
                    assert(v[key], job .. ' Echo needs a ' .. key .. ' line')
                end

                assert(L.jobNames[job], job .. ' needs a display name')
            end

            for _, role in ipairs({ 'tank', 'hybrid', 'caster' }) do
                for i = 1, 3 do
                    local v = P.mechanics.voice(L.championDefault, L.champion[role][i])
                    assert(v.engage and v.defeat and v.hp50, role .. ' Champion ' .. i .. ' needs lines')
                end
            end

            local asc = P.mechanics.voice(L.shade, L.ascendant)
            assert(asc.engage == L.ascendant.engage and asc.hp50 == L.ascendant.hp50, 'the Ascendant Shade speaks its own lines')
        end)

        it('speaks to the player by name', function()
            local mob = player:getZone():insertDynamicEntity({
                objtype = xi.objType.MOB, name = 'Line Test Shade', look = P.echoLook('WAR'),
                x = player:getXPos() + 2, y = player:getYPos(), z = player:getZPos(),
                rotation = 0, groupId = 26500 + xi.job.WAR, groupZoneId = 0, minLevel = 110, maxLevel = 110,
                releaseIdOnDisappear = true,
                onMobSpawn = function(mobArg) P.mechanics.applyShade(mobArg, 'WAR', false, nil, false) end,
            })
            mob:setSpawn(player:getXPos() + 2, player:getYPos(), player:getZPos(), 0)
            mob:spawn()

            local s = P.mechanics.state(mob)
            assert(s and s.voice.engage:find('{name}'), 'the Shade greets the player by name')
            assert(s.jobName == 'Warrior', 'and knows the job')

            mob:setHP(math.floor(mob:getMaxHP() * 0.4))
            P.mechanics.step(mob)
            assert(s.spoke.hp75 and s.spoke.hp50 and not s.spoke.hp25, 'HP lines fire once each as it drops')
        end)
    end)

    describe('Echo mechanics', function()
        local function checkMods(where, list)
            for _, m in ipairs(list or {}) do
                assert(xi.mod[m[1]], where .. ': unknown mod ' .. tostring(m[1]))
            end
        end

        local function checkAction(where, act)
            assert(P.mechanics.actions[act.a], where .. ': unknown action ' .. tostring(act.a))
            assert(not act.spell or xi.magic.spell[act.spell], where .. ': unknown spell ' .. tostring(act.spell))
            assert(not act.eff or xi.effect[act.eff], where .. ': unknown effect ' .. tostring(act.eff))
            assert(not act.element or xi.damageType[act.element], where .. ': unknown damage type ' .. tostring(act.element))
            checkMods(where, act.mods)
            for _, phase in ipairs(act.phases or {}) do
                checkMods(where, phase.mods)
            end
        end

        local function checkDef(where, def)
            assert(def, where .. ' needs a mechanics entry')
            checkMods(where, def.mods)
            for _, sp in ipairs(def.sp or {}) do
                assert(xi.mobSkill[sp[1]], where .. ': unknown two-hour ' .. tostring(sp[1]))
            end

            for _, entry in ipairs(def.every or {}) do
                checkAction(where, entry[2])
            end

            for _, entry in ipairs(def.at or {}) do
                checkAction(where, entry[2])
            end

            if def.ramp then
                checkMods(where, def.ramp.mods)
            end

            if def.pet then
                checkMods(where, def.pet.mods)
            end

            assert(not def.react or def.react == 'attune' or def.react == 'copy' or def.react == 'frontReflect',
                where .. ': unknown reaction ' .. tostring(def.react))
        end

        it('has a valid fight theme for every Echo', function()
            for _, job in pairs(P.data.jobs) do
                for i = 1, 5 do
                    checkDef(string.format('%s Echo %d', job, i), P.mechanics.data[job] and P.mechanics.data[job][i])
                end
            end
        end)

        it('has a valid Shade, Ascendant Shade and Champion theme for every job and role', function()
            local B = P.mechanics.bosses
            for _, job in pairs(P.data.jobs) do
                checkDef(job .. ' Shade', B.shade[job])
                checkDef(job .. ' Ascendant twist', B.ascendant[job])
                assert(xi.mobSkill[P.mechanics.JOB_2HR[job]], job .. ' needs a two-hour for the Unyielding copy')
            end

            for _, role in ipairs({ 'tank', 'hybrid', 'caster' }) do
                for i = 1, 3 do
                    local def = B.champion[role][i]
                    checkDef(string.format('%s Champion %d', role, i), def)
                    for job, extra in pairs(def.byJob or {}) do
                        checkDef(string.format('%s Champion %d (%s)', role, i, job), extra)
                    end
                end
            end

            local war = P.mechanics.merge(B.shade.WAR, B.ascendant.WAR)
            assert(#war.sp == 1 and #war.at == 2 and #war.every == 1, 'the Ascendant WAR keeps its signature and adds the twist')
        end)

        it('calls the Warlord\'s phantom soldiers below 75% HP', function()
            local mob = player:getZone():insertDynamicEntity({
                objtype = xi.objType.MOB, name = 'Echo of the Warlord', look = P.echoLook('WAR'),
                x = player:getXPos() + 2, y = player:getYPos(), z = player:getZPos(),
                rotation = 0, groupId = 26500 + xi.job.WAR, groupZoneId = 0, minLevel = 112, maxLevel = 112,
                releaseIdOnDisappear = true,
                onMobSpawn = function(mobArg) P.mechanics.apply(mobArg, 'WAR', 4) end,
            })
            mob:setSpawn(player:getXPos() + 2, player:getYPos(), player:getZPos(), 0)
            mob:spawn()

            local s = P.mechanics.state(mob)
            P.mechanics.step(mob)
            assert(s and #s.adds == 0, 'no adds above 75%')

            mob:setHP(math.floor(mob:getMaxHP() * 0.6))
            P.mechanics.step(mob)
            assert(#s.adds == 2, 'two phantom soldiers below 75% (got ' .. #s.adds .. ')')

            P.mechanics.step(mob)
            assert(#s.adds == 2, 'the 75% call fires once')

            mob:setHP(0) -- the Echo falls: DEATH listener cleans up
            for _ = 1, 3 do
                xi.test.world:tickEntity(mob)
                xi.test.world:skipTime(2)
            end

            assert(P.mechanics.state(mob) == nil and #s.adds == 0, 'the adds leave with the Echo')
        end)
    end)

    describe('Champions', function()
        it('has 3 Champions per role group', function()
            for _, role in ipairs({ 'tank', 'hybrid', 'caster' }) do
                assert(P.champions[role] and #P.champions[role] == 3, role .. ' should have 3 Champions')
            end
        end)

        it('needs the Echo Cores and Marks for a Sigil, then two shrine traces', function()
            player:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 6)
            P.resetChampionSteps(player)

            assert(not P.buyChampionSigil(player), 'no cores: no Sigil')

            P.grantCore(player, 'WAR', 1)
            P.grantCore(player, 'WAR', 2)
            assert(not P.buyChampionSigil(player), 'no Marks: no Sigil')

            P.addMarks(player, 60)
            assert(P.buyChampionSigil(player), 'cores + 50 Marks buy the Sigil')
            assert(P.getMarks(player) == 10, 'the Sigil costs 50 Marks')

            assert(P.championShrine(player, 'WAR', 1), 'Echo 1 shrine answers for the Vanguard')
            assert(not P.championShrine(player, 'WAR', 3), 'Echo 3 is not one of its Echoes')
            assert(P.championShrine(player, 'WAR', 2), 'Echo 2 shrine answers too')
            assert(player:getCharVar('[Paragon]CStep') == 2, 'both traces: ready to summon')
            assert(P.championStatus(player):find('Champion 1 of 3'), 'status should name Champion 1')
        end)

        it('spawns a Champion at level 125 from the role group', function()
            local mob = player:getZone():insertDynamicEntity({
                objtype = xi.objType.MOB, name = 'Test Champion', x = player:getXPos(), y = player:getYPos(), z = player:getZPos(),
                rotation = 0, groupId = 26500 + xi.job.WAR, groupZoneId = 0, mJob = xi.job.WAR, sJob = xi.job.WAR,
                minLevel = 125, maxLevel = 125, releaseIdOnDisappear = true,
            })
            mob:setSpawn(player:getXPos(), player:getYPos(), player:getZPos(), 0)
            mob:spawn()
            assert(mob:isAlive() and mob:getMainLvl() == 125, 'the Champion should spawn at 125')
        end)
    end)

    describe('Prime Weapons', function()
        local CALIBURNUS_1, CALIBURNUS_2 = 21642, 21643 -- Prime Sword, Caliburnus (stage 2)

        it('identifies Prime stages', function()
            local family, stage = P.prime.identify(21649)
            assert(family == 'helheim' and stage == 5, 'Helheim 21649 is stage 5 (by DMG)')
            assert(P.prime.identify(16465) == nil, 'a normal weapon is not Prime')
        end)

        it('locks a stage until the job has the trial and the unlock', function()
            local rdm = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.RDM, level = 99 })
            assert(not P.prime.canEquip(rdm, CALIBURNUS_1), 'no T5: locked')

            for tier = 1, 5 do
                P.setChoice(rdm, xi.job.RDM, tier, 1)
            end

            assert(not P.prime.canEquip(rdm, CALIBURNUS_1), 'T5 but no unlock: locked')
            P.prime.setUnlocked(rdm, 'RDM', 'caliburnus', 1)
            assert(P.prime.canEquip(rdm, CALIBURNUS_1), 'T5 + stage 1 unlocked: allowed')
            assert(not P.prime.canEquip(rdm, CALIBURNUS_2), 'stage 2 needs T6 and its unlock')
        end)

        it('pays T6 rewards and spends a set to unlock a stage on another job', function()
            local blu = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.BLU, level = 99 })
            for tier = 1, 6 do
                P.setChoice(blu, xi.job.BLU, tier, 1)
            end

            P.prime.setUnlocked(blu, 'BLU', 'caliburnus', 1)
            blu:addItem(CALIBURNUS_2)
            blu:addCurrency('gallimaufry', -blu:getCurrency('gallimaufry'))

            P.prime.grant(blu, 6) -- T6 reward = the stage 2 cost
            assert(blu:getCurrency('gallimaufry') == 10000, 'T6 pays 10,000 Gallimaufry')
            assert(blu:getItemCount(9929) == 1, 'T6 pays a Chunk of Eikondrite')

            local ok, stage = P.prime.unlock(blu, 'caliburnus')
            assert(ok and stage == 2, 'the set unlocks stage 2: ' .. tostring(stage))
            assert(blu:getCurrency('gallimaufry') == 0 and blu:getItemCount(9929) == 0, 'the set is spent')
            assert(P.prime.canEquip(blu, CALIBURNUS_2), 'BLU may now wield stage 2')
        end)
    end)

    describe('Gama-Shama', function()
        local GS = function()
            return xi.zones.Silver_Knife.npcs['Gama-Shama']
        end

        it('forges a stage-1 weapon for a T5 job and hands it over the next day', function()
            local smith = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.RDM, level = 99 })
            for tier = 1, 5 do
                P.setChoice(smith, xi.job.RDM, tier, 1)
            end

            smith:addCurrency('gallimaufry', 20000 - smith:getCurrency('gallimaufry'))
            GS().onEventFinish(smith, 25, 2, nil) -- index 2 = Prime Sword (21642)

            assert(smith:getCurrency('gallimaufry') == 10000, 'forging costs 10,000 Gallimaufry')
            assert(smith:getCharVar('[Paragon]GS_Item') == 21642, 'the Prime Sword is on order')

            smith:setCharVar('[Paragon]GS_Ready', 0) -- tomorrow has come
            GS().onEventFinish(smith, 27, 0, nil)

            assert(smith:hasItem(21642), 'the Prime Sword should be handed over')
            assert(P.prime.canEquip(smith, 21642), 'the forging job may wield stage 1')
        end)

        it('refuses to forge for a job without T5', function()
            local novice = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.RDM, level = 99 })
            novice:addCurrency('gallimaufry', 20000 - novice:getCurrency('gallimaufry'))
            GS().onEventFinish(novice, 25, 2, nil)

            assert(novice:getCurrency('gallimaufry') == 20000, 'no T5: nothing is charged')
            assert(novice:getCharVar('[Paragon]GS_Item') == 0, 'no T5: nothing is ordered')
        end)
    end)

    describe('Arena fights', function()
        it('runs a T4 Shade fight to a win', function()
            P.data.settings.arenaPrep = 0 -- the 60 s buff window is skipped in tests
            local duelist = xi.test.world:spawnPlayer({ zone = xi.zone.WALK_OF_ECHOES, job = xi.job.WAR, level = 99 })
            duelist:setCharVar('LevelCap', 99)
            duelist:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 4)
            P.ensureTrial(duelist)

            assert(P.fights.begin(duelist), 'the fight should start in the arena zone')
            assert(P.inFight(duelist), 'the player should be in a fight')
            assert(duelist:hasStatusEffect(xi.effect.CONFRONTATION), 'the player should be isolated')

            xi.test.world:skipTime(5)
            local fight = P.fights.active[duelist:getID()]
            local shade = fight and GetMobByID(fight.mobId)
            assert(shade and shade:isAlive(), 'the Shade should be up after the wave delay')
            assert(shade:getMainLvl() == P.data.foes.shade.level, 'the T4 Shade has its data.foes level')
            assert(shade:hasStatusEffect(xi.effect.CONFRONTATION), 'the Shade should share the confrontation')

            duelist:claimAndKillMob(shade)
            assert(not P.inFight(duelist), 'beating the only wave ends the fight')
            assert(P.trialReady(duelist), 'a won T4 is ready to turn in')
        end)

        it('plans five Echo waves for T7', function()
            local gladiator = xi.test.world:spawnPlayer({ zone = xi.zone.WALK_OF_ECHOES, job = xi.job.WAR, level = 99 })
            gladiator:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 7)
            P.fights.begin(gladiator)

            local fight = P.fights.active[gladiator:getID()]
            assert(fight and #fight.plan == 5, 'T7 should have 5 waves')
            assert(fight.plan[5].name == P.echoes.WAR[5].name, 'the wave boss is the job\'s fifth Echo')
            P.fights.finish(gladiator, false, 'test over')
        end)

        it('plans the role group\'s Champions, then the Ascendant Shade, for T10', function()
            local ascender = xi.test.world:spawnPlayer({ zone = xi.zone.WALK_OF_ECHOES, job = xi.job.BLM, level = 99 })
            ascender:setCharVar('[Paragon]Active', xi.job.BLM * 100 + 10)
            P.fights.begin(ascender)

            local fight = P.fights.active[ascender:getID()]
            assert(fight and #fight.plan == 4, 'T10 should have 4 foes')
            for i = 1, 3 do
                assert(fight.plan[i].name == P.champions.caster[i].name, 'T10 foe ' .. i .. ' is the caster Champion ' .. i)
            end

            assert(fight.plan[4].ascendant, 'the last foe is the Ascendant Shade')
            P.fights.finish(ascender, false, 'test over')
        end)

        it('takes a party of up to 3 into T7 and credits every member on that trial', function()
            local leader = xi.test.world:spawnPlayer({ zone = xi.zone.WALK_OF_ECHOES, job = xi.job.WAR, level = 99 })
            local second = xi.test.world:spawnPlayer({ zone = xi.zone.WALK_OF_ECHOES, job = xi.job.WAR, level = 99 })
            for _, p in ipairs({ leader, second }) do
                p:setCharVar('LevelCap', 99)
                p:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 7)
                P.ensureTrial(p)
            end

            second:setPos(leader:getXPos(), leader:getYPos(), leader:getZPos())
            leader.actions:inviteToParty(second)
            second.actions:acceptPartyInvite()

            local ok, why = P.fights.enter(leader)
            assert(ok, 'a qualifying party of 2 may enter T7: ' .. tostring(why))

            -- the test world can move characters between zones on its own; let both arrive and join
            for _ = 1, 8 do
                xi.test.world:skipTime(2)
                xi.test.world:tickEntity(leader)
                xi.test.world:tickEntity(second)
            end

            assert(P.inFight(leader), 'the leader starts the fight (zone ' .. leader:getZoneID() .. ')')
            assert(P.inFight(second), 'the second player joins the leader\'s fight (zone ' .. second:getZoneID() .. ')')

            local fight = P.fights.active[leader:getID()]
            assert(P.fights.active[second:getID()] == fight and #fight.members == 2, 'one fight, two members')

            P.fights.finish(leader, true)
            assert(P.trialReady(leader) and P.trialReady(second), 'both T7 warriors get the win')
        end)

        it('keeps T4 solo', function()
            local soloist = xi.test.world:spawnPlayer({ zone = xi.zone.WALK_OF_ECHOES, job = xi.job.WAR, level = 99 })
            local friend  = xi.test.world:spawnPlayer({ zone = xi.zone.WALK_OF_ECHOES, job = xi.job.WAR, level = 99 })
            soloist:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 4)
            friend:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 4)
            soloist.actions:inviteToParty(friend)
            friend.actions:acceptPartyInvite()

            local ok = P.fights.enter(soloist)
            assert(not ok and not P.inFight(soloist), 'T4 refuses a party')
        end)
    end)

    it('clears Matrix Passives during a trial', function()
        local low = xi.test.world:spawnPlayer({ zone = xi.zone.WEST_RONFAURE, job = xi.job.WAR, level = 10 })
        low:setCharVar('Ratio', 3)

        xi.matrixPassives.update(low)
        assert(low:getLocalVar('MatrixMod_' .. xi.mod.ACC) == 50, 'precondition: Matrix gives +50 ACC while leveling')

        low:addStatusEffect(xi.effect.PARAGON_TRIAL, { power = 1, duration = 0, origin = low })
        xi.matrixPassives.update(low)
        assert(low:getLocalVar('MatrixMod_' .. xi.mod.ACC) == 0, 'Matrix should be cleared during a trial')
    end)

    describe('T1-T4 gear and T10 title', function()
        local sets = {}

        local function fresh()
            for _, set in ipairs(P.data.gear.sets) do
                sets[set.name] = set
            end

            local p = xi.test.world:spawnPlayer({ zone = xi.zone.MOG_GARDEN, job = xi.job.WAR, level = 99 })
            p:setCharVar('LevelCap', 99)
            P.resetAll(p)
            return p
        end

        it('pays T1 feet once per job, for the first 4 jobs only', function()
            local p    = fresh()
            local jobs = { xi.job.WAR, xi.job.PLD, xi.job.DRK, xi.job.SAM, xi.job.DRG }
            local pick = { 'Ruwa', 'Olorun', 'Nzame', 'Egbesu' }
            for _, jobId in ipairs(jobs) do
                P.setChoice(p, jobId, 1, 12)
            end

            assert(P.gearOwed(p, xi.job.WAR) == 1, 'WAR should be owed T1 gear')
            local ok, why = P.claimGear(p, xi.job.WAR, 1, sets.Ruwa)
            assert(ok, why)
            assert(p:hasItem(sets.Ruwa.feet), 'no Ruwa Leggings')
            assert(P.gearOwed(p, xi.job.WAR) == nil, 'WAR owed again')
            assert(not P.claimGear(p, xi.job.WAR, 1, sets.Olorun), 'WAR claimed twice')

            -- a piece held anywhere is not given again
            assert(#P.gearMissing(p, sets.Ruwa, 1) == 0, 'Ruwa feet should count as held')
            assert(not P.claimGear(p, xi.job.PLD, 1, sets.Ruwa), 'gave a held piece')
            for i = 2, 4 do
                ok, why = P.claimGear(p, jobs[i], 1, sets[pick[i]])
                assert(ok, why)
            end

            assert(P.gearOwed(p, xi.job.DRG) == nil, 'a 5th job should get no T1 gear')
        end)

        it('pays T4 legs and body together, lowest owed tier first', function()
            local p = fresh()
            for tier = 1, 4 do
                P.setChoice(p, xi.job.WAR, tier, tier == 1 and 12 or 1)
            end

            assert(P.gearOwed(p, xi.job.WAR) == 1, 'lowest owed tier should come first')
            for tier = 1, 3 do
                assert(P.claimGear(p, xi.job.WAR, tier, sets.Ruwa))
            end

            assert(P.gearOwed(p, xi.job.WAR) == 4, 'T4 should be owed')
            local ok, why = P.claimGear(p, xi.job.WAR, 4, sets.Ruwa)
            assert(ok, why)
            assert(p:hasItem(sets.Ruwa.legs) and p:hasItem(sets.Ruwa.body), 'T4 pieces missing')
        end)

        it('lists T3 and T7 choices A-Z, with the second T3 pick last', function()
            local p = fresh()
            for _, tier in ipairs({ 3, 7 }) do
                local list = P.tierChoices(p, xi.job.COR, tier)
                for i = 2, #list do
                    local a, b = list[i - 1], list[i]
                    if not b.secondT3 then
                        local ka = string.lower((string.gsub(a.name, '^%+%d+%%? ', '')))
                        local kb = string.lower((string.gsub(b.name, '^%+%d+%%? ', '')))
                        assert(not a.secondT3 and ka <= kb, string.format('T%d out of order: %s before %s', tier, a.name, b.name))
                    end
                end

                if tier == 7 then
                    assert(list[#list].secondT3, 'the second T3 pick should be last')
                end
            end
        end)

        it('returns a paused T1 job to 99 and back to its relevel level on resume', function()
            local p = fresh()
            p:setCharVar('[Paragon]Active', xi.job.WAR * 100 + 1)
            p:setLevel(30)
            p:setJobExp(655)
            P.ensureTrial(p)
            assert(p:getJobExp() == 655, 'setJobExp/getJobExp (cpp/paragon_exp_module.cpp)')

            assert(P.pauseTrial(p), 'pause should work on the trial job')
            assert(p:getMainLvl() == 99, 'paused T1 job back at 99 (got ' .. p:getMainLvl() .. ')')
            assert(not P.trialReady(p), 'a paused T1 at 99 is not a finished relevel')

            assert(P.resumeTrial(p), 'resume should work')
            assert(p:getMainLvl() == 30, 'resumed at the relevel level (got ' .. p:getMainLvl() .. ')')
            assert(p:getJobExp() == 655, 'resumed with the same EXP (got ' .. p:getJobExp() .. ')')
            assert(p:getCharVar('[Paragon]RelevelLvl') == 0, 'saved level cleared on resume')

            P.pauseTrial(p)
            P.failTrial(p, true)
            assert(p:getMainLvl() == 99 and p:getCharVar('[Paragon]RelevelLvl') == 0, 'abandoning while paused keeps 99')
        end)

        it('refuses to pause T1 while the trial job is not the main job', function()
            local p = fresh()
            p:setCharVar('[Paragon]Active', xi.job.MNK * 100 + 1)
            local ok, why = P.pauseTrial(p)
            assert(not ok and why and why:find('MNK'), 'should ask for MNK as main job: ' .. tostring(why))
        end)

        it('treats every character not on the 75 path as the 99 path', function()
            local p = fresh()
            p:setCharVar('LevelCap', 0) -- most players never visit Sandy Claws
            assert(P.isParagonPath(p), 'an unset LevelCap is the 99 path')
            p:setCharVar('LevelCap', 99)
            assert(P.isParagonPath(p), 'LevelCap 99 is the 99 path')
            p:setCharVar('LevelCap', 50) -- Sandy Claws OG mode (99/49)
            assert(P.isParagonPath(p), 'OG mode reaches 99, so it is the 99 path')
            p:setCharVar('LevelCap', 75)
            assert(not P.isParagonPath(p), 'the 75 path is not')
            p:setCharVar('LevelCap', 0)
            p:changesJob(xi.job.NIN)
            p:setsLevel(49) -- a live trial holds the sub job at 49: still the 99 path
            assert(P.isParagonPath(p), 'the sub job level must not decide the path')
        end)

        it('grants the T10 title (The Ascended for jobs without a retail one)', function()
            local p = fresh()
            P.ascend(p, xi.job.WAR)
            assert(p:hasTitle(xi.title.PARAGON_OF_WARRIOR_EXCELLENCE), 'no WAR title')
            P.ascend(p, xi.job.RUN)
            assert(p:hasTitle(xi.title.THE_ASCENDED), 'no Ascended title')
        end)
    end)

    describe('Perks and capstones', function()
        local function paragon(job, choices)
            local p = xi.test.world:spawnPlayer({ zone = xi.zone.MOG_GARDEN, job = job, level = 99 })
            p:setCharVar('LevelCap', 99)
            P.resetAll(p)
            for tier, choice in pairs(choices) do
                P.setChoice(p, job, tier, choice)
            end

            P.refreshBonus(p)
            P.attachPerks(p)
            return p
        end

        local function base()
            return { [1] = 12, [2] = 1, [3] = 1, [4] = 1, [5] = 1, [6] = 1, [7] = 1, [8] = 2 }
        end

        it('references only real mods, effects and ids', function()
            local function checkMods(where, list)
                for i, mod in ipairs(list or {}) do
                    assert(mod[1] ~= nil and type(mod[2]) == 'number', where .. ' mod #' .. i .. ' is not a real xi.mod')
                end
            end

            local function checkSpec(where, spec)
                if not spec then
                    return
                end

                checkMods(where, spec.mods)
                checkMods(where .. ' pet', spec.pet)
                for name, boost in pairs(spec.boost or {}) do
                    checkMods(where .. ' boost ' .. name, boost.mods)
                end

                for name, list in pairs(spec.castMods or {}) do
                    checkMods(where .. ' cast ' .. name, list)
                end

                if spec.hook then
                    assert(P.perkHooks[spec.hook], where .. ' hook ' .. spec.hook .. ' is missing')
                end
            end

            for job, jobSpec in pairs(P.perkSpecs) do
                assert(#jobSpec == 3 and jobSpec.cap, job .. ' needs 3 perks and a capstone')
                for i, perk in ipairs(jobSpec) do
                    checkSpec(job .. ' perk ' .. i .. ' L1', perk[1])
                    checkSpec(job .. ' perk ' .. i .. ' L2', perk[2])
                end

                checkSpec(job .. ' cap L1', jobSpec.cap[1])
                checkSpec(job .. ' cap L2', jobSpec.cap[2])
            end

            for name, spec in pairs(P.perkT3) do
                checkSpec('T3 ' .. name, spec)
            end

            -- every T3 hook option in paragon_data has a spec
            for job, jobData in pairs(P.data.job) do
                for _, option in ipairs(jobData.t3) do
                    if option.hook and option.hook ~= 'lightArtsOnly' then
                        assert(P.perkT3[option.hook], job .. ' T3 ' .. option.name .. ' has no spec (' .. option.hook .. ')')
                    end
                end
            end

            for _, name in ipairs({ 'POISON', 'PARALYSIS', 'BLINDNESS', 'SILENCE', 'CURSE_I', 'DISEASE', 'PLAGUE', 'PETRIFICATION',
                'FIRESTORM_II', 'VOIDSTORM', 'IGNIS', 'TENEBRAE', 'COPY_IMAGE', 'SKILLCHAIN', 'SUBLIMATION_ACTIVATED', 'BUST',
                'MANAWELL', 'SPONTANEITY', 'SABOTEUR', 'ELEMENTAL_SEAL', 'AFFLATUS_MISERY', 'AFFLATUS_SOLACE', 'DARK_ARTS',
                'ADDENDUM_BLACK', 'SOULEATER', 'LULLABY', 'REGEN', 'STONESKIN', 'DOUBT', 'IMMANENCE', 'BLAZE_OF_GLORY' }) do
                assert(xi.effect[name], 'xi.effect.' .. name .. ' is missing')
            end

            assert(xi.jobAbility.FEINT and xi.jobAbility.SIC and xi.jobAbility.READY and xi.jobAbility.MANAWELL, 'job ability ids')
            assert(xi.recast.MAGIC and xi.effectFlag.WALTZABLE, 'recast / effect flag enums')
            for _, name in ipairs({ 'POISONRES', 'PARALYZERES', 'BLINDRES', 'SILENCERES', 'PETRIFYRES', 'VIRUSRES', 'CURSERES' }) do
                assert(xi.mod[name], 'xi.mod.' .. name .. ' is missing')
            end
        end)

        it('picks perk levels from T4, T8, T9 and T10', function()
            local function keys(p)
                local out = {}
                for _, entry in ipairs(P.activePerks(p)) do
                    out[entry.key] = entry.level
                end

                return out
            end

            local choices = base()
            choices[8] = 11 -- upgrade of perk 1
            local p = paragon(xi.job.WAR, choices)
            local k = keys(p)
            assert(k['WAR.1'] == 2 and not k['WAR.2'], 'T8 upgrade should give Fury at level 2 only')
            assert(not k['WAR.cap'], 'no capstone before T9')

            choices[8], choices[9] = 2, 1
            p = paragon(xi.job.WAR, choices)
            k = keys(p)
            assert(k['WAR.1'] == 1 and k['WAR.2'] == 1 and k['WAR.cap'] == 1, 'second perk + T9 capstone at level 1')

            choices[10] = 1
            p = paragon(xi.job.WAR, choices)
            assert(keys(p)['WAR.cap'] == 2, 'T10 capstone at level 2')
        end)

        it('adds perk mods and boosts the effect they belong to', function()
            local plain = paragon(xi.job.WAR, { [1] = 12, [2] = 1, [3] = 1 })
            local fury  = paragon(xi.job.WAR, { [1] = 12, [2] = 1, [3] = 1, [4] = 1 })
            assert(fury:getMod(xi.mod.BERSERK_DURATION) == plain:getMod(xi.mod.BERSERK_DURATION) + 30, 'Fury: Berserk +30 s')

            local plain0, fury0 = plain:getMod(xi.mod.ATTP), fury:getMod(xi.mod.ATTP)
            plain:addStatusEffect(xi.effect.BERSERK, { power = 25, duration = 180, origin = plain })
            fury:addStatusEffect(xi.effect.BERSERK, { power = 25, duration = 180, origin = fury })
            local gain, furyGain = plain:getMod(xi.mod.ATTP) - plain0, fury:getMod(xi.mod.ATTP) - fury0
            assert(furyGain == gain + 5, 'Fury: Berserk +5% ATT (gained ' .. furyGain .. ' vs ' .. gain .. ')')
        end)

        it('shortens recasts', function()
            local p = paragon(xi.job.BLM, { [1] = 12, [2] = 1, [3] = 1, [4] = 2 }) -- Manawell
            local stub = { recast = 600 }
            function stub:getRecast() return self.recast end
            function stub:setRecast(v) self.recast = v end
            function stub:getID() return xi.jobAbility.MANAWELL end
            xi.actions.abilities.manawell.onAbilityCheck(p, p, stub)
            assert(stub.recast == 540, 'Manawell recast -1 min (got ' .. stub.recast .. ')')
        end)

        it('adds T3 magic accuracy by skill', function()
            local divine
            for _, option in ipairs(P.data.job.WHM.t3) do
                if option.hook == 'divineMacc' then
                    divine = option.id
                end
            end

            local p   = paragon(xi.job.WHM, { [1] = 12, [2] = 1, [3] = divine })
            local fed = { skillType = xi.skill.DIVINE_MAGIC, magicalElement = xi.element.LIGHT }
            P.lastMaccBonus = nil
            xi.combat.magicHitRate.calculateResistRate(p, p, fed)
            assert(P.lastMaccBonus == 30, 'Divine MACC +30 (got ' .. tostring(P.lastMaccBonus) .. ')')
            assert(fed.bonusMacc == nil, 'the caller table is left alone')
        end)

        it('gives the Prime weapon skill from T7 with stage 3 unlocked', function()
            local sam = paragon(xi.job.SAM, { [1] = 12, [2] = 1, [3] = 1, [4] = 1, [5] = 1, [6] = 1 })
            sam:setCharVar('[PrimeWS]unlock_' .. xi.job.SAM, 0)
            P.prime.setUnlocked(sam, 'SAM', 'kusanagi', 3)
            P.prime.updateWs(sam)
            assert(sam:getCharVar('[PrimeWS]unlock_' .. xi.job.SAM) == 0, 'no weapon skill before T7')
            P.setChoice(sam, xi.job.SAM, 7, 1)
            P.prime.updateWs(sam)
            assert(sam:getCharVar('[PrimeWS]unlock_' .. xi.job.SAM) == 159, 'T7 + stage 3: great katana Prime weapon skill (159)')
        end)

        it('sets the core flags for patches 71 and 72', function()
            local thf = paragon(xi.job.THF, { [1] = 12, [2] = 1, [3] = 1, [4] = 3, [5] = 1, [6] = 1, [7] = 1, [8] = 13, [9] = 1 })
            assert(thf:getLocalVar('[PG]bully') == 2, 'Bully upgrade flag = 2')
            assert(thf:getLocalVar('[PG]saAnyAngle') == 1, 'THF capstone flag')
            local sch = paragon(xi.job.SCH, { [1] = 12, [2] = 1, [3] = 1, [4] = 1 })
            assert(sch:getLocalVar('[PG]stratagems') == 1, 'Stratagems flag = 1')
            P.detachPerks(sch)
            assert(sch:getLocalVar('[PG]stratagems') == 0, 'detach clears the flag')
        end)

        it('raises Geomancy for a geo spell cast under Blaze of Glory', function()
            local p      = paragon(xi.job.GEO, { [1] = 12, [2] = 1, [3] = 1, [4] = 2 })
            local before = p:getMod(xi.mod.GEOMANCY_BONUS)
            p:addStatusEffect(xi.effect.BLAZE_OF_GLORY, { power = 1, duration = 60, origin = p })
            p:triggerListener('MAGIC_START', p, p, GetSpell(xi.magic.spell.INDI_POISON))
            assert(p:getMod(xi.mod.GEOMANCY_BONUS) == before, 'an indi spell gets nothing')
            p:triggerListener('MAGIC_START', p, p, GetSpell(xi.magic.spell.GEO_POISON))
            assert(p:getMod(xi.mod.GEOMANCY_BONUS) == before + 1, 'a geo spell gets Geomancy +1')
        end)

        it('runs the WHM perks that look at the spell cast', function()
            local p = paragon(xi.job.WHM, { [1] = 12, [2] = 1, [3] = 1, [4] = 3, [5] = 1, [6] = 1, [7] = 1, [8] = 2, [9] = 1 })

            local before = p:getMod(xi.mod.POISONRES)
            p:triggerListener('MAGIC_USE', p, p, GetSpell(xi.magic.spell.POISONA))
            assert(p:getMod(xi.mod.POISONRES) == before + 50, 'Caress: Poisona gives poison resistance')

            p:addStatusEffect(xi.effect.POISON, { power = 1, duration = 60, origin = p })
            p:triggerListener('MAGIC_USE', p, p, GetSpell(xi.magic.spell.CURE_III))
            assert(p:hasStatusEffect(xi.effect.POISON), 'capstone: Cure III removes nothing')
            p:triggerListener('MAGIC_USE', p, p, GetSpell(xi.magic.spell.CURE_IV))
            assert(not p:hasStatusEffect(xi.effect.POISON), 'capstone: Cure IV removes an ailment')

            local misery = P.perkSpecs.WHM[2][1].spell[1].test
            p:addStatusEffect(xi.effect.AFFLATUS_MISERY, { power = 1, duration = 60, origin = p })
            assert(misery(p, GetSpell(xi.magic.spell.BANISH_II)) and misery(p, GetSpell(xi.magic.spell.HOLY)), 'Misery: Banish and Holy count')
            assert(not misery(p, GetSpell(xi.magic.spell.STONE)), 'Misery: Stone does not count')
        end)

        it('stacks the DRK capstone on Absorb spells', function()
            local choices = base()
            choices[9] = 1
            local p      = paragon(xi.job.DRK, choices)
            local before = p:getMod(xi.mod.ALL_WSDMG_ALL_HITS)
            p:triggerListener('MAGIC_USE', p, p, GetSpell(xi.magic.spell.ABSORB_STR))
            p:triggerListener('MAGIC_USE', p, p, GetSpell(xi.magic.spell.ABSORB_DEX))
            assert(p:getMod(xi.mod.ALL_WSDMG_ALL_HITS) == before + 6, 'two Absorbs: WS damage +6%')
        end)

        it('sets the short Migawari recast with the T8 upgrade', function()
            local p = paragon(xi.job.NIN, { [1] = 12, [2] = 1, [3] = 1, [4] = 3, [5] = 1, [6] = 1, [7] = 1, [8] = 13 })

            -- a new character is moved to the start zone after a few seconds, which drops spell recasts: let that pass
            for _ = 1, 6 do
                xi.test.world:skipTime(1)
            end

            P.refreshBonus(p)
            P.attachPerks(p)
            p:resetRecasts()
            p:addRecast(xi.recast.MAGIC, xi.magic.spell.MIGAWARI_ICHI, 1) -- would be over by the check
            p:triggerListener('MAGIC_USE', p, p, GetSpell(xi.magic.spell.MIGAWARI_ICHI))
            xi.test.world:skipTime(1)
            xi.test.world:tickEntity(p)
            xi.test.world:skipTime(1)
            assert(p:hasRecast(xi.recast.MAGIC, xi.magic.spell.MIGAWARI_ICHI), 'the 60 s recast should have replaced the old one')
        end)

        it('runs a ticking capstone (WAR below 50% HP)', function()
            local choices = base()
            choices[9] = 1
            local p = paragon(xi.job.WAR, choices)
            local before = p:getMod(xi.mod.ALL_WSDMG_ALL_HITS)
            p:setHP(math.floor(p:getMaxHP() * 0.3))
            for _ = 1, 3 do
                xi.test.world:skipTime(4)
                xi.test.world:tickEntity(p)
            end

            assert(p:getMod(xi.mod.ALL_WSDMG_ALL_HITS) == before + 10, 'Fury capstone: WS damage +10% below 50% (got ' ..
                p:getMod(xi.mod.ALL_WSDMG_ALL_HITS) .. ' vs ' .. before .. ')')

            P.detachPerks(p)
            assert(p:getMod(xi.mod.ALL_WSDMG_ALL_HITS) == before, 'detach takes the capstone mods off')
        end)
    end)
end)
