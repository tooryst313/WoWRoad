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

function Progress.new(route, saved, game, testGroupID)
    if not validRoute(route) then return end
    local positions = {}
    local quests = {}
    for index, step in ipairs(route.steps) do
        positions[step.id] = index
        if step.questId then quests[step.questId] = true end
    end
    local groups = addon.Groups.new(route, positions)
    if not groups then return end
    local testGroup = testGroupID and groups.byID[testGroupID]
    if testGroupID and (not testGroup or testGroup.data.testEntry ~= true) then return end
    saved.routes = type(saved.routes) == "table" and saved.routes or {}
    local state = saved.routes[route.routeId]
    if type(state) ~= "table" then
        state = {}
        saved.routes[route.routeId] = state
    end
    state.finished = type(state.finished) == "table" and state.finished or {}
    state.revision = route.revision
    local self = setmetatable({
        route = route, state = state, game = game, signals = {},
        positions = positions, quests = quests, groups = groups, firstOpen = testGroup and testGroup.first or 1,
    }, Progress)
    self:active()
    return self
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
    if type(id) ~= "number" or (issecretvalue and issecretvalue(id)) or not self.quests[id] then return end
    if event == "QUEST_ACCEPTED" then self.signals[id] = "accepted" end
    if event == "QUEST_TURNED_IN" then self.signals[id] = "turnedIn" end
    if event == "QUEST_REMOVED" and not wasReplay and self.signals[id] == "accepted" then
        self.signals[id] = nil
    end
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

function Progress:check(step)
    if step.action == "aller" then return self:checkTravel(step) end
    if self.signals[step.questId] == "turnedIn" then return true end

    local state = self.game.quest(step.questId)
    if state.turnedIn then return true end
    if step.action == "prendre" then
        return state.active == true or self.signals[step.questId] == "accepted", "En attente de la prise dans le journal."
    end
    if step.action == "rendre" then
        if state.active == false then return false, "Quête absente du journal. Vérifie sa prise." end
        return false, state.complete and "Quête prête à rendre." or "En attente du rendu."
    end
    if state.active ~= true then
        return false, "Quête absente du journal ou données en attente."
    end
    if state.complete then return true end
    local row = Rules.matchObjective(step, state.rows)
    if row then return row.finished, row.text end
    if step.questId == 97952 and step.objectiveId == "Npc:1" then
        local rank = self.game.skill(164)
        if rank then return false, "Forge · " .. rank .. "/20 · En attente du journal." end
    end
    return false, state.rows and "Objectif à confirmer dans le journal." or "En attente des objectifs du journal."
end

function Progress:update()
    -- Le journal peut déjà valider plusieurs étapes lors du chargement ou d'un événement.
    for _ = 1, #self.route.steps do
        local step, index = self:active()
        if not step then return end
        local group = self.groups.byStep[step.id]
        if group then
            local view = self.groups:read(group, self.game, self.signals)
            if view then return step, group.first, nil, view end
            for _, member in ipairs(group.steps) do self:finish(member, "termine") end
        else
            local done, reason = self:check(step)
            if not done then return step, index, reason end
            self:finish(step, "termine")
        end
    end
end
