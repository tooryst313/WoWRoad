local _, addon = ...
local Game = addon.Game
local Data = {}
addon.ReportData = Data

local function read(fn, ...)
    if type(fn) ~= "function" then return nil, false end
    local ok, value = pcall(fn, ...)
    if not ok or (issecretvalue and issecretvalue(value)) then return nil, false end
    return value, true
end

local function scalar(value)
    if issecretvalue and issecretvalue(value) then return end
    local kind = type(value)
    if kind == "boolean" or kind == "string" then return value end
    if kind == "number" and value == value and math.abs(value) < math.huge then return value end
end

local function field(source, key)
    return read(function() return source[key] end)
end

local function integer(value, min)
    return type(value) == "number" and value >= min and value < math.huge and value % 1 == 0
end

local function listSize(list)
    local size = read(function() return #list end)
    if integer(size, 0) then return size end
end

local function status(partial)
    return partial and "partial" or "ok"
end

function Data.client(name)
    local ok, version, build, _, interface = pcall(GetBuildInfo)
    local api = (C_AddOns or {}).GetAddOnMetadata or GetAddOnMetadata
    return { version = ok and scalar(version) or nil, build = ok and scalar(build) or nil,
        interface = ok and scalar(interface) or nil, addonVersion = scalar(read(api, name, "Version")) }
end

function Data.identity(guid)
    local name, realm = Game.call(UnitFullName, "player")
    local _, race = Game.call(UnitRace, "player")
    local _, class = Game.call(UnitClass, "player")
    if type(realm) ~= "string" or realm == "" then realm = read(GetRealmName) end
    local faction = read(UnitFactionGroup, "player")
    local level = scalar(read(UnitLevel, "player"))
    local xp, xpMax = scalar(read(UnitXP, "player")), scalar(read(UnitXPMax, "player"))
    local data = { guid = guid, name = scalar(name), realm = scalar(realm), faction = scalar(faction),
        race = scalar(race), class = scalar(class), level = level, xp = xp, xpMax = xpMax }
    return data, status(not (data.name and data.realm and data.faction and data.race and data.class
        and level and xp and xpMax))
end

function Data.position()
    local map = C_Map or {}
    local mapID = scalar(read(map.GetBestMapForUnit, "player"))
    local zone = scalar(read(GetRealZoneText))
    if not mapID and not zone then return end
    local data = { uiMapId = mapID, zone = zone }
    if mapID then
        data.zone = zone or scalar(field(read(map.GetMapInfo, mapID), "name"))
        local vector = read(map.GetPlayerMapPosition, mapID, "player")
        local x, y = Game.call(field(vector, "GetXY"), vector)
        if x == nil and y == nil then x, y = field(vector, "x"), field(vector, "y") end
        if type(x) == "number" and type(y) == "number" and x >= 0 and x <= 1 and y >= 0 and y <= 1
            and (x ~= 0 or y ~= 0) then data.x, data.y = x * 100, y * 100 end
    end
    return data, status(not (data.zone and data.x))
end

local function completedQuests(log)
    local values = read(log.GetAllCompletedQuestIDs)
    if type(values) ~= "table" then return end
    local size = listSize(values)
    if not size then return end
    local ids, incomplete = {}, false
    for i = 1, size do
        local id = field(values, i)
        if integer(id, 1) then ids[#ids + 1] = id else incomplete = true end
    end
    table.sort(ids)
    return ids, incomplete
end

local function activeQuests(log)
    local count = read(log.GetNumQuestLogEntries)
    if not integer(count, 0) or type(log.GetInfo) ~= "function" then return end
    local entries, incomplete = {}, false
    for i = 1, count do
        local entry = read(log.GetInfo, i)
        local header = field(entry, "isHeader")
        if header ~= true then
            local id = field(entry, "questID")
            if integer(id, 1) then
                local state = Game.quest(id)
                local quest = { questId = id, title = scalar(field(entry, "title")), complete = state.complete,
                    objectives = state.objectivesReadable and (state.rows or {}) or nil }
                if not quest.title or not quest.objectives or quest.complete == nil then incomplete = true end
                for _, row in ipairs(quest.objectives or {}) do
                    if row.finished == nil then incomplete = true end
                end
                entries[#entries + 1] = quest
            else
                incomplete = true
            end
        end
    end
    return entries, incomplete
end

function Data.quests(_, previous, scanCompleted, now)
    local log = C_QuestLog or {}
    local completed, completedStatus, completedCapturedAt
    if not previous or scanCompleted then
        local values, partial = completedQuests(log)
        if values then
            completed, completedStatus, completedCapturedAt = values, status(partial), now
        elseif previous then
            completed, completedStatus, completedCapturedAt = previous.completed, "unavailable", previous.completedCapturedAt
        end
    else
        completed, completedStatus, completedCapturedAt = previous.completed, previous.completedStatus, previous.completedCapturedAt
    end
    local active, partialActive = activeQuests(log)
    if not completed and not active then return end
    return {
        completed = completed, active = active,
        completedStatus = completedStatus or "unavailable", completedCapturedAt = completedCapturedAt,
        activeStatus = active and status(partialActive) or "unavailable",
    }, status(completedStatus ~= "ok" or not active or partialActive)
end

function Data.professions()
    local skills = C_SkillInfo or {}
    local count = read(skills.GetNumSkillLines)
    if not integer(count, 0) or type(skills.GetSkillLineInfo) ~= "function" then return end
    local lines, category, incomplete = {}, nil, false
    for i = 1, count do
        local line = read(skills.GetSkillLineInfo, i)
        if field(line, "isHeader") == true then
            category = scalar(field(line, "name"))
            if field(line, "isCollapsed") ~= false then incomplete = true end
        else
            local id, rank = field(line, "skillID"), field(line, "rank")
            if integer(id, 1) and integer(rank, 0) then
                lines[#lines + 1] = { skillId = id, rank = rank, category = category,
                    name = scalar(field(line, "name")), maxRank = scalar(field(line, "maxRank")) }
            else
                incomplete = true
            end
        end
    end
    return lines, status(incomplete)
end

function Data.recipes()
    local trade = C_TradeSkillUI or {}
    local profession = scalar(read(trade.GetTradeSkillDisplayName)) or scalar(read(GetTradeSkillLine))
    if type(profession) ~= "string" or profession == "" then return end
    -- Les énumérateurs peuvent dépendre des API réellement présentes et du métier ouvert.
    local ids = read(trade.GetAllRecipeIDs)
    if type(ids) ~= "table" then ids = read(trade.GetFilteredRecipeIDs) end
    local learned = {}
    local size = type(ids) == "table" and listSize(ids)
    if size and type(trade.GetRecipeInfo) == "function" then
        for i = 1, size do
            local id = field(ids, i)
            if integer(id, 1) then
                local info = read(trade.GetRecipeInfo, id)
                if field(info, "learned") == true then
                    learned[#learned + 1] = { recipeId = id, name = scalar(field(info, "name")) }
                end
            end
        end
    else
        local count = read(GetNumTradeSkills)
        if not integer(count, 0) or type(GetTradeSkillRecipeLink) ~= "function" then return end
        for i = 1, count do
            local link = read(GetTradeSkillRecipeLink, i)
            local name, kind = Game.call(GetTradeSkillInfo, i)
            if type(link) == "string" and (kind == "optimal" or kind == "medium" or kind == "easy" or kind == "trivial") then
                local id = tonumber(link:match("|Henchant:(%d+)") or link:match("|Hspell:(%d+)"))
                if integer(id, 1) then
                    learned[#learned + 1] = { recipeId = id, name = scalar(name) }
                end
            end
        end
    end
    return { profession = profession, learned = learned }, "partial"
end

function Data.talents()
    local spec, traits, classes = C_SpecializationInfo or {}, C_Traits or {}, C_ClassTalents or {}
    local index = read(spec.GetSpecialization)
    local data = {}
    if integer(index, 1) then
        local id, name = Game.call(spec.GetSpecializationInfo, index)
        data.specialization = { index = index, id = scalar(id), name = scalar(name) }
    end
    local config = read(classes.GetActiveConfigID)
    local partial = not data.specialization
    local info = config and read(traits.GetConfigInfo, config)
    local trees = field(info, "treeIDs")
    local size = type(trees) == "table" and listSize(trees)
    if size then
        data.learned = {}
        for i = 1, size do
            local tree = field(trees, i)
            local nodes = integer(tree, 1) and read(traits.GetTreeNodes, tree)
            local count = type(nodes) == "table" and listSize(nodes)
            if not count then partial = true end
            for j = 1, count or 0 do
                local node = field(nodes, j)
                local nodeInfo = integer(node, 1) and read(traits.GetNodeInfo, config, node)
                local rank = field(nodeInfo, "activeRank")
                if integer(rank, 1) then
                    data.learned[#data.learned + 1] = {
                        treeId = tree, nodeId = node, rank = rank, entryId = scalar(field(field(nodeInfo, "activeEntry"), "entryID")),
                    }
                elseif not integer(rank, 0) then partial = true end
            end
        end
    elseif not data.specialization then return
    else partial = true end
    return data, status(partial)
end

function Data.spells()
    local book = C_SpellBook or {}
    local count, bank = read(book.GetNumSpellBookSkillLines), (Enum and Enum.SpellBookSpellBank or {}).Player
    if not integer(count, 0) or not bank or type(book.GetSpellBookItemInfo) ~= "function"
        or type(book.IsSpellKnown) ~= "function" or type(book.GetSpellBookSkillLineInfo) ~= "function" then return end
    local spells, seen, partial = {}, {}, false
    for i = 1, count do
        local line = read(book.GetSpellBookSkillLineInfo, i)
        local offset, size = field(line, "itemIndexOffset"), field(line, "numSpellBookItems")
        if integer(offset, 0) and integer(size, 0) then
            for slot = offset + 1, offset + size do
                local item = read(book.GetSpellBookItemInfo, slot, bank)
                local spell = field(item, "spellID")
                if integer(spell, 1) and not seen[spell] then
                    local known = read(book.IsSpellKnown, spell, bank)
                    if known == true then
                        spells[#spells + 1] = { spellId = spell, name = scalar(field(item, "name")) }
                        seen[spell] = true
                    elseif known ~= false then partial = true end
                elseif not item then partial = true end
            end
        else
            partial = true
        end
    end
    return spells, status(partial)
end

function Data.equipment()
    if type(GetInventoryItemID) ~= "function" then return end
    local items, readable, partial = {}, false, false
    for slot = INVSLOT_FIRST_EQUIPPED or 1, INVSLOT_LAST_EQUIPPED or 19 do
        local id, ok = read(GetInventoryItemID, "player", slot)
        if ok then readable = true end
        if integer(id, 1) then
            items[#items + 1] = { slot = slot, itemId = id, link = scalar(read(GetInventoryItemLink, "player", slot)) }
        elseif not ok or id ~= nil then partial = true end
    end
    if readable then return items, status(partial) end
end

function Data.bags()
    local container = C_Container or {}
    if type(container.GetContainerItemInfo) ~= "function" then return end
    local bags = {}
    for id = 0, NUM_BAG_SLOTS or 4 do bags[#bags + 1] = id end
    local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    if integer(reagent, #bags) then bags[#bags + 1] = reagent end
    local items, readable, partial = {}, false, false
    for _, bag in ipairs(bags) do
        local slots = read(container.GetContainerNumSlots, bag)
        if integer(slots, 0) then
            readable = true
            for slot = 1, slots do
                local item, ok = read(container.GetContainerItemInfo, bag, slot)
                if item then
                    local id, count = field(item, "itemID"), field(item, "stackCount")
                    if integer(id, 1) and integer(count, 1) then
                        items[#items + 1] = { bag = bag, slot = slot, itemId = id, count = count,
                            link = scalar(field(item, "hyperlink")) }
                    else
                        partial = true
                    end
                elseif not ok then partial = true end
            end
        else
            partial = true
        end
    end
    if readable then return items, status(partial) end
end

function Data.money()
    local value = read(GetMoney)
    if integer(value, 0) then return { copper = value }, "ok" end
end

function Data.flightPaths()
    local mapID = read((C_Map or {}).GetBestMapForUnit, "player")
    if not integer(mapID, 1) then return end
    local locations = read((C_TaxiMap or {}).GetTaxiNodesForMap, mapID)
    local count = type(locations) == "table" and listSize(locations)
    if not count then return end
    local nodes = {}
    for i = 1, count do
        local node = field(locations, i)
        local id = field(node, "nodeID")
        if integer(id, 1) and field(node, "isUndiscovered") == false then
            nodes[#nodes + 1] = { nodeId = id, name = scalar(field(node, "name")) }
        end
    end
    return { uiMapId = mapID, known = nodes }, "partial"
end

function Data.hearthstone()
    local destination = scalar(read(GetBindLocation))
    if destination == "" then destination = nil end
    local count = read((C_Item or {}).GetItemCount or GetItemCount, 6948, false)
    if not integer(count, 0) then count = nil end
    if destination or count then return { destination = destination, ordinaryCount = count }, status(not destination or count == nil) end
end
