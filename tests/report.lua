do
    local time, copper, questScans, bagScans = 100, 0, 0, 0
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
    UnitXP = function() return 19 end
    UnitXPMax = function() return 100 end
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
    C_TradeSkillUI = { GetTradeSkillDisplayName = function() return "Forge" end,
        GetAllRecipeIDs = function() return { 1001, 1002 } end,
        GetRecipeInfo = function(id) return { name = "Recette fictive", learned = id == 1001 } end }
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
    C_TaxiMap = { GetTaxiNodesForMap = function()
        return { { nodeID = 5, isUndiscovered = false }, { nodeID = 6, isUndiscovered = true } }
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
    equal(WoWRoadReport.client.addonVersion, "0.1.6-rapport-test.1")
    equal(section("wowroad").data.loaded, false)
    equal(section("identity").data.realm, "Serveur fictif")
    equal(section("identity").data.xp, 19)
    equal(section("position").data.x, 71)
    equal(section("quests").status, "partial")
    equal(section("quests").data.completed[1], 17)
    equal(section("quests").data.active[1].objectives[1].fulfilled, 1)
    equal(section("professions").data[2].skillId, 185)
    equal(section("recipes").status, "partial")
    equal(section("recipes").data.byProfession.Forge.learned[1].recipeId, 1001)
    equal(section("talents").data.learned[1].rank, 2)
    equal(#section("spells").data, 1)
    equal(section("equipment").data[1].link, nil)
    equal(section("bags").status, "partial")
    equal(section("bags").data[1].count, 5)
    equal(section("money").data.copper, 0)
    equal(#section("flightPaths").data.byMap[1420].known, 1)
    equal(section("hearthstone").data.destination, "Auberge fictive")
    verifySafe(WoWRoadReport, {})

    local beforeBags, beforeQuests = bagScans, questScans
    time, copper = 110, 123
    eventFrame.OnEvent(eventFrame, "PLAYER_MONEY")
    eventFrame.OnEvent(eventFrame, "PLAYER_MONEY")
    equal(#timers, 1, "regroupement des mises à jour")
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

    -- Finalisation synchrone, avant le timer déjà prévu par PLAYER_MONEY.
    time, moneyFailure, copper, hiddenPosition = 130, false, 456, true
    eventFrame.OnEvent(eventFrame, "PLAYER_MONEY")
    eventFrame.OnEvent(eventFrame, "PLAYER_LOGOUT")
    equal(WoWRoadReport.reason, "session-end")
    equal(WoWRoadReport.capturedAt, 130)
    equal(section("position").status, "unavailable")
    equal(section("position").data.x, 71)
    equal(section("money").data.copper, 456)
    flush()
    equal(WoWRoadReport.reason, "session-end")
    hiddenPosition = false
    boot(nil, nil, {}, reportReady)
    equal(WoWRoadReport.reason, "session")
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
    GetTradeSkillLine = function() return "Cuisine" end
    GetNumTradeSkills = function() return 2 end
    GetTradeSkillInfo = function(i) return "Recette", i == 1 and "easy" or "header" end
    GetTradeSkillRecipeLink = function(i) return "|Henchant:" .. 2000 + i .. "|h" end
    event("TRADE_SKILL_SHOW")
    equal(section("recipes").data.byProfession.Cuisine.learned[1].recipeId, 2001)
    equal(#section("recipes").data.byProfession.Cuisine.learned, 1)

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
    print("Rapport : événements, sessions, RAZ indépendante, API absentes, refus et absence de route vérifiés.")
end
