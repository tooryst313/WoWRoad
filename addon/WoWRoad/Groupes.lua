local _, S = ...
local route = S.route
local progression=S.progression
if progression and (progression.route~=route.id or progression.revision~=route.revision) then progression=nil end
S.progression=progression
S.Nav = {danger={}}
function S.Log(message) S.navDiagnostic=message end
SillageRouteContext = S
local byId = {}
for _, g in ipairs(route.groups) do
    for _,o in ipairs(progression and progression.craft[g.id] or {}) do
        o.extension=true
        g.craft[#g.craft+1]=o
    end
    for _,o in ipairs(progression and progression.opportunities[g.id] or {}) do byId[o.id]=o end
    for _, list in ipairs({g.objectives, g.craft}) do
        for _, o in ipairs(list) do byId[o.id] = o end
    end
end
for _,service in ipairs(progression and progression.vendors or {}) do route.services[#route.services+1]=service end
S.byId = byId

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
    S.state.professionPlan = S.state.professionPlan or {pending={},products={}}
end

local function craftState(o)
    return o.extension and S.state.professionPlan or S.state
end

function S.Pending(o) return craftState(o).pending[o.id] end

function S.Record(kind, value)
    local events = S.state.events
    events[#events+1] = {at=time(), kind=kind, value=value}
    if #events > 300 then table.remove(events,1) end
end

function S.Evaluate(o, obs)
    local done, count, need, note
    local q = (obs.quests or {})[o.questId]
    if S.state.manual[o.id] then return true,nil,nil,"confirmé" end
    if o.kind=="accept" or o.kind=="turnin" or o.kind=="objective" then
        if S.state.history[o.questId] or (q and q.turned) then return true,nil,nil,"rendue" end
        if o.kind=="accept" then
            done=q and q.active
            if obs.level and o.minLevel>obs.level then note="niveau "..o.minLevel.." requis · rendre les quêtes disponibles" end
        elseif o.kind=="turnin" then done=q and q.turned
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
        elseif (obs.skills[o.skill] or 0)>0 then done=true;note="Dépeçage appris"
        else note="vérifier le choix de récompense de Galgar" end
        if done==nil then done=false end
    elseif o.kind=="recipe" then
        local known=obs.recipes[o.recipe]
        done=known==true
        if not done then
            note=(obs.items[o.item] or 0)>0 and "apprendre la recette depuis les sacs" or "vérifier le stock du vendeur"
        end
    elseif o.kind=="item" or o.kind=="product" then
        count,need=obs.items[o.item],o.quantity
        if o.recipe and craftState(o).products[o.id] then done=true;note="produit déjà observé" end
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
            local covered=true
            for _,o in ipairs(nextGroup.objectives) do
                if not o.questId or not S.Evaluate(o,obs) then covered=false end
            end
            if covered then complete=true end
        end
        for _,o in ipairs(g.craft) do
            local storage=craftState(o)
            if not st.craft or not S.Evaluate(o,obs) then storage.pending[o.id]=true
            elseif o.kind=="product" then storage.products[o.id]=storage.products[o.id] or obs.at end
        end
        if not complete or st.detour then break end
        st.groups[g.id]="done"
        st.cursor=st.cursor+1
        st.selected=nil
        S.Record("groupe",g.id)
    end
    if st.craft then
        for _,storage in ipairs({st,st.professionPlan}) do
            for id in pairs(storage.pending) do
                local o=byId[id]
                if o and S.Evaluate(o,obs) then
                    if o.kind=="product" then storage.products[id]=storage.products[id] or obs.at end
                    storage.pending[id]=nil
                end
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
    local book=byId["j2-livre-depecage"]
    local knife=byId["j2-couteau"]
    if book and (obs.items[book.item] or 0)>0 and not present[book.id] then
        S.craftHere[#S.craftHere+1]=book
    end
    if knife and (obs.skills[knife.skill] or 0)>0 and obs.items[knife.item]==0 and not present[knife.id] then
        S.craftHere[#S.craftHere+1]=knife
    end
    for _,o in ipairs(current and progression and progression.opportunities[current.id] or {}) do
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
        if not o or not o.point then return false end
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

