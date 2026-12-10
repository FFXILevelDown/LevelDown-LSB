-- LD Player Appreciation Campaign (content/LD Gratitude Campaign) and the Mog Bonanza gear it hands out
-- (lua/globals/dealer_moogle_kupons_tvr.lua, lua/globals/mog_bonanza_weapons.lua, sql/mog_bonanza_gear.sql).
-- xi_test shares the local xidb: the campaign runs here under its own id (TEST_ID), never the live one.
describe('LD Gratitude Campaign', function()
    local gc      = xi.ld.gratitude
    local TEST_ID = 9001
    local real

    local function spawn(zone)
        local player = xi.test.world:spawnPlayer({ zone = zone or xi.zone.WEST_RONFAURE, job = xi.job.WAR, level = 99 })
        player:setCharVar('Ratio', 3) -- LD 75 Cap warps characters without one to the setup deck
        player:setCharVar('LevelCap', 99)
        player:ldGratitudeSet(TEST_ID, 0, 0) -- xi_test characters share one account: start every test at day 0
        return player
    end

    local function entries(value)
        if not value then
            return {}
        end

        if value.item or value.currency then
            return { value }
        end

        return value
    end

    before_each(function()
        real = gc.settings
        local s = {}
        for k, v in pairs(real) do
            s[k] = v
        end

        s.id       = TEST_ID
        s.enabled  = true
        s.startJst = { year = 2000, month = 1, day = 1 }
        s.endJst   = { year = 2099, month = 12, day = 31 }
        gc.settings = s
    end)

    after_each(function()
        gc.settings = real
        gc.rewards  = nil
    end)

    it('has 45 days that add up to the agreed totals', function()
        local rewards = gc.getRewards()
        local totals  = {}
        local aby     = 0

        for day = 1, 45 do
            local reward = rewards[day]
            assert(reward, 'day ' .. day .. ' missing')

            for _, entry in ipairs(entries(reward.main)) do
                local key = entry.currency or entry.item
                totals[key] = (totals[key] or 0) + entry.qty

                if entry.item then
                    local exists = LdGratitudeItemInfo(entry.item)
                    assert(exists, string.format('day %d: item %d does not exist', day, entry.item))
                end
            end

            for _, entry in ipairs(entries(reward.extra)) do
                if entry.item == ld.item.MOG_KUPON_I_ABY then
                    aby = aby + 1
                end
            end
        end

        local want =
        {
            gallimaufry  = 50000, wb_units = 20000, escha_beads = 30000, mog_segments = 25000,
            escha_silt   = 75000, hallmarks = 15000, wb_points = 5000,
            [ld.item.ETCHED_MEMORY]        = 75,
            [ld.item.RAKAZNAR_SAPPHIRE]    = 5,
            [ld.item.MOG_KUPON_I_AF119]    = 5,
            [ld.item.MOG_KUPON_I_RME]      = 5,
            [ld.item.MOG_KUPON_A_E2]       = 2,
            [ld.item.MOG_KUPON_A_SYW]      = 5,
            [ld.item.MOG_KUPON_I_AF109]    = 5,
            [ld.item.PLATE_OF_HEAVY_METAL] = 500,
            [ld.item.RIFTBORN_BOULDER]     = 150,
            [ld.item.MOG_KUPON_W_MOGB]     = 1,
            [ld.item.MOG_KUPON_W_PULSE]    = 1,
        }

        for key, qty in pairs(want) do
            assert(totals[key] == qty, string.format('%s: total %s, expected %d', tostring(key), tostring(totals[key]), qty))
        end

        assert(totals[ld.item.RAKAZNAR_STARSTONE] == nil, 'Starstone should be gone')
        assert(aby == 25, 'Kupon I-Aby on ' .. aby .. ' days, expected 25')
        assert(rewards[45].main.item == ld.item.MOG_KUPON_W_MOGB, 'day 45 is not Kupon W-MOGB')
    end)

    it('runs only inside its JST dates', function()
        gc.settings.startJst = { year = 2026, month = 12, day = 1 }
        gc.settings.endJst   = { year = 2027, month = 1, day = 31 }

        local first = gc.jstDayStart(gc.settings.startJst)
        local last  = gc.jstDayStart(gc.settings.endJst) + 86400

        assert(first == 1796050800, 'Dec 1 2026 00:00 JST should be 2026-11-30 15:00 UTC, got ' .. first)
        assert(not gc.isRunning(first - 1), 'running before the start')
        assert(gc.isRunning(first), 'not running on the first day')
        assert(gc.isRunning(last - 1), 'not running on the last day')
        assert(not gc.isRunning(last), 'still running after the end')

        gc.settings.enabled = false
        assert(not gc.isRunning(first), 'running while disabled')
    end)

    it('gives day 1 once per JST day, with Kupon I-Aby', function()
        local player   = spawn()
        local segments = player:getCurrency('mog_segments')

        gc.onLogin(player, false)
        local days = player:ldGratitudeStatus(TEST_ID)
        assert(days == 1, 'days ' .. days .. ' after the first login')
        assert(player:getCurrency('mog_segments') - segments == 25000, 'Mog Segments not given')
        assert(player:hasItem(ld.item.MOG_KUPON_I_ABY), 'Kupon I-Aby not given')

        gc.onLogin(player, false)
        days = player:ldGratitudeStatus(TEST_ID)
        assert(days == 1, 'a second login on the same day counted again (' .. days .. ')')
    end)

    it('pays a Sapphire day and splits big stacks', function()
        local player = spawn()
        local galli  = player:getCurrency('gallimaufry')

        player:ldGratitudeSet(TEST_ID, 1, 0)
        gc.onLogin(player, false)
        assert(player:hasItem(ld.item.RAKAZNAR_SAPPHIRE), 'day 2: no Sapphire')
        assert(player:getCurrency('gallimaufry') - galli == 10000, 'day 2: Gallimaufry not given')

        player:ldGratitudeSet(TEST_ID, 5, 0)
        gc.onLogin(player, false)
        local metal = player:getItemCount(ld.item.PLATE_OF_HEAVY_METAL)
        assert(metal == 250, 'day 6: ' .. metal .. ' Heavy Metal, expected 250 (3 stacks)')
    end)

    it('adds World Boss Units and caps Escha Beads', function()
        local player = spawn()
        local units  = player:getCharVar('[WB]Units')

        player:ldGratitudeSet(TEST_ID, 15, 0)
        gc.onLogin(player, false)
        assert(player:getCharVar('[WB]Units') - units == 10000, 'day 16: World Boss Units not added')

        player:setCurrency('escha_beads', 60000)
        player:ldGratitudeSet(TEST_ID, 4, 0)
        gc.onLogin(player, false)
        assert(player:getCurrency('escha_beads') == 65535, 'beads not capped at 65535: ' .. player:getCurrency('escha_beads'))
    end)

    it('takes the day back when the reward cannot be delivered', function()
        local player = spawn()
        local saved  = gc.getRewards()[1]

        gc.rewards[1] = { track = 'test', main = { item = 65000, qty = 1 } } -- no such item
        gc.onLogin(player, false)
        gc.rewards[1] = saved

        local days = player:ldGratitudeStatus(TEST_ID)
        assert(days == 0, 'failed delivery still counted the day (' .. days .. ')')

        gc.onLogin(player, false)
        days = player:ldGratitudeStatus(TEST_ID)
        assert(days == 1, 'the next login did not give day 1 (' .. days .. ')')
    end)

    it('uses the backup when a Rare main reward is already owned', function()
        local player = spawn()
        local reward = { main = { item = ld.item.DENSE_CLUSTER, qty = 1 }, backup = { item = ld.item.PINCH_OF_RIFTCINDER, qty = 30 } }

        local chosen, usedBackup = gc.chooseEntries(player, reward)
        assert(chosen[1].item == ld.item.DENSE_CLUSTER and not usedBackup, 'main not chosen for a new owner')

        player:addItem(ld.item.DENSE_CLUSTER)
        chosen, usedBackup = gc.chooseEntries(player, reward)
        assert(chosen[1].item == ld.item.PINCH_OF_RIFTCINDER and usedBackup, 'backup not chosen when the Rare item is owned')
    end)

    it('stops after day 45', function()
        local player = spawn()

        player:ldGratitudeSet(TEST_ID, 45, 0)
        gc.onLogin(player, false)
        local days = player:ldGratitudeStatus(TEST_ID)
        assert(days == 45, 'went past 45: ' .. days)
    end)
end)

