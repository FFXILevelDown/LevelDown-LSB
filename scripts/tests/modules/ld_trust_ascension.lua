-----------------------------------
-- LD Trust Ascension (modules/LevelDown Custom Modules/content/LD Trust Upgrade System)
-- cpp/trust_ascension.cpp (0x0C5 / 0x0C6 / 0x08F) + lua/globals/trust_ascension.lua
-- Run: xi_test.exe --keep-going --file ld_trust_ascension
-----------------------------------
local ffi = require('ffi')
pcall(ffi.cdef, [[
    typedef struct {
        uint16_t id : 9;
        uint16_t size : 7;
        uint16_t sync;
    } GP_CLI_HEADER_TAPROBE;

    typedef struct {
        GP_CLI_HEADER_TAPROBE header;
        uint8_t Category;
        uint8_t Slots[10];
        uint8_t padding00;
    } GP_CLI_COMMAND_TRUST_ASCENSION_EQUIP_SET_TAPROBE;
]])

local CELESTITE_MATK = 29429
local CASTER         = 4 -- Shantotto's combat type

local function last08F(player)
    local found
    for _, packet in ipairs(player.packets:getIncoming()) do
        if packet.type == 0x08F then
            found = packet.data
        end
    end

    return found
end

local function equip(player, category, slots)
    local p    = ffi.new('GP_CLI_COMMAND_TRUST_ASCENSION_EQUIP_SET_TAPROBE')
    p.Category = category
    for i, offset in ipairs(slots) do
        p.Slots[i - 1] = offset
    end

    player.packets:clear()
    player.packets:send(0x0C5, p, ffi.sizeof(p))
    return last08F(player)
end

local function summonShantotto(player)
    player:addSpell(xi.magic.spell.SHANTOTTO)
    player.actions:useSpell(player, xi.magic.spell.SHANTOTTO)
    xi.test.world:skipTime(8)

    for _, member in pairs(player:getPartyWithTrusts()) do
        if member:isTrust() then
            return member
        end
    end
end

