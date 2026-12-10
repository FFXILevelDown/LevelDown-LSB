if os.getenv('XI_RUN_JOBSIM') ~= '1' then
    return
end

-- One pet against the Lv125 sim mob: its stats, and every hit it lands, second by second
describe('pet probe', function()
    it(os.getenv('XI_PET') or 'SMN', function()
        local kind   = os.getenv('XI_PET') or 'SMN'
        local out    = {}
        local jobs   = { SMN = xi.job.SMN, BST = xi.job.BST, PUP = xi.job.PUP }
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.SIH_GATES, job = jobs[kind], level = 99 })
        player:setCharVar('Ratio', 3)
        player:setCharVar('LevelCap', 99)
        player:setSkillLevel(xi.skill.SUMMONING_MAGIC, player:getMaxSkillLevel(99, jobs[kind], xi.skill.SUMMONING_MAGIC) * 10)
        for skill = xi.skill.AUTOMATON_MELEE, xi.skill.AUTOMATON_MAGIC do
            player:setSkillLevel(skill, 9990) -- capped by the frame
        end

        player:addMod(xi.mod.SUPERIOR_LEVEL, 5)
        player:addMod(xi.mod.HP, 1000000)
        player:addMod(xi.mod.MP, 5000)
        player:setHP(player:getMaxHP())
        player:setMP(player:getMaxMP())

        local mob = player.entities:moveTo('Burrowing_Chapuli')
        for _, other in ipairs(player:getZone():getMobs()) do
            if other:getID() ~= mob:getID() and other:isSpawned() then
                DespawnMob(other:getID())
            end
        end

        mob:respawn()
        mob:setMobLevel(125)
        mob:setAutoAttackEnabled(false)
        mob:setMobAbilityEnabled(false)
        mob:setMagicCastingEnabled(false)
        mob:setMobMod(xi.mobMod.NO_MOVE, 1)
        mob:setMaxHP(50000000)
        mob:setHP(mob:getMaxHP())
        player.entities:moveTo(mob:getID())
        player:lookAt(mob:getPos())

        mob:addListener('TAKE_DAMAGE', 'PROBE', function(_, amount, attacker, attackType)
            table.insert(out, string.format('  hit %d from %s type %d', amount, attacker and attacker:getName() or '?', attackType))
        end)

        if kind == 'SMN' then
            local added = player:addItem(21394)
            player:equipItem(21394, nil, xi.slot.AMMO) -- Sancus Sachet
            table.insert(out, string.format('sachet added %s has %s', tostring(added), tostring(player:hasItem(21394))))
            player:addSpell(xi.magic.spell.RAMUH)
            player.actions:useSpell(player, xi.magic.spell.RAMUH)
        elseif kind == 'BST' then
            player:addItem(21752)
            player:equipItem(21752, nil, xi.slot.MAIN) -- Farsha i119 (jug level cap)
            local broth = tonumber(os.getenv('XI_BROTH') or '21467')
            player:addItem(broth, 10)
            player:equipItem(broth, nil, xi.slot.AMMO) -- Vivacious Gaston by default
            player.actions:useAbility(player, xi.jobAbility.CALL_BEAST)
        else
            player:addItem(21456)
            player:equipItem(21456, nil, xi.slot.RANGED) -- Animator P
            player.actions:useAbility(player, xi.jobAbility.ACTIVATE)
        end

        table.insert(out, string.format('equip ammo %d ranged %d main %d | mods avatarLv %d automatonLv %d | autoSkill %d',
            player:getEquipID(xi.slot.AMMO), player:getEquipID(xi.slot.RANGED), player:getEquipID(xi.slot.MAIN),
            player:getMod(xi.mod.AVATAR_LVL_BONUS), player:getMod(xi.mod.AUTOMATON_LVL_BONUS), player:getSkillLevel(xi.skill.AUTOMATON_MELEE)))
        xi.test.world:skipTime(8)
        local pet = player:getPet()
        assert(pet, 'no pet')
        table.insert(out, string.format('%s %s lv %d hp %d ACC %d ATT %d DEF %d EVA %d | mob DEF %d EVA %d',
            kind, pet:getName(), pet:getMainLvl(), pet:getMaxHP(), pet:getACC(), pet:getStat(xi.mod.ATT), pet:getStat(xi.mod.DEF), pet:getEVA(), mob:getStat(xi.mod.DEF), mob:getEVA()))

        local assault = { SMN = xi.jobAbility.ASSAULT, BST = xi.jobAbility.FIGHT, PUP = xi.jobAbility.DEPLOY }
        player.actions:useAbility(mob, assault[kind])
        for t = 1, 40 do
            xi.test.world:skipTime(1)
            if (t == 5 or t == 25) and kind == 'SMN' then
                player.packets:clear()
                player.actions:useAbility(mob, xi.jobAbility.VOLT_STRIKE)
                local ids = {}
                for _, packet in ipairs(player.packets:getIncoming()) do
                    if packet.type == 0x029 then
                        table.insert(ids, packet.data[0x18] + packet.data[0x19] * 0x100)
                    end
                end

                table.insert(out, 't' .. t .. ' volt strike, msgs ' .. table.concat(ids, ',') .. ' mp ' .. player:getMP() .. ' recastBP ' .. tostring(player:hasRecast(xi.recast.ABILITY, 173)))
            elseif t == 5 and kind == 'BST' then
                player.actions:useAbility(mob, xi.jobAbility.SIC)
                table.insert(out, 't5 sic, pet tp ' .. pet:getTP())
            end

            if t % 10 == 0 then
                table.insert(out, string.format('t%d pet engaged %s tp %d dist %.1f', t, tostring(pet:isEngaged()), pet:getTP(), pet:checkDistance(mob)))
            end
        end

        local f = io.open('log/ld_pet_probe_' .. kind .. '.txt', 'w')
        f:write(table.concat(out, '\n'))
        f:close()
    end)
end)