describe('Mog Bonanza gear', function()
    local DEALER_PSD  = 17727626
    local EXCHANGE_CS = 830

    local function spawn(zone, job)
        local player = xi.test.world:spawnPlayer({ zone = zone or xi.zone.WEST_RONFAURE, job = job or xi.job.WAR, level = 99 })
        player:setCharVar('Ratio', 3)
        player:setCharVar('LevelCap', 99)
        return player
    end

    local function mod(itemId, modId)
        return GetReadOnlyItem(itemId):getMod(modId)
    end

    it('has the W-MOGB lines that are plain mods', function()
        assert(mod(ld.item.ONION_SWORD_III, xi.mod.ADDS_WEAPONSKILL) == xi.weaponskill.FAST_BLADE_II, 'Onion Sword III: no Fast Blade II')
        assert(mod(ld.item.ONION_SWORD_III, xi.mod.SHIELDBLOCKRATE) == 10, 'Onion Sword III: no block rate')
        assert(mod(ld.item.DRAGON_FANGS, xi.mod.ADDS_WEAPONSKILL) == xi.weaponskill.DRAGON_BLOW, 'Dragon Fangs: no Dragon Blow')
        assert(mod(ld.item.ICE_BRAND, xi.mod.ITEM_ADDEFFECT_CHANCE) == 100, 'Ice Brand: additional effect never procs')
        assert(mod(ld.item.FLAMETONGUE, xi.mod.DAMAGE_LIMITP) == 5, 'Flametongue: no PDL')
        assert(mod(ld.item.HEBOS_SPEAR, xi.mod.WS_MND_BONUS) == 10, "Hebo's Spear: no WS MND")
        assert(mod(ld.item.YAGYU_DARKBLADE, xi.mod.UTSUSEMI_AOE) == 1, 'Yagyu Darkblade: no area Utsusemi')
        assert(mod(ld.item.SAVE_THE_QUEEN_III, xi.mod.COVER_DURATION) == 30, 'Save the Queen III: no Cover duration')
        assert(mod(ld.item.PREMIUM_HEART, xi.mod.CHAKRA_MULT) == 50, 'Premium Heart: no Chakra potency')
        assert(mod(ld.item.MIRACLE_CHEER, xi.mod.MAXIMUM_SONGS_BONUS) == 1, 'Miracle Cheer: no extra song')
        assert(mod(ld.item.DIAMOND_ASPIS, xi.mod.SHIELD) == 129, 'Diamond Aspis: no shield skill')
        assert(mod(ld.item.TENKOMARU, xi.mod.DEX) == 15, 'Tenkomaru: no DEX')
        assert(mod(ld.item.GUSTERION, xi.mod.ITEM_ADDEFFECT_STATUS) == xi.effect.BLINK, 'Gusterion: no Blink')
    end)

    it('has stats on Nukumi +3 and Peltast +3', function()
        assert(mod(ld.item.NUKUMI_CABASSET_P3, xi.mod.DEF) == 132, 'Nukumi Cabasset +3 DEF')
        assert(mod(ld.item.PELTASTS_PLACKART_P3, xi.mod.DAMAGE_LIMITP) == 10, "Peltast's Plackart +3 PDL")
    end)

    it("Artemis's Bow +2 Barehanded latent follows the main slot", function()
        local player = spawn(nil, xi.job.RNG)
        player:addItem(ld.item.ARTEMISS_BOW_P2)
        player:addItem(xi.item.BRONZE_DAGGER)

        player:equipItem(ld.item.ARTEMISS_BOW_P2, nil, xi.slot.RANGED)
        local bare = player:getMod(xi.mod.RACC)

        player:equipItem(xi.item.BRONZE_DAGGER, nil, xi.slot.MAIN)
        local armed = player:getMod(xi.mod.RACC)

        assert(bare - armed == 80, string.format('Ranged Accuracy barehanded %d, with a dagger %d (expected 80 apart)', bare, armed))
    end)

    it('second Dealer Moogle redeems W-MOGB and I-Aby', function()
        local player = spawn(xi.zone.PORT_SAN_DORIA)
        local npc    = GetNPCByID(DEALER_PSD)
        assert(npc, 'Port San d\'Oria second Dealer Moogle not found')

        local finish = xi.zones.Port_San_dOria.npcs.Dealer_Moogle.onEventFinish

        player:addKeyItem(xi.keyItem.MOG_KUPON_W_MOGB)
        player:setLocalVar('[Dealer2]event', 1)
        finish(player, EXCHANGE_CS, 13 + bit.lshift(4, 8), npc) -- 4th weapon: Zanmato +2
        assert(player:hasItem(ld.item.ZANMATO_P2), 'W-MOGB choice 4 did not give Zanmato +2')
        assert(not player:hasKeyItem(xi.keyItem.MOG_KUPON_W_MOGB), 'W-MOGB key item was kept')

        player:addKeyItem(xi.keyItem.MOG_KUPON_I_ABY)
        player:setLocalVar('[Dealer2]event', 1)
        finish(player, EXCHANGE_CS, 5 + bit.lshift(4, 8), npc) -- 4th material: Helm of Briareus
        assert(player:getItemCount(ld.item.HELM_OF_BRIAREUS) == 2, 'I-Aby choice 4 did not give 2 Helm of Briareus')

        -- Backing out keeps the kupon
        player:addKeyItem(xi.keyItem.MOG_KUPON_I_ABY)
        player:setLocalVar('[Dealer2]event', 1)
        finish(player, EXCHANGE_CS, 5, npc)
        assert(player:hasKeyItem(xi.keyItem.MOG_KUPON_I_ABY), 'backing out took the I-Aby key item')
    end)

    it('reduceRecast shortens a running recast only', function()
        local player = spawn()

        assert(not player:reduceRecast(xi.recast.ABILITY, 15, 1), 'reduced a recast that was not running')
        player:addRecast(xi.recast.ABILITY, 15, 60)
        assert(player:reduceRecast(xi.recast.ABILITY, 15, 1), 'did not reduce a running recast')
        assert(player:hasRecast(xi.recast.ABILITY, 15), 'recast vanished after a 1 s cut')
        assert(player:reduceRecast(xi.recast.ABILITY, 15, 120), 'did not cut a recast to zero')
        assert(not player:hasRecast(xi.recast.ABILITY, 15), 'recast still running after a 120 s cut')
    end)

    it('core callbacks leave other weapons alone', function()
        local player = spawn()
        assert(xi.ld.bonanzaWeapons.onKickDamage(player, player, 100) == 100, 'kick damage changed without Dragon Fangs')
        assert(xi.ld.bonanzaWeapons.onCounterDamage(player, player, 100) == 100, 'counter damage changed without a bonanza weapon')
    end)
end)
