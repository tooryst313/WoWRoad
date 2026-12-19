local _, S = ...
local read, safe = S.read, S.readable
local turnIns,sessionGuid,completeHistory = {},nil,nil
local sessionXP,session=nil,{}
local function resetSession(guid)
    turnIns,completeHistory,sessionGuid,sessionXP,session={},nil,guid,nil,{}
end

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

local function questRecord(id,record,prior,closing,invalidXP)
    local ok,q=pcall(S.Quest,id,true)
    if not ok then q={objectivesPartial=true} end
    local before=prior and prior.record
    local oldRows=before and before.objectives or {}
    local rows={}
    for i,row in ipairs(q.rows or {}) do
        local count,need=integer(row.count,0),integer(row.need,1)
        local done,old=row.finished,oldRows[i]
        -- Les compteurs peuvent redevenir nuls alors que les ID restent lisibles.
        -- En jeu, un objet peut réellement être consommé et son compteur diminuer.
        if closing then
            local lost=old and ((old.fulfilled and (not count or count<old.fulfilled))
                or (old.required and need~=old.required) or (old.finished and not done))
            if lost or (invalidXP and count==0 and not done) then
                q.objectivesPartial=true
                if count==0 or (old and old.fulfilled and count and count<old.fulfilled) then count=nil end
                if not done then done=nil end
            end
        end
        rows[i]={index=i,text=row.text,finished=done,fulfilled=count,required=need}
    end
    if closing then
        if #rows<#oldRows or (invalidXP and #rows==0) or (before and before.readyForTurnIn and not q.ready) then
            q.objectivesPartial=true
        end
        if q.objectivesPartial then
            if q.ready==false then q.ready=nil end
            if #rows==0 then q.rows=nil end
        end
    end
    return {questId=id,title=safe(record.title),readyForTurnIn=q.ready,
        objectives=q.rows and rows or nil,objectivesPartial=q.objectivesPartial}
end

local function questCapacity(data,cache,at,closing,visible)
    local limit=integer(read(C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept),1)
    local minimum=math.max(data.activeTotal or 0,visible)
    local previous=cache.capacity
    if limit and limit>=minimum then
        data.activeCapacity,data.activeCapacityCapturedAt=limit,at
        data.activeCapacitySource="GetMaxNumQuestsCanAccept"
        cache.capacity={value=limit,capturedAt=at}
    elseif limit or (previous and previous.value<minimum) then
        -- Le total ou les ID visibles contredisent la limite. Une seconde
        -- lecture vide à la sortie ne doit pas faire revivre cette valeur.
        cache.capacity=nil
    elseif closing and previous and previous.capturedAt<=at then
        data.activeCapacity,data.activeCapacityCapturedAt=previous.value,previous.capturedAt
        data.activeCapacitySource="session-snapshot"
    end
end

