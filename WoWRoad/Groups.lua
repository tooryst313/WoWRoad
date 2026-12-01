local _, addon = ...
local Rules = addon.Rules
local Groups = {}
Groups.__index = Groups
addon.Groups = Groups

function Groups.new(route, positions)
    local self = setmetatable({ byStep = {}, areas = {} }, Groups)
    if route.searchAreas ~= nil and type(route.searchAreas) ~= "table" then return end
    if route.objectiveGroups ~= nil and type(route.objectiveGroups) ~= "table" then return end
    for _, area in ipairs(route.searchAreas or {}) do
        if type(area) ~= "table" or type(area.id) ~= "string" or self.areas[area.id]
            or type(area.uiMapId) ~= "number" or type(area.vertices) ~= "table"
            or #area.vertices < 3 or #area.vertices > 64 then return end
        self.areas[area.id] = area
    end
    local ids = {}
    for _, group in ipairs(route.objectiveGroups or {}) do
        if type(group) ~= "table" or type(group.id) ~= "string" or type(group.name) ~= "string"
            or type(group.stepIds) ~= "table" or #group.stepIds < 2 or #group.stepIds > 12
            or not Rules.reliablePoint(group) or ids[group.id] then return end
        local steps, first = {}, positions[group.stepIds[1]]
        for i, id in ipairs(group.stepIds) do
            local index = positions[id]
            local step = index and route.steps[index]
            if not first or index ~= first + i - 1 or not step or step.action ~= "objectif" or self.byStep[id] then
                return
            end
            steps[i] = step
        end
        local entry = { data = group, steps = steps, first = first }
        ids[group.id] = true
        for _, step in ipairs(steps) do self.byStep[step.id] = entry end
    end
    return self
end

function Groups:read(entry, journal)
    local lineUses, rows, byQuest = {}, {}, {}
    for i, step in ipairs(entry.steps) do
        local id = step.questId
        local state = journal[id]
        local line = Rules.matchObjective(step, state.rows, state.soleNative)
        if line then lineUses[line] = (lineUses[line] or 0) + 1 end
        rows[i] = {
            step = step,
            line = line,
            questDone = state.turnedIn or state.complete,
        }
        byQuest[id] = byQuest[id] or {}
        table.insert(byQuest[id], rows[i])
    end

    -- When every native row belongs to this exact location, identical catalogue
    -- labels can still be displayed together. All rows must finish at the stop.
    for id, members in pairs(byQuest) do
        local native = journal[id].rows
        local point = Rules.reliablePoint(members[1].step)
        local collocated = #members > 1 and native and #native == #members and point
        local ambiguous
        for _, member in ipairs(members) do
            local other = Rules.reliablePoint(member.step)
            collocated = collocated and other and point.uiMapId == other.uiMapId and point.phase == other.phase
                and point.x == other.x and point.y == other.y
            if not member.line or lineUses[member.line] ~= 1 then ambiguous = true end
        end
        if collocated and ambiguous then
            for index, member in ipairs(members) do member.line = native[index] end
        else
            for _, member in ipairs(members) do
                if member.line and lineUses[member.line] ~= 1 then member.line = nil end
            end
        end
    end

    local pending, last = 0, nil
    for _, row in ipairs(rows) do
        local line = row.line
        row.done = row.questDone or (line and line.finished == true)
        if not row.done then pending, last = pending + 1, row.step end
    end
    if pending == 0 then return end


    local group = entry.data
    local single = pending == 1 and last or nil
    local point = single and Rules.reliablePoint(single) or group.point
    local areaID = single and single.searchAreaId or group.searchAreaId
    local candidates = {}
    for _, row in ipairs(rows) do
        if not row.done and row.step.guidance == "quete" then candidates[#candidates + 1] = row.step end
    end
    local destination = {
        id = "@groupe:" .. group.id .. (single and "/" .. single.id or ""),
        guidance = "repere",
        point = point,
        questCandidates = candidates,
    }
    return { name = group.name, id = group.id, rows = rows, destination = destination, area = self.areas[areaID] }
end
