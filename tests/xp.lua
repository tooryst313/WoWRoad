-- Toutes les valeurs et tous les événements viennent du client simulé.
local xp,maximum=75,400
UnitXP=function()return xp end
UnitXPMax=function()return maximum end
local function event(name)
    t=t+2
    send(name)
    if name=="PLAYER_XP_UPDATE" then tick() end
    return WoWRoadCharacterReport.sections.identity
end
local function unknown(section)
    assert(section.status=="partial" and not section.data.xp and not section.data.xpMax)
end
local function retained(section,captured,value)
    local data=section.data
    assert(section.status=="partial" and section.dataCapturedAt==captured)
    assert(data.lastKnownXP and data.lastKnownXP.capturedAt==captured and data.lastKnownXP.level==data.level)
    assert(data.xp==value and data.xpMax==400 and section.checkedAt>captured)
end

-- Rapport antérieur du niveau 5, puis nouvelle session sans mesure fiable.
-- Le 0/0 final ne doit jamais être déclaré valide ni reprendre l'ancienne barre.
lvl,xp,maximum=5,2224,2800
event("PLAYER_LOGIN")
xp,maximum=0,0
event("PLAYER_LEAVING_WORLD")
assert(event("PLAYER_LOGOUT").data.lastKnownXP.xp==2224)
event("PLAYER_LOGIN")
event("PLAYER_LEAVING_WORLD")
local empty=event("PLAYER_LOGOUT")
unknown(empty)
assert(not empty.data.lastKnownXP)

-- Une lecture intermédiaire sans niveau ne doit pas effacer l'XP de cette session.
lvl,xp,maximum=5,2310,2800
local sample=event("PLAYER_LOGIN").dataCapturedAt
lvl,xp,maximum=0,0,0
unknown(event("PLAYER_LEAVING_WORLD"))
lvl=5
local final=event("PLAYER_LOGOUT")
assert(final.status=="partial" and final.dataCapturedAt==sample)
assert(final.data.xp==2310 and final.data.xpMax==2800 and final.data.lastKnownXP.capturedAt==sample)

lvl,xp,maximum=1,75,400
local observed=event("PLAYER_LOGIN")
assert(observed.status=="ok" and observed.data.xp==75)
local captured=observed.dataCapturedAt
xp,maximum=0,0
retained(event("PLAYER_LEAVING_WORLD"),captured,75)
retained(event("PLAYER_LOGOUT"),captured,75)

-- Aucune substitution depuis une autre session, même si lastComplete existe.
local unavailable=event("PLAYER_LOGIN")
unknown(unavailable)
assert(not unavailable.data.lastKnownXP)
unavailable=event("PLAYER_XP_UPDATE")
unknown(unavailable)
assert(not unavailable.data.lastKnownXP)
for _,bad in ipairs({{-1,400},{0,-1},{false,400},{0,"400"},{4.25,400},{0,400.5},
    {0,nil},{nil,400},{400,400},{401,400},{math.huge,400},{0,math.huge}}) do
    xp,maximum=bad[1],bad[2]
    unknown(event("PLAYER_XP_UPDATE"))
end

-- Une barre vide sur un seuil valide est bien une mesure.
xp,maximum=0,400
local zero=event("PLAYER_XP_UPDATE")
assert(zero.status=="ok" and zero.data.xp==0 and zero.data.xpMax==400 and not zero.data.lastKnownXP)
xp,maximum=455,400
-- Un événement d'XP non résolu rend l'ancienne barre historique.
local change=event("PLAYER_XP_UPDATE")
unknown(change)
assert(change.data.lastKnownXP.xp==0 and change.data.lastKnownXP.capturedAt==zero.dataCapturedAt)
unknown(event("PLAYER_LEAVING_WORLD"))
unknown(event("PLAYER_LOGOUT"))
event("PLAYER_LOGIN")
xp,maximum=0,400
zero=event("PLAYER_LOGOUT")
assert(zero.status=="ok" and zero.data.xp==0 and zero.dataCapturedAt==time())

-- L'XP du niveau précédent est un historique, jamais une barre du nouveau niveau.
for _,level in ipairs({3,5}) do
    lvl,xp,maximum=4,179,400
    local at=event("PLAYER_LOGIN").dataCapturedAt
    lvl,xp,maximum=level,0,0
    for _,signal in ipairs({"PLAYER_LEAVING_WORLD","PLAYER_LOGOUT"}) do
        local changed=event(signal)
        unknown(changed)
        local earlier=changed.data.lastKnownXP
        assert(changed.data.level==level and earlier.level==4 and earlier.xp==179 and earlier.capturedAt==at)
    end
end

-- La mesure d'XP reste utilisable même si une autre donnée d'identité manque.
lvl,xp,maximum=1,20,400
event("PLAYER_LOGIN")
xp=120
local race=UnitRace
UnitRace=function()return nil end
local partial=event("PLAYER_XP_UPDATE")
assert(partial.status=="partial" and partial.data.xp==120)
UnitRace=race
xp,maximum=0,0
retained(event("PLAYER_LOGOUT"),partial.dataCapturedAt,120)

-- Au niveau inconnu, la dernière mesure reste uniquement dans l'historique.
lvl,xp,maximum=1,61,400
local known=event("PLAYER_LOGIN")
lvl,xp,maximum=nil,0,0
local lost=event("PLAYER_LEAVING_WORLD")
unknown(lost)
assert(not lost.data.level and lost.data.lastKnownXP.capturedAt==known.dataCapturedAt)
-- Un autre personnage ne doit jamais hériter de ces valeurs.
UnitGUID=function()return "Player-1-FB02" end
lvl=1
local other=event("PLAYER_LOGOUT")
unknown(other)
assert(not other.data.lastKnownXP)
assert(calls==0)
