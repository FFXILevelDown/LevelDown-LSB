if os.getenv('XI_RUN_JOBSIM') ~= '1' then
    return
end

-- LD jug pets against the same Dynamis - Jeuno [D] mobs as a retail BST(119) capture (2020-03-28,
-- Windower capture "Dynamis [D] - Jeuno (Wave 2 Farm) BST(119)", read with CombatParity pet_captures.py). Retail levels
-- from bg-wiki: Leaders 129, Regiment 134, Commanders 137 (LD's data has all of them at 137):
--   Vivacious Vickie vs Berserker Leader (17994049): 31 swings, 100% hit, non-crit 73-125 (avg 108), Sweeping Gouge 2,459
--   Vivacious Vickie vs Vandal Commander (17994371): 191 swings, 18% hit, non-crit 49-123 (avg 92), Sweeping Gouge x39 avg 654 [297-1,244]
--   Blackbeard Randy vs Regiment Arcanomancer (17994251): 12 swings, 100% hit, non-crit 177-264 (avg 216), Razor Fang 3,984-4,740
local cases =
{
    { pet = 'Vickie', broth = 17919, group = 18, level = 129, ready = 'SWEEPING_GOUGE' }, -- Berserker Leader (retail Lv129)
    { pet = 'VickieCmdr', broth = 17919, group = 53, level = 137, ready = 'SWEEPING_GOUGE' }, -- Vandal Commander (Lv137)
    { pet = 'Randy',  broth = 17920, group = 37, level = 134, ready = 'RAZOR_FANG' },     -- Regiment Arcanomancer (retail Lv134)
}

describe('jug vs retail', function()
    for _, case in ipairs(cases) do
        it(case.pet, function()
            local out    = {}
            -- LD runs Dynamis [D] as an instance, which a test client can't enter (no packets reach it after the
            -- zone-in), so the mob is spawned in Sih Gates from its real Dynamis - Jeuno [D] mob group instead
            local player = xi.test.world:spawnPlayer({ zone = xi.zone.SIH_GATES, job = xi.job.BST, level = 99 })
            player:setCharVar('Ratio', 3)
            player:setCharVar('LevelCap', 99)
            player:addMod(xi.mod.SUPERIOR_LEVEL, 5)

            player:addMod(xi.mod.HP, 1000000)
            player:setHP(player:getMaxHP())
            player:addItem(21751)
            player:equipItem(21751, nil, xi.slot.MAIN) -- Aymur 119 III: i119 jug level cap, Pet: TP Bonus +1000
            player:addMod(xi.mod.PET_TP_BONUS, tonumber(os.getenv('XI_PET_TP') or '700')) -- Nukumi Manoplas +3
            player:addItem(case.broth, 10)
            player:equipItem(case.broth, nil, xi.slot.AMMO)

            for _, other in ipairs(player:getZone():getMobs()) do
                if other:isSpawned() then
                    DespawnMob(other:getID())
                end
            end

            local raw = player:getZone():insertDynamicEntity({
                objtype     = xi.objType.MOB,
                name        = 'JugProbe_' .. case.pet,
                x           = player:getXPos() + 2,
                y           = player:getYPos(),
                z           = player:getZPos(),
                rotation    = 0,
                groupId     = case.group,
                groupZoneId = xi.zone.DYNAMIS_JEUNO_D,
                minLevel    = case.level,
                maxLevel    = case.level,
            })
            assert(raw, 'dynamic mob not created')
            raw:setSpawn(player:getXPos() + 2, player:getYPos(), player:getZPos(), 0)
            raw:setMobMod(xi.mobMod.NO_DESPAWN, 1)
            raw:spawn()
            xi.test.world:skipTime(1)

            local mob = player.entities:get(raw)
            mob:setAutoAttackEnabled(false)
            mob:setMobAbilityEnabled(false)
            mob:setMagicCastingEnabled(false)
            mob:setMobMod(xi.mobMod.NO_MOVE, 1)
            mob:setMaxHP(50000000)
            mob:setHP(mob:getMaxHP())
            player:lookAt(mob:getPos())

            player.packets:clear()
            player.actions:useAbility(player, xi.jobAbility.CALL_BEAST)
            xi.test.world:skipTime(5)
            local pet = player:getPet()
            if not pet then
                local ids = {}
                for _, packet in ipairs(player.packets:getIncoming()) do
                    if packet.type == 0x029 then
                        table.insert(ids, packet.data[0x18] + packet.data[0x19] * 0x100)
                    else
                        table.insert(ids, string.format('0x%03X', packet.type))
                    end
                end

                table.insert(ids, 'hasPet ' .. tostring(player:hasPet()) .. ' recast ' .. tostring(player:hasRecast(xi.recast.ABILITY, 104)))

                assert(false, string.format('no jug pet: main %d ammo %d job %d lvl %d msgs %s', player:getEquipID(xi.slot.MAIN),
                    player:getEquipID(xi.slot.AMMO), player:getMainJob(), player:getMainLvl(), table.concat(ids, ',')))
            end
            -- an i119 pet set's Pet: Accuracy/Attack, added the way gear's pet mods land (on the pet)
            local petGear = tonumber(os.getenv('XI_PET_GEAR') or '300')
            pet:addMod(xi.mod.ACC, petGear)
            pet:addMod(xi.mod.ATT, petGear)
            table.insert(out, string.format('%s lv %d ACC %d ATT %d wpn %d | %s lv %d DEF %d EVA %d',
                pet:getName(), pet:getMainLvl(), pet:getACC(), pet:getStat(xi.mod.ATT), pet:getWeaponDmg(),
                mob:getName(), mob:getMainLvl(), mob:getStat(xi.mod.DEF), mob:getEVA()))

            local hits, readyHits = {}, {}
            local inReady = 0
            mob:addListener('TAKE_DAMAGE', 'PROBE', function(_, amount, attacker)
                if attacker and attacker:getID() == pet:getID() then
                    if inReady > 0 then
                        table.insert(readyHits, amount)
                        inReady = 0
                    else
                        table.insert(hits, amount)
                    end
                end
            end)

            pet:addListener('WEAPONSKILL_STATE_ENTER', 'PROBE_WS', function()
                table.insert(out, '  pet mobskill state entered')
            end)

            local swings, misses = 0, 0
            local readyMsgs = {}
            pet:addListener('MELEE_SWING_HIT', 'PROBE_HIT', function()
                swings = swings + 1
            end)
            pet:addListener('MELEE_SWING_MISS', 'PROBE_MISS', function()
                swings = swings + 1
                misses = misses + 1
            end)

            player.actions:useAbility(mob, xi.jobAbility.FIGHT)
            for t = 1, 180 do
                xi.test.world:skipTime(1)
                if t % 30 == 0 then
                    player:resetRecast(xi.recast.ABILITY, 102) -- Ready charges
                    player.packets:clear()
                    player.actions:useAbility(mob, xi.jobAbility[case.ready])
                    for _, packet in ipairs(player.packets:getIncoming()) do
                        if packet.type == 0x029 then
                            readyMsgs[packet.data[0x18] + packet.data[0x19] * 0x100] = true
                        end
                    end

                    inReady = 3
                    table.insert(out, string.format('  t%d ready sent: pet tp %d engaged %s dist %.1f recast102 %s', t, pet:getTP(), tostring(pet:isEngaged()), pet:checkDistance(mob), tostring(player:hasRecast(xi.recast.ABILITY, 102))))
                elseif inReady > 0 then
                    inReady = inReady - 1
                end
            end

            local function summary(list)
                table.sort(list)
                local sum = 0
                for _, v in ipairs(list) do
                    sum = sum + v
                end

                return string.format('%d, avg %d [%d-%d]', #list, #list > 0 and math.floor(sum / #list) or 0, list[1] or 0, list[#list] or 0)
            end

            table.insert(out, string.format('swings %d, hit %d%%, melee hits %s', swings, swings > 0 and math.floor((swings - misses) * 100 / swings) or 0, summary(hits)))
            local msgList = {}
            for id in pairs(readyMsgs) do
                table.insert(msgList, id)
            end

            table.insert(out, case.ready .. ' ' .. summary(readyHits) .. ' | refusal msgs ' .. table.concat(msgList, ','))

            local f = io.open('log/ld_jug_vs_retail_' .. case.pet .. '.txt', 'w')
            f:write(table.concat(out, '\n'))
            f:close()
        end)
    end
end)
