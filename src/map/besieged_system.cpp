/*
===========================================================================

  Copyright (c) 2023 LandSandBoat Dev Teams

  This program is free software: you can redistribute it and/or modify
  it under the terms of the GNU General Public License as published by
  the Free Software Foundation, either version 3 of the License, or
  (at your option) any later version.

  This program is distributed in the hope that it will be useful,
  but WITHOUT ANY WARRANTY; without even the implied warranty of
  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
  GNU General Public License for more details.

  You should have received a copy of the GNU General Public License
  along with this program.  If not, see http://www.gnu.org/licenses/

===========================================================================
*/

#include "besieged_system.h"

#include "common/regional_event.h"
#include "ipc_client.h"
#include "utils/serverutils.h"

#include <chrono>
#include <unordered_map>

namespace besieged
{

/* LD BESIEGED MAP */
namespace
{

constexpr uint32 PUBLISHED   = 1U << 30;
constexpr auto   REFRESH     = std::chrono::seconds(30);
constexpr auto   VAR_ALZAHBI = "[Besieged]MapAlZahbi";

// One field of a published value. Each value is read from the database at most every 30 seconds,
// as a single region map packet asks for more than twenty fields.
auto readField(const std::string& varName, const uint32 shift, const uint32 mask, const uint32 defaultValue) -> uint32
{
    struct CachedValue
    {
        uint32                                value{};
        std::chrono::steady_clock::time_point refreshAt;
    };

    static std::unordered_map<std::string, CachedValue> cache;

    const auto now    = std::chrono::steady_clock::now();
    auto&      cached = cache[varName];

    if (now >= cached.refreshAt)
    {
        cached.value     = serverutils::GetServerVar(varName);
        cached.refreshAt = now + REFRESH;
    }

    if ((cached.value & PUBLISHED) == 0)
    {
        return defaultValue;
    }

    return (cached.value >> shift) & mask;
}

} // namespace

auto GetAstralCandescence() -> xi::BesiegedStronghold
{
    return static_cast<xi::BesiegedStronghold>(readField(VAR_ALZAHBI, 0, 0xF, std::to_underlying(xi::BesiegedStronghold::AlZahbi)));
}

auto GetAlZahbiOrders() -> xi::AlZahbiOrders
{
    return static_cast<xi::AlZahbiOrders>(readField(VAR_ALZAHBI, 4, 0xF, std::to_underlying(xi::AlZahbiOrders::Infiltrate)));
}

auto GetMamookOrders() -> xi::BeastmanOrders
{
    return static_cast<xi::BeastmanOrders>(readField("[Besieged]Map_1", 0, 0xF, std::to_underlying(xi::BeastmanOrders::Train)));
}

auto GetMamookLevel() -> uint8
{
    return static_cast<uint8>(readField("[Besieged]Map_1", 4, 0xF, 0));
}

auto GetMamookForces() -> uint8
{
    return static_cast<uint8>(readField("[Besieged]Map_1", 8, 0xFF, 95));
}

auto GetMamookMirrors() -> uint8
{
    return static_cast<uint8>(readField("[Besieged]Map_1", 16, 0xF, 8));
}

auto GetMamookPrisoners() -> uint8
{
    return static_cast<uint8>(readField("[Besieged]Map_1", 20, 0xF, 0));
}

auto GetHalvungOrders() -> xi::BeastmanOrders
{
    return static_cast<xi::BeastmanOrders>(readField("[Besieged]Map_2", 0, 0xF, std::to_underlying(xi::BeastmanOrders::Train)));
}

auto GetHalvungLevel() -> uint8
{
    return static_cast<uint8>(readField("[Besieged]Map_2", 4, 0xF, 0));
}

auto GetHalvungForces() -> uint8
{
    return static_cast<uint8>(readField("[Besieged]Map_2", 8, 0xFF, 95));
}

auto GetHalvungMirrors() -> uint8
{
    return static_cast<uint8>(readField("[Besieged]Map_2", 16, 0xF, 8));
}

auto GetHalvungPrisoners() -> uint8
{
    return static_cast<uint8>(readField("[Besieged]Map_2", 20, 0xF, 0));
}

auto GetArrapagoOrders() -> xi::BeastmanOrders
{
    return static_cast<xi::BeastmanOrders>(readField("[Besieged]Map_3", 0, 0xF, std::to_underlying(xi::BeastmanOrders::Train)));
}

auto GetArrapagoLevel() -> uint8
{
    return static_cast<uint8>(readField("[Besieged]Map_3", 4, 0xF, 0));
}

auto GetArrapagoForces() -> uint8
{
    return static_cast<uint8>(readField("[Besieged]Map_3", 8, 0xFF, 95));
}

auto GetArrapagoMirrors() -> uint8
{
    return static_cast<uint8>(readField("[Besieged]Map_3", 16, 0xF, 8));
}

auto GetArrapagoPrisoners() -> uint8
{
    return static_cast<uint8>(readField("[Besieged]Map_3", 20, 0xF, 0));
}

void AddImperialDefense(const int32 points)
{
    message::send(ipc::BesiegedEvent{
        .type    = BesiegedMessage::M2W_AddImperialDefense,
        .payload = ipc::toBytes(BesiegedAddImperialDefense{
            .points = points,
        }),
    });
}

}; // namespace besieged
