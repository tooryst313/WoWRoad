-- Consultation de deux fenêtres indépendantes, sans second scan du grimoire.
local first,second,ids,prof,child=164,186,nil,164,nil
local known,reads,rank,cap={},0,0,0
GetProfessions=function()return first and 1,second and 2 end
GetProfessionInfo=function(i)
    if i==1 then return "Forge",nil,42,75,nil,nil,first end
    return "Minage",nil,60,150,nil,nil,second
end
local trade=C_TradeSkillUI
trade.GetBaseProfessionInfo=function()
    return {professionID=prof,skillLevel=rank,maxSkillLevel=cap,professionName=""}
end
trade.GetChildProfessionInfo=function()
    if child then return {professionID=child,parentProfessionID=prof,skillLevel=0,maxSkillLevel=0} end
end
trade.GetFilteredRecipeIDs=function()reads=reads+1;return ids end
trade.GetRecipeInfo=function(id)return {learned=known[id]} end
local function event(name)
    t=t+2
    send(name)
    return WoWRoadCharacterReport.sections.recipes
end
assert(event("PLAYER_LOGIN").status=="unavailable")
ids,known[2660],known[2661]={2661,2660},true,true
local s=event("TRADE_SKILL_SHOW")
local forge=s.data.byProfession[164]
assert(s.status=="partial" and not s.retained and s.source=="trade-skill")
assert(forge.rank==42 and forge.maxRank==75 and forge.rankSource=="professions")
assert(forge.profession=="Forge" and forge.rankCapturedAt==time())
assert(#forge.learned==2 and forge.learned[1].recipeId==2660)
local old=forge.capturedAt
-- Une fenêtre filtrée ne retire que les recettes explicitement infirmées.
ids,known[2661],known[2662]={2661,2662,2663},false,true
forge=event("TRADE_SKILL_LIST_UPDATE").data.byProfession[164]
assert(#forge.learned==2 and forge.learned[1].capturedAt==old)
assert(forge.learned[2].recipeId==2662 and forge.learned[2].capturedAt==time())
ids,prof,child,known[2657]={2657},186,2946,true
local mining=event("TRADE_SKILL_SHOW").data.byProfession[2946]
assert(mining.rank==60 and mining.maxRank==150 and mining.baseProfessionId==186)
ids=nil
local n=reads
tick();tick()
assert(reads==n)
event("PLAYER_LEAVING_WORLD")
s=event("PLAYER_LOGOUT")
assert(s.source=="session-snapshot" and not s.retained and s.readStatus=="unavailable")
assert(s.dataCapturedAt==mining.capturedAt and s.checkedAt==time())
assert(s.data.byProfession[164].capturedAt==forge.capturedAt and #s.data.learned==1)
assert(s.data.byProfession[2946].learned[1].recipeId==2657)

-- Deux sorties sans réouverture. Le contrôle ne redâte ni le livre ni ses lignes.
s=event("PLAYER_LOGIN")
assert(s.source=="known-recipes" and not s.retained and s.readStatus=="unavailable")
assert(s.data.byProfession[2946].capturedAt==mining.capturedAt)
assert(s.data.byProfession[164].previousSession and s.data.byProfession[164].learned[1].previousSession)
assert(s.data.byProfession[164].learned[1].capturedAt==old)
assert(s.data.byProfession[164].rankCapturedAt==forge.rankCapturedAt)
event("PLAYER_ENTERING_WORLD")
event("PLAYER_CAMPING")
event("LOGOUT_CANCEL")
n=reads
tick();tick()
assert(reads==n)
s=event("PLAYER_LOGOUT")
assert(s.source=="known-recipes" and s.dataCapturedAt==mining.capturedAt and s.checkedAt==time())
assert(#s.data.byProfession[164].learned==2 and #s.data.byProfession[2946].learned==1)
event("PLAYER_LOGIN")
-- Une fenêtre filtrée ajoute une recette. Les lignes absentes ou illisibles
-- conservent leur date, y compris dans le métier qui n'a pas été rouvert.
ids,prof,child,known[2660],known[2664]={2660,2664},164,nil,nil,true
s=event("TRADE_SKILL_SHOW")
local rows=s.data.byProfession[164].learned
assert(s.source=="trade-skill" and #rows==3 and rows[1].capturedAt==old)
assert(rows[2].recipeId==2662 and rows[2].previousSession)
assert(rows[3].recipeId==2664 and rows[3].capturedAt==time() and not rows[3].previousSession)
assert(s.data.byProfession[2946].previousSession and s.data.byProfession[2946].capturedAt==mining.capturedAt)
ids=nil
event("PLAYER_LOGOUT")
assert(#event("PLAYER_LOGIN").data.byProfession[164].learned==3)
ids,known[2664]={2664},false
rows=event("TRADE_SKILL_LIST_UPDATE").data.byProfession[164].learned
assert(#rows==2 and rows[1].recipeId==2660 and rows[2].recipeId==2662)
ids=nil
event("PLAYER_LOGOUT")
assert(#event("PLAYER_LOGIN").data.byProfession[164].learned==2)
-- Un métier oublié invalide le livre. Le réapprendre ne le réactive pas.
first,ids=nil,nil
event("SKILL_LINES_CHANGED")
first=164
event("SKILL_LINES_CHANGED")
s=event("PLAYER_LOGOUT")
assert(not s.retained and not s.data.byProfession[164] and #s.data.legacyByProfession[164].learned==2)
assert(s.data.legacyByProfession[164].invalidated=="profession-lost")
assert(s.data.byProfession[2946].learned[1].recipeId==2657)
assert(not event("PLAYER_LOGIN").data.byProfession[164])
ids,known[2660]={2660},true
s=event("TRADE_SKILL_SHOW")
assert(#s.data.byProfession[164].learned==1 and s.data.legacyByProfession[164].learned[1].recipeId==2662)
ids=nil
event("PLAYER_LOGOUT")
s=event("PLAYER_LOGIN")
assert(#s.data.byProfession[164].learned==1 and s.data.byProfession[164].learned[1].recipeId==2660)
-- Un démenti à la clé du parent vaut aussi pour le livre enfant.
ids,prof,known[2657]={2657},186,false
s=event("TRADE_SKILL_SHOW")
assert(not s.data.byProfession[2946] and #s.data.byProfession[186].learned==0)
assert(#s.data.byProfession[164].learned==1)
prof,ids=164,nil
event("PLAYER_LOGOUT")

-- Dernière lecture directe possible, sans données de compétence.
GetProfessions=nil
event("PLAYER_LOGIN")
ids={2660}
forge=event("TRADE_SKILL_SHOW").data.byProfession[164]
assert(not forge.rank and not forge.maxRank)
rank,cap,ids=0,75,{2660,2661,2662}
known[2660],known[2661]=false,true
s=event("PLAYER_LOGOUT")
forge=s.data.byProfession[164]
assert(s.source=="trade-skill" and s.dataCapturedAt==time() and not s.retained)
assert(forge.rank==0 and forge.maxRank==75 and forge.rankSource=="trade-skill")
assert(#forge.learned==2 and forge.learned[1].recipeId==2661)

-- GUID indisponible à la fermeture. Aucune nouvelle lecture de l'interface.
local guid=UnitGUID
local live=event("PLAYER_LOGIN")
n=reads
UnitGUID=function()end
s=event("PLAYER_LOGOUT")
assert(reads==n and s.source=="session-snapshot" and s.dataCapturedAt==live.dataCapturedAt)
-- Un changement de compétence non résolu interdit cette reprise.
UnitGUID=guid
event("PLAYER_LOGIN")
event("SKILL_LINES_CHANGED")
UnitGUID=function()end
s=event("PLAYER_LOGOUT")
assert(s.retained and not s.data.byProfession and #s.data.pendingByProfession[164].learned==2)
-- Seule une lecture fiable peut lever le doute. Un autre personnage
-- n'hérite jamais du cache, même avec les mêmes métiers.
UnitGUID=guid
ids=nil
assert(event("PLAYER_LOGIN").retained)
-- Nouvelle attente au milieu d'une consultation partielle du même métier.
-- La ligne 2662 ne doit être ni perdue ni redatée par la lecture de 2661.
local unchanged=s.data.pendingByProfession[164].learned[2].capturedAt
ids={2661}
event("TRADE_SKILL_SHOW")
ids=nil
event("SKILL_LINES_CHANGED")
s=event("PLAYER_LOGOUT")
assert(s.retained and #s.data.pendingByProfession[164].learned==2)
assert(s.data.pendingByProfession[164].learned[2].capturedAt==unchanged)
assert(event("PLAYER_LOGIN").retained)
GetProfessions=function()return first and 1,second and 2 end
s=event("PLAYER_ENTERING_WORLD")
assert(not s.retained and #s.data.byProfession[164].learned==2)
event("PLAYER_LOGOUT")
UnitGUID=function() return "Player-1-FB01" end
assert(event("PLAYER_LOGIN").status=="unavailable")

-- Reprendre une archive J6.5 compatible une seule fois. La ligne plus
-- ancienne pourrait provenir d'avant un oubli, elle reste archivée.
local function legacy()
    local at=time()-100
    local book={professionId=164,baseProfessionId=164,source="trade-skill",retained=true,
        status="partial",capturedAt=at,rank=42,maxRank=75,rankSource="professions",rankCapturedAt=at,
        learned={{recipeId=2660,capturedAt=at},{recipeId=2661,capturedAt=at-10},
            {recipeId=2662,capturedAt=at+300},{capturedAt=at}}}
    WoWRoadCharacterReport={characterGuid=UnitGUID(),sections={
        professions={status="ok",dataCapturedAt=at+20,data={{skillId=164,rank=42,maxRank=75}}},
        recipes={source="previous-observation",status="partial",retained=true,checkedAt=at+40,
            dataCapturedAt=at,data={legacyByProfession={[164]=book}}}}}
    return at
end
local at=legacy()
local native=GetProfessions
GetProfessions=nil
s=event("PLAYER_LOGIN")
assert(s.retained and s.data.pendingByProfession[164] and not s.data.byProfession)
GetProfessions=native
s=event("PLAYER_ENTERING_WORLD")
assert(s.source=="known-recipes" and s.dataCapturedAt==at and s.checkedAt==time())
assert(#s.data.byProfession[164].learned==1 and s.data.learned[1].recipeId==2660)
assert(#s.data.legacyByProfession[164].learned==2)
event("PLAYER_LOGOUT")
assert(#event("PLAYER_LOGIN").data.learned==1)
-- Un rang cohérent en hausse ne redâte pas le livre. Un retour au rang
-- initial dans une lecture complète contredit la continuité du métier.
local level=43
GetProfessionInfo=function(i)
    if i==1 then return "Forge",nil,level,75,nil,nil,first end
    return "Minage",nil,60,150,nil,nil,second
end
event("SKILL_LINES_CHANGED")
s=event("PLAYER_ENTERING_WORLD")
assert(s.data.byProfession[164].rank==42 and s.data.byProfession[164].rankCapturedAt==at)
level=1
event("SKILL_LINES_CHANGED")
level=42
s=event("PLAYER_LOGOUT")
assert(s.retained and s.data.legacyByProfession[164].invalidated=="rank-conflict")
assert(event("PLAYER_LOGIN").retained)
-- Le rang seul ne suffit pas si le métier a disparu du rapport d'origine.
legacy()
WoWRoadCharacterReport.sections.professions.data={}
assert(event("PLAYER_LOGIN").retained)
event("PLAYER_LOGOUT")
assert(event("PLAYER_LOGIN").retained)
-- Un oubli attesté pendant l'attente bloque définitivement la migration.
legacy()
GetProfessions=nil
assert(event("PLAYER_LOGIN").retained)
GetProfessions=native
first=nil
event("SKILL_LINES_CHANGED")
first=164
s=event("PLAYER_LOGOUT")
assert(s.retained and s.data.legacyByProfession[164].invalidated=="profession-lost")
assert(event("PLAYER_LOGIN").retained)
assert(calls==0)
