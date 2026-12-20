-- Tout l'état est synthétique. Le banc client de J4 piège les commandes du jeu.
local S,cas=...
local profile=S.route.profile
UnitRace=function()return "Test",profile.race or "Tauren" end
UnitClass=function()return "Test",profile.playerClass or "HUNTER" end
UnitFactionGroup=function()return profile.faction or "Horde" end
lvl=4
local pos=S.World({uiMapId=1412,frame="forever",x=43.89,y=76.66})
if not pos then pos={x=-530,y=-4200,c=1,map=1411} end
UnitPosition=function()return pos.x,pos.y,pos.z,pos.c end
C_Map.GetBestMapForUnit=function()return pos.map end
WorldMapFrame.GetMapID=function()return pos.map end
local gold=18
GetMoney=function()return gold end
local ready={}
C_QuestLog.ReadyForTurnIn=function(id)return ready[id] or false end
local function sync(event,...)
    send(event or "QUEST_LOG_UPDATE",...)
    tick()
    assert(calls==0)
end
local function login()
    send("PLAYER_LOGIN")
    tick()
    assert(S.state and S.obs and WoWRoadCharacterReport)
    local _,r,c=J53window()
    return r.parent,c.parent
end
local function press(button,mouse)
    assert(button:IsShown())
    button.scripts.OnClick(button,mouse or "LeftButton")
    tick()
end
local function text(panel,index)
    return panel.buttons[index].txt.text
end
local function pin(id)
    for _,f in ipairs(J53widgets) do
        if rawget(f,"entry") and f:IsShown() then
            for _,q in ipairs(f.entry.quests) do
                if q.id==id then return f.entry end
            end
        end
    end
end
local function line(n,max)
    return {text="Novices vaincus",numFulfilled=n,numRequired=max,finished=n==max}
end
local function aim(id)
    assert(S.aim and S.aim.id==id,"destination attendue "..id)
end
local function hand()
    history[700]=true
    sync("QUEST_TURNED_IN",700)
    assert(S.state.cursor==2)
    aim("antur")
end
local function novice()
    active[1656]={}
    active[99108]={line(0,3)}
    sync("QUEST_ACCEPTED",1,1656)
    assert(S.state.cursor==3)
    aim("nov")
