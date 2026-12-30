-- Client entièrement simulé, y compris les clics dans le panneau principal.
local S,cas=...
local camp,city=unpack(S.route.groups)
local home,coins,delay,riding="Autre",100,0,false
local pos
local function move(p) pos=S.World(p) end
move(camp.point)
UnitPosition=function() return pos.x,pos.y,nil,pos.c end
UnitOnTaxi=function() return riding end
GetMoney=function() return coins end
GetBindLocation=function() return home end
stock[6948]=1
C_Item.GetItemCooldown=function(id)assert(id==6948);return 0,delay,true end
Enum={FlightPathState={Current=0,Reachable=1,Unreachable=2}}
local view,price
GetTaxiMapID=function() return 1464 end
C_TaxiMap.GetAllTaxiNodes=function(map)assert(map==1464);return view end
TaxiNodeCost=function(slot) assert(slot==7);return price end
local function map(state,cost,flight)
    price=cost
    view={{nodeID=flight and flight.from or 11,name="Village",slotIndex=6,state=0,isMapLayerTransition=false},
        {nodeID=flight and flight.node or 12,name="Ville",slotIndex=7,state=state,isMapLayerTransition=false}}
end
local function event(e,...)
    send(e,...);tick()
end
local function advance(id)
    S.state.manual[id]=true
    event("QUEST_LOG_UPDATE")
end
local function visible(id)
    for _,o in ipairs(S.opportunities) do if o.id==id then return true end end
    return false
end
local function click(label,button)
    local _,handle=J53window()
    for _,b in ipairs(handle.parent.buttons) do
        if b:IsShown() and b.txt.text:find("Facultatif · "..label,1,true) then
            b.scripts.OnClick(b,button or "LeftButton")
            tick()
            return
        end
    end
    error("ligne absente "..label)
end
if cas=="visite" then move(city.point) end
if cas=="pierre" then home="Village" end
if cas=="alias" then home="COMTÉ-de-l’or, Forêt" end
if cas=="reprise" then
    t,home=100,"Nom local"
    move(city.transports[1].destination)
end
if cas=="traversée" or cas=="prise" then move(camp.transports[1].point) end
if cas=="autre-continent" then move(city.point) end
if cas=="correspondance" or cas=="sans-vue" or cas=="sans-vue-directe" or cas=="inaccessible" then
    local f=city.transports[1]
    f.knownFrom,f.knownTo,f.direct=true,true,cas=="sans-vue-directe"
    if cas=="correspondance" then f.reachable,f.observedAt=true,9000 end
    if cas=="inaccessible" then f.reachable,f.observedAt=false,9000 end
end
event("PLAYER_LOGIN")
local st=S.state
assert(st.cursor==(cas=="reprise" and 2 or 1))
if cas=="autre-continent" then
    assert(not visible("vol") and S.aim.id=="quai")
    move(camp.transports[1].point);tick()
    assert(visible("vol") and st.cursor==1)
elseif cas=="traversée" or cas=="prise" then
    local offset=cas=="prise" and 1 or 0
    local pier,landing,sector,entrance=unpack(S.route.groups,1+offset)
    local function fly(group)
        local flight=group.transports[1]
        assert(visible(flight.id) and S.aim.id==group.objectives[1].id)
        click(flight.label)
        assert(st.detour and S.aim.id==flight.id and S.aim.point==flight.point)
        move(flight.point)
        map(1,15,flight);event("TAXIMAP_OPENED")
        riding=true;event("TAXIMAP_CLOSED")
        assert(st.riding==flight.id and not st.detour)
        -- Le trajet peut passer au-dessus du repère avant l'atterrissage.
        move(group.point);tick()
        assert(S.route.groups[st.cursor]==group)
        move(flight.destination);riding=false;tick()
        assert(st.transport[flight.id]=="completed" and not st.riding)
        assert(S.route.groups[st.cursor]==group and S.aim.id==group.objectives[1].id)
        assert(S.Arrived(flight.destination,pos) and not S.Arrived(group.point,pos))
    end
    fly(camp)
    if cas=="prise" then
        move(camp.point);tick()
        assert(st.cursor==1 and S.aim.id=="prise" and S.NextRequired().id=="quai")
        active[809]={}
        event("QUEST_ACCEPTED",1,809)
        assert(st.cursor==2 and S.aim.id=="quai")
    end
    move(pier.point);tick()
    assert(st.cursor==2+offset and S.aim.id=="debarquer" and not visible("chasse-vol"))
    send("PLAYER_LEAVING_WORLD")
    move(landing.point);event("PLAYER_ENTERING_WORLD")
    assert(st.cursor==3+offset and S.aim.id=="chasse")
    fly(sector)
    move(sector.point);advance("chasse")
    assert(st.cursor==4+offset and visible("entree-vol"))
    click("entree-vol","RightButton")
    assert(st.transport["entree-vol"]=="ignored" and S.aim.id=="entree")
    move(entrance.point);tick()
    assert(st.cursor==5+offset and not st.manual["entree-vol"])
