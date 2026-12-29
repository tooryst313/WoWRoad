-- Un groupe de capacité et deux prises, sans interaction avec un vrai client.
local S,cas=...
local log=C_QuestLog
local capacity,ready=3,{}
log.GetMaxNumQuestsCanAccept=function() return capacity end
log.ReadyForTurnIn=function(id) return ready[id] or false end
local function forbidden() calls=calls+1;error("action interdite") end
log.AbandonQuest,log.SetAbandonQuest=forbidden,forbidden
AbandonQuest,SetAbandonQuest=forbidden,forbidden
for id=501,503 do
    active[id]={{text="En cours",finished=false,numFulfilled=0,numRequired=3}}
end
if cas=="suffisant" or cas=="trajet-journal" then capacity=5 end
if cas=="prudence" then ready[501]=true;active[502]=nil;active[999]={} end
if cas=="incertain" then capacity=nil end
if cas=="anticipation" then capacity=4;active[601]={};ready[601]=true end
if cas=="historique" then history[601]=true end
send("PLAYER_LOGIN");tick()
local _,handle=J53window()
local panel=handle.parent
local st=S.state
local function sync(event,...)
    send(event or "QUEST_LOG_UPDATE",...);tick()
    assert(calls==0 and not next(st.manual))
end
local function expect(...)
    local ids={...}
    assert(st.cursor==1 and not st.groups.check and not S.aim)
    assert(S.journalAdvice and not S.journalAdvice.message and #S.journalAdvice.rows==#ids)
    for i,id in ipairs(ids) do
        local b=panel.buttons[i]
        assert(b:IsShown() and b.txt.text:find("#"..id.." · q"..id,1,true))
        assert(not b.scripts.OnClick and not S.CanConfirm(S.byId["q"..id],nil,false))
    end
    for i=#ids+1,#panel.buttons do assert(not panel.buttons[i]:IsShown()) end
end
local function stopped()
    assert(st.cursor==1 and not st.groups.check and S.journalAdvice.message)
    for _,b in ipairs(panel.buttons) do assert(not b:IsShown()) end
end
local function passed()
    assert(st.cursor==2 and st.groups.check=="done" and not S.journalAdvice)
    assert(not next(st.manual) and not st.history[502] and not st.history[503])
    assert(panel.buttons[1].txt.text:find("prendre",1,true))
end
if cas=="suffisant" then
    passed()
    assert(active[501] and active[502] and active[503] and not next(st.history))
elseif cas=="minimum" then
    expect(501,502)
    SlashCmdList.WOWROAD("ignorer confirmer");tick();expect(501,502)
    capacity=4;sync();expect(501)
    capacity=3;ready[501]=true;sync();expect(502,503)
    -- L'événement peut précéder la nouvelle liste. L'ancienne est alors inutilisable.
    sync("QUEST_REMOVED",502);stopped()
    active[502]=nil;sync();expect(503)
    SlashCmdList.WOWROAD("repartir confirmer");tick();expect(503)
    active[503]=nil;sync("QUEST_REMOVED",503);passed()
    assert(not next(st.history) and active[501])
elseif cas=="prudence" then
    stopped()
    -- Seule 503 est admissible. La quête 999 ne figure pas dans la sélection.
    active[999]=nil;sync();expect(503)
    ready[503]=true;sync();stopped()
    capacity=4;sync();passed()
elseif cas=="incertain" then
    stopped()
    local count,info=log.GetNumQuestLogEntries,log.GetInfo
    capacity=5;log.GetNumQuestLogEntries=function() return 3,2 end
    sync();stopped()
    log.GetNumQuestLogEntries=count
    log.GetInfo=function(i) if i<3 then return info(i) end end
    sync();stopped()
    log.GetInfo=info;capacity=2;sync();stopped()
    capacity=3;sync("QUEST_ACCEPTED",1,981);stopped()
    sync("QUEST_REMOVED",981);expect(501,502)
    active[501][1].numFulfilled=3;sync();stopped()
    active[501][1].numFulfilled=0;sync();expect(501,502)
    log.ReadyForTurnIn=function() return nil end
    sync();stopped()
    capacity=5;sync();passed()
elseif cas=="rendu" then
    expect(501,502)
    sync("QUEST_TURNED_IN",501);stopped()
    active[501]=nil;sync();expect(502)
    assert(st.history[501] and not st.history[502])
    capacity=4;sync();passed()
    assert(st.history[501] and active[502] and active[503])
elseif cas=="anticipation" then
    expect(501)
    capacity=5;active[602]={};sync("QUEST_ACCEPTED",1,602)
    assert(st.cursor==3 and not S.journalAdvice and S.obs.journalFree==0)
    SlashCmdList.WOWROAD("repartir confirmer");tick()
    assert(st.cursor==3 and not next(st.history))
elseif cas=="historique" then
    expect(501)
    history[602]=true;sync("QUEST_TURNED_IN",602)
    assert(st.cursor==3 and not S.journalAdvice and S.obs.journalFree==0)
    assert(st.history[601] and st.history[602] and not st.history[501])
elseif cas=="trajet-journal" then
    -- Deux places libres ne prouvent pas que le personnage a fait le voyage.
    assert(st.cursor==1 and S.aim.id=="go" and not S.journalAdvice)
    capacity=3;sync()
    assert(st.cursor==1 and not panel.tip.text:find("q501",1,true))
    assert(panel.tip.text:find("Vérifier la place",1,true))
else error(cas) end