end
local function matchAntur(id)
    local w=assert(pin(1656),"W d'Antur absent")
    assert(w.selected and math.abs(w.x-.3916)<1e-6 and math.abs(w.y-.8124)<1e-6)
    local dest=S.World(S.byId[id].point)
    local asked=J53jobs[#J53jobs].to
    assert(math.abs(asked.x-dest.x)<.001 and math.abs(asked.y-dest.y)<.001)
end
if cas=="visite" then
    login()
    assert(S.state.cursor==2 and #S.opportunities==1 and S.opportunities[1].id=="near")
    assert(not S.aim or S.aim.id~="near")
    lvl=3;sync()
    assert(#S.opportunities==0 and S.state.cursor==2)
    lvl=4;pos.y=pos.y+400;sync()
    assert(#S.opportunities==0 and S.state.cursor==2)
elseif cas=="lectureV1" then
    local panel=login()
    hand();novice()
    active[99108]={line(3,3)};active[99411]={line(0,1)}
    sync();assert(S.state.cursor==4 and not S.state.manual.meat)
    stock[287505]=1;sync("BAG_UPDATE_DELAYED")
    assert(S.state.cursor==4)
    press(panel.buttons[1],"RightButton")
    assert(S.state.cursor==5 and S.state.manual.meat)
    active[99411]={line(1,1)};sync()
    assert(S.state.cursor==6)
    history[99411]=true;sync()
    assert(S.state.cursor==7 and not S.aim)
elseif cas=="acquisitions" or cas=="annexes" or cas=="manuel" then
    -- Same object, separate proofs. No active quest for the side delivery.
    stock[12]=cas=="annexes" and 2 or 1
    local panel=login()
    assert(S.state.cursor==1 and not S.Evaluate(S.byId.normal,S.obs))
    assert(S.obs.items[12]==stock[12] and S.byId.get.acquisition and not S.byId.useItem.acquisition)
    if cas~="manuel" then
        if stock[12]==1 then
            assert(not S.state.acquired.get)
            stock[12]=2;sync("BAG_UPDATE_DELAYED")
        end
        assert(S.state.acquired.get and not S.rows.find.done and not S.state.history[301])
    end
    -- No observed acceptance. The item cannot stand in for it.
    assert(text(panel,1):find("Clic droit"))
    press(panel.buttons[1],"RightButton")
    assert(S.state.manual.find and not S.state.manual.normal and S.state.cursor==1)
    active[302]={line(1,2)}
    sync()
    if cas=="manuel" then
        assert(S.state.cursor==2)
        press(panel.buttons[1],"RightButton")
        assert(S.state.manual.get and not S.state.manual.give)
    end
    assert(S.state.cursor==3 and not S.rows.give.done and not S.rows.give.locked)
    if cas~="manuel" then assert(S.state.acquired.get and S.state.acquired.collect) end
    stock[12]=0;S.Open(WoWRoadCharacter);sync("BAG_UPDATE_DELAYED")
    assert(S.Evaluate(S.byId.get,S.obs) and not S.rows.give.done)
    if cas=="manuel" then
        assert(not S.rows.collect.done)
        press(panel.buttons[2],"RightButton")
        assert(not S.state.manual.collect)
        active[302][1]=line(1,3)
        stock[12]=2;sync("BAG_UPDATE_DELAYED")
        assert(not S.state.acquired.collect and S.rows.collect.done==nil)
        stock[12]=0
        active[302][1]={text="Objet",numFulfilled=2,numRequired=2,finished=false}
        sync()
        assert(S.rows.collect.done)
    end
    assert(S.state.cursor==3 and not S.state.history[301])
    if cas=="annexes" then
        history[301]=true;sync("QUEST_TURNED_IN",301)
    else
        press(panel.buttons[1],"RightButton")
        assert(not S.state.history[301] and S.state.manual.give)
    end
    active[303]={line(0,1)}
    stock[12]=2;sync("BAG_UPDATE_DELAYED")
    assert(S.state.cursor==4 and not S.rows.useItem.done)
    press(panel.buttons[1],"RightButton")
    assert(S.state.cursor==4 and not S.state.manual.useItem)
    active[303]={line(1,1)};sync()
    assert(S.state.cursor==5)
elseif cas=="candidate" then
    -- Le banc fournit seulement les preuves principales, sans accepter aucune
    -- proposition facultative. Ce parcours teste le lecteur et ses verrous.
    -- Il ne simule ni les offres réelles ni les gains d'expérience.
    lvl=profile.level or 1
    local panel=login()
    assert(S.route.schema=="wowroad.route/1")
    local n=0
    while S.route.groups[S.state.cursor] do
        local g=S.route.groups[S.state.cursor]
        local step,i
        for index,o in ipairs(g.objectives) do
            local row=S.rows[o.id]
            if not row.done and not row.locked then step,i=o,index;break end
        end
        assert(step,"groupe verrouillé "..g.id)
        local k,q=step.kind,step.questId
        if step.point then pos=assert(S.World(step.point)) end
        if k=="accept" then
            lvl=math.max(lvl,step.minLevel)
            active[q]={}
        elseif k=="turnin" then
            active[q]=nil;history[q]=true
        elseif k=="objective" then
            local rows=active[q] or {}
            for j=#rows+1,step.index do rows[j]=line(0,1) end
            rows[step.index]=line(step.quantity or 1,step.quantity or 1)
            active[q]=rows
        elseif k=="manual" and step.watch=="bag" then stock[step.item]=step.quantity
        elseif k=="manual" then press(panel.buttons[i],"RightButton")
        elseif k=="level" then lvl=math.max(lvl,step.quantity)
        else assert(k=="arrive",k) end
        sync()
        n=n+1
        assert(n<10000 and S.Evaluate(step,S.obs),"action non validée "..step.id)
    end
    assert(S.state.cursor==#S.route.groups+1 and not S.aim and not S.state.detour)
elseif cas=="ancienne" then
    assert(S.route.revision==3 and S.route.groups[12].id=="g012")
    local previous={cursor=12,selected="p1656",groups={g011="done"},manual={m1=true},
        history={[747]=true},events={},pending={g010c1=true},craft=true,
        detour={id="g010c1",label="Détour test",craft=true,point=S.byId.g010c1.point}}
    WoWRoadCharacter.routes={[S.route.id.."/3"]=previous}
    local panel=login()
    assert(S.state==previous and previous.detour and not pin(1656))
    press(panel.buttons[1])
    assert(not previous.detour and previous.cursor==12 and previous.history[747] and previous.manual.m1)
    matchAntur("p1656")
elseif cas=="continuité" then
    local panel,craft=login()
    press(craft.buttons[1])
    assert(S.state.detour and not pin(700))
    hand()
    assert(not S.state.detour and S.Pending(S.byId.learn))
    matchAntur("antur")
    press(craft.buttons[1])
    assert(S.state.detour and not pin(1656))
    press(panel.buttons[1])
    assert(not S.state.detour)
    matchAntur("antur")
    press(craft.buttons[1])
    skills[356]=1
    sync("SKILL_LINES_CHANGED")
    assert(not S.state.detour and not S.Pending(S.byId.fish))
    SlashCmdList.WOWROAD("vendeur")
    assert(S.state.detour)
    press(panel.buttons[1])
    assert(not S.state.detour)
    matchAntur("antur")
elseif cas=="sacs" then
    stock[2318]=5
    local panel,craft=login()
    for _,i in ipairs({2,3,4})do press(craft.buttons[i]);assert(not S.state.detour) end
    local function eval(id)return S.Evaluate(S.byId[id],S.obs)end
    assert(not eval("price") and not eval("gather"))
    gold=20;sync("PLAYER_MONEY");assert(eval("price"))
    gold=10;stock[7005]=1;stock[2318]=8;sync("BAG_UPDATE_DELAYED")
    assert(eval("price") and select(2,eval("gather"))==3)
    stock[2318]=2;stock[2304]=2;known[3275]=true
    sync("BAG_UPDATE_DELAYED")
    assert(eval("stock") and eval("kit") and eval("train") and not eval("gather"))
    hand()
    stock[2318]=3;stock[2304]=0;stock[7005]=2;gold=0
    sync("BAG_UPDATE_DELAYED")
    assert(eval("gather") and eval("price") and eval("kit") and not eval("stock"))
    assert(S.Pending(S.byId.stock) and not S.Pending(S.byId.gather))
    stock[2318]=0;stock[7005]=0;sync("BAG_UPDATE_DELAYED")
    assert(eval("gather") and eval("buy") and eval("price"))
elseif cas=="quêtes" then
    local panel=login()
    assert(not S.Pending(S.byId.offer) and not S.Pending(S.byId.credit))
    skills[393]=1;sync("SKILL_LINES_CHANGED");assert(S.Pending(S.byId.offer))
    known[44]=true;sync("SPELLS_CHANGED");assert(not S.Pending(S.byId.offer))
    known[44]=false;active[900]={line(1,20)};sync("QUEST_ACCEPTED",1,900)
    assert(S.Pending(S.byId.credit) and not S.Pending(S.byId.hand))
    hand()
    assert(#S.opportunities==0)
    lvl=5;sync("PLAYER_LEVEL_UP",5)
    assert(#S.opportunities==1 and S.opportunities[1].id=="map")
    assert(text(panel,2):find("Facultatif") and pin(781))
    C_QuestLog.GetMaxNumQuestsCanAccept=function()return 1 end
    sync();assert(#S.opportunities==0)
    active[781]={};skills[393]=20;sync()
    assert(not S.Pending(S.byId.credit) and not S.Pending(S.byId.hand))
    ready[900]=true;sync()
    assert(S.Pending(S.byId.hand))
    novice()
    assert(#S.opportunities==1 and S.opportunities[1].id=="plans" and text(panel,2):find("Facultatif"))
    active[781]=nil;active[900]=nil;ready[900]=nil;known[44]=true;sync()
    assert(#S.opportunities==0 and not S.Pending(S.byId.credit) and not S.Pending(S.byId.hand))
    local function visible(id)
        for _,o in ipairs(S.craftHere) do if o.id==id then return true end end
        return false
    end
    known[44]=false;sync("SPELLS_CHANGED")
    assert(not S.Pending(S.byId.offer)) -- journal encore plein
    C_QuestLog.GetMaxNumQuestsCanAccept=function()return 20 end
    sync()
    assert(S.Pending(S.byId.offer) and not visible("offer"))
    pos=S.World(S.byId.offer.point);tick()
    assert(visible("offer"))
    pos=S.World(S.byId.nov.point);tick()
    assert(not visible("offer"))
    active[99108]={line(3,3)};sync()
    assert(S.state.cursor==4 and not next(S.state.manual))
elseif cas=="compteurs" then
    local panel=login()
    hand();novice()
    for n=0,2 do
        active[99108]={line(n,3)};sync()
        assert(S.state.cursor==3 and text(panel,1):find(n.."/3",1,true))
    end
    active[99108][1].text="Novices vaincus 2/3";sync()
    local _,repeats=text(panel,1):gsub("2/3","")
    assert(repeats==1)
    C_QuestLog.GetNumQuestObjectives=function()return 2 end;sync()
    assert(S.state.cursor==3 and text(panel,1):find("?/3",1,true))
    C_QuestLog.GetNumQuestObjectives=nil
    active[99108]={line(3,3)};active[99411]={line(0,1)}
    sync();assert(S.state.cursor==4)
    stock[287505]=1;sync("BAG_UPDATE_DELAYED")
    assert(S.state.cursor==5 and not S.rows.kyle.locked)
    stock[287505]=0;active[99411]={line(1,1)};sync()
    assert(S.state.cursor==6 and not S.rows["end"].locked)
    history[99411]=true;sync()
    assert(S.state.cursor==7 and not S.aim)
    local bag={id="converted",kind="manual",watch="bag",questId=888,item=4702,quantity=5,index=1,includeCredit=true}
    local obs={items={[4702]=3},quests={[888]={rows={{count=2,need=5}}}}}
    assert(S.Evaluate(bag,obs))
    obs.quests[888].rows={{count=2,need=10}}
    assert(S.Evaluate(bag,obs)==nil)
elseif cas=="vie" then
    local panel,craft=login()
    press(craft.buttons[1])
    local detour=S.state.detour
    local ghost,dead=false,true
    UnitIsGhost=function()return ghost end
    UnitIsDeadOrGhost=function()return dead or ghost end
    sync("PLAYER_DEAD")
    assert(S.dead and not S.arrow:IsShown() and S.state.cursor==1)
    SlashCmdList.WOWROAD("repartir confirmer")
    SlashCmdList.WOWROAD("reprise")
    SlashCmdList.WOWROAD("ignorer confirmer")
    assert(S.state.detour==detour and S.state.cursor==1)
    ghost=true;dead=false;sync("PLAYER_ALIVE")
    assert(S.dead and not S.arrow:IsShown())
    C_DeathInfo={GetCorpseMapPosition=function()return {x=.39,y=.81} end}
    tick()
    assert(S.corpse and S.arrow:IsShown() and S.arrow.label.text:find("Corps"))
    assert(S.state.detour==detour and S.state.cursor==1 and not pin(700))
    local target=S.World(S.corpse.point)
    assert(math.abs(J53jobs[#J53jobs].to.x-target.x)<.001)
    C_DeathInfo.GetCorpseMapPosition=function()return {x=0,y=0} end
    tick()
    assert(not S.arrow:IsShown())
    ghost=false;sync("PLAYER_UNGHOST")
    assert(not S.dead and S.state.detour==detour and S.state.cursor==1)
    aim("learn")
    press(panel.buttons[1]);aim("exit")
elseif cas=="reconnexion" then
    stock[2318]=5
    local panel,craft=login()
    stock[2318]=7;sync("BAG_UPDATE_DELAYED")
    press(craft.buttons[1])
    local state=S.state
    assert(state.collected.gather.count==2)
    send("PLAYER_LEAVING_WORLD")
    stock[2318]=0;send("BAG_UPDATE_DELAYED");tick()
    stock[2318]=8;S.Open(WoWRoadCharacter)
    sync("PLAYER_ENTERING_WORLD")
    assert(S.state==state and state.detour and state.cursor==1 and state.collected.gather.count==2)
    assert(state.collected.gather.partial)
    stock[2318]=10;sync("BAG_UPDATE_DELAYED")
    assert(state.collected.gather.count==4)
    press(panel.buttons[1]);aim("exit")
elseif cas=="journal" then
    active[99108]={line(2,3)}
    active[1656]={line(1,1)}
    login()
    active[1656]=nil
    send("PLAYER_LEAVING_WORLD")
    local q=WoWRoadCharacterReport.sections.quests.data
    assert(q.activeStatus=="partial" and q.activeTotal==nil and q.active[1].questId==99108)
    assert(q.activeCause=="partial-membership-during-exit" and #q.lastCompleteActive.data==2)
    active[99108]=nil
    send("PLAYER_LOGOUT")
    q=WoWRoadCharacterReport.sections.quests.data
    assert(q.activeStatus=="unavailable" and not q.active and not q.activeTotal)
    assert(#q.lastCompleteActive.data==2)
elseif cas=="réserve" then
    stock[2318]=3
    login()
    local getItem=C_Item.GetItemCount
    C_Item.GetItemCount=nil
    sync("BAG_UPDATE_DELAYED")
    assert(S.state.collected.gather.partial)
    C_Item.GetItemCount=getItem
    stock[2318]=8
    sync("BAG_UPDATE_DELAYED")
    assert(select(2,S.Evaluate(S.byId.gather,S.obs))==0)
    stock[2318]=9
    sync("BAG_UPDATE_DELAYED")
    assert(select(2,S.Evaluate(S.byId.gather,S.obs))==1)
elseif cas=="sortie" or cas=="zéros" then
    local empty=false
    local xp,max=150,2800
    UnitXP=function()return xp end;UnitXPMax=function()return max end
    C_Container.GetContainerNumSlots=function(bag)return bag==0 and 1 or 0 end
    C_Container.GetContainerItemInfo=function()if not empty then return {itemID=2318,stackCount=17} end end
    GetProfessions=function()if not empty then return 1 end end
    GetProfessionInfo=function()return "Dépeçage",nil,20,75,nil,nil,393 end
    GetInventoryItemID=function(_,slot)if not empty and slot==1 then return 525 end end
    active[99108]={line(2,3)}
    login();sync("PLAYER_XP_UPDATE")
    local captured=WoWRoadCharacterReport.sections.bags.dataCapturedAt
    empty=true;gold=0;xp=0
    if cas=="zéros" then
        sync("PLAYER_MONEY")
        local s=WoWRoadCharacterReport.sections
        assert(s.money.status=="ok" and s.money.data.copper==0 and s.identity.data.xp==0)
        assert(s.bags.status=="ok" and #s.bags.data==0)
    else
        max=0;active[99108]={}
        send("QUEST_TURNED_IN",788)
        t=t+2;send("PLAYER_LEAVING_WORLD")
        t=t+2;send("PLAYER_LOGOUT")
        local s=WoWRoadCharacterReport.sections
        assert(s.identity.status=="partial" and s.identity.data.xp==150 and s.identity.data.lastKnownXP.capturedAt==captured)
        for _,k in ipairs({"professions","equipment","money","bags"}) do
            assert(s[k].readStatus=="unavailable" and s[k].lastComplete.dataCapturedAt==captured,k)
            assert(s[k].status=="ok" and s[k].source=="session-snapshot" and s[k].dataCapturedAt==captured,k)
        end
        assert(s.bags.lastComplete.data[1].count==17 and s.money.lastComplete.data.copper==18)
        local q=s.quests.data
        assert(q.observedTurnIns[788] and q.activeStatus=="partial" and q.active[1].questId==99108)
        assert(q.active[1].objectivesPartial and q.active[1].readyForTurnIn==nil)
        assert(q.lastCompleteActive.data[1].objectives[1].fulfilled==2)
    end
else error(cas) end
