-- One "Foundation" pseudo-beacon per distinct Stable Foundations floor bonus, so Helmod can plan with SF's
-- floor-tile bonus per recipe.
--
-- How it works:
--   * Since SF 1.7.0 a machine's bonus depends on the tile it stands on, not only on the tier: with walking-speed
--     scaling (default on) a placeable tile that speeds up walking takes its bonus from that speed, other tiles from
--     the tier whitelists. SF 1.7.1 can also apply the bonus as local effects, with no hidden beacon or modules.
--   * So we compute, for every floor tile, the bonus SF gives at runtime (Tiles.getTileReinforcement in SF's
--     scripts/tiles.lua), using SF's own shared.lua (rates, whitelist matching, walking-speed curve). Tiles with
--     the same speed / productivity / efficiency bonus form one group; each group gets a beacon
--     "hf-foundation-<tile>" named after its tiles, with one slot and one module carrying all of SF's effects at
--     SF's exact values (value / 100, as SF's sf-tile-module-<effect>-<value>), plus a "-no-productivity" variant
--     for recipes without productivity. This works in beacon and local-effects mode alike.
--   * The beacon is not `hidden`, because Helmod only lists non-hidden beacons; it has no item, recipe or minable
--     result, so it cannot be built. SF's data-final-fixes (walking-speed overrides) runs before this file thanks to
--     the optional dependency.
--
-- If SF is absent, too old, or gives no production bonus anywhere, this file creates nothing.

if not mods["StableFoundations"] then return end

local ok, Shared = pcall(require, "__StableFoundations__.shared")
if not (ok and type(Shared) == "table" and type(Shared.SETTING) == "table" and type(Shared.walkSpeedRate) == "function"
      and type(Shared.buildTileMatchers) == "function" and type(Shared.getWhitelistRate) == "function") then
  log("helmod-foundations: Stable Foundations' shared.lua does not have the 1.7 API; no Foundation beacons created ("
    .. tostring(not ok and Shared or "missing functions") .. ")")
  return
end

-- SF's effect keys, the effect field and sign they map to (SF data-final-fixes effect_types), display order, icon.
local EFFECTS = {
  { key = "speed",        field = "speed",        multiplier = 1,  icon = "__base__/graphics/icons/speed-module.png" },
  { key = "productivity", field = "productivity", multiplier = 1,  icon = "__base__/graphics/icons/productivity-module.png" },
  { key = "efficiency",   field = "consumption",  multiplier = -1, icon = "__base__/graphics/icons/efficiency-module.png" },
}
local FALLBACK_ICON = { icon = "__base__/graphics/icons/beacon.png", icon_size = 64 }
local NAME_TILES = 3   -- tiles named in a beacon's name
local DESC_TILES = 8   -- tiles named in its description

local tiles = data.raw["tile"] or {}

-- 1. Which tiles are placeable (runtime: items_to_place_this), and frozen -> thawed names (SF uses the thawed name).
local placed_by = {} -- tile name -> item prototype that places it
for _, prototypes in pairs(data.raw) do
  for _, proto in pairs(prototypes) do
    local placement = proto.place_as_tile
    if type(placement) == "table" and placement.result and not placed_by[placement.result] then
      placed_by[placement.result] = proto
    end
  end
end
local thawed = {}
for name, tile in pairs(tiles) do
  if tile.frozen_variant then thawed[tile.frozen_variant] = thawed[tile.frozen_variant] or name end
  if tile.thawed_variant then thawed[name] = tile.thawed_variant end
end
local function is_placeable(name)
  local tile = tiles[name]
  return placed_by[name] ~= nil or (tile and tile.placeable_by ~= nil)
end

-- 2. SF's runtime bonus per (thawed) tile: walking-speed curve for placeable tiles if scaling is on, else whitelist.
local matchers = Shared.buildTileMatchers()
local function tile_rate(name)
  local rate
  if Shared.SETTING.WalkSpeedScaling and is_placeable(name) then
    rate = Shared.walkSpeedRate(tiles[name].walking_speed_modifier or 1)
  end
  return rate or Shared.getWhitelistRate(name, matchers)
