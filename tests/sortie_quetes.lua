-- Contrôle du rapport sur des tables fictives, sans lecteur ni route.
local original={}
for k,v in pairs(C_QuestLog) do original[k]=v end
local sequence,ready,maximum=0,{},400
local guid
UnitGUID=function() return guid end
UnitXPMax=function() return maximum end
local function step(name)
    t=t+2
    send(name)
    if name=="QUEST_LOG_UPDATE" then tick() end
    return WoWRoadCharacterReport.sections.quests.data
end
local function start(rows,done,resume)
    if not resume then
        sequence=sequence+1
        guid="Player-1-"..sequence
    end
    active,history,ready,maximum=rows or {},done or {},{},400
    C_QuestLog={}
    for k,v in pairs(original) do C_QuestLog[k]=v end
    C_QuestLog.ReadyForTurnIn=function(id) return ready[id] or false end
    return step("PLAYER_LOGIN")
end
local function line(n)
    return {text="Avancement",numFulfilled=n,numRequired=3,finished=n==3}
end
local function absent(data)
    assert(data.activeStatus=="unavailable" and not data.active and not data.activeTotal and not data.activeCapturedAt)
end
local function currentEmpty(data)
    assert(data.activeStatus=="ok" and data.activeTotal==0 and #data.active==0)
end

-- Le zéro en session, la perte réelle d'un objet et un journal vidé par
-- un rendu observé restent possibles.
local data=start()
currentEmpty(data)
assert(data.completedStatus=="ok" and #data.completed==0)
currentEmpty(step("PLAYER_LOGOUT"))
start({[1]={line(2)}})
active[1]={line(0)}
data=step("QUEST_LOG_UPDATE")
assert(data.active[1].objectives[1].fulfilled==0 and data.active[1].readyForTurnIn==false)
active[1]=nil
currentEmpty(step("QUEST_LOG_UPDATE"))
start({[2]={line(3)}})
active[2]=nil
history[2]=true
send("QUEST_TURNED_IN",2)
data=step("PLAYER_LOGOUT")
currentEmpty(data)
assert(data.observedTurnIns[2] and data.completed[1]==2)

-- Le même ID peut être repris plus tard. Le rendu hérité de l'autre
-- session ne couvre pas sa disparition à la fermeture.
local seen=start({[2]={line(1)}},{[2]=true},true).activeCapturedAt
active={}
data=step("PLAYER_LEAVING_WORLD")
absent(data)
assert(data.lastCompleteActive.capturedAt==seen and data.lastCompleteActive.data[1].questId==2)
absent(step("PLAYER_LOGOUT"))

-- Des ID encore lisibles peuvent accompagner des compteurs ou des
-- indicateurs de rendu vidés. Ne conserver les anciennes lignes qu'à leur date.
start({[3]={line(3),line(2)},[4]={line(1)}})
ready[3]=true
seen=step("QUEST_LOG_UPDATE").activeCapturedAt
active[3]={line(0)}
active[4]=nil
ready[3]=false
data=step("PLAYER_LEAVING_WORLD")
assert(data.activeStatus=="partial" and not data.activeTotal and data.active[1].questId==3)
local q=data.active[1]
assert(q.objectivesPartial and q.readyForTurnIn==nil)
assert(not q.objectives[1].fulfilled and q.objectives[1].finished==nil)
local before=data.lastCompleteActive
assert(before.capturedAt==seen and before.data[1].objectives[2].fulfilled==2 and before.data[1].readyForTurnIn)
active[3]={}
data=step("PLAYER_LOGOUT")
assert(not data.active[1].objectives and data.lastCompleteActive.capturedAt==seen)
assert(data.lastPartialActive.capturedAt>seen and data.lastPartialActive.data[1].questId==3)

-- Même nombre de lignes et même texte, mais 2/3 devient artificiellement 0/3.
start({[30]={line(2)}})
ready[30]=true
seen=step("QUEST_LOG_UPDATE").activeCapturedAt
ready[30]=false
active[30]={line(0)}
maximum=0
data=step("PLAYER_LOGOUT")
q=data.active[1]
assert(q.objectivesPartial and q.readyForTurnIn==nil and q.objectives[1].fulfilled==nil)
assert(data.lastCompleteActive.capturedAt==seen and data.lastCompleteActive.data[1].objectives[1].fulfilled==2)

-- La dernière mise à jour peut déjà avoir perdu la jauge et le journal.
seen=start({[5]={line(1)}}).activeCapturedAt
maximum=0
active={}
absent(step("QUEST_LOG_UPDATE"))
data=step("PLAYER_LOGOUT")
absent(data)
assert(data.lastCompleteActive.capturedAt==seen)
start({[6]={line(1)}})
C_QuestLog.GetNumQuestLogEntries=function() return nil,0 end
absent(step("PLAYER_LOGOUT"))

-- Un relevé exhaustif de cette session garde sa date. Un rendu ultérieur
-- horodaté est une preuve distincte et ne modifie pas l'ancienne liste.
for _,response in ipairs({{},false,{7},{7,false},{7,7,8},{[1]=7,[3]=8}}) do
    seen=start(nil,{[7]=true,[8]=true}).completedCapturedAt
    t=t+1
    send("QUEST_TURNED_IN",9)
    local when=time()
    C_QuestLog.GetAllCompletedQuestIDs=function() if response then return response end end
    step("PLAYER_LEAVING_WORLD")
    data=step("PLAYER_LOGOUT")
    assert(data.completedSource=="session-snapshot" and data.completedStatus=="ok")
    assert(data.completedReadStatus~="ok" and data.completedCapturedAt==seen and #data.completed==2)
    assert(data.completed[2]==8 and data.observedTurnIns[9].at==when)
end

-- Une nouvelle quête terminée sur une liste amputée rend les anciens
-- négatifs inutilisables, même si une seconde réponse revient à l'ancienne liste.
seen=start(nil,{[10]=true}).completedCapturedAt
history={[11]=true}
data=step("QUEST_LOG_UPDATE")
assert(data.completedStatus=="partial" and data.completed[1]==11)
history={[10]=true}
data=step("PLAYER_LEAVING_WORLD")
assert(data.completedStatus=="partial" and not data.completedSource)
assert(data.lastPartialCompleted.data[1]==11 and data.lastPartialCompleted.capturedAt>seen)
C_QuestLog.GetAllCompletedQuestIDs=nil
data=step("PLAYER_LOGOUT")
assert(data.completedStatus=="unavailable" and not data.completed and not data.completedSource)
assert(data.lastCompleteCompleted.capturedAt==seen and data.lastCompleteCompleted.data[1]==10)

-- Ni une reconnexion ni un changement de personnage ne réactivent le
-- relevé précédent. Une lecture complète ultérieure rétablit la couverture.
data=start(nil,nil,true)
assert(data.completedStatus=="unavailable" and data.lastCompleteCompleted.capturedAt==seen)
data=step("PLAYER_LOGOUT")
assert(not data.completed and not data.completedSource)
data=start()
assert(#data.completed==0 and not data.lastCompleteCompleted and not next(data.observedTurnIns))
start(nil,{[12]=true})
history={[13]=true}
step("QUEST_LOG_UPDATE")
history[12]=true
seen=step("QUEST_LOG_UPDATE").completedCapturedAt
C_QuestLog.GetAllCompletedQuestIDs=nil
data=step("PLAYER_LOGOUT")
assert(data.completedSource=="session-snapshot" and data.completedCapturedAt==seen and #data.completed==2)

-- Une limite lisible de la session garde sa date si le compteur de capacité
-- tombe à zéro puis disparaît. Ni le LOGIN ni un total incompatible ne la reprennent.
data=start({[20]={}})
seen=data.activeCapacityCapturedAt
assert(data.activeCapacity==20 and data.activeCapacitySource=="GetMaxNumQuestsCanAccept")
C_QuestLog.GetMaxNumQuestsCanAccept=function()return 0 end
data=step("PLAYER_LEAVING_WORLD")
assert(data.activeCapacity==20 and data.activeCapacityCapturedAt==seen)
C_QuestLog.GetMaxNumQuestsCanAccept=nil
data=step("PLAYER_LOGOUT")
assert(data.activeCapacity==20 and data.activeCapacitySource=="session-snapshot" and data.activeCapacityCapturedAt==seen)
assert(not step("PLAYER_LOGIN").activeCapacity)
assert(not step("PLAYER_LOGOUT").activeCapacity)
for _,byTotal in ipairs({true,false}) do
    start({[20]={}})
    C_QuestLog.GetMaxNumQuestsCanAccept=function()return 1 end
    assert(step("QUEST_LOG_UPDATE").activeCapacity==1)
    C_QuestLog.GetMaxNumQuestsCanAccept=function()error("lecture indisponible")end
    if byTotal then C_QuestLog.GetNumQuestLogEntries=function()return 1,2 end
    else active[21]={} end
    assert(not step("PLAYER_LEAVING_WORLD").activeCapacity)
    active={}
    C_QuestLog.GetNumQuestLogEntries=original.GetNumQuestLogEntries
    assert(not step("PLAYER_LOGOUT").activeCapacity)
end
-- Un journal explicitement vide confirmé durant la session peut rester
-- vide à la sortie, mais pas si une nouvelle acceptation a été signalée.
seen=start().activeCapturedAt
maximum=0
data=step("PLAYER_LOGOUT")
currentEmpty(data)
assert(data.activeCapturedAt==seen and data.activeSource=="session-snapshot")
start()
send("QUEST_ACCEPTED",1,22)
maximum=0
absent(step("PLAYER_LOGOUT"))
start()
send("QUEST_ACCEPTED",1,22)
absent(step("PLAYER_LOGOUT"))
start({[1]={line(1)}})
send("QUEST_ACCEPTED",2,22)
data=step("PLAYER_LEAVING_WORLD")
assert(data.activeStatus=="partial" and not data.activeTotal)
active[22]={line(0)}
data=step("PLAYER_LOGOUT")
assert(data.activeStatus=="ok" and data.activeTotal==2)
start()
send("QUEST_ACCEPTED",1,22)
send("QUEST_REMOVED",22)
currentEmpty(step("PLAYER_LOGOUT"))
assert(calls==0)
