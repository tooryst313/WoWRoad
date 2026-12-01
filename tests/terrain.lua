do
    local getWaypoint = C_Map.GetUserWaypoint
    local getObjectiveCount = C_QuestLog.GetNumQuestObjectives
    C_QuestLog.GetNumQuestObjectives = function(id) return #(q(id).rows or {}) end
    local function objective(id, key, label, instruction)
        return { id = "o" .. id, action = "objectif", questId = id, objectiveId = key,
            questName = "Titre de quête à ne pas répéter", journalText = label, guidance = "quete",
            instruction = instruction or label, point = { uiMapId = 1411, x = 43, y = 55, quality = "source" } }
    end
    local function counter(label, count, total, finished)
        return { text = label .. " : " .. count .. "/" .. total, numFulfilled = count,
            numRequired = total, finished = finished == true }
    end
    local peons = objective(5441, "Npc:1", "Péon",
        "Utiliser la Masse du contremaître sur les Péons paresseux, lorsqu’ils dorment.")
    local single = { schema = "wowpex.route/1", routeId = "terrain-peons", revision = 1, steps = { peons } }
    boot(single, nil, nil, function()
        mapID = 1411
        journal[5441] = { active = true, rows = { counter("Réveiller les péons", 0, 5) } }
    end)
    equal(panel.text:GetText(), "Réveiller les péons — 0/5")
    assert(panel.status:GetText():find("Masse du contremaître", 1, true))
    journal[5441].rows[1] = counter("Réveiller les péons", 3, 5)
    event("QUEST_LOG_UPDATE")
    equal(panel.text:GetText(), "Réveiller les péons — 3/5")
    journal[5441].rows[1] = counter("Réveiller les péons", 5, 5, true)
    event("QUEST_LOG_UPDATE")
    equal(state().finished[peons.id], "termine")

    local steps = {
        objective(6394, "Item:1", "Pioche de Thazz'ril", "Récupérer la pioche de Thazz'ril"),
        objective(1516, "Item:1", "Sabot de traqueur corrompu"),
        objective(794, "Item:1", "Médaillon de la Lame ardente"),
    }
    local group = { id = "grotte", name = "Objectifs du secteur", point = steps[1].point,
        stepIds = { steps[1].id, steps[2].id, steps[3].id } }
    local cave = { schema = "wowpex.route/1", routeId = "terrain-grotte", revision = 1,
        steps = steps, objectiveGroups = { group } }
    boot(cave, nil, nil, function()
        mapID = 1411
        journal[6394] = { active = true, rows = { counter("Pioche de Thazz'ril", 0, 1) } }
        journal[1516] = { active = true, rows = { counter("Sabots de traqueur corrompu", 0, 2) } }
        journal[794] = { active = true, rows = { counter("Médaillon de la Lame ardente", 0, 1) } }
    end)
    equal(panel.text:GetText(), "Pioche de Thazz'ril — 0/1\nSabots de traqueur corrompu — 0/2\nMédaillon de la Lame ardente — 0/1")
    assert(waypoint)
    journal[1516].unknown = true
    event("QUEST_LOG_UPDATE")
    assert(panel.text:GetText():find("Sabot de traqueur corrompu", 1, true))
    assert(panel.text:GetText():find("Médaillon de la Lame ardente — 0/1", 1, true))
    assert(not panel.text:GetText():find("Sabot de traqueur corrompu — ", 1, true))
    journal[1516].unknown = nil
    event("QUEST_LOG_UPDATE")
    mapID, indoors, denied, position, waypoint, following = 1500, true, true, nil, nil, false
    event("ZONE_CHANGED_INDOORS")
    panel.restore.OnClick(panel.restore)
    flush()
    equal(waypoint, nil)
    assert(panel.status:GetText():find("Repère indisponible", 1, true))

    -- Le point de quête de l’étage courant reste utilisable lorsque le repère est illisible.
    C_Map.GetUserWaypoint = function() return secretSentinel end
    questWaypoint = { 1500, .55, .50 }
    panel.restore.OnClick(panel.restore)
    equal(traced, 6394)
    assert(panel.status:GetText():find("Suivi Blizzard de la quête", 1, true))
    C_Map.GetUserWaypoint = getWaypoint
    journal[6394].rows[1] = counter("Pioche de Thazz'ril", 1, 1, true)
    journal[1516].rows[1] = counter("Sabots de traqueur corrompu", 1, 2)
    event("QUEST_LOG_UPDATE")
    equal(panel.text:GetText(), "✓ Pioche de Thazz'ril — 1/1\nSabots de traqueur corrompu — 1/2\nMédaillon de la Lame ardente — 0/1")
    equal(state().finished[steps[1].id], nil)

    mapID, indoors, denied, questWaypoint, traced = 1411, false, false, nil, nil
    event("ZONE_CHANGED_NEW_AREA")
    assert(waypoint and waypoint.uiMapID == 1411 and following == true)
    journal[1516].rows[1] = counter("Sabots de traqueur corrompu", 2, 2, true)
    journal[794].rows[1] = counter("Médaillon de la Lame ardente", 1, 1, true)
    event("QUEST_LOG_UPDATE")
    for _, step in ipairs(steps) do equal(state().finished[step.id], "termine") end
    local first = objective(91001, "Object:1", "Feu de camp")
    local second = objective(91001, "Object:2", "Feu de camp")
    second.id = "feu-2"
    local native = objective(91002, "Trigger:1", "Interagir")
    native.point = nil
    local nextMap = { id = "rendu-carte", action = "rendre", questId = 91002,
        questName = "Rendu", instruction = "Rends la quête.", guidance = "repere",
        point = { uiMapId = 1413, x = 56, y = 20, quality = "source" } }
    local testRoute = { schema = "wowpex.route/1", routeId = "terrain-v3", revision = 1,
        steps = { first, second, native, nextMap },
        objectiveGroups = { { id = "meme-lieu", name = "Objectifs du secteur", point = first.point,
            stepIds = { first.id, second.id } } } }
    boot(testRoute, nil, nil, function()
        mapID = 1411
        journal[91001] = { active = true, rows = { counter("Feu allumé", 0, 1), counter("Repos amplifié", 0, 1) } }
        journal[91002] = { active = true }
    end)
    equal(panel.text:GetText(), "Feu allumé — 0/1\nRepos amplifié — 0/1")
    journal[91001].rows[1] = counter("Feu allumé", 1, 1, true)
    event("QUEST_LOG_UPDATE")
    equal(panel.text:GetText(), "✓ Feu allumé — 1/1\nRepos amplifié — 0/1")
    questWaypoint = { 1413, .56, .20 }
    journal[91001].rows[2] = counter("Repos amplifié", 1, 1, true)
    event("QUEST_LOG_UPDATE")
    active(native.id)
    equal(traced, 91002, "suivi natif sans coordonnées dans la route")
    journal[91002].complete = true
    event("QUEST_LOG_UPDATE")
    active(nextMap.id)
    equal(waypoint.uiMapID, 1413, "repère sur la carte de destination")
    journal[91002] = { turnedIn = true }
    event("QUEST_TURNED_IN", 91002)
    equal(state().finished[nextMap.id], "termine")

    local creature = objective(91003, "Npc:1", "Sentinelle maudite")
    local item = objective(91003, "Item:1", "Insigne")
    item.id = "insigne"
    local later = objective(91003, "Npc:2", "Gardien")
    later.id = "gardien"
    local shared = objective(91004, "Item:1", "Relique")
    later.point = { uiMapId = 1411, x = 56, y = 55, quality = "source" }
    local split = { schema = "wowpex.route/1", routeId = "terrain-lignes-natives", revision = 1,
        steps = { creature, shared, item, later },
        objectiveGroups = { { id = "partie-de-quete", name = "Objectifs du secteur", point = creature.point,
            stepIds = { creature.id, shared.id, item.id } } } }
    local function nativeRow(kind, text, count, total, finished)
        local entry = counter(text, count, total, finished)
        entry.type = kind
        return entry
    end
    boot(split, nil, nil, function()
        mapID = 1411
        journal[91003] = { active = true, rows = {
            nativeRow("monster", "Protecteur", 5, 8, false),
            nativeRow("item", "Insigne", 1, 1, true),
            nativeRow("monster", "Sentinelle maudit", 2, 8, false),
        } }
        journal[91004] = { active = true, complete = true, rows = { counter("Relique", 1, 1, true) } }
    end)
    active(creature.id)
    journal[91003].rows[3] = nativeRow("monster", "Sentinelle maudit", 8, 8, true)
    event("QUEST_LOG_UPDATE")
    active(creature.id) -- Two unmatched monster rows give no reliable correspondence.
    journal[91003].rows[1] = nativeRow("monster", "Gardien", 5, 8, false)
    journal[91003].rows[3] = nativeRow("monster", "Sentinelle maudit", 2, 8, false)
    event("QUEST_LOG_UPDATE")
    active(creature.id)
    assert(panel.text:GetText():find("Sentinelle maudit — 2/8", 1, true))
    journal[91003].rows[3] = nativeRow("monster", "Sentinelle maudit", 8, 8, false)
    event("QUEST_LOG_UPDATE")
    active(creature.id) -- The native completion flag still controls progression.
    journal[91003].rows[3] = nativeRow("monster", "Sentinelle maudit", 8, 8, true)
    event("QUEST_LOG_UPDATE")
    active(later.id)
    for _, step in ipairs({ creature, shared, item }) do equal(state().finished[step.id], "termine") end
    equal(state().finished[later.id], nil)

    C_QuestLog.GetNumQuestObjectives = getObjectiveCount
    print("Terrain : compteurs groupés, libellé divergent, étape sans coordonnées et changement de carte.")
end
