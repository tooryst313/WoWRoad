do
    local time, copper, questScans, bagScans, xp, xpMax = 100, 0, 0, 0, 19, 100
    local backpack, moneyFailure, hiddenPosition = true, false, false
    WoWRoadReport = nil
    GetBuildInfo = function() return "1.60.1", "71139", "fixture", 16001 end
    GetServerTime = function() return time end
    C_AddOns = { GetAddOnMetadata = function(name, key)
        assert(name == "WoWRoad" and key == "Version")
        local manifest = assert(io.open("WoWRoad/WoWRoad.toc"))
        local version = manifest:read("*a"):match("## Version: ([^\r\n]+)")
        manifest:close()
        return version
    end }
    UnitFullName = function() return "Nom fictif", nil end
    GetRealmName = function() return "Serveur fictif" end
    UnitFactionGroup = function() return "Horde" end
    UnitRace = function() return "Réprouvé", "Scourge" end
    UnitClass = function() return "Paladin", "PALADIN" end
    UnitXP = function() return xp end
    UnitXPMax = function() return xpMax end
    GetRealZoneText = function() if not hiddenPosition then return "Zone fictive" end end
    local mapReader = C_Map.GetBestMapForUnit
    C_Map.GetBestMapForUnit = function(unit) if not hiddenPosition then return mapReader(unit) end end
    GetBindLocation = function() return "Auberge fictive" end
    GetItemCount = function(id) assert(id == 6948); return 1 end
    GetMoney = function() if moneyFailure then error("API refusée") end return copper end
    C_QuestLog.GetNumQuestLogEntries = function() return 2, 1 end
    C_QuestLog.GetInfo = function(i)
        if i == 1 then return { isHeader = true } end
        return { title = "Quête active", questID = 69002, isHeader = false }
    end
    C_QuestLog.GetNumQuestObjectives = function(id) return #(q(id).rows or {}) end
    C_QuestLog.GetAllCompletedQuestIDs = function()
        questScans = questScans + 1
        return { 42, secretSentinel, 17 }
    end
    C_SkillInfo.GetNumSkillLines = function() return 3 end
    C_SkillInfo.GetSkillLineInfo = function(i)
        return ({
            { isHeader = true, name = "Métiers", isCollapsed = false },
            { skillID = 164, rank = 20, maxRank = 75, name = "Forge" },
            { skillID = 185, rank = 3, maxRank = 75, name = "Cuisine" },
        })[i]
    end
    C_SpecializationInfo = { GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return 10, "Spécialisation fictive" end }
    C_ClassTalents = { GetActiveConfigID = function() return 3 end }
    C_Traits = { GetConfigInfo = function() return { treeIDs = { 1 } } end,
        GetTreeNodes = function() return { 100 } end,
        GetNodeInfo = function() return { activeRank = 2, activeEntry = { entryID = 200 } } end }
    Enum = { SpellBookSpellBank = { Player = 0 } }
    C_SpellBook = { GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 2 } end,
        GetSpellBookItemInfo = function(i) return { spellID = 300 + i, name = "Technique fictive" } end,
        IsSpellKnown = function(i) return i == 301 end }
    GetInventoryItemID = function(_, slot) if slot == 1 then return 100 end end
    GetInventoryItemLink = function() return function() end end
    C_Container = { GetContainerNumSlots = function(id)
        bagScans = bagScans + 1
        if id == 0 then return 2 end
        return 0
    end, GetContainerItemInfo = function(_, slot)
        if slot == 2 then return secretSentinel end
        if backpack then return { itemID = 300, stackCount = 5, hyperlink = {} } end
    end }
    local function reportReady()
        journal[69002] = { active = true, rows = { counter("éclaireur", 1, 3) } }
        position = vector(.71, .26)
    end
    local function section(key) return WoWRoadReport.sections[key] end
    local function verifySafe(value, seen)
        assert(not issecretvalue(value), "valeur secrète conservée")
        local kind = type(value)
        if kind == "table" then
            assert(not seen[value], "table cyclique")
            seen[value] = true
            for key, item in pairs(value) do verifySafe(key, seen); verifySafe(item, seen) end
            seen[value] = nil
        elseif kind == "number" then
            assert(value == value and math.abs(value) < math.huge)
        else
            assert(kind == "boolean" or kind == "string", "valeur non sérialisable")
        end
    end

    boot(nil, nil, {}, reportReady)
    equal(WoWRoadReport.schema, "wowroad.character-report/1")
    equal(WoWRoadReport.capturedAt, 100)
    equal(WoWRoadReport.client.build, "71139")
    equal(WoWRoadReport.client.interface, 16001)
    equal(WoWRoadReport.client.addonVersion, C_AddOns.GetAddOnMetadata("WoWRoad", "Version"))
    equal(section("wowroad").data.loaded, false)
    equal(section("identity").data.realm, "Serveur fictif")
    equal(section("identity").data.xp, 19)
    equal(section("position").data.x, 71)
    equal(section("quests").status, "partial")
    equal(section("quests").data.completed[1], 17)
    equal(section("quests").data.active[1].objectives[1].fulfilled, 1)
    equal(section("professions").data[2].skillId, 185)
    equal(section("recipes").status, "unavailable")
    equal(section("recipes").reason, "not-observed")
    equal(section("recipes").checkedAt, nil)
    equal(section("talents").data.learned[1].rank, 2)
    equal(#section("spells").data, 1)
    equal(section("equipment").data[1].link, nil)
    equal(section("bags").status, "partial")
    equal(section("bags").data[1].count, 5)
    equal(section("money").data.copper, 0)
    equal(section("flightPaths").status, "unavailable")
    equal(section("flightPaths").reason, "not-observed")
    equal(section("hearthstone").data.destination, "Auberge fictive")
    verifySafe(WoWRoadReport, {})

    local beforeBags, beforeQuests = bagScans, questScans
    time, copper = 110, 123
    eventFrame.OnEvent(eventFrame, "PLAYER_MONEY")
    equal(#timers, 0, "monnaie relevée dès l’événement")
    eventFrame.OnEvent(eventFrame, "QUEST_LOG_UPDATE")
    eventFrame.OnEvent(eventFrame, "QUEST_LOG_UPDATE")
    equal(#timers, 2, "une seule lecture différée du rapport en plus du rafraîchissement de la route")
    flush()
    equal(section("money").data.copper, 123)
    equal(bagScans, beforeBags)
    event("QUEST_LOG_UPDATE")
    equal(questScans, beforeQuests, "pas de relecture des quêtes rendues lors d’un crédit ordinaire")
    equal(section("quests").data.completedCapturedAt, 100)
    time, moneyFailure, backpack = 120, true, false
    C_Container.GetContainerItemInfo = function() return nil end
    event("BAG_UPDATE_DELAYED")
    equal(section("bags").status, "ok")
    equal(#section("bags").data, 0)
    event("PLAYER_MONEY")
    equal(section("money").status, "unavailable")
    equal(section("money").dataCapturedAt, 110)
    equal(section("money").data.copper, 123)
    equal(section("money").retained, true)
    event("QUEST_TURNED_IN", 42)
    assert(questScans > beforeQuests)

    time, moneyFailure, copper = 125, false, 0
    xp, xpMax = 0, 200
    event("PLAYER_MONEY")
    event("PLAYER_XP_UPDATE", "player")
    equal(section("money").data.copper, 0, "zéro cuivre observé en jeu")
    equal(section("identity").data.xp, 0, "zéro XP avec plafond lisible")
    equal(section("identity").data.xpMax, 200)
    time, copper, xp = 130, 456, 25
    event("PLAYER_MONEY")
    event("PLAYER_XP_UPDATE", "player")
    event("PLAYER_STOPPED_MOVING")
    local latestQuest = section("quests")
    local latestPosition = section("position")
    local latestMoney = section("money")
    local latestXP = section("identity")
    eventFrame.OnEvent(eventFrame, "QUEST_TURNED_IN", 70012)
    eventFrame.OnEvent(eventFrame, "QUEST_REMOVED", 70013, false)
    local bulkReader = C_QuestLog.GetAllCompletedQuestIDs
    local moneyReader = GetMoney
    local guidReader = UnitGUID
    local unsafeReads = 0
    C_QuestLog.GetAllCompletedQuestIDs = function() unsafeReads = unsafeReads + 1; return {} end
    GetMoney = function() unsafeReads = unsafeReads + 1; return 0 end
    UnitGUID = function() unsafeReads = unsafeReads + 1; return nil end
    xp, xpMax, hiddenPosition = 0, 0, true
    time = 135
    eventFrame.OnEvent(eventFrame, "PLAYER_LEAVING_WORLD")
    eventFrame.OnEvent(eventFrame, "PLAYER_LOGOUT")
    eventFrame.OnEvent(eventFrame, "PLAYER_MONEY")
    flush()
    equal(unsafeReads, 0, "aucune lecture du personnage après la sortie")
    equal(WoWRoadReport.reason, "session-end")
    equal(WoWRoadReport.capturedAt, 130)
    equal(WoWRoadReport.finalizedAt, 135)
    equal(section("position"), latestPosition)
    equal(section("position").data.x, 71)
    equal(section("identity"), latestXP)
    equal(section("identity").data.xp, 25)
    equal(section("money"), latestMoney)
    equal(section("money").data.copper, 456)
    equal(section("quests").data.completedCapturedAt, latestQuest.data.completedCapturedAt)
    equal(section("quests").data.observedTurnIns[70012].at, 130, "rendu saisi avant fermeture")
    equal(section("quests").data.latestChanges[70013].kind, "removalPending", "retrait conservé sans inventer sa cause")

    C_QuestLog.GetAllCompletedQuestIDs, GetMoney, UnitGUID = bulkReader, moneyReader, guidReader
    hiddenPosition, xp, xpMax = false, 25, 200
    time = 140
    eventFrame.OnEvent(eventFrame, "QUEST_LOG_UPDATE")
    eventFrame.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD")
    flush()
    equal(WoWRoadReport.reason, "session")
    equal(WoWRoadReport.finalizedAt, nil)
    equal(section("identity").data.xp, 25)
    eventFrame.OnEvent(eventFrame, "QUEST_LOG_UPDATE")
    eventFrame.OnEvent(eventFrame, "PLAYER_LEAVING_WORLD")
    eventFrame.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD")
    local countBeforeNewWorld = questScans
    flush()
    equal(questScans, countBeforeNewWorld + 1, "un seul relevé bulk dans la nouvelle entrée")
    time, xp, xpMax, playerLevel, mapID, position = 145, 0, 0, 2, 1411, nil
    event("PLAYER_XP_UPDATE", "player")
    event("ZONE_CHANGED_NEW_AREA")
    equal(section("identity").status, "partial")
    equal(section("identity").data.xp, nil)
    equal(section("identity").data.lastKnownXP.level, 1)
    equal(section("identity").data.lastKnownXP.xp, 25)
    equal(section("position").data.uiMapId, 1411)
    equal(section("position").data.x, nil)
    equal(section("position").data.lastKnownCoordinates.uiMapId, 1420)
    equal(section("position").data.lastKnownCoordinates.x, 71)
    local maxLevel = GetMaxLevelForPlayerExpansion
    GetMaxLevelForPlayerExpansion = function() return 60 end
    playerLevel = 60
    event("PLAYER_LEVEL_UP", 60)
    equal(section("identity").data.xp, 0, "plafond d’XP nul confirmé au niveau maximum")
    equal(section("identity").data.xpMax, 0)
    GetMaxLevelForPlayerExpansion = maxLevel
    event("PLAYER_LOGOUT")
    local original = WoWRoadReport

    C_SpellBook, C_TradeSkillUI, GetMoney = nil, nil, nil
    boot(nil, nil, {}, nil, { guid = "Player-1234-00000005" })
    equal(WoWRoadReport.characterGuid, "Player-1234-00000005")
    equal(section("money").status, "unavailable")
    equal(section("money").data, nil)
    equal(section("recipes").data, nil)
    equal(section("spells").status, "unavailable")
    equal(original.sections.money.data.copper, 456)
    local route = { schema = "wowpex.route/1", routeId = "rapport-progression", revision = 2, steps = {
        { id = "manuel", action = "aller", instruction = "Valider le premier arrêt." },
        { id = "facultatif", action = "aller", optional = true, instruction = "Pause facultative." },
        { id = "suite", action = "aller", instruction = "Aller au village." },
    } }
    boot(route, nil, nil, reportReady)
    panel.done.OnClick(panel.done)
    panel.skip.OnClick(panel.skip)
    flush()
    local progress = section("wowroad").data
    equal(progress.routeId, route.routeId)
    equal(progress.revision, 2)
    equal(progress.finished.manuel, "termine")
    equal(progress.finished.facultatif, "ignore")
    equal(progress.activeStepId, "suite")
    equal(progress.displayedStepId, "suite")
    equal(progress.dynamic, nil)
    local equipment = section("equipment")
    panel.recommencer.OnClick(panel.recommencer)
    flush()
    equal(section("equipment"), equipment, "le rapport reste indépendant de Recommencer")
    equal(section("wowroad").data.activeStepId, "manuel")
    equal(next(section("wowroad").data.finished), nil)
    equal(progress.finished.manuel, "termine", "la capture précédente est indépendante de la progression")
    verifySafe(WoWRoadReport, {})
    print("Rapport : zéro valide, sortie dégradée, dates, timers annulés, reprise par GUID, RAZ et absence de route.")
end

do
    local fullReads, recipeReads, taxiReads = 0, 0, 0
    C_QuestLog.GetAllCompletedQuestIDs = function()
        fullReads = fullReads + 1
        return fullReads == 1 and {} or { 27 }
    end
    C_TradeSkillUI = {
        GetBaseProfessionInfo = function() return { professionID = 171, professionName = "Alchimie" } end,
        GetFilteredRecipeIDs = function() recipeReads = recipeReads + 1; return { 230 } end,
        GetRecipeInfo = function() return { learned = true, name = "Potion" } end,
    }
    Enum.FlightPathState = { Current = 0, Reachable = 1, Unreachable = 2 }
    GetTaxiMapID = function() return 1414 end
    C_TaxiMap = { GetAllTaxiNodes = function()
        taxiReads = taxiReads + 1
        return {
            { nodeID = 23, name = "Orgrimmar", state = 0, isMapLayerTransition = false },
            { nodeID = 25, name = "La Croisée", state = 1, isMapLayerTransition = false },
        }
    end }
    WoWRoadReport = { schema = "wowroad.character-report/1", characterGuid = originalGUID, sections = {
        flightPaths = { status = "partial", dataCapturedAt = 90,
            data = { byMap = { [1414] = { capturedAt = 90, known = { { nodeId = 26 } } } } } },
        recipes = { status = "partial", dataCapturedAt = 90,
            data = { byProfession = { Forge = { capturedAt = 90, learned = {} } } } },
    } }
    boot(nil, nil, {})
    local sections = WoWRoadReport.sections
    equal(fullReads, 2, "une seule relance d’un bulk initial vide")
    equal(sections.quests.data.completed[1], 27)
    equal(recipeReads, 0)
    equal(taxiReads, 0)
    equal(sections.recipes.data.legacyByProfession.Forge.capturedAt, 90)
    equal(sections.flightPaths.data.legacyByMap[1414].known[1].nodeId, 26)
    equal(sections.flightPaths.data.knownByNode, nil)

    event("TRADE_SKILL_LIST_UPDATE")
    event("TAXI_NODE_STATUS_CHANGED")
    event("ZONE_CHANGED_NEW_AREA")
    equal(recipeReads, 0)
    equal(taxiReads, 0)

    eventFrame.OnEvent(eventFrame, "TRADE_SKILL_SHOW")
    eventFrame.OnEvent(eventFrame, "TRADE_SKILL_LIST_UPDATE")
    eventFrame.OnEvent(eventFrame, "TRADE_SKILL_CLOSE")
    eventFrame.OnEvent(eventFrame, "TAXIMAP_OPENED", 1)
    eventFrame.OnEvent(eventFrame, "TAXIMAP_CLOSED")
    flush()
    equal(recipeReads, 1, "collecte avant la fermeture de la fenêtre du métier")
    equal(taxiReads, 1, "collecte avant la fermeture du maître de vol")
    equal(sections.recipes.data.byProfession[171].learned[1].recipeId, 230)
    equal(sections.flightPaths.data.knownByNode[25].name, "La Croisée")
    equal(sections.flightPaths.data.knownByNode[26], nil)
    print("Rapport : relance initiale bornée, contexte manuel des interfaces et migration vérifiés.")
end
