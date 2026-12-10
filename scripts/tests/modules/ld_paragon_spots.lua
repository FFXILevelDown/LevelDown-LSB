-----------------------------------
-- LD Paragon spot check: runs every Paragon spot (P.positionSpots: Emissar, Chroniclers, traces, shrines, lures,
-- Champion ???) through the zone's collision mesh and navmesh (paragon_spot_module.cpp) and writes
-- log/paragon_spotcheck.txt. Problems: floating / buried (floor height), deep water, off the walkable mesh,
-- no walking path from any zone entrance (zone.yaml zone lines), on top of another NPC.
-- Each problem spot gets up to 8 nearby walkable candidates that pass every check, nearest first; the dev tool
-- picks the nearest one in the same map grid square.
-- Run: xi_test.exe --keep-going --file ld_paragon_spots
-----------------------------------

local FLOOR_TOLERANCE = 3.0 -- yalms a ??? may hang above the floor and still be clicked (6 yalm range)
local NAV_TOLERANCE   = 2.5 -- yalms to the closest walkable point
local NPC_CLEARANCE   = 2.5 -- yalms (2D) to any other visible NPC
local RADII           = { 3, 6, 10, 15, 20, 30 }
local TRIES           = 30
local WANT            = 8

local function zoneStarts(zone)
    local folder = string.lower(zone:getName())
    folder = string.gsub(folder, '_%[s%]', '_s')
    folder = string.gsub(folder, '[^%w_]', '')

    local starts = {}
    local file   = io.open(string.format('data/zones/%s/zone.yaml', folder), 'r')
    if not file then
        return starts
    end

    for x, y, z in string.gmatch(file:read('*a'), 'from:%s*%[%s*(-?[%d.]+)%s*,%s*(-?[%d.]+)%s*,%s*(-?[%d.]+)') do
        table.insert(starts, { tonumber(x), tonumber(y), tonumber(z) })
    end

    file:close()
    return starts
end

-- Problems at a position, as a list of short tags. ctx: zone, starts, npcs (list of { x, z })
local function problemsAt(ctx, x, y, z)
    local probe    = ctx.zone:ldProbeSpot(x, y, z, ctx.starts)
    local problems = {}

    if probe.floor then
        local dy = probe.floorY - y -- Y is negative-up: a floor below the spot has a larger Y
        if dy > FLOOR_TOLERANCE then
            table.insert(problems, string.format('floating %.1f', dy))
        end

        if probe.terrain == xi.terrain.DEEP_WATER then
            table.insert(problems, 'deep water')
        elseif probe.terrain == xi.terrain.SHALLOW_WATER then
            table.insert(problems, 'shallow water')
        end
    end

    if probe.navDist < 0 then
        table.insert(problems, 'no navmesh')
    elseif probe.navDist > NAV_TOLERANCE then
        table.insert(problems, string.format('off mesh %.1f', probe.navDist))
    end

    if #ctx.starts > 0 and probe.navDist >= 0 and not probe.reachable then
        table.insert(problems, 'unreachable')
    end

    for _, npc in ipairs(ctx.npcs) do
        local dx, dz = npc.x - x, npc.z - z
        if math.sqrt(dx * dx + dz * dz) < NPC_CLEARANCE then
            table.insert(problems, 'on ' .. npc.name)
            break
        end
    end

    return problems, probe
end

