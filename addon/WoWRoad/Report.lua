local _, S = ...
local read, safe = S.read, S.readable
local integer, nonBlank = S.ReportInteger, S.ReportText
local turnIns,sessionGuid,completeHistory = {},nil,nil
local sessionXP,session=nil,{changed={}}
local function resetSession(guid)
    turnIns,completeHistory,sessionGuid,sessionXP,session={},nil,guid,nil,{changed={}}
end

local function section(at, status, data, reason)
    return {checkedAt=at, dataCapturedAt=data and at or nil, status=status, data=data, reason=reason,
        source=data and "direct" or nil}
end

local function lastReading(previous,key,status,fallback)
    if not previous then return end
    local rows=previous[key]
    if previous[key.."Status"]==status and (status=="ok" or (type(rows)=="table" and next(rows))) then
        return {data=rows,capturedAt=previous[key.."CapturedAt"]}
    end
    return previous[fallback]
end

local function questRecord(id,record,prior,closing,invalidXP)
    local ok,q=pcall(S.Quest,id,true)
    if not ok then q={objectivesPartial=true} end
    local before=prior and prior.record
    local oldRows=before and before.objectives or {}
    local rows={}
    -- Un progrès réel, même sur une seule ligne, interdit de rétablir
    -- l'ensemble du journal précédent. Comparer avant de filtrer les valeurs de sortie.
    local changed=not before or (q.ready and not before.readyForTurnIn)
        or (q.ready==false and before.readyForTurnIn and q.rows and #q.rows>0)
    for i,row in ipairs(q.rows or {}) do
        local count,need=integer(row.count,0),integer(row.need,1)
        local done,old=row.finished,oldRows[i]
        if not old or (count and count~=old.fulfilled) or (need and need~=old.required)
            or (done~=nil and done~=old.finished) then changed=true end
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
        if #rows<#oldRows or (invalidXP and #rows==0) or (before and before.readyForTurnIn and not q.ready)
            or (before and before.readyForTurnIn~=nil and q.ready==nil) then
            q.objectivesPartial=true
        end
        if q.objectivesPartial then
            if q.ready==false then q.ready=nil end
            if #rows==0 then q.rows=nil end
        end
    end
    return {questId=id,title=safe(record.title),readyForTurnIn=q.ready,
        objectives=q.rows and rows or nil,objectivesPartial=q.objectivesPartial},changed
end

local function questCapacity(data,cache,at,closing,visible,noPlayer)
    local limit
    if not noPlayer then limit=integer(read(C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept),1) end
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

local function activeQuests(data,session,at,closing,invalidXP,noPlayer)
    local ok,active,total,incomplete
    if not noPlayer then ok,active,total,incomplete=pcall(S.Journal) end
    if not ok then active,total=nil,nil end
    data.activeTotal=integer(total,0)
    if not active then
        local snapshot=session.activeSnapshot
        if snapshot and data.activeTotal and data.activeTotal~=#snapshot.data then session.activeSnapshot=nil end
        questCapacity(data,session,at,closing,session.activeSnapshot and #session.activeSnapshot.data or 0,noPlayer)
        if data.activeTotal==0 then data.activeTotal=nil end
        data.activeCause=noPlayer and "player-unavailable" or "journal-read-failed"
        return
    end
    local prior=session.active
    local visible={}
    for id,record in pairs(active) do
        if integer(id,1) then
            local q,changed=questRecord(id,record,prior[id],closing,invalidXP)
            if changed then session.activeSnapshot=nil end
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
    end
    -- Ne pas remplacer un journal amputé par une ancienne liste d'ID.
    if not covered or (session.activeSnapshot and #visible~=#session.activeSnapshot.data) then
        session.activeSnapshot=nil
    end
    if closing and #visible==0 and (invalidXP or not covered or not session.activeRead) then
        data.activeTotal,data.activeCause=nil,"empty-during-exit"
        return
    end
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
        if (closing or session.activeSnapshot) and q.objectivesPartial and prior[id] then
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

local function journal(at, previous, closing, invalidXP, noPlayer)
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
    activeQuests(data,session,at,closing or invalidXP,invalidXP,noPlayer)
    local snapshot=session.activeSnapshot
    if data.activeStatus=="ok" then
        session.activeSnapshot={data=data.active,capturedAt=at}
    elseif closing and snapshot and snapshot.capturedAt<=at then
        -- Les ID et compteurs encore lisibles concordent, ou le journal
        -- est totalement inaccessible. Ne pas redater les objectifs.
        data.activeReadStatus=data.activeStatus
        if data.active then data.lastPartialActive={data=data.active,capturedAt=at} end
        data.active,data.activeCapturedAt=snapshot.data,snapshot.capturedAt
        data.activeTotal,data.activeVisible=#snapshot.data,#snapshot.data
        data.activeStatus,data.activeSource="ok","session-snapshot"
    end
    local previousCompleted=lastReading(previous,"completed","ok","lastCompleteCompleted")
    local ids
    if noPlayer then data.completedCause="player-unavailable"
    else ids=read(log.GetAllCompletedQuestIDs) end
    completedQuests(data,session,at,closing,invalidXP,ids,previousCompleted)
    if data.activeStatus~="ok" then
        data.lastCompleteActive=lastReading(previous,"active","ok","lastCompleteActive")
        data.lastPartialActive=lastReading(previous,"active","partial","lastPartialActive")
    end
    if data.completedStatus~="ok" then
        data.lastCompleteCompleted=previousCompleted
        data.lastPartialCompleted=lastReading(previous,"completed","partial","lastPartialCompleted")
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

local function position(at, closing, noPlayer)
    local map=not noPlayer and C_Map and integer(read(C_Map.GetBestMapForUnit,"player"),1) or nil
    local vector=map and read(C_Map.GetPlayerMapPosition,map,"player")
    local zone=not noPlayer and nonBlank(read(GetRealZoneText)) or nil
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
            source="session-snapshot",readStatus=(map or zone) and "partial" or "unavailable",
            reason="Dernière position observée pendant la session"}
    end
    return section(at,"partial",data)
end

local function priorSection(old)
    if not old then return end
    if old.status=="ok" and old.data and not old.retained then
        return {data=old.data,dataCapturedAt=old.dataCapturedAt,source=old.source}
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

local function stockChanged(rows,previous)
    local remaining=amounts("bags",previous)
    for _,row in ipairs(rows) do
        local n=(remaining[row.itemId] or 0)-row.count
        if n<0 then return true end
        remaining[row.itemId]=n>0 and n or nil
    end
    return next(remaining)~=nil
end

-- Une ligne nouvelle ou modifiée, même dans une lecture incomplète,
-- empêche de présenter le relevé précédent comme encore valable.
local identifiers={professions="skillId",spells="spellId",equipment="slot",talents="nodeId"}
local function conflicts(key,rows,prior)
    if key=="pet" then
        if rows.active~=prior.active or (rows.guid and rows.guid~=prior.guid) then return true end
        return rows.spells and conflicts("spells",rows.spells,prior.spells or {})
    end
    if key=="talents" then
        local id=rows.specialization and rows.specialization.id
        if id and id>0 and (not prior.specialization or prior.specialization.id~=id) then return true end
        rows,prior=rows.learned or {},prior.learned or {}
    end
    local field=identifiers[key]
    if not field and key~="bags" then return false end
    local index={}
    local function id(row)
        if field then return row[field] end
        return row.bag*65536+row.slot
    end
    for _,row in ipairs(prior) do index[id(row)]=row end
    for _,row in ipairs(rows) do
        local old=index[id(row)]
        if not old or row.itemId~=old.itemId or row.count~=old.count or row.entryId~=old.entryId or
            (key=="professions" and not row.rank) or
            (row.rank and row.rank~=old.rank) or (row.maxRank and row.maxRank~=old.maxRank) then return true end
    end
    return false
end

local function preserve(key,current,previous,closing,invalidXP)
    local known=session[key]
    local partial=session[key.."Partial"]
    local reference=partial or known
    local collection=key=="bags" or key=="professions"
    local rows=current.data
    local fragile=closing or invalidXP
    if fragile and rows and (collection or key=="equipment" or key=="spells" or key=="money") then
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
        elseif current.status=="ok" and known and (key=="equipment" or key=="spells") and #rows<#known.data
            and not session.changed[key] then
            reason="inconsistent-during-exit"
        end
        if reason then
            current.status,current.reason="unavailable",reason
            current.data,current.dataCapturedAt,current.source=nil,nil,nil
        end
    end
    if current.status=="ok" then
        session[key]=priorSection(current)
        session.changed[key]=nil
        session[key.."Partial"]=nil
    else
        if known and rows and conflicts(key,rows,known.data) then session.changed[key]=true end
        current.lastComplete=known or priorSection(previous)
        if collection then
            current.lastPartial=partial or (previous and previous.lastPartial)
            if current.data and next(current.data) then
                session[key.."Partial"]={data=current.data,dataCapturedAt=current.dataCapturedAt}
            end
        elseif (key=="pet" or key=="talents") and previous and not current.data then
            if previous.status=="partial" and previous.data then
                current.lastPartial={data=previous.data,dataCapturedAt=previous.dataCapturedAt}
            else current.lastPartial=previous.lastPartial end
        end
        -- lastComplete peut provenir du disque. Seul le cache de ce login
        -- (même GUID) peut certifier une mesure après l'échec de sortie.
        if closing and key~="identity" and known and known.dataCapturedAt<=current.checkedAt
            and not session.changed[key] then
            current.readStatus,current.readReason=current.status,current.reason
            current.source,current.status,current.reason="session-snapshot","ok",nil
            current.data,current.dataCapturedAt=known.data,known.dataCapturedAt
        elseif session.changed[key] then
            current.fallbackBlocked="unresolved-change"
        end
        if current.lastComplete and current.source~="session-snapshot" then
            current.lastCompleteStatus="stale"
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
    local noPlayer=type(guid)~="string" or not guid:match("^Player%-%d+%-%x+$")
    if noPlayer then
        if not final or not sessionGuid then return end
        guid=sessionGuid
    end
    if sessionGuid~=guid then
        resetSession(guid)
    end
    local at=time()
    local closing=final or event=="PLAYER_LEAVING_WORLD" or event=="PLAYER_CAMPING" or event=="PLAYER_QUITING"
    local race,class,faction,level,xp,xpMax,name,realm,copper
    if not noPlayer then
        race=select(2,read(UnitRace,"player"))
        class=select(2,read(UnitClass,"player"))
        faction=read(UnitFactionGroup,"player")
        if race=="Skyborne" and faction then race="Skyborne"..faction end
        level=integer(read(UnitLevel,"player"),1)
        xp,xpMax=experience(at,level,closing)
        name,realm=read(UnitName,"player"),nonBlank(read(GetRealmName))
        copper=integer(read(GetMoney),0)
    end
    local _,build,_,interface=read(GetBuildInfo)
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
    local function collect(fn)
        if noPlayer then return section(at,"unavailable",nil,"player-unavailable") end
        return fn(at)
    end
    local sections={
        identity=section(at,(race and class and faction and level and xp and not lastKnownXP) and "ok" or "partial",
            {guid=guid,name=name,realm=realm,race=race,class=class,faction=faction,level=level,xp=xp,xpMax=xpMax,
            lastKnownXP=lastKnownXP}),
        position=position(at,closing,noPlayer),
        quests=journal(at,old.quests and old.quests.data,closing,invalidXP,noPlayer),
        professions=collect(professions),
        bags=collect(bags),
        spells=collect(spells),
        equipment=collect(equipment),
        money=section(at,copper and "ok" or "unavailable",copper and {copper=copper} or nil),
    }
    local identity=sections.identity
    if lastKnownXP and xp~=nil then
        identity.dataCapturedAt=lastKnownXP.capturedAt
        identity.source,identity.readStatus="session-snapshot",noPlayer and "unavailable" or "partial"
    end
    if closing and identity.status~="ok" and session.identity then
        local known=session.identity
        for _,field in ipairs({"name","realm","race","class","faction"}) do
            if not identity.data[field] and known.data[field] and known.dataCapturedAt<=at then
                identity.data[field]=known.data[field]
                identity.identitySource,identity.identityCapturedAt="session-snapshot",known.dataCapturedAt
            end
        end
    end
    for _,key in ipairs({"professions","bags","spells","equipment","money","identity"}) do
        preserve(key,sections[key],old[key],closing,invalidXP)
    end
    S.CollectContext(sections,old,at,event,section,session,preserve,closing,invalidXP,noPlayer)
    if S.state and S.route then
        local group=S.route.groups[S.state.cursor]
        local transports
        if S.state.transport and next(S.state.transport) then
            transports={}
            for id,status in pairs(S.state.transport) do transports[id]=status end
        end
        sections.wowroad=section(at,"ok",{routeId=S.route.id,revision=S.route.revision,
            group=group and group.id,navDiagnostic=S.navDiagnostic,
            transports=transports})
    end
    WoWRoadCharacterReport={
        schema="wowroad.character-report/2",
        addonVersion=nonBlank(read(C_AddOns and C_AddOns.GetAddOnMetadata,"WoWRoad","Version")),
        characterGuid=guid,
        capturedAt=at,
        finalizedAt=final and at or nil,
        captureEvent=final and "PLAYER_LOGOUT" or event or "manual",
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
        if key=="bags" and completeHistory and completeHistory.activeSnapshot then
            local old=session.bags
            if not old or current.status~="ok" or stockChanged(current.data,old.data) then
                completeHistory.activeSnapshot=nil
            end
        end
        preserve(key,current,nil,false,degraded)
        if key=="professions" then S.CheckRecipeSkills(session,current) end
    end
end

-- Bloquer le repli dès le signal, même si le dernier OnUpdate est annulé.
-- Une lecture complète ultérieure lève le doute sur sa seule rubrique.
local changeKeys={
    BAG_UPDATE_DELAYED="bags",SKILL_LINES_CHANGED="professions",PLAYER_MONEY="money",
    SPELLS_CHANGED="spells",PLAYER_EQUIPMENT_CHANGED="equipment",UNIT_PET="pet",
    PLAYER_TALENT_UPDATE="talents",TRAIT_CONFIG_UPDATED="talents",
    ACTIVE_PLAYER_SPECIALIZATION_CHANGED="talents",HEARTHSTONE_BOUND="hearthstone",
}
local observer=CreateFrame("Frame")
local ready,dirty,delay,leaving=false,false,0,false
observer:SetScript("OnEvent",function(_,event,id,questId)
    if event=="PLAYER_LOGIN" then
        ready,leaving,dirty,delay=true,false,false,0
        S.taxiOpen,S.taxiView=false,nil
        resetSession(nil)
        S.CaptureCharacter(false,event)
    elseif ready then
        if event=="TAXIMAP_OPENED" then S.taxiOpen,S.taxiView=true,nil
        elseif event=="TAXIMAP_CLOSED" or event=="PLAYER_LEAVING_WORLD" then S.taxiOpen=false end
        if event=="PLAYER_LOGOUT" then
            ready,dirty,delay=false,false,0
            S.CaptureCharacter(true)
            return
        end
        if event=="PLAYER_LEAVING_WORLD" then
            dirty,delay,leaving=false,0,true
            S.CaptureCharacter(false,event)
            return
        end
        if event=="LOGOUT_CANCEL" then
            dirty=dirty or leaving
            leaving,session.exiting=false,nil
            return
        end
        if event=="PLAYER_CAMPING" or event=="PLAYER_QUITING" then
            if not leaving and not session.exiting then
                session.exiting=true
                if S.CaptureCharacter(false,event) then dirty,delay=false,0 end
            end
            return
        end
        local key=changeKeys[event]
        if key then session.changed[key]=true end
        if completeHistory and (event=="QUEST_LOG_UPDATE" or event=="QUEST_ACCEPTED"
            or event=="QUEST_REMOVED" or event=="QUEST_TURNED_IN") then
            completeHistory.activeSnapshot=nil
        end
        if event=="QUEST_TURNED_IN" and integer(safe(id),1) then turnIns[id]={at=time()} end
        if completeHistory and event=="QUEST_ACCEPTED" then
            local accepted=integer(safe(questId),1) or integer(safe(id),1)
            if accepted then completeHistory.pending[accepted]=true end
        elseif completeHistory and (event=="QUEST_REMOVED" or event=="QUEST_TURNED_IN") and integer(safe(id),1) then
            completeHistory.pending[id]=nil
        end
        if event=="PLAYER_ENTERING_WORLD" then
            leaving,session.exiting=false,nil
            session.moved,session.moving=true,false
        end
        if leaving or not sessionGuid or read(UnitGUID,"player")~=sessionGuid then
            if event=="PLAYER_XP_UPDATE" or event=="PLAYER_LEVEL_UP" then session.xpChanged=true end
            if event=="PLAYER_STARTED_MOVING" or event=="ZONE_CHANGED_NEW_AREA" then session.moved=true end
            if key=="bags" and completeHistory then completeHistory.activeSnapshot=nil end
            if leaving then return end
        else observeChange(event,id) end
        if event=="PLAYER_ENTERING_WORLD" or event=="TAXIMAP_OPENED" or event=="TAXI_NODE_STATUS_CHANGED"
            or event=="TRADE_SKILL_LIST_UPDATE" or event=="TRADE_SKILL_SHOW" then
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
    "PLAYER_CAMPING","PLAYER_QUITING","LOGOUT_CANCEL",
    "QUEST_TURNED_IN","QUEST_ACCEPTED","QUEST_REMOVED","QUEST_LOG_UPDATE","PLAYER_XP_UPDATE","PLAYER_LEVEL_UP","PLAYER_STARTED_MOVING","PLAYER_STOPPED_MOVING",
    "ZONE_CHANGED_NEW_AREA","BAG_UPDATE_DELAYED","SKILL_LINES_CHANGED",
    "PLAYER_TALENT_UPDATE","TRAIT_CONFIG_UPDATED","ACTIVE_PLAYER_SPECIALIZATION_CHANGED","UNIT_PET",
    "TAXIMAP_OPENED","TAXIMAP_CLOSED","TAXI_NODE_STATUS_CHANGED","HEARTHSTONE_BOUND","TRADE_SKILL_SHOW","SPELLS_CHANGED","PLAYER_EQUIPMENT_CHANGED","PLAYER_MONEY","TRADE_SKILL_LIST_UPDATE"}) do
    if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then observer:RegisterEvent(event) end
end
