local _, S = ...
local route = S.route
S.Nav = {danger={}}
function S.Log(message) S.navDiagnostic=message end
WoWRoadContext = S
if type(route)~="table" or route.schema~="wowroad.route/1" then return end
local byId,questTitles = {},{}
for _, g in ipairs(route.groups) do
    for _, list in ipairs({g.objectives, g.craft, g.optionalAccepts or {}}) do
        for _, o in ipairs(list) do
            byId[o.id] = o
            if o.questId and (o.kind=="accept" or o.kind=="turnin") and not o.itemRef then
                questTitles[o.questId]=o.label:gsub("^Prends? ",""):gsub("^Prendre ",""):gsub("^Rends? ",""):gsub("^Rendre ",""):gsub(" — .*$","")
            end
        end
    end
end
S.byId,S.questTitles = byId,questTitles

function S.BookEligible(obs,skill,cap,minLevel)
    if not obs.level or obs.level<minLevel then return false,"niveau "..minLevel.." requis" end
    local rank=obs.skills[skill]
    if rank and rank>=cap then return false,"plafond du livre atteint" end
    if rank and rank>0 then return true end
    if obs.freePrimary==nil then return false,"places de métiers principaux à vérifier" end
    if obs.freePrimary==0 then return false,"deux métiers principaux déjà appris" end
    return true
end

function S.Open(character)
    local key = route.id .. "/" .. route.revision
    character.routes = character.routes or {}
    character.routes[key] = character.routes[key] or {
        cursor = 1, groups = {}, manual = {}, pending = {}, craft = true, events = {}, history = {}
    }
    S.state = character.routes[key]
    S.state.products = S.state.products or {}
end

function S.Restart()
    local st=S.state
    st.cursor,st.selected,st.detour=1,nil,nil
    st.groups,st.manual,st.pending,st.products={},{},{},{}
    S.ResetWaypoints()
    S.Record("reprise",1)
end

function S.Pending(o) return S.state.pending[o.id] end