describe('LD Paragon spot check', function()
    it('probes every Paragon spot and suggests fixes', function()
        local P = xi.paragon
        assert(P and P.positionSpots, 'xi.paragon.positionSpots missing')

        local byZone = {}
        for _, spot in ipairs(P.positionSpots()) do
            byZone[spot.zone] = byZone[spot.zone] or {}
            table.insert(byZone[spot.zone], spot)
        end

        local lines  = {}
        local counts = { ok = 0, check = 0, bad = 0, fixable = 0, nozone = 0 }

        for zoneId, spots in pairs(byZone) do
            local zone = GetZone(zoneId)
            if not zone then -- test zones load when a player enters them
                local ok = pcall(function()
                    xi.test.world:spawnPlayer({ zone = zoneId, job = xi.job.WAR, level = 99 })
                end)
                zone = ok and GetZone(zoneId) or nil
            end

            if not zone or not zone.ldProbeSpot then
                for _, spot in ipairs(spots) do
                    counts.nozone = counts.nozone + 1
                    table.insert(lines, string.format('%s|%d|NOZONE||%.3f %.3f %.3f|', spot.label, zoneId, spot.pos.x, spot.pos.y, spot.pos.z))
                end
            else
                local ctx = { zone = zone, starts = zoneStarts(zone), npcs = {} }
                for _, npc in pairs(zone:getNPCs() or {}) do
                    local name = npc:getName()
                    local mine = string.find(name, 'Chronicler_', 1, true) or string.find(name, '???_', 1, true) or string.find(name, 'Paragon', 1, true)
                    if not mine and npc:getStatus() ~= xi.status.DISAPPEAR then
                        table.insert(ctx.npcs, { name = name, x = npc:getXPos(), z = npc:getZPos() })
                    end
                end

                for _, spot in ipairs(spots) do
                    local pos      = spot.pos
                    local problems = problemsAt(ctx, pos.x, pos.y, pos.z)

                    -- physical problems move the spot; 'unreachable' alone is only reported (doors, teleports and
                    -- elevators split a dungeon's navmesh, so no path there is often not a real problem)
                    local physical, unreachable = 0, false
                    for _, tag in ipairs(problems) do
                        if tag == 'unreachable' then
                            unreachable = true
                        elseif tag ~= 'shallow water' then
                            physical = physical + 1
                        end
                    end

                    if physical == 0 then
                        local status = unreachable and 'CHECK' or 'OK'
                        counts[unreachable and 'check' or 'ok'] = counts[unreachable and 'check' or 'ok'] + 1
                        table.insert(lines, string.format('%s|%d|%s|%s|%.3f %.3f %.3f|', spot.label, zoneId, status, table.concat(problems, ', '), pos.x, pos.y, pos.z))
                    else
                        local found = {}
                        for _, radius in ipairs(RADII) do
                            for _ = 1, TRIES do
                                local cx, cy, cz = zone:ldRandomNavPoint(pos.x, pos.y, pos.z, radius)
                                if cx then
                                    local candProblems, probe = problemsAt(ctx, cx, cy, cz)
                                    local accept = #candProblems == 0 or
                                        (unreachable and #candProblems == 1 and candProblems[1] == 'unreachable')
                                    if accept then
                                        local dx, dz = cx - pos.x, cz - pos.z
                                        local floorY = probe.floor and probe.floorY or cy
                                        table.insert(found, { x = cx, y = floorY, z = cz, d = math.sqrt(dx * dx + dz * dz) })
                                    end
                                end
                            end

                            if #found >= WANT then
                                break
                            end
                        end

                        table.sort(found, function(a, b)
                            return a.d < b.d
                        end)

                        local cands = {}
                        for i = 1, math.min(#found, WANT) do
                            table.insert(cands, string.format('%.3f %.3f %.3f', found[i].x, found[i].y, found[i].z))
                        end

                        counts.bad = counts.bad + 1
                        if #cands > 0 then
                            counts.fixable = counts.fixable + 1
                        end

                        table.insert(lines, string.format('%s|%d|BAD|%s|%.3f %.3f %.3f|%s', spot.label, zoneId, table.concat(problems, ', '),
                            pos.x, pos.y, pos.z, table.concat(cands, ';')))
                    end
                end
            end
        end

        table.sort(lines)
        local file = assert(io.open('log/paragon_spotcheck.txt', 'w'))
        file:write(string.format('# ok %d, check (unreachable only) %d, bad %d (with candidates %d), zone not loaded %d\n',
            counts.ok, counts.check, counts.bad, counts.fixable, counts.nozone))
        file:write('# label|zone|status|problems|x y z|candidates (x y z;...)\n')
        file:write(table.concat(lines, '\n'))
        file:write('\n')
        file:close()

        assert(#lines > 0, 'no spots probed')
    end)
end)