local function activeQuests(data,session,at,closing,invalidXP)
    local ok,active,total,incomplete=pcall(S.Journal)
    if not ok then active,total=nil,nil end
    data.activeTotal=integer(total,0)
    if not active then
        questCapacity(data,session,at,closing,0)
        if data.activeTotal==0 then data.activeTotal=nil end
        return
    end
    local prior=session.active
    local visible={}
    for id,record in pairs(active) do
        if integer(id,1) then
            local q=questRecord(id,record,prior[id],closing,invalidXP)
            visible[#visible+1]=q
            if q.objectivesPartial and closing then data.activeCause="objectives-unavailable-during-exit" end
        else incomplete=true end
    end
    table.sort(visible,function(a,b) return a.questId<b.questId end)
    questCapacity(data,session,at,closing,#visible)
    local covered=not incomplete and #visible==data.activeTotal
    -- Une prise signalée, mais pas encore visible, contredit même un total
    -- apparemment cohérent. Un abandon ou un rendu peut lever ce doute.
    for id in pairs(session.pending) do
        if active[id] then session.pending[id]=nil
        else covered=false;data.activeCause="accepted-not-visible" end
    end
    if closing then
        for id,old in pairs(prior) do
            -- Seul un événement postérieur à la présence dans le journal
            -- explique la disparition, même pour une quête répétable.
            local rendered=turnIns[id] and turnIns[id]~=old.turnIn
            if not active[id] and not rendered then
                covered=false
                data.activeCause="partial-membership-during-exit"
                break
            end
        end
        if #visible==0 and (invalidXP or not covered or not session.activeRead) then
            if covered and session.emptyAt and session.emptyAt<=at and not next(prior) then
                data.active,data.activeVisible,data.activeCapturedAt={},0,session.emptyAt
                data.activeStatus,data.activeSource="ok","session-snapshot"
                return
            end
            data.activeTotal,data.activeCause=nil,"empty-during-exit"
            return
        end
    end
    session.emptyAt=covered and #visible==0 and at or nil
    if covered then
        session.activeRead=true
        session.active={}
    elseif data.activeTotal and data.activeTotal<=#visible then
        -- Un total artificiellement égal au nombre visible ferait croire
        -- au consommateur que l'absence de tout autre ID est certaine.
        data.activeTotal=nil
    end
    data.active,data.activeVisible,data.activeCapturedAt=visible,#visible,at
    data.activeStatus=covered and "ok" or "partial"
    for _,q in ipairs(visible) do
        if q.objectivesPartial then data.activeStatus="partial" end
        local id=q.questId
        if closing and q.objectivesPartial and prior[id] then
            session.active[id]=prior[id]
        else
            session.active[id]={record=q,turnIn=turnIns[id]}
        end
    end
end

local function completedQuests(data,session,at,closing,invalidXP,ids,previous)
    local snapshot=session.snapshot
    if type(ids)=="table" then
        local completed,seen,complete={},{},true
        local count,highest=0,0
        for key,raw in pairs(ids) do
            count=count+1
            if integer(key,1) then highest=math.max(highest,key) else complete=false end
            local id=integer(safe(raw),1)
            if not id or seen[id] then complete=false
            else
                seen[id]=true
                completed[#completed+1]=id
                session.positive[id]=true
                -- Un nouvel ID mal couvert interdit de réutiliser les négatifs
                -- du relevé précédent, sauf rendu observé pendant cette session.
                if snapshot and not snapshot.seen[id] and not session.rendered[id] then
                    session.snapshot=nil
                end
            end
        end
        if highest~=count then complete=false end
        for id in pairs(session.positive) do
            if not seen[id] then
                complete=false
                data.completedCause="incomplete-session-history"
                break
            end
        end
        if #completed==0 and previous and type(previous.data)=="table" and #previous.data>0 then
            data.completedCause="empty-contradicts-previous"
        elseif #completed==0 and (invalidXP or (closing and not snapshot)) then
            data.completedCause="empty-during-exit"
        elseif #completed==0 and (not complete or next(turnIns)) then
            data.completedCause=data.completedCause or "empty-unconfirmed"
        else
            table.sort(completed)
            data.completed=completed
            data.completedStatus=complete and "ok" or "partial"
            data.completedCapturedAt=at
            if complete then session.snapshot={data=completed,capturedAt=at,seen=seen} end
        end
    end
    snapshot=session.snapshot
    if data.completedStatus~="ok" and closing and snapshot and snapshot.capturedAt<=at then
        data.completedReadStatus=data.completedStatus
        data.completedCause=data.completedCause or "unavailable-during-exit"
        data.completed=snapshot.data
        data.completedCapturedAt=snapshot.capturedAt
        data.completedStatus="ok"
        data.completedSource="session-snapshot"
    end
end

local function previousPartial(previous,key,fallback)
    if not previous then return end
    local rows=previous[key]
    if previous[key.."Status"]=="partial" and type(rows)=="table" and next(rows) then
        return {data=rows,capturedAt=previous[key.."CapturedAt"]}
    end
    return previous[fallback]
end

local function journal(at, previous, closing, invalidXP)
    -- Réinitialisé par PLAYER_LOGIN et par tout changement de GUID.
    completeHistory=completeHistory or {active={},positive={},rendered={},inherited={},pending={}}
    local session=completeHistory
    local savedTurnIns=previous and previous.observedTurnIns
    if type(savedTurnIns)=="table" and savedTurnIns~=turnIns then
        for id,turnIn in pairs(savedTurnIns) do
            if not turnIns[id] then
                turnIns[id]=turnIn
                session.inherited[id]=turnIn
            end
        end
    end
    for id,turnIn in pairs(turnIns) do
        if turnIn~=session.inherited[id] then
            session.rendered[id],session.positive[id]=true,true
        end
    end
    local log=C_QuestLog or {}
    local data={activeStatus="unavailable",completedStatus="unavailable",observedTurnIns=turnIns}
    activeQuests(data,session,at,closing or invalidXP,invalidXP)
    local previousCompleted=lastComplete(previous,"completed","lastCompleteCompleted")
    completedQuests(data,session,at,closing,invalidXP,read(log.GetAllCompletedQuestIDs),previousCompleted)
    if data.activeStatus~="ok" then
        data.lastCompleteActive=lastComplete(previous,"active","lastCompleteActive")
        data.lastPartialActive=previousPartial(previous,"active","lastPartialActive")
    end
    if data.completedStatus~="ok" then
        data.lastCompleteCompleted=previousCompleted
        data.lastPartialCompleted=previousPartial(previous,"completed","lastPartialCompleted")
    end
    local status=(data.activeStatus=="ok" and data.completedStatus=="ok") and "ok"
        or ((data.active or data.completed or data.activeTotal or next(turnIns)) and "partial" or "unavailable")
    return section(at,status,data)
end

local function professions(at)
    local result,complete,seen,indices={},true,{},{}
    local function add(raw)
        if issecretvalue and issecretvalue(raw) then complete=false;return end
        local index=safe(raw)
        if index==nil then return end -- emplacement de métier libre
        if not integer(index,1) or indices[index] then complete=false;return end
        indices[index]=true
        local name,_,rank,cap,_,_,id=read(GetProfessionInfo,index)
        id,rank,cap=integer(id,1),integer(rank,0),integer(cap,0)
        if not id or not rank or (cap and rank>cap) then complete=false;return end
        if not cap then complete=false end
        if seen[id] then
            complete=false
            if seen[id].rank~=rank then seen[id].rank=nil end
            if seen[id].maxRank~=cap then seen[id].maxRank=nil end
            return
        end
        seen[id]={skillId=id,name=nonBlank(name),rank=rank,maxRank=cap}
        result[#result+1]=seen[id]
    end
    local native=type(GetProfessions)=="function" and type(GetProfessionInfo)=="function"
    if native then
        local valid,a,b,c,d,e,f=pcall(GetProfessions)
        if valid then add(a);add(b);add(c);add(d);add(e);add(f)
        else complete=false end
    end
    -- Une liste complémentaire fermée ou illisible ne confirme pas les absences.
    local full=S.SkillLines(result,seen)
    if full==false then complete=false end
    if #result==0 and (not complete or (not native and not full)) then
        return section(at,"unavailable",nil,"profession-read-failed")
    end
    return section(at,complete and "ok" or "partial",result)
end

local function bags(at)
    local container=type(C_Container)=="table" and C_Container or {}
    local slots,info=container.GetContainerNumSlots or GetContainerNumSlots,container.GetContainerItemInfo
    local last=integer(safe(NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4),0)
    if type(slots)~="function" or type(info)~="function" or not last or last>255 then
        return section(at,"unavailable",nil,"container-read-failed")
    end
    local result,complete,observed={},true,false
    local function inspect(bag,slot)
        local row=info(bag,slot)
        if issecretvalue and issecretvalue(row) then return end
        if row==nil then
            -- La case peut encore annoncer un objet dont la pile n'est plus lisible.
            if container.GetContainerItemID then
                local id=container.GetContainerItemID(bag,slot)
                if issecretvalue and issecretvalue(id) then return end
                if id~=nil then return end
            end
            return true
        end
        if type(row)~="table" then return end
        local id=integer(safe(row.itemID),1)
        local amount=integer(safe(row.stackCount),1)
        if not id or not amount then return end
        result[#result+1]={itemId=id,count=amount,bag=bag,slot=slot}
        return true
    end
    for bag=0,last do
        local count=integer(read(slots,bag),0)
        -- Un sac non équipé peut avoir zéro place. Le sac à dos principal
        -- sans la moindre case ne prouve en revanche pas un inventaire vide.
        if not count or count>65535 or (bag==0 and count==0) then complete=false;count=0 end
        for slot=1,count do
            local ok,readable=pcall(inspect,bag,slot)
            if ok and readable then observed=true else complete=false end
        end
    end
    if not complete and not observed then return section(at,"unavailable",nil,"container-read-failed") end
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

local function position(at, closing)
    local map=C_Map and integer(read(C_Map.GetBestMapForUnit,"player"),1)
    local vector=map and read(C_Map.GetPlayerMapPosition,map,"player")
    local zone=nonBlank(read(GetRealZoneText))
    local x,y
    if vector then x,y=read(function()return vector:GetXY()end) end
    if type(x)=="number" and type(y)=="number" and x>=0 and x<=1 and y>=0 and y<=1
        and (x~=0 or y~=0) then
        local data={uiMapId=map,x=x*100,y=y*100,zone=zone,frame="forever"}
        session.position={uiMapId=map,x=data.x,y=data.y,zone=zone,capturedAt=at}
        session.moved=false
        if closing then session.moving=false end
        return section(at,"ok",data)
    end
    local known=session.position
    if not known then
        return section(at,(map or zone) and "partial" or "unavailable",(map or zone) and {uiMapId=map,zone=zone} or nil)
    end
    if (map and map~=known.uiMapId) or (zone and zone~=known.zone) then session.moved=true end
    local data={uiMapId=map,zone=zone,lastKnownCoordinates=known}
    -- Une carte fermée ne rafraîchit pas la date de la mesure. Un déplacement
    -- non résolu interdit de reporter les coordonnées dans la position de départ.
    if closing and not session.moved and not session.moving and known.capturedAt<=at then
        data.uiMapId,data.x,data.y,data.zone,data.frame=known.uiMapId,known.x,known.y,known.zone,"forever"
        return {checkedAt=at,dataCapturedAt=known.capturedAt,status="partial",data=data,
            reason="Dernière position observée pendant la session"}
    end
    return section(at,"partial",data)
end

local function priorSection(old)
    if not old then return end
    if old.status=="ok" and old.data and not old.retained then
        return {data=old.data,dataCapturedAt=old.dataCapturedAt}
    end
    return old.lastComplete
end

-- Les piles peuvent changer de place ou fusionner. Comparer les quantités
-- par objet et les rangs par compétence, sans dépendre de l'ordre des lignes.
local function amounts(key,rows)
    local values={}
    for _,row in ipairs(rows) do
        if key=="bags" then values[row.itemId]=(values[row.itemId] or 0)+row.count
        elseif row.rank~=nil then values[row.skillId]=row.rank end
    end
    return values
end

local function diminished(key,rows,previous)
    local now=amounts(key,rows)
    for id,n in pairs(amounts(key,previous)) do
        if not now[id] or now[id]<n then return true end
    end
    return false
end

local function preserve(key,current,previous,fragile,invalidXP)
    local known=session[key]
    local partial=session[key.."Partial"]
    local reference=partial or known
    local collection=key=="bags" or key=="professions"
    if fragile and current.data and key~="identity" then
        local empty,contradiction
        if key=="money" then
            empty=current.data.copper==0
            contradiction=known and known.data.copper>0
        else
            empty=not next(current.data)
            contradiction=reference and next(reference.data)
        end
        local reason
        if empty and (invalidXP or contradiction) then
            reason="empty-during-exit"
        elseif collection and ((known and diminished(key,current.data,known.data)) or
                (partial and diminished(key,current.data,partial.data))) then
            reason="inconsistent-during-exit"
        end
        if reason then
            current.status,current.reason="unavailable",reason
            current.data,current.dataCapturedAt=nil,nil
        end
    end
    if current.status=="ok" then
        session[key]=priorSection(current)
        session[key.."Partial"]=nil
    else
        current.lastComplete=known or priorSection(previous)
        if collection then
            current.lastPartial=partial or (previous and previous.lastPartial)
            if current.data and next(current.data) then
                session[key.."Partial"]={data=current.data,dataCapturedAt=current.dataCapturedAt}
            end
        end
    end
end

local function experience(at,level,closing)
    local xp,xpMax=integer(read(UnitXP,"player"),0),integer(read(UnitXPMax,"player"),1)
    if level and sessionXP then
        -- Une lecture de sortie peut revenir au niveau précédent, même
        -- avec une barre apparemment valide. Ne jamais remplacer la mesure.
        if level<sessionXP.level then return nil,nil end
        if level>sessionXP.level then
            session.xpChanged=true
            -- Le niveau peut changer avant la mise à jour des deux compteurs.
            if xp==sessionXP.xp and xpMax==sessionXP.xpMax then return nil,nil end
        elseif closing and (xpMax~=sessionXP.xpMax or (xp and xp<sessionXP.xp)) then
            return nil,nil
        end
    end
    if not level or not xp or not xpMax or xp>=xpMax or (session.nextLevel and level~=session.nextLevel) then
        return nil,nil
    end
    session.nextLevel,session.xpChanged=nil,false
    sessionXP={level=level,xp=xp,xpMax=xpMax,capturedAt=at}
    return xp,xpMax
end

function S.CaptureCharacter(final,event)
    local guid=read(UnitGUID,"player")
    if type(guid)~="string" or not guid:match("^Player%-%d+%-%x+$") then return end
    if sessionGuid~=guid then
        resetSession(guid)
    end
    local at=time()
    local _,race=read(UnitRace,"player")
    local _,class=read(UnitClass,"player")
    local faction=read(UnitFactionGroup,"player")
    if race=="Skyborne" and faction then race="Skyborne"..faction end
    local level=integer(read(UnitLevel,"player"),1)
    local closing=final or event=="PLAYER_LEAVING_WORLD"
    local xp,xpMax=experience(at,level,closing)
    local name=read(UnitName,"player")
    local realm=nonBlank(read(GetRealmName))
    local _,build,_,interface=read(GetBuildInfo)
    local copper=integer(read(GetMoney),0)
    local previous=WoWRoadCharacterReport
    local old=type(previous)=="table" and previous.characterGuid==guid and previous.sections or {}
    local invalidXP=xp==nil
    local lastKnownXP
    if invalidXP then
        -- lastComplete peut provenir d'une autre session. Une XP mémorisée
        -- reste datée et ne vaut que pour son propre niveau.
        lastKnownXP=sessionXP
        if lastKnownXP and not session.xpChanged and lastKnownXP.capturedAt<=at then
            -- Toujours reprendre le triplet entier, daté de cette session.
            -- Un niveau supérieur ou un gain non résolu interdit le repli.
            if level==lastKnownXP.level or (closing and level and level<lastKnownXP.level)
                or (final and not level) then
                level,xp,xpMax=lastKnownXP.level,lastKnownXP.xp,lastKnownXP.xpMax
            end
        end
    end
    local sections={
        identity=section(at,(race and class and faction and level and xp and not lastKnownXP) and "ok" or "partial",
            {guid=guid,name=name,realm=realm,race=race,class=class,faction=faction,level=level,xp=xp,xpMax=xpMax,
            lastKnownXP=lastKnownXP}),
        position=position(at,closing),
        quests=journal(at,old.quests and old.quests.data,closing,invalidXP),
        professions=professions(at),
        bags=bags(at),
        spells=spells(at),
        equipment=equipment(at),
        money=section(at,copper and "ok" or "unavailable",copper and {copper=copper} or nil),
    }
    if lastKnownXP and xp~=nil then sections.identity.dataCapturedAt=lastKnownXP.capturedAt end
    for _,key in ipairs({"professions","bags","spells","equipment","money","identity"}) do
        preserve(key,sections[key],old[key],closing or invalidXP,invalidXP)
    end
    S.CollectContext(sections,old,at,event,section)
    if S.state and S.route then
        local group=S.route.groups[S.state.cursor]
        sections.wowroad=section(at,"ok",{routeId=S.route.id,revision=S.route.revision,
            group=group and group.id,navDiagnostic=S.navDiagnostic})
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

-- L'événement peut précéder la sortie de moins que le délai de regroupement.
-- Sauver immédiatement la seule rubrique concernée, sans relire tout le rapport.
local function observeChange(event,id)
    if event=="PLAYER_STARTED_MOVING" then session.moving,session.moved=true,true
    elseif event=="PLAYER_LEVEL_UP" then
        local nextLevel=integer(safe(id),1)
        -- PLAYER_XP_UPDATE peut avoir déjà livré la nouvelle barre.
        if nextLevel and sessionXP and nextLevel<=sessionXP.level then return end
        session.nextLevel,session.xpChanged=nextLevel,true
        if nextLevel and integer(read(UnitLevel,"player"),1)==nextLevel then
            experience(time(),nextLevel)
        end
    elseif event=="PLAYER_XP_UPDATE" then
        session.xpChanged=true
        experience(time(),integer(read(UnitLevel,"player"),1))
    elseif event=="PLAYER_STOPPED_MOVING" or event=="ZONE_CHANGED_NEW_AREA" then
        session.moving,session.moved=false,true
        position(time(),false)
    elseif event=="BAG_UPDATE_DELAYED" or event=="SKILL_LINES_CHANGED" or event=="PLAYER_MONEY" then
        local at=time()
        local key,current
        if event=="PLAYER_MONEY" then
            local n=integer(read(GetMoney),0)
            if not n then return end
            key,current="money",section(at,"ok",{copper=n})
        elseif event=="BAG_UPDATE_DELAYED" then
            key,current="bags",bags(at)
        else
            key,current="professions",professions(at)
        end
        local degraded=experience(at,integer(read(UnitLevel,"player"),1))==nil
        preserve(key,current,nil,degraded,degraded)
    end
end

local observer=CreateFrame("Frame")
local ready,dirty,delay,leaving=false,false,0,false
observer:SetScript("OnEvent",function(_,event,id,questId)
    if event=="PLAYER_LOGIN" then
        ready,leaving,dirty,delay=true,false,false,0
        resetSession(nil)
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
            dirty,delay,leaving=false,0,true
            S.CaptureCharacter(false,event)
            return
        end
        if event=="QUEST_TURNED_IN" and integer(safe(id),1) then turnIns[id]={at=time()} end
        if completeHistory and event=="QUEST_ACCEPTED" then
            completeHistory.emptyAt=nil
            local accepted=integer(safe(questId),1) or integer(safe(id),1)
            if accepted then completeHistory.pending[accepted]=true end
        elseif completeHistory and (event=="QUEST_REMOVED" or event=="QUEST_TURNED_IN") and integer(safe(id),1) then
            completeHistory.emptyAt=nil
            completeHistory.pending[id]=nil
        end
        if event=="PLAYER_ENTERING_WORLD" then
            leaving=false
            session.moved,session.moving=true,false
        end
        if leaving then return end
        if sessionGuid and read(UnitGUID,"player")==sessionGuid then observeChange(event,id) end
        if event=="PLAYER_ENTERING_WORLD" or event=="TAXIMAP_OPENED" or event=="TRADE_SKILL_LIST_UPDATE" or event=="TRADE_SKILL_SHOW" then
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
    "QUEST_TURNED_IN","QUEST_ACCEPTED","QUEST_REMOVED","QUEST_LOG_UPDATE","PLAYER_XP_UPDATE","PLAYER_LEVEL_UP","PLAYER_STARTED_MOVING","PLAYER_STOPPED_MOVING",
    "ZONE_CHANGED_NEW_AREA","BAG_UPDATE_DELAYED","SKILL_LINES_CHANGED",
    "PLAYER_TALENT_UPDATE","TRAIT_CONFIG_UPDATED","ACTIVE_PLAYER_SPECIALIZATION_CHANGED","UNIT_PET",
    "TAXIMAP_OPENED","HEARTHSTONE_BOUND","TRADE_SKILL_SHOW","SPELLS_CHANGED","PLAYER_EQUIPMENT_CHANGED","PLAYER_MONEY","TRADE_SKILL_LIST_UPDATE"}) do
    if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then observer:RegisterEvent(event) end
end
