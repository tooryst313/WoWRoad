-- Simulation des événements et lectures via le manifeste installable.
local ns,pre=...
local traps={"AcceptQuest","CompleteQuest","GetQuestReward","SelectGossipOption","SelectAvailableQuest","SelectActiveQuest","BuyMerchantItem","SellCursorItem","RepairAllItems","PickupContainerItem","DeleteCursorItem","UseContainerItem","UseItemByName","EquipItemByName","CastSpellByID","LearnTrainerService","BuyTrainerService","InteractUnit","TargetUnit","TakeTaxiNode","UseAction","RunMacroText","SendAddonMessage","SendChatMessage","MoveForwardStart","SetBinding","EquipCursorItem","ConfirmBindOnUse"}
calls=0
local function trap() calls=calls+1;error("appel d’action") end
for _,k in ipairs(traps) do _G[k]=trap end
C_GossipInfo={SelectOption=trap,SelectAvailableQuest=trap,SelectActiveQuest=trap}
C_Container={UseContainerItem=trap,PickupContainerItem=trap,GetContainerNumFreeSlots=function() return 0,0 end}
C_Item={UseItemByName=trap}
C_TaxiMap={TakeTaxiNode=trap}
PolestarDB={automation={accept=true,turnin=true,vendor=true,repair=true},autoQuest=true}
WoWRoadCharacter={automation=PolestarDB.automation}
SlashCmdList={}; t=0
time=function()return 10000+math.floor(t)end
GetTime=function()return t end
UnitName=function()return "Témoin" end
GetRealmName=function()return "Local" end
UnitRace=function()return "Orc","Orc" end
UnitFactionGroup=function()return "Horde" end
UnitClass=function()return "Chaman","SHAMAN" end
UnitGUID=function()return "Player-1-FA00" end
GetBuildInfo=function()return "1.60.1","71309","",16001 end
UnitXP=function()return 0 end;UnitXPMax=function()return 400 end
lvl=1;UnitLevel=function()return lvl end
local widgets={}
local methods={}
local mt={__index=function(_,k)return methods[k] or function()end end}
local function widget()return setmetatable({scripts={},events={}},mt)end
function CreateFrame(_,_,parent)local f=widget();f.parent=parent;widgets[#widgets+1]=f;return f end
function methods:SetParent(parent)self.parent=parent end
function methods:GetParent()return self.parent end
function methods:EnableMouseMotion(on)self.motion=on end
function methods:CreateFontString()
    local f=widget()
    self.fontStrings=rawget(self,"fontStrings") or {}
    self.fontStrings[#self.fontStrings+1]=f
    return f
end
function methods:CreateTexture()
    local f=widget()
    self.textures=rawget(self,"textures") or {}
    self.textures[#self.textures+1]=f
    return f
end
function methods:CreateLine()
    local f=widget()
    self.lines=rawget(self,"lines") or {}
    self.lines[#self.lines+1]=f
    return f
end
function methods:SetTexture(path)self.texture=path end
function methods:SetDrawLayer(layer,sublevel)self.drawLayer={layer,sublevel}end
function methods:SetStartPoint(...)self.startPoint={...}end
function methods:SetEndPoint(...)self.endPoint={...}end
function methods:SetColorTexture(r,g,b,a)self.color={r,g,b,a} end
function methods:SetVertexColor(r,g,b,a)self.vertexColor={r,g,b,a} end
function methods:Show()self.shown=true end
function methods:Hide()self.shown=false end
function methods:SetShown(shown)self.shown=shown end
function methods:IsShown()return self.shown~=false end
function methods:SetScript(k,v)self.scripts[k]=v end
function methods:RegisterEvent(k)self.events[k]=true end
function methods:SetText(s)self.text=s end
function methods:SetChecked(v)self.checked=v end
function methods:GetChecked()return self.checked end
function methods:GetStringHeight()return 15 end
function methods:SetSize(w,h)self.width=w;self.height=h end
function methods:SetHeight(h)self.height=h end
function methods:GetHeight()return tonumber(self.height) or 150 end
function methods:GetWidth()return rawget(self,"width") or 150 end
function methods:ClearAllPoints()self.anchors={} end
function methods:SetPoint(...)
    self.anchors=rawget(self,"anchors") or {}
    self.anchors[#self.anchors+1]={...}
end
function methods:SetScale(scale)self.scale=scale end
function methods:GetEffectiveScale()return rawget(self,"scale") or 1 end
function methods:GetRight()return UIParent:GetWidth()/self:GetEffectiveScale()+self.anchors[1][4] end
function methods:GetTop()return UIParent:GetHeight()/self:GetEffectiveScale()+self.anchors[1][5] end
function methods:SetMovable(on)self.movable=on end
function methods:SetClampedToScreen(on)self.clamped=on end
function methods:StartMoving()assert(self.movable and self.clamped);self.moving=true end
function methods:StopMovingOrSizing()self.moving=false end
function methods:GetZoom()return 0 end
UIParent=widget();Minimap=widget();WorldMapFrame=widget()
UIParent:SetSize(1280,768)
function UIParent:GetRight()return self:GetWidth() end
function UIParent:GetTop()return self:GetHeight() end
local mapShown,mapId,mapScale=true,1411,1
function WorldMapFrame:IsShown()return mapShown end
function WorldMapFrame:GetMapID()return mapId end
function WorldMapFrame:GetCanvasScale()return mapScale end
function WorldMapFrame:GetCanvas()return self end
GetPlayerFacing=function()return 0 end;IsIndoors=function()return false end
InCombatLockdown=function()return false end
local pos={x=-530,y=-4200,c=1}
UnitPosition=function()return pos.x,pos.y,nil,pos.c end
C_Map={GetBestMapForUnit=function()return 1411 end,
 GetPlayerMapPosition=function()return {GetXY=function()return .4206,.6833 end}end}
active={};history={};stock={};skills={};known={}
C_QuestLog={GetMaxNumQuestsCanAccept=function()return 20 end, IsOnQuest=function(id)return active[id]~=nil end,IsQuestFlaggedCompleted=function(id)return history[id]==true end,
 GetQuestObjectives=function(id)return active[id] end,GetAllCompletedQuestIDs=function()local a={} for k in pairs(history) do a[#a+1]=k end return a end,
 GetNumQuestLogEntries=function()local n=0 for _ in pairs(active) do n=n+1 end return n,n end,
 GetInfo=function(i)local n=0 for k in pairs(active) do n=n+1;if n==i then return {isHeader=false,questID=k} end end end}
C_Item.GetItemCount=function(id)return stock[id] or 0 end
C_SkillInfo={GetSkillLineInfoByID=function(id)return {rank=skills[id] or 0} end}
C_TradeSkillUI={GetRecipeInfo=function(id)return {learned=known[id]==true} end}
local destinations={}
WoWRoad_NavEngine={Find=function(map,from,to,cb)
    assert(from.map==map and to.map==map,"Nav attend une carte de continent")
    destinations[#destinations+1]={map=map,to=to,callback=cb};return {}
end,Cancel=function()end}
function send(event,...)
    for _,f in ipairs(widgets) do if f.events[event] then f.scripts.OnEvent(f,event,...) end end
end
function tick()
    t=t+1
    for _,f in ipairs(widgets) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f,1) end end
end
local function windowWidgets()
    local routeHandle,craftHandle
    for _,f in ipairs(widgets) do
        if f.scripts.OnDragStart then
            if f.parent.title.text=="Craft" then craftHandle=f else routeHandle=f end
        end
    end
    assert(routeHandle and craftHandle,"les deux en-têtes doivent permettre le glisser-déposer")
    local route,craft=routeHandle.parent,craftHandle.parent
    local window=route.parent
    assert(window==craft.parent and window.parent==UIParent)
    assert(route.anchors[1][2]==window and craft.anchors[1][2]==route)
    return window,routeHandle,craftHandle
end
local function checkWindowOffset(window,right,top)
    local point,parent,relative,x,y=unpack(window.anchors[1])
    assert(point=="TOPRIGHT" and parent==UIParent and relative=="TOPRIGHT")
    local scale=window:GetEffectiveScale()
    assert(math.abs(x*scale+right)<0.001 and math.abs(y*scale+top)<0.001)
end
function testWindow()
    local window,routeHandle,craftHandle=windowWidgets()
    checkWindowOffset(window,24,170)
    routeHandle.scripts.OnDragStart()
    assert(window.moving)
    window:ClearAllPoints()
    window:SetPoint("TOPRIGHT",UIParent,"TOPRIGHT",50,-900)
    routeHandle.scripts.OnDragStop()
    checkWindowOffset(window,0,276)
    craftHandle.scripts.OnDragStart()
    assert(window.moving)
    window:ClearAllPoints()
    window:SetPoint("TOPRIGHT",UIParent,"TOPRIGHT",-420,-85)
    send("PLAYER_LOGOUT")
    assert(not window.moving)
    checkWindowOffset(window,420,85)
    SlashCmdList.WOWROAD("lockposition")
    routeHandle.scripts.OnDragStart()
    craftHandle.scripts.OnDragStart()
    assert(not window.moving)
end
function testRestoredWindow()
    local window,handle=windowWidgets()
    checkWindowOffset(window,420,85)
    handle.scripts.OnDragStart()
    assert(not rawget(window,"moving"))
    UIParent:SetSize(600,520)
    send("DISPLAY_SIZE_CHANGED")
    checkWindowOffset(window,230,28)
    UIParent:SetSize(320,400)
    send("UI_SCALE_CHANGED")
    local scale=window:GetEffectiveScale()
    assert(scale<1 and window:GetWidth()*scale<=320 and window:GetHeight()*scale<=400)
    checkWindowOffset(window,320-window:GetWidth()*scale,0)
    UIParent:SetSize(1280,768)
    send("UI_SCALE_CHANGED")
    checkWindowOffset(window,420,85)
    SlashCmdList.WOWROAD("resetposition")
    checkWindowOffset(window,24,170)
    assert(not WoWRoadCharacter.window.right and not WoWRoadCharacter.window.top)
    handle.scripts.OnDragStart()
    assert(not rawget(window,"moving"))
    SlashCmdList.WOWROAD("lockposition")
    handle.scripts.OnDragStart()
    assert(window.moving)
    handle.scripts.OnDragStop()
end
function testMinimap()
    local function point(x,y,phase)
        return {uiMapId=1411,frame="forever",x=x,y=y,phase=phase}
    end
    local center=point(45,50)
    local objective={id="mini-788",questId=788,kind="objective",index=1,point=center,label="Objectif de recette"}
    objective.spawns={point(44,51,"phase-incompatible"),point(70,50)}
    for x=35,55 do objective.spawns[#objective.spawns+1]=point(x,53) end
    -- Le bord horizontal passe par le centre, avec ses deux sommets hors du rayon.
    objective.contour={{25,50},{65,50},{65,75},{25,75}}
    ns.route.groups[1].objectives={objective}
    pos=ns.World(center)
    Minimap:SetSize(200,200)
    C_Minimap={GetViewRadius=function()return 100 end}
    active[788]={{text="Objectif de recette",finished=false,numFulfilled=0,numRequired=1}}
    send("PLAYER_LOGIN");tick()

    local function shown(handles)
        local visible={}
        for _,handle in ipairs(handles) do if handle.shown then visible[#visible+1]=handle end end
        return visible
    end
    local function close(value,expected)
        return math.abs(value-expected)<1e-6
    end
    local function pinAt(p,pins)
        local world=ns.World(p)
        local x,y=100+pos.y-world.y,-100+world.x-pos.x
        for _,pin in ipairs(pins) do
            local anchor=pin.anchors[1]
            if close(anchor[4],x) and close(anchor[5],y) then return pin end
        end
    end
    local pins=shown(Minimap.textures)
    assert(#pins==22,"tous les repères projetés sont visibles, y compris au-delà de 16")
    assert(not pinAt(objective.spawns[1],pins),"phase incompatible")
    assert(not pinAt(objective.spawns[2],pins),"hors rayon")
    local visited=assert(pinAt(center,pins))
    assert(visited.texture:find("ring%.tga$") and visited.vertexColor[1]==.65,"repère visité")
    local selected=assert(pinAt(point(45,53),pins))
    assert(selected.texture:find("pin%.tga$") and selected.drawLayer[2]==2 and selected.vertexColor[1]==1,"repère sélectionné")
    local outlines=shown(Minimap.lines)
    assert(#outlines==1 and outlines[1].color[1]==.38,"un seul côté du contour traverse le rayon")
    local a,b=outlines[1].startPoint,outlines[1].endPoint
    assert(close(math.min(a[3],b[3]),0) and close(math.max(a[3],b[3]),200)
        and close(a[4],-100) and close(b[4],-100),"côté découpé aux bords de la minimap")
    assert(ns.arrow:IsShown())

    SlashCmdList.WOWROAD("");tick()
    assert(not ns.arrow:IsShown(),"la flèche reste masquée tant que le panneau est fermé")
    assert(#shown(Minimap.textures)==22,"les repères restent visibles quand seul le panneau est masqué")
    active[788]=nil
    send("QUEST_TURNED_IN",788);tick()
    assert(ns.state.cursor==2,"objectif terminé")
    assert(#shown(Minimap.textures)==0 and #shown(Minimap.lines)==0,"retrait des repères terminés avec le panneau masqué")
    assert(not ns.arrow:IsShown() and calls==0)
end

function testWorldQuests()
    send('PLAYER_LOGIN')
    local function p(x,y,frame) return {uiMapId=1411,frame=frame or 'era',x=x,y=y} end
    local a={id='map-a',questId=788,kind='objective',index=1,point=p(45,69),label='Premier'}
    local b={id='map-b',questId=788,kind='objective',index=2,point=p(46,69),label='Second'}
    local c={id='map-c',questId=97279,kind='objective',index=1,point=p(46,69),label='Autre quête'}
    local g=ns.route.groups[ns.state.cursor];g.objectives={a,b,c}
    ns.rows={[a.id]={},[b.id]={},[c.id]={}}
    ns.obs.quests[788]={active=true,rows={{text='Objectif natif 1/10'},{text='Deuxième objectif'}}}
    C_QuestLog.GetTitleForQuestID=function(id)return 'Titre '..id end
    local function shown()
        local r={};for _,f in ipairs(widgets) do
            if rawget(f,'entry') and f.shown then r[#r+1]=f end
        end;return r
    end
    local function find(id)
        for _,f in ipairs(shown()) do for _,q in ipairs(f.entry.quests) do if q.id==id then return f,q end end end
    end
    ns.aim=a
    ns.DrawWorldQuests(p(45.5,69))
    assert(#shown()==2,'une icône par quête')
    local f,q=find(788);assert(q.title=='Titre 788' and #q.lines==2 and q.lines[1]=='Objectif natif 1/10')
    assert(f.entry.selected and f.letter.text=='S' and f.motion and not f.scripts.OnMouseDown and not f.scripts.OnMouseUp)
    local wx=ns.World(p(45.5,69));local bounds=ns.route.frames.forever['1411']
    assert(math.abs(f.entry.x-(wx.y-bounds.left)/(bounds.right-bounds.left))<1e-8,'projection Era vers Forever')
    ns.DrawWorldQuests(p(46,69))
    assert(#shown()==1 and #shown()[1].entry.quests==2 and shown()[1].letter.text=='S2','regroupement même position')
    GameTooltip=widget()
    function GameTooltip:SetOwner(f)self.owner=f;self.lines={} end
    function GameTooltip:IsOwned(f)return self.owner==f end
    function GameTooltip:AddLine(text) self.lines[#self.lines+1]=text end
    f=shown()[1];f.scripts.OnEnter(f);assert(GameTooltip.shown and #GameTooltip.lines==5)
    mapScale=2;WorldMapFrame:SetSize(300,200);ns.DrawWorldQuests(p(46,69))
    assert(f.scale==.5 and math.abs(f.anchors[1][4]*f.scale-f.entry.x*300)<1e-8,'zoom et taille')
    mapId=1413;ns.DrawWorldQuests(p(46,69));assert(#shown()==0 and not GameTooltip.shown,'changement de carte')
    mapId=1411;mapShown=false;ns.DrawWorldQuests(p(46,69));assert(#shown()==0)
    mapShown=true;ns.DrawWorldQuests(p(46,69));assert(#shown()==1)
    ns.rows[a.id].done=true;ns.rows[b.id].locked=true;ns.aim=c;ns.DrawWorldQuests(c.point)
    assert(#shown()==1 and #shown()[1].entry.quests==1 and shown()[1].entry.quests[1].id==c.questId,'retrait terminé/verrouillé')
    ns.state.detour={id='service'};ns.DrawWorldQuests(nil);assert(#shown()==0,'détour')
    ns.state.detour=nil;ns.rows[c.id].done=true;ns.DrawWorldQuests(nil);assert(#shown()==0,'fin groupe')
    assert(calls==0)
    print('CARTE DU MONDE OK')
end

