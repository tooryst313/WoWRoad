-- Recette autonome : lua tests/report-quests.lua depuis la racine de WoWRoad.
local addon = {}
for _, file in ipairs({ "Game", "ReportData", "ReportQuests" }) do
    assert(loadfile("WoWRoad/" .. file .. ".lua"))("WoWRoad", addon)
end
local readQuests, recordSignal = addon.ReportData.quests, addon.ReportData.recordQuestSignal
local function recordTurnIn(previous, id, at)
    return recordSignal(previous, { event = "QUEST_TURNED_IN", id = id, at = at })
end
local function equal(actual, expected, label)
    assert(actual == expected, label .. " : attendu " .. tostring(expected) .. ", obtenu " .. tostring(actual))
end

local secret = {}
issecretvalue = function(value) return value == secret end
local header = { isHeader = true, isCollapsed = false }
local quest = { isHeader = false, questID = 21, title = "Éclaireurs" }
local objective = { text = "Éclaireurs", type = "monster", finished = false, numFulfilled = 0, numRequired = 3 }
local entries, total, objectives, expected = { header, quest }, 1, { objective }, 1
local completed, scans, capacity = {}, 0, 40
local isOnQuest, flagged, ready = true, false, false
C_QuestLog = {
    GetNumQuestLogEntries = function() return #entries, total end,
    GetMaxNumQuestsCanAccept = function() return capacity end,
    GetInfo = function(index) return entries[index] end,
    IsOnQuest = function() return isOnQuest end,
    IsQuestFlaggedCompleted = function() return flagged end,
    IsComplete = function() return false end,
    ReadyForTurnIn = function() return ready end,
    GetNumQuestObjectives = function() return expected end,
    GetQuestObjectives = function() return objectives end,
    GetAllCompletedQuestIDs = function() scans = scans + 1 return completed end,
}

