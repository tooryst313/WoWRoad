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
    local native = call(track.GetSuperTrackedQuestID)
    if owned.tracked == id and native ~= id then
        owned.tracked = nil
        self.suppressTrack = true
    end
    if native == id and call(track.IsSuperTrackingQuest) == true then return true end
    if self.questAttempted or self.suppressTrack or call(track.IsSuperTrackingAnything) ~= false then
        return false
    end
    self.questAttempted = true
    if not watch and not self.suppressWatch and call(log.AddQuestWatch, id) == true then
        watch = call(log.GetQuestWatchType, id)
        if watch then owned.watch, owned.watchType = id, watch end
    end
    call(track.SetSuperTrackedQuestID, id)
    if call(track.GetSuperTrackedQuestID) == id and call(track.IsSuperTrackingQuest) == true then
        owned.tracked = id
        return true
    end
    return false
end

function Navigation:clearOwnedPoint(current, readable)
    local owned = self.owned
    if not readable or not owned.point then return current, readable end
    if not samePoint(current, owned.point) then
        self:waypointChanged()
        return current, readable
    end
    if self.clearFailed then return current, readable end
    local wasTracked = Game.waypointTracked() == true
    self.writingWaypoint = true
    Game.call((C_Map or {}).ClearUserWaypoint)
    self.writingWaypoint = false
    current, readable = Game.getWaypoint()
    if readable and not samePoint(current, owned.point) then
        owned.point, owned.stepID = nil, nil
        if not current and wasTracked and Game.waypointTracked() == true then
            Game.trackWaypoint(false)
        end
        return current, readable, wasTracked and not current
    end
    self.clearFailed = true
    return current, readable
end

function Navigation:follow()
    if not self.canFollow or Game.inCombat() then return end
    local current, readable = Game.getWaypoint()
    if not readable or not samePoint(current, self.owned.point) then return end
    self.followAttempted = true
    self.followRefused = not Game.trackWaypoint(true)
end

function Navigation:pointStatus(continueTracking)
    if Game.waypointTracked() == true then return "Suivi natif du repère WoWRoad." end
    self.canFollow = true
    local track = C_SuperTrack or {}
    if not self.followAttempted and (continueTracking or Game.call(track.IsSuperTrackingAnything) == false) then
        self:follow()
        if Game.waypointTracked() == true then
            self.canFollow = false
            return "Suivi natif du repère WoWRoad."
        end
    end
    if self.followRefused then return "Suivi non activé. Essaie Suivre ou clique sur le repère dans la carte." end
    return "Repère WoWRoad posé. Clique sur Suivre pour l’activer."
end

function Navigation:update(step)
    self.mapID = nil
    self.canFollow = false
    local point = step and Rules.reliablePoint(step)
    local key = step and step.id
    if key ~= self.active then
        self.active, self.declined, self.suppress = key, nil, nil
        self.suppressWatch, self.suppressTrack = nil, nil
        self.questAttempted, self.followAttempted, self.followRefused = nil, nil, nil
        self.clearFailed = nil
    end
    local questMap = point and step.guidance == "quete" and Game.questLocation(step, point)
    self.mapID = questMap or (point and point.uiMapId)
    if Game.inCombat() then return "Guidage mis à jour après le combat." end

    local questID = questMap and step.questId or nil
    self:releaseQuest(questID)
    local owned = self.owned
    local current, readable = Game.getWaypoint()
    if readable and not self.waypointReady then
        self.waypointReady = true
        -- Le client peut ne plus avoir le repère mémorisé après /reload.
        if owned.point and not samePoint(current, owned.point) then
            owned.point, owned.stepID = nil, nil
        end
    end
    local continueTracking
    if owned.point and (not samePoint(point, owned.point) or not samePoint(current, owned.point)) then
        current, readable, continueTracking = self:clearOwnedPoint(current, readable)
    end
    if questID and self:trackQuest(questID) then
        self:clearOwnedPoint(current, readable)
        return "Suivi Blizzard de la quête."
    end
    if not point then return end
    if not readable then return "Repère natif indisponible." end
    if current then
        if samePoint(current, owned.point) then
            if not samePoint(current, point) then return "Repère précédent encore actif. Utilise la consigne." end
            owned.stepID = key
            return self:pointStatus(continueTracking)
        end
        return "Repère personnel conservé."
    end
    if self.suppress then return "Repère retiré." end
    if self.declined then return "Repère indisponible sur cette carte." end
    self.writingWaypoint = true
    local wasSet = Game.setWaypoint(point)
    self.writingWaypoint = false
    if wasSet then
        local actual = Game.getWaypoint()
        if samePoint(actual, point) then
            owned.point, owned.stepID = actual, key
            return self:pointStatus(continueTracking)
        end
    end
    self.declined = true
    return "Repère indisponible sur cette carte."
end

function Navigation:openMap()
    if self.mapID and not Game.inCombat() then Game.call((C_Map or {}).OpenWorldMap, self.mapID) end
end
