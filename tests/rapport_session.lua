-- Sortie du client, compte à rebours et rechargement du même personnage.
local failed,partial,coins,amount,stone=false,false,125,8,1
local spellCalls,bagCalls=0,0
local function event(name,arg)
    t=t+2
    send(name,arg)
    return WoWRoadCharacterReport.sections
end
local function snapshot(s,at)
    assert(s.status=="ok" and s.source=="session-snapshot" and not s.retained)
    assert(s.dataCapturedAt==at and s.checkedAt==time() and s.readStatus~="ok")
end
UnitXPMax=function()return failed and 0 or 400 end
GetMoney=function()return failed and 0 or coins end
GetBindLocation=function()if not failed then return "Village" end end
C_Item.GetItemCount=function()return failed and 0 or stone end
C_Container.GetContainerNumSlots=function(bag)
    bagCalls=bagCalls+1
    return not failed and bag==0 and 2 or 0
end
C_Container.GetContainerItemInfo=function(_,slot)
    if slot==1 then return {itemID=2770,stackCount=amount} end
    if stone==1 then return {itemID=6948,stackCount=1} end
end
GetInventoryItemID=function(_,slot)
    if partial and slot==2 then error("indisponible") end
    if not failed and slot<=2 then return 100+slot end
end
Enum={SpellBookSpellBank={Player=0},SpellBookItemType={Spell=1}}
C_SpellBook={
    GetNumSpellBookSkillLines=function()spellCalls=spellCalls+1;return failed and 0 or 1 end,
    GetSpellBookSkillLineInfo=function()return {itemIndexOffset=0,numSpellBookItems=2} end,
    GetSpellBookItemInfo=function(i)
        if not partial or i==1 then return {spellID=70+i} end
    end,
}
GetProfessions=function()if not failed then return 1 end end
GetProfessionInfo=function()return "Minage",nil,60,150,nil,nil,186 end
local keys={"money","professions","spells","equipment","bags"}
local first=event("PLAYER_LOGIN")
local before=spellCalls
for i=1,20 do tick() end
assert(spellCalls==before) -- aucune lecture périodique
local at=first.bags.dataCapturedAt
failed=true
for _,eventName in ipairs({"PLAYER_LEAVING_WORLD","PLAYER_LOGOUT"}) do
    local out=event(eventName)
    for _,key in ipairs(keys) do snapshot(out[key],at) end
    assert(out.bags.data[1].count==8 and out.professions.data[1].maxRank==150)
    assert(out.money.data.copper==125 and #out.spells.data==2 and #out.equipment.data==2)
    assert(out.hearthstone.data.ordinaryCount==1 and out.hearthstone.data.destination=="Village")
    snapshot(out.hearthstone,at)
    assert(out.identity.source=="session-snapshot" and out.identity.dataCapturedAt==at)
end
-- L'ancien rapport subsiste après /reload, sans devenir une preuve.
event("PLAYER_LOGIN")
local old=event("PLAYER_LOGOUT")
for _,key in ipairs(keys) do
    assert(old[key].status=="unavailable" and not old[key].data)
    assert(old[key].lastComplete.dataCapturedAt==at)
end
-- Fermeture annulée, consommation réelle, puis seconde tentative.
failed=false
event("PLAYER_LOGIN")
before=spellCalls
event("PLAYER_CAMPING")
event("PLAYER_QUITING")
assert(spellCalls==before+1)
event("LOGOUT_CANCEL")
coins,amount=70,4
event("BAG_UPDATE_DELAYED")
event("PLAYER_MONEY")
local latest=event("PLAYER_QUITING")
at=latest.bags.dataCapturedAt
assert(latest.bags.data[1].count==4 and latest.money.data.copper==70)
failed=true
local out=event("PLAYER_LOGOUT")
snapshot(out.bags,at)
assert(out.bags.data[1].count==4 and out.money.data.copper==70)
-- Un premier échec ne fige pas le rapport.
failed=false
event("PLAYER_LOGIN")
failed=true
event("PLAYER_LEAVING_WORLD")
failed,amount,coins=false,9,80
out=event("PLAYER_LOGOUT")
for _,key in ipairs(keys) do
    assert(out[key].source=="direct" and not out[key].readStatus and out[key].dataCapturedAt==time())
end
assert(out.bags.data[1].count==9 and out.money.data.copper==80)
-- Les lectures partielles compatibles ne fabriquent pas d'absences.
at=event("PLAYER_LOGIN").spells.dataCapturedAt
partial=true
out=event("PLAYER_LOGOUT")
for _,key in ipairs({"equipment","spells"}) do
    snapshot(out[key],at)
    assert(out[key].readStatus=="partial" and #out[key].data==2)
end
-- L'événement non résolu bloque seulement la rubrique concernée.
for eventName,key in pairs({SPELLS_CHANGED="spells",PLAYER_EQUIPMENT_CHANGED="equipment",
        PLAYER_MONEY="money",BAG_UPDATE_DELAYED="bags",SKILL_LINES_CHANGED="professions"}) do
    failed,partial=false,false
    at=event("PLAYER_LOGIN").bags.dataCapturedAt
    failed=true
    event(eventName)
    out=event("PLAYER_LOGOUT")
    assert(out[key].status=="unavailable" and out[key].fallbackBlocked=="unresolved-change",key)
    for _,other in ipairs(keys) do if other~=key then snapshot(out[other],at) end end
end
-- Acquisition ou perte de la pierre entre deux captures regroupées.
for _,n in ipairs({0,1}) do
    failed,stone=false,1-n
    event("PLAYER_LOGIN")
    stone=n
    event("BAG_UPDATE_DELAYED")
    at=time()
    failed=true
    out=event("PLAYER_LOGOUT")
    assert(out.hearthstone.data.ordinaryCount==n and out.hearthstone.data.destination=="Village")
    assert(out.hearthstone.data.countCapturedAt==at and out.hearthstone.data.countSource=="bags")
end
-- GUID disparu, aucune lecture de sac, aucun mélange avec une autre session.
failed=false
at=event("PLAYER_LOGIN").bags.dataCapturedAt
UnitGUID=function()end
before=bagCalls
event("SPELLS_CHANGED")
out=event("PLAYER_LOGOUT")
assert(bagCalls==before and not out.spells.data and out.identity.data.class=="SHAMAN")
snapshot(out.bags,at)
UnitGUID=function()return "Player-1-123" end
failed=true
out=event("PLAYER_LOGIN")
assert(not out.bags.data and not out.bags.lastComplete)

-- Les lectures de contexte se dégradent indépendamment des cinq rubriques.
failed=false
UnitExists=function()return true end
UnitCreatureFamily=function()return "Loup" end
Enum.SpellBookSpellBank.Pet=1
C_SpellBook.HasPetSpells=function()return 1 end
C_SpecializationInfo={GetSpecialization=function()return 1 end,
    GetSpecializationInfo=function()return 1,"Test" end}
C_ClassTalents={GetActiveConfigID=function()return 7 end}
C_Traits={GetConfigInfo=function()return {treeIDs={12}} end,GetTreeNodes=function()return {13} end,
    GetNodeInfo=function()return {activeRank=2,activeEntry={entryID=14}} end}
at=event("PLAYER_LOGIN").talents.dataCapturedAt
UnitExists=function()return false end
C_Traits.GetConfigInfo=nil
failed=true
out=event("PLAYER_LOGOUT")
snapshot(out.talents,at)
snapshot(out.pet,at)
assert(out.talents.data.learned[1].rank==2 and out.pet.data.active)
-- Un changement de foyer non relu interdit de reprendre l'ancienne destination.
failed=false
event("PLAYER_LOGIN")
event("HEARTHSTONE_BOUND")
failed=true
out=event("PLAYER_LOGOUT")
assert(out.hearthstone.status=="partial" and not out.hearthstone.data.destination)
assert(out.hearthstone.lastCompleteStatus=="stale")
assert(calls==0)
