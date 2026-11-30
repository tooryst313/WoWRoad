do
    local questWrites, placements, removals, settingsWrites, progressUpdates = 0, 0, 0, 0, 0
    local setQuest, setTrack = C_SuperTrack.SetSuperTrackedQuestID, C_SuperTrack.SetSuperTrackedUserWaypoint
    local setPoint, clearPoint, getPoint = C_Map.SetUserWaypoint, C_Map.ClearUserWaypoint, C_Map.GetUserWaypoint
    local updateProgress = addon.Progress.update
    local refuseQuestTrack
    local function signalTrackingChange()
        eventFrame.OnEvent(eventFrame, "SUPER_TRACKING_CHANGED")
    end
    C_SuperTrack.SetSuperTrackedQuestID = function(id)
        questWrites = questWrites + 1
        if refuseQuestTrack then return end
        setQuest(id)
        signalTrackingChange()
    end
    C_SuperTrack.SetSuperTrackedUserWaypoint = function(enabled)
        setTrack(enabled)
        signalTrackingChange()
    end
    C_Map.SetUserWaypoint = function(point)
        placements = placements + 1
        return setPoint(point)
    end
    C_Map.ClearUserWaypoint = function()
        removals = removals + 1
        return clearPoint()
    end
    addon.Progress.update = function(...)
        progressUpdates = progressUpdates + 1
        return updateProgress(...)
    end
    local function unexpectedSettingWrite()
        settingsWrites = settingsWrites + 1
    end
    SetCVar, C_CVar.SetCVar = unexpectedSettingWrite, unexpectedSettingWrite

    local function fingerprint(value)
        if type(value) == "string" then return string.format("%q", value) end
        if type(value) ~= "table" then return type(value) .. ":" .. tostring(value) end
        local fields = {}
        for key, item in pairs(value) do fields[#fields + 1] = fingerprint(key) .. "=" .. fingerprint(item) end
        table.sort(fields)
        return "{" .. table.concat(fields, ",") .. "}"
    end
    local function clickRestore()
        equal(panel.restore:GetText(), "Rétablir le guidage")
        equal(panel.restore:IsShown(), true, "bouton permanent")
        local route, cursor, progress = WoWPexRoute, state(), fingerprint(characterState().routes)
        local originalRoute, watched = fingerprint(route), fingerprint(watch)
        local title, instruction, before = panel.title:GetText(), panel.text:GetText(), progressUpdates
        clicked = true
        panel.restore.OnClick(panel.restore)
        clicked = false
        flush()
        equal(WoWPexRoute, route, "route chargée")
        equal(fingerprint(route), originalRoute, "contenu de la route")
        equal(state(), cursor, "état enregistré de la route")
        equal(fingerprint(characterState().routes), progress, "progression de toutes les routes intacte")
        equal(panel.title:GetText(), title, "étape affichée")
        equal(panel.text:GetText(), instruction, "consigne et compteurs affichés")
        equal(progressUpdates, before, "aucune progression au clic ni à la notification cartographique")
        equal(fingerprint(watch), watched, "liste de suivi des quêtes préservée")
        equal(settingsWrites, 0, "aucun changement de paramètre Blizzard")
    end
    local function hideOutline()
        overlay:Hide()
        for _, line in ipairs(overlay.lines) do line:Hide() end
        equal(visibleSegments(), 0)
    end

    boot(glas)
    local before = progressUpdates
    waypoint, following = nil, false
    event("USER_WAYPOINT_UPDATED")
    event("SUPER_TRACKING_CHANGED")
    event("QUEST_POI_UPDATE")
    event("MINIMAP_UPDATE_ZOOM")
    equal(waypoint, nil, "retrait volontaire respecté sans clic")
    equal(progressUpdates, before, "événements cartographiques seuls")
    clickRestore()
    equal(pointCoordinates(), "30.22/71.65", "repère supprimé recréé sur la même étape")
    equal(following, true, "suivi rétabli")
    local placed, removed, tracked = placements, removals, trackingWrites
    clickRestore()
    clickRestore()
    equal(placements, placed, "repère correct conservé")
    equal(removals, removed, "aucun retrait superflu")
    equal(trackingWrites, tracked, "suivi correct conservé")

    waypoint, following = personal, true
    event("USER_WAYPOINT_UPDATED")
    clickRestore()
    equal(waypoint, personal, "repère personnel intact")
    equal(following, true, "suivi personnel intact faute d'emplacement")
    equal(placements, placed)
    equal(removals, removed)
    assert(panel.status:GetText():find("Repère personnel", 1, true), panel.status:GetText())

    local function setupNativeQuest()
        journal[364] = { active = true, rows = { row(first, false), row(second, true) } }
        questWaypoint = { 1420, .3412, .6424 }
    end
    boot(reference, a, nil, setupNativeQuest)
    equal(traced, 364, "quête correctement suivie au départ")
    traced = 382
    event("SUPER_TRACKING_CHANGED")
    equal(traced, 382, "changement volontaire préservé sans le clic")
    clickRestore()
    equal(traced, 364, "suivi natif de la quête rétabli à la demande")
    assert(panel.status:GetText():find("Suivi Blizzard de la quête", 1, true), panel.status:GetText())
    tracked = questWrites
    clickRestore()
    equal(questWrites, tracked, "quête correcte non réassignée")
    waypoint, traced, following = personal, nil, true
    event("USER_WAYPOINT_UPDATED")
    clickRestore()
    equal(traced, 364, "la quête peut être suivie sans déplacer le repère personnel")
    equal(waypoint, personal)
    event("USER_WAYPOINT_UPDATED")
    assert(panel.status:GetText():find("Suivi Blizzard de la quête", 1, true), panel.status:GetText())

    boot(reference, a, nil, function()
        setupNativeQuest()
        traced, denied = 382, true
    end)
    denied, refuseQuestTrack = false, true
    tracked = questWrites
    clickRestore()
    equal(questWrites, tracked + 1, "tentative de suivi de quête refusée")
    equal(pointCoordinates(), "34.12/64.24", "repli sur le repère de l'objectif")
    equal(following, true, "suivi du repère de repli activé")
    equal(watch[364], nil, "aucun ajout au suivi du journal pour le repli")
    refuseQuestTrack = false

    boot(glas, nil, nil, function() denied, traced = true, 382 end)
    denied = false
    C_Map.GetUserWaypoint = function() return nil end
    clickRestore()
    equal(following, false, "aucun suivi avant confirmation du repère")
    equal(traced, 382)
    placed = placements
    clickRestore()
    equal(placements, placed, "pas de nouvelle pose en attendant la confirmation")
    traced = 364 -- Le joueur a choisi un autre suivi pendant la pose.
    C_Map.GetUserWaypoint = getPoint
    before = progressUpdates
    event("USER_WAYPOINT_UPDATED")
    equal(pointCoordinates(), "30.22/71.65")
    equal(traced, 364, "le suivi choisi entre-temps est préservé")
    equal(progressUpdates, before)
    clickRestore()
    equal(following, true, "suivi explicite appliqué une fois le repère confirmé")

    boot(glas, nil, nil, function() trackRefusal = "always" end)
    tracked = trackingWrites
    clickRestore()
    equal(following, false, "refus du suivi respecté")
    equal(trackingWrites, tracked + 1, "une tentative au clic malgré le refus automatique")
    assert(panel.status:GetText():find("clique sur le repère", 1, true), panel.status:GetText())
    lock = true
    placed, removed, tracked = placements, removals, trackingWrites
    clickRestore()
    equal(placements, placed, "pas de pose en combat")
    equal(removals, removed, "pas d'effacement en combat")
    equal(trackingWrites, tracked, "pas de suivi en combat")

    boot(glas, nil, nil, function() denied = true end)
    placed, tracked = placements, trackingWrites
    clickRestore()
    equal(waypoint, nil, "carte refusée par l'API")
    equal(placements, placed)
    equal(trackingWrites, tracked)
    assert(panel.status:GetText():find("Repère indisponible", 1, true), panel.status:GetText())

    boot(reference, "q98601-objectif-texte")
    placed, removed, tracked = placements, removals, trackingWrites
    clickRestore()
    equal(waypoint, nil)
    equal(placements, placed, "pas de pose sans destination")
    equal(removals, removed)
    equal(trackingWrites, tracked)
    assert(panel.status:GetText():find("Destination à préciser", 1, true), panel.status:GetText())
    print("Rétablissement : repère supprimé, clics répétés, suivi de quête, confirmation tardive, repère personnel, refus, combat et étape sans destination.")

    local areaOnly = { schema = glas.schema, routeId = "exemple-contour-seul", revision = 1,
        steps = { { id = "secteur", action = "aller", instruction = "Observer le secteur.", searchAreaId = "glas-champs" } },
        searchAreas = glas.searchAreas,
    }
    boot(areaOnly, nil, nil, function() position = vector(.3408, .6537) end)
    hideOutline()
    clickRestore()
    equal(waypoint, nil)
    equal(visibleSegments(), 7, "contour redessiné même en l'absence de repère")

    enterGlas()
    hideOutline()
    journal[376].rows[1].numFulfilled = 4
    clickRestore()
    equal(pointCoordinates(), "34.08/65.37")
    equal(visibleSegments(), 7, "contour commun redessiné au clic")
    shows("Aile de chauve-souris du crépuscule — 1/6")
    event("QUEST_WATCH_UPDATE", 376)
    shows("Aile de chauve-souris du crépuscule — 4/6")

    onlyWings()
    event("QUEST_LOG_UPDATE")
    traced, following = 382, false
    event("SUPER_TRACKING_CHANGED")
    equal(traced, 382)
    hideOutline()
    clickRestore()
    equal(pointCoordinates(), "33.41/66.75", "destination de l'objectif restant")
    equal(visibleSegments(), 5, "contour des ailes seules redessiné")
    equal(following, true, "repère du groupe de nouveau suivi")
    shows("Aile de chauve-souris du crépuscule — 1/6")

    journal[376].rows[1].finished = true
    eventFrame.OnEvent(eventFrame, "USER_WAYPOINT_UPDATED")
    eventFrame.OnEvent(eventFrame, "QUEST_LOG_UPDATE")
    flush()
    active("q3901-rendre")
    equal(pointCoordinates(), "30.84/66.20", "transition automatique vers le rendu")
    equal(visibleSegments(), 0, "contour terminé retiré")
    equal(following, true)
    eventFrame.OnEvent(eventFrame, "QUEST_TURNED_IN", 3901)
    eventFrame.OnEvent(eventFrame, "SUPER_TRACKING_CHANGED")
    flush()
    active("q376-rendre")
    equal(pointCoordinates(), "30.86/66.05", "transition automatique vers le rendu suivant")
    equal(following, true)
    print("Rétablissement : contour commun et contour des ailes, compteurs inchangés au clic, événements du journal et transitions automatiques préservés.")

    C_SuperTrack.SetSuperTrackedQuestID, C_SuperTrack.SetSuperTrackedUserWaypoint = setQuest, setTrack
    C_Map.SetUserWaypoint, C_Map.ClearUserWaypoint = setPoint, clearPoint
    addon.Progress.update, SetCVar, C_CVar.SetCVar = updateProgress, nil, nil
end
