local _, addon = ...
local Data, call = addon.ReportData, addon.Game.call
local field, integer = Data.field, Data.integer
local maxLatestChanges = 64

local function boolean(value)
    if type(value) == "boolean" then return value end
end

local function label(value)
    if type(value) == "string" and value ~= "" then return value end
end

local function copy(previous)
    local data = {}
    for key, value in pairs(previous or {}) do data[key] = value end
    return data
end

local function lastComplete(status, value, capturedAt, previous)
    if status == "ok" and value then return { data = value, capturedAt = capturedAt } end
    return previous
end

local function readCompleted(log)
    local source = call(log.GetAllCompletedQuestIDs)
    if type(source) ~= "table" then return end
    local count = Data.listSize(source)
    if not count then return end
    local ids, seen, incomplete = {}, {}, false
    for index = 1, count do
        local id = field(source, index)
        if integer(id, 1) then
            if not seen[id] then ids[#ids + 1], seen[id] = id, true end
        else
            incomplete = true
        end
    end
    table.sort(ids)
    return ids, incomplete
end

local function readObjectives(log, id)
    local source = call(log.GetQuestObjectives, id)
    if type(source) ~= "table" then return nil, true end
    local count = Data.listSize(source)
    if not count then return nil, true end
    local expected = call(log.GetNumQuestObjectives, id)
    if count == 0 and integer(expected, 1) then return nil, true end
    local objectives, incomplete = {}, integer(expected, 0) and expected ~= count
    for index = 1, count do
        local row = field(source, index)
        local text = label(field(row, "text"))
        local finished = boolean(field(row, "finished"))
        local fulfilled, required = field(row, "numFulfilled"), field(row, "numRequired")
        if not integer(fulfilled, 0) then fulfilled = nil end
        if not integer(required, 0) then required = nil end
        if type(row) == "table" then
            objectives[#objectives + 1] = {
                index = index, text = text, type = label(field(row, "type")), finished = finished,
                fulfilled = fulfilled, required = required,
            }
        end
        if not text or finished == nil or fulfilled == nil or required == nil then incomplete = true end
    end
    return objectives, incomplete
end

local function readActive(log)
    local count, total = call(log.GetNumQuestLogEntries)
    if not integer(count, 0) or (count > 0 and type(log.GetInfo) ~= "function") then return end
    if not integer(total, 0) then total = nil end
    local quests, seen = {}, {}
    local incomplete = not total
    for index = 1, count do
        local row = call(log.GetInfo, index)
        local header = field(row, "isHeader")
        if header == true then
            if field(row, "isCollapsed") == true then incomplete = true end
        elseif header == false then
            local id, title = field(row, "questID"), label(field(row, "title"))
            if integer(id, 1) and not seen[id] then
                seen[id] = true
                local complete = boolean(call(log.IsComplete, id))
                local ready = boolean(call(log.ReadyForTurnIn, id))
                local objectives, objectivesPartial = readObjectives(log, id)
                -- Conserver la signification historique de complete et exposer la lecture native séparément.
                if ready == true then complete = true end
                if complete == nil and ready == false then complete = false end
                quests[#quests + 1] = {
                    questId = id, title = title, complete = complete, readyForTurnIn = ready,
                    objectives = objectives, objectivesPartial = objectivesPartial or nil,
                }
                if not title or complete == nil or ready == nil or objectivesPartial then incomplete = true end
            else
                incomplete = true
            end
        else
            incomplete = true
        end
    end
    return quests, incomplete or #quests ~= total, total, seen
end

local function setChange(changes, id, kind, at, wasReplay)
    changes[id] = { kind = kind, at = at, wasReplay = wasReplay }
    local count, oldest = 0, nil
    for key, change in pairs(changes) do
        count = count + 1
        if key ~= id and (not oldest or (change.at or 0) < (changes[oldest].at or 0)
            or ((change.at or 0) == (changes[oldest].at or 0) and key < oldest)) then oldest = key end
    end
    if count > maxLatestChanges and oldest then changes[oldest] = nil end
end

local function recordTurnIn(data, id, at)
    local existing = data.observedTurnIns[id]
    if existing and existing.at and (not at or existing.at > at) then return end
    data.observedTurnIns[id] = { at = at }
    setChange(data.latestChanges, id, "turnedIn", at)
end

local function applySignal(data, event, id, at, wasReplay)
    if event == "QUEST_TURNED_IN" then
        recordTurnIn(data, id, at)
    elseif event == "QUEST_ACCEPTED" then
        setChange(data.latestChanges, id, "accepted", at)
    elseif event == "QUEST_REMOVED" then
        local previous = data.latestChanges[id]
        if not previous or previous.kind ~= "turnedIn" then
            setChange(data.latestChanges, id, "removalPending", at, wasReplay)
        end
    end
end

function Data.recordQuestSignal(previous, signal)
    local id, at = field(signal, "id"), field(signal, "at")
    if not integer(id, 1) then return previous end
    local data = copy(previous)
    data.activeStatus = data.activeStatus or "unavailable"
    data.completedStatus = data.completedStatus or "unavailable"
    data.observedTurnIns = copy(data.observedTurnIns)
    data.latestChanges = copy(data.latestChanges)
    applySignal(data, field(signal, "event"), id, integer(at, 1) and at or nil, boolean(field(signal, "wasReplay")))
    if data.active then
        data.lastCompleteActive = lastComplete(data.activeStatus, data.active, data.activeCapturedAt,
            data.lastCompleteActive)
        data.activeStatus, data.activeCause, data.activeRetained = "partial", "event-after-journal-snapshot", true
    end
    return data
end

local function reconcileChanges(log, data, active, now)
    for id, change in pairs(data.latestChanges) do
        local pending = change.kind == "removalPending"
            or (change.kind == "removed" and change.wasReplay == false and change.flaggedCompleted == nil)
        if pending and not (active and active[id]) and call(log.IsOnQuest, id) == false then
            local flagged = boolean(call(log.IsQuestFlaggedCompleted, id))
            local kind = "removed"
            if change.wasReplay == false and flagged == false then kind = "removedWithoutTurnIn" end
            data.latestChanges[id] = {
                kind = kind, at = change.at, checkedAt = now, wasReplay = change.wasReplay, flaggedCompleted = flagged,
            }
        end
    end
end

local function updateCompleted(log, data, scan, now)
    if not scan and data.completedStatus then return end
    local completed, incomplete = readCompleted(log)
    local previous = data.completed
    local contradictsPrevious = completed and #completed == 0 and previous and #previous > 0
    local lastCompleteCompleted = lastComplete(data.completedStatus, previous, data.completedCapturedAt,
        data.lastCompleteCompleted)
    if not completed or contradictsPrevious then
        data.completedStatus = "unavailable"
        data.completedCause = contradictsPrevious and "empty-contradicts-previous" or "bulk-unavailable"
        data.completedRetained = previous ~= nil or nil
        data.lastCompleteCompleted = lastCompleteCompleted
        return
    end
    local turnInObserved = #completed == 0 and next(data.observedTurnIns) ~= nil
    data.completed = completed
    data.completedCapturedAt = now
    data.completedRetained = nil
    data.completedCause = turnInObserved and "empty-after-observed-turn-in" or (incomplete and "invalid-bulk-entry" or nil)
    data.completedStatus = data.completedCause and "partial" or "ok"
    data.lastCompleteCompleted = data.completedCause and lastCompleteCompleted or nil
end

function Data.quests(_, previous, scanCompleted, now)
    local log = C_QuestLog or {}
    local data = copy(previous)
    local active, incomplete, total, seen = readActive(log)
    local lastCompleteActive = lastComplete(data.activeStatus, data.active, data.activeCapturedAt, data.lastCompleteActive)
    data.activeTotal, data.activeVisible = total, active and #active
    local capacity = call(log.GetMaxNumQuestsCanAccept)
    data.activeCapacity = integer(capacity, 1) and capacity or nil
    if active and not (incomplete and #active == 0 and data.active and #data.active > 0) then
        data.active, data.activeCapturedAt = active, now
        data.activeRetained = nil
    else
        data.activeRetained = data.active ~= nil or nil
    end
    data.activeStatus = active and (incomplete and "partial" or "ok") or "unavailable"
    data.activeCause = not active and "journal-unavailable" or (incomplete and "journal-incomplete" or nil)
    data.lastCompleteActive = data.activeCause and lastCompleteActive or nil

    data.observedTurnIns = copy(data.observedTurnIns)
    data.latestChanges = copy(data.latestChanges)
    reconcileChanges(log, data, seen, now)
    updateCompleted(log, data, scanCompleted, now)

    if not data.active and not data.completed and not next(data.observedTurnIns) and not next(data.latestChanges) then
        return nil, "unavailable", "quest-api-unavailable"
    end
    local cause = data.completedCause or data.activeCause
    return data, cause and "partial" or "ok", cause
end