elseif cas=="départ" then
    move(camp.transports[1].point)
    home="Nom local";event("HEARTHSTONE_BOUND")
    assert(st.transport.lier=="completed")
    move(camp.transports[2].point)
    map(1,35);event("TAXIMAP_OPENED")
    advance("a1");click("vol")
    riding=true;event("TAXIMAP_CLOSED")
    assert(st.riding=="vol")
elseif cas=="reprise" then
    assert(st.transport.vol=="completed" and not st.riding and S.aim.id=="a2")
    assert(st.transport.ville=="known" and not visible("ville"))
    move(city.point);advance("a2")
    assert(visible("retour") and not st.manual.vol)
elseif cas=="visite" then
    assert(not visible("lier") and not visible("station"))
    move(camp.point);advance("a1")
    assert(st.cursor==2 and visible("lier") and visible("station"))
    local inn=S.World(camp.transports[1].point)
    pos.y=(pos.y+inn.y)/2
    tick();assert(visible("lier"))
    click("lier");assert(st.detour and S.aim.id=="lier")
    move(camp.transports[1].point)
    home="Village";event("HEARTHSTONE_BOUND")
    assert(not st.detour and st.transport.lier=="completed" and S.aim.id=="a2")
elseif cas=="alias" then
    assert(st.transport.lier=="known" and not visible("lier"))
    home="Autre";event("HEARTHSTONE_BOUND")
    assert(visible("lier"))
    -- Le signal peut précéder la nouvelle valeur renvoyée par le client.
    move(camp.transports[1].point)
    event("HEARTHSTONE_BOUND");assert(st.transport.lier=="offered")
    home="Comté-de-l’Or";tick();assert(st.transport.lier=="completed")
    move(city.point);advance("a1");advance("a2")
    assert(visible("retour"))
    C_Item.GetItemCooldown=nil;event("BAG_UPDATE_COOLDOWN")
    assert(not visible("retour"))
    C_Container.GetItemCooldown=function()return 0,0,1 end
    event("BAG_UPDATE_COOLDOWN");assert(visible("retour"))
elseif cas=="liaison" then
    assert(visible("lier"))
    click("lier");assert(st.detour and S.aim.id=="lier")
    advance("a1")
    assert(st.detour and S.aim.id=="lier")
    move(camp.transports[1].point)
    home="Village";event("HEARTHSTONE_BOUND")
    assert(st.transport.lier=="completed" and not st.detour)
    move(city.point);tick()
    assert(visible("nouveau"))
    home="Ville";event("HEARTHSTONE_BOUND")
    assert(st.transport.nouveau=="completed")
    advance("a2")
    assert(not visible("retour") and st.transport.retour=="unavailable")
elseif cas=="pierre" then
    assert(not visible("lier") and st.transport.lier=="known")
    move(city.point);advance("a1")
    stock[6948]=0;advance("a2")
    assert(not visible("retour") and S.aim.id=="a3")
    stock[6948]=1;delay=t+3;event("BAG_UPDATE_COOLDOWN")
    assert(not visible("retour"))
    tick();tick();assert(visible("retour"))
    home="Ville";event("HEARTHSTONE_BOUND")
    assert(not visible("retour") and st.transport.retour=="unavailable")
    home="Village";event("HEARTHSTONE_BOUND")
    assert(visible("retour"))
    event("UNIT_SPELLCAST_SUCCEEDED","pet","id",8690)
    event("UNIT_SPELLCAST_SUCCEEDED","player","id",1)
    assert(visible("retour"))
    delay=t+3600
    event("UNIT_SPELLCAST_SUCCEEDED","player","id",8690)
    assert(st.transport.retour=="completed" and not visible("retour") and st.cursor==3)
    event("PLAYER_ENTERING_WORLD")
    assert(WoWRoadCharacterReport.sections.hearthstone.data.cooldownRemaining>0)
elseif cas=="refus" then
    click("lier","RightButton")
    assert(st.transport.lier=="ignored" and not st.manual.lier)
    click("station","RightButton")
    assert(st.transport.station=="ignored" and not st.manual.station)
    map(1,40);event("TAXIMAP_OPENED")
    advance("a1")
    click("vol");assert(st.detour)
    click("vol","RightButton")
    assert(st.transport.vol=="ignored" and not st.detour and S.aim.id=="a2")
    event("TAXIMAP_CLOSED")
    move(city.point);home="Village";advance("a2")
    assert(st.transport.vol=="ignored")
    click("retour","RightButton")
    assert(st.transport.retour=="ignored" and not st.manual.retour and S.aim.id=="a3")
    move(camp.point);tick()
    assert(st.transport.retour=="ignored" and st.transport.vol=="ignored")
