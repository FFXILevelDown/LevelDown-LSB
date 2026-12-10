-----------------------------------
-- LD Job Sim: compares jobs at level 99 against one level 100+ mob
--
-- OFF BY DEFAULT. Run it with scripts/tests/benchmarks/ld_job_sim_run.py, which starts one xi_test per
-- job and run (players from earlier tests in the same process keep the mob's claim) and builds the report.
-- By hand:
--   XI_RUN_JOBSIM=1 XI_JOBSIM_JOBS=WAR XI_JOBSIM_MODE=damage ./xi_test.exe --keep-going --file ld_job_sim
--
-- XI_JOBSIM_MODE   damage   the mob doesn't act (stands in for a trust tank holding hate): damage dealt
--                  survival the mob fights the player with everything: damage taken
-- XI_JOBSIM_SECONDS fight length (default 300)
--
-- Every job gets its own i119 weapon, the same role gear budget (mods standing in for an i119 set),
-- capped skills, and a scripted rotation. The player can't die: HP is topped up every second and the
-- damage taken is counted. The mob's HP is refilled the same way. Each run appends one row to
-- log/ld_job_sim_rows.csv.
-----------------------------------
if os.getenv('XI_RUN_JOBSIM') ~= '1' then
    return
end

local SECONDS   = tonumber(os.getenv('XI_JOBSIM_SECONDS') or '') or 300
local MODE      = os.getenv('XI_JOBSIM_MODE') or 'damage'
local MOB_LEVEL = 125
local MOB_NAME  = 'Burrowing_Chapuli' -- Sih Gates, scaled by core patch 65
local REF_HP    = 140600 -- retail Apex Leech Lv125, for time-to-kill

-----------------------------------
-- Role gear budgets (everything except the weapon)
-----------------------------------
local budgets =
{
    melee =
    {
        STR = 150, DEX = 150, VIT = 100, AGI = 80, INT = 60, MND = 60, CHR = 60,
        ACC = 300, ATT = 250, RACC = 150, RATT = 150, EVA = 300, MEVA = 500, DEF = 900,
        HP = 1000, MP = 200, HASTE_GEAR = 2500, DOUBLE_ATTACK = 10, STORETP = 30, DMG = -3000,
    },
    ranged =
    {
        STR = 120, DEX = 100, VIT = 100, AGI = 150, INT = 60, MND = 60, CHR = 60,
        ACC = 150, ATT = 150, RACC = 300, RATT = 250, EVA = 300, MEVA = 500, DEF = 900,
        HP = 1000, MP = 200, HASTE_GEAR = 2500, STORETP = 30, DMG = -3000,
    },
    tank =
    {
        STR = 120, DEX = 120, VIT = 160, AGI = 80, INT = 60, MND = 80, CHR = 60,
        ACC = 250, ATT = 200, RACC = 100, RATT = 100, EVA = 300, MEVA = 600, DEF = 1200,
        HP = 2500, MP = 300, HASTE_GEAR = 2500, DOUBLE_ATTACK = 5, STORETP = 20, DMG = -5000,
    },
    hybrid =
    {
        STR = 110, DEX = 110, VIT = 80, AGI = 70, INT = 120, MND = 110, CHR = 60,
        ACC = 250, ATT = 180, RACC = 100, RATT = 100, MACC = 200, MATT = 120, EVA = 270, MEVA = 550, DEF = 800,
        HP = 900, MP = 600, HASTE_GEAR = 2500, DOUBLE_ATTACK = 5, STORETP = 20, FASTCAST = 40, REFRESH = 3, DMG = -3000,
    },
    mage =
    {
        STR = 60, DEX = 60, VIT = 60, AGI = 60, INT = 180, MND = 160, CHR = 60,
        ACC = 150, ATT = 80, MACC = 250, MATT = 200, EVA = 250, MEVA = 600, DEF = 700,
        HP = 800, MP = 800, HASTE_GEAR = 2500, FASTCAST = 70, REFRESH = 6, DMG = -3000,
    },
    pet =
    {
        STR = 80, DEX = 80, VIT = 80, AGI = 60, INT = 100, MND = 100, CHR = 100,
        ACC = 150, ATT = 100, MACC = 150, MATT = 80, EVA = 250, MEVA = 600, DEF = 700,
        HP = 800, MP = 800, HASTE_GEAR = 2500, FASTCAST = 40, REFRESH = 6, DMG = -3000,
        BP_DAMAGE = 30, PERPETUATION_REDUCTION = 5,
    },
}

-- Pet gear on top of the role budget (an i119 pet set: Pet: Accuracy/Attack +300ish, etc). petGear on a
-- profile scales it: 1 for SMN/BST/PUP, 0.5 for DRG (wyvern gear is a few pieces).
local petBudget =
{
    PET_ACC_EVA = 300, PET_ATK_DEF = 300, PET_MAB_MDB = 150, PET_MACC_MEVA = 200,
}

-----------------------------------
-- Job profiles. Names are looked up in xi.jobAbility / xi.magic.spell / xi.weaponskill / xi.effect;
-- any that don't exist are listed in the report's notes column.
--   weapon, sub, ranged, ammo: item ids        skills: skill names to cap
--   ws, unlock: weaponskill and its xi.wsUnlock   buffs: self abilities used whenever ready   attacks: abilities used on the mob
--   self: { spell, effect } kept up on the player   spells: cast at the mob in order when ready
--   blue: blue magic set            caster: stays out of melee      shoot: uses ranged attacks
--   pet: { spell or ability to summon, assault ability, pacts = { abilities used whenever ready } }
-----------------------------------
local profiles =
{
    {
        name = 'WAR', job = 'WAR', sjob = 'SAM', role = 'melee', weapon = 21621, -- Naegling
        skills = { 'SWORD' }, ws = 'SAVAGE_BLADE', unlock = 'SAVAGE_BLADE',
        buffs = { 'BERSERK', 'WARCRY', 'AGGRESSOR', 'HASSO', 'RESTRAINT' },
    },
    {
        name = 'MNK', job = 'MNK', sjob = 'WAR', role = 'melee', weapon = 20512, -- Verethragna
        skills = { 'HAND_TO_HAND' }, ws = 'VICTORY_SMITE',
        buffs = { 'IMPETUS', 'FOOTWORK', 'FOCUS', 'BERSERK', 'WARCRY' },
    },
    {
        name = 'WHM', job = 'WHM', sjob = 'SCH', role = 'hybrid', weapon = 22031, -- Maxentius
        skills = { 'CLUB', 'DIVINE_MAGIC' }, ws = 'BLACK_HALO', unlock = 'BLACK_HALO',
        self = { { 'HASTE', 'HASTE' } },
        spells = { 'HOLY_II', 'BANISH_III' },
    },
    {
        name = 'BLM', job = 'BLM', sjob = 'RDM', role = 'mage', weapon = 22062, caster = true, -- Laevateinn
        skills = { 'STAFF', 'ELEMENTAL_MAGIC' },
        spells = { 'THUNDER_VI', 'BLIZZARD_VI', 'FIRE_VI', 'THUNDER_V', 'BLIZZARD_V', 'FIRE_V', 'AERO_V', 'STONE_V', 'WATER_V', 'THUNDAJA', 'BLIZZAJA', 'FIRAJA' },
    },
    {
        name = 'RDM', job = 'RDM', sjob = 'NIN', role = 'hybrid', weapon = 21621, sub = 21627, -- Naegling / Crocea Mors
        skills = { 'SWORD', 'ENHANCING_MAGIC', 'ELEMENTAL_MAGIC' }, ws = 'SAVAGE_BLADE', unlock = 'SAVAGE_BLADE',
        self = { { 'HASTE_II', 'HASTE' }, { 'TEMPER_II', 'MULTI_STRIKES' }, { 'ENBLIZZARD_II', 'ENBLIZZARD_II' } },
    },
    {
        name = 'THF', job = 'THF', sjob = 'WAR', role = 'melee', weapon = 21565, sub = 20587, -- Tauret / Twashtar
        skills = { 'DAGGER' }, ws = 'EVISCERATION', unlock = 'EVISCERATION',
        buffs = { 'BERSERK', 'WARCRY', 'CONSPIRATOR' },
    },
    {
        name = 'PLD', job = 'PLD', sjob = 'WAR', role = 'tank', weapon = 21621, -- Naegling
        skills = { 'SWORD', 'ENHANCING_MAGIC' }, ws = 'SAVAGE_BLADE', unlock = 'SAVAGE_BLADE',
        buffs = { 'BERSERK', 'WARCRY' },
        self = { { 'PHALANX', 'PHALANX' }, { 'ENLIGHT_II', 'ENLIGHT' } },
    },
    {
        name = 'DRK', job = 'DRK', sjob = 'SAM', role = 'melee', weapon = 21684, -- Caladbolg
        skills = { 'GREAT_SWORD' }, ws = 'TORCLEAVER',
        buffs = { 'LAST_RESORT', 'HASSO' },
    },
    {
        name = 'BST', job = 'BST', sjob = 'WAR', role = 'melee', weapon = 21751, ammo = 17919, -- Aymur 119 III, Vivacious Vickie
        skills = { 'AXE' }, ws = 'PRIMAL_REND', petTpBonus = 700, -- Nukumi Manoplas +3
        extraMods = { SIC_READY_RECAST = 15 }, -- Sic recast merits 5/5 (10 s) + Ready recast gear (5 s)
        buffs = { 'BERSERK', 'WARCRY' },
        pet = { ability = 'CALL_BEAST', assault = 'FIGHT', pacts = { 'SWEEPING_GOUGE' } }, petGear = 1,
    },
    {
        name = 'BRD', job = 'BRD', sjob = 'NIN', role = 'hybrid', weapon = 21621, sub = 20586, -- Naegling / Carnwenhan
        skills = { 'SWORD', 'SINGING', 'STRING_INSTRUMENT' }, ws = 'SAVAGE_BLADE', unlock = 'SAVAGE_BLADE',
        self = { { 'VICTORY_MARCH', 'MARCH' }, { 'VALOR_MINUET_V', 'MINUET' } },
    },
    {
        name = 'RNG', job = 'RNG', sjob = 'WAR', role = 'ranged', weapon = 21565, ranged = 22116, ammo = 21297, shoot = true, -- Tauret, Gandiva, Chrono Arrow
        skills = { 'DAGGER', 'ARCHERY' }, ws = 'JISHNUS_RADIANCE',
        buffs = { 'SHARPSHOT', 'VELOCITY_SHOT', 'BERSERK', 'WARCRY' },
    },
    {
        name = 'SAM', job = 'SAM', sjob = 'WAR', role = 'melee', weapon = 21956, -- Masamune
        skills = { 'GREAT_KATANA' }, ws = 'TACHI_FUDO',
        buffs = { 'MEDITATE', 'HASSO', 'BERSERK', 'WARCRY' },
    },
    {
        name = 'NIN', job = 'NIN', sjob = 'WAR', role = 'melee', weapon = 21906, sub = 21908, -- Kikoku / Kannagi
        skills = { 'KATANA', 'NINJUTSU' }, ws = 'BLADE_METSU',
        buffs = { 'INNIN', 'BERSERK', 'WARCRY' },
        self = { { 'UTSUSEMI_NI', 'COPY_IMAGE' } },
        spells = { 'RAITON_SAN', 'HYOTON_SAN', 'KATON_SAN', 'RAITON_NI', 'HYOTON_NI', 'KATON_NI' },
        items = { { 2971, 99 }, { 2972, 99 } }, -- Inoshishinofuda (elemental, LD tool patch), Shikanofuda
    },
    {
        name = 'DRG', job = 'DRG', sjob = 'SAM', role = 'melee', weapon = 21857, -- Gungnir
        skills = { 'POLEARM' }, ws = 'CAMLANNS_TORMENT',
        buffs = { 'HASSO' }, attacks = { 'JUMP', 'HIGH_JUMP' },
        pet = { ability = 'CALL_WYVERN' }, petGear = 0.5,
    },
    {
        name = 'SMN', job = 'SMN', sjob = 'RDM', role = 'pet', weapon = 22063, ammo = 21394, caster = true, -- Nirvana, Sancus Sachet (Avatar Lv+20)
        skills = { 'STAFF', 'SUMMONING_MAGIC' },
        pet = { spell = 'RAMUH', assault = 'ASSAULT', pacts = { 'VOLT_STRIKE' } }, petGear = 1,
        extraMods = { BP_DELAY = 15, BP_DELAY_II = 15 }, -- capped Blood Pact Delay gear
    },
    {
        name = 'BLU', job = 'BLU', sjob = 'WAR', role = 'hybrid', weapon = 20689, sub = 21621, -- Almace / Naegling
        skills = { 'SWORD', 'BLUE_MAGIC' }, ws = 'CHANT_DU_CYGNE',
        buffs = { 'BERSERK', 'WARCRY' },
        blue = { 'SINKER_DRILL', 'DELTA_THRUST', 'HEAVY_STRIKE', 'VERTICAL_CLEAVE', 'QUADRASTRIKE' },
        spells = { 'SINKER_DRILL', 'DELTA_THRUST', 'HEAVY_STRIKE', 'VERTICAL_CLEAVE' },
    },
    {
        name = 'COR', job = 'COR', sjob = 'NIN', role = 'ranged', weapon = 21621, ranged = 21268, ammo = 21296, shoot = true, -- Naegling, Death Penalty, Chrono Bullet
        skills = { 'SWORD', 'MARKSMANSHIP' }, ws = 'LEADEN_SALUTE', unlock = 'LEADEN_SALUTE',
        buffs = { 'CHAOS_ROLL', 'SAMURAI_ROLL' },
    },
    {
        name = 'PUP', job = 'PUP', sjob = 'WAR', role = 'melee', weapon = 20511, ranged = 21456, -- Kenkonken, Animator P (Automaton Lv+20)
        skills = { 'HAND_TO_HAND', 'AUTOMATON_MELEE', 'AUTOMATON_RANGED', 'AUTOMATON_MAGIC' }, ws = 'STRINGING_PUMMEL', unlock = 'STRINGING_PUMMEL',
        buffs = { 'BERSERK', 'WARCRY' },
        pet = { ability = 'ACTIVATE', assault = 'DEPLOY' }, petGear = 1,
    },
    {
        name = 'DNC', job = 'DNC', sjob = 'WAR', role = 'melee', weapon = 20587, sub = 21565, -- Twashtar / Tauret
        skills = { 'DAGGER' }, ws = 'RUDRAS_STORM',
        buffs = { 'HASTE_SAMBA', 'BERSERK', 'WARCRY' },
    },
    {
        name = 'SCH', job = 'SCH', sjob = 'RDM', role = 'mage', weapon = 22061, caster = true, -- Tupsimati
        skills = { 'STAFF', 'ELEMENTAL_MAGIC', 'DARK_MAGIC' },
        buffs = { 'DARK_ARTS' },
        spells = { 'THUNDER_V', 'BLIZZARD_V', 'FIRE_V', 'IONOHELIX_II', 'CRYOHELIX_II', 'THUNDER_IV', 'BLIZZARD_IV', 'FIRE_IV' },
    },
    {
        name = 'GEO', job = 'GEO', sjob = 'RDM', role = 'mage', weapon = 21080, caster = true, -- Idris
        skills = { 'CLUB', 'ELEMENTAL_MAGIC', 'GEOMANCY', 'HANDBELL' },
        self = { { 'INDI_ACUMEN', 'COLURE_ACTIVE' } },
        spells = { 'THUNDER_IV', 'BLIZZARD_IV', 'FIRE_IV', 'AERO_IV', 'STONE_IV', 'WATER_IV', 'THUNDARA_II', 'BLIZZARA_II', 'FIRA_II' },
    },
    {
        name = 'RUN', job = 'RUN', sjob = 'WAR', role = 'tank', weapon = 21685, -- Epeolatry
        skills = { 'GREAT_SWORD', 'ENHANCING_MAGIC' }, ws = 'DIMIDIATION',
        buffs = { 'IGNIS', 'SWORDPLAY', 'BERSERK', 'WARCRY' },
    },
}

-----------------------------------
-- Name lookups
-----------------------------------
local missing = {}

local function lookup(tbl, kind, name)
    local value = tbl and tbl[name]
    if value == nil then
        table.insert(missing, kind .. ':' .. name)
    end

    return value
end

local function lookupAll(tbl, kind, names)
    local out = {}
    for _, name in ipairs(names or {}) do
        local value = lookup(tbl, kind, name)
        if value then
            table.insert(out, value)
        end
    end

    return out
end

-----------------------------------
-- Setup
-----------------------------------
local function equip(player, item, slot)
    player:addItem(item)
    player:equipItem(item, nil, slot)
end

local function setupPlayer(profile)
    local job    = lookup(xi.job, 'job', profile.job)
    local player = xi.test.world:spawnPlayer({ zone = xi.zone.SIH_GATES, job = job, level = 99 })
    player:setCharVar('Ratio', 3)
    player:setCharVar('LevelCap', 99)
    player:changesJob(lookup(xi.job, 'job', profile.sjob))
    player:setsLevel(99)

    for _, skill in ipairs(lookupAll(xi.skill, 'skill', profile.skills)) do
        local cap = player:getMaxSkillLevel(99, job, skill)
        if skill >= xi.skill.AUTOMATON_MELEE and skill <= xi.skill.AUTOMATON_MAGIC then
            cap = 999 -- automaton skills are capped by the frame when the automaton is built
        end

        player:setSkillLevel(skill, cap * 10)
    end

    for name, value in pairs(budgets[profile.role]) do
        local mod = lookup(xi.mod, 'mod', name)
        if mod then
            player:addMod(mod, value)
        end
    end

    for name, value in pairs(profile.petGear and petBudget or {}) do
        local mod = lookup(xi.mod, 'mod', name)
        if mod then
            player:addMod(mod, math.floor(value * profile.petGear))
        end
    end

    player:addMod(xi.mod.SUPERIOR_LEVEL, 5) -- endgame characters have it from job points; i119 pet items need su 2
    for name, value in pairs(profile.extraMods or {}) do
        local mod = lookup(xi.mod, 'mod', name)
        if mod then
            player:addMod(mod, value)
        end
    end

    if profile.petTpBonus then
        player:addMod(xi.mod.PET_TP_BONUS, profile.petTpBonus)
    end

    equip(player, profile.weapon, xi.slot.MAIN)
    if profile.sub then
        equip(player, profile.sub, xi.slot.SUB)
    end

    if profile.ranged then
        equip(player, profile.ranged, xi.slot.RANGED)
    end

    if profile.ammo then
        player:addItem(profile.ammo, 99)
        player:equipItem(profile.ammo, nil, xi.slot.AMMO)
    end

    for _, stack in ipairs(profile.items or {}) do
        player:addItem(stack[1], stack[2])
    end

    if profile.unlock then
        local unlock = lookup(xi.wsUnlock, 'wsUnlock', profile.unlock)
        if unlock then
            player:addLearnedWeaponskill(unlock)
        end
    end

    local plan =
    {
        ws     = profile.ws and lookup(xi.weaponskill, 'ws', profile.ws),
        buffs  = lookupAll(xi.jobAbility, 'ability', profile.buffs),
        attacks = lookupAll(xi.jobAbility, 'ability', profile.attacks),
        spells = lookupAll(xi.magic.spell, 'spell', profile.spells),
        self   = {},
    }

    for _, entry in ipairs(profile.self or {}) do
        local spell  = lookup(xi.magic.spell, 'spell', entry[1])
        local effect = lookup(xi.effect, 'effect', entry[2])
        if spell and effect then
            table.insert(plan.self, { spell = spell, effect = effect })
            player:addSpell(spell)
        end
    end

    for _, spell in ipairs(plan.spells) do
        player:addSpell(spell)
    end

    if profile.blue then
        local blue = lookupAll(xi.magic.spell, 'spell', profile.blue)
        for _, spell in ipairs(blue) do
            player:addSpell(spell)
        end

        player.actions:setBlueSpells(blue)
    end

    if profile.pet then
        plan.pet =
        {
            spell   = profile.pet.spell and lookup(xi.magic.spell, 'spell', profile.pet.spell),
            ability = profile.pet.ability and lookup(xi.jobAbility, 'ability', profile.pet.ability),
            assault = profile.pet.assault and lookup(xi.jobAbility, 'ability', profile.pet.assault),
            pacts   = lookupAll(xi.jobAbility, 'ability', profile.pet.pacts),
        }

        if plan.pet.spell then
            player:addSpell(plan.pet.spell)
        end
    end

    if xi.ld and xi.ld.adventurerBonus then
        xi.ld.adventurerBonus.update(player)
    end

    return player, plan
end

-----------------------------------
-- Fight
-----------------------------------
local function simulate(profile)
    local player, plan = setupPlayer(profile)

    local stats =
    {
        maxHp = player:getMaxHP(), acc = player:getACC(), att = player:getStat(xi.mod.ATT),
        racc = player:getStat(xi.mod.RACC), matt = player:getMod(xi.mod.MATT), macc = player:getMod(xi.mod.MACC),
    }

    -- huge HP buffer so the player never dies; damage taken is counted instead
    player:addMod(xi.mod.HP, 1000000)
    player:setHP(player:getMaxHP())
    player:setMP(player:getMaxMP())

    -- fresh mob each run, alone: nearby mobs aggro the player (their hits interrupt casts) and soak AoE
    local mob = player.entities:moveTo(MOB_NAME)
    for _, other in ipairs(player:getZone():getMobs()) do
        if other:getID() ~= mob:getID() and other:isSpawned() then
            DespawnMob(other:getID())
        end
    end

    mob:respawn()
    mob:setMobLevel(MOB_LEVEL)
    mob:setMaxHP(50000000) -- nothing overkills it; refilled below
    mob:setHP(mob:getMaxHP())
    player.entities:moveTo(mob:getID())
    player:lookAt(mob:getPos())

    if MODE == 'damage' then
        mob:setAutoAttackEnabled(false)
        mob:setMobAbilityEnabled(false)
        mob:setMagicCastingEnabled(false)
        mob:setMobMod(xi.mobMod.NO_MOVE, 1)
    end

    local r =
    {
        melee = 0, ranged = 0, ws = 0, wsCount = 0, magic = 0, casts = 0, pet = 0, taken = 0,
        swings = 0, hits = 0, castFails = 0, moves = 0, petTicks = 0, petEngaged = 0, petSummons = 0, others = {},
    }

    local busy = false
    mob:addListener('TAKE_DAMAGE', 'LD_JOBSIM_DMG', function(_, amount, attacker, attackType)
        if not attacker or amount <= 0 then
            return
        end

        if attacker:getID() == player:getID() then
            if attackType == xi.attackType.MAGICAL then
                r.magic = r.magic + amount
            elseif attackType == xi.attackType.RANGED then
                r.ranged = r.ranged + amount
            else
                r.melee = r.melee + amount
            end
        elseif attacker:isPet() or attacker:getMaster() then
            r.pet = r.pet + amount
        else
            r.others[attacker:getName()] = (r.others[attacker:getName()] or 0) + amount
        end
    end)

    player:addListener('WEAPONSKILL_USE', 'LD_JOBSIM_WS', function(_, _, _, _, _, damage)
        r.wsCount = r.wsCount + 1
        r.ws      = r.ws + (damage or 0)
    end)

    local starts = 0
    player:addListener('MAGIC_START', 'LD_JOBSIM_CAST', function()
        busy   = true
        starts = starts + 1
    end)

    player:addListener('MAGIC_STATE_EXIT', 'LD_JOBSIM_CAST_END', function()
        busy    = false
        r.casts = r.casts + 1
    end)

    local lastAction = 'none'
    r.interrupts = {}
    player:addListener('MAGIC_INTERRUPTED', 'LD_JOBSIM_INT', function()
        r.interrupts[lastAction] = (r.interrupts[lastAction] or 0) + 1
        busy = false
    end)

    player:addListener('RANGE_START', 'LD_JOBSIM_SHOT', function()
        busy = true
    end)

    player:addListener('RANGE_STATE_EXIT', 'LD_JOBSIM_SHOT_END', function()
        busy = false
    end)

    player:addListener('MELEE_SWING_HIT', 'LD_JOBSIM_HIT', function()
        r.swings = r.swings + 1
        r.hits   = r.hits + 1
    end)

    player:addListener('MELEE_SWING_MISS', 'LD_JOBSIM_MISS', function()
        r.swings = r.swings + 1
    end)

    if not profile.caster then
        player.actions:engage(mob)
    end

    local failed, pending = {}, nil

    -- casts a spell; one that doesn't start is skipped for 30 s (not learned, no tools, etc.)
    local function tryCast(target, spell, t)
        if (failed[spell] or 0) > t or player:hasRecast(xi.recast.MAGIC, spell) then
            return false
        end

        player.actions:useSpell(target, spell)
        lastAction = 'spell' .. spell .. (busy and '-busy' or '')
        pending = { spell = spell, starts = starts }
        return true
    end

    -- refusal messages the client gets (0x029 battle message ids), to explain casts and abilities that don't go off
    local msgs = {}
    local function readMessages()
        for _, packet in ipairs(player.packets:getIncoming()) do
            if packet.type == 0x029 then
                local id = packet.data[0x18] + packet.data[0x19] * 0x100
                msgs[id] = (msgs[id] or 0) + 1
            end
        end

        player.packets:clear()
    end

    local summonTries = 0
    for t = 1, SECONDS do
        xi.test.world:skipTime(1)
        readMessages()

        if pending and starts == pending.starts and not busy then
            failed[pending.spell] = t + 30
            r.castFails = r.castFails + 1
        end

        pending = nil

        -- test players don't walk: step back in after knockback or the mob moving
        -- (a move right before a cast counts as moving during it, so a tick with a move doesn't act)
        local moved = false
        if not busy and player:checkDistance(mob) > (profile.caster and 15 or 2.5) then
            player.entities:moveTo(mob:getID())
            r.moves = r.moves + 1
            moved   = true
        end

        -- a real client keeps sending its position while standing still, which clears the server's last move
        -- distance; without it every cast after a move counts as moving
        if not busy then
            player:lookAt(mob:getPos())
            player.actions:move(player:getXPos(), player:getYPos(), player:getZPos(), player:getRotPos())
        end

        r.taken = r.taken + (player:getMaxHP() - player:getHP())
        player:setHP(player:getMaxHP())
        if mob:getHP() < mob:getMaxHP() / 2 then
            mob:setHP(mob:getMaxHP())
        end

        local petNow = player:getPet()
        if petNow then
            r.petTicks = r.petTicks + 1
            if petNow:isEngaged() then
                r.petEngaged = r.petEngaged + 1
            end
        end

        if not busy and not moved then
            local pet   = player:getPet()
            local acted = false

            if plan.pet and not pet and t % 5 == 1 and summonTries < 20 then
                summonTries  = summonTries + 1
                r.petSummons = r.petSummons + 1
                if plan.pet.spell then
                    acted = tryCast(player, plan.pet.spell, t)
                elseif plan.pet.ability then
                    player.actions:useAbility(player, plan.pet.ability)
                    acted = true
                end
            elseif plan.pet and pet and t % 3 == 0 then
                if plan.pet.assault and not pet:isEngaged() then
                    player.actions:useAbility(mob, plan.pet.assault)
                    acted = true
                end

                for _, pact in ipairs(plan.pet.pacts) do
                    player.actions:useAbility(mob, pact)
                end
            end

            if not acted then
                if plan.ws and player:getTP() >= 1000 then
                    player.actions:useWeaponskill(mob, plan.ws)
                elseif (#plan.buffs > 0 or #plan.attacks > 0) and t % 5 == 1 then
                    for _, ability in ipairs(plan.buffs) do
                        player.actions:useAbility(player, ability)
                    end

                    for _, ability in ipairs(plan.attacks) do
                        player.actions:useAbility(mob, ability)
                    end
                else
                    local cast = false
                    for _, entry in ipairs(plan.self) do
                        if not player:hasStatusEffect(entry.effect) and tryCast(player, entry.spell, t) then
                            cast = true
                            break
                        end
                    end

                    if not cast then
                        for _, spell in ipairs(plan.spells) do
                            if tryCast(mob, spell, t) then
                                cast = true
                                break
                            end
                        end
                    end

                    if not cast and profile.shoot then
                        player.actions:rangedAttack(mob)
                    end
                end
            end
        end
    end

    for _, name in ipairs({ 'LD_JOBSIM_WS', 'LD_JOBSIM_CAST', 'LD_JOBSIM_CAST_END', 'LD_JOBSIM_SHOT', 'LD_JOBSIM_SHOT_END', 'LD_JOBSIM_HIT', 'LD_JOBSIM_MISS', 'LD_JOBSIM_INT' }) do
        player:removeListener(name)
    end

    mob:removeListener('LD_JOBSIM_DMG')

    local total = r.melee + r.ranged + r.magic + r.pet
    local notes = {}
    if #missing > 0 then
        table.insert(notes, 'missing ' .. table.concat(missing, ' '))
    end

    if r.castFails > 0 then
        table.insert(notes, r.castFails .. ' casts failed to start')
    end

    table.insert(notes, 'moves ' .. r.moves)
    for name, amount in pairs(r.others) do
        table.insert(notes, 'other dmg ' .. name .. ' ' .. amount)
    end

    local intList = {}
    for what, count in pairs(r.interrupts) do
        table.insert(intList, what .. 'x' .. count)
    end

    if #intList > 0 then
        table.insert(notes, 'interrupted after ' .. table.concat(intList, ' '))
    end

    local msgList = {}
    for id, count in pairs(msgs) do
        table.insert(msgList, id .. 'x' .. count)
    end

    table.sort(msgList)
    if #msgList > 0 then
        table.insert(notes, 'msgs ' .. table.concat(msgList, ' '))
    end

    if plan.pet then
        table.insert(notes, string.format('pet out %ds engaged %ds summons %d', r.petTicks, r.petEngaged, r.petSummons))
    end

    if plan.pet and not player:getPet() then
        table.insert(notes, 'no pet at end')
    end

    local row =
    {
        profile.name, MODE, profile.role, SECONDS, total, math.floor(total * 60 / SECONDS),
        total > 0 and math.floor(REF_HP / (total / SECONDS)) or 0,
        r.melee, r.ranged, r.ws, r.wsCount, r.magic, r.casts, r.pet,
        r.taken, math.floor(r.taken * 60 / SECONDS), stats.maxHp,
        r.swings, r.hits, stats.acc, stats.att, stats.racc, stats.macc, stats.matt, r.moves,
        '"' .. table.concat(notes, '; ') .. '"',
    }

    local path  = 'log/ld_job_sim_rows.csv'
    local probe = io.open(path, 'r')
    local f     = io.open(path, 'a')
    if not probe then
        f:write('job,mode,role,seconds,total,dpm,ttk_s,melee,ranged,ws,ws_count,magic,casts,pet,taken,dtpm,max_hp,swings,hits,acc,att,racc,macc,matt,moves,notes\n')
    else
        probe:close()
    end

    for i, value in ipairs(row) do
        row[i] = tostring(value)
    end

    f:write(table.concat(row, ',') .. '\n')
    f:close()
end

-----------------------------------
local wanted = {}
for name in string.gmatch(os.getenv('XI_JOBSIM_JOBS') or '', '[^,%s]+') do
    wanted[string.upper(name)] = true
end

describe('LD Job Sim', function()
    for _, profile in ipairs(profiles) do
        if next(wanted) == nil or wanted[profile.name] then
            it(profile.name .. ' ' .. MODE, function()
                simulate(profile)
            end)
        end
    end
end)
