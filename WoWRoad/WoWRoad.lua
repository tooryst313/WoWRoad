local name, addon = ...
local Game, Rules = addon.Game, addon.Rules
local progress, navigation, panel, activeStep, activeGroup, searchArea, testGroupID
local initialized, refreshQueued
local actions = { prendre = "Prendre", objectif = "Objectif", rendre = "Rendre", aller = "Aller" }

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
    local saved = WoWPexProgress.panelPosition
    local width, height = panelDimensions()
    if width and type(saved) == "table" and isFraction(saved.x) and isFraction(saved.y) then
        frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", saved.x * width, saved.y * height)
    else
        frame:SetPoint("LEFT", UIParent, "LEFT", 28, 35)
    end
end

local function savePanelPosition(frame)
    frame:StopMovingOrSizing()
    local x, y = Game.call(frame.GetCenter, frame)
    local width, height = panelDimensions()
    if width and type(x) == "number" and type(y) == "number" then
        x, y = x / width, y / height
        if isFraction(x) and isFraction(y) then WoWPexProgress.panelPosition = { x = x, y = y } end
    end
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

    frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.text:SetPoint("TOPLEFT", 12, -37)
    frame.text:SetWidth(296)
    frame.text:SetJustifyH("LEFT")
    frame.status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.status:SetPoint("TOPLEFT", frame.text, "BOTTOMLEFT", 0, -7)
    frame.status:SetWidth(296)
    frame.status:SetJustifyH("LEFT")
    frame.status:SetTextColor(.70, .80, .74)

    frame.done = button(frame, "Terminé", 74, function()
        if activeStep and not activeGroup and (not testGroupID or activeStep.action == "aller") then
            progress:finish(activeStep, "termine")
            addon.refresh()
        end
    end)
    frame.done:SetPoint("BOTTOMLEFT", 10, 9)
    frame.skip = button(frame, "Passer", 65, function()
        if activeStep and not activeGroup and not testGroupID then
            progress:skip(activeStep)
            addon.refresh()
        end
    end)
    frame.skip:SetPoint("LEFT", frame.done, "RIGHT", 5, 0)
    frame.map = button(frame, "Carte", 58, function()
        if navigation then navigation:openMap() end
    end)
    frame.map:SetPoint("BOTTOMRIGHT", -10, 9)
    frame.follow = button(frame, "Suivre", 64, function()
        if navigation then navigation:follow() end
        addon.refresh()
    end)
    frame.follow:SetPoint("RIGHT", frame.map, "LEFT", -5, 0)
    return frame
end

