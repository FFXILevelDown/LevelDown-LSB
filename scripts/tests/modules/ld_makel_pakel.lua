-- Makel-Pakel's three-for-one JSE cape exchange (lua/zones/Celennia_Memorial_Library/Makel-Pakel.lua)
local ffi = require('ffi')

ffi.cdef [[
    typedef struct
    {
        uint16_t id : 9;
        uint16_t size : 7;
        uint16_t sync;
        uint8_t  unknown04;
        uint8_t  unknown05;
        char     sName[15];
        char     Mes[128];
    } LD_MAKEL_PAKEL_CHAT_NAME;
]]

describe('LD Makel-Pakel cape exchange', function()
    local function spawn()
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.CELENNIA_MEMORIAL_LIBRARY, job = xi.job.WAR, level = 99 })
        player:setCharVar('Ratio', 3) -- LD 75 Cap warps characters without one to the setup deck
        player:setCharVar('LevelCap', 99)
        return player
    end

    local function give(player, ids)
        local picks = {}
        for _, id in ipairs(ids) do
            player:addItem(id)
        end

        for _, item in ipairs(player:findItems(ld.item.CANNY_CAPE, xi.inv.INVENTORY)) do
            table.insert(picks, { id = item:getID(), slot = item:getSlotID() })
        end

        return picks
    end

    local three = { ld.item.CANNY_CAPE, ld.item.CANNY_CAPE, ld.item.CANNY_CAPE }

    it('takes three capes and gives the chosen one', function()
        local player = spawn()
        local picks  = give(player, three)

        assert(xi.ld.makelPakel.exchange(player, picks, ld.item.NIHT_MANTLE), 'exchange refused')
        assert(not player:hasItem(ld.item.CANNY_CAPE), 'the traded capes should be gone')
        assert(player:hasItem(ld.item.NIHT_MANTLE), 'the chosen cape should be given')
    end)

    it('takes nothing when one of the capes has moved', function()
        local player = spawn()
        local picks  = give(player, three)
        player:delItemAt(ld.item.CANNY_CAPE, 1, xi.inv.INVENTORY, picks[3].slot)

        assert(not xi.ld.makelPakel.exchange(player, picks, ld.item.NIHT_MANTLE), 'exchange should be refused')
        assert(#player:findItems(ld.item.CANNY_CAPE, xi.inv.INVENTORY) == 2, 'the other capes should be kept')
        assert(not player:hasItem(ld.item.NIHT_MANTLE), 'no cape should be given')
    end)

    -- True when a CHAT_STD (0x017) packet sent to the player contains the text.
    local function wasSent(player, text)
        for _, packet in ipairs(player.packets:getIncoming()) do
            if packet.type == 0x017 then
                local chars = {}
                for i = 0, #packet.data do
                    local byte = packet.data[i]
                    chars[#chars + 1] = byte and byte > 0 and string.char(byte) or ' '
                end

                if string.find(table.concat(chars), text, 1, true) then
                    return true
                end
            end
        end

        return false
    end

    it('offers the menu on a trade and exchanges only once one is chosen', function()
        local player = spawn()
        -- Three different capes: the test client offers one slot per item id.
        local mixed = { ld.item.CANNY_CAPE, ld.item.NIHT_MANTLE, ld.item.BANE_CAPE }
        for _, id in ipairs(mixed) do
            player:addItem(id)
        end

        player.packets:clear()
        player.actions:tradeNpc('Makel-Pakel', mixed)
        xi.test.world:skipTime(1)

        assert(wasSent(player, 'Which cape would you like?'), 'the menu was not sent')
        for _, id in ipairs(mixed) do
            assert(player:hasItem(id), 'the trade alone should take nothing')
        end

        local function pick(option)
            local packet     = ffi.new('LD_MAKEL_PAKEL_CHAT_NAME')
            packet.unknown04 = 3
            ffi.copy(packet.sName, '_CUSTOM_MENU')
            ffi.copy(packet.Mes, string.format('GMTELL(test): Question(test): Result (%s)', option))
            player.packets:clear()
            player.packets:send(0x0B6, packet, ffi.sizeof(packet))
            xi.test.world:skipTime(1)
        end

        -- A page over the 149 byte menu limit is cut off and loses its last option.
        for page = 1, 5 do
            assert(wasSent(player, '"Never mind"'), string.format('menu page %d was cut off', page))
            pick('More capes')
        end

        -- Answering also clears the menu the server holds for the character; left open, xi_test crashes on exit.
        pick('Ghostfyre Cape')

        assert(player:hasItem(ld.item.GHOSTFYRE_CAPE), 'the chosen cape should be given')
        for _, id in ipairs(mixed) do
            assert(not player:hasItem(id), 'the traded capes should be gone')
        end
    end)

    it('still plays the default event when talked to', function()
        local player = spawn()
        player.entities:gotoAndTrigger('Makel-Pakel', { eventId = 34 })
    end)
end)