local data, status = readQuests(nil, nil, true, 100)
equal(status, "ok", "vrai historique vide")
equal(#data.completed, 0, "zéro quête rendue observée")
equal(data.active[1].objectives[1].fulfilled, 0, "compteur à zéro")
equal(data.active[1].complete, false, "quête ouverte")
equal(data.active[1].readyForTurnIn, false, "rendu non disponible")
equal(data.activeCapturedAt, 100, "date du journal")
equal(data.activeCapacity, 40, "capacité native")

objectives, ready, capacity = { { text = "Éclaireurs", finished = true, numFulfilled = 3, numRequired = 3 } }, true, secret
data, status = readQuests(nil, data, false, 101)
equal(data.activeCapacity, nil, "capacité indisponible")
equal(status, "ok", "journal précédant le rendu")
equal(data.active[1].complete, true, "état synthétique conservé")
equal(data.active[1].readyForTurnIn, true, "prête à rendre")
equal(data.active[1].objectives[1].finished, true, "objectif terminé")
equal(scans, 1, "pas de relecture globale lors du crédit")
equal(data.completedCapturedAt, 100, "date de la dernière liste complète")

local removed = recordSignal(data, { event = "QUEST_REMOVED", id = 21, at = 102, wasReplay = false })
local immediate = recordTurnIn(removed, 21, 102)
equal(immediate.observedTurnIns[21].at, 102, "rendu reçu avant la prochaine lecture")
equal(immediate.activeStatus, "partial", "journal antérieur au rendu")
equal(immediate.activeCapturedAt, 101, "le signal ne rajeunit pas le journal")
equal(immediate.lastCompleteActive.capturedAt, 101, "journal complet préservé au signal")
equal(data.observedTurnIns[21], nil, "instantané précédent préservé")

entries, total, completed, isOnQuest = {}, 0, { 4, 21, 4 }, false
data, status = readQuests(nil, immediate, true, 103)
equal(status, "ok", "journal et historique après rendu")
equal(#data.active, 0, "journal vide confirmé")
equal(data.lastCompleteActive, nil, "le nouveau journal complet remplace l'ancien")
equal(#data.completed, 2, "historique dédoublonné")
equal(data.latestChanges[21].kind, "turnedIn", "retrait suivi d'un rendu")

completed = {}
data, status = readQuests(nil, data, true, 104)
equal(status, "partial", "liste vide contredisant un relevé antérieur")
equal(data.completedRetained, true, "historique antérieur conservé")
equal(data.completedCapturedAt, 103, "date de l'ancienne liste conservée")
equal(data.completedCause, "empty-contradicts-previous", "contradiction explicitée")
equal(data.completed[2], 21, "aucune perte d'un rendu Blizzard déjà observé")
completed = { 37, secret }
data = readQuests(nil, data, true, 104)
equal(data.completed[1], 37, "partie lisible de la nouvelle observation")
equal(data.lastCompleteCompleted.data[2], 21, "liste complète précédente distincte")
equal(data.lastCompleteCompleted.capturedAt, 103, "date de la liste complète précédente conservée")
completed = {}
local eventOnly = recordTurnIn(nil, 37, 104)
local noBulkEvidence = readQuests(nil, eventOnly, true, 105)
equal(noBulkEvidence.completedStatus, "partial", "bulk vide mais rendu reçu")
equal(#noBulkEvidence.completed, 0, "pas de fusion silencieuse avec les événements")
equal(noBulkEvidence.observedTurnIns[37].at, 104, "événement toujours disponible")

header.isCollapsed, entries, total = true, { header }, 1
data = readQuests(nil, data, false, 106)
equal(data.activeTotal, 1, "total indiqué par Blizzard")
equal(data.activeVisible, 0, "quête masquée par le journal")
equal(data.activeStatus, "partial", "journal replié et non vide")

header.isCollapsed, entries, total = false, { header, quest }, 1
objectives, expected, ready = {}, 1, false
data = readQuests(nil, data, false, 107)
equal(data.active[1].objectives, nil, "liste d'objectifs provisoirement indisponible")
equal(data.active[1].objectivesPartial, true, "objectif attendu absent de la lecture")

expected, objectives = 0, {}
data = readQuests(nil, data, false, 108)
equal(#data.active[1].objectives, 0, "absence d'objectifs corroborée")
equal(data.activeStatus, "ok", "journal complet sans objectif")

expected, objectives = 1, { { text = "Éclaireurs", numFulfilled = secret, numRequired = 3, finished = secret } }
data = readQuests(nil, data, false, 109)
equal(data.active[1].objectives[1].fulfilled, nil, "valeur protégée écartée")
equal(data.active[1].objectives[1].finished, nil, "état protégé écarté")
equal(data.active[1].objectives[1].required, 3, "valeur publique sur le même objectif conservée")
equal(data.active[1].objectivesPartial, true, "objectif partiellement lisible")
equal(data.lastCompleteActive.data[1].questId, 21, "journal complet précédent préservé")
equal(data.lastCompleteActive.capturedAt, 108, "date du journal complet précédent conservée")

entries, total, isOnQuest, flagged = {}, 0, secret, secret
data = recordSignal(data, { event = "QUEST_ACCEPTED", id = 21, at = 109 })
data = recordSignal(data, { event = "QUEST_REMOVED", id = 21, at = 110, wasReplay = false })
data = readQuests(nil, data, false, 110)
equal(data.latestChanges[21].kind, "removalPending", "retrait à confirmer")
isOnQuest = false
data = readQuests(nil, data, false, 111)
equal(data.latestChanges[21].kind, "removed", "sortie du journal sans cause connue")
flagged = false
data = readQuests(nil, data, false, 112)
equal(data.latestChanges[21].kind, "removedWithoutTurnIn", "absence de rendu corroborée après retrait")
equal(data.latestChanges[21].at, 110, "date du signal d'origine")
equal(data.latestChanges[21].checkedAt, 112, "date de la confirmation")

C_QuestLog = nil
local unavailable, state = readQuests(nil, nil, true, 113)
equal(unavailable, nil, "aucun relevé inventé sans API")
equal(state, "unavailable", "lecteur indisponible")
data = readQuests(nil, data, true, 114)
equal(data.activeRetained, true, "journal conservé après un refus")
equal(data.activeCapturedAt, 112, "date conservée après un refus")

print("Rapport quêtes : journal, objectifs, rendus, retraits et lectures dégradées vérifiés.")
