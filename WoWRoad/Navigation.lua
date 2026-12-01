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

-- Seule une position relue appartient à l'addon. Une pose acceptée peut
-- n'être visible qu'au rafraîchissement suivant.
function Navigation:observe()
    local owned = self.owned
    local current, readable = Game.getWaypoint()
    local wasUnreadable = self.unreadable
    self.unreadable = not readable
    if not readable then return nil, false end
    if samePoint(current, owned.pending) then
        owned.point, owned.stepID = current, owned.pendingID
        owned.pending, owned.pendingID = nil, nil
        -- Un repère confirmé tardivement peut déjà être devenu obsolète.
        self.attempted = nil
    elseif current and not samePoint(current, owned.point) then
        -- Repère personnel, y compris pendant une écriture en attente.
        owned.pending, owned.pendingID = nil, nil
    end
    if owned.point and not samePoint(current, owned.point) then
        if not current and self.observed and self.active == owned.stepID and not self.clearing and not owned.pending
            and not self.relocationChecks and not wasUnreadable and Game.canSetWaypoint(owned.point) == true then
            self.suppress = true
        end
        owned.point, owned.stepID = nil, nil
    end
    if self.clearing and not current and self.clearing.tracked and Game.waypointTracked() == true then
        Game.trackWaypoint(false)
    end
    if self.clearing and not samePoint(current, self.clearing.point) then self.clearing = nil end
    self.observed = true
    return current, true
end

function Navigation:retry()
    self.attempted = nil
    self.releaseAttempted = nil
    if self.owned.pending then self.pendingAge = (self.pendingAge or 0) + 1 end
    if self.relocationChecks then
        self.relocationChecks = self.relocationChecks > 1 and self.relocationChecks - 1 or nil
    end
end

function Navigation:locationChanged()
    self.relocationChecks = 3
    self.attempted, self.releaseAttempted = nil, nil
    self.questAttempted, self.followAttempted, self.followRefused = nil, nil, nil
    if self.owned.pending then self.pendingAge = 3 end
end

function Navigation:releaseQuest(questID)
    local owned, call = self.owned, Game.call
    local track, log = C_SuperTrack or {}, C_QuestLog or {}
    if self.releaseAttempted then return end
    if owned.tracked and owned.tracked ~= questID then
        if call(track.GetSuperTrackedQuestID) == owned.tracked and call(track.IsSuperTrackingQuest) == true then
            self.releaseAttempted = true
            call(track.SetSuperTrackedQuestID, 0)
        end
        if call(track.GetSuperTrackedQuestID) ~= owned.tracked or call(track.IsSuperTrackingQuest) == false then
            owned.tracked = nil
        end
    end
    if owned.watch and owned.watch ~= questID then
        if call(log.GetQuestWatchType, owned.watch) == owned.watchType then
            self.releaseAttempted = true
            call(log.RemoveQuestWatch, owned.watch)
        end
        if call(log.GetQuestWatchType, owned.watch) ~= owned.watchType then
            owned.watch, owned.watchType = nil, nil
        end
    end
end

function Navigation:trackQuest(id, manual)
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
        if not self.relocationChecks and type(native) == "number" then self.suppressTrack = true end
    end
    if native == id and call(track.IsSuperTrackingQuest) == true then return true end
    local tracking = call(track.IsSuperTrackingAnything)
    if type(tracking) ~= "boolean"
        or (not manual and (self.questAttempted or self.suppressTrack or tracking)) then
        return false
    end
    self.questAttempted = true
    if not manual and not watch and not self.suppressWatch and call(log.AddQuestWatch, id) == true then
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

function Navigation:clearPoint(current)
    self.clearing = { point = current, tracked = Game.waypointTracked() == true }
    Game.call((C_Map or {}).ClearUserWaypoint)
    return self:observe()
end

function Navigation:follow()
    if Game.inCombat() then return end
    local current, readable = Game.getWaypoint()
    if not readable or not samePoint(current, self.owned.point) then return end
    self.followAttempted = true
    self.followRefused = not Game.trackWaypoint(true)
end

function Navigation:pointStatus(continueTracking, manual)
    if Game.waypointTracked() == true then return "Suivi natif du repère WoWRoad." end
    local track = C_SuperTrack or {}
    local tracking = Game.call(track.IsSuperTrackingAnything)
    if manual or (not self.followAttempted and (continueTracking or tracking == false)) then
        self:follow()
        if Game.waypointTracked() == true then
            return "Suivi natif du repère WoWRoad."
        end
    end
    if self.followRefused then return "Suivi refusé. Réessaie ou clique sur le repère dans la carte." end
    return "Repère WoWRoad posé. Clique sur Rétablir le guidage pour le suivre."
end

function Navigation:placePoint(point, key, wasTracked, manual)
    if not Game.setWaypoint(point) then return end
    self.owned.pending, self.owned.pendingID = { uiMapId = point.uiMapId, x = point.x, y = point.y }, key
    self.pendingAge = 0
    local current = self:observe()
    if samePoint(current, point) then return self:pointStatus(wasTracked, manual) end
    return "Pose demandée. En attente du repère sur la carte."
