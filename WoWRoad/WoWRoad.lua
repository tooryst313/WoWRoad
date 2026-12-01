local name, addon = ...
local Game, Rules = addon.Game, addon.Rules
local progress, navigation, panel, activeStep, activeGroup, searchArea, character, pendingID, blocked
local initialized, refreshQueued
local displayed, refreshGuidance
local routes
local finalChecks = 0
local maxFinalChecks = 3
local actions = { prendre = "Prendre", objectif = "Objectif", rendre = "Rendre", aller = "Aller" }
local report = addon.Report.new(name, function()
    if not progress then return { loaded = false } end
    local finished = {}
    for id, result in pairs(progress.state.finished) do
        if type(id) == "string" and (result == "termine" or result == "ignore") then finished[id] = result end
    end
    return {
        loaded = true, routeId = progress.route.routeId, revision = progress.route.revision,
        activeStepId = progress.state.active, displayedStepId = activeStep and activeStep.id,
        finished = finished,
    }
end)

local function availableRoutes()
    local routes = {}
    local legacy = type(WoWPexRoute) == "table" and WoWPexRoute
    for _, route in pairs(addon.routes or {}) do
        if not legacy or route.routeId ~= legacy.routeId then routes[#routes + 1] = route end
    end
    if legacy then routes[#routes + 1] = legacy end
    table.sort(routes, function(a, b)
        local left, right = a.name or a.routeId, b.name or b.routeId
        return left == right and a.routeId < b.routeId or left < right
    end)
    return routes
end

local function selectRoute(route)
    progress = addon.Progress.new(route, character, Game)
    if progress then character.selectedRoute = route.routeId end
    activeStep, activeGroup, displayed, blocked = nil, nil, nil, nil
    finalChecks = 0
    navigation = addon.Navigation.new(character)
end

local function bindCharacter(id, legacy)
    if type(WoWRoadCharacters[id]) ~= "table" then
        local old = type(WoWPexProgress) == "table" and WoWPexProgress or {}
        WoWRoadCharacters[id] = { panelPosition = old.panelPosition, routes = legacy and old.routes or {} }
    end
    character = WoWRoadCharacters[id]
    WoWPexProgress = nil
    pendingID = nil
    character.questsTurnedIn = type(character.questsTurnedIn) == "table" and character.questsTurnedIn or {}
    Game.readCompletedQuests(character.questsTurnedIn)
    routes = availableRoutes()
    local selected, savedRoute
    for _, route in ipairs(routes) do
        if route.routeId == character.selectedRoute then selected = route end
        if character.routes and character.routes[route.routeId] then savedRoute = savedRoute or route end
    end
    selectRoute(selected or WoWPexRoute or savedRoute or routes[1])
end

local function findCharacter()
    local id = Game.characterID()
    pendingID = nil
    if not id then return end
    if type(WoWRoadCharacters[id]) ~= "table" and type(WoWPexProgress) == "table"
        and type(WoWPexProgress.routes) == "table" and next(WoWPexProgress.routes) then
        pendingID = id
        return
    end
    bindCharacter(id, false)
end

local function button(frame, label, width, callback)
    local control = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    control:SetSize(width, 23)
    control:SetText(label)
    control:SetScript("OnClick", callback)
    return control
end

local function isFraction(value)
    return type(value) == "number" and value >= 0 and value <= 1
end

local function panelDimensions()
    local width = Game.call(UIParent.GetWidth, UIParent)
    local height = Game.call(UIParent.GetHeight, UIParent)
    if type(width) == "number" and width > 0 and type(height) == "number" and height > 0 then
        return width, height
    end
end

local function placePanel(frame)
    local saved = character and character.panelPosition
    local width, height = panelDimensions()
    frame:ClearAllPoints()
    if width and type(saved) == "table" and isFraction(saved.x) and isFraction(saved.y) then
        frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", saved.x * width, saved.y * height)
    else
        frame:SetPoint("LEFT", UIParent, "LEFT", 28, 35)
    end
end

local function savePanelPosition(frame)
    frame:StopMovingOrSizing()
    if not character then return end
    local x, y = Game.call(frame.GetCenter, frame)
    local width, height = panelDimensions()
    if width and type(x) == "number" and type(y) == "number" then
        x, y = x / width, y / height
        if isFraction(x) and isFraction(y) then character.panelPosition = { x = x, y = y } end
    end
end

local function restartRoute()
    if not progress then return end
    progress:reset()
    finalChecks = 0
    navigation = addon.Navigation.new(character)
    addon.refresh()
    report:markProgress()
    panel:Show()
end

local function canConfirm(step)
    return step and step.action == "aller" and not step.condition and not blocked
end

local function makePanel()
    local frame = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    frame:SetWidth(320)
    frame:SetClampedToScreen(true)
    placePanel(frame)
    frame:SetMovable(true)
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    frame:SetBackdropColor(.07, .09, .09, .93)
    frame:SetBackdropBorderColor(.37, .49, .43, 1)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if not Game.inCombat() then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", savePanelPosition)

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("TOPLEFT", 12, -10)
    frame.close = button(frame, "×", 23, function() frame:Hide() end)
    frame.close:SetPoint("TOPRIGHT", -7, -6)
    frame.recommencer = button(frame, "Recommencer", 105, restartRoute)
    frame.recommencer:SetPoint("RIGHT", frame.close, "LEFT", -5, 0)
    frame.routes = button(frame, "Routes", 65, function(control)
        MenuUtil.CreateContextMenu(control, function(_, menu)
            for _, route in ipairs(routes) do
                menu:CreateRadio(route.name or route.routeId,
                    function(candidate) return progress and progress.route == candidate end,
                    function(candidate)
                        if progress and progress.route == candidate then return end
                        selectRoute(candidate)
                        addon.refresh()
                        report:markProgress()
                    end, route)
            end
        end)
    end)

    frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.text:SetPoint("TOPLEFT", 12, -37)
    frame.text:SetWidth(296)
    frame.text:SetJustifyH("LEFT")
    frame.status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.status:SetPoint("TOPLEFT", frame.text, "BOTTOMLEFT", 0, -7)
    frame.status:SetWidth(296)
    frame.status:SetJustifyH("LEFT")
    frame.status:SetTextColor(.70, .80, .74)

    local function chooseLegacy(resume)
        if pendingID and pendingID == Game.characterID() then
            bindCharacter(pendingID, resume)
            placePanel(frame)
            addon.refresh()
        end
    end
    frame.resume = button(frame, "Reprendre", 95, function() chooseLegacy(true) end)
    frame.resume:SetPoint("BOTTOMLEFT", 10, 9)
    frame.restart = button(frame, "Repartir du début", 135, function() chooseLegacy(false) end)
    frame.restart:SetPoint("LEFT", frame.resume, "RIGHT", 5, 0)

    frame.done = button(frame, "Terminé", 74, function()
        if canConfirm(activeStep) then
            progress:finish(activeStep, "termine")
            addon.refresh()
            report:markProgress()
        end
    end)
    frame.done:SetPoint("BOTTOMLEFT", 10, 9)
    frame.skip = button(frame, "Passer", 65, function()
        if activeStep and not activeGroup and not blocked then
            progress:skip(activeStep)
            addon.refresh()
            report:markProgress()
        end
    end)
    frame.skip:SetPoint("LEFT", frame.done, "RIGHT", 5, 0)
    frame.map = button(frame, "Carte", 58, function()
        if navigation then navigation:openMap() end
    end)
    frame.map:SetPoint("BOTTOMRIGHT", -10, 9)
    frame.restore = button(frame, "Rétablir le guidage", 150, function() refreshGuidance(true) end)
    frame.restore:SetPoint("BOTTOMLEFT", 10, 37)
    frame.routes:SetPoint("LEFT", frame.restore, "RIGHT", 6, 0)
    return frame
end

local function groupText(group)
    local text = {}
    for _, row in ipairs(group.rows) do
        text[#text + 1] = Rules.objectiveText(row.step, row.line, row.done)
    end
    return table.concat(text, "\n")
end

local function paint(step, index, reason, guidance, group, line)
    if not panel then panel = makePanel() end
    local title, text, status
    if step then
        title = ("WoWRoad · %d/%d"):format(index, #progress.route.steps)
        if group then text = groupText(group)
        elseif step.action == "objectif" then text = Rules.objectiveText(step, line)
        else text = actions[step.action] .. (step.questName and " · " .. step.questName or "") .. "\n" .. step.instruction end
        local point = navigation.target
        local info = {}
        if point then
            info[#info + 1] = ("%s · %.2f / %.2f"):format(Game.mapName(point.uiMapId), point.x, point.y)
        else
            local mapID = step.point and step.point.uiMapId
            if type(mapID) == "number" and mapID > 0 then info[#info + 1] = Game.mapName(mapID) end
            if not blocked then info[#info + 1] = "Destination à préciser · " .. step.id end
        end
        if reason and not line then info[#info + 1] = reason end
        if group then
            for _, row in ipairs(group.rows) do
                local note = not row.done and Rules.objectiveNote(row.step)
                if note then info[#info + 1] = note end
            end
        elseif step.action == "objectif" then
            local note = Rules.objectiveNote(step)
            if note then info[#info + 1] = note end
        end
        if guidance then info[#info + 1] = guidance end
        status = table.concat(info, "\n")
    else
        title = "WoWRoad"
        if pendingID then
            text = "Ancienne progression sans propriétaire identifié. Reprendre l’associe à ce personnage."
        elseif not character then
            text = "En attente de l’identifiant du personnage."
        else
            text = progress and "Route terminée." or "Aucune route valide. Vérifie l’index Routes.xml."
        end
        status = guidance or ""
    end
    if panel.title:GetText() ~= title then panel.title:SetText(title) end
    if panel.text:GetText() ~= text then panel.text:SetText(text) end
    if panel.status:GetText() ~= status then panel.status:SetText(status) end
    panel:SetHeight(115 + panel.text:GetStringHeight() + panel.status:GetStringHeight())
    panel.resume:SetShown(pendingID ~= nil)
    panel.restart:SetShown(pendingID ~= nil)
    panel.recommencer:SetShown(progress ~= nil)
    panel.routes:SetShown(character ~= nil and MenuUtil ~= nil and #routes > 1)
    panel.done:SetShown(canConfirm(step) == true)
    panel.skip:SetShown(step and not group and not blocked and Rules.skippable(step) or false)
    panel.map:SetShown(step and navigation.mapID ~= nil or false)
    local canUseMap = not Game.inCombat()
    panel.map:SetEnabled(canUseMap)
    panel.restore:SetEnabled(step ~= nil and canUseMap)
end

refreshGuidance = function(manual)
    if not displayed then return end
    local view = displayed
    local guidance = navigation and navigation:update(view.destination, manual)
    if searchArea then searchArea:update(view.area) end
    paint(view.step, view.index, view.reason, guidance, view.group, view.line)
end

function addon.refresh()
    if not character then
        findCharacter()
        if character and panel then placePanel(panel) end
    end
    local step, index, reason, group, waiting, line
    if progress then step, index, reason, group, waiting, line = progress:update() end
    if (step and step.id) ~= (activeStep and activeStep.id) then report:markProgress() end
    activeStep, activeGroup = step, group
    if step then finalChecks = 0 end
    blocked = waiting or (progress and progress.retake ~= nil)
    local destination = group and group.destination or step
    if waiting then destination = nil end
    local area
    if not waiting then
        if group then area = group.area
        elseif step then area = progress.groups.areas[step.searchAreaId] end
    end
    displayed = { step = step, index = index, reason = reason, group = group, destination = destination, area = area, line = line }
    refreshGuidance()
end

local function queueRefresh(guidanceOnly)
    local queued = refreshQueued
    if not queued or not guidanceOnly then refreshQueued = guidanceOnly and "guidage" or "route" end
    if queued then return end
    C_Timer.After(0, function()
        local kind = refreshQueued
        refreshQueued = nil
        if kind == "guidage" then refreshGuidance() else addon.refresh() end
    end)
end

local frame = CreateFrame("Frame")
local guidanceEvents = {
    USER_WAYPOINT_UPDATED = true, SUPER_TRACKING_CHANGED = true,
    QUEST_POI_UPDATE = true, MINIMAP_UPDATE_ZOOM = true,
}
for event in pairs(guidanceEvents) do frame:RegisterEvent(event) end
local routeEvents = {}
for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "QUEST_ACCEPTED", "QUEST_LOG_UPDATE", "QUEST_REMOVED",
    "QUEST_TURNED_IN", "QUEST_WATCH_UPDATE", "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED",
    "PLAYER_REGEN_ENABLED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
}) do
    frame:RegisterEvent(event)
    routeEvents[event] = true
end
report:register(frame)
frame:SetScript("OnEvent", function(_, event, id, arg2)
    if guidanceEvents[event] then
        if initialized then queueRefresh(true) end
        return
    end
    if not routeEvents[event] then
        report:onEvent(event, id, arg2)
        return
    end
    if event == "ADDON_LOADED" then
        if id ~= name then return end
        WoWRoadCharacters = type(WoWRoadCharacters) == "table" and WoWRoadCharacters or {}
        searchArea = addon.SearchArea.new()
        return
    end
    if event == "PLAYER_ENTERING_WORLD" and not initialized then
        initialized = true
        C_Timer.NewTicker(1, function()
            report:schedule()
            local settling = not activeStep and navigation and navigation:hasGuidance() and finalChecks < maxFinalChecks
            if settling then finalChecks = finalChecks + 1 end
            if activeStep or not character or settling then
                if navigation then navigation:retry() end
                queueRefresh()
            end
        end)
    end
    if progress then
        progress:questEvent(event, id, arg2)
    elseif character and event == "QUEST_TURNED_IN" and (not issecretvalue or not issecretvalue(id))
        and type(id) == "number" then
        character.questsTurnedIn[id] = true
    end
    if navigation and (event == "ZONE_CHANGED" or event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED_INDOORS") then
        navigation:locationChanged()
    end
    if initialized then queueRefresh() end
    report:onEvent(event, id, arg2)
end)

SLASH_WOWROAD1 = "/wowroad"
SlashCmdList.WOWROAD = function(command)
    if command == "etat" then
        local version, build = Game.call(GetBuildInfo)
        print(("WoWRoad · client %s (%s) · route %s · étape %s"):format(
            version or "?", build or "?", progress and progress.route.revision or "?", activeStep and activeStep.id or "—"))
        if navigation then print("WoWRoad · " .. navigation:diagnostic()) end
    elseif command == "zone" then
        print(("WoWRoad · %s · %s"):format(activeGroup and ("groupe " .. activeGroup.id)
            or activeStep and ("étape " .. activeStep.id) or "—",
            searchArea and searchArea:diagnostic() or "Contour indisponible."))
    elseif command == "repartir" and progress then
        print("WoWRoad · /wowroad repartir confirmer pour réinitialiser cette route sur ce personnage.")
    elseif command == "repartir confirmer" then
        restartRoute()
    elseif panel then
        panel:SetShown(not panel:IsShown())
    end
end
