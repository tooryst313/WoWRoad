-- Tout l'état est synthétique. Le client simulé piège les commandes du jeu.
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
if cas=="ramassage" then
    active[700]={}
    C_QuestLog.GetMaxNumQuestsCanAccept=function()return 1 end
    local panel=login()
    local st=S.state
    assert(S.obs.journalFree==0 and #S.opportunities==2 and st.cursor==1)
    assert(not S.watchOffers and not S.OffersChanged())
    assert(text(panel,2):find("Facultatif · livre",1,true) and text(panel,2):find("0/1",1,true))
    local color=panel.buttons[2].txt.textColor
    assert(color[3]>color[2] and color[2]>color[1])
    assert(text(panel,3):find("pendentif") and not text(panel,3):find("Clic pour guider",1,true))
    aim("exit")
    press(panel.buttons[3])
    aim("exit")
    press(panel.buttons[2])
    aim("livre")
    assert(pin(79949).selected and not pin(635))
    local destination=S.World(S.byId.livre.point)
    local asked=J53jobs[#J53jobs].to
    assert(math.abs(asked.x-destination.x)<.001 and math.abs(asked.y-destination.y)<.001)
    stock[215816]=1
    sync("BAG_UPDATE_DELAYED")
    aim("exit")
    assert(st.cursor==1 and not pin(79949) and S.obs.items[215816]==1)
    assert(#S.opportunities==1 and S.opportunities[1].id=="pendentif")
    assert(not st.acquired.livre and not st.history[79949] and not st.manual.livre)
    press(panel.buttons[2],"RightButton")
    assert(st.expired.pendentif and not st.history[635] and not st.manual.pendentif)
    assert(#S.opportunities==0 and st.cursor==1)
    stock[215816]=0
    sync("BAG_UPDATE_DELAYED")
    assert(#S.opportunities==1 and S.opportunities[1].id=="livre")
    press(panel.buttons[2])
    press(panel.buttons[2],"RightButton")
    aim("exit")
    assert(st.expired.livre and #S.opportunities==0 and not st.manual.livre)
elseif cas=="ramassage-groupe" then
    active[635]={}
    stock[215816]=1
    local panel=login()
    assert(#S.opportunities==0)
    active[635]=nil
    history[635]=true
    stock[215816]=0
    sync("QUEST_TURNED_IN",635)
    assert(#S.opportunities==1 and S.opportunities[1].id=="livre")
    press(panel.buttons[2])
    aim("livre")
    hand()
    assert(not pin(79949) and not S.rows.livre and not S.state.history[79949])
    assert(not S.state.acquired.livre and not S.state.manual.livre)
elseif cas=="butin-actif" then
    active[635]={}
    active[79949]={}
    local panel=login()
    assert(#S.opportunities==1 and S.opportunities[1].id=="pendentif")
    assert(text(panel,2):find("0/1",1,true))
    stock[4614]=1
    sync("BAG_UPDATE_DELAYED")
    assert(#S.opportunities==0 and S.obs.items[4614]==1 and not S.state.history[635])
    stock[4614]=0
    sync("BAG_UPDATE_DELAYED")
    assert(#S.opportunities==1)
    active[635]=nil
    history[635]=true
    sync("QUEST_TURNED_IN",635)
    assert(#S.opportunities==0 and S.state.cursor==1)
    aim("exit")
elseif cas=="classe" then
    local panel=login()
    local violet="|cffc899ff"
    assert(text(panel,1):find(violet.."exit|r",1,true))
    assert(not text(panel,2):find(violet,1,true))
    assert(panel.title.text:find(violet,1,true))
    local entry=assert(pin(700))
    assert(#entry.quests==2)
    for _,q in ipairs(entry.quests) do
        assert((q.title:find(violet,1,true)~=nil)==(q.id==700))
    end
    press(panel.buttons[2])
    assert(not panel.title.text:find(violet,1,true))
    history[701]=true
    hand()
    assert(not text(panel,1):find(violet,1,true))
    novice()
    assert(text(panel,1):find(violet.."Novices vaincus|r",1,true))
    assert(S.obs.quests[99108].rows[1].text=="Novices vaincus")
elseif cas=="actions" then
    history[402],history[403],history[404]=true,true,true
    active[401]={line(0,10)}
    local panel=login()
    local st=S.state
    local function expect(index,id,title,tip)
        assert(st.cursor==index and S.aim==S.byId[id])
        assert(panel.title.text==index.."/8  "..title,panel.title.text)
        assert(panel.tip.text==tip,panel.tip.text)
    end
    expect(1,"caisses","caisses","Suite · caissesFin")
    local count=#st.events
    S.Paint();S.Paint()
    assert(st.cursor==1 and not next(st.groups) and #st.events==count and not next(st.manual))
    assert(not st.acquired.caisses and not st.groups.returns)
    active[401][1]=line(10,10);sync()
    expect(4,"caissesFin","caissesFin","Vérifie les caisses.")
    assert(st.groups.hunt=="done" and st.groups.read=="done" and st.groups.pass=="done")
    assert(not panel.buttons[1]:IsShown() and not panel.buttons[2]:IsShown())
    assert(panel.buttons[3]:IsShown() and text(panel,3):find("› caissesFin",1,true))
    assert(not st.groups.walk and not st.groups.covered and not next(st.manual))
    active[401]=nil;history[401]=true;sync("QUEST_TURNED_IN",401)
    expect(7,"premier","premier","Suite · observer")
    assert(st.groups.returns=="done" and st.groups.walk=="done" and st.groups.covered=="done")
    press(panel.buttons[2])
    expect(7,"second","second","Suite · observer")
    SlashCmdList.WOWROAD("vendeur")
    assert(st.cursor==7 and st.detour and S.aim==st.detour)
    assert(panel.title.text=="7/8  Détour · Test" and panel.tip.text=="Reprise · second")
    SlashCmdList.WOWROAD("reprise")
    expect(7,"second","second","Suite · observer")
    press(panel.buttons[3])
    expect(7,"bonus","Facultatif · bonus","Reprise · premier")
    active[408]={};active[405]={};sync()
    expect(7,"second","second","Suite · observer")
    active[406]={};sync()
    assert(st.cursor==8 and not S.aim and panel.title.text=="8/8  observer")
    assert(panel.tip.text=="Vérifie le journal." and not next(st.manual))
    press(panel.buttons[1],"RightButton")
    assert(st.cursor==9 and panel.title.text=="Parcours terminé")
elseif cas=="suite" then
    login()
    assert(not S.state.pending.extension and not S.state.pending.later)
    history[900]=true
    sync("QUEST_TURNED_IN",900)
    assert(S.state.pending.extension and not S.state.pending.later)
    hand()
    assert(S.state.pending.later)
    novice()
    assert(S.state.cursor==3 and S.state.pending.extension and S.state.pending.later)
elseif cas=="visite" then
    login()
    assert(S.state.cursor==2 and #S.opportunities==1 and S.opportunities[1].id=="near")
    assert(not S.aim or S.aim.id~="near")
    lvl=3;sync()
    assert(#S.opportunities==0 and S.state.cursor==2)
    lvl=4;pos.y=pos.y+400;sync()
    assert(#S.opportunities==0 and S.state.cursor==2)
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
elseif cas=="continuité" then
    local panel,craft=login()
    press(panel.buttons[2])
    assert(S.state.detour and not pin(700))
    hand()
    assert(not S.state.detour and S.Pending(S.byId.learn))
    matchAntur("antur")
    assert(text(craft,1):find("G1 · learn"))
    press(craft.buttons[1])
    assert(S.state.detour and not pin(1656))
    press(panel.buttons[1])
    assert(not S.state.detour)
    matchAntur("antur")
    press(panel.buttons[2])
    aim("fish")
    skills[356]=1
    sync("SKILL_LINES_CHANGED")
    assert(not S.state.detour and not S.Pending(S.byId.fish))
    SlashCmdList.WOWROAD("vendeur")
    assert(S.state.detour)
    press(panel.buttons[1])
    assert(not S.state.detour)
    matchAntur("antur")
elseif cas=="affichage" then
    local panel,craft=login()
    local st=S.state
    local function visible(box)
        local count=0
        for _,button in ipairs(box.buttons) do if button:IsShown() then count=count+1 end end
        return count
    end
    local function toggle(value)
        local obs=S.obs
        craft.check:SetChecked(value);press(craft.check)
        assert(st.craft==value and S.obs==obs)
    end
    assert(craft.check:GetChecked() and text(panel,2):find("Craft · older") and visible(craft)==0)
    press(panel.buttons[2],"RightButton")
    assert(not st.manual.older and not st.detour)
    press(panel.buttons[2]);aim("older")
    local detour=st.detour
    toggle(false)
    assert(st.detour==detour and visible(panel)==1 and visible(craft)==1 and text(craft,1):find("En cours · older"))
    press(panel.action);aim("exit")
    stock[2318]=6;sync("BAG_UPDATE_DELAYED");hand()
    assert(visible(panel)==1 and visible(craft)==5 and text(craft,1):find("En cours · current"))
    assert(text(craft,5):find("G1 · older") and text(craft,5):find("6/10"))
    press(craft.buttons[1]);aim("current")
    stock[2318]=12;sync("BAG_UPDATE_DELAYED")
    assert(st.collected.older.count==10 and st.collected.current.count==2)
    assert(visible(craft)==2 and text(craft,1):find("2/10") and #S.pendingRows==0)
    S.Open(WoWRoadCharacter);sync("PLAYER_ENTERING_WORLD")
    assert(not craft.check:GetChecked() and visible(panel)==1)
    toggle(true);aim("current")
    assert(visible(craft)==0 and visible(panel)==3 and text(panel,2):find("Craft · current"))
    known[7751]=true;stock[2318]=20;sync("BAG_UPDATE_DELAYED")
    assert(st.expired.pattern and not st.detour and visible(craft)==0 and visible(panel)==1)
    aim("antur")
elseif cas=="mortCraft" then
    local panel,craft=login()
    stock[2318]=6;sync("BAG_UPDATE_DELAYED");hand()
    local st=S.state
    local function visible()
        assert(panel.buttons[2]:IsShown() and text(panel,2):find("Craft · current"))
        assert(craft.buttons[1]:IsShown() and text(craft,1):find("G1 · older") and text(craft,1):find("6/10"))
        assert(st.cursor==2 and st.collected.older.count==6 and st.collected.current.count==0)
    end
    visible()
    local dead,ghost=true,false
    UnitIsDeadOrGhost=function()return dead end
    UnitIsGhost=function()return ghost end
    sync("PLAYER_DEAD");visible()
    press(craft.buttons[1]);press(panel.buttons[2]);assert(not st.detour)
    ghost=true;sync("PLAYER_ALIVE");visible()
    stock[2318]=12;skills[165]=10;sync("BAG_UPDATE_DELAYED");visible()
    assert(not st.expired.older and not next(st.manual))
    stock[2318]=6;skills[165]=nil
    -- Un rechargement en fantôme ne conserve pas les listes d'affichage.
    S.craftHere,S.pendingRows,S.obs=nil,nil,nil
    S.Open(WoWRoadCharacter);sync("PLAYER_ENTERING_WORLD");visible()
    dead,ghost=false,false;sync("PLAYER_UNGHOST");visible()
    stock[2318]=12;sync("BAG_UPDATE_DELAYED")
    assert(st.collected.older.count==10 and st.collected.current.count==2 and not craft.buttons[1]:IsShown())
elseif cas=="attente" then
    local panel,craft=login()
    hand()
    assert(#S.pendingRows==4 and #craft.buttons==1)
    assert(text(craft,1):find("G1 · step1") and text(panel,2):find("Craft · fish"))
    craft.check:SetChecked(false);press(craft.check)
    assert(#craft.buttons==2 and text(craft,1):find("En cours · fish") and text(craft,2):find("G1 · step1"))
    craft.check:SetChecked(true);press(craft.check)
    stock[2318]=3;sync("BAG_UPDATE_DELAYED")
    assert(S.state.collected.extra.count==3 and text(craft,1):find("step1"))
    skills[393]=1;sync("SKILL_LINES_CHANGED")
    assert(text(craft,1):find("G1 · step2") and not craft.buttons[2]:IsShown())
    press(craft.buttons[1]);aim("step2")
    skills[393]=2;sync("SKILL_LINES_CHANGED")
    assert(#S.pendingRows==2 and text(craft,1):find("step2"))
    known[7751]=true;sync("SPELLS_CHANGED")
    assert(S.state.expired.step2 and not S.state.detour)
    assert(text(craft,1):find("extra") and text(craft,1):find("3/5"))
    press(craft.buttons[1]);aim("antur")
    novice()
    assert(text(craft,1):find("G1 · extra") and not craft.buttons[2]:IsShown())
    stock[2318]=5;sync("BAG_UPDATE_DELAYED")
    assert(text(craft,1):find("G2 · fish"))
    skills[356]=1;sync("SKILL_LINES_CHANGED")
    assert(#S.pendingRows==0 and not craft.buttons[1]:IsShown() and S.state.cursor==3)
elseif cas=="fifo" or cas=="expiration" then
    local _,craft=login()
    local st=S.state
    local function eval(id)return S.Evaluate(S.byId[id],S.obs)end
    stock[2318]=6;sync("BAG_UPDATE_DELAYED")
    hand()
    local older,current=st.collected.older,st.collected.current
    assert(older.count==6 and current.count==0 and not st.collected.later)
    assert(select(2,eval("stockA"))==6 and select(2,eval("stockB"))==6)
    if cas=="expiration" then
        press(craft.buttons[1]);aim("older")
        skills[165]=10;known[7751]=true;stock[6325]=1
    end
    stock[2318]=12;sync("BAG_UPDATE_DELAYED")
    if cas=="expiration" then
        assert(older.count==6 and current.count==6)
        assert(st.expired.older and not eval("older") and not S.Pending(S.byId.older))
        assert(st.expired.pattern and not st.acquired.pattern and not eval("pattern"))
        for _,list in ipairs({S.craftHere,S.pendingRows}) do
            for _,o in ipairs(list) do assert(o.id~="older" and o.id~="pattern") end
        end
        assert(not st.detour and S.Guidance().id=="antur")
        assert(S.route.groups[1].craft[1]==S.byId.older and S.byId.older.quantity==10)
        skills[165]=nil;known[7751]=nil
        S.Open(WoWRoadCharacter);sync("PLAYER_ENTERING_WORLD")
        assert(st.expired.older and st.expired.pattern and not st.acquired.pattern)
        novice()
        assert(st.expired.later and not st.collected.later and not S.Pending(S.byId.later))
        S.Restart();assert(not next(st.expired))
    else
        assert(older.count==10 and current.count==2 and eval("older"))
        stock[2318]=2;sync("BAG_UPDATE_DELAYED");sync()
        assert(older.count==10 and current.count==2 and select(2,eval("stockA"))==2)
        skills[165]=11;stock[2318]=20;sync()
        assert(eval("older") and not st.expired.older and current.count==10)
        novice()
        assert(st.collected.later.count==0)
    end
elseif cas=="activation" then
    login()
    stock[2318]=16;hand()
    local totals=S.state.collected
    assert(totals.older.count==10 and totals.current.count==0)
    stock[2318]=18;stock[2589]=5;sync("BAG_UPDATE_DELAYED")
    assert(totals.current.count==2 and totals.locked.count==0)
    stock[2318]=20;stock[2589]=6;novice()
    assert(totals.current.count==4 and totals.later.count==0 and totals.locked.count==0 and not totals.locked.partial)
    stock[2318]=23;stock[2589]=7;sync("BAG_UPDATE_DELAYED")
    assert(totals.current.count==7 and totals.later.count==0 and totals.locked.count==1)
    stock[2318]=28;sync("BAG_UPDATE_DELAYED")
    assert(totals.current.count==10 and totals.later.count==2)
elseif cas=="sacs" then
    stock[2318]=5
    local panel,craft=login()
    for _,i in ipairs({3,4,5})do press(panel.buttons[i]);assert(not S.state.detour) end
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
    local function inList(list,id)
        for _,o in ipairs(list) do if o.id==id then return true end end
        return false
    end
    known[44]=false;sync("SPELLS_CHANGED")
    assert(not S.Pending(S.byId.offer)) -- journal encore plein
    C_QuestLog.GetMaxNumQuestsCanAccept=function()return 20 end
    sync()
    assert(S.Pending(S.byId.offer) and inList(S.pendingRows,"offer") and not inList(S.craftHere,"offer"))
    pos=S.World(S.byId.offer.point);tick()
    assert(inList(S.pendingRows,"offer") and not inList(S.craftHere,"offer"))
    pos=S.World(S.byId.nov.point);tick()
    assert(inList(S.pendingRows,"offer") and not inList(S.craftHere,"offer"))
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
    press(panel.buttons[2])
    local detour=S.state.detour
    local ghost,dead=false,true
    UnitIsGhost=function()return ghost end
    UnitIsDeadOrGhost=function()return dead or ghost end
    sync("PLAYER_DEAD")
    assert(S.dead and not S.arrow:IsShown() and S.state.cursor==1)
    assert(panel.buttons[2]:IsShown() and text(panel,2):find("Craft · learn"))
    SlashCmdList.WOWROAD("repartir confirmer")
    SlashCmdList.WOWROAD("reprise")
    SlashCmdList.WOWROAD("ignorer confirmer")
    assert(S.state.detour==detour and S.state.cursor==1)
    ghost=true;dead=false;sync("PLAYER_ALIVE")
    assert(S.dead and not S.arrow:IsShown())
    C_DeathInfo={GetCorpseMapPosition=function()return {x=.39,y=.81} end}
    tick()
    assert(S.corpse and S.arrow:IsShown() and S.arrow.label.text:find("Corps"))
    assert(panel.buttons[2]:IsShown() and text(panel,2):find("Craft · learn"))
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
    press(panel.buttons[2])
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
