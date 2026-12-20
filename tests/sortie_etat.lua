-- Mesures avant déconnexion, sans client ni fichier utilisateur.
local xp,maximum,copper,x,y,map,zone=170,400,40,0,.52,1411,"Camp"
UnitXP=function()return xp end
UnitXPMax=function()return maximum end
GetMoney=function()return copper end
GetRealZoneText=function()return zone end
C_Map.GetBestMapForUnit=function()return map end
C_Map.GetPlayerMapPosition=function()return {GetXY=function()return x,y end} end
local items={{itemID=117,stackCount=3},{itemID=118,stackCount=5}}
C_Container.GetContainerNumSlots=function(bag)return bag==0 and 2 or 0 end
C_Container.GetContainerItemInfo=function(_,slot)return items[slot] end
local ranks={17,5}
GetProfessions=function()if ranks[1] then return 1,ranks[2] and 2 end end
GetProfessionInfo=function(i)return "Métier",nil,ranks[i],75,nil,nil,390+i end
local function event(name,arg)
    t=t+2
    send(name,arg)
    return WoWRoadCharacterReport.sections
end
local live=event("PLAYER_LOGIN")
assert(live.position.data.x==0 and live.position.data.y==52 and live.position.status=="ok")
local at=live.position.dataCapturedAt
-- Lectures réduites mais non vides avec un seuil parfaitement lisible.
ranks[2],items[2],copper,x,y=nil,nil,0,0,0
for _,eventName in ipairs({"PLAYER_LEAVING_WORLD","PLAYER_LOGOUT"}) do
    local s=event(eventName)
    for _,key in ipairs({"bags","professions","money"}) do
        assert(s[key].readStatus=="unavailable" and s[key].status=="ok",key)
        assert(s[key].source=="session-snapshot" and s[key].dataCapturedAt==at and s[key].checkedAt==time(),key)
        assert(s[key].lastComplete.dataCapturedAt==at,key)
    end
    assert(s.bags.lastComplete.data[2].count==5 and s.professions.lastComplete.data[2].rank==5)
    assert(s.money.lastComplete.data.copper==40)
    assert(s.position.status=="partial" and s.position.data.y==52 and s.position.dataCapturedAt==at)
    assert(s.position.data.lastKnownCoordinates.capturedAt==at and s.position.checkedAt==time())
end
-- Changement de session. Les derniers relevés complets ne peuvent pas
-- contredire un vrai zéro observé à la connexion suivante.
items,ranks={},{}
live=event("PLAYER_LOGIN")
assert(live.money.data.copper==0 and live.money.status=="ok")
assert(not live.position.data.x and not live.position.data.lastKnownCoordinates)
local empty=event("PLAYER_LOGOUT")
assert(empty.money.status=="ok" and empty.money.data.copper==0)
assert(empty.bags.status=="ok" and #empty.bags.data==0)
assert(empty.professions.status=="ok" and #empty.professions.data==0)

-- Vrais changements reçus juste avant la sortie, sans attendre OnUpdate.
copper,items[1],ranks[1]=80,{itemID=117,stackCount=3},50
x,y=.25,.34
event("PLAYER_LOGIN")
items,ranks,copper,xp={},{0},0,241
event("BAG_UPDATE_DELAYED")
event("SKILL_LINES_CHANGED")
event("PLAYER_MONEY")
local zeroAt=time()
event("PLAYER_XP_UPDATE")
local xpAt=time()
xp,maximum,copper,x,y=0,0,nil,nil,nil
event("PLAYER_LEAVING_WORLD")
local final=event("PLAYER_LOGOUT")
assert(final.identity.data.xp==241 and final.identity.data.lastKnownXP.capturedAt==xpAt)
assert(final.money.lastComplete.data.copper==0 and final.money.lastComplete.dataCapturedAt==zeroAt)
assert(#final.bags.lastComplete.data==0 and final.professions.data[1].rank==0)
assert(final.position.data.x==25)
-- Des quantités et rangs diminués uniquement à la sortie restent incertains.
xp,maximum,copper,x,y=0,400,25,.32,.55
ranks[1],items[1]=8,{itemID=117,stackCount=7}
event("PLAYER_LOGIN")
ranks[1],items[1].stackCount=0,1
local lower=event("PLAYER_LOGOUT")
assert(not lower.professions.data and lower.professions.lastComplete.data[1].rank==8)
assert(not lower.bags.data and lower.bags.lastComplete.data[1].count==7)
-- Une mesure impossible après déplacement ne donne pas une position de départ.
event("PLAYER_LOGIN")
event("PLAYER_STARTED_MOVING")
map,x,y=nil,nil,nil
event("PLAYER_STOPPED_MOVING")
local lost=event("PLAYER_LOGOUT")
assert(not lost.position.data.x and lost.position.data.lastKnownCoordinates.x==32)
-- Un changement de carte reste opposable même si la carte devient ensuite illisible.
map,x,y=1411,.5,.5
event("PLAYER_LOGIN")
map,x,y=1412,2,.1
event("PLAYER_LEAVING_WORLD")
map,zone=nil,nil
lost=event("PLAYER_LOGOUT")
assert(not lost.position.data.y and lost.position.data.lastKnownCoordinates.uiMapId==1411)
-- Une montée de niveau annoncée ne peut hériter de la barre précédente.
event("PLAYER_LOGIN")
event("PLAYER_LEVEL_UP",2)
xp,maximum=0,0
lost=event("PLAYER_LOGOUT")
assert(not lost.identity.data.xp and lost.identity.data.lastKnownXP.level==1)
-- Une lecture négative, non numérique, fractionnaire ou en erreur reste inconnue.
for _,value in ipairs({-4,1.5,"0",false,math.huge}) do
    copper=15
    local original=event("PLAYER_LOGIN").money.dataCapturedAt
    copper=value
    local money=event("PLAYER_LOGOUT").money
    assert(money.readStatus=="unavailable" and money.lastComplete.dataCapturedAt==original)
    assert(money.data.copper==15 and money.source=="session-snapshot" and money.dataCapturedAt==original)
end
copper=51
event("PLAYER_LOGIN")
GetMoney=function()error("indisponible") end
assert(event("PLAYER_LOGOUT").money.lastComplete.data.copper==51)
-- Un faux signal groupé juste avant PLAYER_LEAVING_WORLD ne doit pas
-- écraser les mesures alors que le client renvoie déjà 0/0.
GetMoney=function()return copper end
xp,maximum,copper,ranks[1]=100,400,32,12
items[1]={itemID=117,stackCount=7}
local okay=event("PLAYER_LOGIN")
copper,xp,maximum,ranks,items=0,0,0,{},{}
event("PLAYER_MONEY")
event("BAG_UPDATE_DELAYED")
event("SKILL_LINES_CHANGED")
C_Container.GetContainerNumSlots=function()return 0 end
local closed=event("PLAYER_LOGOUT")
assert(not closed.money.data and closed.money.lastComplete.data.copper==32)
assert(not closed.bags.data and closed.bags.lastComplete.data[1].count==7)
assert(not closed.professions.data and closed.professions.lastComplete.data[1].rank==12)
assert(closed.money.lastComplete.dataCapturedAt==okay.money.dataCapturedAt)
assert(calls==0)
