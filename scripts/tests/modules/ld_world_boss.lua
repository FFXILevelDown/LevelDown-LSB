-- LD World Boss (modules/LevelDown Custom Modules/content/LD World Boss)
-- xi_test shares the local xidb: every WB_* server var touched here is saved and put back.
describe('LD World Boss', function()
    -- Never touch a running server's World Boss: every server var here gets its own prefix
    xi.wb.useVarPrefix('WBTEST_')

    local BAHAMUT = 2
    local VALKURM = 36 -- first Valkurm Dunes point in xi.wb.spawnPoints

    local touched  = {}
    local saved    = {}
    local settings = {}
    local clock    = 0

    local function varNames()
        local names = {}
        for _, name in pairs(xi.wb.var) do
            if name ~= xi.wb.var.ENF and name ~= xi.wb.var.TOP and name ~= xi.wb.var.RES and name ~= xi.wb.var.ANN then
                table.insert(names, name)
            end
        end

        for _, key in ipairs(xi.wb.enfeebleEffects()) do
            table.insert(names, xi.wb.var.ENF .. key)
        end

        table.insert(names, xi.wb.var.TOP .. 'SLOT')
        for n = 1, 5 do
            table.insert(names, xi.wb.var.TOP .. n .. '_ID')
            table.insert(names, xi.wb.var.TOP .. n .. '_PTS')
        end

        for n = 0, 7 do
            table.insert(names, xi.wb.var.ANN .. n)
        end

        for name in pairs(touched) do
            table.insert(names, name)
        end

        return names
    end

    local function now()
        return clock
    end

    local function advance(seconds)
        clock = clock + seconds
    end

    local function fighter()
        local point  = xi.wb.spawnPoints[VALKURM]
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.VALKURM_DUNES, job = xi.job.WAR, level = 99 })
        player:setPos(point.x + 3, point.y, point.z)
        player:setCharVar('LevelCap', 99)
        player:setCharVar('Ratio', 1) -- LD 75 Cap warps characters without one to the setup deck after 10 s
        return player
    end

    -- Starts slot 0 at the stubbed clock with Bahamut at a Valkurm point, then lets the tick spawn it.
    -- A player goes in first: xi_test only loads a zone once someone is in it.
    local function startBahamut()
        local player = fighter()
        SetServerVariable(xi.wb.var.ANCHOR, clock)
        SetServerVariable(xi.wb.var.DISABLED, 0)
        local key = xi.wb.slotStart(0)
        touched[xi.wb.rewards.resultVar(key)] = true
        xi.wb.setStatus(key, xi.wb.status.UP, BAHAMUT, VALKURM)
        xi.wb.tick()

        local mob = xi.wb.boss.getMob()
        local bossIndex, pointIndex = xi.wb.getSlotPlan(0)
        assert(mob, string.format('the boss did not spawn (zone %s, enabled %s, slot %d, SLOT %d / key %d, status %d, plan %s/%s, mobId %s)',
            tostring(GetZone(xi.zone.VALKURM_DUNES) ~= nil), tostring(xi.wb.isEnabled()), xi.wb.getSlot(),
            GetServerVariable(xi.wb.var.SLOT), key, xi.wb.getStatus(), tostring(bossIndex), tostring(pointIndex),
            tostring(xi.wb.runtime.mobId)))
        return mob, key, player
    end

    before_each(function()
        for _, name in ipairs(varNames()) do
            saved[name] = GetServerVariable(name)
            SetServerVariable(name, 0)
        end

        for key, value in pairs(xi.wb.settings) do
            settings[key] = value
        end

        xi.wb.settings.autoStart = false -- each test starts the cycle itself
        clock = 1800000000
        stub('GetSystemTime', now)
        xi.wb.boss.resetRuntime()
    end)

    after_each(function()
        local mob = xi.wb.boss.getMob()
        if mob then
            DespawnMob(mob:getID())
        end

        xi.wb.boss.resetRuntime()

        for key, value in pairs(settings) do
            xi.wb.settings[key] = value
        end

        for _, name in ipairs(varNames()) do
            SetServerVariable(name, saved[name] or 0)
        end
    end)

    it('has 100 spawn points in 20 zones and Bahamut ready', function()
        assert(#xi.wb.spawnPoints == 100, 'expected 100 points, got ' .. #xi.wb.spawnPoints)

        local perZone, zones = {}, 0
        for _, p in ipairs(xi.wb.spawnPoints) do
            if not perZone[p.zone] then
                zones = zones + 1
            end

            perZone[p.zone] = (perZone[p.zone] or 0) + 1
            assert(xi.wb.zoneNames[p.zone], 'no name for zone ' .. p.zone)
            assert(math.abs(p.z) < 2000, 'point off the map in zone ' .. p.zone)
        end

        assert(zones == 20, 'expected 20 zones, got ' .. zones)
        for zoneId, count in pairs(perZone) do
            assert(count == 5, string.format('zone %d has %d points', zoneId, count))
        end

        assert(#xi.wb.roster == 29, 'expected 29 bosses')
        assert(#xi.wb.readyBosses() == 29, 'expected all 29 bosses ready, got ' .. #xi.wb.readyBosses())
    end)

    it('every boss spawns and runs its phases, fight tick, procs and move/spell pickers', function()
        local player = fighter()
        SetServerVariable(xi.wb.var.ANCHOR, clock)
        SetServerVariable(xi.wb.var.DISABLED, 0)
        local key = xi.wb.slotStart(0)
        touched[xi.wb.rewards.resultVar(key)] = true

        for index, entry in ipairs(xi.wb.roster) do
            local def = xi.wb.bosses[entry.key]
            assert(def and def.ready, entry.key .. ' has no ready definition')
            assert(def.skillList and def.skillList > 0, entry.key .. ' has no skill list')

            xi.wb.boss.resetRuntime()
            xi.wb.setStatus(key, xi.wb.status.UP, index, VALKURM)
            xi.wb.tick()
            local mob = xi.wb.boss.getMob()
            assert(mob, entry.key .. ' did not spawn')
            local pool = def.hp or xi.wb.settings.bossHP
            assert(mob:getMaxHP() >= pool and mob:getMaxHP() < pool * 1.001, entry.key .. ' max HP ' .. mob:getMaxHP())

            local ok, err = pcall(function()
                for phase = 1, #xi.wb.settings.phaseGates do
                    mob:setHP(math.floor(mob:getMaxHP() * (xi.wb.settings.phaseGates[phase] - 1) / 100))
                    xi.wb.boss.checkPhase(mob)
                    xi.wb.boss.onFight(mob, player)
                    advance(300)
                    xi.wb.boss.onFight(mob, player)
                end

                for color = 0, 3 do
                    xi.wb.combat.tryProc(mob, color, player, true)
                end

                xi.wb.combat.getWeakness()
                if def.onMobMobskillChoose then
                    def.onMobMobskillChoose(mob, player, 0)
                end

                if def.onMobSpellChoose then
                    def.onMobSpellChoose(mob, player, 0)
                end
            end)
            assert(ok, entry.key .. ': ' .. tostring(err))

            DespawnMob(mob:getID())
            SetServerVariable(xi.wb.var.STATUS, xi.wb.status.UP)
        end
    end)

    it('World Boss moves only take over for the world boss; other mobs keep the old script', function()
        for name in pairs(xi.wb.skills.defs) do
            local skill = xi.actions.mobskills[name]
            assert(skill and skill.onMobSkillCheck and skill.onMobWeaponSkill, name .. ' is not registered')
        end

        local player = fighter()
        local other  = player:getZone():insertDynamicEntity({
            objtype = xi.objType.MOB, name = 'WBTEST_Other', x = player:getXPos(), y = player:getYPos(), z = player:getZPos(),
            rotation = 0, groupId = 27102, groupZoneId = 0, minLevel = 1, maxLevel = 1, releaseIdOnDisappear = true,
        })
        other:spawn()
        assert(other:getLocalVar('WB_BOSS') == 0)
        -- Denounce: LD Odyssey's check (Bumba's fetters) still answers for a mob that isn't the world boss
        local fakeSkill = { getID = function() return 3608 end }
        assert(xi.actions.mobskills.denounce.onMobSkillCheck(player, other, fakeSkill) == 1, 'a non-boss mob used the World Boss Denounce check')
        other:setLocalVar('WB_BOSS', 1)
        assert(xi.actions.mobskills.denounce.onMobSkillCheck(player, other, fakeSkill) == 0, 'the world boss cannot use Denounce')
        DespawnMob(other:getID())
    end)

    it('plans slots the same way every time and never repeats a zone back to back', function()
        SetServerVariable(xi.wb.var.ANCHOR, 1700000000)

        local lastZone, lastBoss, seen, count = nil, nil, {}, 0
        for slot = 0, 80 do
            local point = xi.wb.planPoint(slot)
            assert(point == xi.wb.planPoint(slot), 'plan changed between calls')
            local zoneId = xi.wb.spawnPoints[point].zone
            assert(zoneId ~= lastZone, 'zone repeated at slot ' .. slot)
            lastZone = zoneId

            local bossIndex = xi.wb.planBoss(slot)
            assert(bossIndex == xi.wb.planBoss(slot), 'boss plan changed between calls')
            assert(bossIndex ~= lastBoss, 'boss repeated at slot ' .. slot)
            lastBoss = bossIndex
            if not seen[bossIndex] then
                seen[bossIndex], count = true, count + 1
            end
        end

        assert(count == 29, 'every ready boss should come up within 81 slots, saw ' .. count)
    end)

    it('starts by itself on a server that never ran it, but not after a GM stopped it', function()
        xi.wb.settings.autoStart = true
        SetServerVariable(xi.wb.var.ANCHOR, 0)
        SetServerVariable(xi.wb.var.DISABLED, 1)
        xi.wb.tick()
        assert(xi.wb.getAnchor() == 0, 'started although a GM stopped it')

        SetServerVariable(xi.wb.var.DISABLED, 0)
        xi.wb.tick()
        assert(xi.wb.getAnchor() == clock, 'did not start on its first run')
        assert(xi.wb.isEnabled(), 'not enabled after starting')
    end)

    it('runs fixed 48 hour slots from the anchor', function()
        SetServerVariable(xi.wb.var.ANCHOR, clock)
        assert(xi.wb.getSlot() == 0)
        advance(30 * 3600) -- killed at hour 30 ...
        assert(xi.wb.getSlot() == 0)
        assert(xi.wb.slotEnd(0) - GetSystemTime() == 18 * 3600, '... the next boss is 18 hours away')
        advance(18 * 3600)
        assert(xi.wb.getSlot() == 1)
    end)

    it('spawns without idle healing and restores HP, MP and phase after a crash', function()
        local mob = startBahamut()
        assert(mob:getMaxHP() == xi.wb.settings.bossHP, 'max HP ' .. mob:getMaxHP())
        assert(mob:getMaxMP() == xi.wb.settings.bossMP, 'max MP ' .. mob:getMaxMP())
        assert(mob:getMobMod(xi.mobMod.NO_REST) == 1, 'idle rest is on')
        assert(mob:getMobMod(xi.mobMod.NO_DESPAWN) == 1, 'roam despawn is on')

        mob:setHP(math.floor(mob:getMaxHP() * 0.4))
        xi.wb.boss.checkPhase(mob)
        assert(GetServerVariable(xi.wb.var.PHASE) == 2, 'expected phase 2 at 40%')
        xi.wb.boss.snapshot(mob)
        local hp = mob:getHP()

        -- Crash: the Lua state is gone and the mob with it
        DespawnMob(mob:getID())
        xi.wb.boss.resetRuntime()
        xi.test.world:skipTime(30)

        xi.wb.tick()
        local restored = xi.wb.boss.getMob()
        assert(restored, 'the boss was not restored')
        assert(restored:getHP() == hp, string.format('restored HP %d, expected %d', restored:getHP(), hp))
        assert(xi.wb.runtime.phase == 2, 'restored phase ' .. tostring(xi.wb.runtime.phase))
    end)

    it('builds weapon skill and spell resistance, decays it and keeps the floor', function()
        local mob = startBahamut()
        local combat = xi.wb.combat

        assert(combat.wsMultiplier(mob, 32) == 1, 'first use is full damage')
        assert(math.abs(combat.wsMultiplier(mob, 32) - 0.97) < 0.001, 'second use is 97%')
        assert(combat.wsMultiplier(mob, 33) == 1, 'a different WS is full damage')

        for _ = 1, 30 do
            combat.wsMultiplier(mob, 32)
        end

        assert(math.abs(combat.wsMultiplier(mob, 32) - 0.40) < 0.001, 'floor is 40%')

        local stacks = combat.getStacks('ws', 32)
        advance(xi.wb.settings.resistDecaySeconds * 3)
        assert(combat.getStacks('ws', 32) == stacks - 3, 'three stacks should decay')

        combat.tryProc(mob, xi.wb.color.YELLOW, nil, true)
        assert(combat.getStacks('ws', 32) == 0, 'a yellow proc clears weapon skill resistance')
    end)

    it('counts enfeeble stacks and a blue proc clears them', function()
        local mob = startBahamut()
        local key = xi.wb.combat.enfeebleKey(xi.effect.SLOW)
        assert(key, 'slow has no magic evasion mod')

        local base = mob:getMod(key)
        xi.wb.combat.addEnfeebleStack(mob, xi.effect.SLOW)
        xi.wb.combat.addEnfeebleStack(mob, xi.effect.SLOW)
        assert(GetServerVariable(xi.wb.var.ENF .. key) == 2, 'two slow stacks')
        assert(mob:getMod(key) == base + 2 * xi.wb.settings.enfeebleMevaStep, 'magic evasion did not rise')

        xi.wb.combat.tryProc(mob, xi.wb.color.BLUE, nil, true)
        assert(GetServerVariable(xi.wb.var.ENF .. key) == 0, 'blue proc kept the stacks')
        assert(mob:getMod(key) == base, 'blue proc kept the magic evasion')
    end)

    it('scores damage against max HP, only for the 99 path in range', function()
        local mob, _, player = startBahamut()

        local onePct = math.floor(mob:getMaxHP() / 100)
        xi.wb.points.damage(mob, onePct, player, xi.attackType.PHYSICAL)
        local rec = xi.wb.points.get(player)
        assert(rec and math.abs(rec.total - xi.wb.settings.pointsPerPercent) <= 1, 'expected ~1000 points, got ' .. tostring(rec and rec.total))

        player:setCharVar('LevelCap', 75)
        assert(xi.wb.points.add(player, 'damage', 500) == 0, '75 path scored')
        player:setCharVar('LevelCap', 99)

        local point = xi.wb.spawnPoints[VALKURM]
        player:setPos(point.x + 200, point.y, point.z)
        assert(xi.wb.points.add(player, 'damage', 500) == 0, 'scored out of range')
    end)

    it('a kill closes the slot, pays qualified players and starts the server bonus', function()
        xi.wb.settings.sourceCaps = {} -- these test payouts, not scoring caps
        xi.wb.settings.weeklyCap = 1000000
        xi.wb.settings.qualifySeconds = 0
        local mob, key, player = startBahamut()

        xi.wb.points.add(player, 'damage', 20000)
        xi.wb.boss.onDeath(mob, player, { isKiller = true })

        assert(xi.wb.getStatus() == xi.wb.status.KILLED, 'status is not killed')
        assert(GetServerVariable(xi.wb.rewards.resultVar(key)) == xi.wb.status.KILLED, 'no slot result')
        assert(player:getCharVar(xi.wb.rewards.VAR_PAID) == key, 'not marked paid')
        assert(player:getCharVar(xi.wb.rewards.VAR_CURRENCY) == 26000, 'balance ' .. player:getCharVar(xi.wb.rewards.VAR_CURRENCY)) -- 20,000 + Gold 30%
        -- Exactly one bonus runs, for 48 hours
        local active, running = xi.wb.rewards.activeKillBuff(), 0
        for key in pairs(xi.wb.killBuffs) do
            if xi.wb.rewards.killBonusMult(key) == 2 then
                running = running + 1
            end
        end

        assert(active and running == 1, 'expected exactly one bonus, got ' .. running)
        advance(xi.wb.settings.killBuffSeconds - 60)
        assert(xi.wb.rewards.killBonusMult(active) == 2, 'bonus ended before 48 hours')
        advance(120)
        assert(xi.wb.rewards.activeKillBuff() == nil, 'bonus outlived 48 hours')

        -- The next kill's bonus replaces it and is never the same one twice in a row
        for _ = 1, 10 do
            local before = xi.wb.rewards.startKillBuff(nil)
            local after  = xi.wb.rewards.startKillBuff(nil)
            assert(before ~= after, 'the same bonus twice in a row: ' .. after)
        end

        -- A second settle pays nothing more
        xi.wb.rewards.settle(player)
        assert(player:getCharVar(xi.wb.rewards.VAR_CURRENCY) == 26000, 'paid twice')
    end)

    it('an escaped boss still pays the currency its points earned, and the next boss spawns at once', function()
        xi.wb.settings.sourceCaps = {} -- these test payouts, not scoring caps
        xi.wb.settings.weeklyCap = 1000000
        xi.wb.settings.qualifySeconds = 0
        local _, key, player = startBahamut()

        xi.wb.points.add(player, 'damage', 5000)
        advance(xi.wb.settings.slotSeconds)
        xi.wb.tick() -- slot 0 ends: escape
        assert(GetServerVariable(xi.wb.rewards.resultVar(key)) == xi.wb.status.ESCAPED, 'not escaped')
        assert(player:getCharVar(xi.wb.rewards.VAR_CURRENCY) == 6000, 'balance ' .. player:getCharVar(xi.wb.rewards.VAR_CURRENCY)) -- 5,000 + Silver 20%

        touched[xi.wb.rewards.resultVar(xi.wb.slotStart(1))] = true
        local nextKey = xi.wb.slotStart(1)
        local point   = xi.wb.spawnPoints[xi.wb.planPoint(1)]
        if GetZone(point.zone) then
            assert(GetServerVariable(xi.wb.var.SLOT) == nextKey, 'slot 1 did not open')
        end
    end)

    it('real spells and weapon skills go through the resistance hooks and score points', function()
        local mob, _, player = startBahamut()

        -- Keep Bahamut still and quiet so the fight doesn't move or KO the test character
        player:setUnkillable(true)
        mob:setAutoAttackEnabled(false)
        mob:setMobAbilityEnabled(false)
        mob:setMagicCastingEnabled(false)
        mob:setMobMod(xi.mobMod.NO_MOVE, 1)
        player:setPos(mob:getXPos() + 2, mob:getYPos(), mob:getZPos())
        mob:delStatusEffect(xi.effect.STONESKIN)
        mob:delStatusEffect(xi.effect.PHALANX)
        mob:setMod(xi.mod.REGEN, 0)
        mob:setMod(xi.mod.MDEF, 0)
        local hpBefore = mob:getHP()

        player:changeJob(xi.job.BLM)
        player:setLevel(99)
        player:addSpell(xi.magic.spell.STONE_V)
        player:setMP(9999)
        player.actions:useSpell(mob, xi.magic.spell.STONE_V)
        for _ = 1, 6 do
            xi.test.world:skipTime(1)
        end

        assert(xi.wb.combat.getStacks('spell', xi.element.EARTH) >= 1, 'Stone did not add an earth stack')
        local rec = xi.wb.points.get(player)
        assert(mob:getHP() < hpBefore, 'Stone did no damage')
        assert(rec and rec.total + (rec.frac or 0) > 0, 'Stone damage scored no points')

        stub('xi.combat.physicalHitRate.getPhysicalHitRate', 1)
        player:changeJob(xi.job.DNC)
        player:setLevel(99)
        player:capAllSkills()
        player:addItem(xi.item.TERPSICHORE_99)
        player:equipItem(xi.item.TERPSICHORE_99, nil, xi.slot.MAIN)
        player:setTP(3000)
        local hpBeforeWs = mob:getHP()
        player.actions:engage(mob)
        player.actions:useWeaponskill(mob, xi.weaponskill.PYRRHIC_KLEOS)
        for _ = 1, 4 do
            xi.test.world:skipTime(1)
        end

        assert(xi.wb.combat.getStacks('ws', xi.weaponskill.PYRRHIC_KLEOS) >= 1, string.format('Pyrrhic Kleos did not add a weapon skill stack (hp %d -> %d, tp %d)', hpBeforeWs, mob:getHP(), player:getTP()))
    end)

    it('announces to players in every zone, once, and stores the announcement for other processes', function()
        local _, _, player = startBahamut()
        local seq = GetServerVariable(xi.wb.var.ANN_SEQ) -- a restore (as here) announces nothing
        assert(string.find(xi.wb.var.ANN_SEQ, '^WBTEST_'), 'tests are not using their own prefix')

        xi.wb.broadcast.announce(xi.wb.broadcast.kind.PHASE, BAHAMUT, VALKURM, 1)
        assert(GetServerVariable(xi.wb.var.ANN_SEQ) == seq + 1, 'sequence did not advance')
        assert(xi.wb.broadcast.seen == seq + 1, 'this process did not print it')

        xi.wb.broadcast.poll()
        assert(xi.wb.broadcast.seen == seq + 1, 'printed twice')
        assert(player, 'no player')
    end)

    it('Bloodlust adds attack per player KO, caps, and survives a crash', function()
        stub('xi.wb.hasModifier', function(key)
            return key == 'bloodlust'
        end)

        xi.wb.settings.bloodlustCap = 3
        local mob, _, player = startBahamut()
        xi.wb.points.add(player, 'damage', 100)
        local base = mob:getMod(xi.mod.ATTP)

        for _ = 1, 5 do
            xi.wb.combat.onPlayerKO(player)
        end

        assert(GetServerVariable(xi.wb.var.BLOODLUST) == 3, 'stacks ' .. GetServerVariable(xi.wb.var.BLOODLUST))
        assert(mob:getMod(xi.mod.ATTP) == base + 3, 'attack +' .. (mob:getMod(xi.mod.ATTP) - base))

        DespawnMob(mob:getID())
        xi.wb.boss.resetRuntime()
        xi.test.world:skipTime(30)
        xi.wb.tick()

        local restored = assert(xi.wb.boss.getMob(), 'not restored')
        assert(restored:getMod(xi.mod.ATTP) == base + 3, 'Bloodlust lost in the restore')
    end)

    it('Reflect casts an offensive spell back at the caster', function()
        stub('xi.wb.hasModifier', function(key)
            return key == 'reflect'
        end)

        xi.wb.settings.reflectPct = 100
        local mob, _, player = startBahamut()
        player:setUnkillable(true)
        mob:setAutoAttackEnabled(false)
        mob:setMobAbilityEnabled(false)
        mob:setMagicCastingEnabled(false) -- only a reflected cast can hurt the player
        mob:setMobMod(xi.mobMod.NO_MOVE, 1)
        player:setPos(mob:getXPos() + 2, mob:getYPos(), mob:getZPos())
        player:changeJob(xi.job.BLM)
        player:setLevel(99)
        player:addSpell(xi.magic.spell.STONE_V)
        player:setMP(9999)
        player:setHP(player:getMaxHP())

        player.actions:useSpell(mob, xi.magic.spell.STONE_V)
        for _ = 1, 12 do
            xi.test.world:skipTime(1)
        end

        assert(player:getHP() < player:getMaxHP(), 'Stone V was not cast back')
    end)

    it('leashes at 50 yalms from its spawn point and fights again once home', function()
        local mob, _, player = startBahamut()
        local spawn = mob:getSpawnPos()

        mob:updateEnmity(player)
        mob:setPos(spawn.x + 60, spawn.y, spawn.z)
        xi.wb.boss.onFight(mob, player)

        assert(xi.wb.boss.isLeashed(mob), 'did not leash at 60 yalms')
        assert(mob:getMobMod(xi.mobMod.NO_AGGRO) == 1, 'still aggressive while walking home')
        assert(#(mob:getEnmityList() or {}) == 0, 'kept hate after the leash')

        mob:setPos(spawn.x + 1, spawn.y, spawn.z)
        xi.wb.boss.checkReturn(mob)
        assert(not xi.wb.boss.isLeashed(mob), 'still leashed at home')
        assert(mob:getMobMod(xi.mobMod.NO_AGGRO) == 0, 'not aggressive again at home')

        mob:setPos(spawn.x + 30, spawn.y, spawn.z)
        xi.wb.boss.onFight(mob, player)
        assert(not xi.wb.boss.isLeashed(mob), 'leashed inside 50 yalms')
    end)

    it('the Mhaura NPC status text works with a boss up and after a kill', function()
        local mob, _, player = startBahamut()
        xi.wb.boss.snapshot(mob)

        local lines = xi.wb.statusLines(player)
        assert(#lines >= 2 and string.find(lines[1], 'Bahamut'), 'status: ' .. tostring(lines[1]))

        xi.wb.boss.onDeath(mob, player, { isKiller = true })
        lines = xi.wb.statusLines(player)
        assert(string.find(lines[1], 'defeated'), 'after kill: ' .. tostring(lines[1]))
    end)

    it('a player standing still for 5 minutes earns nothing until they move', function()
        local _, _, player = startBahamut()
        assert(xi.wb.points.add(player, 'damage', 100) == 100, 'first hit scored nothing')

        advance(xi.wb.settings.stillSeconds + 1)
        assert(xi.wb.points.add(player, 'damage', 100) == 0, 'scored while standing still')

        player:setPos(player:getXPos() + 5, player:getYPos(), player:getZPos())
        assert(xi.wb.points.add(player, 'damage', 100) == 100, 'no points after moving')
    end)

    it('Mark of the Hunt: moving passes, staying put sends the player home', function()
        local mob, _, player = startBahamut()
        xi.wb.points.add(player, 'damage', 100)
        local rec = xi.wb.points.get(player)

        xi.wb.watch.mark(mob, player)
        player:setPos(player:getXPos() + xi.wb.settings.markYalms + 1, player:getYPos(), player:getZPos())
        xi.wb.watch.resolveMarks(mob)
        assert(rec.marksPassed == 1, 'moving did not pass the mark')

        xi.wb.watch.mark(mob, player)
        advance(xi.wb.settings.markSeconds + 1)
        xi.wb.watch.resolveMarks(mob)
        assert(rec.marksFailed == 1, 'standing still did not fail the mark')

        local rows = xi.wb.watch.report()
        assert(#rows == 1 and rows[1].flagged, 'the GM report did not flag the failed mark')

        xi.wb.watch.taunt(mob)
        xi.wb.watch.markRandom(mob)
    end)

    it('has the Limbus augment bundles from the client and a bundle for every Limbus piece', function()
        for n = 472, 512 do
            assert(xi.data.augments.bundles[n], 'missing bundle ' .. n)
        end

        local count = 0
        for item, bundle in pairs(xi.wb.limbus.bundleByItem) do
            count = count + 1
            assert(xi.data.augments.bundles[bundle], string.format('item %d points at missing bundle %d', item, bundle))
        end

        assert(count == 127, 'expected 75 set pieces + 48 weapons (Auge, Daduchos, Telopanos) + 4 accessories, got ' .. count)
        assert(xi.data.augments.bundles[497][2][2][31] == 100, 'Auge Knuckles Attack at rank 30 should be 100')
    end)

    describe('the Mhaura NPC Furnace and shop', function()
        local NPC = 'DE_WB_Herald'
        -- Limbus items aren't in xi.item yet (LSB's enum predates the June 2025 update)
        local ITEM =
        {
            SHARD_OF_HOPE                = 10006,
            SHARD_OF_TRUST               = 10007,
            SHARD_OF_BRAVERY             = 10008,
            SHARD_OF_JUSTICE             = 10009,
            SHARD_OF_MERCY               = 10010,
            FISTFUL_OF_ALABASTER_MATTER  = 9999,
            FISTFUL_OF_MURKY_MATTER      = 10000,
            JEWEL_OF_DESTINY             = 10004,
            AUGE_SCINTISTONE             = 10023,
            ENVY_CIRCLET                 = 24240,
            JUSTICE_CROWN                = 24165,
            SKIA_KNUCKLES                = 21544,
            ARCTUS_KNUCKLES              = 21545,
            DADUCHOS_KNUCKLES            = 21548,
            AUGE_KNUCKLES                = 21547,
        }
        local player

        local function rank(itemId)
            local item = player:findItem(itemId)
            local ex   = item and item:getExData()
            return ex and ex.augmentKind == xi.augment.kind.BUNDLED and ex.rank or nil, ex and ex.augmentIndex
        end

        before_each(function()
            player = xi.test.world:spawnPlayer({ zone = xi.zone.MHAURA, job = xi.job.MNK, level = 99 })
            player:setCharVar('Ratio', 1)
        end)

        it('makes Jewels and Scintistones from Shards and Matter', function()
            player:addItem(ITEM.SHARD_OF_JUSTICE, 10)
            player:addItem(ITEM.FISTFUL_OF_ALABASTER_MATTER, 3)
            player:addItem(ITEM.FISTFUL_OF_MURKY_MATTER, 3)
            player.actions:tradeNpc(NPC, { { itemId = ITEM.SHARD_OF_JUSTICE, quantity = 10 }, { itemId = ITEM.FISTFUL_OF_ALABASTER_MATTER, quantity = 2 }, { itemId = ITEM.FISTFUL_OF_MURKY_MATTER, quantity = 2 } })
            xi.test.world:skipTime(1)
            assert(player:getItemCount(ITEM.JEWEL_OF_DESTINY) == 2, 'expected 2 Jewels of Destiny')
            assert(player:getItemCount(ITEM.SHARD_OF_JUSTICE) == 0, 'shards not taken')

            for _, shard in ipairs({ ITEM.SHARD_OF_HOPE, ITEM.SHARD_OF_TRUST, ITEM.SHARD_OF_BRAVERY, ITEM.SHARD_OF_JUSTICE, ITEM.SHARD_OF_MERCY }) do
                player:addItem(shard, 1)
            end

            player.actions:tradeNpc(NPC, { ITEM.SHARD_OF_HOPE, ITEM.SHARD_OF_TRUST, ITEM.SHARD_OF_BRAVERY, ITEM.SHARD_OF_JUSTICE, ITEM.SHARD_OF_MERCY, ITEM.FISTFUL_OF_ALABASTER_MATTER, ITEM.FISTFUL_OF_MURKY_MATTER })
            xi.test.world:skipTime(1)
            assert(player:getItemCount(ITEM.AUGE_SCINTISTONE) == 1, 'no Scintistone')
        end)

        it('purifies a cursed piece and raises it one rank per Jewel plus rank points', function()
            assert(xi.wb.furnace.rankCost(0, 30) == 629650, 'rank 0 -> 30 should cost 629,650 Units, got ' .. xi.wb.furnace.rankCost(0, 30))
            assert(xi.wb.furnace.rankCost(0, 3) == 4850, 'rank 0 -> 3 should cost 4,850')

            player:addItem(ITEM.ENVY_CIRCLET, 1)
            player:addItem(ITEM.JEWEL_OF_DESTINY, 4)
            player.actions:tradeNpc(NPC, { ITEM.ENVY_CIRCLET, ITEM.JEWEL_OF_DESTINY })
            xi.test.world:skipTime(1)

            local r, bundle = rank(ITEM.JUSTICE_CROWN)
            assert(r == 0 and bundle == 477, string.format('Justice Crown rank %s bundle %s', tostring(r), tostring(bundle)))

            -- not enough points: nothing happens, nothing is taken
            player:setCharVar(xi.wb.points.VAR_UNITS, 4849)
            player.actions:tradeNpc(NPC, { ITEM.JUSTICE_CROWN, { itemId = ITEM.JEWEL_OF_DESTINY, quantity = 3 } })
            xi.test.world:skipTime(1)
            assert(rank(ITEM.JUSTICE_CROWN) == 0, 'ranked up without the points')
            assert(player:getItemCount(ITEM.JEWEL_OF_DESTINY) == 3, 'jewels taken without the points')

            player:setCharVar(xi.wb.points.VAR_UNITS, 4850)
            player.actions:tradeNpc(NPC, { ITEM.JUSTICE_CROWN, { itemId = ITEM.JEWEL_OF_DESTINY, quantity = 3 } })
            xi.test.world:skipTime(1)
            assert(rank(ITEM.JUSTICE_CROWN) == 3, 'expected rank 3, got ' .. tostring(rank(ITEM.JUSTICE_CROWN)))
            assert(player:getItemCount(ITEM.JEWEL_OF_DESTINY) == 0, 'jewels not taken')
            assert(player:getCharVar(xi.wb.points.VAR_UNITS) == 0, 'rank Units not charged')
        end)

        it('awakens a Skia weapon and charges rank points per weapon rank', function()
            player:addItem(ITEM.SKIA_KNUCKLES, 1)
            player:addItem(ITEM.AUGE_SCINTISTONE, 3)
            player:setCharVar(xi.wb.points.VAR_UNITS, 2350) -- rank 0 -> 2 = 750 + 1,600

            player.actions:tradeNpc(NPC, { ITEM.SKIA_KNUCKLES, ITEM.AUGE_SCINTISTONE })
            xi.test.world:skipTime(1)
            local r, bundle = rank(ITEM.AUGE_KNUCKLES)
            assert(r == 0 and bundle == 497, string.format('Auge Knuckles rank %s bundle %s', tostring(r), tostring(bundle)))

            player.actions:tradeNpc(NPC, { ITEM.AUGE_KNUCKLES, { itemId = ITEM.AUGE_SCINTISTONE, quantity = 2 } })
            xi.test.world:skipTime(1)
            assert(rank(ITEM.AUGE_KNUCKLES) == 2, 'expected rank 2')
            assert(player:getCharVar(xi.wb.points.VAR_UNITS) == 0, 'weapon rank Units not charged')
        end)

        it('ranks the Furnace accessories with their Matter plus Units', function()
            local EARRING, RING = 26119, 26234
            assert(xi.wb.limbus.bundleByItem[EARRING] == 468 and xi.wb.limbus.bundleByItem[RING] == 469, 'accessory bundles missing')
            assert(xi.wb.furnace.matterFor[EARRING] == ITEM.FISTFUL_OF_ALABASTER_MATTER, 'earring should rank with Alabaster Matter')
            assert(xi.wb.furnace.matterFor[RING] == ITEM.FISTFUL_OF_MURKY_MATTER, 'ring should rank with Murky Matter')

            xi.wb.furnace.giveRanked(player, EARRING, 0)
            player:addItem(ITEM.FISTFUL_OF_ALABASTER_MATTER, 2)
            player:setCharVar(xi.wb.points.VAR_UNITS, 2350) -- rank 0 -> 2 = 750 + 1,600
            player.actions:tradeNpc(NPC, { EARRING, { itemId = ITEM.FISTFUL_OF_ALABASTER_MATTER, quantity = 2 } })
            xi.test.world:skipTime(1)

            assert(rank(EARRING) == 2, 'expected rank 2, got ' .. tostring(rank(EARRING)))
            assert(player:getItemCount(ITEM.FISTFUL_OF_ALABASTER_MATTER) == 0, 'Matter not taken')
            assert(player:getCharVar(xi.wb.points.VAR_UNITS) == 0, 'Units not charged')
        end)

        it('every menu fits the 150-byte chat packet and shows every item', function()
            player:setCharVar(xi.wb.rewards.VAR_CURRENCY, 9999999) -- the longest balance a player will see

            local function size(menu)
                local labels = {}
                for _, option in ipairs(menu.options) do
                    table.insert(labels, option[1])
                end

                return xi.wb.menuSize(menu.title, labels)
            end

            local function fits(menu, what)
                assert(size(menu) <= xi.wb.CHAT_MAX, string.format('%s is %d bytes: %s', what, size(menu), menu.title))
            end

            fits(xi.wb.npcMenu(player), 'NPC menu')
            fits(xi.wb.furnace.shopMenu(player), 'shop menu')

            for _, category in ipairs(xi.wb.furnace.shop) do
                local _, pages = xi.wb.furnace.categoryMenu(player, category, 1)
                local shown = 0
                for page = 1, pages do
                    local menu = xi.wb.furnace.categoryMenu(player, category, page)
                    fits(menu, category.name .. ' page ' .. page)
                    for _, option in ipairs(menu.options) do
                        if option[1] ~= 'Next' and option[1] ~= 'Back' then
                            shown = shown + 1
                        end
                    end
                end

                assert(shown == #category.items, string.format('%s shows %d of %d items', category.name, shown, #category.items))

                for _, entry in ipairs(category.items) do
                    fits(xi.wb.furnace.quantityMenu(player, category, entry, 1), entry.name .. ' quantity menu')
                end
            end

            local long = string.rep('word ', 70)
            for _, line in ipairs(xi.wb.splitText(long)) do
                assert(#line <= xi.wb.CHAT_MAX, 'split line too long: ' .. #line)
            end
        end)

        it('purifies the HQ synthesis weapons into their own tier on the same bundle', function()
            player:addItem(ITEM.ARCTUS_KNUCKLES, 1)
            player:addItem(ITEM.AUGE_SCINTISTONE, 1)
            player.actions:tradeNpc(NPC, { ITEM.ARCTUS_KNUCKLES, ITEM.AUGE_SCINTISTONE })
            xi.test.world:skipTime(1)
            local r, bundle = rank(ITEM.DADUCHOS_KNUCKLES)
            assert(r == 0 and bundle == 497, string.format('Daduchos Knuckles rank %s bundle %s', tostring(r), tostring(bundle)))
        end)

        it('points go straight into the shop balance as they are earned', function()
            local _, _, fighter = startBahamut()
            xi.wb.points.add(fighter, 'damage', 300)
            assert(xi.wb.furnace.balance(fighter) == 300, 'balance ' .. xi.wb.furnace.balance(fighter))
        end)

        it('banks points saved before banking existed (or before a restart), exactly once', function()
            player:setCharVar('[WB]Slot', 1793729435)
            player:setCharVar('[WB]Points', 3634)
            assert(xi.wb.furnace.balance(player) == 3634, 'balance ' .. xi.wb.furnace.balance(player))
            assert(xi.wb.furnace.balance(player) == 3634, 'banked twice')

            player:setCharVar('[WB]Points', 4000) -- 366 more saved since
            assert(xi.wb.furnace.balance(player) == 4000, 'new points not banked')
        end)

        it('sells materials and aurum tomes for points, only when affordable', function()
            player:setCharVar(xi.wb.rewards.VAR_CURRENCY, 50000 + 5 * xi.wb.furnace.shop[1].items[4].price)
            local shards = xi.wb.furnace.shop[1].items[4] -- Shard of Justice
            assert(xi.wb.furnace.buy(player, shards, 5), 'could not buy 5 Shards')
            assert(player:getItemCount(ITEM.SHARD_OF_JUSTICE) == 5, 'Shards not given')
            assert(player:getCharVar(xi.wb.rewards.VAR_CURRENCY) == 50000, 'wrong charge')

            local tome = xi.wb.furnace.shop[5].items[1]
            assert(xi.wb.furnace.buy(player, tome), 'could not buy a tome')
            assert(player:hasKeyItem(xi.keyItem.ALCHEMISTS_AURUM_TOME), 'no tome')
            assert(not xi.wb.furnace.buy(player, tome), 'sold the same tome twice')
            assert(not xi.wb.furnace.buy(player, xi.wb.furnace.shop[5].items[2]), 'sold a tome with no points')
            assert(player:getCharVar(xi.wb.rewards.VAR_CURRENCY) == 0, 'balance after the tome')
        end)
    end)

    it('mock fight: what each role earns from one kill', function()
        -- 18-player alliance, 25,000,000 HP boss, 6 hours of fighting; everyone keeps moving.
        --   DD     5,500 damage/min (8% of the boss), a job ability every 2 min, 2 procs, 6 enfeebles (4 strong)
        --   tank   1,500 damage/min, takes 3,000/min, the boss's target all fight, Provoke every 30 s
        --   healer heals 3,000 HP/min on fighters, 2 single-target buffs/min
        --   bard   1,000 damage/min, 2 songs every 2 min on 6 fighters, 10 enfeebles (Elegy, Lullaby)
        --   enfeebler (RDM) 800 damage/min, 1 enfeeble landed/min (alternating strong/normal), 1 buff every 2 min
        xi.wb.settings.qualifySeconds = 600
        local mob, _, dd = startBahamut()
        local s       = xi.wb.settings
        local point   = xi.wb.spawnPoints[VALKURM]
        local minutes = 360

        local roles = { dd = dd }
        for _, name in ipairs({ 'tank', 'healer', 'bard', 'enfeebler' }) do
            local p = xi.test.world:spawnPlayer({ zone = xi.zone.VALKURM_DUNES, job = xi.job.WAR, level = 99 })
            p:setCharVar('LevelCap', 99)
            p:setCharVar('Ratio', 1)
            roles[name] = p
        end

        local hp = xi.wb.points.hpPoints
        for minute = 1, minutes do
            advance(60)
            for i, name in ipairs({ 'dd', 'tank', 'healer', 'bard', 'enfeebler' }) do
                roles[name]:setPos(point.x + i + (minute % 2) * 4, point.y, point.z)
            end

            xi.wb.points.add(dd, 'damage', hp(5500))
            local gate = ({ [90] = 0.74, [180] = 0.49, [270] = 0.24, [330] = 0.09 })[minute]
            if gate then
                mob:setHP(math.floor(mob:getMaxHP() * gate))
                xi.wb.boss.checkPhase(mob)
            end

            if minute % 2 == 0 then
                xi.wb.points.ability(dd, 100 + (minute % 6))
            end

            xi.wb.points.add(roles.tank, 'damage', hp(1500))
            xi.wb.points.add(roles.tank, 'tank', hp(3000))
            for _ = 1, 6 do
                xi.wb.points.add(roles.tank, 'tank', s.tankTargetPoints)
            end

            xi.wb.points.ability(roles.tank, 35) -- Provoke (30 s throttle: once per tick here, twice a minute in play)
            advance(30)
            xi.wb.points.ability(roles.tank, 35)
            advance(-30)

            xi.wb.points.add(roles.healer, 'healing', hp(3000))
            xi.wb.points.add(roles.healer, 'support', 2 * s.supportPoints)

            xi.wb.points.add(roles.bard, 'damage', hp(1000))

            xi.wb.points.add(roles.enfeebler, 'damage', hp(800))
            xi.wb.points.add(roles.enfeebler, 'enfeeble', minute % 2 == 0 and s.enfeebleStrong or s.enfeeblePoints)
            if minute % 2 == 0 then
                xi.wb.points.add(roles.enfeebler, 'support', s.supportPoints)
            end
            if minute % 2 == 0 then
                xi.wb.points.add(roles.bard, 'support', 2 * 6 * s.supportPoints)
            end
        end

        for _ = 1, 2 do
            xi.wb.points.add(dd, 'proc', s.procPoints)
        end

        for i = 1, 6 do
            xi.wb.points.add(dd, 'enfeeble', i <= 4 and s.enfeebleStrong or s.enfeeblePoints)
        end

        for _ = 1, 10 do
            xi.wb.points.add(roles.bard, 'enfeeble', s.enfeeblePoints)
        end

        local earned = {}
        for name, p in pairs(roles) do
            earned[name] = xi.wb.points.get(p).total
        end

        xi.wb.boss.onDeath(mob, dd, { isKiller = true })

        local f = io.open('C:/Users/thoma/AppData/Local/Temp/claude/c--Server-LevelDown-LSB/fc9be650-a56a-44f3-b017-cc76f638f881/scratchpad/mock_fight.txt', 'w')
        for _, name in ipairs({ 'dd', 'tank', 'healer', 'bard', 'enfeebler' }) do
            local tier = xi.wb.rewards.tierFor(earned[name])
            local items, value = 0, 0
            for _, category in ipairs(xi.wb.furnace.shop) do
                for _, entry in ipairs(category.items) do
                    if entry.id then
                        local n = roles[name]:getItemCount(entry.id) + roles[name]:getCharVar('[WB]Held_' .. entry.id)
                        items = items + n
                        value = value + n * entry.price
                    end
                end
            end

            -- A full rank-30 set: 5 pieces x 31 Jewels (purify + 30 ranks) + each piece's Part/Core and uncommon materials
            local function price(id)
                for _, category in ipairs(xi.wb.furnace.shop) do
                    for _, entry in ipairs(category.items) do
                        if entry.id == id then
                            return entry.price
                        end
                    end
                end

                return 0
            end

            local jewel   = 5 * price(10009) + price(9999) + price(10000)
            local setCost = 5 * 31 * jewel + 4 * price(10018) + price(10022) + 7 * price(10011)
            local perKill = roles[name]:getCharVar(xi.wb.rewards.VAR_CURRENCY) + value
            local line = string.format('%s earned %d tier %s balance %d drops %d items worth %d | per kill %d | Jewel %d | set %d | kills %.1f | days %.0f\n',
                name, earned[name], tier and tier.name or 'none', roles[name]:getCharVar(xi.wb.rewards.VAR_CURRENCY), items, value,
                perKill, jewel, setCost, setCost / perKill, setCost / perKill * 2)
            if f then
                f:write(line)
            end
        end

        if f then
            f:close()
        end

        assert(dd:getCharVar(xi.wb.rewards.VAR_CURRENCY) > 0, 'nothing paid')
    end)

    it('weekly soft cap: full rate up to the cap, then the overflow rate, Units with every banked point', function()
        xi.wb.settings.sourceCaps = {}
        local _, _, player = startBahamut()
        local s = xi.wb.settings
        player:setCharVar(xi.wb.points.VAR_UNITS, 0)
        player:setCharVar(xi.wb.rewards.VAR_CURRENCY, 0)
        player:setCharVar(xi.wb.points.VAR_WEEK_PTS, 0)

        assert(xi.wb.points.add(player, 'damage', s.weeklyCap - 1000) == s.weeklyCap - 1000, 'under the cap should be full rate')
        assert(xi.wb.points.weekFactor(player:getID()) == 1)
        local got = xi.wb.points.add(player, 'damage', 5000) -- 1,000 at full rate, 4,000 at the overflow rate
        assert(got == 1000 + 4000 * s.weeklyOverflowPct / 100, 'over the cap scored ' .. got)
        assert(xi.wb.points.weekFactor(player:getID()) == s.weeklyOverflowPct / 100, 'drops not slowed past the cap')

        xi.wb.points.bank(player)
        local balance = player:getCharVar(xi.wb.rewards.VAR_CURRENCY)
        assert(balance == got + s.weeklyCap - 1000, 'balance ' .. balance)
        assert(player:getCharVar(xi.wb.points.VAR_UNITS) == balance * s.unitsPerPoint, 'Units ' .. player:getCharVar(xi.wb.points.VAR_UNITS))

        -- a new week starts at full rate again
        advance(7 * 86400)
        player:setPos(player:getXPos() + 5, player:getYPos(), player:getZPos())
        assert(xi.wb.points.add(player, 'damage', 1000) == 1000, 'the new week is still capped')
    end)

    it('mock week: a casual player and an every-kill player', function()
        -- Same DD model as the mock fight (5,500 damage a minute on a 25M boss).
        --   casual: 1 hour a day, 5 days; sees 3 phase gates, qualifies for 3 kills
        --   every-kill: the whole 6 hours of each of 3.5 bosses a week (21 hours), sees every gate (14) and 3 kills
        xi.wb.settings.qualifySeconds = 600
        local mob   = startBahamut()
        local point = xi.wb.spawnPoints[VALKURM]
        local hp    = xi.wb.points.hpPoints

        local function price(id)
            for _, category in ipairs(xi.wb.furnace.shop) do
                for _, entry in ipairs(category.items) do
                    if entry.id == id then
                        return entry.price
                    end
                end
            end

            return 0
        end

        local function newPlayer()
            local p = xi.test.world:spawnPlayer({ zone = xi.zone.VALKURM_DUNES, job = xi.job.WAR, level = 99 })
            p:setCharVar('LevelCap', 99)
            p:setCharVar('Ratio', 1)
            p:setCharVar(xi.wb.points.VAR_UNITS, 0)
            p:setCharVar(xi.wb.points.VAR_WEEK_PTS, 0)
            p:setCharVar(xi.wb.rewards.VAR_CURRENCY, 0)
            return p
        end

        local function itemsWorth(p)
            local value = 0
            for _, category in ipairs(xi.wb.furnace.shop) do
                for _, entry in ipairs(category.items) do
                    if entry.id then
                        value = value + (p:getItemCount(entry.id) + p:getCharVar('[WB]Held_' .. entry.id)) * entry.price
                    end
                end
            end

            return value
        end

        local function week(p, hours, gates, kills)
            local minutes = hours * 60
            local gateEvery = math.floor(minutes / math.max(1, gates))
            for minute = 1, minutes do
                advance(60)
                p:setPos(point.x + 2 + (minute % 2) * 4, point.y, point.z)
                xi.wb.points.add(p, 'damage', hp(5500))
                if minute % 2 == 0 then
                    xi.wb.points.ability(p, 100 + (minute % 6))
                end

                if gates > 0 and minute % gateEvery == 0 then
                    xi.wb.drops.onPhase(mob)
                end
            end

            for _ = 1, kills do
                xi.wb.drops.onKill(p:getID(), xi.wb.rewards.tierFor(xi.wb.points.get(p).total))
            end

            xi.wb.points.bank(p)
            return p:getCharVar(xi.wb.rewards.VAR_CURRENCY), p:getCharVar(xi.wb.points.VAR_UNITS), itemsWorth(p)
        end

        -- The retail path: base-piece materials (sql/limbus_recipes.sql, 4,000-10,000, average 5,600) + 1 Jewel to purify,
        -- then 1 Jewel and the Units table per rank
        local jewel   = 5 * price(10009) + price(9999) + price(10000)
        local piece0  = 5600 + jewel
        local augment = 30 * jewel
        local units30 = xi.wb.furnace.rankCost(0, 30)

        local f = io.open('C:/Users/thoma/AppData/Local/Temp/claude/c--Server-LevelDown-LSB/fc9be650-a56a-44f3-b017-cc76f638f881/scratchpad/mock_week.txt', 'w')
        local function report(name, pts, units, items)
            local value = pts + items
            local line  = string.format('%s: %d points + drops worth %d = %d a week, %d Units | Jewel %d | piece rank 0 = %d (%.1f wk) | ranks 1-30 = %d + %d Units (%.1f wk) | full set %.1f weeks\n',
                name, pts, items, value, units, jewel, piece0, piece0 / value, augment, units30,
                math.max(augment / value, units30 / math.max(1, units)),
                math.max(5 * (piece0 + augment) / value, 5 * units30 / math.max(1, units)))
            if f then
                f:write(line)
            end
        end

        local casual = newPlayer()
        report('casual', week(casual, 5, 3, 3))

        local dedicated = newPlayer()
        advance(7 * 86400) -- its own week
        report('every-kill', week(dedicated, 21, 14, 3))

        if f then
            f:close()
        end

        assert(casual:getCharVar(xi.wb.points.VAR_UNITS) > 0, 'no Units earned')
    end)

    describe('direct drops', function()
        local function rewardCount(player)
            local n = 0
            for _, itemId in ipairs(xi.wb.drops.allItems()) do
                n = n + player:getItemCount(itemId)
            end

            return n
        end

        it('a weakness proc gives the triggering player a reward', function()
            local mob, _, player = startBahamut()
            xi.wb.points.add(player, 'damage', 10)
            xi.wb.combat.tryProc(mob, xi.wb.color.RED, player, true)
            assert(rewardCount(player) == 1 or rewardCount(player) == 2, 'proc reward count ' .. rewardCount(player))
        end)

        it('a phase gate gives every fighting player in range a reward', function()
            local mob, _, player = startBahamut()
            xi.wb.points.add(player, 'damage', 10)
            mob:setHP(math.floor(mob:getMaxHP() * 0.7))
            xi.wb.boss.checkPhase(mob)
            assert(rewardCount(player) >= 1, 'no phase gate reward')
        end)

        it('points milestones pay once per fight, even after a crash', function()
            xi.wb.settings.sourceCaps = {}
            local _, _, player = startBahamut()
            xi.wb.points.add(player, 'damage', 5100)
            local afterFirst = rewardCount(player)
            assert(afterFirst >= 3, 'the 5,000 milestone gave ' .. afterFirst)

            -- crash: memory lost, char vars kept
            xi.wb.points.flush()
            xi.wb.runtime.points = {}
            xi.wb.points.add(player, 'damage', 10)
            assert(rewardCount(player) == afterFirst, 'milestone paid twice')

            xi.wb.points.add(player, 'damage', 5000)
            assert(rewardCount(player) == afterFirst + 1, 'the 10,000 milestone should add 1 uncommon item')
        end)

        it('lifetime damage pays a rare every 2.5M damage', function()
            local mob, _, player = startBahamut()
            xi.wb.points.damage(mob, 5100000, player, xi.attackType.PHYSICAL)
            local rares = 0
            for _, itemId in ipairs(xi.wb.drops.settings.pools.rare) do
                rares = rares + player:getItemCount(itemId)
            end

            assert(rares >= 1, 'no rare for 5M damage')
            assert(player:getCharVar('[WB]LifeDmgPaid') == 1, 'damage milestone not saved')
        end)

        it('holds rewards it cannot hand over, until the player talks to the NPC', function()
            local _, _, player = startBahamut()
            local id = player:getID()
            -- as if the player were nowhere to hand it to: the reward can only be held
            stub('GetPlayerByID', function()
                return nil
            end)

            xi.wb.drops.give(id, 10006, 3)
            assert(player:getCharVar('[WB]Held_10006') == 3 and player:getItemCount(10006) == 0, 'not held')

            xi.wb.drops.deliverHeld(player)
            assert(player:getItemCount(10006) == 3 and player:getCharVar('[WB]Held_10006') == 0, 'not delivered')
        end)

        it('a kill gives tier rolls on top of the points', function()
            xi.wb.settings.sourceCaps = {}
            xi.wb.settings.qualifySeconds = 0
            xi.wb.drops.settings.pointsMilestones = {}
            local mob, _, player = startBahamut()
            xi.wb.points.add(player, 'damage', 12000) -- Gold
            xi.wb.boss.onDeath(mob, player, { isKiller = true })

            -- Participant 1 common + Bronze 1 common + Silver 1 uncommon + Gold 50% rare = 3 or 4 drops
            local n = rewardCount(player)
            assert(n >= 3, 'kill tier rolls gave ' .. n)
        end)
    end)

    it('a player who was offline is paid on the next login', function()
        xi.wb.settings.sourceCaps = {} -- these test payouts, not scoring caps
        xi.wb.settings.weeklyCap = 1000000
        xi.wb.settings.qualifySeconds = 0
        local _, key, player = startBahamut()

        xi.wb.points.add(player, 'damage', 5000)
        xi.wb.points.flush()
        xi.wb.runtime.points = {} -- as if they were lost to a crash before the slot closed

        xi.wb.rewards.closeSlot(key, xi.wb.status.ESCAPED)
        assert(player:getCharVar(xi.wb.rewards.VAR_CURRENCY) == 5000, 'earned points should already be in the balance') -- banked on save


        xi.wb.rewards.settle(player)
        assert(player:getCharVar(xi.wb.rewards.VAR_CURRENCY) == 6000, 'tier bonus not paid on login')
    end)
end)
