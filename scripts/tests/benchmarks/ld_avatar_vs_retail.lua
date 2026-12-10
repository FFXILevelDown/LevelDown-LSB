if os.getenv('XI_RUN_JOBSIM') ~= '1' then
    return
end

-- LD avatars against the same Dynamis - San d'Oria [D] mobs as a retail SMN in the 2022-02-15 capture
-- "Dynamis [D] - Sandy (W1 Boss) + (W2 NM) (PUP,COR,SMN)" (party member's pets, read with CombatParity pet_captures.py):
--   Garuda vs Overseer's Tombstone: Wind Blade x23, avg 11,413 [5,985-15,713]
--   Shiva vs Warlock Commander: 125 swings, 26% hit, non-crit 0-117 (avg 72); Heavenly Strike x6, avg 6,320 [2,934-10,655]
-- The retail SMN's gear is unknown; XI_AVATAR_GEAR (default 300) is added to the avatar's ACC/ATT/MACC and half to MAB,
-- XI_BP_DAMAGE (default 50) to the summoner's Blood Pact damage.
local ffi = require('ffi')
pcall(ffi.cdef, [[
    typedef struct {
        uint16_t id : 9;
        uint16_t size : 7;
        uint16_t sync;
    } GP_CLI_HEADER_LDPROBE;

    typedef struct {
        GP_CLI_HEADER_LDPROBE header;
        uint8_t  Kind;
        uint8_t  Param1;
        uint16_t Param2;
        uint32_t Param3;
    } GP_CLI_COMMAND_MERITS_LDPROBE;
]])

-- Wind Blade and Heavenly Strike are merit Blood Pacts: raise them the way the client does (merit menu, in a Mog House)
local function raiseMerits(player, merits)
    player:gotoMogHouse(xi.zone.SOUTHERN_SAN_DORIA)
    if player:isInEvent() then
        player.events:finish() -- the Mog House entry event
    end

    player:setMerits(75)
    player.packets:clear()
    for _, merit in ipairs(merits) do
        for _ = 1, 5 do
            local p  = ffi.new('GP_CLI_COMMAND_MERITS_LDPROBE')
            p.Kind   = 3 -- edit mode
            p.Param1 = 1 -- raise
            p.Param2 = bit.rshift(merit, 1)
            player.packets:send(0x0BE, p, ffi.sizeof(p))
        end
    end

    local seen = {}
    for _, packet in ipairs(player.packets:getIncoming()) do
        table.insert(seen, string.format('0x%03X', packet.type) .. (packet.type == 0x029 and (':' .. (packet.data[0x18] + packet.data[0x19] * 0x100)) or ''))
    end

    return table.concat(seen, ' ')
end

-- little-endian bit field from a 0-indexed byte table
local function bitsAt(data, start, length)
    local value = 0
    for i = 0, length - 1 do
        local pos  = start + i
        local byte = data[math.floor(pos / 8)] or 0
        if bit.band(bit.rshift(byte, pos % 8), 1) == 1 then
            value = value + 2 ^ i
        end
    end

    return value
end

-- category 13 (avatar Blood Pact) actions in the incoming 0x028 packets: "msg <message> dmg <param>" for each target
local function pactResults(player, actorId)
    local results = {}
    for _, packet in ipairs(player.packets:getIncoming()) do
        if packet.type == 0x028 then
            local d = packet.data
            if bitsAt(d, 40, 32) == actorId then
                table.insert(results, 'cat ' .. bitsAt(d, 82, 4))
            end

            if bitsAt(d, 40, 32) == actorId and bitsAt(d, 82, 4) ~= 1 then
                local count = bitsAt(d, 72, 10)
                local pos   = 150
                for _ = 1, count do
                    local n = bitsAt(d, pos + 32, 4)
                    pos = pos + 36
                    for _ = 1, n do
                        table.insert(results, string.format('ability %d msg %d dmg %d', bitsAt(d, 86, 16), bitsAt(d, pos + 44, 10), bitsAt(d, pos + 27, 17)))
                        pos = pos + 85
                        if bitsAt(d, pos, 1) == 1 then
                            pos = pos + 37
                        end

                        pos = pos + 1
                        if bitsAt(d, pos, 1) == 1 then
                            pos = pos + 34
                        end

                        pos = pos + 1
                    end
                end
            end
        end
    end

    return table.concat(results, '; ')
end

local cases =
{
    { avatar = 'GARUDA', group = 17, level = 132, pact = 'WIND_BLADE',      name = 'Garuda' },
    { avatar = 'SHIVA',  group = 52, level = 137, pact = 'HEAVENLY_STRIKE', name = 'Shiva' },
    { avatar = 'SHIVA',  group = 17, level = 132, pact = 'HEAVENLY_STRIKE', name = 'ShivaTomb' }, -- same mob as Wind Blade, to split mob from pact
}

describe('avatar vs retail', function()
    for _, case in ipairs(cases) do
        it(case.name, function()
            local out    = {}
            local player = xi.test.world:spawnPlayer({ zone = xi.zone.SOUTHERN_SAN_DORIA, job = xi.job.SMN, level = 99 })
            player:setCharVar('Ratio', 3)
            player:setCharVar('LevelCap', 99)
            table.insert(out, 'merit replies: ' .. raiseMerits(player, { xi.merit.WIND_BLADE, xi.merit.HEAVENLY_STRIKE }))
            table.insert(out, string.format('merits: wind blade %d heavenly strike %d, merit points left %d', player:getMerit(xi.merit.WIND_BLADE),
                player:getMerit(xi.merit.HEAVENLY_STRIKE), player:getMeritCount()))
            player:gotoZone(xi.zone.SIH_GATES)
            player:setSkillLevel(xi.skill.SUMMONING_MAGIC, player:getMaxSkillLevel(99, xi.job.SMN, xi.skill.SUMMONING_MAGIC) * 10)
            player:addMod(xi.mod.SUPERIOR_LEVEL, 5)
            player:addMod(xi.mod.HP, 1000000)
            player:addMod(xi.mod.MP, 5000)
            player:addMod(xi.mod.BP_DAMAGE, tonumber(os.getenv('XI_BP_DAMAGE') or '50'))
            player:setHP(player:getMaxHP())
            player:setMP(player:getMaxMP())
            player:addItem(21394)
            player:equipItem(21394, nil, xi.slot.AMMO) -- Sancus Sachet: Avatar Lv.+20

            for _, other in ipairs(player:getZone():getMobs()) do
                if other:isSpawned() then
                    DespawnMob(other:getID())
                end
            end

            local raw
            if os.getenv('XI_PLAIN_MOB') == '1' then
                local plain = player.entities:moveTo('Burrowing_Chapuli')
                plain:respawn()
                plain:setMobLevel(case.level)
                raw = GetMobByID(plain:getID())
            end

            raw = raw or player:getZone():insertDynamicEntity({
                objtype     = xi.objType.MOB,
                name        = 'AvatarProbe_' .. case.name,
                x           = player:getXPos() + 2,
                y           = player:getYPos(),
                z           = player:getZPos(),
                rotation    = 0,
                groupId     = case.group,
                groupZoneId = xi.zone.DYNAMIS_SAN_DORIA_D,
                minLevel    = case.level,
                maxLevel    = case.level,
            })
            assert(raw, 'dynamic mob not created')
            if os.getenv('XI_PLAIN_MOB') ~= '1' then
                raw:setSpawn(player:getXPos() + 2, player:getYPos(), player:getZPos(), 0)
                raw:setMobMod(xi.mobMod.NO_DESPAWN, 1)
                raw:spawn()
            end

            xi.test.world:skipTime(1)

            local mob = player.entities:get(raw)
            mob:setAutoAttackEnabled(false)
            mob:setMobAbilityEnabled(false)
            mob:setMagicCastingEnabled(false)
            mob:setMobMod(xi.mobMod.NO_MOVE, 1)
            mob:setMaxHP(50000000)
            mob:setHP(mob:getMaxHP())
            player:lookAt(mob:getPos())

            player:addSpell(xi.magic.spell[case.avatar])
            player.actions:useSpell(player, xi.magic.spell[case.avatar])
            xi.test.world:skipTime(8)
            local pet = player:getPet()
            assert(pet, 'no avatar')

            local gear = tonumber(os.getenv('XI_AVATAR_GEAR') or '300')
            pet:addMod(xi.mod.ACC, gear)
            pet:addMod(xi.mod.ATT, gear)
            pet:addMod(xi.mod.MACC, gear)
            pet:addMod(xi.mod.MATT, math.floor(gear / 2))
            table.insert(out, string.format('%s lv %d ACC %d ATT %d MACC %d MAB %d INT %d | %s lv %d DEF %d EVA %d INT %d MDB %d MEVA %d',
                pet:getName(), pet:getMainLvl(), pet:getACC(), pet:getStat(xi.mod.ATT), pet:getMod(xi.mod.MACC), pet:getMod(xi.mod.MATT), pet:getStat(xi.mod.INT),
                mob:getName(), mob:getMainLvl(), mob:getStat(xi.mod.DEF), mob:getEVA(), mob:getStat(xi.mod.INT), mob:getMod(xi.mod.MDEF), mob:getMod(xi.mod.MEVA)))

            local mods = {}
            for _, name in ipairs({ 'ICE_MEVA', 'WIND_MEVA', 'DMGMAGIC', 'UDMGMAGIC', 'ICE_SDT', 'WIND_SDT', 'ICE_RES_RANK', 'WIND_RES_RANK', 'MDEF', 'MAGIC_SDT' }) do
                if xi.mod[name] then
                    table.insert(mods, name .. ' ' .. mob:getMod(xi.mod[name]))
                end
            end

            table.insert(out, 'mob mods: ' .. table.concat(mods, ', '))
            local hits, pacts = {}, {}
            local inPact = 0
            mob:addListener('TAKE_DAMAGE', 'PROBE', function(_, amount, attacker, attackType)
                if inPact > 0 then
                    table.insert(out, string.format('    pact window hit %d type %d from %s', amount, attackType, attacker and attacker:getName() or '?'))
                end

                if attacker and attacker:getID() == pet:getID() then
                    if inPact > 0 then
                        table.insert(pacts, amount)
                        inPact = 0
                    else
                        table.insert(hits, amount)
                    end
                end
            end)

            pet:addListener('WEAPONSKILL_STATE_ENTER', 'PROBE_WS', function(_, skillId)
                table.insert(out, '    avatar entered skill state ' .. tostring(skillId))
            end)

            pet:addListener('WEAPONSKILL_STATE_EXIT', 'PROBE_WS_EXIT', function(_, skillId, completed)
                table.insert(out, '    avatar left skill state ' .. tostring(skillId) .. ' completed ' .. tostring(completed))
            end)

            local swings, misses = 0, 0
            pet:addListener('MELEE_SWING_HIT', 'PROBE_HIT', function()
                swings = swings + 1
            end)
            pet:addListener('MELEE_SWING_MISS', 'PROBE_MISS', function()
                swings = swings + 1
                misses = misses + 1
            end)

            player.packets:clear()
            for _ = 1, 20 do
                if pet:isEngaged() then
                    break
                end

                player.actions:useAbility(mob, xi.jobAbility.ASSAULT)
                xi.test.world:skipTime(1)
            end
            local aids = {}
            for _, packet in ipairs(player.packets:getIncoming()) do
                if packet.type == 0x029 then
                    table.insert(aids, packet.data[0x18] + packet.data[0x19] * 0x100)
                end
            end

            table.insert(out, 'assault msgs ' .. table.concat(aids, ',') .. ' engaged ' .. tostring(pet:isEngaged()) .. ' mob spawned ' .. tostring(mob:isSpawned()) .. ' hp ' .. mob:getHP() .. ' pos ' .. string.format('%.1f %.1f %.1f', mob:getXPos(), mob:getYPos(), mob:getZPos()))
            for t = 1, 180 do
                player:setMP(player:getMaxMP())
                xi.test.world:skipTime(1)
                if t % 20 == 0 then
                    player:resetRecasts()
                    table.insert(out, string.format('  t%d pact at avatar tp %d', t, pet:getTP()))
                    player.packets:clear()
                    player.actions:useAbility(mob, xi.jobAbility[case.pact])
                    local ids = {}
                    for _, packet in ipairs(player.packets:getIncoming()) do
                        if packet.type == 0x029 then
                            table.insert(ids, packet.data[0x18] + packet.data[0x19] * 0x100)
                        end
                    end

                    table.insert(out, '  msgs ' .. table.concat(ids, ',') .. ' dist ' .. string.format('%.1f', player:checkDistance(mob)) .. ' pet engaged ' .. tostring(pet:isEngaged()))
                    inPact = 8
                elseif inPact > 0 then
                    inPact = inPact - 1
                    if inPact == 0 then
                        table.insert(out, '    pact packet: ' .. pactResults(player, pet:getID()))
                    end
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
            table.insert(out, case.pact .. ' ' .. summary(pacts))

            local f = io.open('log/ld_avatar_vs_retail_' .. case.name .. '.txt', 'w')
            f:write(table.concat(out, '\n'))
            f:close()
        end)
    end
end)
