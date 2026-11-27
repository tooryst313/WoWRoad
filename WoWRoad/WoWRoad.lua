local name, addon = ...
local Game, Rules = addon.Game, addon.Rules
local progress, navigation, panel, activeStep
local initialized, refreshQueued
local actions = { prendre = "Prendre", objectif = "Objectif", rendre = "Rendre", aller = "Aller" }

local function button(frame, label, width, callback)
    local control = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    control:SetSize(width, 23)
    control:SetText(label)
    control:SetScript("OnClick", callback)
    return control
end

local function makePanel()
    local frame = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    frame:SetWidth(320)
    frame:SetPoint("RIGHT", UIParent, "RIGHT", -50, 105)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    frame:SetBackdropColor(.07, .09, .09, .93)
    frame:SetBackdropBorderColor(.37, .49, .43, 1)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)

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

    frame.done = button(frame, "Terminé", 84, function()
        if activeStep then
            progress:finish(activeStep, "termine")
            addon.refresh()
        end
    end)
    frame.done:SetPoint("BOTTOMLEFT", 10, 9)
    frame.skip = button(frame, "Passer", 75, function()
        if activeStep then
            progress:skip(activeStep)
            addon.refresh()
        end
    end)
    frame.skip:SetPoint("LEFT", frame.done, "RIGHT", 5, 0)
    frame.map = button(frame, "Carte", 70, function()
        if navigation then navigation:openMap() end
    end)
    frame.map:SetPoint("BOTTOMRIGHT", -10, 9)
    return frame
end

local function paint(step, index, reason, guidance)
    if not panel then panel = makePanel() end
    local title, text, status
    if step then
        title = ("WoWRoad · %d/%d"):format(index, #progress.route.steps)
        text = actions[step.action] .. (step.questName and " · " .. step.questName or "") .. "\n" .. step.instruction
        status = reason or ""
        if guidance then status = status .. "\n" .. guidance end
        local point = Rules.reliablePoint(step)
        if point then
            status = status .. ("\n%s · %.2f / %.2f"):format(Game.mapName(point.uiMapId), point.x, point.y)
        end
    else
        title = "WoWRoad"
        text = progress and "Route terminée." or "Aucune route valide. Vérifie le fichier Route.lua."
        status = ""
    end
    if panel.title:GetText() ~= title then panel.title:SetText(title) end
    if panel.text:GetText() ~= text then panel.text:SetText(text) end
    if panel.status:GetText() ~= status then panel.status:SetText(status) end
    panel:SetHeight(87 + panel.text:GetStringHeight() + panel.status:GetStringHeight())
    panel.done:SetShown(step ~= nil)
    panel.skip:SetShown(step and Rules.skippable(step) or false)
    panel.map:SetShown(step and navigation.mapID ~= nil or false)
    panel.map:SetEnabled(not Game.inCombat())
end

function addon.refresh()
    local step, index, reason
    if progress then step, index, reason = progress:update() end
    activeStep = step
    local guidance = navigation and navigation:update(step)
    paint(step, index, reason, guidance)
end

local function queueRefresh()
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(0, function()
        refreshQueued = false
        addon.refresh()
    end)
end

local frame = CreateFrame("Frame")
for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "QUEST_ACCEPTED", "QUEST_LOG_UPDATE", "QUEST_REMOVED",
    "QUEST_TURNED_IN", "QUEST_WATCH_UPDATE", "QUEST_POI_UPDATE", "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED",
    "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED", "USER_WAYPOINT_UPDATED",
}) do
    frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(_, event, id, arg2)
    if event == "ADDON_LOADED" then
        if id ~= name then return end
        WoWPexProgress = type(WoWPexProgress) == "table" and WoWPexProgress or {}
        progress = addon.Progress.new(WoWPexRoute, WoWPexProgress, Game)
        navigation = addon.Navigation.new(WoWPexProgress)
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
    if command == "etat" then
        local version, build = Game.call(GetBuildInfo)
        print(("WoWRoad · client %s (%s) · route %s · étape %s"):format(
            version or "?", build or "?", progress and progress.route.revision or "?", activeStep and activeStep.id or "—"))
    elseif panel then
        panel:SetShown(not panel:IsShown())
    end
end
