local _, S=...
local function safe(v)
    if not issecretvalue or not issecretvalue(v) then return v end
end
local function read(fn,...)
    if type(fn)~="function" then return nil end
    local ok,a,b,c,d=pcall(fn,...)
    if ok then return safe(a),safe(b),safe(c),safe(d) end
end
S.read=read
local quests,items,skills,recipes={},{},{},{}
for _,o in pairs(S.byId) do
    if o.questId then quests[o.questId]=true end
    if o.item then items[o.item]=true end
    if o.tool then items[o.tool]=true end
    if o.skill then skills[o.skill]=true end
    if o.recipe then recipes[o.recipe]=true end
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

function S.Sample()
    local log=C_QuestLog or {}
    local obs={at=time(),level=read(UnitLevel,"player"),xp=read(UnitXP,"player"),maxXP=read(UnitXPMax,"player"),
        position=S.Position(),quests={},items={},skills={},recipes={},availability={}}
    local count,activeCount=read(log.GetNumQuestLogEntries)
    local active={}
    if count and log.GetInfo then
        for i=1,count do
            local row=read(log.GetInfo,i)
            if row and not safe(row.isHeader) and safe(row.questID) and row.questID>0 then active[row.questID]=true end
        end
    end
    obs.active=active
    local cap=read(log.GetMaxNumQuestsCanAccept)
    if type(cap)=="number" and cap>0 and type(activeCount)=="number" then
        obs.journalFree=math.max(0,cap-activeCount)
    end
    local function status(fn,v)
        if not fn then return "indisponible" elseif v==nil then return "inconnu" end
        return "observé"
    end
    obs.availability.journal=status(log.GetNumQuestLogEntries,count)
    obs.availability.position=obs.position and "observé" or "inconnu"
    local function quest(id)
        local on=read(log.IsOnQuest,id)
        if active[id] then on=true end
        local q={active=on,turned=read(log.IsQuestFlaggedCompleted,id)}
        if q.turned then S.state.history[id]=true end
        if on then
            q.ready=read(log.ReadyForTurnIn or log.IsComplete,id)
            local raw=read(log.GetQuestObjectives,id)
            if raw then
                q.rows={}
                for i,row in ipairs(raw) do
                    q.rows[i]={count=safe(row.numFulfilled),need=safe(row.numRequired),finished=safe(row.finished),text=safe(row.text)}
                end
            end
        end
        obs.quests[id]=q
    end
    for id in pairs(quests) do quest(id) end
    for id in pairs(active) do if not quests[id] then quest(id) end end
    local getItem=C_Item and C_Item.GetItemCount or GetItemCount
    for id in pairs(items) do obs.items[id]=read(getItem,id,false) end
    obs.availability.inventory=status(getItem,next(obs.items))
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
    obs.availability.skills=status((C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID) or GetProfessions,next(obs.skills))
    obs.availability.recipes=status((C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo) or (C_SpellBook and C_SpellBook.IsSpellKnown) or IsSpellKnown,next(obs.recipes))
    obs.availability.questObjectives=status(log.GetQuestObjectives,log.GetQuestObjectives)
    obs.availability.completedHistory=S.state.historyStatus or "inconnu"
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

function S.Report(obs)
    local v,b,_,toc=read(GetBuildInfo)
    S.state.report={addon="0.2.6",route=S.route.id,revision=S.route.revision,version=v,build=b,interface=toc,
        name=read(UnitName,"player"),realm=read(GetRealmName),guid=read(UnitGUID,"player"),
        at=obs.at,observation=obs,navDiagnostic=S.navDiagnostic,activeGroup=(S.route.groups[S.state.cursor] or {}).id,
        groups=S.state.groups,completedQuests=S.state.history,events=S.state.events,detour=S.state.detour}
end

function S.ObserveHistory()
    local ids=read(C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs)
    if ids then for _,id in ipairs(ids) do if safe(id) then S.state.history[id]=true end end end
    S.state.historyStatus=ids and "observé" or "inconnu"
end

