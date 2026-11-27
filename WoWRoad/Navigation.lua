local _, addon = ...
local Rules = addon.Rules
local Game = addon.Game
local Navigation = {}
Navigation.__index = Navigation
addon.Navigation = Navigation

local function samePoint(a, b)
    return a and b and a.uiMapId == b.uiMapId and math.abs(a.x - b.x) < .01 and math.abs(a.y - b.y) < .01
end

function Navigation.new(saved)
    saved.navigation = type(saved.navigation) == "table" and saved.navigation or {}
    return setmetatable({ owned = saved.navigation }, Navigation)
end

function Navigation:waypointChanged()
    if not self.writingWaypoint and self.owned.point then
        if self.active == self.owned.stepID then self.suppress = true end
        self.owned.point, self.owned.stepID = nil, nil
    end
end

function Navigation:releaseQuest(questID)
    local owned, call = self.owned, Game.call
    local track, log = C_SuperTrack or {}, C_QuestLog or {}
    if owned.tracked and owned.tracked ~= questID then
        if call(track.GetSuperTrackedQuestID) == owned.tracked then
            call(track.SetSuperTrackedQuestID, 0)
        end
        owned.tracked = nil
    end
    if owned.watch and owned.watch ~= questID then
        if call(log.GetQuestWatchType, owned.watch) == owned.watchType then
            call(log.RemoveQuestWatch, owned.watch)
        end
        owned.watch, owned.watchType = nil, nil
    end
end

function Navigation:trackQuest(id)
    local owned, call = self.owned, Game.call
    local track, log = C_SuperTrack or {}, C_QuestLog or {}
    local watch = call(log.GetQuestWatchType, id)
    if owned.watch == id and watch ~= owned.watchType then
        owned.watch, owned.watchType = nil, nil
        self.suppressWatch = true
    end
    if not watch and not self.suppressWatch and call(log.AddQuestWatch, id) == true then
        watch = call(log.GetQuestWatchType, id)
        if watch then owned.watch, owned.watchType = id, watch end
    end
    local native = call(track.GetSuperTrackedQuestID)
    if owned.tracked == id and native ~= id then
        owned.tracked = nil
        self.suppressTrack = true
    end
    if native ~= id and not self.suppressTrack and call(track.IsSuperTrackingAnything) == false then
        call(track.SetSuperTrackedQuestID, id)
        native = call(track.GetSuperTrackedQuestID)
        if native == id then owned.tracked = id end
    end
    return watch ~= nil or native == id
end

function Navigation:update(step)
    self.mapID = nil
    local point = step and Rules.reliablePoint(step)
    local key = step and step.id
    if key ~= self.active then
        self.active, self.declined, self.suppress = key, nil, nil
        self.suppressWatch, self.suppressTrack = nil, nil
    end
    local questMap = step and step.guidance == "quete" and Game.questLocation(step, point)
    self.mapID = questMap or (point and point.uiMapId)
    if Game.inCombat() then return "Guidage mis à jour après le combat." end

    local questID = questMap and step.questId or nil
    self:releaseQuest(questID)
    local owned = self.owned
    local current, readable = Game.getWaypoint()
    local expected = (step and step.guidance ~= "manuel" and not questMap) and point or nil

    if readable and owned.point then
        if not samePoint(current, owned.point) then
            if key == owned.stepID then self.suppress = true end
            owned.point, owned.stepID = nil, nil
        elseif not samePoint(owned.point, expected) then
            self.writingWaypoint = true
            Game.call((C_Map or {}).ClearUserWaypoint)
            self.writingWaypoint = false
            current, readable = Game.getWaypoint()
            if readable and not samePoint(current, owned.point) then
                owned.point, owned.stepID = nil, nil
            end
        end
    end

    if questID then
        return self:trackQuest(questID) and "Carte et suivi Blizzard." or "Indication Blizzard sur la carte."
    end
    if not expected then return end
    if not readable then return "Repère natif indisponible." end
    if current then
        if samePoint(current, owned.point) and samePoint(current, expected) then return "Repère WoWRoad sur la carte." end
        return "Repère personnel conservé."
    end
    if self.suppress then return "Repère retiré." end
    if self.declined then return "Repère indisponible sur cette carte." end
    self.writingWaypoint = true
    local wasSet = Game.setWaypoint(expected)
    self.writingWaypoint = false
    if wasSet then
        local actual = Game.getWaypoint()
        if samePoint(actual, expected) then
            owned.point, owned.stepID = actual, key
            return "Repère WoWRoad sur la carte."
        end
    end
    self.declined = true
    return "Repère indisponible sur cette carte."
end

function Navigation:openMap()
    if self.mapID and not Game.inCombat() then Game.call((C_Map or {}).OpenWorldMap, self.mapID) end
end