end

function Navigation:update(step, manual)
    local point = step and Rules.reliablePoint(step)
    self.target = point
    local playerMap = Game.playerMap()
    if playerMap and self.playerMap and playerMap ~= self.playerMap then self:locationChanged() end
    self.playerMap = playerMap or self.playerMap
    local key = step and step.id
    if key ~= self.active then
        self.active, self.attempted, self.suppress = key, nil, nil
        self.releaseAttempted = nil
        self.suppressWatch, self.suppressTrack = nil, nil
        self.questAttempted, self.followAttempted, self.followRefused = nil, nil, nil
    end

    local questMap = step and step.guidance == "quete" and Game.questLocation(step, point)
    local questID = questMap and step.questId or nil
    if not questID then
        for _, candidate in ipairs(step and step.questCandidates or {}) do
            local mapID = Game.questLocation(candidate, Rules.reliablePoint(candidate))
            if mapID then
                questMap, questID = mapID, candidate.questId
                break
            end
        end
    end
    self.mapID = questMap or (point and point.uiMapId)
    if questID ~= self.nativeQuest then
        self.nativeQuest = questID
        self.questAttempted = nil
    end
    if Game.inCombat() then return "Guidage mis à jour après le combat." end
    if manual and not point and not questID then return "Aucun repère exploitable pour cette étape." end

    local owned = self.owned
    local previousNative = owned.tracked
    local keepNative = step and step.action == "objectif" and step.questId == previousNative
    for _, candidate in ipairs(step and step.questCandidates or {}) do
        if candidate.questId == previousNative then
            keepNative = true
            break
        end
    end
    if not manual then self:releaseQuest(questID or (keepNative and previousNative or nil)) end
    local current, readable = self:observe()
    if manual and questID and self:trackQuest(questID, true) then return "Suivi Blizzard de la quête." end
    if not readable then
        if not manual and questID and self:trackQuest(questID) then return "Suivi Blizzard de la quête." end
        return "Repère natif temporairement indisponible."
    end
    local track = C_SuperTrack or {}
    local questTracked = current and questID and Game.call(track.GetSuperTrackedQuestID) == questID
        and Game.call(track.IsSuperTrackingQuest) == true
    if current and not owned.point then
        if questTracked then return "Suivi Blizzard de la quête." end
        if point then return "Repère personnel conservé. Retire-le pour afficher le repère de route." end
        return
    end
    if owned.pending and not questID and (self.pendingAge or 0) < 3 then
        return "En attente du repère sur la carte."
    end
    local wasTracked = current and Game.waypointTracked() == true
    if current and (not point or (questID and not samePoint(current, point))) and not self.attempted then
        self.attempted = true
        current, readable = self:clearPoint(current)
        if not readable then return "Repère natif indisponible." end
        if current and not owned.point then return "Repère personnel conservé." end
        if questID and current and not samePoint(current, point) then
            return self:placePoint(point, key, wasTracked, manual) or "Déplacement du repère en attente."
        end
        if not current and point then self.attempted = nil end
    end
    if not manual and questID and not current and self:trackQuest(questID) then return "Suivi Blizzard de la quête." end
    if not point then return current and "Retrait du dernier repère en attente." or nil end
    if samePoint(current, point) then
        owned.stepID = key
        if questTracked then return "Suivi Blizzard de la quête." end
        return self:pointStatus(wasTracked, manual)
    end
    if self.suppress and not manual then return "Repère retiré." end
    if manual or not self.attempted then
        self.attempted = true
        local status = self:placePoint(point, key, wasTracked, manual)
        if status then return status end
        if current then
            current, readable = self:observe()
            if readable and samePoint(current, owned.point) then
                current, readable = self:clearPoint(current)
                if readable and not current then
                    status = self:placePoint(point, key, wasTracked, manual)
                    if status then return status end
                end
            end
        end
    end
    if current then return "Repère précédent encore actif. Utilise la consigne." end
    return "Repère indisponible sur cette carte."
end

function Navigation:openMap()
    if self.mapID and not Game.inCombat() then Game.call((C_Map or {}).OpenWorldMap, self.mapID) end
end

function Navigation:hasGuidance()
    local owned = self.owned
    return owned.point or owned.pending or owned.tracked or owned.watch
end

local function coordinates(point)
    if not point then return "aucun" end
    return ("%d (%.2f / %.2f)"):format(point.uiMapId, point.x, point.y)
end

function Navigation:diagnostic()
    local current, readable = Game.getWaypoint()
    local ownership = samePoint(current, self.owned.point) and "WoWRoad"
        or current and "non attribué" or "—"
    local playerMap = Game.playerMap()
    local interior = Game.call(IsIndoors)
    local placement = self.target and Game.canSetWaypoint(self.target)
    return ("destination %s · repère lu %s · propriétaire %s · carte joueur %s · intérieur %s · pose %s · quête native %s"):format(
        coordinates(self.target), readable and coordinates(current) or "illisible", ownership,
        tostring(playerMap or "—"), tostring(interior), tostring(placement), tostring(self.nativeQuest or "—"))
end
