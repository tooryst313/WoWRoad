local _, addon = ...
local Rules = addon.Rules
local Groups = {}
Groups.__index = Groups
addon.Groups = Groups

function Groups.new(route, positions)
    local self = setmetatable({ byID = {}, byStep = {}, areas = {} }, Groups)
    if route.searchAreas ~= nil and type(route.searchAreas) ~= "table" then return end
    if route.objectiveGroups ~= nil and type(route.objectiveGroups) ~= "table" then return end
    for _, area in ipairs(route.searchAreas or {}) do
        if type(area) ~= "table" or type(area.id) ~= "string" or self.areas[area.id]
            or type(area.uiMapId) ~= "number" or type(area.vertices) ~= "table"
            or #area.vertices < 3 or #area.vertices > 64 then return end
        self.areas[area.id] = area
    end
    for _, group in ipairs(route.objectiveGroups or {}) do
        if type(group) ~= "table" or type(group.id) ~= "string" or type(group.name) ~= "string"
            or type(group.stepIds) ~= "table" or #group.stepIds < 2 or #group.stepIds > 12
            or not Rules.reliablePoint(group) or self.byID[group.id] then return end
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
        self.byID[group.id] = entry
        for _, step in ipairs(steps) do self.byStep[step.id] = entry end
    end
    return self
end

function Groups:canTest(id, game)
    local entry = self.byID[id]
    if not entry or entry.data.testEntry ~= true then
        return false, "Ce groupe n’a pas d’accès direct de recette."
    end
    local checked = {}
    for _, step in ipairs(entry.steps) do
        if not checked[step.questId] then
            if game.quest(step.questId).active ~= true then
                return false, "Prends d’abord la quête « " .. step.questName .. " »."
            end
            checked[step.questId] = true
        end
    end
    return true
end

function Groups:read(entry, game, signals)
    local journal, lineUses, rows = {}, {}, {}
    for i, step in ipairs(entry.steps) do
        local id = step.questId
        if not journal[id] then journal[id] = game.quest(id) end
        local state = journal[id]
        local line = Rules.matchObjective(step, state.rows)
        if line then lineUses[line] = (lineUses[line] or 0) + 1 end
        rows[i] = {
            step = step,
            line = line,
            questDone = signals[id] == "turnedIn" or state.turnedIn or state.complete,
        }
    end

    local pending, last = 0, nil
    for _, row in ipairs(rows) do
        if row.line and lineUses[row.line] ~= 1 then row.line = nil end
        local line = row.line
        row.done = row.questDone or (line and line.finished == true)
        if not row.done then pending, last = pending + 1, row.step end
    end
    if pending == 0 then return end

    local group = entry.data
    local single = pending == 1 and last or nil
    local point = single and Rules.reliablePoint(single) or group.point
    local areaID = single and single.searchAreaId or group.searchAreaId
    local destination = {
        id = "@groupe:" .. group.id .. (single and "/" .. single.id or ""),
        guidance = "repere",
        point = point,
    }
    return { name = group.name, id = group.id, rows = rows, destination = destination, area = self.areas[areaID] }
end
