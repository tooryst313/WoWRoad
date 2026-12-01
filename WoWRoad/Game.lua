local _, addon = ...
local Rules = addon.Rules
local Game = {}
addon.Game = Game

local function visible(value)
    return not issecretvalue or not issecretvalue(value)
end

local function call(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b, c = pcall(fn, ...)
    if ok and visible(a) and visible(b) and visible(c) then return a, b, c end
end
Game.call = call

function Game.characterID()
    local guid = call(UnitGUID, "player")
    if type(guid) == "string" and guid:match("^Player%-") then return guid end
end

function Game.readCompletedQuests(history)
    local ids = call((C_QuestLog or {}).GetAllCompletedQuestIDs)
    if type(ids) ~= "table" then return end
    for _, id in ipairs(ids) do
        if visible(id) and type(id) == "number" and id > 0 then history[id] = true end
    end
end

local function field(object, key)
    return call(function()
        local value = object[key]
        if visible(value) then return value end
    end)
end

local function xy(vector)
    if not vector then return end
    local x, y = field(vector, "x"), field(vector, "y")
    if x == nil and y == nil then x, y = call(field(vector, "GetXY"), vector) end
    if type(x) ~= "number" or type(y) ~= "number" or x ~= x or y ~= y then return end
    return x, y
end

function Game.quest(questID)
    local log = C_QuestLog or {}
    local active = call(log.IsOnQuest, questID)
    local state = { active = active }
    if active == false then state.turnedIn = call(log.IsQuestFlaggedCompleted, questID) end
    if active ~= true then return state end
    local complete, ready = call(log.IsComplete, questID), call(log.ReadyForTurnIn, questID)
    if complete == true or ready == true then state.complete = true
    elseif complete == false or ready == false then state.complete = false end
    local source = call(log.GetQuestObjectives, questID)
    if type(source) ~= "table" then return state end
    local rows = {}
    for _, row in ipairs(source) do
        local text, finished = field(row, "text"), field(row, "finished")
        -- Une liste momentanément incomplète ne fournit pas de correspondance fiable.
        if type(text) ~= "string" or text == "" then return state end
        if type(finished) ~= "boolean" then finished = nil end
        local fulfilled, required = field(row, "numFulfilled"), field(row, "numRequired")
        local counted = type(fulfilled) == "number" and type(required) == "number"
            and fulfilled >= 0 and fulfilled < math.huge and required > 0 and required < math.huge
        rows[#rows + 1] = {
            text = text, type = field(row, "type"), finished = finished,
            fulfilled = counted and fulfilled or nil, required = counted and required or nil,
        }
    end
    local expected = call(log.GetNumQuestObjectives, questID)
    if type(expected) == "number" and expected ~= #rows then return state end
    state.objectiveCount = expected
    state.soleNative = expected == 1
    state.objectivesReadable = true
    if #rows > 0 then state.rows = rows end
    return state
end

function Game.skill(skillID)
    local info = call((C_SkillInfo or {}).GetSkillLineInfoByID, skillID)
    local rank = info and field(info, "rank")
    if type(rank) == "number" then return rank end
end

function Game.level()
    return call(UnitLevel, "player")
end

function Game.mapName(id)
    local info = call((C_Map or {}).GetMapInfo, id)
    return info and field(info, "name") or ("Carte " .. id)
end

function Game.worldDistance(mapID, a, b)
    local project = (C_Map or {}).GetWorldPosFromMapPos
    local continentA, worldA = call(project, mapID, a)
    local continentB, worldB = call(project, mapID, b)
    if not continentA or continentA ~= continentB then return end
    local ax, ay = xy(worldA)
    local bx, by = xy(worldB)
    if not ax or not bx then return end
    return math.sqrt((ax - bx)^2 + (ay - by)^2)
end

function Game.distanceTo(point)
    local map = C_Map or {}
    if call(map.GetBestMapForUnit, "player") ~= point.uiMapId or call(UnitIsDeadOrGhost, "player") then return end
    local player = call(map.GetPlayerMapPosition, point.uiMapId, "player")
    local x, y = xy(player)
    if not x or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then return end
    local destination = call(CreateVector2D, point.x / 100, point.y / 100)
    if destination then return Game.worldDistance(point.uiMapId, player, destination) end
end

function Game.questLocation(step, point)
    local log = C_QuestLog or {}
    if step.action ~= "objectif" then return end
    local quest = Game.quest(step.questId)
    if quest.active ~= true or quest.complete then return end
    if point and not quest.rows then return end
    -- Un point Blizzard est associé à la quête, sans identifiant de ligne.
    local pending
    if point then
        for _, row in ipairs(quest.rows) do
            if not row.finished then
                if pending then return end
                pending = row
            end
        end
        if not pending then return end
        local matched, hasTerms = Rules.matchObjective(step, quest.rows, quest.soleNative)
        if hasTerms and matched ~= pending then return end
    end

    local function validPoint(mapID, x, y)
        if type(mapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number"
            or mapID < 1 or x ~= x or y ~= y or x < 0 or x > 1 or y < 0 or y > 1
            or (x == 0 and y == 0) then return end
        if not point then return mapID end
        -- A native objective on a different map is relevant when the player is on that map.
        if mapID ~= point.uiMapId then return mapID == Game.playerMap() and mapID or nil end
        local a, b = call(CreateVector2D, x, y), call(CreateVector2D, point.x / 100, point.y / 100)
        local distance = a and b and Game.worldDistance(mapID, a, b)
        return distance and distance <= 100 and mapID or nil
    end
    local nextMap = validPoint(call(log.GetNextWaypoint, step.questId))
    if nextMap then return nextMap end
    local current = Game.playerMap()
    local maps = {}
    if current then maps[#maps + 1] = current end
    if point and point.uiMapId ~= current then maps[#maps + 1] = point.uiMapId end
    for _, mapID in ipairs(maps) do
        local pois = call(log.GetQuestsOnMap, mapID)
        if type(pois) == "table" then
            for _, poi in ipairs(pois) do
                if field(poi, "questID") == step.questId and field(poi, "isQuestStart") == false
                    and field(poi, "inProgress") == true then
                    local result = validPoint(mapID, field(poi, "x"), field(poi, "y"))
                    if result then return result end
                end
            end
        end
    end
end

function Game.playerMap()
    local mapID = call((C_Map or {}).GetBestMapForUnit, "player")
    if type(mapID) == "number" and mapID > 0 then return mapID end
end

function Game.canSetWaypoint(point)
    return call((C_Map or {}).CanSetUserWaypointOnMap, point.uiMapId)
end

function Game.getWaypoint()
    local map = C_Map or {}
    if type(map.GetUserWaypoint) ~= "function" then return nil, false end
    local ok, waypoint = pcall(map.GetUserWaypoint)
    if not ok or not visible(waypoint) then return nil, false end
    if not waypoint then return nil, true end
    local mapID = field(waypoint, "uiMapID")
    local x, y = xy(field(waypoint, "position"))
    if not x or x < 0 or x > 1 or y < 0 or y > 1 or type(mapID) ~= "number" then return nil, false end
    return { uiMapId = mapID, x = x * 100, y = y * 100 }, true
end

function Game.setWaypoint(point)
    local map = C_Map or {}
    if Game.canSetWaypoint(point) ~= true then return end
    local waypoint = call(UiMapPoint and UiMapPoint.CreateFromCoordinates, point.uiMapId, point.x / 100, point.y / 100)
    return waypoint and call(map.SetUserWaypoint, waypoint) == true
end

function Game.waypointTracked()
    return call((C_SuperTrack or {}).IsSuperTrackingUserWaypoint)
end

function Game.trackWaypoint(enabled)
    call((C_SuperTrack or {}).SetSuperTrackedUserWaypoint, enabled)
    return Game.waypointTracked() == enabled
end

function Game.inCombat()
    return call(C_RestrictedActions and C_RestrictedActions.InCombatLockdown or InCombatLockdown) == true
end
