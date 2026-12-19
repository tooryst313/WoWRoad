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
function methods:SetFrameLevel(n)self.level=n end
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
    local other={id="mini-788-2",questId=788,kind="objective",index=2,point=point(45,45),label="Second objectif"}
    ns.route.groups[1].objectives={objective,other}
    pos=ns.World(center)
    Minimap:SetSize(200,200)
    C_Minimap={GetViewRadius=function()return 100 end}
    active[788]={{text="Objectif de recette",finished=false,numFulfilled=0,numRequired=1},
        {text="Second objectif",finished=false,numFulfilled=0,numRequired=1}}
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
    assert(#pins==1 and ns.aim==objective,"seule la destination active est visible")
    assert(not pinAt(objective.spawns[1],pins),"phase incompatible")
    assert(not pinAt(objective.spawns[2],pins),"hors rayon")
    assert(not pinAt(center,pins) and ns.ObjectiveGeometry(objective).points[1].visitedAt,"visite mémorisée sans repère")
    local selected=assert(pinAt(point(45,53),pins))
    assert(selected.texture:find("pin%.tga$") and selected.drawLayer[2]==2 and selected.vertexColor[1]==1,"repère sélectionné")
    local outlines=shown(Minimap.lines)
    assert(#outlines==1 and outlines[1].color[1]==.38,"un seul côté du contour traverse le rayon")
    local a,b=outlines[1].startPoint,outlines[1].endPoint
    assert(close(math.min(a[3],b[3]),0) and close(math.max(a[3],b[3]),200)
        and close(a[4],-100) and close(b[4],-100),"côté découpé aux bords de la minimap")
    assert(ns.arrow:IsShown())

    C_Minimap.GetViewRadius=function()return 15 end
    tick()
    assert(#shown(Minimap.textures)==0 and ns.arrow:IsShown(),"aucun substitut quand la cible est hors champ")
    C_Minimap.GetViewRadius=function()return 100 end
    SlashCmdList.WOWROAD("");tick()
    assert(not ns.arrow:IsShown(),"la flèche reste masquée tant que le panneau est fermé")
    assert(pinAt(point(45,53),shown(Minimap.textures))==selected,"repère réutilisé même panneau masqué")
    active[788][1].finished=true
    send("QUEST_LOG_UPDATE");tick()
    pins=shown(Minimap.textures)
    assert(ns.state.cursor==1 and ns.aim==other and #pins==1 and pinAt(other.point,pins)==selected,
        "le repère suit le changement d'objectif dans le groupe")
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
    assert(f.entry.selected and f.letter.text=='W' and f.motion and not f.scripts.OnMouseDown and not f.scripts.OnMouseUp)
    local wx=ns.World(p(45.5,69));local bounds=ns.route.frames.forever['1411']
    assert(math.abs(f.entry.x-(wx.y-bounds.left)/(bounds.right-bounds.left))<1e-8,'projection Era vers Forever')
    ns.DrawWorldQuests(p(46,69))
    assert(#shown()==1 and #shown()[1].entry.quests==2 and shown()[1].letter.text=='W2','regroupement même position')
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

-- Scénarios de géographie et de navigation repris de SillageRoute 0.2.6.
function testGeography()
    send('PLAYER_LOGIN')
    local function p(x,y,extra)
        local pt={uiMapId=1411,frame='era',x=x,y=y}
        for k,v in pairs(extra or {}) do pt[k]=v end
        return pt
    end
    local function offset(pt,dx,dy)
        local w=ns.World(pt);w.x=w.x+(dx or 0);w.y=w.y+(dy or 0);return w
    end
    local function visible(list,areaOnly)
        local n=0
        for _,w in ipairs(list or {}) do
            if w.shown and (not areaOnly or w.color[1]~=1) then n=n+1 end
        end
        return n
    end
    local a,b,c=p(45,69),p(45.8,69),p(46.6,69)
    local o={id='test-cycle',kind='objective',point=a,alternatives={b,a},spawns={a,b,c,c}}
    assert(#ns.ObjectiveGeometry(o).points==3,'doublons source')
    assert(ns.Waypoint(o,offset(c,20),10)==c,'spawn hors alternatives')
    ns.ResetWaypoints(o.id)
    assert(ns.Waypoint(o,offset(a,20),20)==a)
    assert(ns.Waypoint(o,ns.World(a),22)==b)
    assert(ns.Waypoint(o,ns.World(b),24)==c)
    assert(ns.Waypoint(o,ns.World(c),26)==a,'cycle reprend sur le plus ancien')
    assert(ns.Waypoint(o,ns.World(a),28)==b,'cycle continue')
    assert(ns.Waypoint(o,offset(c,0,-20),400)==c,'expiration des visites')
    ns.ResetWaypoints(o.id)
    assert(ns.Waypoint(o,offset(a,20),500)==a)
    ns.RefuseWaypoint(o,a,500)
    assert(ns.Waypoint(o,offset(a,20),501)==b)
    ns.RefuseWaypoint(o,b,501)
    assert(ns.Waypoint(o,offset(a,20),502)==c)
    ns.RefuseWaypoint(o,c,502)
    assert(ns.Waypoint(o,offset(a,20),503)==nil,'aucun repli vers une cible refusée')
    assert(ns.Waypoint(o,offset(a,20),520)==a,'fin du délai de refus')
    local indoor=IsIndoors;IsIndoors=function()return true end
    assert(ns.Waypoint(o,offset(c,20),530)==a,'intérieur sans altitude : point éditorial')
    IsIndoors=indoor
    local elsewhere=offset(c,20);elsewhere.map=1413
    assert(ns.Waypoint(o,elsewhere,531)==a,'pas de détour vers une autre carte')
    local unknown=offset(c,20);unknown.map=nil
    assert(ns.Waypoint(o,unknown,532)==a,'carte inconnue')
    local phase=p(45,69.3,{phase=2});local high=p(45,69.4,{z=30})
    local off=p(45,69,{uiMapId=1413});local unmapped=p(45,69,{uiMapId=99999})
    local safety={id='test-safety',kind='objective',point=a,spawns={phase,high,off,unmapped}}
    assert(#ns.ObjectiveGeometry(safety).points==3)
    assert(ns.Waypoint(safety,offset(phase,20),540)==a,'phase inconnue exclue')
    local observed=offset(phase,20);observed.phase=2
    ns.ResetWaypoints(safety.id);assert(ns.Waypoint(safety,observed,542)==phase)
    local noHeight=offset(high,20);noHeight.z=nil
    ns.ResetWaypoints(safety.id);assert(ns.Waypoint(safety,noHeight,544)==a,'altitude inconnue exclue')
    local height=offset(high,20);height.z=30
    ns.ResetWaypoints(safety.id);assert(ns.Waypoint(safety,height,546)==high)
    local legacy={id='legacy',kind='objective',point=a,alternatives={b}}
    assert(ns.Waypoint(legacy,offset(b,20),550)==b,'compatibilité ancienne route')
    local path={id='path',kind='arrive',point=a,path={b,a}}
    assert(ns.Waypoint(path,offset(b,20),551)==a)
    -- Un contour traverse la minimap, même quand tous ses sommets sont hors champ.
    local x={id='test-visible',kind='objective',point=a,alternatives={},spawns={},
        contour={{44,69},{46,69},{46,70},{44,70}}}
    for i=1,20 do x.spawns[i]=p(44.9+i*.01,69.1) end
    x.spawns[21]=a;x.spawns[22]=x.spawns[1]
    local other={id='test-shared',kind='objective',point=x.spawns[1],spawns={x.spawns[2]}}
    local g=ns.route.groups[ns.state.cursor]
    g.objectives={x,other};ns.rows={[x.id]={done=false},[other.id]={done=false}}
    pos=ns.World(a);ns.Position=function()return pos end;ns.aim=x
    C_Minimap={GetViewRadius=function()return 100 end}
    ns.NavTick(600)
    assert(#ns.ObjectiveGeometry(x).points==21 and #ns.ObjectiveGeometry(other).points==2)
    assert(visible(Minimap.textures)==1 and Minimap.textures[1].vertexColor[1]==1,'une cible malgré les points partagés')
    C_Minimap.GetViewRadius=function()return 30 end
    ns.NavTick(602)
    assert(visible(Minimap.lines,true)>=1,'segment du contour hors sommets')
    assert(#Minimap.textures==1,'réutilisation de la texture')
    C_CVar={GetCVarBool=function()return true end};GetPlayerFacing=function()return math.pi/2 end
    ns.NavTick(603);assert(visible(Minimap.lines,true)>=1,'rotation')
    ns.rows[x.id].done=true;ns.rows[other.id].locked=true;ns.aim=nil;ns.NavTick(604)
    assert(visible(Minimap.textures)==0 and visible(Minimap.lines,true)==0,'retrait des objectifs terminés/verrouillés')
    -- Refus du routeur : pas de relance immédiate du point principal.
    local one={id='test-unreachable',kind='objective',point=a,spawns={a}}
    g.objectives={one};ns.rows={[one.id]={done=false}};ns.aim=one
    pos=offset(a,20);t=605;ns.NavTick(t)
    local request=destinations[#destinations];local n=#destinations
    request.callback(nil)
    t=606;ns.NavTick(t)
    assert(#destinations==n and not ns.arrow.shown,'pas de route refusée pendant le délai')
    assert(visible(Minimap.textures)==0,'aucun repère pendant le refus')
    t=625;ns.NavTick(t);assert(#destinations==n+1,'nouvelle tentative après délai')
    assert(visible(Minimap.textures)==1,'retour du repère après le délai')
    -- La limite d'affichage ne réduit jamais le nombre de candidats.
    local dense={id='test-dense',kind='objective',point=a,spawns={}}
    for i=1,800 do dense.spawns[i]=p(44.5+(i%40)*.02,68.5+math.floor(i/40)*.02) end
    g.objectives={dense};ns.rows={[dense.id]={done=false}};ns.aim=dense
    C_Minimap.GetViewRadius=function()return 100 end
    ns.NavTick(630)
    assert(#ns.ObjectiveGeometry(dense).points==801 and visible(Minimap.textures)==1,'801 candidats, un seul repère')
    local world=ns.World;local projections=0
    ns.World=function(...)projections=projections+1;return world(...)end
    local start=os.clock()
    for i=1,100 do ns.NavTick(630+i/4) end
    local ms=(os.clock()-start)*10
    ns.World=world
    assert(projections<=100,'aucune reprojection de tous les spawns')
    assert(#Minimap.textures==1 and #ns.ObjectiveGeometry(dense).points==801,'texture et candidats conservés')
    assert(calls==0)
    print('GEOGRAPHIE OK ; 801 candidats, 1 repère ; ms/tick stub dense',ms,'projections',projections,'actions',calls)
    return ms
end

function testFlexibleNavigation()
    send('PLAYER_LOGIN')
    local a={uiMapId=1411,frame='era',x=45,y=69}
    local b={uiMapId=1411,frame='era',x=46.2,y=69}
    local o={id='flex-test',kind='objective',point=a,spawns={a,b}}
    local aw,bw=ns.World(a),ns.World(b)
    local mid={c=aw.c,map=aw.map,x=(aw.x+bw.x)/2,y=(aw.y+bw.y)/2}
    local d=ns.Distance(aw,bw)
    local function at(delta)
        return {c=aw.c,map=aw.map,x=mid.x+(bw.x-aw.x)*delta/d,y=mid.y+(bw.y-aw.y)*delta/d}
    end
    assert(d>40)
    assert(ns.Waypoint(o,at(-10),100)==a)
    assert(ns.Waypoint(o,at(1),100.5)==a,'stabilité à deux yards de différence')
    assert(ns.Waypoint(o,at(5),101)==b,'saut sans atteindre le point A : dix yards de gain')
    local geo=ns.ObjectiveGeometry(o)
    assert(not geo.points[1].visitedAt and not geo.points[2].visitedAt,'proposition abandonnée non visitée')
    assert(ns.Waypoint(o,at(-5),101.5)==a,'A toujours disponible')
    assert(ns.Waypoint(o,aw,102)==b,'visite effective et prochain candidat')
    assert(geo.points[1].visitedAt==102 and not geo.points[2].visitedAt)
    assert(ns.Waypoint(o,bw,103)==a,'cycle après visites réelles')
    assert(calls==0)
    print('GUIDAGE FLEXIBLE OK')
end

function testFlexibleTrace()
    send('PLAYER_LOGIN')
    local a={uiMapId=1411,frame='era',x=45,y=69}
    local b={uiMapId=1411,frame='era',x=46.2,y=69}
    local o={id='flex-path',questId=788,kind='objective',index=1,point=a,spawns={a,b},label='Sangliers'}
    ns.route.groups[ns.state.cursor].objectives={o};ns.rows={[o.id]={count=0,need=10}}
    ns.aim=o
    local aw,bw=ns.World(a),ns.World(b)
    local mid={c=aw.c,map=aw.map,x=(aw.x+bw.x)/2,y=(aw.y+bw.y)/2}
    local d=ns.Distance(aw,bw)
    local function at(delta)return {c=aw.c,map=aw.map,x=mid.x+(bw.x-aw.x)*delta/d,y=mid.y+(bw.y-aw.y)*delta/d} end
    pos=at(-10);ns.Position=function()return pos end
    Minimap:SetSize(200,200)
    C_Minimap={GetViewRadius=function()return 100 end}
    local function markerAt(target)
        local pin=Minimap.textures[1]
        local anchor=pin.anchors[1]
        return #Minimap.textures==1 and pin.shown and math.abs(anchor[4]-(100+pos.y-target.y))<1e-6
            and math.abs(anchor[5]-(-100+target.x-pos.x))<1e-6
    end
    ns.NavTick(100);local first=destinations[#destinations]
    assert(first.to.y==aw.y and markerAt(aw))
    pos=at(5);ns.NavTick(101);local second=destinations[#destinations]
    assert(second~=first and second.to.y==bw.y,'nouvelle demande Nav sans atteindre A')
    assert(markerAt(bw),'le repère passe de A à B sans visite')
    first.callback({{x=pos.x,y=pos.y},{x=aw.x,y=aw.y}})
    ns.NavTick(101.25)
    assert(ns.arrow.label.text:find('Direction estimée',1,true),'rappel obsolète ignoré')
    second.callback({{x=pos.x,y=pos.y},{x=bw.x,y=bw.y}})
    ns.NavTick(101.5)
    assert(ns.arrow.label.text:find('Chemin',1,true))
    assert(markerAt(bw),'le tracé ne remplace pas la destination')
    local mark
    for _,f in ipairs(widgets) do if rawget(f,'entry') and f.shown and f.entry.selected then mark=f end end
    assert(mark and math.abs(mark.entry.x-.462)<.00001,'repère sélectionné suit la nouvelle destination')
    assert(not ns.ObjectiveGeometry(o).points[1].visitedAt and ns.rows[o.id].count==0 and calls==0)
    print('TRACE ET REPERE SYNCHRONISES OK')
end

function testMapLifecycle()
    -- Route sérialisée avec identifiants de générateur, carte chargée après le login.
    local id=750
    local function pin()
        for _,f in ipairs(widgets) do
            if rawget(f,"entry") and f.shown and f.entry.selected then return f end
        end
    end
    local canvas=widget()
    canvas:SetSize(1024,680)
    function canvas:GetFrameLevel() return 150 end
    function WorldMapFrame:GetPinFrameLevelsManager()
        return {GetValidFrameLevel=function()return 110 end}
    end
    mapShown=false
    mapId=1412
    C_Map.GetBestMapForUnit=function()return mapId end
    C_Map.OpenWorldMap=function(which) assert(which==1412);mapShown=true end
    pos=ns.World({uiMapId=1412,frame="forever",x=42.2,y=86.3})
    active[id]={{text="Peau de puma",finished=false,numFulfilled=1,numRequired=4}}
    send("PLAYER_LOGIN");tick()
    assert(not pin())
    local _,handle=windowWidgets()
    handle.parent.map.scripts.OnClick()
    WorldMapFrame.GetCanvas=false
    WorldMapFrame.ScrollContainer={Child=canvas}
    tick()
    local f=assert(pin(),"pas de repère après ouverture")
    assert(f.parent==canvas and f.level>150 and f.letter.text=="W")
    local quest=f.entry.quests[1]
    assert(quest.title=="La chasse continue" and quest.lines[1]=="Peau de puma  1/4")
    assert(math.abs(f.entry.x-.421)<1e-6 and math.abs(f.entry.y-.8658)<1e-6)
    SlashCmdList.WOWROAD("");tick();assert(pin() and not ns.arrow.shown)
    for _,command in ipairs({"vendeur","métier"}) do
        SlashCmdList.WOWROAD(command);tick();assert(not pin() and ns.state.detour)
        SlashCmdList.WOWROAD("reprise");tick();assert(pin() and not ns.state.detour)
    end
    SlashCmdList.WOWROAD("etat");SlashCmdList.WOWROAD("zone")
    C_QuestLog.GetNumQuestObjectives=function()return 2 end
    active[id][1].finished=true
    send("QUEST_LOG_UPDATE");tick()
    assert(ns.state.cursor==1 and ns.obs.quests[id].objectivesPartial)
    C_QuestLog.GetNumQuestObjectives=nil
    C_QuestLog.ReadyForTurnIn=function()return false end
    C_QuestLog.IsComplete=function(k)return k==id end
    send("QUEST_LOG_UPDATE");tick()
    assert(ns.state.cursor==2 and not pin())
    send("QUEST_TURNED_IN",750);tick()
    assert(ns.state.cursor==3 and not pin())
    active[755]={}
    C_QuestLog.GetNextWaypoint=function(k)assert(k==755);return 1412,.4254,.9013 end
    send("QUEST_ACCEPTED",1,755);tick()
    assert(pin() and ns.state.cursor==3 and pin().entry.quests[1].id==755)
    C_QuestLog.GetNextWaypoint=nil
    C_QuestLog.GetQuestsOnMap=function()return {{questID=755,x=.43,y=.89,isQuestStart=false,inProgress=true}} end
    tick();assert(math.abs(pin().entry.x-.43)<1e-6)
    SlashCmdList.WOWROAD("")
    handle.parent.buttons[1].scripts.OnClick(nil,"RightButton");tick()
    assert(ns.state.cursor==4 and not pin())
    SlashCmdList.WOWROAD("repartir confirmer");tick()
    assert(ns.state.cursor==3 and pin() and not next(ns.state.manual) and calls==0)
    print("CYCLE CARTE ET SERVICES OK")
end

function testPublishedMap()
    local step=ns.route.groups[1].objectives[1]
    if not step.point or not step.questId then return end
    mapId=step.point.uiMapId
    C_Map.GetBestMapForUnit=function()return mapId end
    pos=ns.World(step.point)
    send("PLAYER_ENTERING_WORLD");tick()
    for _,f in ipairs(widgets) do
        if rawget(f,"entry") and f.shown then
            for _,q in ipairs(f.entry.quests) do
                if q.id==step.questId then print("REPERE DE ROUTE PUBLIEE OK",mapId,q.id);return end
            end
        end
    end
    error("Premier repère absent")
end

function testEquipment()
    send("PLAYER_LOGIN")
    local equipped="item:1"
    local power={["item:1"]=2,["item:2"]=12,["item:3"]=1}
    GetInventoryItemLink=function(_,slot) if slot==5 then return equipped end end
    C_Container.GetContainerNumSlots=function(bag)return bag==0 and 1 or 0 end
    C_Container.GetContainerItemLink=function()return "item:2" end
    C_Item.GetItemStats=function(link)return {ITEM_MOD_STRENGTH_SHORT=power[link]} end
    C_Item.GetItemInfo=function(link)
        if link=="item:247846" then return link,link,1,1,1,"Consommable","",1,"",nil,0,0,0 end
        return link,link,2,1,1,"Armure","Cuir",1,"INVTYPE_CHEST",nil,link=="item:3" and 20 or 10,4,2
    end
    local choices={"item:3","item:2"}
    local quantities={1,1}
    GetNumQuestChoices=function()return #choices end
    GetQuestItemLink=function(_,i)return choices[i] end
    GetQuestItemInfo=function(_,i)return choices[i],nil,quantities[i],nil,nil,tonumber(choices[i]:match("%d+")) end
    GetQuestID=function()return 0 end
    local first,second=widget(),widget()
    for i,b in ipairs({first,second}) do
        b.type="choice";b.objectType="item";b.GetID=function()return i end
        b.IsShown=function()return true end
    end
    QuestInfoRewardsFrame={RewardButtons={first,second},IsShown=function()return true end}
    local bag=widget()
    bag.GetID=function()return 1 end
    bag.GetBagID=function()return 0 end
    local container={EnumerateValidItems=function()return ipairs({bag}) end,IsShown=function()return true end,UpdateItems=function()end}
    ContainerFrameContainer={ContainerFrames={container}}
    hooksecurefunc=function(obj,key,fn)
        local previous=obj[key]
        obj[key]=function(...)previous(...);fn(...)end
    end
    local function hasMark(button,texture)
        for _,marker in ipairs(rawget(button,"textures") or {}) do
            if marker.shown and marker.texture:find(texture,1,true) then return true end
        end
        return false
    end
    send("BAG_UPDATE_DELAYED");tick()
    assert(hasMark(bag,"qol-upgrade.tga"))
    send("QUEST_COMPLETE");tick()
    assert(ns.RewardChoice()==2,"recommandation d'amélioration")
    do
        assert(hasMark(second,"disc-16.tga") and hasMark(second,"qol-upgrade.tga"))
        assert(not hasMark(first,"disc-16.tga"))
    end
    equipped="item:2"
    send("PLAYER_EQUIPMENT_CHANGED",5);tick()
    assert(not hasMark(bag,"qol-upgrade.tga"))
    local best,_,why=ns.RewardChoice()
    assert(best==1 and why=="prix de revente")
    do
        assert(hasMark(first,"disc-16.tga") and not hasMark(second,"qol-upgrade.tga"))
        quantities[2]=3
        send("QUEST_COMPLETE");tick()
        assert(ns.RewardChoice()==2,"valeur de revente de la pile")
        quantities[2]=1
        choices[2]="item:4"
        local knownInfo=C_Item.GetItemInfo
        C_Item.GetItemInfo=function(link)if link~="item:4" then return knownInfo(link) end end
        send("QUEST_COMPLETE");tick()
        assert(not ns.RewardChoice() and not hasMark(first,"disc-16.tga"),"choix suspendu durant le chargement")
        C_Item.GetItemInfo=knownInfo
        power["item:4"]=20
        send("GET_ITEM_INFO_RECEIVED",4);tick()
        assert(ns.RewardChoice()==2 and hasMark(second,"disc-16.tga"))
    end

    send("QUEST_FINISHED");tick()
    assert(not hasMark(second,"disc-16.tga") and calls==0)
    print("CONSEILS OK")
end

function observeContext()
    GetBindLocation=function()return "Village" end
    stock[6948]=1
    UnitExists=function(unit)return unit=="pet" end
    UnitCreatureFamily=function()return "Loup" end
    Enum={SpellBookSpellBank={Pet=2},FlightPathState={Current=1,Reachable=2,Unreachable=3}}
    C_SpellBook={HasPetSpells=function()return 1 end,GetSpellBookItemInfo=function()return {spellID=123} end}
    C_SpecializationInfo={GetSpecialization=function()return 1 end,GetSpecializationInfo=function()return 11,"Test" end}
    C_ClassTalents={GetActiveConfigID=function()return 9 end}
    C_Traits={GetConfigInfo=function()return {treeIDs={12}} end,GetTreeNodes=function()return {13} end,
        GetNodeInfo=function()return {activeRank=2,activeEntry={entryID=14}} end}
    GetTaxiMapID=function()return 1411 end
    C_TaxiMap={GetAllTaxiNodes=function()return {
        {nodeID=15,state=1,isMapLayerTransition=false},{nodeID=16,state=2,isMapLayerTransition=false},
        {nodeID=17,state=3,isMapLayerTransition=false}}end}
    send("TAXIMAP_OPENED")
    C_TaxiMap=nil
    local trade=C_TradeSkillUI
    trade.GetBaseProfessionInfo=function()return {professionID=197}end
    trade.GetFilteredRecipeIDs=function()return {100}end
    trade.GetRecipeInfo=function()return {learned=true,canSkillUp=true}end
    trade.GetRecipeSchematic=function()return {reagentSlotSchematics={
        {slotIndex=1,quantityRequired=3,reagents={{itemID=2589}}}}} end
    send("TRADE_SKILL_SHOW")
    trade.GetRecipeSchematic=nil
    send("TRADE_SKILL_LIST_UPDATE")
    trade.IsTradeSkillLinked=function()return true end
    trade.GetFilteredRecipeIDs=function()return {101}end
    send("TRADE_SKILL_LIST_UPDATE")
    trade.GetFilteredRecipeIDs=nil
end

function checkContext()
    local s=WoWRoadCharacterReport.sections
    assert(s.pet.data.spells[1].spellId==123 and s.talents.data.learned[1].rank==2)
    assert(s.hearthstone.data.ordinaryCount==1)
    assert(s.flightPaths.retained and s.flightPaths.data.knownByNode[16] and not s.flightPaths.data.knownByNode[17])
    local list=s.recipes.data.byProfession[197].learned
    assert(s.recipes.retained and #list==1 and list[1].recipeId==100 and list[1].reagentsRetained)
    assert(list[1].reagents[1].options[1].itemId==2589 and calls==0)
end

function testDynamicWalk()
    send('PLAYER_LOGIN')
    local point={uiMapId=1411,frame='era',x=45,y=69}
    local goal=ns.World(point)
    local function at(d,side,z)
        return {x=goal.x-120+d,y=goal.y+(side or 0),z=z or 1,c=goal.c,map=1411}
    end
    local angle
    ns.Position=function() return pos end
    ns.arrow.tex.SetRotation=function(_,v) angle=v end
    ns.aim={id='walk',kind='arrive',point=point}
    local function tick(time,d,side,z)
        pos=at(d,side,z); ns.NavTick(time); return #destinations
    end
    local first=tick(0,0)
    destinations[first].callback({at(0),at(15),at(60),at(120)})
    assert(tick(.25,0)==first)
    assert(tick(2,30)==first and math.abs(angle)<.001,'ne pas rebrousser chemin vers le point dépassé')
    assert(tick(10,48)==first and math.abs(angle)<.001,'progression sans recalcul après 45 yards')
    assert(tick(11,54,22)==first and tick(11.25,54,0)==first,'écart bref')
    assert(tick(12,65,21)==first and tick(12.5,65,21)==first,'temporisation')
    assert(tick(12.75,65,21)==first+1,'écart persistant')
    assert(tick(13,66,21)==first+1,'une seule demande en vol')
    destinations[first+1].callback({at(65,21),at(100,21),at(120)})
    assert(tick(14,71,75)==first+1,'délai de quatre secondes')
    assert(tick(16.75,71,75)==first+2,'recalcul si écart majeur')
    local obsolete=destinations[first+2]
    ns.aim={id='other',kind='arrive',point=point}
    assert(tick(17,0)==first+3,'changement de destination immédiat')
    obsolete.callback({at(71,75),at(120)})
    tick(17.25,0)
    assert(ns.arrow.label.text:find('Direction estimée',1,true))
    destinations[first+3].callback({at(0),at(0,30),at(40,30,30),at(40,0,30),at(120,0,30)})
    tick(17.5,40)
    assert(math.abs(angle)>1,'ne pas rejoindre un étage supérieur')
    assert(tick(21,40)==first+4,'réévaluer un étage incompatible')
    assert(calls==0)
    print('REPRISE DYNAMIQUE OK')
end
