local _,S=...
local read,safe=S.read,S.readable
local function number(n,min)
    return type(n)=="number" and n>=min and n%1==0 and n or nil
end
local function get(t,k)
    if type(t)=="table" then return safe(t[k]) end
end
local function text(s)
    if type(s)=="string" and s:find("%S") then return s end
end
S.ReportInteger,S.ReportText=number,text

function S.SkillLines(result,seen)
    local api=type(C_SkillInfo)=="table" and C_SkillInfo or {}
    if not api.GetNumSkillLines and not api.GetSkillLineInfo then return end
    local count=number(read(api.GetNumSkillLines),0)
    if not count or count>65535 or type(api.GetSkillLineInfo)~="function" then return false end
    local ok,category,listed=true,nil,{}
    local function inspect(i)
        local line=read(api.GetSkillLineInfo,i)
        if type(line)~="table" then ok=false;return end
        if get(line,"isHeader") then
            category=text(get(line,"name"))
            if get(line,"isCollapsed")~=false then ok=false end
        else
            local id=number(get(line,"skillID"),1)
            local rank=number(get(line,"rank"),0)
            local cap=number(get(line,"maxRank"),0)
            if not id or not rank or (cap and rank>cap) then ok=false;return end
            if not cap or listed[id] then ok=false end
            listed[id]=true
            local prior=seen[id]
            if prior then
                -- Les deux interfaces peuvent décrire le même métier. Seules
                -- les valeurs concordantes donnent une mesure du rang.
                if prior.rank~=rank then prior.rank=nil;ok=false end
                if prior.maxRank and cap and prior.maxRank~=cap then prior.maxRank=nil;ok=false end
            else
                seen[id]={skillId=id,rank=rank,name=text(get(line,"name")),category=category,
                    parentSkillLineId=number(get(line,"parentSkillLineID"),1),
                    skillLineCategoryId=number(get(line,"skillLineCategoryID"),1),maxRank=cap}
                result[#result+1]=seen[id]
            end
        end
    end
    for i=1,count do
        if not pcall(inspect,i) then ok=false end
    end
    return ok
end

local function talents()
    local spec,api=C_SpecializationInfo or {},C_Traits or {}
    local data={}
    local i=number(read(spec.GetSpecialization),1)
    if i then
        local id,name=read(spec.GetSpecializationInfo,i)
        data.specialization={index=i,id=id,name=text(name)}
    end
    local config=read(C_ClassTalents and C_ClassTalents.GetActiveConfigID)
    local trees=config and get(read(api.GetConfigInfo,config),"treeIDs")
    local full=i~=nil and type(trees)=="table"
    if type(trees)=="table" then
        data.learned={}
        for _,tree in ipairs(trees) do
            local nodes=read(api.GetTreeNodes,safe(tree))
            if type(nodes)~="table" then full=false
            else
                for _,node in ipairs(nodes) do
                    local info=read(api.GetNodeInfo,config,safe(node))
                    local rank=number(get(info,"activeRank"),0)
                    if not rank then full=false
                    elseif rank>0 then
                        data.learned[#data.learned+1]={treeId=safe(tree),nodeId=safe(node),rank=rank,
                            entryId=get(get(info,"activeEntry"),"entryID")}
                    end
                end
            end
        end
    end
    if next(data) then return data,full end
end

local function pet()
    local active=read(UnitExists,"pet")
    if active==false then return {active=false},true end
    if not active then return end
    local info={active=true,guid=read(UnitGUID,"pet"),name=read(UnitName,"pet"),
        family=read(UnitCreatureFamily,"pet"),level=number(read(UnitLevel,"pet"),1),spellsStatus="unavailable"}
    local api=C_SpellBook or {}
    local bank=Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet
    local n=number(read(api.HasPetSpells),0)
    if n and bank and api.GetSpellBookItemInfo then
        info.spells,info.spellsStatus={},"ok"
        local seen={}
        for i=1,n do
            local row=read(api.GetSpellBookItemInfo,i,bank)
            local id=number(get(row,"spellID"),1)
            if not id and Enum.SpellBookItemType and get(row,"itemType")==Enum.SpellBookItemType.PetAction then
                id=number(read(C_PetInfo and C_PetInfo.GetSpellForPetAction,get(row,"actionID")),1)
            end
            if not id then info.spellsStatus="partial"
            elseif not seen[id] then
                info.spells[#info.spells+1]={spellId=id,name=text(get(row,"name"))}
                seen[id]=true
            end
        end
    end
    return info,info.family and info.name and info.level and info.spellsStatus=="ok"
end

-- Valeur directe seulement. Le délai lu au rapport ne prouve jamais que
-- l'objet est prêt pendant une visite ultérieure.
function S.StoneCooldown()
    local start,duration,enabled=read(C_Item and C_Item.GetItemCooldown,6948)
    if start==nil then
        start,duration,enabled=read(C_Container and C_Container.GetItemCooldown or GetItemCooldown,6948)
    end
    if type(start)~="number" or type(duration)~="number" or duration<0
        or not (enabled==1 or enabled==true) then return nil end
    return math.max(0,start+duration-GetTime())
end

-- La destination et la quantité ne changent pas nécessairement ensemble.
-- Entre BAG_UPDATE_DELAYED et OnUpdate, les sacs peuvent être plus récents.
local function hearthstone(at,bags,session,closing,invalidXP,noPlayer,section,before)
    local place,count
    if not noPlayer then
        place=text(read(GetBindLocation))
        count=number(read(C_Item and C_Item.GetItemCount or GetItemCount,6948,false),0)
    end
    local known=session.hearthstone
    if known and place and place~=known.data.destination then session.changed.hearthstone=true end
    local bindAt,countAt,source,bindSource=at,at,"direct","direct"
    local readStatus=place and count and "ok" or (place or count) and "partial" or "unavailable"
    if (closing or invalidXP) and (count==nil or count==0) then
        if bags.status=="ok" then
            local total=0
            for _,item in ipairs(bags.data) do
                if item.itemId==6948 then total=total+item.count end
            end
            if count~=total or (invalidXP and bags.source=="session-snapshot") then
                if count==0 then readStatus="partial" end
                count,countAt,source=total,bags.dataCapturedAt,"bags"
            end
        elseif count==0 and (invalidXP or (known and known.data.ordinaryCount>0)) then
            count,readStatus=nil,place and "partial" or "unavailable"
        end
    end
    if closing and known and known.dataCapturedAt<=at then
        if not place and not session.changed.hearthstone then
            place,bindAt,bindSource=known.data.destination,known.data.bindCapturedAt,"session-snapshot"
        end
        if not count and not session.changed.bags then
            count,countAt,source=known.data.ordinaryCount,known.data.countCapturedAt,"session-snapshot"
        end
    end
    local data=(place or count) and {destination=place,ordinaryCount=count,
        bindCapturedAt=place and bindAt,bindSource=place and bindSource,
        countCapturedAt=count and countAt,countSource=count and source}
    if data and not noPlayer and count and count>0 then
        local remaining=S.StoneCooldown()
        if remaining then data.cooldownRemaining=math.ceil(remaining);data.cooldownCapturedAt=at end
    end
    local result=section(at,place and count and "ok" or data and "partial" or "unavailable",data)
    if data then result.dataCapturedAt=math.min(bindAt,countAt) end
    if result.status=="ok" then
        local fromBags=bindSource=="direct" and source=="bags"
        if readStatus~="ok" then
            result.source,result.readStatus="session-snapshot",readStatus
            if fromBags and bags.source=="direct" then result.source="bags" end
        end
        if readStatus=="ok" or fromBags then
            session.hearthstone=result
            session.changed.hearthstone=nil
        end
    elseif before then
        if before.status=="ok" and not before.retained then
            result.lastComplete={data=before.data,dataCapturedAt=before.dataCapturedAt,source=before.source}
        else result.lastComplete=before.lastComplete end
        if result.lastComplete then result.lastCompleteStatus="stale" end
    end
    return result
end

local function flights(at,old)
    local map=number(read(GetTaxiMapID),1)
    local rows=map and read(C_TaxiMap and C_TaxiMap.GetAllTaxiNodes,map)
    local states=Enum and Enum.FlightPathState
    local data=old or {}
    local view={uiMapId=map,capturedAt=at,nodes={},source="flight-map"}
    if states and type(rows)=="table" then
        for _,row in ipairs(rows) do
            local id,state=number(get(row,"nodeID"),1),number(get(row,"state"),0)
            if id and state and get(row,"isMapLayerTransition")==false then
                local kind=state==states.Current and "current" or state==states.Reachable and "reachable"
                    or state==states.Unreachable and "unreachable"
                if kind=="current" then view.masterNodeId=id end
                if kind then
                    -- Le coût se lit à l'index de la fenêtre, pas à l'ID permanent.
                    local slot=number(get(row,"slotIndex"),1)
                    local price
                    if kind=="reachable" and slot then
                        price=number(read(TaxiNodeCost,slot),0)
                        -- Un coût spécial n'est pas nécessairement gratuit.
                        if price==0 and text(get(row,"specialIconCostString")) then price=nil end
                    end
                    view.nodes[#view.nodes+1]={nodeId=id,state=kind,name=text(get(row,"name")),price=price}
                end
            end
        end
    end
    if view.masterNodeId then
        if S.taxiOpen then S.taxiView=view end
        data.byMaster=data.byMaster or {}
        data.knownByNode=data.knownByNode or {}
        data.byMaster[view.masterNodeId]=view
        data.lastMasterNodeId,data.uiMapId=view.masterNodeId,map
        for _,node in ipairs(view.nodes) do
            if node.state~="unreachable" then
                data.knownByNode[node.nodeId]={nodeId=node.nodeId,name=node.name,capturedAt=at}
            end
        end
        return data
    end
    local current
    view.source,view.nodes="taxi-frame",{}
    for i=1,number(read(NumTaxiNodes),1) or 0 do
        local kind,name=text(read(TaxiNodeGetType,i)),text(read(TaxiNodeName,i))
        if kind and name then
            view.nodes[#view.nodes+1]={name=name,state=kind:lower()}
            if kind=="CURRENT" then current=true end
        end
    end
    if current then data.lastObservation=view;return data end
end

local function ingredient(row)
    local item=number(get(row,"itemID"),1)
    if item then return {itemId=item},item end
    local currency=number(get(row,"currencyID"),1)
    if currency then return {currencyId=currency},-currency end
end

local function materials(trade,id)
    local slots=get(read(trade.GetRecipeSchematic,id,false),"reagentSlotSchematics")
    if type(slots)~="table" then return nil,"unavailable" end
    local result,status={},"ok"
    for _,row in ipairs(slots) do
        local slot={slotIndex=number(get(row,"slotIndex"),1),quantity=number(get(row,"quantityRequired"),0),
            required=get(row,"required"),options={}}
        local options=get(row,"reagents")
        if slot.slotIndex and slot.quantity and type(options)=="table" then
            local byId={}
            for _,raw in ipairs(options) do
                local opt,key=ingredient(raw)
                if opt then byId[key]=opt;slot.options[#slot.options+1]=opt else status="partial" end
            end
            for _,v in ipairs(get(row,"variableQuantities") or {}) do
                local _,key=ingredient(get(v,"reagent"))
                local quantity=number(get(v,"quantity"),0)
                if byId[key] and quantity then byId[key].quantity=quantity else status="partial" end
            end
            result[#result+1]=slot
        else status="partial" end
    end
    return result,status
end

local function recipeRank(rank,cap)
    if number(rank,0) and number(cap,1) and rank<=cap then return rank,cap end
end

local function recipeSkill(book,professions)
    if professions.retained or professions.status=="unavailable" then return end
    local parent
    for _,skill in ipairs(professions.data or {}) do
        if skill.skillId==book.professionId then return skill end
        if skill.skillId==book.baseProfessionId or skill.skillId==book.parentProfessionId
            or skill.parentSkillLineId==book.professionId then parent=skill end
    end
    return parent
end

local function recipeIndex(book)
    local result={}
    for _,entry in ipairs(book and book.learned or {}) do
        if type(entry)=="table" and number(entry.recipeId,1) then result[entry.recipeId]=entry end
    end
    return result
end

local function recipeList(entries)
    local list={}
    for _,entry in pairs(entries) do list[#list+1]=entry end
    table.sort(list,function(a,b)return a.recipeId<b.recipeId end)
    return list
end

local function mergeBooks(current,older)
    if not older then return current end
    local merged=recipeIndex(older)
    for id,row in pairs(recipeIndex(current)) do merged[id]=row end
    current.learned=recipeList(merged)
    return current
end

-- Seul byProfession fournit des preuves positives à WoWPex. Les archives
-- invalidées ne doivent jamais rejoindre les apprentissages d'un nouveau métier.
local function archiveBook(cache,id,book,reason,entries)
    local copy={}
    for k,v in pairs(book) do copy[k]=v end
    copy.rank,copy.maxRank=recipeRank(book.rank,book.maxRank)
    copy.learned,copy.retained=entries or recipeList(recipeIndex(book)),true
    copy.invalidated=reason or book.invalidated
    cache.legacy[id]=mergeBooks(copy,cache.legacy[id])
end

local function inheritedBook(cache,id,book,untilAt,migration)
    if not number(id,1) or id~=book.professionId or book.source~="trade-skill"
        or book.invalidated or not number(book.capturedAt,1) or book.capturedAt>untilAt then return end
    local copy,uncertain={},{}
    for k,v in pairs(book) do copy[k]=v end
    copy.previousSession,copy.retained,copy.learned=true,nil,{}
    for _,entry in ipairs(book.learned or {}) do
        -- Une archive J6.5 pouvait réunir plusieurs apprentissages du même
        -- métier. Seule sa dernière consultation est attribuable avec certitude.
        if type(entry)=="table" and number(entry.recipeId,1) and number(entry.capturedAt,1)
            and entry.capturedAt<=book.capturedAt and (not migration or entry.capturedAt==book.capturedAt) then
            local row={}
            for k,v in pairs(entry) do row[k]=v end
            row.previousSession=true
            copy.learned[#copy.learned+1]=row
        elseif type(entry)=="table" and number(entry.recipeId,1) then
            uncertain[#uncertain+1]=entry
        end
    end
    if #copy.learned==0 and #uncertain>0 then return end
    if #uncertain>0 then archiveBook(cache,id,book,"uncertain-date",uncertain) end
    return copy
end

-- J6.5 rangeait aussi les simples reconnexions dans les archives. Ne récupérer
-- que les livres datés et rattachés au métier des deux côtés de la reconnexion.
local function compatibleRank(book,skill)
    if skill and book.rankSource=="professions" and recipeRank(skill.rank,skill.maxRank)
        and recipeRank(book.rank,book.maxRank) then
        return skill.rank>=book.rank and skill.maxRank>=book.maxRank
    end
end

local function restoreBooks(cache,old,at)
    local before=old.recipes
    local data=before and before.data
    if not data then return end
    cache.last=data.professionId
    local untilAt=math.min(at,number(before.checkedAt,1) or at)
    for id,book in pairs(data.byProfession or {}) do
        local saved=not before.retained and (before.status=="partial" or before.status=="ok") and not book.retained
            and inheritedBook(cache,id,book,untilAt)
        if saved then cache.active[id]=saved else archiveBook(cache,id,book) end
    end
    for id,book in pairs(data.pendingByProfession or {}) do
        local saved=data.knowledgeVersion==1 and inheritedBook(cache,id,book,untilAt)
        if saved then cache.pending[id]=saved else archiveBook(cache,id,book) end
    end
    local prior=old.professions
    for id,book in pairs(data.legacyByProfession or {}) do
        local saved=not data.knowledgeVersion and not cache.active[id] and book.retained
            and before.status=="partial" and prior and prior.status=="ok"
            and before.source=="previous-observation" and before.retained and number(before.checkedAt,1)
            and number(prior.dataCapturedAt,1) and prior.dataCapturedAt<=untilAt
            and book.rankSource=="professions" and book.rankCapturedAt==book.capturedAt
            and compatibleRank(book,recipeSkill(book,prior)) and inheritedBook(cache,id,book,prior.dataCapturedAt,true)
        if saved then
            saved.checkRank=true
            cache.pending[id]=saved
        else archiveBook(cache,id,book) end
    end
    if data.learned and (not data.professionId or not (data.byProfession or {})[data.professionId]) then
        archiveBook(cache,data.professionId or "unknown",{professionId=data.professionId,
            capturedAt=before.dataCapturedAt,learned=data.learned})
    end
end

-- Invalider dès la disparition attestée du métier, même si deux changements
-- surviennent avant la capture regroupée. Une fenêtre partielle ne suffit pas.
function S.CheckRecipeSkills(session,professions)
    local cache=session.recipeBooks
    if not cache or professions.status~="ok" or professions.retained then return end
    for _,books in ipairs({cache.active,cache.pending}) do
        for id,book in pairs(books) do
            local skill=recipeSkill(book,professions)
            local compatible=compatibleRank(book,skill)
            if not skill or compatible==false then
                archiveBook(cache,id,book,skill and "rank-conflict" or "profession-lost")
                books[id]=nil
            elseif books==cache.pending and (not book.checkRank or compatible) then
                book.checkRank=nil
                local current=cache.active[id]
                cache.active[id]=current and mergeBooks(current,book) or book
                books[id]=nil
            end
        end
    end
end

local function removeObserved(books,prof,base,seen,includeCurrent)
    for key,book in pairs(books) do
        local family=book.parentProfessionId or book.baseProfessionId or key
        if (key~=prof or includeCurrent) and (key==prof or family==base) then
            local entries=book.learned
            local n=0
            for _,row in ipairs(entries) do
                if not seen[row.recipeId] then n=n+1;entries[n]=row end
            end
            for i=#entries,n+1,-1 do entries[i]=nil end
            if n==0 then books[key]=nil end
        end
    end
end

local function recipes(at,cache,professions)
    local trade=C_TradeSkillUI or {}
    for _,name in ipairs({"IsTradeSkillLinked","IsTradeSkillGuild","IsTradeSkillGuildMember","IsNPCCrafting","IsDataSourceChanging"}) do
        if trade[name] and read(trade[name])~=false then return end
    end
    if trade.IsTradeSkillReady and not read(trade.IsTradeSkillReady) then return end
    local ids=read(trade.GetAllRecipeIDs) or read(trade.GetFilteredRecipeIDs)
    if type(ids)~="table" or #ids==0 then return end
    local base,child=read(trade.GetBaseProfessionInfo),read(trade.GetChildProfessionInfo)
    local childId=number(get(child,"professionID"),1)
    local baseId=number(get(base,"professionID"),1)
    local parentId=number(get(child,"parentProfessionID"),1)
    local prof=childId or baseId
    if not prof then return end
    local known,older=recipeIndex(cache.active[prof]),recipeIndex(cache.legacy[prof])
    local pending=cache.pending[prof] and recipeIndex(cache.pending[prof])
    local seen={}
    for _,raw in ipairs(ids) do
        local id=number(safe(raw),1)
        if id and (not trade.IsRecipeInSkillLine or read(trade.IsRecipeInSkillLine,id,prof)) then
            local info=read(trade.GetRecipeInfo,id)
            local learned=get(info,"learned")
            if learned==true or learned==false then seen[id]=true end
            if learned==true then
                local reagents,status=materials(trade,id)
                local entry={recipeId=id,name=text(get(info,"name")),capturedAt=at,
                    relativeDifficulty=get(info,"relativeDifficulty"),maxTrivialLevel=get(info,"maxTrivialLevel"),
                    canSkillUp=get(info,"canSkillUp"),reagents=reagents,reagentsStatus=status,
                    reagentsCapturedAt=reagents and at}
                local last=known[id] or pending and pending[id] or older[id]
                if status~="ok" and last and last.reagents and (not reagents or last.reagentsStatus=="ok" or last.reagentsRetained) then
                    entry.reagents,entry.reagentsCapturedAt,entry.reagentsRetained=last.reagents,last.reagentsCapturedAt,true
                end
                known[id]=entry
            elseif learned==false then known[id]=nil end
        end
    end
    if not next(seen) then return end
    -- Un même sort peut avoir été relevé sous la clé du parent ou de
    -- l'enfant. Seules les réponses explicites remplacent les anciennes lignes.
    local family=parentId or baseId or prof
    removeObserved(cache.active,prof,family,seen)
    removeObserved(cache.pending,prof,family,seen,true)
    removeObserved(cache.legacy,prof,family,seen,true)
    local source=childId and child or base
    local book={professionId=prof,baseProfessionId=baseId,
        parentProfessionId=parentId,profession=text(get(source,"professionName")),
        source="trade-skill",status="partial",capturedAt=at,learned=recipeList(known)}
    -- Forever renvoie parfois 0/0 dans la fenêtre. La ligne de compétence
    -- déjà lue dans cette capture est prioritaire, avec sa propre date.
    local skill=recipeSkill(book,professions)
    if skill then
        book.profession=book.profession or skill.name
        book.rank,book.maxRank=recipeRank(skill.rank,skill.maxRank)
    end
    if book.rank then
        book.rankSource,book.rankCapturedAt="professions",professions.dataCapturedAt
    else
        book.rank,book.maxRank=recipeRank(get(source,"skillLevel"),get(source,"maxSkillLevel"))
        if book.rank then book.rankSource,book.rankCapturedAt="trade-skill",at end
    end
    cache.active[prof],cache.last=book,prof
    return book
end

local function recipeSection(at,old,event,session,professions,section)
    local cache=session.recipeBooks
    if not cache then
        cache={active={},legacy={},pending={}}
        session.recipeBooks=cache
        restoreBooks(cache,old,at)
    end
    S.CheckRecipeSkills(session,professions)
    local direct
    if not event or event=="PLAYER_LOGIN" or event:find("TRADE_SKILL")==1 then
        direct=recipes(at,cache,professions)
    end
    if direct then S.CheckRecipeSkills(session,professions) end
    local latest
    for id,book in pairs(cache.active) do
        if book.capturedAt>at then
            archiveBook(cache,id,book,"future-date")
            cache.active[id]=nil
        elseif (event=="NO_PLAYER" or not event) and session.changed.professions
                and book~=direct and not recipeSkill(book,professions) then
            local pending=cache.pending[id]
            if pending and pending.checkRank then
                book.checkRank=true
                book.rank,book.maxRank=pending.rank,pending.maxRank
                book.rankSource,book.rankCapturedAt=pending.rankSource,pending.rankCapturedAt
            end
            cache.pending[id]=mergeBooks(book,pending)
            cache.active[id]=nil
        elseif not latest or book.capturedAt>latest.capturedAt
                or book.capturedAt==latest.capturedAt and id==cache.last then latest=book end
    end
    local legacy=next(cache.legacy) and cache.legacy or nil
    local pending=next(cache.pending) and cache.pending or nil
    if not latest and not legacy and not pending then return section(at,"unavailable") end
    local data={knowledgeVersion=1,legacyByProfession=legacy,pendingByProfession=pending}
    local result=section(at,"partial",data)
    if latest then
        data.professionId,data.learned,data.byProfession=latest.professionId,latest.learned,cache.active
        result.dataCapturedAt=latest.capturedAt
        result.source=latest==direct and "trade-skill" or latest.previousSession and "known-recipes" or "session-snapshot"
    else
        result.retained,result.source=true,"previous-observation"
        result.dataCapturedAt=nil
        for _,books in ipairs({cache.legacy,cache.pending}) do
            for _,book in pairs(books) do
                if book.capturedAt and (not result.dataCapturedAt or book.capturedAt>result.dataCapturedAt) then
                    result.dataCapturedAt=book.capturedAt
                end
            end
        end
    end
    if not latest or latest~=direct then result.readStatus="unavailable" end
    return result
end

function S.CollectContext(sections,old,at,event,section,session,preserve,closing,invalidXP,noPlayer)
    local fragile=closing or invalidXP
    sections.hearthstone=hearthstone(at,sections.bags,session,closing,invalidXP,noPlayer,section,old.hearthstone)
    for name,collect in pairs({pet=pet,talents=talents}) do
        local data,full
        if not noPlayer then data,full=collect() end
        local known=session[name]
        if fragile and name=="pet" and data and not data.active and known and known.data.active
            and not session.changed.pet then data,full=nil,nil end
        local current=section(at,full and "ok" or data and "partial" or "unavailable",data)
        preserve(name,current,old[name],closing,invalidXP)
        sections[name]=current
    end
    -- Les fenêtres de taxi et de métier ne sont lisibles que pendant la visite.
    local before=old.flightPaths
    local view
    if not noPlayer and (not event or event=="PLAYER_LOGIN" or event=="TAXIMAP_OPENED"
        or event=="TAXI_NODE_STATUS_CHANGED" or (S.taxiOpen and event=="UPDATE")) then
        if S.taxiOpen then S.taxiView=nil end
        view=flights(at,before and before.data)
    end
    if view then
        session.flightAt=at
        sections.flightPaths=section(at,"partial",view)
    elseif before and before.data then
        local recent=session.flightAt and session.flightAt<=at
        sections.flightPaths={status="partial",checkedAt=at,dataCapturedAt=before.dataCapturedAt,
            data=before.data,retained=not recent,source=recent and "session-snapshot" or "previous-observation",
            readStatus="unavailable"}
    else sections.flightPaths=section(at,"unavailable") end
    sections.recipes=recipeSection(at,old,noPlayer and "NO_PLAYER" or event,session,sections.professions,section)
end
