local _, S=...
local function safe(v)
    if not issecretvalue or not issecretvalue(v) then return v end
end
local function read(fn,...)
    if type(fn)~="function" then return nil end
    local ok,a,b,c,d,e,f,g,h=pcall(fn,...)
    if ok then return safe(a),safe(b),safe(c),safe(d),safe(e),safe(f),safe(g),safe(h) end
end
S.read=read
S.readable=safe
local quests,items,skills,recipes={},{},{},{}
for _,o in pairs(S.byId or {}) do
    if o.questId then quests[o.questId]=true end
    if o.item then items[o.item]=true end
    if o.tool then items[o.tool]=true end
    if o.skill then skills[o.skill]=true end
    if o.recipe then recipes[o.recipe]=true end
    local condition=o.expireWhen
    if condition then
        if condition.skill then skills[condition.skill]=true end
        if condition.recipe then recipes[condition.recipe]=true end
    end
    for _,m in ipairs(o.materials or {}) do items[m.item]=true end
end

function S.Position()
    local x,y,z,c=read(UnitPosition,"player")
    if x and y and c and (x~=0 or y~=0) then
        return {x=x,y=y,z=z~=0 and z or nil,c=c,map=read(C_Map and C_Map.GetBestMapForUnit,"player")}
    end
    local map=read(C_Map and C_Map.GetBestMapForUnit,"player")
    local v=map and read(C_Map.GetPlayerMapPosition,map,"player")
    if v then
        local px,py=read(v.GetXY,v)
        if px and py then return S.World({uiMapId=map,x=px*100,y=py*100,frame="forever"}) end
    end
end

function S.Journal()
    local log=C_QuestLog or {}
    local count,total=read(log.GetNumQuestLogEntries)
    if type(count)~="number" or count<0 then return nil,total end
    local active={}
    local partial=false
    for i=1,count do
        local row=read(log.GetInfo,i)
        if not row then partial=true
        elseif safe(row.isHeader)~=true then
            local id=safe(row.questID)
            if type(id)=="number" and id>0 then
                active[id]=row
            else
                partial=true
            end
        end
    end
    return active,total,partial
end

function S.Quest(id,active)
    local log=C_QuestLog or {}
    local on=active or read(log.IsOnQuest,id)
    local q={active=on,turned=read(log.IsQuestFlaggedCompleted,id)}
    if on then
        local ready,complete=read(log.ReadyForTurnIn,id),read(log.IsComplete,id)
        if ready==true or complete==true then q.ready=true
        elseif ready==false or complete==false then q.ready=false end
        local raw=read(log.GetQuestObjectives,id)
        q.objectivesPartial=type(raw)~="table"
        if not q.objectivesPartial then
            local expected=read(log.GetNumQuestObjectives,id)
            if type(expected)=="number" and expected~=#raw then
                q.objectivesPartial=true
                return q
            end
            q.rows={}
            for i,row in ipairs(raw) do
                local text,finished
                if safe(row) and type(row)=="table" then
                    text,finished=safe(row.text),safe(row.finished)
                    local count,need=safe(row.numFulfilled),safe(row.numRequired)
                    if type(count)~="number" or count<0 or count%1~=0 then count=nil end
                    if type(need)~="number" or need<=0 or need%1~=0 then need=nil end
                    if type(finished)~="boolean" then finished=nil end
                    q.rows[i]={count=count,need=need,finished=finished,text=text}
                else
                    q.rows[i]={}
                end
                if type(text)~="string" or type(finished)~="boolean" then q.objectivesPartial=true end
            end
        end
    end
    return q
end

-- Un événement annonce un changement. Seule la relecture du journal
-- confirme les places disponibles, quelle que soit la raison de la sortie.
local function reliableJournal(active,total,partial,cap)
    if not active or partial or type(cap)~="number" or cap<=0 or cap%1~=0
        or type(total)~="number" or total<0 or total>cap or total%1~=0 then return false end
    local visible=0
    for id in pairs(active) do
        if id%1~=0 then return false end
        visible=visible+1
    end
    if visible~=total then return false end
    for id,present in pairs(S.journalChanges) do
        if (active[id]~=nil)==present then S.journalChanges[id]=nil end
    end
    return not next(S.journalChanges)
end