function S.Record(kind, value)
    local events = S.state.events
    events[#events+1] = {at=time(), kind=kind, value=value}
    if #events > 300 then table.remove(events,1) end
end

function S.Evaluate(o, obs)
    local done, count, need, note
    local q = (obs.quests or {})[o.questId]
    if S.state.manual[o.id] then return true,nil,nil,"confirmé" end
    if o.kind=="accept" or o.kind=="turnin" or o.kind=="objective" or (o.kind=="manual" and o.questId) then
        if S.state.history[o.questId] or (q and q.turned) then return true,nil,nil,"rendue" end
        if o.kind=="accept" then
            done=q and q.active
            if obs.level and o.minLevel>obs.level then note="niveau "..o.minLevel.." requis · rendre les quêtes disponibles" end
        elseif o.kind=="turnin" then done=q and q.turned
        elseif o.kind=="manual" then
            if q and q.ready==true then return true,nil,nil,"prête à rendre" end
        elseif q then
            local row=q.rows and q.rows[o.index]
            if row then done,count,need=row.finished,row.count,row.need end
            if q.ready then done=true end
        end
    elseif o.kind=="level" then count,need=obs.level,o.quantity
    elseif o.kind=="arrive" then
        done=S.Arrived and S.Arrived(o.point,obs.position)
    elseif o.kind=="skill" then count,need=obs.skills[o.skill],o.quantity
    elseif o.kind=="book" then
        count,need=obs.items[o.item],1
        local ok,reason=S.BookEligible(obs,o.skill,o.cap,o.minLevel)
        if count and count>0 then note=ok and "utiliser depuis les sacs" or reason
        elseif (obs.skills[o.skill] or 0)>0 then done=true;note="métier appris"
        else note="vérifier comment obtenir le livre" end
        if done==nil then done=false end
    elseif o.kind=="recipe" then
        local known=obs.recipes[o.recipe]
        done=known==true
        if not done then
            note=(obs.items[o.item] or 0)>0 and "apprendre la recette depuis les sacs" or "vérifier le stock du vendeur"
        end
    elseif o.kind=="item" or o.kind=="product" then
        count,need=obs.items[o.item],o.quantity
        if o.recipe and S.state.products[o.id] then done=true;note="produit déjà observé" end
        if o.recipe and not done and (count or 0)<need then
            local parts={}
            for _,m in ipairs(o.materials) do
                local n=obs.items[m.item]
                parts[#parts+1]="#"..m.item.." "..(n or "?").."/"..m.quantity
            end
            local known=obs.recipes[o.recipe]
            local status=known==true and "recette connue" or (known==false and "recette à apprendre" or "recette à vérifier")
            local enough=true
            for _,m in ipairs(o.materials) do
                if (obs.items[m.item] or 0)<m.quantity then enough=false end
            end
            if o.minSkill and (obs.skills[o.skill] or 0)<o.minSkill then status="compétence à acquérir"
            elseif enough and known then status="fabrication manuelle possible" end
            note=status.." · "..table.concat(parts,", ")
        elseif (count or 0)<need then
            if o.minSkill and (obs.skills[o.skill] or 0)<o.minSkill then note="métier à apprendre"
            elseif o.tool and (obs.items[o.tool] or 0)==0 then note="outil manquant" end
        end
    end
    if done==nil and count~=nil and need and need>0 and o.kind~="objective" then done=count>=need end
    return done,count,need,note
end

-- A stop containing only optional pickups never holds the cursor. Keep
-- its offers visible on the actual leg, only while passing their location.
local function localOffers(cursor,pos)
    local offers={}
    local first=cursor-1
    while first>0 and #route.groups[first].objectives==0 do first=first-1 end
    for i=math.max(first,1),math.min(cursor,#route.groups) do
        local g=route.groups[i]
        if S.state.groups[g.id]~="skipped" then
            for _,o in ipairs(g.optionalAccepts or {}) do
                local p=o.point
                if (not p and i==cursor) or (p and pos and pos.map==p.uiMapId and S.Arrived(p,pos)) then
                    offers[#offers+1]=o
                end
            end
        end
    end
    return offers
end

function S.OffersChanged()
    if not S.watchOffers then return false end
    local nextOffers=localOffers(S.state.cursor,S.Position())
    if #nextOffers~=#S.localOffers then return true end
    for i,o in ipairs(nextOffers) do if S.localOffers[i]~=o then return true end end
    return false
end

function S.Refresh(obs)
    local st=S.state
    S.obs=obs
    S.rows={}
    S.opportunities={}
    while route.groups[st.cursor] do
        local g=route.groups[st.cursor]
        local complete=true
        for _,o in ipairs(g.objectives) do
            local done,count,need,note=S.Evaluate(o,obs)
            local locked=false
            for _,id in ipairs(o.requires or {}) do
                if not S.Evaluate(byId[id],obs) then locked=true end
            end
            S.rows[o.id]={done=done,count=count,need=need,note=note,locked=locked}
            if not done then complete=false end
        end
        -- Un passage déjà dépassé est attesté par les quêtes du secteur desservi.
        if g.type=="travel" and route.groups[st.cursor+1] then
            local nextGroup=route.groups[st.cursor+1]
            local covered=#nextGroup.objectives>0
            for _,o in ipairs(nextGroup.objectives) do
                if not o.questId or not S.Evaluate(o,obs) then covered=false end
            end
            if covered then complete=true end
        end
        for _,o in ipairs(g.craft) do
            if not st.craft or not S.Evaluate(o,obs) then st.pending[o.id]=true
            elseif o.kind=="product" then st.products[o.id]=st.products[o.id] or obs.at end
        end
        if not complete or st.detour then break end
        st.groups[g.id]="done"
        st.cursor=st.cursor+1
        st.selected=nil
        S.Record("groupe",g.id)
    end
    if st.craft then
        for id in pairs(st.pending) do
            local o=byId[id]
            if o and S.Evaluate(o,obs) then
                if o.kind=="product" then st.products[id]=st.products[id] or obs.at end
                st.pending[id]=nil
            end
        end
    end
    local current=route.groups[st.cursor]
    S.craftHere={}
    local present={}
    for _,o in ipairs(current and current.craft or {}) do
        S.craftHere[#S.craftHere+1]=o
        present[o.id]=true
    end
    -- Un livre acquis ou un outil manquant reste pertinent après son groupe.
    for id in pairs(st.pending) do
        local o=byId[id]
        if o and not present[id] and ((o.kind=="book" and (obs.items[o.item] or 0)>0)
            or (o.kind=="item" and not o.recipe and o.skill and (obs.skills[o.skill] or 0)>0 and obs.items[o.item]==0)) then
            S.craftHere[#S.craftHere+1]=o
        end
    end
    local previous=route.groups[st.cursor-1]
    S.watchOffers=(current and current.optionalAccepts) or (previous and previous.optionalAccepts)
    S.localOffers=localOffers(st.cursor,obs.position)
    for _,o in ipairs(S.localOffers) do
        local unlocked=obs.level and obs.level>=o.minLevel and obs.journalFree~=0
        for _,id in ipairs(o.requires or {}) do
            if not S.Evaluate(byId[id],obs) then unlocked=false end
        end
        if unlocked and not S.Evaluate(o,obs) then
            S.opportunities[#S.opportunities+1]=o
            S.rows[o.id]={}
        end
    end
    local function usable(o)
        if not o or not S.Destination(o) then return false end
        local row=S.rows[o.id]
        if row then return not row.done and not row.locked end
        return st.craft and S.Pending(o) and not S.Evaluate(o,obs)
    end
    local aim=st.selected and byId[st.selected]
    if not usable(aim) then
        aim=nil
        for _,o in ipairs(current and current.objectives or {}) do
            if usable(o) then aim=o;break end
        end
        st.selected=aim and aim.id
    end
    S.aim=st.detour or aim
    return current
end

function S.Skip()
    local st=S.state
    local g=route.groups[st.cursor]
    if g and not st.detour then
        st.groups[g.id]="skipped"; st.cursor=st.cursor+1; st.selected=nil
        S.Record("ignoré",g.id)
    end
end

function S.Detour(service)
    local st=S.state
    st.detour=service
    S.Record(service and "détour" or "reprise",service and service.label or st.cursor)
end

