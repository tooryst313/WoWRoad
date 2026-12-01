local _, addon = ...
local Rules = addon.Rules
local Progress = {}
Progress.__index = Progress
addon.Progress = Progress

local questActions = { prendre = true, objectif = true, rendre = true }
local function validRoute(route)
    if type(route) ~= "table" or route.schema ~= "wowpex.route/1" or type(route.routeId) ~= "string"
        or type(route.revision) ~= "number" or type(route.steps) ~= "table" or #route.steps == 0 then
        return false
    end
    local seen = {}
    for _, step in ipairs(route.steps) do
        if type(step) ~= "table" or type(step.id) ~= "string" or type(step.instruction) ~= "string"
            or seen[step.id] or (step.action ~= "aller" and not questActions[step.action])
            or (questActions[step.action] and type(step.questId) ~= "number") then return false end
        seen[step.id] = true
    end
    return true
end

function Progress.new(route, saved, game)
    if not validRoute(route) then return end
    local positions = {}
    local quests, priorTake, lastTake, objectives = {}, {}, {}, {}
    for index, step in ipairs(route.steps) do
        positions[step.id] = index
        if step.questId then
            quests[step.questId] = true
            if step.action == "prendre" then lastTake[step.questId] = step
            else priorTake[step.id] = lastTake[step.questId] end
            if step.action == "objectif" then
                local list = objectives[step.questId] or {}
                list[#list + 1] = step
                objectives[step.questId] = list
            end
        end
    end
    local groups = addon.Groups.new(route, positions)
    if not groups then return end
    saved.routes = type(saved.routes) == "table" and saved.routes or {}
    saved.questsTurnedIn = type(saved.questsTurnedIn) == "table" and saved.questsTurnedIn or {}
    local state = saved.routes[route.routeId]
    if type(state) ~= "table" or (state.revision ~= nil and state.revision ~= route.revision) then
        state = {}
        saved.routes[route.routeId] = state
    end
    state.finished = type(state.finished) == "table" and state.finished or {}
    state.revision = route.revision
    local self = setmetatable({
        route = route, state = state, game = game, signals = {},
        positions = positions, quests = quests, priorTake = priorTake, groups = groups, objectives = objectives,
        history = saved.questsTurnedIn, firstOpen = 1,
    }, Progress)
    self:active()
    return self
end

function Progress:reset()
    self.state.finished, self.state.active = {}, nil
    self.firstOpen, self.retake = 1, nil
end

function Progress:active()
    local steps, state = self.route.steps, self.state
    local index = self.positions[state.active]
    if index and not state.finished[state.active] then return steps[index], index end
    while self.firstOpen <= #steps and state.finished[steps[self.firstOpen].id] do
        self.firstOpen = self.firstOpen + 1
    end
    local step = steps[self.firstOpen]
    state.active = step and step.id or nil
    if step then return step, self.firstOpen end
end

function Progress:finish(step, result)
    self.state.finished[step.id] = result
    self.state.active = nil
end

function Progress:skip(step)
    if Rules.skippable(step) then
        self:finish(step, "ignore")
    end
end

function Progress:questEvent(event, id, wasReplay)
    if (issecretvalue and issecretvalue(id)) or type(id) ~= "number" then return end
    if event == "QUEST_TURNED_IN" then self.history[id] = true end
    if not self.quests[id] then return end
    if event == "QUEST_ACCEPTED" then
        self.signals[id] = "accepted"
        if self.retake == id then
            for _, step in ipairs(self.route.steps) do
                if step.questId == id and self.state.finished[step.id] == "termine" then
                    self.state.finished[step.id] = nil
                end
            end
            self.firstOpen, self.state.active = 1, nil
        end
    end
    if event == "QUEST_TURNED_IN" then self.signals[id] = "turnedIn" end
    if event == "QUEST_REMOVED" and not wasReplay and self.signals[id] == "accepted" then
        self.signals[id] = nil
    end
end

function Progress:questState(id, journal)
    if not journal[id] then
        local state = self.game.quest(id)
        if self.signals[id] == "turnedIn" then
            state.active, state.turnedIn = false, true
        elseif self.signals[id] == "accepted" then
            if state.active or state.turnedIn then self.signals[id] = nil
            else state.active = true end
        end
        if state.active == false and state.turnedIn == nil and self.history[id] then state.turnedIn = true end
        if state.turnedIn then self.history[id] = true end
        state.remainingStep, state.remainingLine = Rules.remainingObjective(self.objectives[id], state)
        journal[id] = state
    end
    return journal[id]
end

function Progress:missingQuest(step, state)
    local take = self.priorTake[step.id]
    if take and state.active == false and state.turnedIn == false then
        self.retake = step.questId
        return take, self.positions[take.id], "Quête absente du journal. Reprends-la."
    end
    if state.active == nil or state.turnedIn == nil then
        return take or step, self.positions[(take or step).id], "En attente de l’état de la quête.", nil, true
    end
    return {
        id = step.id, action = "prendre", questName = step.questName,
        instruction = "Prends la quête. Le donneur n’est pas renseigné dans cette route.",
    }, self.positions[step.id], nil, nil, true
end

function Progress:checkTravel(step)
    local condition = step.condition
    if not condition then return false, "Confirmation manuelle." end
    local game = self.game
    if condition.kind == "arrivee" then
        local point = Rules.reliablePoint(step)
        local distance = point and game.distanceTo(point)
        if distance then return distance <= 25, "Arrivée à confirmer avec la position du personnage." end
        return false, "Position indisponible sur la carte de l’étape."
    elseif condition.kind == "niveau" then
        local level = game.level()
        return type(level) == "number" and level >= condition.min, "Niveau requis · " .. condition.min
    elseif condition.kind == "metier" then
        local rank = game.skill(condition.skillId)
        return type(rank) == "number" and rank >= condition.min, "Rang requis · " .. condition.min
    end
    return false, "Confirmation manuelle."
end

local function check(self, step, state)
    if step.action == "aller" then return self:checkTravel(step) end
    if state.turnedIn then return true end
    if step.action == "prendre" then
        return state.active == true, "En attente de la prise dans le journal."
    end
    if step.action == "rendre" then
        return false, state.complete and "Quête prête à rendre." or "En attente du rendu."
    end
    if state.complete then return true end
    local row = Rules.objectiveLine(step, state)
    if row then return row.finished, row.text, row end
    if step.questId == 97952 and step.objectiveId == "Npc:1" then
        local rank = self.game.skill(164)
        if rank then return false, "Forge · " .. rank .. "/20 · En attente du journal." end
    end
    return false, state.rows and "Objectif à confirmer dans le journal." or "En attente des objectifs du journal."
end

function Progress:reopenObjective(turnIn, state, index)
    if state.complete or not state.rows then return end
    local take = self.priorTake[turnIn.id]
    local first = take and self.positions[take.id] + 1 or 1
    for i = first, index - 1 do
        local step = self.route.steps[i]
        if step.action == "objectif" and step.questId == turnIn.questId
            and self.state.finished[step.id] ~= "ignore" then
            local row = Rules.objectiveLine(step, state)
            if row and row.finished == false then
                local group = self.groups.byStep[step.id]
                if group then
                    for _, member in ipairs(group.steps) do self.state.finished[member.id] = nil end
                else
                    self.state.finished[step.id] = nil
                end
                self.firstOpen = math.min(self.firstOpen, group and group.first or i)
                self.state.active = group and group.steps[1].id or step.id
                return true
            end
        end
    end
end

function Progress:update()
    -- Le journal peut déjà valider plusieurs étapes lors du chargement ou d'un événement.
    local journal = {}
    self.retake = nil
    for _ = 1, #self.route.steps do
        local step, index = self:active()
        if not step then return end
        local group = self.groups.byStep[step.id]
        if group then
            local unknown
            for _, member in ipairs(group.steps) do
                local state = self:questState(member.questId, journal)
                if state.active ~= true and not state.turnedIn then
                    if state.active == false and state.turnedIn == false then return self:missingQuest(member, state) end
                    unknown = true
                end
            end
            local view = self.groups:read(group, journal)
            if view then
                return step, group.first, unknown and "En attente de la lecture du journal." or nil, view, unknown
            end
            for _, member in ipairs(group.steps) do self:finish(member, "termine") end
        else
            local state = step.questId and self:questState(step.questId, journal)
            if step.action == "objectif" or step.action == "rendre" then
                if state.active ~= true and not state.turnedIn then
                    return self:missingQuest(step, state)
                end
            end
            if step.action ~= "rendre" or not self:reopenObjective(step, state, index) then
                local done, reason, line = check(self, step, state)
                if not done then
                    if step.action == "prendre" and (state.active == nil or state.turnedIn == nil) then
                        return step, index, "En attente de l’état de la quête.", nil, true
                    end
                    return step, index, reason, nil, nil, line
                end
                self:finish(step, "termine")
            end
        end
    end
end
