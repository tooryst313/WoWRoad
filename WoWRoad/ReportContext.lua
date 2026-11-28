local _, addon = ...
local Data = addon.ReportData
local read, field, integer, listSize = Data.read, Data.field, Data.integer, Data.listSize

local function text(value)
    if type(value) == "string" and value ~= "" then return value end
end

local function copy(source)
    local result = {}
    for key, value in pairs(source or {}) do result[key] = value end
    return result
end

local function tableField(source, key)
    local value = source and source[key]
    if type(value) == "table" then return value end
end

local function profession(trade)
    local base, child = read(trade.GetBaseProfessionInfo), read(trade.GetChildProfessionInfo)
    local baseId = field(base, "professionID")
    local childId = field(child, "professionID")
    local parentId = field(child, "parentProfessionID")
    if not integer(childId, 1) then childId = nil end
    if not integer(parentId, 1) then parentId = nil end
    if not integer(baseId, 1) then baseId = nil end
    local id = childId or baseId
    if not id then return end
    local info = childId and child or base
    local rank, maximum = field(info, "skillLevel"), field(info, "maxSkillLevel")
    return {
        professionId = id, baseProfessionId = baseId or parentId, parentProfessionId = parentId,
        profession = text(field(info, "professionName")) or text(read(trade.GetTradeSkillDisplayName, id)),
        rank = integer(rank, 0) and rank or nil, maxRank = integer(maximum, 0) and maximum or nil,
    }
end

local function reagentOption(reagent)
    local itemId, currencyId = field(reagent, "itemID"), field(reagent, "currencyID")
    if integer(itemId, 1) then return { itemId = itemId }, itemId end
    if integer(currencyId, 1) then return { currencyId = currencyId }, -currencyId end
end