elseif cas=="découverte" then
    assert(visible("station"))
    click("station");assert(S.aim.id=="station")
    move(camp.transports[2].point)
    send("TAXIMAP_OPENED") -- fenêtre encore illisible
    assert(st.transport.station=="offered")
    map(2);tick()
    assert(st.transport.station=="completed" and not st.detour and not visible("station"))
    advance("a1")
    assert(not visible("vol"))
    map(1,75);event("TAXI_NODE_STATUS_CHANGED")
    assert(visible("vol"))
    event("TAXIMAP_CLOSED")
    move(city.point);tick()
    assert(not visible("ville") and st.transport.ville=="known")
    assert(st.transport.vol=="expired") -- arrivée à pied
elseif cas=="marche" then
    map(1,10);event("TAXIMAP_OPENED");event("TAXIMAP_CLOSED")
    advance("a1");assert(visible("vol"))
    local goal=S.World(city.point)
    pos.y=pos.y+(goal.y-pos.y)*.8
    tick()
    assert(not visible("vol") and st.transport.vol=="expired" and S.aim.id=="a2")
elseif cas=="réduction" then
    coins=40 -- le prix indicatif de 60 cuivres ne remplace jamais le tarif réel
    map(1,35);event("TAXIMAP_OPENED")
    advance("a1");assert(visible("vol"))
    event("TAXIMAP_CLOSED");assert(visible("vol"))
    map(1,0);view[2].specialIconCostString="Jeton"
    event("TAXIMAP_OPENED");assert(not visible("vol"))
    event("TAXIMAP_CLOSED");assert(not visible("vol"))
elseif cas=="inaccessible" then
    advance("a1")
    assert(not visible("vol") and st.transport.vol=="unavailable" and S.aim.id=="a2")
    map(1,30);event("TAXIMAP_OPENED")
    assert(visible("vol") and S.rows.vol.note:find("accessible",1,true))
elseif cas=="correspondance" or cas=="sans-vue" or cas=="sans-vue-directe" then
    advance("a1");assert(visible("vol"))
    assert(S.rows.vol.note:find("à vérifier",1,true))
    map(2);event("TAXIMAP_OPENED")
    assert(not visible("vol") and st.transport.vol=="unavailable")
    map(1,55);event("TAXI_NODE_STATUS_CHANGED")
    assert(visible("vol") and S.rows.vol.note:find("accessible",1,true))
    event("TAXIMAP_CLOSED");assert(visible("vol"))
elseif cas=="indisponible" then
    map(1,65);event("TAXIMAP_OPENED")
    advance("a1")
    assert(visible("vol"))
    click("vol");assert(st.detour)
    map(2);event("TAXI_NODE_STATUS_CHANGED")
    assert(not visible("vol") and not st.detour and S.aim.id=="a2")
    map(1,nil);event("TAXI_NODE_STATUS_CHANGED")
    assert(not visible("vol"))
    map(1,320);event("TAXI_NODE_STATUS_CHANGED")
    assert(not visible("vol") and st.transport.vol=="unavailable")
    coins=320;event("PLAYER_MONEY");assert(visible("vol"))
    coins=0;event("PLAYER_MONEY");assert(not visible("vol"))
    map(1,0);event("TAXI_NODE_STATUS_CHANGED");assert(visible("vol"))
else
    assert(cas=="vol" or cas=="interruption" or cas=="paiement")
    move(camp.transports[2].point)
    map(1,35);event("TAXIMAP_OPENED")
    advance("a1")
    assert(visible("vol"))
    assert(WoWRoadCharacterReport.sections.flightPaths.data.byMaster[11].nodes[2].price==35)
    click("vol")
    assert(st.detour and S.aim.id=="vol")
    if cas=="paiement" then
        coins=0;event("PLAYER_MONEY")
        assert(not visible("vol") and not st.riding and st.transport.vol=="unavailable")
    end
    riding=true;coins=0;event("TAXIMAP_CLOSED")
    assert(st.riding=="vol" and S.onTaxi and not st.detour and not visible("vol"))
    riding=false
    move(cas=="interruption" and camp.point or city.transports[1].destination)
    tick()
    assert(not st.riding and not S.onTaxi and S.aim.id=="a2")
    assert(st.transport.vol==(cas=="interruption" and "interrupted" or "completed"))
    assert(not st.manual.vol and st.cursor==2)
end
send("PLAYER_LOGOUT")
local report=WoWRoadCharacterReport.sections.wowroad.data.transports
for id,value in pairs(st.transport) do assert(report[id]==value) end
assert(calls==0)