local function groupText(group)
    local text = { group.name }
    for _, row in ipairs(group.rows) do
        local count
        if row.line and row.line.required then
            count = ("%d/%d"):format(row.line.fulfilled, row.line.required)
        elseif row.done then
            count = "Terminé"
        else
            count = row.line and "En cours" or "Ligne du journal indisponible"
        end
        text[#text + 1] = (row.done and "✓ " or "• ") .. row.step.instruction .. " · " .. count
    end
    return table.concat(text, "\n")
end

local function paint(step, index, reason, guidance, group)
    if not panel then panel = makePanel() end
    local title, text, status
    if step then
        title = (testGroupID and "WoWRoad · Test · %d/%d" or "WoWRoad · %d/%d"):format(index, #progress.route.steps)
        text = group and groupText(group)
            or actions[step.action] .. (step.questName and " · " .. step.questName or "") .. "\n" .. step.instruction
        local point = Rules.reliablePoint(group and group.destination or step)
        local info = {}
        if point then
            info[#info + 1] = ("%s · %.2f / %.2f"):format(Game.mapName(point.uiMapId), point.x, point.y)
        else
            local mapID = step.point and step.point.uiMapId
            if type(mapID) == "number" and mapID > 0 then info[#info + 1] = Game.mapName(mapID) end
            info[#info + 1] = "Destination à préciser · " .. step.id
        end
        if reason then info[#info + 1] = reason end
        if guidance then info[#info + 1] = guidance end
        status = table.concat(info, "\n")
    else
        title = "WoWRoad"
        text = (testGroupID and "Recette terminée. /wowroad quitter-test"
            or progress and "Route terminée.") or "Aucune route valide. Vérifie le fichier Route.lua."
        status = ""
    end
    if panel.title:GetText() ~= title then panel.title:SetText(title) end
    if panel.text:GetText() ~= text then panel.text:SetText(text) end
    if panel.status:GetText() ~= status then panel.status:SetText(status) end
    panel:SetHeight(87 + panel.text:GetStringHeight() + panel.status:GetStringHeight())
    panel.done:SetShown(step ~= nil and group == nil and (not testGroupID or step.action == "aller"))
    panel.skip:SetShown(step and not group and not testGroupID and Rules.skippable(step) or false)
    panel.map:SetShown(step and navigation.mapID ~= nil or false)
    panel.map:SetEnabled(not Game.inCombat())
    panel.follow:SetShown(step and navigation.canFollow or false)
end

function addon.refresh()
    local step, index, reason, group
    if progress then step, index, reason, group = progress:update() end
    activeStep, activeGroup = step, group
    local destination = group and group.destination or step
    local guidance = navigation and navigation:update(destination)
    if searchArea then
        local area
        if group then area = group.area
        elseif step then area = progress.groups.areas[step.searchAreaId] end
        searchArea:update(step, area, group ~= nil)
    end
    paint(step, index, reason, guidance, group)
end

local function queueRefresh()
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(0, function()
        refreshQueued = false
        addon.refresh()
    end)
end

local function loadProgress()
    local saved = WoWPexProgress.groupTest
    if type(saved) == "table" and type(saved.id) == "string"
        and type(WoWPexRoute) == "table" and saved.routeID == WoWPexRoute.routeId then
        progress = addon.Progress.new(WoWPexRoute, saved, Game, saved.id)
        if progress then
            testGroupID = saved.id
            return
        end
    end
    WoWPexProgress.groupTest = nil
    testGroupID = nil
    progress = addon.Progress.new(WoWPexRoute, WoWPexProgress, Game)
end

local frame = CreateFrame("Frame")
for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "QUEST_ACCEPTED", "QUEST_LOG_UPDATE", "QUEST_REMOVED",
    "QUEST_TURNED_IN", "QUEST_WATCH_UPDATE", "QUEST_POI_UPDATE", "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED",
    "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED", "USER_WAYPOINT_UPDATED", "SUPER_TRACKING_CHANGED",
    "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "MINIMAP_UPDATE_ZOOM",
}) do
    frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(_, event, id, arg2)
    if event == "ADDON_LOADED" then
        if id ~= name then return end
        WoWPexProgress = type(WoWPexProgress) == "table" and WoWPexProgress or {}
        loadProgress()
        navigation = addon.Navigation.new(WoWPexProgress)
        searchArea = addon.SearchArea.new()
        return
    end
    if event == "PLAYER_ENTERING_WORLD" and not initialized then
        initialized = true
        C_Timer.NewTicker(1, function() if activeStep then queueRefresh() end end)
    end
    if event == "USER_WAYPOINT_UPDATED" and navigation then navigation:waypointChanged() end
    if progress then progress:questEvent(event, id, arg2) end
    if initialized then queueRefresh() end
end)

SLASH_WOWROAD1 = "/wowroad"
SlashCmdList.WOWROAD = function(command)
    local groupID = command:match("^groupe%s+([%w_.:-]+)%s*$")
    if groupID then
        if not progress then return end
        if testGroupID == groupID then
            panel:Show()
            return
        end
        local ready, reason = progress.groups:canTest(groupID, Game)
        if not ready then
            print("WoWRoad · " .. reason)
            return
        end
        WoWPexProgress.groupTest = { id = groupID, routeID = progress.route.routeId }
        loadProgress()
        addon.refresh()
        panel:Show()
        return
    end
    if command == "etat" then
        local version, build = Game.call(GetBuildInfo)
        print(("WoWRoad · client %s (%s) · route %s · étape %s"):format(
            version or "?", build or "?", progress and progress.route.revision or "?", activeStep and activeStep.id or "—"))
    elseif command == "zone" then
        print(("WoWRoad · %s · %s"):format(activeGroup and ("groupe " .. activeGroup.id)
            or activeStep and ("étape " .. activeStep.id) or "—",
            searchArea and searchArea:diagnostic() or "Zone de test indisponible."))
    elseif command == "quitter-test" and testGroupID then
        WoWPexProgress.groupTest = nil
        loadProgress()
        addon.refresh()
    elseif panel then
        panel:SetShown(not panel:IsShown())
    end
end