local function reagentSlot(slot)
    local index, quantity = field(slot, "slotIndex"), field(slot, "quantityRequired")
    local required = field(slot, "required")
    local reagents = field(slot, "reagents")
    local size = type(reagents) == "table" and listSize(reagents)
    if not (integer(index, 1) and integer(quantity, 0) and size) then return end

    local options, byId, partial = {}, {}, false
    for i = 1, size do
        local option, id = reagentOption(field(reagents, i))
        if option then
            options[#options + 1], byId[id] = option, option
        else
            partial = true
        end
    end
    local variable = field(slot, "variableQuantities")
    local variableCount = type(variable) == "table" and listSize(variable)
    for i = 1, variableCount or 0 do
        local variation = field(variable, i)
        local _, id = reagentOption(field(variation, "reagent"))
        local amount = field(variation, "quantity")
        if id and byId[id] and integer(amount, 0) then
            byId[id].quantity = amount
        else
            partial = true
        end
    end
    local result = { slotIndex = index, quantity = quantity, options = options }
    if type(required) == "boolean" then result.required = required end
    return result, partial
end

local function recipeReagents(trade, id)
    local schematic = read(trade.GetRecipeSchematic, id, false)
    local slots = field(schematic, "reagentSlotSchematics")
    local size = type(slots) == "table" and listSize(slots)
    if not size then return nil, "unavailable" end

    local reagents, partial = {}, false
    for i = 1, size do
        local slot, incomplete = reagentSlot(field(slots, i))
        if slot then reagents[#reagents + 1] = slot end
        if not slot or incomplete then partial = true end
    end
    return reagents, Data.status(partial)
end

local function recipe(trade, id, info)
    local difficulty, trivial = field(info, "relativeDifficulty"), field(info, "maxTrivialLevel")
    local canSkillUp = field(info, "canSkillUp")
    local reagents, reagentsStatus = recipeReagents(trade, id)
    local result = { recipeId = id, name = text(field(info, "name")),
        relativeDifficulty = integer(difficulty, 0) and difficulty or nil,
        maxTrivialLevel = integer(trivial, 0) and trivial or nil,
        reagents = reagents, reagentsStatus = reagentsStatus,
    }
    if type(canSkillUp) == "boolean" then result.canSkillUp = canSkillUp end
    return result
end

function Data.recipes()
    local trade = C_TradeSkillUI or {}
    for _, name in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }) do
        local fn = trade[name]
        if type(fn) == "function" then
            local external = read(fn)
            if external == true then return nil, nil, "otherTradeSkillSource" end
            if external ~= false then return nil, nil, "unknownTradeSkillSource" end
        end
    end
    if (type(trade.IsTradeSkillReady) == "function" and read(trade.IsTradeSkillReady) ~= true)
        or (type(trade.IsDataSourceChanging) == "function" and read(trade.IsDataSourceChanging) ~= false) then
        return nil, nil, "tradeSkillLoading"
    end

    local data = profession(trade)
    if not data then return nil, nil, "tradeSkillUnidentified" end
    local ids = read(trade.GetFilteredRecipeIDs)
    local count = type(ids) == "table" and listSize(ids)
    if not count or type(trade.GetRecipeInfo) ~= "function" then return nil, nil, "recipeListUnavailable" end

    local seen, learned, unlearned = {}, {}, {}
    for i = 1, count do
        local id = field(ids, i)
        if integer(id, 1) and not seen[id] then
            seen[id] = true
            if type(trade.IsRecipeInSkillLine) ~= "function"
                or read(trade.IsRecipeInSkillLine, id, data.professionId) == true then
                local info = read(trade.GetRecipeInfo, id)
                local known = field(info, "learned")
                if known == true then learned[#learned + 1] = recipe(trade, id, info) end
                if known == false then unlearned[#unlearned + 1] = id end
            end
        end
    end
    if count > 0 and #learned + #unlearned == 0 then return nil, nil, "recipeDetailsUnavailable" end

    data.learned, data.unlearned = learned, unlearned
    return data, "partial"
end

function Data.normalizeRecipes(previous)
    local professions = tableField(previous, "byProfession")
    if not professions then return previous end
    local indexed, legacy = {}, nil
    for key, value in pairs(professions) do
        if integer(key, 1) then
            indexed[key] = value
        else
            legacy = legacy or copy(tableField(previous, "legacyByProfession"))
            legacy[key] = value
        end
    end
    if not legacy then return previous end
    return { byProfession = indexed, legacyByProfession = legacy }
end

function Data.updateRecipes(previous, current, now)
    previous = Data.normalizeRecipes(previous) or {}
    local professions = copy(tableField(previous, "byProfession"))
    local prior = professions[current.professionId] or {}
    local learned = {}
    -- La vue filtrée ne dit rien sur les recettes masquées.
    for _, entry in ipairs(prior.learned or {}) do learned[entry.recipeId] = entry end
    for _, id in ipairs(current.unlearned) do learned[id] = nil end
    for _, entry in ipairs(current.learned) do
        local old = learned[entry.recipeId]
        if entry.reagents then entry.reagentsCapturedAt = now end
        if old and old.reagents and (not entry.reagents
            or (entry.reagentsStatus ~= "ok" and (old.reagentsStatus == "ok" or old.reagentsRetained))) then
            entry.reagents, entry.reagentsCapturedAt = old.reagents, old.reagentsCapturedAt
            entry.reagentsRetained = true
        end
        entry.capturedAt = now
        learned[entry.recipeId] = entry
    end

    local observation = copy(current)
    observation.unlearned, observation.learned, observation.capturedAt = nil, {}, now
    for _, entry in pairs(learned) do observation.learned[#observation.learned + 1] = entry end
    table.sort(observation.learned, function(left, right) return left.recipeId < right.recipeId end)
    professions[current.professionId] = observation
    return { professionId = current.professionId, byProfession = professions,
        legacyByProfession = previous.legacyByProfession }
end

local function flightMapNodes(mapId)
    local taxi = C_TaxiMap or {}
    local states = Enum and Enum.FlightPathState
    if not (mapId and states) then return end
    local rows = read(taxi.GetAllTaxiNodes, mapId)
    local size = type(rows) == "table" and listSize(rows)
    if not size then return end

    local nodes, current = {}, nil
    for i = 1, size do
        local row = field(rows, i)
        local id, state = field(row, "nodeID"), field(row, "state")
        if integer(id, 1) and integer(state, 0) and field(row, "isMapLayerTransition") == false then
            local node = { nodeId = id, name = text(field(row, "name")) }
            if state == states.Current then
                node.state, current = "current", id
            elseif state == states.Reachable then
                node.state = "reachable"
            elseif state == states.Unreachable then
                node.state = "unreachable"
            end
            if node.state then nodes[#nodes + 1] = node end
        end
    end
    if current then return { uiMapId = mapId, masterNodeId = current, nodes = nodes, source = "flight-map" } end
end

local taxiStates = { CURRENT = "current", REACHABLE = "reachable", UNREACHABLE = "unreachable", DISTANT = "distant" }

local function legacyFlightMapNodes(mapId)
    local size = read(NumTaxiNodes)
    if not integer(size, 1) then return end
    local nodes, current = {}, false
    for i = 1, size do
        local name = text(read(TaxiNodeName, i))
        local kind = text(read(TaxiNodeGetType, i))
        local state = kind and taxiStates[kind]
        if name and state then
            nodes[#nodes + 1] = { name = name, state = state }
            if state == "current" then current = true end
        end
    end
    if current then return { uiMapId = mapId, nodes = nodes, source = "taxi-frame" } end
end

function Data.flightPaths()
    local mapId = read(GetTaxiMapID)
    if not integer(mapId, 1) then mapId = nil end
    local observed = flightMapNodes(mapId) or legacyFlightMapNodes(mapId)
    if not observed then return nil, nil, "flightNodesUnavailable" end
    return observed, "partial"
end

function Data.normalizeFlightPaths(previous)
    local oldMaps = tableField(previous, "byMap")
    if not oldMaps then return previous end
    local legacy = copy(tableField(previous, "legacyByMap"))
    for id, observed in pairs(oldMaps) do legacy[id] = observed end
    local result = copy(previous)
    result.byMap, result.legacyByMap = nil, legacy
    return result
end

function Data.updateFlightPaths(previous, current, now)
    local data = copy(Data.normalizeFlightPaths(previous))
    local observed = copy(current)
    observed.capturedAt = now
    if not current.masterNodeId then
        -- Les anciens indices de la fenêtre ne sont valables que pendant cette ouverture.
        data.lastObservation = observed
        return data
    end

    local masters = copy(tableField(data, "byMaster"))
    local known = copy(tableField(data, "knownByNode"))
    masters[current.masterNodeId] = observed
    for _, node in ipairs(current.nodes) do
        if node.state == "current" or node.state == "reachable" then
            known[node.nodeId] = { nodeId = node.nodeId, name = node.name, capturedAt = now }
        end
    end
    data.byMaster, data.knownByNode = masters, known
    data.lastMasterNodeId, data.uiMapId = current.masterNodeId, current.uiMapId
    return data
end

local function petSpells()
    local book = C_SpellBook or {}
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet
    if not integer(bank, 0) or type(book.GetSpellBookItemInfo) ~= "function" then return nil, "unavailable" end
    local count, readable = read(book.HasPetSpells)
    if not readable then return nil, "unavailable" end
    if count == nil then return {}, "ok" end
    if not integer(count, 0) then return nil, "unavailable" end

    local spells, seen, partial = {}, {}, false
    local itemTypes = Enum and Enum.SpellBookItemType or {}
    for i = 1, count do
        local item = read(book.GetSpellBookItemInfo, i, bank)
        local id, kind = field(item, "spellID"), field(item, "itemType")
        if not integer(id, 1) and kind ~= nil and kind == itemTypes.PetAction then
            local action = field(item, "actionID")
            if integer(action, 1) then id = read((C_PetInfo or {}).GetSpellForPetAction, action) end
        end
        if integer(id, 1) then
            if not seen[id] then
                spells[#spells + 1] = { spellId = id, name = text(field(item, "name")) }
                seen[id] = true
            end
        else
            partial = true
        end
    end
    return spells, Data.status(partial)
end

function Data.pet()
    local exists = read(UnitExists, "pet")
    if exists == false then return { active = false }, "ok" end
    if exists ~= true then return nil, nil, "petUnavailable" end

    local level = read(UnitLevel, "pet")
    local spells, spellsStatus = petSpells()
    local data = {
        active = true, guid = text(read(UnitGUID, "pet")), name = text(read(UnitName, "pet")),
        family = text(read(UnitCreatureFamily, "pet")), level = integer(level, 1) and level or nil,
        spells = spells, spellsStatus = spellsStatus,
    }
    return data, Data.status(not (data.name and data.level and data.family and spellsStatus == "ok"))
end