function S.Sample()
    local log=C_QuestLog or {}
    local obs={at=time(),level=read(UnitLevel,"player"),
        position=S.Position(),copper=read(GetMoney),quests={},items={},skills={},recipes={}}
    local active,activeCount,partial=S.Journal()
    local cap=read(log.GetMaxNumQuestsCanAccept)
    if S.journalChanges then obs.journalVerified=reliableJournal(active,activeCount,partial,cap) end
    active=active or {}
    obs.active=active
    if type(cap)=="number" and cap>0 and type(activeCount)=="number" then
        obs.journalFree=math.max(0,cap-activeCount)
    end
    local function quest(id)
        local q=S.Quest(id,active[id] and true or nil)
        if q.turned then S.state.history[id]=true end
        obs.quests[id]=q
    end
    for id in pairs(quests) do quest(id) end
    for id in pairs(active) do if not quests[id] then quest(id) end end
    local getItem=C_Item and C_Item.GetItemCount or GetItemCount
    for id in pairs(items) do obs.items[id]=read(getItem,id,false) end
    local first=S.state and S.state.cursor==1 and S.route.groups[1]
    if first and first.journalCleanup then
        for _,o in ipairs(first.objectives) do
            for _,id in ipairs(o.cleanupItems or {}) do
                if obs.items[id]==nil then obs.items[id]=read(getItem,id,false) end
            end
        end
    end
    for id in pairs(skills) do
        local info=read(C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID,id)
        if info then obs.skills[id]=safe(info.rank) end
    end
    if GetProfessions and GetProfessionInfo then
        local ok,first,second,arch,fishing,cooking,aid=pcall(GetProfessions)
        local profs=ok and {safe(first),safe(second),safe(arch),safe(fishing),safe(cooking),safe(aid)} or {}
        if ok and (first==nil or safe(first)) and (second==nil or safe(second)) then
            obs.freePrimary=2-(first and 1 or 0)-(second and 1 or 0)
        end
        for _,i in pairs(profs) do
            local readOk,_,_,rank,_,_,_,id=pcall(GetProfessionInfo,i)
            if readOk and safe(id) and skills[id] then obs.skills[id]=safe(rank) end
        end
    end
    for id in pairs(recipes) do
        local r=read(C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo,id)
        if r and safe(r.learned)~=nil then obs.recipes[id]=safe(r.learned)
        else obs.recipes[id]=read(C_SpellBook and C_SpellBook.IsSpellKnown or IsSpellKnown,id) end
    end
    local free=0
    for bag=0,(NUM_BAG_SLOTS or 4) do
        local n,family=read(C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots,bag)
        if n==nil then free=nil;break end
        if not family or family==0 then free=free+n end
    end
    obs.free=free
    local slots=0
    for bag=0,(NUM_BAG_SLOTS or 4) do
        local n=read(C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots,bag)
        if not n then slots=nil;break end
        slots=slots+n
    end
    obs.slots=slots
    return obs
end

function S.ObserveHistory()
    local ids=read(C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs)
    if ids then for _,id in ipairs(ids) do if safe(id) then S.state.history[id]=true end end end
end

-- PLAYER_ALIVE peut aussi signaler le départ du fantôme. Ne reprendre
-- le guidage qu'après vérification de l'état, y compris au rechargement.
function S.ObserveLife(event)
    local ghost=read(UnitIsGhost,"player")
    local dead=read(UnitIsDeadOrGhost,"player")
    local body=read(UnitIsDead,"player")
    local before=S.dead
    if event=="PLAYER_DEAD" or ghost or dead or body then
        S.dead=true
    elseif dead==false or (body==false and ghost==false) or event=="PLAYER_UNGHOST" then
        S.dead=false
    end
    local old=S.corpse
    S.corpse=nil
    if S.dead and ghost then
        local map=read(C_Map and C_Map.GetBestMapForUnit,"player")
        local frame=map and S.route.frames.forever[tostring(map)]
        local vector=frame and read(C_DeathInfo and C_DeathInfo.GetCorpseMapPosition,map)
        if type(vector)=="table" or type(vector)=="userdata" then
            local x,y=read(vector.GetXY,vector)
            if not x or not y then x,y=safe(vector.x),safe(vector.y) end
            if type(x)=="number" and type(y)=="number" and x>=0 and x<=1 and y>=0 and y<=1
                and (x~=0 or y~=0) then
                local p={uiMapId=map,x=x*100,y=y*100,frame="forever",source="C_DeathInfo"}
                local pos=S.Position()
                if pos and pos.c==frame.c then S.corpse={id="ghost:return",label="Corps",point=p} end
            end
        end
    end
    if before~=S.dead then S.baselines={} end
    return before~=S.dead or (old==nil)~=(S.corpse==nil)
end

function S.Guidance()
    if S.dead then return S.corpse end
    return S.aim
end

