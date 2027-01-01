-- LD core patch 183: retail magical weaponskill base damage on the 99 path
describe('Magical weaponskill base damage', function()
    local params =
    {
        ftpMod     = { 2.0, 2.0, 2.0 },
        ele        = xi.element.WIND,
        skill      = xi.skill.DAGGER,
        includemab = true,
    }

    -- Everything after the base damage is stubbed to 1x, so only the base, fTP, dSTAT and MDMG remain
    local function useWeaponskill(levelCap, weaponId)
        local player = xi.test.world:spawnPlayer({ zone = xi.zone.CRAWLERS_NEST_S, job = xi.job.THF, level = 99 })
        player:setCharVar('Ratio', 3) -- LD 75 Cap warps characters without one to the setup deck
        player:setCharVar('LevelCap', levelCap)
        player:addItem(weaponId)
        player:equipItem(weaponId, nil, xi.slot.MAIN)
        player:addMod(xi.mod.MAGIC_DAMAGE, 50)

        local mob = GetMobByID(17478063) -- Apex_Lugcrawler
        mob:spawn()

        stub('xi.combat.physical.calculateWSC', 0)
        stub('xi.combat.physical.calculateFTPBonus', 0)
        stub('addBonusesAbility', function(caster, ele, target, dmg)
            return dmg
        end)

        stub('xi.combat.magicHitRate.calculateResistRate', 1)
        stub('xi.combat.damage.calculateDamageAdjustment', 1)
        stub('xi.spells.damage.calculateAbsorption', 1)
        stub('xi.spells.damage.calculateNullification', 1)

        local finalDmg = nil
        stub('xi.weaponskills.takeWeaponskillDamage', function(defender, attacker, wsParams, primaryMsg, attack, wsResults)
            finalDmg = wsResults.finalDmg
            return finalDmg
        end)

        xi.weaponskills.doMagicWeaponskill(player, mob, xi.weaponskill.AEOLIAN_EDGE, params, 1000, nil, nil)

        local fint = math.floor(utils.clamp(8 + (player:getStat(xi.mod.INT) - mob:getStat(xi.mod.INT)) / 2, -32, 32))

        return finalDmg, fint, player:getMod(xi.mod.MAGIC_DAMAGE)
    end

    it('uses 152 + 2.45 per item level above 99, then adds dSTAT and Magic Damage after fTP', function()
        local dmg, fint, mdmg = useWeaponskill(99, xi.item.TAURET) -- iLvl 119, Magic Damage +217 of its own
        local expected = (152 + 49) * 2 + fint + mdmg

        assert(dmg == expected, string.format('iLvl 119 dealt %s, expected %d', tostring(dmg), expected))
    end)

    it('uses 5 + 1.5 per level for a weapon without item level', function()
        local dmg, fint = useWeaponskill(99, xi.item.BRONZE_DAGGER)
        local expected  = 152 * 2 + fint + 50

        assert(dmg == expected, string.format('no iLvl dealt %s, expected %d', tostring(dmg), expected))
    end)

    it('keeps Level + 2 with dSTAT inside fTP on the 75 path', function()
        local dmg, fint = useWeaponskill(75, xi.item.TAURET)
        local expected  = (99 + 2 + fint) * 2

        assert(dmg == expected, string.format('75 path dealt %s, expected %d', tostring(dmg), expected))
    end)
end)