end

local groups, group_list = {}, {}
for name in pairs(tiles) do
  if (thawed[name] or name) == name then -- frozen variants share their thawed tile's bonus and group
    local rate = tile_rate(name)
    local values = {}
    local any = false
    for _, e in ipairs(EFFECTS) do
      local v = rate and tonumber(rate[e.key]) or 0
      values[e.key] = v
      if v > 0 then any = true end
    end
    if any then
      local id = values.speed .. "/" .. values.productivity .. "/" .. values.efficiency
      local group = groups[id]
      if not group then
        group = { values = values, tiles = {} }
        groups[id] = group
        group_list[#group_list + 1] = group
      end
      group.tiles[#group.tiles + 1] = name
    end
  end
end
if #group_list == 0 then
  log("helmod-foundations: Stable Foundations gives no production bonus on any tile; no Foundation beacons created")
  return
end

-- Placeable tiles first, then shorter names (stone-path before hazard variants), then alphabetical.
local function tile_order(a, b)
  local pa, pb = is_placeable(a), is_placeable(b)
  if pa ~= pb then return pa end
  if #a ~= #b then return #a < #b end
  return a < b
end
for _, group in ipairs(group_list) do
  table.sort(group.tiles, tile_order)
  group.key = group.tiles[1]
  local v = group.values
  group.strength = v.speed + v.productivity + v.efficiency
end
-- Strongest bonus first.
table.sort(group_list, function(a, b)
  if a.strength ~= b.strength then return a.strength > b.strength end
  return a.key < b.key
end)

local function tile_name(name)
  local tile = tiles[name]
  return tile.localised_name or { "tile-name." .. name }
end

local function tile_label(list, max)
  local label = { "" }
  for i = 1, math.min(#list, max) do
    if i > 1 then label[#label + 1] = ", " end
    label[#label + 1] = tile_name(list[i])
  end
  if #list > max then label[#label + 1] = { "hf-foundation.more", tostring(#list - max) } end
  return label
end

local function first_icon(proto)
  if not proto then return nil end
  if proto.icons and proto.icons[1] and proto.icons[1].icon then
    return { icon = proto.icons[1].icon, icon_size = proto.icons[1].icon_size or 64 }
  end
  if proto.icon then return { icon = proto.icon, icon_size = proto.icon_size or 64 } end
end

local function percent(value)
  return string.format("%d", value) .. "%"
end

-- "+10% speed, +5% productivity, -15% consumption"
local function effects_text(values)
  local parts = { "" }
  for _, e in ipairs(EFFECTS) do
    local v = values[e.key]
    if v > 0 then
      if #parts > 1 then parts[#parts + 1] = ", " end
      parts[#parts + 1] = (e.multiplier < 0 and "-" or "+") .. percent(v) .. " "
      parts[#parts + 1] = { "hf-effect." .. e.key }
    end
  end
  return parts
end

-- 3. Build the prototypes.
local new, summary = {}, {}
for index, group in ipairs(group_list) do
  local key = group.key
  local category = "hf-foundation-" .. key
  local label = tile_label(group.tiles, NAME_TILES)
  local icon = first_icon(placed_by[key]) or first_icon(tiles[key]) or FALLBACK_ICON
  local order = string.format("zz[hf-foundation]-%03d", index)
  local slots = 1

  -- One module carries the whole bonus, so planning a machine takes the beacon plus one click (0.3.0). Helmod
  -- refuses a beacon module with a positive effect the recipe doesn't allow (Player.checkBeaconLimitationModule),
  -- which would drop the whole bonus on recipes without productivity, while SF in game still gives them speed and
  -- efficiency. So a group with productivity and another effect also gets a module without productivity; on such
  -- recipes Helmod's selector offers only that one, elsewhere both (the full one first).
  local function module(suffix, skip, desc_key, order_suffix)
    local effect, icon_layers = {}, { { icon = icon.icon, icon_size = icon.icon_size } }
    for i, e in ipairs(EFFECTS) do
      local value = group.values[e.key]
      if value > 0 and e.key ~= skip then
        effect[e.field] = (value / 100) * e.multiplier -- SF's formula, so the float is identical
        icon_layers[#icon_layers + 1] = { icon = e.icon, icon_size = 64, scale = 0.2, shift = { -10 + 10 * (i - 1), 10 } }
      end
    end
    local values = {}
    for k, v in pairs(group.values) do values[k] = (k == skip) and 0 or v end
    return {
      type = "module",
      name = "hf-foundation-module-" .. key .. suffix,
      localised_name = { desc_key and "item-name.hf-foundation-module-" .. desc_key or "item-name.hf-foundation-module", label },
      localised_description = { "item-description.hf-foundation-module", effects_text(values) },
      icons = icon_layers,
      hidden = true, -- Helmod's module list (Player.getModules) has no hidden filter
      flags = { "hide-from-bonus-gui" },
      auto_recycle = false,
      subgroup = "other",
      category = category, -- own category per group: only that group's Foundation beacon accepts it
      tier = 0,
      order = order .. "-" .. order_suffix,
      stack_size = 1,
      effect = effect,
      -- a module quality picked in Helmod must not scale the planning value
      speed_quality_multiplier = 0,
      productivity_quality_multiplier = 0,
      consumption_quality_multiplier = 0,
      pollution_quality_multiplier = 0,
      quality_quality_multiplier = 0,
      requires_beacon_alt_mode = false,
    }
  end
  new[#new + 1] = module("", nil, nil, "a")
  local v0 = group.values
  if v0.productivity > 0 and (v0.speed > 0 or v0.efficiency > 0) then
    new[#new + 1] = module("-no-productivity", "productivity", "no-productivity", "b")
  end

  new[#new + 1] = { type = "module-category", name = category, hidden = true }

  new[#new + 1] = {
    type = "beacon",
    name = "hf-foundation-" .. key,
    localised_name = { "entity-name.hf-foundation", label },
    localised_description = { "entity-description.hf-foundation", effects_text(group.values),
      tile_label(group.tiles, DESC_TILES) },
    icon = icon.icon,
    icon_size = icon.icon_size,
    hidden = false,                  -- required: Helmod's beacon list skips hidden beacons
    hidden_in_factoriopedia = true,  -- Helmod does not look at this
    order = order,
    -- no item, no placeable_by, no minable, no recipe: cannot be built, crafted or mined
    flags = {
      "placeable-off-grid", "not-on-map", "not-blueprintable", "not-deconstructable", "not-upgradable",
      "hide-alt-info", "no-copy-paste", "no-automated-item-insertion", "no-automated-item-removal",
      "not-repairable", "not-flammable", "not-selectable-in-game", "not-in-made-in", "not-in-kill-statistics",
      "not-in-bonus-gui", "not-rotatable",
    },
    selectable_in_game = false,
    allow_copy_paste = false,
    collision_box = { { 0, 0 }, { 0, 0 } },
    selection_box = { { 0, 0 }, { 0, 0 } },
    collision_mask = { layers = {} },
    energy_source = { type = "void" },
    energy_usage = "1W",             -- negligible if Helmod's "beacons per factory" is left above 0
    -- parameters of SF's sf-tile-bonus beacon
    supply_area_distance = 0,
    distribution_effectivity = 1,
    distribution_effectivity_bonus_per_quality_level = 0,
    quality_affects_module_slots = false,
    profile = { 1 },
    beacon_counter = "same_type",
    module_slots = slots,
    allowed_effects = { "speed", "productivity", "consumption", "pollution", "quality" },
    allowed_module_categories = { category },
  }
  local v = group.values
  summary[#summary + 1] = string.format("%s (speed %d, productivity %d, efficiency %d; %d tiles: %s)", key, v.speed,
    v.productivity, v.efficiency, #group.tiles, table.concat(group.tiles, " "))
end

data:extend(new)
log("helmod-foundations: " .. #group_list .. " Foundation beacons (walking-speed scaling "
  .. tostring(Shared.SETTING.WalkSpeedScaling) .. ", local effects " .. tostring(Shared.SETTING.ExperimentalLocalEffects)
  .. "): " .. table.concat(summary, "; "))
