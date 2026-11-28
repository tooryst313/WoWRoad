do
    local addon = {}
    assert(loadfile("WoWRoad/ReportData.lua"))("WoWRoad", addon)
    assert(loadfile("WoWRoad/ReportContext.lua"))("WoWRoad", addon)
    local data = addon.ReportData
    local function equal(actual, expected)
        assert(actual == expected, "Attendu " .. tostring(expected) .. ", obtenu " .. tostring(actual))
    end
    local globals = { "issecretvalue", "C_TradeSkillUI", "C_TaxiMap", "GetTaxiMapID", "NumTaxiNodes",
        "TaxiNodeName", "TaxiNodeGetType", "C_SpellBook", "C_PetInfo", "Enum", "UnitExists", "UnitName",
        "UnitLevel", "UnitGUID", "UnitCreatureFamily" }
    local saved = {}
    for _, name in ipairs(globals) do saved[name] = _G[name] end
    local secret = {}
    issecretvalue = function(value) return value == secret end

    -- Métier personnel, composants, filtrage et données anciennes.
    local linked, ready, schematic, ids, profession = false, false, true, { 1003, 1001, 1001, 1002 }, 2477
    local hiddenRecipe = false
    C_TradeSkillUI = {
        IsTradeSkillLinked = function() return linked end,
        IsTradeSkillReady = function() return ready end,
        GetBaseProfessionInfo = function() return { professionID = 164 } end,
        GetChildProfessionInfo = function() return {
            professionID = profession, parentProfessionID = 164, skillLevel = 23, maxSkillLevel = 75,
        } end,
        GetTradeSkillDisplayName = function(id) equal(id, profession); return "Forge" end,
        GetFilteredRecipeIDs = function() return ids end,
        IsRecipeInSkillLine = function(id, skillLine) equal(skillLine, profession); return id ~= 1003 end,
        GetRecipeInfo = function(id)
            return { learned = id ~= 1002 and not hiddenRecipe, name = "Bottes", relativeDifficulty = 0,
                maxTrivialLevel = 40, canSkillUp = false }
        end,
        GetRecipeSchematic = function(id, recraft)
            assert(id == 1001 or id == 2001)
            equal(recraft, false)
            if not schematic then return secret end
            if id == 2001 then return { reagentSlotSchematics = {} } end
            return { reagentSlotSchematics = { {
                slotIndex = 1, quantityRequired = 3, required = true, reagents = { { itemID = 2770 }, { itemID = 2771 } },
                variableQuantities = { { reagent = { itemID = 2771 }, quantity = 2 } },
            } } }
        end,
    }
    local read, status, reason = data.recipes()
    equal(read, nil)
    equal(reason, "tradeSkillLoading")
    ready, linked = true, true
    read, status, reason = data.recipes()
    equal(read, nil)
    equal(reason, "otherTradeSkillSource")
    linked = false
    read, status = data.recipes()
    equal(status, "partial")
    equal(read.profession, "Forge")
    equal(read.parentProfessionId, 164)
    equal(read.rank, 23)
    equal(#read.learned, 1)
    local row = read.learned[1]
    equal(row.recipeId, 1001)
    equal(row.relativeDifficulty, 0)
    equal(row.canSkillUp, false)
    equal(row.reagents[1].quantity, 3)
    equal(row.reagents[1].options[2].itemId, 2771)
    equal(row.reagents[1].options[2].quantity, 2)

    local oldRecipes = { byProfession = { Forge = { capturedAt = 8, learned = { { recipeId = 999 } } } } }
    local normalized = data.normalizeRecipes(oldRecipes)
    equal(next(normalized.byProfession), nil)
    equal(normalized.legacyByProfession.Forge, oldRecipes.byProfession.Forge)
    local first = data.updateRecipes(normalized, read, 10)
    equal(first.byProfession[2477].learned[1].capturedAt, 10)
    equal(first.byProfession[2477].learned[1].reagentsCapturedAt, 10)
    ids = {}
    local filtered = data.updateRecipes(first, assert(data.recipes()), 20)
    equal(filtered.byProfession[2477].capturedAt, 20)
    equal(filtered.byProfession[2477].learned[1].capturedAt, 10)
    equal(first.byProfession[2477].capturedAt, 10)
    ids, schematic = { 1001 }, false
    local refused = data.updateRecipes(filtered, assert(data.recipes()), 30)
    row = refused.byProfession[2477].learned[1]
    equal(row.capturedAt, 30)
    equal(row.reagentsStatus, "unavailable")
    equal(row.reagentsRetained, true)
    equal(row.reagentsCapturedAt, 10)
    equal(row.reagents[1].quantity, 3)
    ids, profession, schematic = { 2001 }, 2478, true
    local two = data.updateRecipes(refused, assert(data.recipes()), 40)
    equal(two.byProfession[2477].learned[1], row)
    equal(two.byProfession[2478].learned[1].reagentsStatus, "ok")
    equal(#two.byProfession[2478].learned[1].reagents, 0)
    equal(two.legacyByProfession.Forge.capturedAt, 8)
    ids, profession, hiddenRecipe = { 1001 }, 2477, true
    local unlearned = data.updateRecipes(two, assert(data.recipes()), 50)
    equal(#unlearned.byProfession[2477].learned, 0)
    equal(#two.byProfession[2477].learned, 1)
    C_TradeSkillUI.GetFilteredRecipeIDs = nil
    read, status, reason = data.recipes()
    equal(read, nil)
    equal(reason, "recipeListUnavailable")

    -- Vols disponibles depuis deux maîtres, y compris la migration des anciens résultats.
    Enum = { FlightPathState = { Current = 0, Reachable = 1, Unreachable = 2 },
        SpellBookSpellBank = { Player = 0, Pet = 1 }, SpellBookItemType = { Spell = 1, PetAction = 3 } }
    local function node(id, state, transition)
        return { nodeID = id, name = "Point " .. id, state = state, isMapLayerTransition = transition == true }
    end
    local flightNodes = { node(10, 0), node(11, 1), node(999, 2), node(42, 1, true), secret }
    GetTaxiMapID = function() return 1414 end
    NumTaxiNodes = nil
    C_TaxiMap = {
        GetAllTaxiNodes = function(mapId) equal(mapId, 1414); return flightNodes end,
        GetTaxiNodesForMap = function() error("Lecture cartographique interdite dans cette recette") end,
    }
    local oldFlights = { byMap = { [1414] = { capturedAt = 7, known = { { nodeId = 999 } } } } }
    local migrated = data.normalizeFlightPaths(oldFlights)
    equal(migrated.byMap, nil)
    equal(migrated.legacyByMap[1414], oldFlights.byMap[1414])
    read, status = data.flightPaths()
    equal(status, "partial")
    local flights = data.updateFlightPaths(migrated, read, 11)
    equal(flights.knownByNode[999], nil)
    equal(flights.knownByNode[42], nil)
    equal(flights.knownByNode[11].capturedAt, 11)
    equal(flights.byMaster[10].nodes[3].state, "unreachable")
    flightNodes = { node(12, 0), node(11, 2) }
    local nextFlights = data.updateFlightPaths(flights, assert(data.flightPaths()), 22)
    equal(nextFlights.byMaster[10].capturedAt, 11)
    equal(nextFlights.byMaster[12].capturedAt, 22)
    equal(nextFlights.lastMasterNodeId, 12)
    equal(nextFlights.knownByNode[11].capturedAt, 11)
    flightNodes = {}
    read, status, reason = data.flightPaths()
    equal(read, nil)
    equal(reason, "flightNodesUnavailable")
    NumTaxiNodes = function() return 3 end
    TaxiNodeName = function(slot) return "Vol " .. slot end
    TaxiNodeGetType = function(slot) return ({ "CURRENT", "REACHABLE", "DISTANT" })[slot] end
    local legacy = data.updateFlightPaths(nextFlights, assert(data.flightPaths()), 33)
    equal(legacy.lastObservation.source, "taxi-frame")
    equal(legacy.lastObservation.nodes[2].state, "reachable")
    equal(legacy.lastObservation.nodes[2].nodeId, nil)
    equal(legacy.knownByNode[2], nil)

    -- Familier courant et distinction entre absence, grimoire vide et refus.
    local exists, petIndex, noSpells = false, 1, false
    UnitExists = function(unit) equal(unit, "pet"); return exists end
    UnitName = function(unit) equal(unit, "pet"); return "Compagnon " .. petIndex end
    UnitGUID = function(unit) equal(unit, "pet"); return "Pet-" .. petIndex end
    UnitCreatureFamily = function(unit) equal(unit, "pet"); return "Félin" end
    UnitLevel = function(unit) equal(unit, "pet"); return 32 end
    C_PetInfo = { GetSpellForPetAction = function(id) if id == 55 then return 300 end end }
    C_SpellBook = {
        HasPetSpells = function() if not noSpells then return 3 end end,
        GetSpellBookItemInfo = function(index, bank)
            equal(bank, Enum.SpellBookSpellBank.Pet)
            return ({ { itemType = 1, spellID = 100 + petIndex, name = "Morsure" },
                { itemType = 3, actionID = 55 }, { itemType = 3, actionID = 56 } })[index]
        end,
    }
    read, status = data.pet()
    equal(read.active, false)
    equal(status, "ok")
    exists = true
    local pet, petStatus = data.pet()
    equal(petStatus, "partial")
    equal(pet.spells[1].spellId, 101)
    equal(pet.spells[2].spellId, 300)
    equal(#pet.spells, 2)
    petIndex = 2
    read = data.pet()
    equal(read.guid, "Pet-2")
    equal(read.spells[1].spellId, 102)
    equal(pet.spells[1].spellId, 101)
    noSpells = true
    read, status = data.pet()
    equal(status, "ok")
    equal(#read.spells, 0)
    C_SpellBook.HasPetSpells = function() error("Lecture refusée") end
    read, status = data.pet()
    equal(status, "partial")
    equal(read.spellsStatus, "unavailable")
    equal(read.spells, nil)
    exists = secret
    read, status, reason = data.pet()
    equal(read, nil)
    equal(reason, "petUnavailable")

    for _, name in ipairs(globals) do _G[name] = saved[name] end
    print("Rapport contextuel : vols, recettes et familier vérifiés.")
end
