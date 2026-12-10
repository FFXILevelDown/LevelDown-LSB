if os.getenv('XI_RUN_JOBSIM') ~= '1' then
    return
end

-- LD Carbuncle against the Prim Pika (Lv88, Dangruf Wadi) the retail CombatParity logs have:
-- retail non-crit swings 174-265 (avg ~222), Poison Nails 804, Meteorite 1,194-1,272, Holy Mist 1,443 (iLv 99 SMN)
describe('carbuncle vs retail', function()
    it('Prim Pika Lv88', function()
        local out    = {}
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.DANGRUF_WADI, job = xi.job.SMN, level = 99 })
        player:setCharVar('Ratio', 3)
        player:setCharVar('LevelCap', 99)
        player:setSkillLevel(xi.skill.SUMMONING_MAGIC, player:getMaxSkillLevel(99, xi.job.SMN, xi.skill.SUMMONING_MAGIC) * 10)
        player:addMod(xi.mod.HP, 1000000)
        player:addMod(xi.mod.MP, 5000)
        player:setHP(player:getMaxHP())
        player:setMP(player:getMaxMP())

        local mob = player.entities:moveTo('Prim_Pika')
        for _, other in ipairs(player:getZone():getMobs()) do
            if other:getID() ~= mob:getID() and other:isSpawned() then
                DespawnMob(other:getID())
            end
        end

        mob:respawn()
        mob:setMobLevel(88)
        mob:setAutoAttackEnabled(false)
        mob:setMobAbilityEnabled(false)
        mob:setMagicCastingEnabled(false)
        mob:setMobMod(xi.mobMod.NO_MOVE, 1)
        mob:setMaxHP(50000000)
        mob:setHP(mob:getMaxHP())
        player.entities:moveTo(mob:getID())
        player:lookAt(mob:getPos())

        local swings, abilities = {}, {}
        local current = nil
        local clock = 0
        mob:addListener('TAKE_DAMAGE', 'PROBE', function(_, amount, attacker, attackType)
            table.insert(out, string.format('  t%d dmg %d from %s type %d during %s', clock, amount, attacker and attacker:getName() or '?', attackType, current or 'melee'))
            if attacker and attacker:isPet() then
                if current then
                    abilities[current] = (abilities[current] or 0) + amount
                else
                    table.insert(swings, amount)
                end
            end
        end)

        player:addSpell(xi.magic.spell.CARBUNCLE)
        player.actions:useSpell(player, xi.magic.spell.CARBUNCLE)
        xi.test.world:skipTime(8)
        local pet = player:getPet()
        assert(pet, 'no Carbuncle')
        table.insert(out, string.format('Carbuncle lv %d ACC %d ATT %d wpn %d | Pika lv %d DEF %d EVA %d VIT %d',
            pet:getMainLvl(), pet:getACC(), pet:getStat(xi.mod.ATT), pet:getWeaponDmg(), mob:getMainLvl(), mob:getStat(xi.mod.DEF), mob:getEVA(), mob:getStat(xi.mod.VIT)))

        player.actions:useAbility(mob, xi.jobAbility.ASSAULT)
        for _ = 1, 30 do
            player:setMP(player:getMaxMP())
            xi.test.world:skipTime(1)
            clock = clock + 1
        end

        table.insert(out, 'pet engaged ' .. tostring(pet:isEngaged()) .. ' dist ' .. string.format('%.1f', pet:checkDistance(mob)))

        for _, pact in ipairs({ 'POISON_NAILS', 'METEORITE', 'HOLY_MIST' }) do
            for _ = 1, 3 do
                player:resetRecasts()
                current = pact
                player.packets:clear()
                local mp = player:getMP()
                player.actions:useAbility(mob, xi.jobAbility[pact])
                local ids = {}
                for _, packet in ipairs(player.packets:getIncoming()) do
                    if packet.type == 0x029 then
                        table.insert(ids, packet.data[0x18] + packet.data[0x19] * 0x100)
                    end
                end

                xi.test.world:skipTime(4)
                clock = clock + 4
                table.insert(out, string.format('%s: mp used %d, msgs %s', pact, mp - player:getMP(), table.concat(ids, ',')))
                current = nil
                xi.test.world:skipTime(2)
            end
        end

        table.sort(swings)
        local sum = 0
        for _, v in ipairs(swings) do
            sum = sum + v
        end

        table.insert(out, string.format('swings landed %d, avg %d, min %d, max %d', #swings, #swings > 0 and math.floor(sum / #swings) or 0, swings[1] or 0, swings[#swings] or 0))
        for pact, total in pairs(abilities) do
            table.insert(out, string.format('%s total over 3 uses %d (avg %d)', pact, total, math.floor(total / 3)))
        end

        local f = io.open('log/ld_carbuncle_vs_retail.txt', 'w')
        f:write(table.concat(out, '\n'))
        f:close()
    end)
end)
