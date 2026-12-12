local _, S = ...
local read, safe = S.read, S.readable
local turnIns,sessionGuid,completeHistory = {},nil,nil

local function integer(value, minimum)
    return type(value)=="number" and value>=minimum and value%1==0 and value or nil
end

local function nonBlank(value)
    if type(value)=="string" and value:find("%S") then return value end
end

local function section(at, status, data, reason)
    return {checkedAt=at, dataCapturedAt=data and at or nil, status=status, data=data, reason=reason}
end

local function lastComplete(previous, key, fallback)
    if not previous then return end
    if previous[key.."Status"]=="ok" then
        return {data=previous[key],capturedAt=previous[key.."CapturedAt"]}
    end
    return previous[fallback]
end

local function journal(at, previous, closing)
    local savedTurnIns=previous and previous.observedTurnIns
    if type(savedTurnIns)=="table" and savedTurnIns~=turnIns then
        for id,turnIn in pairs(savedTurnIns) do turnIns[id]=turnIns[id] or turnIn end
    end
    local log=C_QuestLog or {}
    local active,total,incomplete=S.Journal()
    local data={activeTotal=integer(total,0), activeCapacity=integer(read(log.GetMaxNumQuestsCanAccept),1),
        activeStatus="unavailable", completedStatus="unavailable", observedTurnIns=turnIns}
    if active then
        data.active={}
        for id,record in pairs(active) do
            local q=S.Quest(id,true)
            local rows={}
            for i,row in ipairs(q.rows or {}) do
                rows[i]={index=i,text=row.text,finished=row.finished,fulfilled=integer(row.count,0),required=integer(row.need,0)}
            end
            data.active[#data.active+1]={questId=id,title=safe(record.title),readyForTurnIn=q.ready,
                objectives=q.rows and rows or nil,objectivesPartial=q.objectivesPartial}
            if q.objectivesPartial then incomplete=true end
        end
        table.sort(data.active,function(a,b) return a.questId<b.questId end)
        data.activeVisible=#data.active
        data.activeStatus=(not incomplete and data.activeVisible==data.activeTotal) and "ok" or "partial"
        data.activeCapturedAt=at
    end
    local ids=read(log.GetAllCompletedQuestIDs)
    local previousCompleted=lastComplete(previous,"completed","lastCompleteCompleted")
    if type(ids)=="table" then
        local completed,seen,complete={},{},true
        local count=0
        for key,raw in pairs(ids) do
            count=count+1
            if not integer(key,1) then complete=false end
            local id=integer(safe(raw),1)
            if not id then complete=false
            elseif not seen[id] then seen[id]=true;completed[#completed+1]=id end
        end
        if count~=#ids then complete=false end
        if #completed==0 and previousCompleted and type(previousCompleted.data)=="table" and #previousCompleted.data>0 then
            data.completedCause="empty-contradicts-previous"
        elseif closing and #completed==0 and not completeHistory then
            data.completedCause="empty-during-exit"
        else
            if #completed==0 and next(turnIns) then
                complete=false
                data.completedCause="empty-after-observed-turn-in"
            end
            if completeHistory then
                for _,id in ipairs(completeHistory.data) do
                    if not seen[id] then
                        complete=false
                        data.completedCause="incomplete-session-history"
                        break
                    end
                end
            end
            table.sort(completed)
            data.completed=completed
            data.completedStatus=complete and "ok" or "partial"
            data.completedCapturedAt=at
        end
    end
    -- At shutdown the API may already have discarded the quest log. Only a
    -- complete observation in this login may supply negative membership.
    -- Later turn-ins remain independent, timestamped positive evidence.
    if data.completedStatus=="ok" then
        completeHistory={data=data.completed,capturedAt=at}
    elseif completeHistory and completeHistory.capturedAt<=at then
        local known={}
        for _,id in ipairs(completeHistory.data) do known[id]=true end
        local conflicting=false
        for _,id in ipairs(data.completed or {}) do
            if not known[id] and not turnIns[id] then conflicting=true end
        end
        if conflicting then
            completeHistory=nil
        elseif closing then
            data.completedReadStatus=data.completedStatus
            data.completedCause=data.completedCause or "unavailable-during-exit"
            data.completed=completeHistory.data
            data.completedCapturedAt=completeHistory.capturedAt
            data.completedStatus="ok"
            data.completedSource="session-snapshot"
        end
    end
    if data.activeStatus~="ok" then data.lastCompleteActive=lastComplete(previous,"active","lastCompleteActive") end
    if data.completedStatus~="ok" then data.lastCompleteCompleted=previousCompleted end
    local status=(data.activeStatus=="ok" and data.completedStatus=="ok") and "ok"
        or ((active or ids or data.activeTotal or next(turnIns)) and "partial" or "unavailable")
    return section(at,status,data)
end

local function professions(at)
    local result,complete,seen={},true,{}
    local valid,a,b,c,d,e,f=pcall(GetProfessions)
    if not valid or not GetProfessionInfo then
        local full=S.SkillLines(result,seen)
        if full==nil then return section(at,"unavailable") end
        return section(at,full and "ok" or "partial",result)
    end
    local function add(raw)
        local index=safe(raw)
        if index==nil and not (issecretvalue and issecretvalue(raw)) then return end
        if type(index)~="number" then complete=false;return end
        local name,_,rank,cap,_,_,id=read(GetProfessionInfo,index)
        id=integer(id,1)
        if not id then complete=false;return end
        if not seen[id] then
            result[#result+1]={skillId=id,name=name,rank=integer(rank,0),maxRank=integer(cap,0)}
            seen[id]=true
        end
        if not integer(rank,0) then complete=false end
    end
    add(a);add(b);add(c);add(d);add(e);add(f)
    S.SkillLines(result,seen)
    return section(at,complete and "ok" or "partial",result)
end

local function bags(at)
    local container=C_Container or {}
    local slots,info=container.GetContainerNumSlots or GetContainerNumSlots,container.GetContainerItemInfo
    if not slots or not info then return section(at,"unavailable") end
    local result,complete={},true
    for bag=0,(NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        local count=integer(read(slots,bag),0)
        if not count then complete=false end
        for slot=1,(count or 0) do
            local ok,row=pcall(info,bag,slot)
            local readable=ok and safe(row)
            if not ok or issecretvalue and issecretvalue(row) then complete=false
            elseif readable~=nil then
                local id=type(readable)=="table" and integer(safe(readable.itemID),1)
                local amount=type(readable)=="table" and integer(safe(readable.stackCount),1)
                if id and amount then result[#result+1]={itemId=id,count=amount,bag=bag,slot=slot}
                else complete=false end
            end
        end
    end
    return section(at,complete and "ok" or "partial",result)
end

local function spells(at)
    local book=C_SpellBook or {}
    local bank=Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    local spellType=Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
    local lines=integer(read(book.GetNumSpellBookSkillLines),0)
    if not lines or bank==nil or not book.GetSpellBookItemInfo then return section(at,"unavailable") end
    local result,seen,complete={},{},true
    for i=1,lines do
        local line=read(book.GetSpellBookSkillLineInfo,i)
        local offset=line and integer(safe(line.itemIndexOffset),0)
        local count=line and integer(safe(line.numSpellBookItems),0)
        if not offset or not count then complete=false
        else
            for index=offset+1,offset+count do
                local item=read(book.GetSpellBookItemInfo,index,bank)
                if not item then complete=false
                else
                    local id=integer(safe(item.spellID),1)
                    if not id and spellType and safe(item.itemType)==spellType then
                        id=integer(safe(item.actionID),1)
                        if not id then complete=false end
                    end
                    if id and not seen[id] then result[#result+1]={spellId=id};seen[id]=true end
                end
            end
        end
    end
    return section(at,complete and "ok" or "partial",result)
end

local function equipment(at)
    if not GetInventoryItemID then return section(at,"unavailable") end
    local result,complete={},true
    for slot=1,19 do
        local ok,id=pcall(GetInventoryItemID,"player",slot)
        local item=ok and safe(id)
        if not ok or issecretvalue and issecretvalue(id) then complete=false
        elseif item then
            if integer(item,1) then result[#result+1]={slot=slot,itemId=item,link=read(GetInventoryItemLink,"player",slot)}
            else complete=false end
        end
    end
    return section(at,complete and "ok" or "partial",result)
end

local function position(at, previous)
    local map=C_Map and integer(read(C_Map.GetBestMapForUnit,"player"),1)
    local vector=map and read(C_Map.GetPlayerMapPosition,map,"player")
    local zone=nonBlank(read(GetRealZoneText))
    local x,y
    if vector then x,y=read(vector.GetXY,vector) end
    if type(x)=="number" and type(y)=="number" and x>=0 and x<=1 and y>=0 and y<=1
        and (x~=0 or y~=0) then
        return section(at,"ok",{uiMapId=map,x=x*100,y=y*100,zone=zone,frame="forever"})
    end
    -- La fermeture de la carte peut retirer les coordonnées avant PLAYER_LOGOUT.
    local known=previous and previous.data
    if known and known.uiMapId and type(known.x)=="number" and type(known.y)=="number"
        and (not map or map==known.uiMapId) and (not zone or zone==known.zone) then
        return {checkedAt=at, dataCapturedAt=previous.dataCapturedAt, status="partial", data=known,
            reason="Dernière position observée pendant la session"}
    end
    return section(at,(map or zone) and "partial" or "unavailable",(map or zone) and {uiMapId=map,zone=zone} or nil)
end

function S.CaptureCharacter(final,event)
    local guid=read(UnitGUID,"player")
    if type(guid)~="string" or not guid:match("^Player%-%d+%-%x+$") then return end
    if sessionGuid~=guid then
        turnIns,completeHistory,sessionGuid={},nil,guid
    end
    local at=time()
    local _,race=read(UnitRace,"player")
    local _,class=read(UnitClass,"player")
    local faction=read(UnitFactionGroup,"player")
    if race=="Skyborne" and faction then race="Skyborne"..faction end
    local level=integer(read(UnitLevel,"player"),1)
    local xp,xpMax=integer(read(UnitXP,"player"),0),integer(read(UnitXPMax,"player"),0)
    local name=read(UnitName,"player")
    local realm=nonBlank(read(GetRealmName))
    local _,build,_,interface=read(GetBuildInfo)
    local copper=integer(read(GetMoney),0)
    local previous=WoWRoadCharacterReport
    local old=type(previous)=="table" and previous.characterGuid==guid and previous.sections or {}
    local live=type(previous)=="table" and previous.reason=="session" and old or {}
    local identity=live.identity and live.identity.data
    local lastKnownXP
    if (not xp or not xpMax or xpMax==0) and identity and level==identity.level
        and integer(identity.xp,0) and integer(identity.xpMax,1) then
        lastKnownXP=identity.lastKnownXP or {level=level,xp=identity.xp,xpMax=identity.xpMax,
            capturedAt=live.identity.dataCapturedAt}
        xp,xpMax=lastKnownXP.xp,lastKnownXP.xpMax
    end
    local sections={
        identity=section(at,(race and class and faction and level and xp and not lastKnownXP) and "ok" or "partial",
            {guid=guid,name=name,realm=realm,race=race,class=class,faction=faction,level=level,xp=xp,xpMax=xpMax,
            lastKnownXP=lastKnownXP}),
        position=position(at,live.position),
        quests=journal(at,old.quests and old.quests.data,final or event=="PLAYER_LEAVING_WORLD"),
        professions=professions(at),
        bags=bags(at),
        spells=spells(at),
        equipment=equipment(at),
        money=section(at,copper and "ok" or "unavailable",copper and {copper=copper} or nil),
    }
    S.CollectContext(sections,old,at,event,section)
    if S.state and S.route then
        local group=S.route.groups[S.state.cursor]
        sections.wowroad=section(at,"ok",{routeId=S.route.id,revision=S.route.revision,
            group=group and group.id,navDiagnostic=S.navDiagnostic})
    end
    for _,key in ipairs({"professions","bags","spells","equipment"}) do
        local before=old[key]
        if sections[key].status~="ok" and before then
            sections[key].lastComplete=before.status=="ok" and {data=before.data,dataCapturedAt=before.dataCapturedAt}
                or before.lastComplete
        end
    end
    WoWRoadCharacterReport={
        schema="wowroad.character-report/2",
        addonVersion=nonBlank(read(C_AddOns and C_AddOns.GetAddOnMetadata,"WoWRoad","Version")),
        characterGuid=guid,
        capturedAt=at,
        finalizedAt=final and at or nil,
        reason=final and "session-end" or "session",
        client={build=build,interface=interface,locale=read(GetLocale)},
        sections=sections,
    }
    return WoWRoadCharacterReport
end

local observer=CreateFrame("Frame")
local ready,dirty,delay=false,false,0
observer:SetScript("OnEvent",function(_,event,id)
    if event=="PLAYER_LOGIN" then
        ready=true
        turnIns,completeHistory,sessionGuid={},nil,nil
        S.CaptureCharacter(false,event)
    elseif ready then
        if event=="PLAYER_LOGOUT" then
            ready,dirty,delay=false,false,0
            if not S.CaptureCharacter(true) and type(WoWRoadCharacterReport)=="table"
                and WoWRoadCharacterReport.characterGuid==sessionGuid then
                WoWRoadCharacterReport.finalizedAt=time()
                WoWRoadCharacterReport.reason="session-end"
            end
            return
        end
        if event=="PLAYER_LEAVING_WORLD" then
            dirty,delay=false,0
            S.CaptureCharacter(false,event)
            return
        end
        if event=="QUEST_TURNED_IN" and integer(safe(id),1) then turnIns[id]={at=time()} end
        if event=="TAXIMAP_OPENED" or event=="TRADE_SKILL_LIST_UPDATE" or event=="TRADE_SKILL_SHOW" then
            S.CaptureCharacter(false,event)
        end
        dirty=true
    end
end)
observer:SetScript("OnUpdate",function(_,elapsed)
    if not dirty then return end
    delay=delay+elapsed
    if delay>=0.75 then delay=0;dirty=false;S.CaptureCharacter(false,"UPDATE") end
end)
for _,event in ipairs({"PLAYER_LOGIN","PLAYER_ENTERING_WORLD","PLAYER_LEAVING_WORLD","PLAYER_LOGOUT",
    "QUEST_TURNED_IN","QUEST_LOG_UPDATE","PLAYER_XP_UPDATE","PLAYER_LEVEL_UP","PLAYER_STOPPED_MOVING",
    "ZONE_CHANGED_NEW_AREA","BAG_UPDATE_DELAYED","SKILL_LINES_CHANGED",
    "PLAYER_TALENT_UPDATE","TRAIT_CONFIG_UPDATED","ACTIVE_PLAYER_SPECIALIZATION_CHANGED","UNIT_PET",
    "TAXIMAP_OPENED","HEARTHSTONE_BOUND","TRADE_SKILL_SHOW","SPELLS_CHANGED","PLAYER_EQUIPMENT_CHANGED","PLAYER_MONEY","TRADE_SKILL_LIST_UPDATE"}) do
    if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then observer:RegisterEvent(event) end
end
