local _,S=...
local read,safe=S.read,S.readable
local function number(n,min)
    if type(n)=="number" and n%1==0 and n>=min then return n end
end
local function get(t,k)
    if type(t)=="table" then return safe(t[k]) end
end
local function text(s)
    if type(s)=="string" and s:find("%S") then return s end
end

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

local function hearthstone()
    local place=text(read(GetBindLocation))
    local count=number(read(C_Item and C_Item.GetItemCount or GetItemCount,6948,false),0)
    if place or count then return {destination=place,ordinaryCount=count},place and count end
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
                if kind then view.nodes[#view.nodes+1]={nodeId=id,state=kind,name=text(get(row,"name"))} end
            end
        end
    end
    if view.masterNodeId then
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

local function recipes(at,old)
    local trade=C_TradeSkillUI or {}
    for _,name in ipairs({"IsTradeSkillLinked","IsTradeSkillGuild","IsTradeSkillGuildMember","IsNPCCrafting","IsDataSourceChanging"}) do
        if trade[name] and read(trade[name])~=false then return end
    end
    if trade.IsTradeSkillReady and not read(trade.IsTradeSkillReady) then return end
    local ids=read(trade.GetAllRecipeIDs) or read(trade.GetFilteredRecipeIDs)
    if type(ids)~="table" or #ids==0 then return end
    local base,child=read(trade.GetBaseProfessionInfo),read(trade.GetChildProfessionInfo)
    local prof=number(get(child,"professionID"),1) or number(get(base,"professionID"),1)
    local byProfession=old and old.byProfession or {}
    local prior=prof and byProfession[prof] or (not prof and old)
    local known,observed={},false
    for _,entry in ipairs(prior and prior.learned or {}) do known[entry.recipeId]=entry end
    for _,raw in ipairs(ids) do
        local id=number(safe(raw),1)
        if id and (not prof or not trade.IsRecipeInSkillLine or read(trade.IsRecipeInSkillLine,id,prof)) then
            local info=read(trade.GetRecipeInfo,id)
            local learned=get(info,"learned")
            if learned==true then
                local reagents,status=materials(trade,id)
                local entry={recipeId=id,name=text(get(info,"name")),capturedAt=at,
                    relativeDifficulty=get(info,"relativeDifficulty"),maxTrivialLevel=get(info,"maxTrivialLevel"),
                    canSkillUp=get(info,"canSkillUp"),reagents=reagents,reagentsStatus=status,
                    reagentsCapturedAt=reagents and at}
                local last=known[id]
                if status~="ok" and last and last.reagents and (not reagents or last.reagentsStatus=="ok" or last.reagentsRetained) then
                    entry.reagents,entry.reagentsCapturedAt,entry.reagentsRetained=last.reagents,last.reagentsCapturedAt,true
                end
                known[id],observed=entry,true
            elseif learned==false then known[id],observed=nil,true end
        end
    end
    if not observed then return end
    local list={}
    for _,entry in pairs(known) do list[#list+1]=entry end
    table.sort(list,function(a,b)return a.recipeId<b.recipeId end)
    if prof then
        local source=get(child,"professionID") and child or base
        byProfession[prof]={professionId=prof,baseProfessionId=get(base,"professionID"),
            parentProfessionId=get(child,"parentProfessionID"),profession=get(source,"professionName"),
            rank=get(source,"skillLevel"),maxRank=get(source,"maxSkillLevel"),capturedAt=at,learned=list}
    end
    return {professionId=prof,learned=list,byProfession=byProfession}
end

-- Les fenêtres de taxi et de métier ne sont lisibles que pendant la visite.
-- Garder la date d'observation si la fenêtre disparaît avant la déconnexion.
function S.CollectContext(sections,old,at,event,section)
    for name,collect in pairs({pet=pet,hearthstone=hearthstone,talents=talents,flightPaths=flights,recipes=recipes}) do
        local before=old[name]
        local data,full
        if name~="flightPaths" and name~="recipes" or event==nil or event=="PLAYER_LOGIN" or
            name=="flightPaths" and event=="TAXIMAP_OPENED" or name=="recipes" and event:find("TRADE_SKILL")==1 then
            data,full=collect(at,before and before.data)
        end
        if data then sections[name]=section(at,full and "ok" or "partial",data)
        elseif before and before.data then
            sections[name]={status="partial",checkedAt=at,dataCapturedAt=before.dataCapturedAt,
                data=before.data,retained=true}
        else sections[name]=section(at,"unavailable") end
    end
end