describe('LD Trust Ascension', function()
    ---@type CClientEntityPair
    local player

    before_each(function()
        player = xi.test.world:spawnPlayer({ zone = xi.zone.SOUTHERN_SAN_DORIA, job = xi.job.WAR, level = 99 })
        player:setCharVar('LevelCap', 99)
    end)

    it('maps trusts to combat types and leaves Special trusts out', function()
        local ta = xi.trustAscension
        assert(ta ~= nil, 'xi.trustAscension should be loaded')
        assert(ta.trustCategory[xi.magic.spell.SHANTOTTO] == ta.category.CASTER, 'Shantotto is an Offensive Caster')
        assert(ta.trustCategory[xi.magic.spell.CURILLA] == ta.category.TANK, 'Curilla is a Tank')
        assert(ta.trustCategory[xi.magic.spell.SYLVIE_UC] == ta.category.SUPPORT, 'Sylvie (UC) is Support')
        assert(ta.trustCategory[xi.magic.spell.KUPOFRIED] == nil, 'Kupofried (Special) gets no celestite')
        assert(xi.roe.records[1093] and xi.roe.records[1109], 'Trust Ascension RoE records should be registered')
    end)

    it('registers each celestite once', function()
        assert(registerTrustAscensionCelestite(player, CELESTITE_MATK), 'first registration should succeed')
        assert(not registerTrustAscensionCelestite(player, CELESTITE_MATK), 'second registration should be refused')
        assert(hasTrustAscensionCelestite(player, CELESTITE_MATK), 'celestite should read back as registered')
    end)

    it('enforces Mog House, registration and unlocked slots on 0x0C5', function()
        player:addKeyItem(xi.keyItem.CELESTITE_CASE)
        registerTrustAscensionCelestite(player, CELESTITE_MATK)
        local offset = CELESTITE_MATK - 29424
        local base   = 0x24 + CASTER * 20

        -- Outside the Mog House: refused, but the client still gets its 0x08F
        local data = equip(player, CASTER, { offset })
        assert(data ~= nil, '0x0C5 should always be answered with 0x08F')
        assert(data[base + 10] == 0, 'equipping outside the Mog House should be refused')

        player:gotoMogHouse(xi.zone.SOUTHERN_SAN_DORIA)
        if player:isInEvent() then
            player.events:finish()
        end

        -- Slot 2 is locked until RoE 1093
        data = equip(player, CASTER, { 0, offset })
        assert(data[base + 11] == 0, 'a locked slot should be refused')

        -- Unregistered celestite
        data = equip(player, CASTER, { 29425 - 29424 })
        assert(data[base + 10] == 0, 'an unregistered celestite should be refused')

        data = equip(player, CASTER, { offset })
        assert(data[base] == 1, string.format('slot 1 should be unlocked at Lv.1 (got %d)', data[base]))
        assert(data[base + 1] == 0, 'slot 2 should report locked')
        assert(data[base + 10] == offset, 'slot 1 should hold Celestite (M. Atk.)')
        local ownedWord = data[0x04 + math.floor(offset / 8)]
        assert(bit.band(ownedWord, bit.lshift(1, offset % 8)) ~= 0, 'the owned bitmask should include the celestite')

        local list = getTrustAscensionEquip(player, CASTER)
        assert(#list == 1 and list[1][1] == offset and list[1][2] == 1, 'Lua should see one Lv.1 celestite')
    end)

    it('unlocks Trust Ascension at Syndella and registers traded ore (retail capture flow)', function()
        player:addKeyItem(xi.keyItem.SAN_DORIA_TRUST_PERMIT)
        player:addKeyItem(xi.keyItem.CIPHER_BRACELET)
        player:gotoZone(xi.zone.RULUDE_GARDENS)
        if player:isInEvent() then
            player.events:finish()
        end

        player.entities:gotoAndTrigger('Syndella', { eventId = 10308, finishOption = 1 })
        assert(player:hasKeyItem(xi.keyItem.CELESTITE_CASE), 'event 10308 should give the Celestite Case')
        assert(hasTrustAscensionCelestite(player, 29428), 'Celestite (Defense) should be registered for free')
        assert(not player:hasItem(29428), 'no Celestite (Defense) item should be handed out')
        assert(player:getEminenceCompleted(4044), 'hidden RoE 4044 should open the Trust Ascension objectives')

        player:addItem(30722) -- Celestite (Attack) ore
        player.actions:tradeNpc('Syndella', { 30722 }, { eventId = 10309, finishOption = 1 })
        assert(hasTrustAscensionCelestite(player, 29427), 'the traded ore should register Celestite (Attack)')
        assert(not player:hasItem(30722), 'the ore should be taken')

        player.entities:gotoAndTrigger('Syndella', { eventId = 10303, finishOption = 0 })
    end)

    it('adds the celestite to the summoned trust', function()
        player:addKeyItem(xi.keyItem.CELESTITE_CASE)
        player:addKeyItem(xi.keyItem.SAN_DORIA_TRUST_PERMIT)
        player:gotoZone(xi.zone.WEST_RONFAURE) -- trusts cannot be called in town
        if player:isInEvent() then
            player.events:finish()
        end

        local base = summonShantotto(player)
        assert(base ~= nil, 'Shantotto should be summoned')
        local plainMatt = base:getMod(xi.mod.MATT)
        player:clearTrusts()

        registerTrustAscensionCelestite(player, CELESTITE_MATK)
        player:gotoMogHouse(xi.zone.SOUTHERN_SAN_DORIA)
        if player:isInEvent() then
            player.events:finish()
        end

        equip(player, CASTER, { CELESTITE_MATK - 29424 })
        player:gotoZone(xi.zone.WEST_RONFAURE)
        if player:isInEvent() then
            player.events:finish()
        end

        local trust = summonShantotto(player)
        assert(trust ~= nil, 'Shantotto should be summoned again')
        local perLevel = xi.trustAscension.celestite[CELESTITE_MATK].mods[xi.mod.MATT]
        assert(trust:getMod(xi.mod.MATT) == plainMatt + perLevel,
            string.format('MATT should be +%d (%d -> %d)', perLevel, plainMatt, trust:getMod(xi.mod.MATT)))
    end)
end)
