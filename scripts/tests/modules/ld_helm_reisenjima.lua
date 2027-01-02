-- LD Reisenjima HELM NMs (modules/LevelDown Custom Modules/lua/zones/Reisenjima/mobs and
-- lua/actions/mobskills/helm_reisenjima.lua): TP and aura tuning, and waits between charm and gear-strip moves
describe('LD Reisenjima HELM NMs', function()
    local ALBUMEN     = 17969784
    local ERINYS      = 17969850
    local ONYCHOPHORA = 17969823
    local SCHAH       = 17969763
    local TELES       = 17969709
    local VINIPATA    = 17969742
    local ZERDE       = 17969712

    local TELES_INVINCIBLE = 1 -- first entry of Teles.lua's modes

    local player

    local spawnHelm = function(mobId)
        local mob = SpawnMob(mobId)
        assert(mob, string.format('HELM mob %d did not spawn', mobId))
        mob:setPos(player:getXPos(), player:getYPos(), player:getZPos(), 0)

        return mob
    end

    local fakeSkill = function(skillId)
        return
        {
            getID = function()
                return skillId
            end,

            setMsg = function()
            end,
        }
    end

    before_each(function()
        player = xi.test.world:spawnPlayer({ zone = xi.zone.REISENJIMA, job = xi.job.WAR, level = 99 })
        player:addStatusEffect(xi.effect.CONFRONTATION, { power = 2, duration = 0, origin = player })
    end)

    it('Phaeosynthesis gives 100 TP and 50 HP per tick', function()
        local albumen = spawnHelm(ALBUMEN)
        local regain  = albumen:getMod(xi.mod.REGAIN)

        xi.actions.mobskills.phaeosynthesis.onMobWeaponSkill(albumen, albumen, fakeSkill(xi.mobSkill.PHAEOSYNTHESIS), nil)

        assert(albumen:getMod(xi.mod.REGAIN) - regain == 100, 'Phaeosynthesis Regain is not 100 TP per tick')
        assert(albumen:getStatusEffect(xi.effect.REGEN):getPower() == 50, 'Phaeosynthesis Regen is not 50 HP per tick')

        DespawnMob(ALBUMEN)
    end)

    it('Yaksha stance adds 50 TP per tick', function()
        local vinipata = spawnHelm(VINIPATA)
        local regain   = vinipata:getMod(xi.mod.REGAIN)

        xi.actions.mobskills.yaksha_stance.onMobWeaponSkill(vinipata, vinipata, fakeSkill(xi.mobSkill.YAKSHA_STANCE), nil)

        assert(vinipata:getMod(xi.mod.REGAIN) - regain == 50, 'Yaksha stance Regain is not 50 TP per tick')

        DespawnMob(VINIPATA)
    end)

    it('Teles Invincible aura is Dia for 30 HP per tick', function()
        local teles = spawnHelm(TELES)
        local fight = xi.zones.Reisenjima.mobs.Teles.onMobFight

        -- Teles picks one of three two-hours at random when she crosses an HP threshold
        for _ = 1, 100 do
            teles:setLocalVar('Mode', 0)
            teles:setLocalVar('Threshold', 0)
            teles:setHP(math.floor(teles:getMaxHP() * 0.78))
            fight(teles, player)

            if teles:getLocalVar('Mode') == TELES_INVINCIBLE then
                break
            end
        end

        assert(teles:getLocalVar('Mode') == TELES_INVINCIBLE, 'Teles never picked Invincible')

        teles:setLocalVar('HelmAuraNext', 0)
        fight(teles, player)

        local dia = player:getStatusEffect(xi.effect.DIA)
        assert(dia and dia:getPower() == 30, 'Teles Dia aura is not 30 HP per tick')

        DespawnMob(TELES)
    end)

    it('Schah never uses a two-hour on a timer', function()
        local schah = spawnHelm(SCHAH)

        xi.zones.Reisenjima.mobs.Schah.onMobEngage(schah, player)
        xi.zones.Reisenjima.mobs.Schah.onMobFight(schah, player)

        assert(schah:getLocalVar('NextTwoHour') == 0, 'Schah set a two-hour timer')
        assert(schah:actionQueueEmpty(), 'Schah queued a move on engage')

        DespawnMob(SCHAH)
    end)

    it('Zerde waits 150 to 240 seconds between Just Desserts', function()
        local zerde = spawnHelm(ZERDE)

        xi.zones.Reisenjima.mobs.Zerde.onMobEngage(zerde, player)

        local wait = zerde:getLocalVar('JustDessertsNext') - xi.helm.now()
        assert(wait >= 149 and wait <= 240, string.format('Zerde waits %d seconds for the next Just Desserts', wait))

        DespawnMob(ZERDE)
    end)

    it('Erinys aura hurts without a visible move', function()
        local erinys = spawnHelm(ERINYS)
        local hp     = player:getHP()

        erinys:setLocalVar('ReavingAura', 1)
        erinys:setLocalVar('AuraEnds', xi.helm.now() + 100)
        erinys:setLocalVar('NextPulse', 0)
        xi.zones.Reisenjima.mobs.Erinys.onMobFight(erinys, player)

        assert(player:getHP() < hp, 'Erinys aura did no damage')
        assert(erinys:actionQueueEmpty(), 'Erinys aura queued a move')

        DespawnMob(ERINYS)
    end)

    it('Enthrall waits 90 seconds before the next charm', function()
        local schah = spawnHelm(SCHAH)
        local skill = fakeSkill(xi.mobSkill.ENTHRALL)
        local check = xi.actions.mobskills.enthrall.onMobSkillCheck

        schah:setHP(math.floor(schah:getMaxHP() * 0.4))
        assert(check(player, schah, skill) == 0, 'Schah cannot use Enthrall below 51% HP')

        xi.actions.mobskills.enthrall.onMobWeaponSkill(schah, schah, skill, nil)
        assert(check(player, schah, skill) == 1, 'Schah can use Enthrall again right away')

        schah:setLocalVar('HelmCooldown_Enthrall', xi.helm.now() - 1)
        assert(check(player, schah, skill) == 0, 'Enthrall is still waiting after its cooldown')

        DespawnMob(SCHAH)
    end)

    it('Entice waits 90 seconds before the next charm', function()
        local teles = spawnHelm(TELES)
        local skill = fakeSkill(xi.mobSkill.ENTICE)
        local check = xi.actions.mobskills.entice.onMobSkillCheck

        teles:addStatusEffect(xi.effect.SOUL_VOICE, { power = 1, duration = 60, origin = teles })
        assert(check(player, teles, skill) == 0, 'Teles cannot use Entice under Soul Voice')

        xi.actions.mobskills.entice.onMobWeaponSkill(teles, teles, skill, nil)
        assert(check(player, teles, skill) == 1, 'Teles can use Entice again right away')

        DespawnMob(TELES)
    end)

    it('Dustvoid waits 120 seconds before it strips gear again', function()
        local onychophora = spawnHelm(ONYCHOPHORA)
        local skill       = fakeSkill(xi.mobSkill.DUSTVOID)
        local check       = xi.actions.mobskills.dustvoid.onMobSkillCheck

        assert(check(player, onychophora, skill) == 0, 'Onychophora cannot use Dustvoid')

        onychophora:useMobAbility(xi.mobSkill.DUSTVOID, player, 0)
        xi.test.world:skipTime(4)
        xi.test.world:tickEntity(onychophora)

        assert(check(player, onychophora, skill) == 1, 'Onychophora can use Dustvoid again right away')

        local wait = onychophora:getLocalVar('HelmCooldown_dustvoid') - xi.helm.now()
        assert(wait >= 119 and wait <= 120, string.format('Dustvoid waits %d seconds', wait))

        DespawnMob(ONYCHOPHORA)
    end)
end)
