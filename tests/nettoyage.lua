-- Journal et SavedVariables exclusivement synthétiques.
local S,cas=...
local log=C_QuestLog
local capacity=cas=="capacite" and 6 or 20
local function forbidden() calls=calls+1;error("action interdite") end
log.AbandonQuest,log.SetAbandonQuest=forbidden,forbidden
AbandonQuest,SetAbandonQuest=forbidden,forbidden
log.GetMaxNumQuestsCanAccept=function() return capacity end
local ready={}
log.ReadyForTurnIn=function(id) return ready[id] or false end
local function line(n)
    return {text="Objectif",finished=n>=3,numFulfilled=n,numRequired=3}
end
for _,id in ipairs({201,202,501,502,503,701}) do active[id]={line(0)} end
active[202][2]=line(0)
stock[101],stock[102]=0,0
if cas=="sans-cible" then active[201]=nil;ready[202]=true end
if cas=="incertain" then
    log.GetNumQuestLogEntries=function() return 6,5 end
end
local key=S.route.id.."/"..S.route.revision
if cas=="recharger" or cas=="reconnecter" then
    local old=assert(WoWRoadCharacter.routes[key])
    assert(old.cursor==2 and old.groups["journal-cleanup"]=="skipped")
    assert(WoWRoadCharacterReport.finalizedAt)
    if cas=="reconnecter" then assert(old.craft==false) end
end
send("PLAYER_LOGIN")
send("PLAYER_ENTERING_WORLD",cas~="recharger",cas=="recharger")
tick()
local _,handle,craft=J53window()
local panel,st=handle.parent,S.state
local function sync(event,...)
    send(event or "QUEST_LOG_UPDATE",...);tick()
    assert(calls==0 and not next(st.manual))
end
local function listed(...)
    assert(st.cursor==1 and not S.aim and S.journalAdvice.cleanup)
    assert(panel.title.text:find("Nettoyage facultatif du journal",1,true))
    assert(panel.action.text=="Continuer")
    local ids={...}
    for i,id in ipairs(ids) do
        local b=panel.buttons[i]
        assert(b:IsShown() and b.txt.text:find("#"..id,1,true))
        assert(b.txt.text:find(id==201 and "Les geôliers" or "Les plumes",1,true))
        assert(not b.scripts.OnClick and not S.CanConfirm(S.journalAdvice.rows[i],nil,false))
    end
    for i=#ids+1,#panel.buttons do assert(not panel.buttons[i]:IsShown()) end
end
local function passed()
    assert(st.cursor==2 and st.groups["journal-cleanup"]=="skipped")
    assert(not S.journalAdvice and panel.action.text~="Continuer")
    assert(panel.buttons[1].txt.text:find("rendre",1,true))
    assert(not next(st.manual) and not st.history[201] and not st.history[202])
    assert(not S.Evaluate(S.byId.chasse,S.obs) and not S.Evaluate(S.byId.collecte,S.obs))
    for i=2,#panel.buttons do assert(not panel.buttons[i]:IsShown()) end
end
local function proceed()
    panel.action.scripts.OnClick(panel.action,"LeftButton");tick();passed()
end
if cas=="partiel" then
    assert(S.obs.journalFree==14)
    listed(201,202)
    active[201]=nil;sync("QUEST_REMOVED",201);listed(202)
    proceed()
    assert(active[202] and not active[201] and S.obs.journalFree==15)
    active[201]={line(0)};sync("QUEST_ACCEPTED",1,201);passed()
elseif cas=="sans-cible" then
    passed()
elseif cas=="collecte" then
    listed(201,202)
    active[202][2]=line(1);sync();listed(201)
    active[202][2]=line(0);stock[102]=1;sync("BAG_UPDATE_DELAYED");listed(201)
    stock[102]=0;sync("BAG_UPDATE_DELAYED");listed(201,202)
    stock[101]=nil;C_Item.GetItemCount=function(id) return stock[id] end
    sync("BAG_UPDATE_DELAYED");listed(201)
    stock[101]=0;active[202][1].numFulfilled=nil;sync();listed(201)
    active[202][1]=line(0);active[202][2].numRequired=nil;sync();listed(201)
    active[202][2]=line(3);sync();listed(201)
elseif cas=="incertain" then
    listed();assert(S.journalAdvice.message)
    proceed()
elseif cas=="protections" then
    listed(201,202)
    ready[201]=true;sync();listed(202)
    ready[201]=nil;active[201][1]=line(3);sync();listed(202)
    active[201][1]=line(0);active[201][1].numFulfilled=nil;sync();listed(202)
    active[201][1]=line(0);active[201][1].finished=nil;sync();listed(202)
    active[201][1]=line(0)
    log.IsOnQuest=function(id) return id~=201 and active[id]~=nil end
    sync();listed(202)
    active[201]=nil;sync("QUEST_TURNED_IN",201);listed(202)
    assert(st.history[201] and not st.history[202])
    active[202]=nil;sync("QUEST_REMOVED",202)
    assert(st.cursor==2 and not S.journalAdvice and not st.history[202])
elseif cas=="capacite" then
    listed(201,202);assert(S.obs.journalFree==0)
    proceed();assert(S.obs.journalFree==0)
    active[701]=nil;sync("QUEST_TURNED_IN",701)
    assert(st.cursor==3 and S.obs.journalFree==1 and not S.journalAdvice.cleanup)
    assert(#S.journalAdvice.rows==1 and S.journalAdvice.rows[1].questId==501)
    assert(panel.action.text~="Continuer" and not panel.buttons[1].scripts.OnClick)
    SlashCmdList.WOWROAD("ignorer confirmer");tick();assert(st.cursor==3)
    active[501]=nil;sync("QUEST_REMOVED",501)
    assert(st.cursor==4 and not S.journalAdvice and S.obs.journalFree==2)
    assert(not st.history[501] and st.history[701] and active[201] and active[202])
elseif cas=="conserver" or cas=="recharger" or cas=="reconnecter" then
    if cas=="conserver" then listed(201,202);proceed() else passed() end
    assert(active[201] and active[202] and S.obs.journalFree==14)
    if cas=="recharger" then
        -- La reconnexion doit lire la sauvegarde de la deuxième session.
        local check=craft.parent.check
        check:SetChecked(false);check.scripts.OnClick(check)
        assert(st.craft==false)
    end
    send("PLAYER_LEAVING_WORLD");send("PLAYER_LOGOUT")
else error(cas) end
