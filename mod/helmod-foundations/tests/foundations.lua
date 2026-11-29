-- Tests for helmod-foundations, run with FactorioTest (https://mods.factorio.com/mod/factorio-test).
-- Loaded only when the factorio-test mod is active; never runs in a normal game.
--
-- The expected bonuses come from Stable Foundations' own runtime code (scripts/tiles.lua, getTileReinforcement on
-- the runtime tile prototypes), not from this mod's data stage, so the prototypes are checked against what SF
-- really applies. The live test builds machines on an own lab surface and compares LuaEntity.effects.

local SF = script.active_mods["StableFoundations"] ~= nil
local EFFECTS = {
	{ key = "speed", field = "speed", multiplier = 1 },
	{ key = "productivity", field = "productivity", multiplier = 1 },
	{ key = "efficiency", field = "consumption", multiplier = -1 },
}
local TOLERANCE = 0.002 -- the engine stores effects at fixed precision; distinct bonuses differ by >= 0.01

local function ours(kind)
	local found = {}
	for name, proto in pairs(prototypes[kind]) do
		if name:find("^hf%-foundation") then found[name] = proto end
	end
	return found
end

local function count(t)
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	return n
end

-- Our beacons with the effect of their full module: { [beacon name] = { category=, modules=, full=, speed=, ... } }
local function beacon_effects()
	local modules_by_category = {}
	for name, item in pairs(ours("item")) do
		if item.type == "module" then
			local list = modules_by_category[item.category] or {}
			list[#list + 1] = item
			modules_by_category[item.category] = list
		end
	end
	local result = {}
	for name, beacon in pairs(ours("entity")) do
		local categories = beacon.allowed_module_categories or {}
		local category = next(categories)
		local entry = { beacon = beacon, category = category, modules = modules_by_category[category] or {},
			speed = 0, productivity = 0, consumption = 0 }
		local full_name = "hf-foundation-module-" .. name:sub(#"hf-foundation-" + 1)
		for _, m in ipairs(entry.modules) do
			if m.name == full_name then entry.full = m end
		end
		for field, v in pairs(entry.full and entry.full.module_effects or {}) do entry[field] = v end
		result[name] = entry
	end
	return result
end

local function values_key(speed, productivity, consumption)
	return string.format("%.2f/%.2f/%.2f", speed, productivity, consumption)
end

if not SF then
	describe("without Stable Foundations", function()
		test("creates no prototypes", function()
			assert(count(ours("entity")) == 0, "beacons: " .. serpent.line(ours("entity")))
			assert(count(ours("item")) == 0, "items")
			assert(count(ours("module_category")) == 0, "module categories")
		end)
	end)
	return
end

local Shared = require("__StableFoundations__.shared")
local Tiles = require("__StableFoundations__.scripts.tiles")(Shared)

-- SF's runtime bonus per tile, as effect fields: { [tile] = { speed=, productivity=, consumption= } }, bonus tiles only
local function sf_bonuses()
	local result = {}
	for name in pairs(prototypes.tile) do
		local rate = Tiles.getTileReinforcement(name)
		if rate then
			local e, any = {}, false
			for _, eff in ipairs(EFFECTS) do
				local v = rate[eff.key] or 0
				e[eff.field] = (v / 100) * eff.multiplier
				if v > 0 then any = true end
			end
			if any then result[name] = e end
		end
	end
	return result
end

describe("prototypes", function()
	test("one Foundation beacon per distinct SF bonus, with SF's values", function()
		local beacons = beacon_effects()
		local by_values = {}
		for name, b in pairs(beacons) do
			local k = values_key(b.speed, b.productivity, b.consumption)
			assert(not by_values[k], "two beacons with " .. k .. ": " .. name .. ", " .. tostring(by_values[k]))
			by_values[k] = name
		end
		local tiles = sf_bonuses()
		local used = {}
		for tile, e in pairs(tiles) do
			local k = values_key(e.speed, e.productivity, e.consumption)
			assert(by_values[k], "no Foundation beacon for tile " .. tile .. " (" .. k .. ")")
			used[by_values[k]] = true
		end
		for name in pairs(beacons) do
			assert(used[name], name .. " matches no tile's SF bonus")
			-- the beacon is named after a tile that gives exactly its bonus
			local tile = name:sub(#"hf-foundation-" + 1)
			local e = tiles[tile]
			assert(e, name .. ": " .. tile .. " gives no SF bonus")
			local b = beacons[name]
			for _, eff in ipairs(EFFECTS) do
				assert(math.abs(b[eff.field] - e[eff.field]) < 1e-9, name .. " " .. eff.field .. " " .. b[eff.field] .. " vs SF " .. e[eff.field])
			end
		end
		assert(count(beacons) > 0, "no beacons although SF gives bonuses")
		print("beacons: " .. serpent.line(by_values))
	end)

	test("beacons are plannable but not buildable", function()
		for name, b in pairs(beacon_effects()) do
			local p = b.beacon
			assert(p.type == "beacon", name)
			assert(not p.hidden, name .. " hidden (Helmod skips hidden beacons)")
			assert(p.hidden_in_factoriopedia, name .. " shown in Factoriopedia")
			assert(not p.items_to_place_this or #p.items_to_place_this == 0, name .. " has an item")
			assert(p.distribution_effectivity == 1, name .. " effectivity")
			assert(p.beacon_counter == "same_type", name .. " counter")
			assert(#p.profile == 1 and p.profile[1] == 1, name .. " profile")
			assert(p.module_inventory_size == 1, name .. " slots " .. p.module_inventory_size)
			assert(count(p.allowed_module_categories) == 1, name .. " categories")
			assert(b.full, name .. " has no full module")
			-- the full module, plus a no-productivity one exactly when productivity comes with another effect
			local others = (b.speed ~= 0 or b.consumption ~= 0)
			local want = (b.productivity ~= 0 and others) and 2 or 1
			assert(#b.modules == want, name .. " has " .. #b.modules .. " modules, want " .. want)
			for _, m in ipairs(b.modules) do
				assert(m.hidden, m.name .. " not hidden")
				if m ~= b.full then
					assert(m.name == b.full.name .. "-no-productivity", m.name .. " unexpected")
					assert(not m.module_effects.productivity, m.name .. " has productivity")
					for _, f in ipairs({ "speed", "consumption" }) do
						assert(math.abs((m.module_effects[f] or 0) - b[f]) < 1e-9, m.name .. " " .. f)
					end
				end
				-- quality picked in Helmod must not change the planning value
				local legendary = prototypes.quality["legendary"] and m.get_module_effects and m.get_module_effects("legendary")
				if legendary then
					for field, v in pairs(m.module_effects) do
						assert(math.abs((legendary[field] or 0) - v) < 1e-9, m.name .. " scales with quality")
					end
				end
			end
		end
	end)

	test("Helmod's beacon filter lists every Foundation beacon", function()
		-- model/Player.lua getProductionsBeacon: type beacon and not hidden
		local listed = prototypes.get_entity_filtered({
			{ filter = "type", type = "beacon", mode = "or" },
			{ filter = "hidden", invert = true, mode = "and" },
		})
		for name in pairs(beacon_effects()) do
			assert(listed[name], name .. " not in Helmod's beacon list")
		end
	end)
end)

describe("live bonus", function()
	local surface
	local MACHINE, RECIPE = "assembling-machine-3", "iron-gear-wheel"

	before_all(function()
		surface = game.create_surface("hf-test")
		surface.generate_with_lab_tiles = true
		surface.request_to_generate_chunks({ 0, 0 }, 4)
		surface.force_generate_chunk_requests()
	end)

	after_all(function()
		game.delete_surface(surface)
	end)

	test("a paved machine gets exactly its Foundation beacon's values", function()
		local beacons = beacon_effects()
		local cases = {}
		local x = 0
		local function machine(tile)
			x = x + 6
			local pos = { x + 0.5, 0.5 }
			if tile then
				local t = {}
				for dx = -2, 2 do
					for dy = -2, 2 do t[#t + 1] = { name = tile, position = { x + dx, dy } } end
				end
				surface.set_tiles(t, true, true, true, true)
			end
			local e = surface.create_entity({ name = MACHINE, position = pos, force = "player", recipe = RECIPE, raise_built = true })
			assert(e, "could not create " .. MACHINE)
			return e
		end
		local bare = machine(nil)
		for name, b in pairs(beacons) do
			local tile = name:sub(#"hf-foundation-" + 1)
			cases[#cases + 1] = { beacon = name, tile = tile, entity = machine(tile), want = b }
		end
		async(600)
		local ticks = 0
		on_tick(function()
			ticks = ticks + 1
			if ticks < 120 then return end
			local base = bare.effects or {}
			local bad = {}
			for _, c in ipairs(cases) do
				local got = c.entity.effects or {}
				for _, f in ipairs({ "speed", "productivity", "consumption" }) do
					local delta = (got[f] or 0) - (base[f] or 0)
					if math.abs(delta - c.want[f]) > TOLERANCE then
						bad[#bad + 1] = string.format("%s on %s: %s %.4f, want %.4f", MACHINE, c.tile, f, delta, c.want[f])
					end
				end
			end
			if #bad == 0 then
				done()
				return false
			end
			if ticks >= 540 then
				error(table.concat(bad, "\n"))
			end
		end)
	end)
end)
