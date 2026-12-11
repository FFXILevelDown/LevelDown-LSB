-- LD Item Mover (modules/LevelDown Custom Modules/content/LD Item Mover)
describe('LD Item Mover', function()
    -- sets a bag to exactly this many slots (the game keeps a running total capped at 80)
    local function bagSize(player, bag, size)
        player:changeContainerSize(bag, size - player:getContainerSize(bag))
        assert(player:getContainerSize(bag) == size, string.format('bag %d has %d slots', bag, size))
    end

    local function spawn(zone)
        local player = xi.test.world:spawnPlayer({ zone = zone, job = xi.job.WAR, level = 99 })
        player:setCharVar('Ratio', 3) -- LD 75 Cap warps characters without one to the setup deck
        player:setCharVar('LevelCap', 99)
        bagSize(player, xi.inv.MOG_SATCHEL, 80)
        bagSize(player, xi.inv.MOG_SACK, 80)
        return player
    end

    -- the item in that bag, and its slot
    local function slotOf(player, itemId, bag)
        local item = player:findItem(itemId, bag)
        assert(item ~= nil, string.format('item %d is in bag %d', itemId, bag))
        return item:getSlotID()
    end

    -- what the game holds in that bag (every stack added up) matches what the database saved
    local function saved(player, bag, itemId, expected)
        local inGame = 0
        for _, item in ipairs(player:findItems(itemId, bag)) do
            inGame = inGame + item:getQuantity()
        end

        local inDb = LdMoveTestSavedCount(player:getID(), bag, itemId)
        assert(inGame == expected, string.format('bag %d holds %d of item %d in game, expected %d', bag, inGame, itemId, expected))
        assert(inDb == expected, string.format('bag %d holds %d of item %d in the database, expected %d', bag, inDb, itemId, expected))
    end

    -- types a command; the flood limit has its own test, so the others start each command with a clean count
    local function run(player, line)
        xi.ld.itemMover.recent[player:getID()] = nil
        xi.ld.itemMover.command.onTrigger(player, line)
    end

    it('moves a whole stack between its own bags, Mog Safe included, from anywhere', function()
        local player = spawn(xi.zone.WEST_RONFAURE)
        player:addItem(xi.item.BZTAVIAN_STINGER, 12)
        local slot = slotOf(player, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)

        assert(player:ldMoveOwn(xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 12, xi.inv.MOG_SACK) == '', 'moved to the sack')
        saved(player, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 0)
        saved(player, xi.inv.MOG_SACK, xi.item.BZTAVIAN_STINGER, 12)

        slot = slotOf(player, xi.item.BZTAVIAN_STINGER, xi.inv.MOG_SACK)
        assert(player:ldMoveOwn(xi.inv.MOG_SACK, slot, xi.item.BZTAVIAN_STINGER, 12, xi.inv.MOG_SAFE) == '', 'moved to the safe outside the Mog House')
        saved(player, xi.inv.MOG_SACK, xi.item.BZTAVIAN_STINGER, 0)
        saved(player, xi.inv.MOG_SAFE, xi.item.BZTAVIAN_STINGER, 12)
    end)

    it('moves part of a stack and keeps the rest', function()
        local player = spawn(xi.zone.WEST_RONFAURE)
        player:addItem(xi.item.BZTAVIAN_STINGER, 10)
        local slot = slotOf(player, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)

        assert(player:ldMoveOwn(xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 4, xi.inv.MOG_SATCHEL) == '', 'split to the satchel')
        saved(player, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 6)
        saved(player, xi.inv.MOG_SATCHEL, xi.item.BZTAVIAN_STINGER, 4)

        assert(player:ldMoveOwn(xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 7, xi.inv.MOG_SATCHEL) == 'quantity', 'not more than the stack')
        assert(player:ldMoveOwn(xi.inv.INVENTORY, slot, xi.item.GRIFFON_HIDE, 1, xi.inv.MOG_SATCHEL) == 'item', 'the item has to match the slot')
        assert(player:ldMoveOwn(xi.inv.INVENTORY, 0, 65535, 1, xi.inv.MOG_SATCHEL) == 'item', 'gil never moves as an item')
        saved(player, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 6)
    end)

    it('only puts gear in a wardrobe, and moves Ex items between its own bags', function()
        local player = spawn(xi.zone.WEST_RONFAURE)
        player:addItem(xi.item.BZTAVIAN_STINGER, 1)
        player:addItem(xi.item.BRONZE_SWORD)
        player:addItem(xi.item.WARP_RING)

        local stinger = slotOf(player, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
        assert(player:ldMoveOwn(xi.inv.INVENTORY, stinger, xi.item.BZTAVIAN_STINGER, 1, xi.inv.WARDROBE) == 'wardrobe', 'no materials in a wardrobe')

        local sword = slotOf(player, xi.item.BRONZE_SWORD, xi.inv.INVENTORY)
        assert(player:ldMoveOwn(xi.inv.INVENTORY, sword, xi.item.BRONZE_SWORD, 1, xi.inv.WARDROBE) == '', 'gear goes in a wardrobe')
        saved(player, xi.inv.WARDROBE, xi.item.BRONZE_SWORD, 1)

        local ring = slotOf(player, xi.item.WARP_RING, xi.inv.INVENTORY)
        assert(player:ldMoveOwn(xi.inv.INVENTORY, ring, xi.item.WARP_RING, 1, xi.inv.MOG_SATCHEL) == '', 'an Ex item moves between its own bags')
        saved(player, xi.inv.MOG_SATCHEL, xi.item.WARP_RING, 1)
    end)

    it('refuses equipped gear and bags that are not open', function()
        local player = spawn(xi.zone.WEST_RONFAURE)
        player:addItem(xi.item.BRONZE_SWORD)
        player:equipItem(xi.item.BRONZE_SWORD, nil, xi.slot.MAIN)
        local sword = slotOf(player, xi.item.BRONZE_SWORD, xi.inv.INVENTORY)
        assert(player:ldMoveOwn(xi.inv.INVENTORY, sword, xi.item.BRONZE_SWORD, 1, xi.inv.MOG_SATCHEL) == 'busy', 'equipped gear stays put')

        bagSize(player, xi.inv.MOG_SACK, 0)
        player:addItem(xi.item.BZTAVIAN_STINGER, 1)
        local stinger = slotOf(player, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
        assert(player:ldMoveOwn(xi.inv.INVENTORY, stinger, xi.item.BZTAVIAN_STINGER, 1, xi.inv.MOG_SACK) == 'bag', 'a closed bag is refused')

        assert(player:ldMoveOwn(xi.inv.INVENTORY, stinger, xi.item.BZTAVIAN_STINGER, 1, xi.inv.TEMP_ITEMS) == 'bag', 'never the temporary items')
        assert(player:ldMoveOwn(xi.inv.INVENTORY, stinger, xi.item.BZTAVIAN_STINGER, 1, 300) == 'item', 'out of range bags are refused')
    end)

    it('leaves Storage gear dressing a mannequin where it is', function()
        local player = spawn(xi.zone.WEST_RONFAURE)
        local alt    = spawn(xi.zone.WEST_RONFAURE)
        bagSize(player, xi.inv.STORAGE, 10)
        player:addItem(xi.item.BRONZE_SWORD)
        player:addItem(xi.item.HUME_M_MANNEQUIN)
        local sword = slotOf(player, xi.item.BRONZE_SWORD, xi.inv.INVENTORY)
        assert(player:ldMoveOwn(xi.inv.INVENTORY, sword, xi.item.BRONZE_SWORD, 1, xi.inv.STORAGE) == '', 'sword into Storage')
        local doll = slotOf(player, xi.item.HUME_M_MANNEQUIN, xi.inv.INVENTORY)
        assert(player:ldMoveOwn(xi.inv.INVENTORY, doll, xi.item.HUME_M_MANNEQUIN, 1, xi.inv.MOG_SAFE) == '', 'mannequin into the Mog Safe')

        sword = slotOf(player, xi.item.BRONZE_SWORD, xi.inv.STORAGE)
        local mannequin = player:findItem(xi.item.HUME_M_MANNEQUIN, xi.inv.MOG_SAFE)
        mannequin:setExData({ race = xi.mannequin.type.HUME_M, main = sword })

        assert(player:ldMoveOwn(xi.inv.STORAGE, sword, xi.item.BRONZE_SWORD, 1, xi.inv.INVENTORY) == 'busy', 'own move refused')
        assert(player:ldMoveGive(alt, xi.inv.STORAGE, sword, xi.item.BRONZE_SWORD, 1, xi.inv.INVENTORY) == 'busy', 'give refused')
        local _, moved, skipped = player:ldMoveGather(xi.item.BRONZE_SWORD, xi.inv.INVENTORY)
        assert(moved == 0 and skipped == 1, string.format('gather moved %d and skipped %d', moved, skipped))
        saved(player, xi.inv.STORAGE, xi.item.BRONZE_SWORD, 1)
        saved(alt, xi.inv.INVENTORY, xi.item.BRONZE_SWORD, 0)

        mannequin:setExData({ main = 0 })
        assert(player:ldMoveOwn(xi.inv.STORAGE, sword, xi.item.BRONZE_SWORD, 1, xi.inv.INVENTORY) == '', 'moves once taken off')
    end)

    it('moves nothing while either character is in a cutscene', function()
        local alt  = spawn(xi.zone.WEST_RONFAURE)
        local main = spawn(xi.zone.WEST_RONFAURE)
        alt:addItem(xi.item.BZTAVIAN_STINGER, 2)
        local slot = slotOf(alt, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
        local give = string.format('give %s %d %d %d %d %d', main:getName(), xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 1, xi.inv.INVENTORY)

        alt:startEvent(100)
        assert(alt:isInEvent(), 'alt is in an event')
        run(alt, string.format('bag %d %d %d %d %d', xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 1, xi.inv.MOG_SATCHEL))
        run(alt, give)
        saved(alt, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 2)
        saved(alt, xi.inv.MOG_SATCHEL, xi.item.BZTAVIAN_STINGER, 0)
        alt.events:finish()

        -- the receiver in a cutscene: an allow sent for it still moves nothing
        run(alt, give)
        main:startEvent(100)
        assert(main:isInEvent(), 'main is in an event')
        run(main, string.format('allow %s', alt:getName()))
        saved(alt, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 2)
        saved(main, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 0)
        main.events:finish()

        run(alt, give)
        saved(alt, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 1)
        saved(main, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 1)
    end)

    it('ignores a flood of commands until the window passes', function()
        local player = spawn(xi.zone.WEST_RONFAURE)
        player:addItem(xi.item.BZTAVIAN_STINGER, 1)
        local slot = slotOf(player, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
        local move = string.format('bag %d %d %d %d %d', xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 1, xi.inv.MOG_SATCHEL)

        local typed = xi.ld.itemMover.command.onTrigger
        for _ = 1, xi.ld.itemMover.LIMIT do
            typed(player, 'nonsense')
        end

        typed(player, move)
        saved(player, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 1)

        -- the window has passed
        local recent = xi.ld.itemMover.recent[player:getID()]
        recent.start = recent.start - xi.ld.itemMover.WINDOW
        typed(player, move)
        saved(player, xi.inv.MOG_SATCHEL, xi.item.BZTAVIAN_STINGER, 1)
    end)

    it('lets one sender queue only a few gives for a receiver', function()
        local alt  = spawn(xi.zone.WEST_RONFAURE)
        local main = spawn(xi.zone.NORTH_GUSTABERG)
        alt:addItem(xi.item.BZTAVIAN_STINGER, 10)
        local slot = slotOf(alt, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
        local give = string.format('give %s %d %d %d %d %d', main:getName(), xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 1, xi.inv.INVENTORY)

        for _ = 1, xi.ld.itemMover.QUEUE + 1 do
            run(alt, give) -- run clears the flood count: this is about the queue
        end

        run(main, string.format('allow %s', alt:getName()))
        saved(alt, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 10 - xi.ld.itemMover.QUEUE)
        saved(main, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, xi.ld.itemMover.QUEUE)
    end)

    it('sends an item to another character in another zone into the chosen bag', function()
        local alt  = spawn(xi.zone.WEST_RONFAURE)
        local main = spawn(xi.zone.NORTH_GUSTABERG)
        alt:addItem(xi.item.BZTAVIAN_STINGER, 3)
        local slot = slotOf(alt, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)

        assert(alt:ldMoveGive(main, xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 2, xi.inv.MOG_SACK) == '', 'sent')
        saved(alt, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 1)
        saved(main, xi.inv.MOG_SACK, xi.item.BZTAVIAN_STINGER, 2)
        saved(main, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 0)
    end)

    it('only sends what could be traded in game', function()
        local alt  = spawn(xi.zone.WEST_RONFAURE)
        local main = spawn(xi.zone.WEST_RONFAURE)

        alt:addItem(xi.item.WARP_RING)
        local ring = slotOf(alt, xi.item.WARP_RING, xi.inv.INVENTORY)
        assert(alt:ldMoveGive(main, xi.inv.INVENTORY, ring, xi.item.WARP_RING, 1, xi.inv.INVENTORY) == 'ex', 'Ex items stay')
        saved(alt, xi.inv.INVENTORY, xi.item.WARP_RING, 1)
        saved(main, xi.inv.INVENTORY, xi.item.WARP_RING, 0)

        alt:addItem(xi.item.SORTIARIUS_EARRING)
        main:addItem(xi.item.SORTIARIUS_EARRING)
        local earring = slotOf(alt, xi.item.SORTIARIUS_EARRING, xi.inv.INVENTORY)
        assert(alt:ldMoveGive(main, xi.inv.INVENTORY, earring, xi.item.SORTIARIUS_EARRING, 1, xi.inv.INVENTORY) == 'rare', 'no second Rare item')
        saved(alt, xi.inv.INVENTORY, xi.item.SORTIARIUS_EARRING, 1)

        alt:addItem(xi.item.BRONZE_SWORD)
        alt:equipItem(xi.item.BRONZE_SWORD, nil, xi.slot.MAIN)
        local sword = slotOf(alt, xi.item.BRONZE_SWORD, xi.inv.INVENTORY)
        assert(alt:ldMoveGive(main, xi.inv.INVENTORY, sword, xi.item.BRONZE_SWORD, 1, xi.inv.INVENTORY) == 'busy', 'equipped gear stays')
        assert(alt:ldMoveGive(alt, xi.inv.INVENTORY, sword, xi.item.BRONZE_SWORD, 1, xi.inv.INVENTORY) == 'self', 'not to itself')
    end)

    it('keeps everything when the receiver has no room', function()
        local alt  = spawn(xi.zone.WEST_RONFAURE)
        local main = spawn(xi.zone.WEST_RONFAURE)
        bagSize(main, xi.inv.MOG_SATCHEL, 1)
        main:addItem(xi.item.GRIFFON_HIDE, 1)
        local hide = slotOf(main, xi.item.GRIFFON_HIDE, xi.inv.INVENTORY)
        assert(main:ldMoveOwn(xi.inv.INVENTORY, hide, xi.item.GRIFFON_HIDE, 1, xi.inv.MOG_SATCHEL) == '', 'the satchel is now full')

        alt:addItem(xi.item.BZTAVIAN_STINGER, 5)
        local slot = slotOf(alt, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
        assert(alt:ldMoveGive(main, xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 5, xi.inv.MOG_SATCHEL) == 'full', 'no room')
        saved(alt, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 5)
        saved(main, xi.inv.MOG_SATCHEL, xi.item.BZTAVIAN_STINGER, 0)
    end)

    -- how many stacks of the item a bag holds
    local function stackCount(player, itemId, bag)
        return #player:findItems(itemId, bag)
    end

    it('moves a count spread over several stacks in one command, combined on arrival', function()
        local alt  = spawn(xi.zone.WEST_RONFAURE)
        local main = spawn(xi.zone.NORTH_GUSTABERG)
        alt:addItem(xi.item.BZTAVIAN_STINGER, 12)
        alt:addItem(xi.item.BZTAVIAN_STINGER, 12)
        alt:addItem(xi.item.BZTAVIAN_STINGER, 6)
        saved(alt, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 30)
        local slot = slotOf(alt, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)

        assert(alt:ldMoveOwn(xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 31, xi.inv.MOG_SACK) == 'quantity', 'not more than the bag holds')
        assert(alt:ldMoveOwn(xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 30, xi.inv.MOG_SACK) == '', 'all 30 moved')
        saved(alt, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 0)
        saved(alt, xi.inv.MOG_SACK, xi.item.BZTAVIAN_STINGER, 30)
        assert(stackCount(alt, xi.item.BZTAVIAN_STINGER, xi.inv.MOG_SACK) == 3, 'in full stacks: 12, 12, 6')

        slot = slotOf(alt, xi.item.BZTAVIAN_STINGER, xi.inv.MOG_SACK)
        assert(alt:ldMoveGive(main, xi.inv.MOG_SACK, slot, xi.item.BZTAVIAN_STINGER, 25, xi.inv.INVENTORY) == '', '25 sent at once')
        saved(alt, xi.inv.MOG_SACK, xi.item.BZTAVIAN_STINGER, 5)
        saved(main, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 25)
        assert(stackCount(main, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY) == 3, 'arrives as 12, 12, 1')
    end)

    it('combines many single items (the five loose crystals) into one stack', function()
        local alt  = spawn(xi.zone.WEST_RONFAURE)
        local main = spawn(xi.zone.WEST_RONFAURE)
        main:addItem(xi.item.BZTAVIAN_STINGER, 5)
        local slot = slotOf(main, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
        for _ = 1, 5 do
            assert(main:ldMoveGive(alt, xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 1, xi.inv.INVENTORY) == '', 'one at a time')
            local rest = main:findItem(xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
            if rest ~= nil then
                slot = rest:getSlotID()
            end
        end

        assert(stackCount(alt, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY) == 5, 'five loose stacks of 1')
        slot = slotOf(alt, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
        assert(alt:ldMoveGive(main, xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 5, xi.inv.MOG_SACK) == '', 'all five in one command')
        saved(alt, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 0)
        saved(main, xi.inv.MOG_SACK, xi.item.BZTAVIAN_STINGER, 5)
        assert(stackCount(main, xi.item.BZTAVIAN_STINGER, xi.inv.MOG_SACK) == 1, 'one stack of 5')
    end)

    it('moves several pieces of gear one by one', function()
        local alt  = spawn(xi.zone.WEST_RONFAURE)
        local main = spawn(xi.zone.WEST_RONFAURE)
        alt:addItem(xi.item.BRONZE_SWORD)
        alt:addItem(xi.item.BRONZE_SWORD)
        local slot = slotOf(alt, xi.item.BRONZE_SWORD, xi.inv.INVENTORY)
        assert(alt:ldMoveGive(main, xi.inv.INVENTORY, slot, xi.item.BRONZE_SWORD, 2, xi.inv.WARDROBE) == '', 'two swords')
        saved(main, xi.inv.WARDROBE, xi.item.BRONZE_SWORD, 2)
        assert(stackCount(main, xi.item.BRONZE_SWORD, xi.inv.WARDROBE) == 2, 'each its own piece')
        saved(alt, xi.inv.INVENTORY, xi.item.BRONZE_SWORD, 0)
    end)

    it('waits for the receiver to allow it, in either order', function()
        local alt  = spawn(xi.zone.WEST_RONFAURE)
        local main = spawn(xi.zone.NORTH_GUSTABERG)
        alt:addItem(xi.item.BZTAVIAN_STINGER, 2)
        local slot = slotOf(alt, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
        local give = string.format('give %s %d %d %d %d %d', main:getName(), xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 1, xi.inv.INVENTORY)

        run(alt, give)
        saved(alt, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 2)
        saved(main, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 0)

        run(main, string.format('allow %s', alt:getName()))
        saved(alt, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 1)
        saved(main, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 1)

        run(main, string.format('allow %s', alt:getName()))
        saved(main, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 1)

        run(alt, give)
        saved(alt, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 0)
        saved(main, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 2)
    end)

    it('sends gil', function()
        local alt  = spawn(xi.zone.WEST_RONFAURE)
        local main = spawn(xi.zone.NORTH_GUSTABERG)
        alt:setGil(5000)
        main:setGil(100)

        run(main, string.format('allow %s', alt:getName()))
        run(alt, string.format('gil %s 1500', main:getName()))
        assert(alt:getGil() == 3500, string.format('alt has %d gil', alt:getGil()))
        assert(main:getGil() == 1600, string.format('main has %d gil', main:getGil()))

        assert(alt:ldMoveGil(main, 9999) == 'gil', 'not more than it has')
        assert(alt:getGil() == 3500, 'gil unchanged after a refusal')
    end)

    it('never sends gil twice from a stale balance', function()
        local alt  = spawn(xi.zone.WEST_RONFAURE)
        local main = spawn(xi.zone.NORTH_GUSTABERG)
        alt:setGil(5000)
        main:setGil(0)

        -- two sends of 4000 queued before the receiver allows them, as when the launcher still shows the old balance
        run(alt, string.format('gil %s 4000', main:getName()))
        run(alt, string.format('gil %s 4000', main:getName()))
        run(main, string.format('allow %s', alt:getName()))
        assert(alt:getGil() == 1000, string.format('alt has %d gil', alt:getGil()))
        assert(main:getGil() == 4000, string.format('main has %d gil', main:getGil()))

        -- and again with the allow already there
        run(alt, string.format('gil %s 4000', main:getName()))
        assert(alt:getGil() == 1000, string.format('alt has %d gil after the third send', alt:getGil()))
        assert(main:getGil() == 4000, string.format('main has %d gil after the third send', main:getGil()))
    end)

    -- consolidate: every stack of an item in a character's own bags into one bag
    local function stacksIn(player, bag, itemId)
        local out = {}
        for _, item in ipairs(player:findItems(itemId, bag)) do
            table.insert(out, item:getQuantity())
        end

        table.sort(out, function(a, b)
            return a > b
        end)

        return table.concat(out, ',')
    end

    it('gathers an item from every bag into one, in full stacks', function()
        local player = spawn(xi.zone.WEST_RONFAURE)
        local spread =
        {
            { xi.inv.INVENTORY,   5 },
            { xi.inv.MOG_SACK,    12 },
            { xi.inv.MOG_SATCHEL, 7 },
            { xi.inv.MOG_SAFE,    3 },
        }
        for _, place in ipairs(spread) do
            player:addItem(xi.item.BZTAVIAN_STINGER, place[2])
            local slot = slotOf(player, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
            if place[1] ~= xi.inv.INVENTORY then
                assert(player:ldMoveOwn(xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, place[2], place[1]) == '', 'spread out')
            end
        end

        saved(player, xi.inv.MOG_SAFE, xi.item.BZTAVIAN_STINGER, 3)
        run(player, string.format('gather %d %d', xi.item.BZTAVIAN_STINGER, xi.inv.MOG_SAFE))
        saved(player, xi.inv.MOG_SAFE, xi.item.BZTAVIAN_STINGER, 27)
        assert(stacksIn(player, xi.inv.MOG_SAFE, xi.item.BZTAVIAN_STINGER) == '12,12,3', string.format('safe stacks %s', stacksIn(player, xi.inv.MOG_SAFE, xi.item.BZTAVIAN_STINGER)))
        saved(player, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 0)
        saved(player, xi.inv.MOG_SACK, xi.item.BZTAVIAN_STINGER, 0)
        saved(player, xi.inv.MOG_SATCHEL, xi.item.BZTAVIAN_STINGER, 0)

        -- all in one place now
        local result = player:ldMoveGather(xi.item.BZTAVIAN_STINGER, xi.inv.MOG_SAFE)
        assert(result == 'together', string.format('nothing left to gather: %s', result))
    end)

    it('refuses to gather when the bag has no room for all of it', function()
        local player = spawn(xi.zone.WEST_RONFAURE)
        player:addItem(xi.item.BZTAVIAN_STINGER, 12)
        player:addItem(xi.item.BZTAVIAN_STINGER, 12)
        local slot = slotOf(player, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
        assert(player:ldMoveOwn(xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 12, xi.inv.MOG_SACK) == '', 'one stack to the sack')

        -- a satchel with one free slot can't take two full stacks
        bagSize(player, xi.inv.MOG_SATCHEL, 1)
        local result = player:ldMoveGather(xi.item.BZTAVIAN_STINGER, xi.inv.MOG_SATCHEL)
        assert(result == 'full', string.format('no room: %s', result))
        saved(player, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 12)
        saved(player, xi.inv.MOG_SACK, xi.item.BZTAVIAN_STINGER, 12)
    end)

    it('gathers gear piece by piece and leaves equipped gear where it is', function()
        local player = spawn(xi.zone.WEST_RONFAURE)
        for _ = 1, 3 do
            player:addItem(xi.item.BRONZE_SWORD, 1)
        end

        player:equipItem(xi.item.BRONZE_SWORD, nil, xi.slot.MAIN)
        local equipped = player:getEquippedItem(xi.slot.MAIN):getSlotID()
        local bags = { xi.inv.MOG_SACK, xi.inv.MOG_SATCHEL }
        for _, bag in ipairs(bags) do
            for _, item in ipairs(player:findItems(xi.item.BRONZE_SWORD, xi.inv.INVENTORY)) do
                if item:getSlotID() ~= equipped then
                    assert(player:ldMoveOwn(xi.inv.INVENTORY, item:getSlotID(), xi.item.BRONZE_SWORD, 1, bag) == '', 'spread out')
                    break
                end
            end
        end

        local result, moved, skipped = player:ldMoveGather(xi.item.BRONZE_SWORD, xi.inv.WARDROBE)
        assert(result == '' and moved == 2 and skipped == 1, string.format('gathered %s %d %d', result, moved, skipped))
        saved(player, xi.inv.WARDROBE, xi.item.BRONZE_SWORD, 2)
        saved(player, xi.inv.INVENTORY, xi.item.BRONZE_SWORD, 1)
        assert(player:ldMoveGather(xi.item.BZTAVIAN_STINGER, xi.inv.WARDROBE) == 'wardrobe', 'materials stay out of wardrobes')
    end)

    it('never merges stacks signed by different crafters', function()
        local player = spawn(xi.zone.WEST_RONFAURE)
        player:addItem({ id = xi.item.BZTAVIAN_STINGER, quantity = 4, signature = 'Alpha' })
        player:addItem({ id = xi.item.BZTAVIAN_STINGER, quantity = 5, signature = 'Beta' })
        local slot = slotOf(player, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
        local qty = player:findItem(xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY):getQuantity()
        assert(player:ldMoveOwn(xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, qty, xi.inv.MOG_SACK) == '', 'one to the sack')

        run(player, string.format('gather %d %d', xi.item.BZTAVIAN_STINGER, xi.inv.MOG_SATCHEL))
        assert(stacksIn(player, xi.inv.MOG_SATCHEL, xi.item.BZTAVIAN_STINGER) == '5,4', string.format('two stacks kept apart: %s', stacksIn(player, xi.inv.MOG_SATCHEL, xi.item.BZTAVIAN_STINGER)))
        local names = {}
        for _, item in ipairs(player:findItems(xi.item.BZTAVIAN_STINGER, xi.inv.MOG_SATCHEL)) do
            names[item:getSignature()] = item:getQuantity()
        end

        assert(names.Alpha == 4 and names.Beta == 5, 'each keeps its signature')
    end)

    -- into and out of the character's own Online Storage (needs the LD Web Vault module)
    describe('Online Storage', function()
        local savedEnabled
        local savedSettings
        local players = {}

        -- the vault entries of an item: their counts, oldest first
        local function entries(player, itemId)
            local out = {}
            for _, entry in ipairs(player:webVaultList()) do
                if entry.itemId == itemId then
                    table.insert(out, entry.quantity)
                end
            end

            return table.concat(out, ',')
        end

        local function vaultPlayer()
            local player = spawn(xi.zone.WEST_RONFAURE)
            WebVaultTestPurge(player:getID())
            table.insert(players, player)
            return player
        end

        setup(function()
            local s       = xi.webVault.settings
            savedEnabled  = GetServerVariable('web_vault_enabled')
            savedSettings = { s.MAX_ITEMS, s.ALLOW_EX, s.BLOCKED_ZONES }
        end)

        before_each(function()
            SetServerVariable('web_vault_enabled', 1)
        end)

        after_each(function()
            local s = xi.webVault.settings
            s.MAX_ITEMS, s.ALLOW_EX, s.BLOCKED_ZONES = savedSettings[1], savedSettings[2], savedSettings[3]
            for _, player in ipairs(players) do
                WebVaultTestPurge(player:getID())
            end

            players = {}
        end)

        teardown(function()
            SetServerVariable('web_vault_enabled', savedEnabled)
        end)

        it('stores part of a stack and takes it back out to any bag', function()
            local player = vaultPlayer()
            player:addItem(xi.item.BZTAVIAN_STINGER, 12)
            local slot = slotOf(player, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
            assert(player:ldMoveOwn(xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER, 12, xi.inv.MOG_SACK) == '', 'into the sack')
            slot = slotOf(player, xi.item.BZTAVIAN_STINGER, xi.inv.MOG_SACK)

            run(player, string.format('store %d %d %d 5', xi.inv.MOG_SACK, slot, xi.item.BZTAVIAN_STINGER))
            saved(player, xi.inv.MOG_SACK, xi.item.BZTAVIAN_STINGER, 7)
            assert(entries(player, xi.item.BZTAVIAN_STINGER) == '5', string.format('vault holds %s', entries(player, xi.item.BZTAVIAN_STINGER)))
            assert(WebVaultTestLogCount(player:getID(), 'store') == 1, 'storing is logged')

            run(player, string.format('take %d 5 %d', xi.item.BZTAVIAN_STINGER, xi.inv.MOG_SATCHEL))
            saved(player, xi.inv.MOG_SATCHEL, xi.item.BZTAVIAN_STINGER, 5)
            assert(entries(player, xi.item.BZTAVIAN_STINGER) == '', 'vault empty again')
            assert(WebVaultTestLogCount(player:getID(), 'withdraw') == 1, 'taking out is logged')
        end)

        it('stores several stacks at once and takes out part of them', function()
            local player = vaultPlayer()
            for _, qty in ipairs({ 12, 12, 6 }) do
                player:addItem(xi.item.BZTAVIAN_STINGER, qty)
            end

            saved(player, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 30)
            local slot = slotOf(player, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
            run(player, string.format('store %d %d %d 30', xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER))
            saved(player, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 0)
            assert(player:webVaultCount() == 3, string.format('one entry per stack, got %d', player:webVaultCount()))

            -- 20 of 30: the oldest entries first, the last one split
            run(player, string.format('take %d 20 %d', xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY))
            saved(player, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 20)
            local left = 0
            for _, entry in ipairs(player:webVaultList()) do
                left = left + entry.quantity
            end

            assert(left == 10, string.format('10 left in the vault, got %d', left))

            -- more than is left: nothing moves
            assert(player:ldMoveWithdraw(xi.item.BZTAVIAN_STINGER, 11, xi.inv.INVENTORY) == 'vaultquantity', 'not more than is stored')
            saved(player, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 20)
        end)

        it('follows the Vault Moogle\'s rules and the storage settings', function()
            local player = vaultPlayer()
            player:addItem(xi.item.BZTAVIAN_STINGER, 3)
            player:addItem(xi.item.WARP_RING, 1)
            local slot = slotOf(player, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
            local line = string.format('store %d %d %d 3', xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER)

            -- a zone the moogle can't come to
            xi.webVault.settings.BLOCKED_ZONES = { player:getZoneID() }
            run(player, line)
            saved(player, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 3)
            xi.webVault.settings.BLOCKED_ZONES = {}

            -- Online Storage turned off
            SetServerVariable('web_vault_enabled', 0)
            run(player, line)
            saved(player, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 3)
            SetServerVariable('web_vault_enabled', 1)

            -- no room
            xi.webVault.settings.MAX_ITEMS = 0
            run(player, line)
            saved(player, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 3)
            xi.webVault.settings.MAX_ITEMS = savedSettings[1]

            -- Ex items when the settings refuse them
            xi.webVault.settings.ALLOW_EX = false
            local ring = slotOf(player, xi.item.WARP_RING, xi.inv.INVENTORY)
            run(player, string.format('store %d %d %d 1', xi.inv.INVENTORY, ring, xi.item.WARP_RING))
            saved(player, xi.inv.INVENTORY, xi.item.WARP_RING, 1)
            assert(player:webVaultCount() == 0, 'nothing stored')

            -- and when all is well it goes in
            run(player, line)
            saved(player, xi.inv.INVENTORY, xi.item.BZTAVIAN_STINGER, 0)
            assert(player:webVaultCount() == 1, 'stored')
        end)

        it('keeps the wardrobe and Rare rules when taking out', function()
            local player = vaultPlayer()
            player:addItem(xi.item.BZTAVIAN_STINGER, 2)
            player:addItem(xi.item.WARP_RING, 1)
            local slot = slotOf(player, xi.item.BZTAVIAN_STINGER, xi.inv.INVENTORY)
            run(player, string.format('store %d %d %d 2', xi.inv.INVENTORY, slot, xi.item.BZTAVIAN_STINGER))
            local ring = slotOf(player, xi.item.WARP_RING, xi.inv.INVENTORY)
            run(player, string.format('store %d %d %d 1', xi.inv.INVENTORY, ring, xi.item.WARP_RING))
            assert(player:webVaultCount() == 2, 'both stored')

            assert(player:ldMoveWithdraw(xi.item.BZTAVIAN_STINGER, 2, xi.inv.WARDROBE) == 'wardrobe', 'only gear in a wardrobe')
            player:addItem(xi.item.WARP_RING, 1)
            assert(player:ldMoveWithdraw(xi.item.WARP_RING, 1, xi.inv.MOG_SACK) == 'rare', 'not a second Rare item')
            assert(player:webVaultCount() == 2, 'both still stored')
        end)

        it('can\'t store what is equipped', function()
            local player = vaultPlayer()
            player:addItem(xi.item.BRONZE_SWORD, 1)
            local slot = slotOf(player, xi.item.BRONZE_SWORD, xi.inv.INVENTORY)
            player:equipItem(xi.item.BRONZE_SWORD, nil, xi.slot.MAIN)
            assert(player:ldMoveStore(xi.inv.INVENTORY, slot, xi.item.BRONZE_SWORD, 1, { maxItems = 10 }) == 'busy', 'equipped stays')
            assert(player:webVaultCount() == 0, 'nothing stored')
        end)

        it('takes out the entry picked in the launcher first, piece by piece for gear', function()
            local player = vaultPlayer()
            for _ = 1, 3 do
                player:addItem(xi.item.BRONZE_SWORD, 1)
            end

            local slot = slotOf(player, xi.item.BRONZE_SWORD, xi.inv.INVENTORY)
            run(player, string.format('store %d %d %d 3', xi.inv.INVENTORY, slot, xi.item.BRONZE_SWORD))
            saved(player, xi.inv.INVENTORY, xi.item.BRONZE_SWORD, 0)
            local list = player:webVaultList()
            assert(#list == 3, string.format('one entry per sword, got %d', #list))

            -- the middle one, as if its row was picked
            local picked = list[2].id
            run(player, string.format('take %d 1 %d %d', xi.item.BRONZE_SWORD, xi.inv.MOG_SACK, picked))
            saved(player, xi.inv.MOG_SACK, xi.item.BRONZE_SWORD, 1)
            local left = {}
            for _, entry in ipairs(player:webVaultList()) do
                table.insert(left, entry.id)
            end

            assert(#left == 2 and left[1] == list[1].id and left[2] == list[3].id, 'the picked entry went, the others stayed')

            -- an entry that isn't there: the oldest instead
            run(player, string.format('take %d 1 %d 999999999', xi.item.BRONZE_SWORD, xi.inv.MOG_SACK))
            saved(player, xi.inv.MOG_SACK, xi.item.BRONZE_SWORD, 2)
            local last = player:webVaultList()
            assert(#last == 1 and last[1].id == list[3].id, 'the oldest went next')
        end)
    end)
end)
